class_name TurnScreen
extends RefCounted
# Что видит игрок в начале и в конце хода: чей ход, главная кнопка, пропуск хода, подсветка «ЗАВЕРШИТЬ ХОД», смена языка.

var board: Node2D # game_board.gd

const AUTO_SKIP_PAUSE: float = 0.6 # баннер «пропускает ход» (быстрее прежних 1.05 с)

var end_turn_highlighted: bool = false # кнопка «ЗАВЕРШИТЬ ХОД» выделена: действий нет

func _init(p_board: Node2D) -> void:
	board = p_board

func set_buttons_disabled(disabled: bool) -> void:
	board.roll_button.disabled = disabled
	board.auto_test_button.disabled = disabled and not board.is_auto_test
	if disabled: # идёт ход, окно или ход ИИ: подсказки на поле и свечение кнопки гасим
		board.highlight_layer.clear()
		set_end_turn_highlight(false)

func prepare() -> void:
	if board.cam.turn_zoom_depth == 0 and board.cam.turn_zoom_active and not board._turn_executing:
		board.cam.reset_turn_zoom(false) # в покое камера на обычном виде
	if board.game_over:
		board.hud.set_roll_mode(false)
		board.hud.set_roll_text(I18n.t("hud.again"))
		board.hud.set_turn_status(I18n.t("hud.over"), board.turn_count)
		board.roll_button.disabled = board.is_auto_test or board.net != null # реванша по сети пока нет
		if board.net != null:
			board.hud.set_roll_text(I18n.t("hud.over"))
		board.auto_test_button.disabled = board.net != null
		board.highlight_layer.clear()
		set_end_turn_highlight(false)
		board.onboarding.close()
		return
	
	var p: PlayerState = board.players[board.current_turn]
	var post: bool = board.turn_phase == board.TurnPhase.POST_MOVE
	var remote: bool = board.online.is_remote(board.current_turn)
	set_buttons_disabled(board.is_auto_test or board.replay != null or p.is_ai or remote)
	board.auto_test_button.disabled = p.is_ai or board.net != null
	if board._follow_enabled():
		board.cam.rest() # камера у героя, чей ход
	board.saves.write()
	if board.hud.fullscreen and not post and not p.is_ai and not remote:
		board.hud.set_fullscreen(false) # начался ход игрока: ему нужны кнопки
	board.timer.sync_turn_timer()
	
	board.hero_panel.refresh_slots()
	refresh_texts()
	
	set_end_turn_highlight(post and not p.is_ai and not remote and not board.is_auto_test and not has_post_move_actions(board.current_turn))
	board.picker.refresh_passive_highlights()
	board.onboarding.update()
	
	if board.is_auto_test or board.replay != null: # ходы ведёт _run_auto_test или replay_record
		return
	if remote:
		board.online.take_command.call_deferred()
	elif p.is_ai: # ход ИИ начинается сам
		board.ai_player.take_turn.call_deferred()
	elif not post and p.skip_turns > 0 and not board._auto_skip_running:
		set_buttons_disabled(true)
		board.hud.set_roll_text(I18n.t("hud.skipping"))
		board._auto_skip_running = true
		_auto_skip_turn.call_deferred()

# Шапка, кнопка броска и плашка событий для идущего хода
func refresh_texts() -> void:
	var p: PlayerState = board.players[board.current_turn]
	var post: bool = board.turn_phase == board.TurnPhase.POST_MOVE
	var turn_title: String = I18n.t("hud.turn_of") % (GameData.hero_short(p.hero_id) if not p.hero_id.is_empty() else p.display_name())
	if board.game_mode == "ai":
		turn_title = I18n.t("hud.ai_turn") if p.is_ai else I18n.t("hud.your_turn")
	elif board.net != null:
		turn_title = I18n.t("hud.opp_turn") if board.online.is_remote(board.current_turn) else I18n.t("hud.your_turn")
	board.hud.set_turn_status(turn_title, board._turn_number())

	board.hud.set_roll_mode(post)
	if board.online.is_remote(board.current_turn):
		board.hud.set_roll_text(I18n.t("online.waiting"))
	elif post:
		board.hud.set_roll_text(I18n.t("hud.end_turn"))
	else:
		board.hud.set_roll_text(I18n.t("hud.skipping") if board.state.skips_now(board.current_turn) else I18n.t("hud.roll"))
	if board.roll_stop.is_open:
		board.roll_stop.refresh_button()

	# Плашка показывает последнее событие; приглашение к ходу — только пока лента пуста
	if board.feed.recent_events.is_empty():
		board.status_label.text = I18n.t("hud.status") % [p.display_name(), p.step]
	else:
		board.status_label.text = board.feed.recent_events.back()["text"]

