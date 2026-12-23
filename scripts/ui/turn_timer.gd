class_name TurnTimer
extends RefCounted
# Время на ход, на ответ сопернику и на выбор в драфте. Истёкшее время превращается в обычный ответ
# или команду (они попадают в запись), поэтому правила от таймера не зависят.

var board: Node2D # game_board.gd

const REACTION_TIME_LIMIT: float = 15.0 # на окно соперника: реакция или выбор не в свой ход
const DRAFT_PICK_LIMIT: float = 60.0 # на выбор героя или артефакта в драфте партии по сети

var tick_ms: int = 0 # часы таймера хода в партии по сети
var force_in_tests: bool = false
var turn_left: float = 0.0
var turn_key: String = "" # «номер хода:игрок», для которого заведён таймер
var turn_limit_now: int = 0
var timed_out: bool = false
var pending: bool = false # ждём освобождения партии, чтобы сделать автоход
var answer_on_timeout: Callable # чем закрыть окно по тайм-ауту; считается, только если время вышло
var reaction_left: float = 0.0
var reaction_limit: float = 0.0
var box: VBoxContainer # остаток времени внутри модального окна
var label: Label
var bar: ColorRect

func _init(p_board: Node2D) -> void:
	board = p_board

# Часы всех отсчётов: реальное время кадра
func tick(delta: float) -> void:
	# отсчёт идёт в реальном времени, скорость анимаций 2x его не ускоряет
	var real_dt: float = delta / maxf(Engine.time_scale, 0.001)
	var now_ms: int = Time.get_ticks_msec()
	var gap: float = float(now_ms - tick_ms) / 1000.0
	if board.net != null and tick_ms > 0 and gap > real_dt + 0.05: # на медленном кадре и в свёрнутой вкладке delta урезана, и отсчёт по сети вставал
		real_dt = gap
	tick_ms = now_ms
	_tick_turn_timer(real_dt)

func turn_limit() -> int:
	if board.net != null: # по сети лимит один для обоих и задан создателем комнаты
		return int(board.net.options.get("turn", 45))
	var sess: Node = board._session()
	return sess.turn_time_limit if sess != null else 45

# Новый ход (или новый лимит в настройках) — полный запас времени
func sync_turn_timer() -> void:
	var key: String = "%d:%d" % [board._turn_number(), board.current_turn]
	var limit: int = turn_limit()
	if key != turn_key or limit != turn_limit_now:
		turn_key = key
		turn_limit_now = limit
		turn_left = float(limit)

# Относится ли сейчас таймер к партии: ход человека, есть лимит
func timer_applies() -> bool:
	return turn_limit() > 0 and board._game_started and not board.game_over and not board.is_auto_test and board.replay == null \
		and board.players.size() == 2 and not board.players[board.current_turn].is_ai and not board.online.is_remote(board.current_turn)

func should_tick_turn_timer() -> bool:
	if board.onboarding.popup != null: # пока игрок читает подсказку, время не идёт
		return false
	if not timer_applies() or timed_out or board._intro_active or (board.net == null and board.overlay_layer.get_child_count() > 0):
		return false
	if DisplayServer.get_name() == "headless" and not force_in_tests:
		return false
	# в окне — только если оно адресовано ходящему; анимации и чужие реакции время не тратят
	if board.is_modal_open:
		return board._modal_who == board.current_turn or (board.net != null and board.pause_menu.is_open) # по сети меню паузы время не останавливает
	return not board.is_busy

func _tick_turn_timer(real_dt: float) -> void:
	if board.hud == null or board.overlay_layer == null:
		return
	var applies: bool = timer_applies()
	if applies:
		sync_turn_timer()
	if should_tick_turn_timer():
		turn_left -= real_dt
		if turn_left <= 0.0:
			on_turn_timeout()
	# окно соперника: свой отсчёт, основной таймер ходящего в это время стоит
	if reaction_active() and reaction_left > 0.0:
		reaction_left -= real_dt
		if reaction_left <= 0.0:
			on_reaction_timeout()
	board.hud.set_turn_timer(turn_left, float(turn_limit()), timer_applies() and not _skip_pending())
	refresh_modal_timer()
	if pending and not board.is_busy and not board.is_modal_open:
		_run_timeout_action()

