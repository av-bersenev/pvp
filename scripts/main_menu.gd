extends Control
# Главное меню (портрет, любая высота): режимы игры, энциклопедия, памятка, настройки.
# Интерфейс собирается кодом на базе UITheme; сама партия запускается через GameSession.

const BG_PATH: String = "res://assets/PvP_Map.png"

var _session: Node
var _save: Dictionary = {}
var _overlay_layer: CanvasLayer
var _content: UITheme.SafeMargin
var _continue_button: Button

func _ready() -> void:
	_session = get_node_or_null("/root/GameSession")
	_save = SaveManager.read()
	_build_background()
	_build_content()
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 10
	add_child(_overlay_layer)
	if _session != null:
		_session.language_changed.connect(_on_language_changed)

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
	var bg := TextureRect.new()
	bg.texture = load(BG_PATH)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(UITheme.SLATE_DARK, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

func _build_content() -> void:
	_content = UITheme.SafeMargin.new(Vector4(90, 40, 90, 24))
	add_child(_content)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 20)
	_content.add_child(col)

	var title := Label.new()
	title.text = I18n.t("menu.title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UITheme.bold_font())
	title.add_theme_font_size_override("font_size", 190)
	title.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	title.add_theme_color_override("font_outline_color", UITheme.OUTLINE)
	title.add_theme_constant_override("outline_size", 24)
	col.add_child(title)
	var sub := UITheme.make_label(I18n.t("menu.subtitle"), 32, UITheme.CREAM, false)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(_spacer())

	if not _save.is_empty():
		var info := PanelContainer.new()
		info.add_theme_stylebox_override("panel", UITheme.card_style())
		var lbl := UITheme.make_label(SaveManager.summary(_save), 26, UITheme.INK)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.add_child(lbl)
		col.add_child(info)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	col.add_child(box)
	_continue_button = null
	if not _save.is_empty():
		_continue_button = _add_button(box, I18n.t("menu.continue"), "gold", _on_continue)
	_add_button(box, I18n.t("menu.hotseat"), "gold", _on_hotseat)
	_add_button(box, I18n.t("menu.ai"), "gold", _on_ai)
	_add_button(box, I18n.t("menu.online"), "stone", Callable(), true)
	_add_button(box, I18n.t("menu.encyclopedia"), "stone", _on_encyclopedia)
	_add_button(box, I18n.t("menu.rules"), "stone", _on_rules)
	_add_button(box, I18n.t("menu.settings"), "stone", _on_settings)

	col.add_child(_spacer())
	var ver := UITheme.make_label(I18n.t("menu.version") % _version(), 24, UITheme.PARCHMENT_DARK, false)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(ver)
	var build := UITheme.make_label("build %s" % _build_stamp(), 18, Color(UITheme.PARCHMENT_DARK, 0.72), false)
	build.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(build)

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

func _add_button(box: VBoxContainer, text: String, kind: String, cb: Callable, disabled: bool = false) -> Button:
	var b := UITheme.make_button(text, kind, 36, 110.0)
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

func _on_encyclopedia() -> void:
	_open_overlay(Encyclopedia.new())

func _on_rules() -> void:
	_open_overlay(RulesGuide.new())

func _on_settings() -> void:
	_open_overlay(SettingsPanel.new())
