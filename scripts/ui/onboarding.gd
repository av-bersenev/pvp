class_name Onboarding
extends RefCounted
# Обучение первой партии: разовые плашки-подсказки поверх карты.
# Не появляются в автотесте, повторе, по сети и в headless (кроме force_onboarding_in_tests).

var board: Node2D # game_board.gd

const STEPS: Dictionary = {
	"first_turn": ["hint.first_turn.title", "hint.first_turn.body"],
	"first_post_move": ["hint.post_move.title", "hint.post_move.body"],
	"second_turn": ["hint.second_turn.title", "hint.second_turn.body"],
	"first_lair": ["hint.lair.title", "hint.lair.body"],
}

var force_in_tests: bool = false
var popup: Control = null
var current_step: String = "" # id открытой подсказки
var seen: Dictionary = {} # id шага -> true в текущей партии
var _turn_key: String = ""
var _active_game: bool = false # в этой партии подсказки уже показывались
var _skipped: bool = false # нажато «Пропустить обучение»
var _human_turns_started: int = 0

func _init(p_board: Node2D) -> void:
	board = p_board

# Может ли подсказка вообще появиться: не в автотесте и не в headless-прогонах без принудительного флага
func _possible() -> bool:
	if board.is_auto_test or board.replay != null or board.game_over or board.net != null:
		return false
	return DisplayServer.get_name() != "headless" or force_in_tests

func enabled() -> bool:
	if not _possible():
		return false
	var sess: Node = board._session()
	if sess == null:
		return force_in_tests
	return not sess.onboarding_done

func is_done() -> bool:
	var sess: Node = board._session()
	return sess != null and sess.onboarding_done

func _finish() -> void:
	var sess: Node = board._session()
	if sess != null:
		sess.onboarding_done = true
		sess.save_settings()

func reset() -> void:
	close()
	seen.clear()
	_turn_key = ""
	_active_game = false
	_skipped = false
	_human_turns_started = 0

# Переключатель в настройках из паузы: выключили — убрать подсказки, включили — показывать заново
func setting_changed(was_done: bool) -> void:
	if was_done == is_done():
		return
	if was_done:
		reset()
	else:
		close()
		_skipped = true

# Вызывается при каждом обновлении интерфейса хода
func update() -> void:
	if board.players.size() < 2 or not _possible() or board.players[board.current_turn].is_ai:
		close()
		return
	var p: PlayerState = board.players[board.current_turn]
	var post: bool = board.turn_phase == board.TurnPhase.POST_MOVE
	var in_lair: bool = post and board._monster_pending and not GameData.monster_at(p.step).is_empty()
	if current_step == "first_lair" and not in_lair:
		close() # уже ушёл из логова
	if not post:
		if p.skip_turns > 0:
			return
		var key: String = "%d:%d" % [board.turn_count, board.current_turn]
		if key != _turn_key:
			_turn_key = key
			_human_turns_started += 1
	if _skipped:
		return
	# подсказка логова доживает до конца первой партии, даже если базовое обучение уже пройдено
	if in_lair and not seen.has("first_lair") and (enabled() or _active_game):
		show("first_lair", I18n.t(STEPS["first_lair"][0]), I18n.t(STEPS["first_lair"][1]))
		return
	if not enabled():
		return
	var step: String = ""
	if post:
		step = "first_post_move"
	elif _human_turns_started == 1:
		step = "first_turn"
	elif _human_turns_started == 2:
		step = "second_turn"
	if not step.is_empty():
		show(step, I18n.t(STEPS[step][0]), I18n.t(STEPS[step][1]))

# Плашка поверх области карты: не перекрывает шапку и нижнюю панель, нажатия мимо неё проходят на поле
func show(step_id: String, title: String, body: String) -> void:
	if seen.has(step_id):
		return
	close()
	seen[step_id] = true
	_active_game = true
	current_step = step_id

	var root_box := Control.new()
	root_box.name = "Onboarding"
	root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.theme = UITheme.base_theme()
	board.hud_layer.add_child(root_box)
	var center := UITheme.CenterBox.new(Vector2(960, 900), false)
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_box.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.window_style())
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	panel.add_child(vb)
	vb.add_child(UITheme.make_title(title))
	var text := UITheme.make_label(body, 30, UITheme.PARCHMENT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(text)
	var ok := UITheme.make_button(I18n.t("ui.got_it"), "gold", 32)
	ok.pressed.connect(dismiss)
	vb.add_child(ok)
	var skip := UITheme.make_button(I18n.t("hint.skip_all"), "stone", 26, 80.0)
	skip.pressed.connect(skip_all)
	vb.add_child(skip)
	popup = root_box
	layout()

# Держит плашку над картой и прячет её под окнами выбора и экраном победы
func layout() -> void:
	if popup == null:
		return
	var map: Rect2 = board.hud.get_board_overlay().get_global_rect()
	popup.position = map.position + Vector2(20, 0)
	popup.size = map.size - Vector2(40, 0)
	popup.visible = not board.is_modal_open and not board.victory.overlay.visible

func dismiss() -> void:
	var step: String = current_step
	close()
	if step == "second_turn":
		_finish()
	board.timer.sync_turn_timer()

func skip_all() -> void:
	close()
	_skipped = true
	_finish()
	board.timer.sync_turn_timer()

# Игрок пошёл дальше, не нажав кнопку: плашка убирается, последний шаг считается прочитанным
func leave() -> void:
	if current_step == "second_turn":
		_finish()
	close()

func close() -> void:
	current_step = ""
	if popup != null:
		popup.queue_free()
		popup = null
