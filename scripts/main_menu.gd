extends Control
# Главное меню (1080×1920): режимы игры, энциклопедия, памятка, настройки.
# Интерфейс собирается кодом на базе UITheme; сама партия запускается через GameSession.

const BG_PATH: String = "res://assets/PvP_Mountain_Refined.png"

var _session: Node
var _save: Dictionary = {}
var _overlay_layer: CanvasLayer

func _ready() -> void:
	_session = get_node_or_null("/root/GameSession")
	_save = SaveManager.read()
	_build_background()
	_build_content()
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 10
	add_child(_overlay_layer)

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
	var title := Label.new()
	title.text = "PVP"
	title.position = Vector2(0, 110)
	title.size = Vector2(1080, 220)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 190)
	title.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	title.add_theme_color_override("font_outline_color", UITheme.SLATE_DARK)
	title.add_theme_constant_override("outline_size", 24)
	add_child(title)
	var sub := UITheme.make_label("Гонка героев по горе и подземелью", 32, UITheme.PARCHMENT, false)
	sub.position = Vector2(0, 330)
	sub.size = Vector2(1080, 50)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sub)

	var y: float = 410.0
	if not _save.is_empty():
		var info := PanelContainer.new()
		info.position = Vector2(90, y)
		info.size = Vector2(900, 150)
		info.add_theme_stylebox_override("panel", UITheme.card_style())
		var lbl := UITheme.make_label(SaveManager.summary(_save), 26, UITheme.INK)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.add_child(lbl)
		add_child(info)
		y += 180.0

	var box := VBoxContainer.new()
	box.position = Vector2(90, y)
	box.size = Vector2(900, 900)
	box.add_theme_constant_override("separation", 20)
	add_child(box)
	if not _save.is_empty():
		_add_button(box, "Продолжить партию", "gold", _on_continue)
	_add_button(box, "2 игрока (Hot-Seat)", "gold", _on_hotseat)
	_add_button(box, "Против ИИ", "gold", _on_ai)
	_add_button(box, "Онлайн 1 на 1 · Скоро", "stone", Callable(), true)
	_add_button(box, "Герои и артефакты", "stone", _on_encyclopedia)
	_add_button(box, "Как играть", "stone", _on_rules)
	_add_button(box, "Настройки", "stone", _on_settings)

	var ver := UITheme.make_label("Версия %s" % _version(), 24, UITheme.PARCHMENT_DARK, false)
	ver.position = Vector2(0, 1850)
	ver.size = Vector2(1080, 40)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(ver)

func _version() -> String:
	if _session != null:
		return _session.build_version()
	return str(ProjectSettings.get_setting("application/config/version", "0.1.0"))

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
	_start_new("ai")

# Новая партия в выбранном режиме; существующее сохранение удаляется после подтверждения
func _start_new(mode: String) -> void:
	if not _save.is_empty():
		var ok: bool = await UITheme.confirm(_overlay_layer, "Начать новую партию?",
			"Сохранённая партия будет перезаписана и потеряна.", "Начать новую", "Отмена")
		if not ok:
			return
		SaveManager.delete()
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
	var has_btn: bool = false
	for c in get_children():
		if c is VBoxContainer:
			for b in c.get_children():
				if b is Button and b.text == "Продолжить партию":
					has_btn = true
	if has_btn != (not _save.is_empty()):
		get_tree().reload_current_scene()

func _on_encyclopedia() -> void:
	_open_overlay(Encyclopedia.new())

func _on_rules() -> void:
	_open_overlay(RulesGuide.new())

func _on_settings() -> void:
	_open_overlay(SettingsPanel.new())