func on_turn_timeout() -> void:
	turn_left = 0.0
	timed_out = true
	board.feed.push(I18n.t("timer.auto") % board.players[board.current_turn].display_name())
	print("Время вышло: %s" % board.players[board.current_turn].display_name())
	board.player_info.close()
	board.cell_hints.close()
	if not board._turn_executing:
		pending = true
	if board.pause_menu.is_open: # только по сети: соперник ждёт, меню и открытые из него окна закрываются
		for ov in board.overlay_layer.get_children():
			if ov.has_signal("closed"):
				ov.emit_signal("closed")
		if board.is_modal_open and board.overlay_layer.get_child_count() == 0:
			board._modal_selected.emit("resume")
	elif board.is_modal_open and board._modal_who == board.current_turn:
		board._modal_selected.emit(answer_on_timeout.call())

# Ходящий пропускает этот ход: статичный остаток времени в плашке не показываем
func _skip_pending() -> bool:
	if board._auto_skip_running:
		return true
	return board.turn_phase == board.TurnPhase.PRE_ROLL and not board._turn_executing and board.players[board.current_turn].skip_turns > 0

func start_reaction_timer() -> void:
	reaction_limit = DRAFT_PICK_LIMIT if board._in_draft else minf(REACTION_TIME_LIMIT, float(turn_limit()))
	reaction_left = reaction_limit

# Открыто окно живого не ходящего игрока (в том числе во время хода ИИ).
# В драфте партии по сети то же окно выбора своего героя или артефакта: на него есть DRAFT_PICK_LIMIT.
func reaction_active() -> bool:
	if turn_limit() <= 0 or board.game_over or board.is_auto_test or board._intro_active or board.overlay_layer.get_child_count() > 0:
		return false
	if DisplayServer.get_name() == "headless" and not force_in_tests:
		return false
	if board._in_draft:
		return board.net != null and board.is_modal_open and board._modal_who >= 0 and not board.online.is_remote(board._modal_who)
	if not board._game_started:
		return false
	return board.is_modal_open and board._modal_who >= 0 and board._modal_who != board.current_turn and not board._is_ai_player(board._modal_who)

# Пропускается только эта реакция: ход текущего игрока продолжается
func on_reaction_timeout() -> void:
	reaction_left = 0.0
	var who_name: String = board.players[board._modal_who].display_name()
	if board._in_draft:
		board.feed.push(I18n.t("timer.pick_over") % who_name)
		print("Время на выбор вышло: %s" % who_name)
	else:
		board.feed.push(I18n.t("timer.react_over") % who_name)
		print("Время реакции вышло: %s" % who_name)
	board._modal_selected.emit(answer_on_timeout.call())

func refresh_modal_timer() -> void:
	if box == null:
		return
	var reaction: bool = reaction_active()
	var own: bool = board.is_modal_open and board._modal_who == board.current_turn and timer_applies()
	box.visible = reaction or own
	if not box.visible:
		label.text = ""
		_show_screen_timer("", 0.0, false)
		return
	var left: float = reaction_left if reaction else turn_left
	var total: float = reaction_limit if reaction else float(turn_limit())
	var secs: int = ceili(maxf(left, 0.0))
	var alarm: bool = secs <= (5 if reaction and not board._in_draft else 10)
	var caption: String = I18n.t("timer.turn")
	if reaction:
		caption = I18n.t("timer.pick") if board._in_draft else I18n.t("timer.react")
	label.text = "%s: %d:%02d" % [caption, secs / 60, secs % 60]
	label.add_theme_color_override("font_color", Color("#FF5040") if alarm else Color("#F9D87E"))
	bar.color = Color("#E5372A") if alarm else Color("#E6B34A")
	bar.anchor_right = clampf(left / total, 0.0, 1.0)
	_show_screen_timer(label.text, left / total, alarm)

# Те же время и полоска на полноэкранных экранах выбора героя и артефакта (они закрывают обычное окно целиком)
func _show_screen_timer(text: String, fraction: float, alarm: bool) -> void:
	if board.modal.hero_select != null:
		board.modal.hero_select.set_timer(text, fraction, alarm)
	if board.modal.artifact_select != null:
		board.modal.artifact_select.set_timer(text, fraction, alarm)
	if board.modal.inventory != null:
		board.modal.inventory.set_timer(text, fraction, alarm)

# Автоход: до броска — бросок и движение (без POST_MOVE), после движения — конец хода
func _run_timeout_action() -> void:
	pending = false
	if board.game_over:
		return
	if board.turn_phase == board.TurnPhase.POST_MOVE:
		await board.do_command({"c": "end"})
	else:
		board.do_command({"c": "turn"})
