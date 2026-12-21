extends Control
# Главное меню (портрет, любая высота): режимы игры, энциклопедия, памятка, настройки.
# Интерфейс собирается кодом на базе UITheme; сама партия запускается через GameSession.

var _session: Node
var _save: Dictionary = {}
var _overlay_layer: CanvasLayer
var _content: UITheme.SafeMargin
var _continue_button: Button
var _saved_online: Dictionary = {} # сетевая партия, в которую можно вернуться
var _rejoin_button: Button
var _rejoining: bool = false

func _ready() -> void:
	_session = get_node_or_null("/root/GameSession")
	_save = SaveManager.read()
	_saved_online = _session.saved_online() if _session != null else {}
	_build_background()
	_build_content()
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 10
	add_child(_overlay_layer)
	if _session != null:
		_session.language_changed.connect(_on_language_changed)
		var invite: String = _session.take_invite_code() # открыли ссылку-приглашение в комнату
		if not invite.is_empty():
			if invite == str(_saved_online.get("code", "")):
				_on_rejoin() # ссылка на ту комнату, где мы уже играем: возвращаемся, а не входим заново
			else:
				_open_online(invite)

func _exit_tree() -> void:
	if _session != null and _session.language_changed.is_connected(_on_language_changed):
		_session.language_changed.disconnect(_on_language_changed)

func _on_language_changed(_lang: String) -> void:
	_rebuild_content()

func _rebuild_content() -> void:
	remove_child(_content)
	_content.queue_free()
	_build_content()

func _build_background() -> void:
	add_child(MenuBackdrop.new())

func _build_content() -> void:
	_content = UITheme.SafeMargin.new(Vector4(70, 40, 70, 24))
	add_child(_content)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 14)
	_content.add_child(col)

	col.add_child(_heading(I18n.t("menu.title"), 190, UITheme.GOLD_LIGHT, 24))
	var sub := _heading(I18n.t("menu.subtitle"), 34, UITheme.CREAM, 12)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(sub)
	col.add_child(_spacer())

	_continue_button = null
	_rejoin_button = null
	if not _saved_online.is_empty():
		var room_info := PanelContainer.new()
		var room_panel := StyleBoxFlat.new()
		room_panel.bg_color = Color(MenuBackdrop.BOTTOM_COLOR, 0.78)
		room_panel.set_corner_radius_all(14)
		room_panel.set_content_margin_all(8)
		room_info.add_theme_stylebox_override("panel", room_panel)
		var room_lbl := UITheme.make_label(I18n.t("menu.rejoin_room") % str(_saved_online["code"]), 22, UITheme.CREAM, false)
		room_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		room_info.add_child(room_lbl)
		col.add_child(room_info)
		_rejoin_button = _plate_button(col, I18n.t("menu.rejoin"), true, _on_rejoin)
	if not _save.is_empty():
		var info := PanelContainer.new()
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color(MenuBackdrop.BOTTOM_COLOR, 0.78)
		panel.set_corner_radius_all(14)
		panel.set_content_margin_all(8)
		info.add_theme_stylebox_override("panel", panel)
		var lbl := UITheme.make_label(SaveManager.summary(_save), 22, UITheme.CREAM, false)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.add_child(lbl)
		col.add_child(info)
		_continue_button = _plate_button(col, I18n.t("menu.continue"), true, _on_continue)
	_plate_button(col, I18n.t("menu.rating"), true, Callable(), true)
	_plate_button(col, I18n.t("menu.hotseat"), false, _on_hotseat)
	_plate_button(col, I18n.t("menu.ai"), false, _on_ai)
	_plate_button(col, I18n.t("menu.online_play"), false, func(): _open_online())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	_plate_button(row, I18n.t("menu.encyclopedia"), false, _on_encyclopedia, false, 30)
	_plate_button(row, I18n.t("menu.rules"), false, _on_rules, false, 30)

	var settings := Button.new()
	settings.text = I18n.t("menu.settings")
	settings.flat = true
	settings.focus_mode = Control.FOCUS_NONE
	settings.icon = load("res://assets/art/ui/icon_settings.png")
	settings.add_theme_constant_override("icon_max_width", 56)
	settings.add_theme_constant_override("h_separation", 14)
	settings.add_theme_font_override("font", UITheme.bold_font())
	settings.add_theme_font_size_override("font_size", 34)
	settings.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	settings.custom_minimum_size = Vector2(0, 80)
	settings.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	settings.pressed.connect(_on_settings)
	col.add_child(settings)

	var ver := UITheme.make_label(I18n.t("menu.version") % _version(), 22, UITheme.PARCHMENT_DARK, false)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(ver)
	var build := UITheme.make_label("build %s" % _build_stamp(), 18, Color(UITheme.PARCHMENT_DARK, 0.72), false)
	build.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(build)

