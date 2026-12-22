class_name PauseMenu
extends RefCounted
# Меню партии (пауза и меню законченной партии) и окна, которые из него открываются.

var board: Node2D # game_board.gd

var is_open: bool = false

func _init(p_board: Node2D) -> void:
	board = p_board

# Меню ≡ закрыто во время анимаций, окон и хода ИИ; после конца партии доступно всегда
func blocked() -> bool:
	var ai_turn: bool = not board.game_over and board.players.size() == 2 and board.players[board.current_turn].is_ai
	return board.is_busy or board.is_modal_open or board.is_auto_test or board.replay != null or board.victory.overlay.visible or ai_turn

func open_results() -> void:
	if board.game_over and not board.is_busy and not board.is_modal_open:
		board.victory.overlay.visible = true

# Меню законченной партии
func _finished_menu_options() -> Array:
	return [
		{"label": I18n.t("pause.summary"), "value": "summary", "gold": true},
		{"label": I18n.t("menu.rules"), "value": "rules"},
		{"label": I18n.t("menu.encyclopedia"), "value": "encyclopedia"},
		{"label": I18n.t("menu.settings"), "value": "settings"},
		{"label": I18n.t("victory.rematch"), "value": "restart"},
		{"label": I18n.t("victory.menu"), "value": "menu"},
		{"label": I18n.t("ui.close"), "value": "resume"},
	]

func open() -> void:
	if blocked():
		return
	is_open = true
	while not (board.net != null and board._timeout_pending): # время хода вышло — меню больше не показываем
		var opts: Array = [
			{"label": I18n.t("pause.resume"), "value": "resume", "gold": true},
			{"label": I18n.t("menu.rules"), "value": "rules"},
			{"label": I18n.t("menu.encyclopedia"), "value": "encyclopedia"},
			{"label": I18n.t("menu.settings"), "value": "settings"},
			{"label": I18n.t("pause.restart"), "value": "restart"},
			{"label": I18n.t("victory.menu"), "value": "menu"},
		]
		if board.game_over:
			opts = _finished_menu_options()
		if board.net != null: # переиграть по сети пока нельзя
			opts = opts.filter(func(o): return o["value"] != "restart")
		var title: String = I18n.t("hud.over") if board.game_over else I18n.t("pause.title")
		var choice: Variant = await board.modal.ask(title, I18n.t("hud.turn_n") % board._turn_number(), opts)
		match choice:
			"summary":
				board.victory.overlay.visible = true
			"rules":
				await show_overlay(RulesGuide.new())
				continue
			"encyclopedia":
				await show_overlay(Encyclopedia.new())
				continue
			"settings":
				var sp := SettingsPanel.new()
				sp.in_game = true
				var was_done: bool = board.onboarding.is_done()
				await show_overlay(sp)
				board.onboarding.setting_changed(was_done)
				continue
			"restart":
				if board.game_over or await _confirm_in_game(I18n.t("pause.restart_title"), I18n.t("pause.restart_text"), I18n.t("pause.restart")):
					if board._save_enabled():
						SaveManager.delete()
					is_open = false
					await board.start_new_game(false)
					return
				continue
			"menu":
				if board.net != null and not board.game_over and board.net_error.is_empty():
					if not await board._confirm_online_leave():
						continue
					OnlineSave.delete()
					await board.net.leave()
				board._save_before_menu()
				var sess: Node = board._session()
				if sess != null:
					sess.go_to_menu()
				else:
					board.get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
				return
		break # «Продолжить» или закрытие окна
	is_open = false
	board._prepare_turn_ui()

# Показать оверлей (памятка, энциклопедия, настройки) и дождаться его закрытия
func show_overlay(ov: Control) -> void:
	board.is_modal_open = true
	board.highlight_layer.clear()
	board.overlay_layer.add_child(ov)
	await ov.closed
	ov.queue_free()
	board.is_modal_open = false
	board.picker.refresh_passive_highlights()

func _confirm_in_game(title: String, text: String, yes_text: String) -> bool:
	board.is_modal_open = true
	var ok: bool = await UITheme.confirm(board.overlay_layer, title, text, yes_text, I18n.t("ui.cancel"))
	board.is_modal_open = false
	return ok