# Смена языка во время партии (из настроек в меню паузы). Уже записанные события ленты остаются как были.
func on_language_changed(_lang: String) -> void:
	board.hud.apply_language()
	for node in board.find_children("*", "", true, false):
		if node.has_meta("i18n_key"):
			node.set("text", I18n.t(node.get_meta("i18n_key")))
	board.auto_test_button.text = I18n.t("dev.stop" if board.is_auto_test else "dev.autotest")
	board.marks.start_mark.refresh()
	board.player_info.close()
	board.cell_hints.close()
	if board.players.size() < 2:
		return
	board.hero_panel.refresh_slots()
	board.feed.refresh()
	if board.game_over:
		board.hud.set_roll_text(I18n.t("hud.again"))
		board.hud.set_turn_status(I18n.t("hud.over"), board.turn_count)
		var shown: bool = board.victory.overlay.visible
		for p in board.players:
			if p.step >= p.token.route.size() - 1:
				board.victory.show(p)
		board.victory.overlay.visible = shown
	elif board._game_started:
		refresh_texts()
		board.status_label.text = I18n.t("hud.status") % [board.players[board.current_turn].display_name(), board.players[board.current_turn].step]
	if board.onboarding.popup != null:
		var step: String = board.onboarding.current_step
		board.onboarding.close()
		board.onboarding.seen.erase(step)
		board.onboarding.show(step, I18n.t(board.onboarding.STEPS[step][0]), I18n.t(board.onboarding.STEPS[step][1]))

# Пропускаемый ход человека проходит сам после короткой паузы
func _auto_skip_turn() -> void:
	var idx: int = board.current_turn
	var p: PlayerState = board.players[idx]
	if board.game_over or board.is_auto_test or board.is_busy or board.is_modal_open or board.timer.pending or p.is_ai \
			or board.turn_phase != board.TurnPhase.PRE_ROLL or p.skip_turns <= 0:
		board._auto_skip_running = false
		return
	board.is_busy = true
	if TurnRules.saves_turn(board.state, idx): # «Сломанный щит» в руке: ещё неизвестно, пропадёт ли ход
		board._auto_skip_running = false
		await board.do_command({"c": "turn"})
		return
	board.feed.push(I18n.t("log.skips") % [p.display_name(), p.skip_turns - 1])
	var turn_before: int = board.turn_count
	await show_skip_toast(p)
	board._auto_skip_running = false
	if turn_before != board.turn_count or idx != board.current_turn or p != board.players[idx]:
		return # партию успели перезапустить
	board._skip_announced = true
	await board.do_command({"c": "turn"})

# Заметный неблокирующий баннер «пропускает ход» по центру карты (~1 с); в быстром режиме без задержек
func show_skip_toast(p: PlayerState) -> void:
	if board._fast_mode() or board.hud == null:
		return
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.window_style())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var title := UITheme.make_label(I18n.t("toast.skips") % p.display_name(), 40, UITheme.GOLD_LIGHT, false)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	if p.skip_turns > 1:
		var sub := UITheme.make_label(I18n.t("toast.left") % (p.skip_turns - 1), 28, UITheme.PARCHMENT, false)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(sub)
	panel.modulate.a = 0.0
	var overlay: Control = board.hud.get_board_overlay()
	overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var tw := board.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)
	tw.tween_interval(AUTO_SKIP_PAUSE - 0.4)
	tw.tween_property(panel, "modulate:a", 0.0, 0.2)
	await tw.finished
	if is_instance_valid(panel):
		panel.queue_free()

# Есть ли после движения хоть один доступный артефакт или активная сила героя
func has_post_move_actions(player_idx: int) -> bool:
	if board._hero_power_block_reason(player_idx).is_empty():
		return true
	for aid in board.players[player_idx].artifacts:
		if board._artifact_block_reason(player_idx, aid).is_empty():
			return true
	return false

func set_end_turn_highlight(on: bool) -> void:
	if on == end_turn_highlighted:
		return
	end_turn_highlighted = on
	board.hud.set_end_turn_highlight(on, not board._fast_mode())

func on_roll_pressed() -> void:
	if board.roll_stop.is_open:
		board.roll_stop.go()
		return
	if board.is_auto_test or board.replay != null or board.is_busy or board.is_modal_open or (not board.game_over and board.players[board.current_turn].is_ai) \
			or (board.net != null and (board.game_over or board.online.is_remote(board.current_turn))):
		return
	if board.game_over:
		await board.start_new_game(false)
		return
	if board.turn_phase == board.TurnPhase.POST_MOVE:
		await board.do_command({"c": "end"})
		return
	await board.do_command({"c": "turn"})

# Карта на весь экран: панели, карточки и лента спрятаны, камера заново вписывает поле
func on_fullscreen_changed(on: bool) -> void:
	board.cards.row_box.visible = not on
	board.status_label.visible = not on
	board.auto_test_button.visible = not on and board._dev_tools_enabled()
	if on and board.feed.is_open:
		board.feed.toggle()
	board.cam.on_board_resized()