func _heading(text: String, size: int, color: Color, outline: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UITheme.bold_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", UITheme.OUTLINE)
	l.add_theme_constant_override("outline_size", outline)
	return l

func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _version() -> String:
	if _session != null:
		return _session.build_version()
	return str(ProjectSettings.get_setting("application/config/version", "0.1.0"))

func _build_stamp() -> String:
	if _session != null and _session.has_method("build_stamp"):
		return _session.build_stamp()
	return BuildInfo.STAMP

func _plate_button(box: Container, text: String, gold: bool, cb: Callable, disabled: bool = false, size: int = 42) -> Button:
	var b := UITheme.make_plate_button(text, gold, size)
	b.disabled = disabled
	if cb.is_valid():
		b.pressed.connect(cb)
	box.add_child(b)
	return b

func _start(mode: String) -> void:
	if _session != null:
		_session.start_game(mode)
	else:
		get_tree().change_scene_to_file("res://scenes/game_board.tscn")

func _on_continue() -> void:
	_start("continue")

func _on_hotseat() -> void:
	_start_new("hotseat")

func _on_ai() -> void:
	var level: String = await _ask_difficulty()
	if level.is_empty():
		return
	_start_new("ai", level)

# Окно «Сложность ИИ»: "novice" | "experienced", пустая строка — отмена
func _ask_difficulty() -> String:
	var ov := UITheme.make_overlay()
	ov.name = "DifficultyDialog"
	ov.add_user_signal("answered", [{"name": "value", "type": TYPE_STRING}])
	_overlay_layer.add_child(ov)
	var vb := UITheme.make_window(ov, Vector2(900, 1200))
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(UITheme.make_title(I18n.t("difficulty.title")))
	for option in [["novice", I18n.t("difficulty.novice"), I18n.t("difficulty.novice_desc")],
			["experienced", I18n.t("difficulty.experienced"), I18n.t("difficulty.experienced_desc")]]:
		var b := UITheme.make_button(option[1], "gold", 36, 110.0)
		var level: String = option[0]
		b.pressed.connect(func(): ov.emit_signal("answered", level))
		vb.add_child(b)
		var desc := UITheme.make_label(option[2], 26, UITheme.PARCHMENT)
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(desc)
	var cancel := UITheme.make_button(I18n.t("ui.cancel"), "stone", 30)
	cancel.pressed.connect(func(): ov.emit_signal("answered", ""))
	vb.add_child(cancel)
	var result: String = await Signal(ov, "answered")
	ov.queue_free()
	return result

# Новая партия в выбранном режиме; существующее сохранение удаляется после подтверждения
func _start_new(mode: String, level: String = "") -> void:
	if not _save.is_empty():
		var ok: bool = await UITheme.confirm(_overlay_layer, I18n.t("menu.new_title"),
			I18n.t("menu.new_text"), I18n.t("menu.new_yes"), I18n.t("ui.cancel"))
		if not ok:
			return
		SaveManager.delete()
	if not level.is_empty() and _session != null:
		_session.ai_difficulty = level
		_session.save_settings()
	_start(mode)

# Открыть оверлей (энциклопедия, памятка, настройки) и убрать его по сигналу closed
func _open_overlay(ov: Control) -> void:
	_overlay_layer.add_child(ov)
	ov.connect("closed", func():
		ov.queue_free()
		_save = SaveManager.read()
		_refresh_if_save_changed())

# Настройки могут удалить сохранение — перерисовываем меню, чтобы убрать «Продолжить»
func _refresh_if_save_changed() -> void:
	if (_continue_button != null) == (not _save.is_empty()):
		return
	_rebuild_content()

# Вернуться в начатую сетевую партию: сервер хранит её запись, игра на этом устройстве доиграет её до текущего места
func _on_rejoin() -> void:
	if _rejoining or _session == null:
		return
	_rejoining = true
	if _rejoin_button != null:
		_rejoin_button.disabled = true
		_rejoin_button.text = I18n.t("online.connecting")
	var link := NetSession.new()
	add_child(link)
	var ok: bool = await _session.rejoin_online(link)
	_rejoining = false
	if ok:
		return # сцена меняется на партию
	var reason: String = link.error
	link.queue_free()
	var key: String = {"no_connection": "online.rejoin_no_connection", "other_build": "online.rejoin_other_build"}.get(reason, "online.rejoin_no_room")
	await UITheme.confirm(_overlay_layer, I18n.t("online.rejoin_title"), I18n.t(key), I18n.t("ui.got_it"), I18n.t("ui.close"))
	_saved_online = _session.saved_online()
	_rebuild_content() # кнопка пропадает, если вернуться уже нельзя

# Экран комнаты. С кодом из ссылки сразу входит в эту комнату. Сохранённая партия не трогается.
func _open_online(invite: String = "") -> void:
	var lobby := OnlineLobby.new(invite)
	lobby.connected.connect(func(link: NetSession): _session.begin_online(link))
	_open_overlay(lobby)

func _on_encyclopedia() -> void:
	_open_overlay(Encyclopedia.new())

func _on_rules() -> void:
	_open_overlay(RulesGuide.new())

func _on_settings() -> void:
	_open_overlay(SettingsPanel.new())
