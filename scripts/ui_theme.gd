class_name UITheme
extends RefCounted
# Единая фэнтези-тема интерфейса: тёмный сланец, пергамент, золото.
# Все стили собираются кодом из StyleBoxFlat, чтобы не плодить .tres-файлы.

const SLATE := Color("#1B1E28")
const SLATE_LIGHT := Color("#2A2F3F")
const SLATE_DARK := Color("#12141B")
const PARCHMENT := Color("#F3E4C6")
const PARCHMENT_DARK := Color("#E2CDA3")
const INK := Color("#2A1C0E")
const GOLD := Color("#D8A63A")
const GOLD_LIGHT := Color("#F0C766")
const GOLD_DARK := Color("#8F6A1E")
const SHADE := Color(0.106, 0.118, 0.157, 0.82) # полупрозрачный фон за модалками
const P1_COLOR := Color("#5C86FF")
const P2_COLOR := Color("#FF5C5C")

# Метки типа применения артефакта: ключ -> [текст, цвет]
const TAGS: Dictionary = {
	"turn": ["В свой ход", Color("#3F7D4E")],
	"react": ["Реакция в чужой ход", Color("#8A3B3B")],
	"after_roll": ["После броска", Color("#3C6EA5")],
	"passive": ["Пассивно", Color("#6B5B8C")],
}

static func box(bg: Color, border: Color = Color.TRANSPARENT, border_w: int = 0, radius: int = 10, margin: Vector4 = Vector4(16, 10, 16, 10)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin.x
	s.content_margin_top = margin.y
	s.content_margin_right = margin.z
	s.content_margin_bottom = margin.w
	s.anti_aliasing = true
	return s

# Панель окна: тёмный сланец с золотой рамкой
static func window_style() -> StyleBoxFlat:
	var s := box(SLATE, GOLD, 3, 12, Vector4(28, 28, 28, 28))
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 18
	return s

# Плашка заголовка
static func title_style() -> StyleBoxFlat:
	return box(SLATE_DARK, GOLD, 2, 10, Vector4(18, 12, 18, 12))

# Плашка-метка (статус игрока, тип артефакта)
static func chip_style(color: Color, radius: int = 8) -> StyleBoxFlat:
	return box(color, Color.TRANSPARENT, 0, radius, Vector4(10, 3, 10, 3))

static func card_style(disabled: bool = false) -> StyleBoxFlat:
	var c: Color = PARCHMENT_DARK if disabled else PARCHMENT
	return box(c, GOLD_DARK, 2, 12, Vector4(18, 14, 18, 14))

# Кнопка: kind = "gold" (главная), "stone" (обычная), "view" (переключатель обзора)
static func style_button(b: Button, kind: String = "stone", font_size: int = 28) -> void:
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	var disabled: StyleBoxFlat
	var fc: Color = PARCHMENT
	var fc_hover: Color = Color.WHITE
	var fc_dis: Color = Color(0.62, 0.6, 0.55)
	var m := Vector4(20, 14, 20, 14)
	if kind == "gold":
		normal = box(GOLD, GOLD_DARK, 3, 12, m)
		hover = box(GOLD_LIGHT, GOLD, 3, 12, m)
		pressed = box(GOLD_DARK, GOLD_LIGHT, 3, 12, m)
		disabled = box(Color("#4A4636"), Color("#5E573F"), 2, 12, m)
		fc = INK
		fc_hover = INK
	else:
		normal = box(SLATE, GOLD_DARK, 2, 12, m)
		hover = box(SLATE_LIGHT, GOLD, 2, 12, m)
		pressed = box(SLATE_DARK, GOLD_LIGHT, 3, 12, m)
		disabled = box(Color("#171922"), Color("#33364A"), 2, 12, m)
	if kind == "view":
		# выбранная кнопка обзора подсвечена золотом (toggle_mode)
		var sel := box(GOLD_DARK, GOLD, 3, 12, m)
		b.add_theme_stylebox_override("hover_pressed", sel)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		pressed = sel
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", fc)
	b.add_theme_color_override("font_hover_color", fc_hover)
	b.add_theme_color_override("font_focus_color", fc)
	if kind != "view":
		b.add_theme_color_override("font_pressed_color", fc_hover)
	b.add_theme_color_override("font_disabled_color", fc_dis)
	b.add_theme_font_size_override("font_size", font_size)

static func make_label(text: String, size: int, color: Color, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func make_chip(text: String, color: Color, size: int = 20, font_color: Color = Color.WHITE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", chip_style(color))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(make_label(text, size, font_color, false))
	return p

# Метки типа применения артефакта по его полю use
static func artifact_tags(use: Array) -> Array:
	var tags: Array = []
	for k in ["turn", "after_roll", "react"]:
		if k in use:
			tags.append(k)
	return tags

# Карточка выбора: пергамент + прозрачная кнопка поверх (hover/pressed/disabled).
# card = {title, subtitle, tags: Array[String], desc, note}
# interactive = false — информационная карточка без кнопки (энциклопедия, памятка)
static func make_card(card: Dictionary, disabled: bool, interactive: bool = true) -> PanelContainer:
	var root := PanelContainer.new()
	root.custom_minimum_size = Vector2(0, 200)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_stylebox_override("panel", card_style(disabled))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	v.add_child(make_label(card.get("title", ""), 30, INK))
	var sub: String = card.get("subtitle", "")
	if not sub.is_empty():
		v.add_child(make_label(sub, 22, GOLD_DARK))
	var tags: Array = card.get("tags", [])
	if not tags.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for t in tags:
			var info: Array = TAGS[t]
			flow.add_child(make_chip(info[0], info[1]))
		v.add_child(flow)
	var desc: String = card.get("desc", "")
	if not desc.is_empty():
		v.add_child(make_label(desc, 23, INK))
	var hint: String = card.get("hint", "")
	if not hint.is_empty():
		v.add_child(make_label(hint, 21, Color("#2F6B3A")))
	var note: String = card.get("note", "")
	if not note.is_empty():
		v.add_child(make_label(note, 21, Color("#8A2F2F")))
	if not interactive:
		return root
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.disabled = disabled
	btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("hover", box(Color(1, 0.85, 0.3, 0.12), GOLD, 4, 12))
	btn.add_theme_stylebox_override("pressed", box(Color(1, 0.7, 0.1, 0.3), GOLD_LIGHT, 4, 12))
	btn.add_theme_stylebox_override("disabled", box(Color(0.1, 0.1, 0.15, 0.35), Color.TRANSPARENT, 0, 12))
	root.add_child(btn)
	return root

# Затемнённый полноэкранный фон окна (перехватывает нажатия)
static func make_overlay() -> ColorRect:
	var ov := ColorRect.new()
	ov.color = SHADE
	ov.position = Vector2.ZERO
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	return ov

# Окно по центру экрана: сланец с золотой рамкой. Возвращает контейнер для содержимого.
static func make_window(overlay: Control, pos: Vector2, size: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.position = pos
	panel.size = size
	panel.add_theme_stylebox_override("panel", window_style())
	overlay.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	panel.add_child(vb)
	return vb

static func make_title(text: String) -> Label:
	var t := Label.new()
	t.text = text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_font_size_override("font_size", 36)
	t.add_theme_color_override("font_color", GOLD_LIGHT)
	t.add_theme_stylebox_override("normal", title_style())
	return t

static func make_button(text: String, kind: String = "stone", size: int = 30, height: float = 96.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.focus_mode = Control.FOCUS_NONE
	style_button(b, kind, size)
	return b

# Подтверждение: окно с вопросом и кнопками «да» / «отмена». Возвращает true, если нажали «да».
static func confirm(parent: Node, title: String, text: String, yes_text: String = "Да", no_text: String = "Отмена") -> bool:
	var ov := make_overlay()
	ov.add_user_signal("answered", [{"name": "value", "type": TYPE_BOOL}])
	parent.add_child(ov)
	var vb := make_window(ov, Vector2(90, 640), Vector2(900, 560))
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(make_title(title))
	var msg := make_label(text, 28, PARCHMENT)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(msg)
	var yes := make_button(yes_text, "gold", 32)
	yes.pressed.connect(func(): ov.emit_signal("answered", true))
	vb.add_child(yes)
	var no := make_button(no_text, "stone", 30)
	no.pressed.connect(func(): ov.emit_signal("answered", false))
	vb.add_child(no)
	var answer: bool = await Signal(ov, "answered")
	ov.queue_free()
	return answer
