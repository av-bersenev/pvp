class_name UITheme
extends RefCounted
# Единая тема интерфейса в стиле HUD матча (tools/build_hud_theme.gd): тёмно-синий, золото, пергамент, serif.
# Здесь же общие безопасные зоны (вырез, Home Indicator) и центрирование окон.
# Все стили собираются кодом из StyleBoxFlat, чтобы не плодить .tres-файлы.

const NAVY := Color("#0B2547")
const NAVY_LIGHT := Color("#133563")
const NAVY_DARK := Color("#071933")
const OUTLINE := Color("#060F1C")
const CREAM := Color("#F7E5BC")
# Исторические имена: SLATE* — это фоны окон, теперь тёмно-синие
const SLATE := NAVY
const SLATE_LIGHT := NAVY_LIGHT
const SLATE_DARK := NAVY_DARK
const PARCHMENT := Color("#F3E4C6")
const PARCHMENT_DARK := Color("#EED9AE")
const INK := Color("#1C1206")
const GOLD := Color("#E6B34A")
const GOLD_LIGHT := Color("#F9D87E")
const GOLD_DARK := Color("#8A5812")
const SHADE := Color(0.024, 0.059, 0.11, 0.82) # полупрозрачный фон за модалками
const P1_COLOR := Color("#5C86FF")
const P2_COLOR := Color("#FF5C5C")
const P1_GLOW := Color("#14EEFF") # подсветка героя на карте
const P2_GLOW := Color("#FF3E1C")

# Имитация безопасной зоны для тестов: (слева, сверху, справа, снизу); отрицательный x — выключено
static var safe_area_override: Vector4 = Vector4(-1, -1, -1, -1)
static var _font: Font
static var _bold: Font
static var _symbols: Font
static var _emoji: SystemFont
static var _theme: Theme
static var _art_materials: Dictionary = {} # радиус скругления -> ShaderMaterial

const CARD_ICON_SIZE := 152.0

# Встроенный шрифт PT Serif (SIL OFL 1.1, assets/fonts/OFL.txt)
const FONT_REGULAR_PATH := "res://assets/fonts/PTSerif-Regular.ttf"
const FONT_BOLD_PATH := "res://assets/fonts/PTSerif-Bold.ttf"
# Значки ← → ▲ ▼ ♥ ≡: DejaVu Sans (свободная лицензия, assets/fonts/DejaVu-LICENSE.txt)
const SYMBOLS_PATH := "res://assets/fonts/DejaVuSans.ttf"

static func font() -> Font:
	if _font == null:
		_font = _load_bundled_font(FONT_REGULAR_PATH, false)
	return _font

static func bold_font() -> Font:
	if _bold == null:
		_bold = _load_bundled_font(FONT_BOLD_PATH, true)
	return _bold

# PT Serif с подстановками: в нём нет ← → ▲ ▼ ♥ ≡. Эти значки берём из встроенного DejaVu Sans
# (в браузере системных шрифтов нет); 🎲 и другие цветные эмодзи в тексте не используем.
static func _load_bundled_font(path: String, bold_fallback: bool) -> Font:
	var base: FontFile = load(path) as FontFile if ResourceLoader.exists(path) else null
	if base != null:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.fallbacks = [_symbol_fallback(), _emoji_fallback()]
		return fv
	var sys := SystemFont.new() # страховка, если файла нет
	sys.font_names = PackedStringArray(["Georgia", "Noto Serif", "Times New Roman", "serif"])
	if bold_fallback:
		sys.font_weight = 700
	return sys

static func _symbol_fallback() -> Font:
	if _symbols == null:
		if ResourceLoader.exists(SYMBOLS_PATH):
			_symbols = load(SYMBOLS_PATH) as Font
		else: # страховка, если файла нет
			var sys := SystemFont.new()
			sys.font_names = PackedStringArray(["Apple Symbols", "Noto Sans Symbols", "Noto Sans Symbols 2", "Segoe UI Symbol", "DejaVu Sans", "sans-serif"])
			_symbols = sys
	return _symbols

static func _emoji_fallback() -> SystemFont:
	if _emoji == null:
		_emoji = SystemFont.new()
		_emoji.font_names = PackedStringArray(["Apple Color Emoji", "Noto Color Emoji", "Segoe UI Emoji"])
	return _emoji

# Тема с общим шрифтом: наследуется всем содержимым окна
static func base_theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = font()
	return _theme

# Отступы безопасной зоны (слева, сверху, справа, снизу) в логических координатах viewport.
# На десктопе безопасная зона — это рабочий стол, её не учитываем.
static func safe_insets(node: Node) -> Vector4:
	if safe_area_override.x >= 0.0:
		return safe_area_override
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var window := Vector2(DisplayServer.window_get_size())
	if window.x <= 0 or window.y <= 0:
		return Vector4.ZERO
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var k: Vector2 = node.get_viewport().get_visible_rect().size / window
	return Vector4(maxf(safe.position.x, 0.0) * k.x, maxf(safe.position.y, 0.0) * k.y,
		maxf(window.x - safe.end.x, 0.0) * k.x, maxf(window.y - safe.end.y, 0.0) * k.y)

static func apply_safe_margins(margin: MarginContainer, node: Node, pad: Vector4 = Vector4.ZERO) -> void:
	var m: Vector4 = safe_insets(node) + pad
	margin.add_theme_constant_override("margin_left", int(m.x))
	margin.add_theme_constant_override("margin_top", int(m.y))
	margin.add_theme_constant_override("margin_right", int(m.z))
	margin.add_theme_constant_override("margin_bottom", int(m.w))

# Полноэкранный контейнер с отступами безопасной зоны, следит за размером viewport
class SafeMargin extends MarginContainer:
	var pad: Vector4

	func _init(padding: Vector4 = Vector4.ZERO) -> void:
		pad = padding
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		theme = UITheme.base_theme()
		set_anchors_preset(Control.PRESET_FULL_RECT)
		add_to_group("safe_area")

	func _enter_tree() -> void:
		get_viewport().size_changed.connect(refresh)
		refresh()

	func _exit_tree() -> void:
		get_viewport().size_changed.disconnect(refresh)

	func refresh() -> void:
		UITheme.apply_safe_margins(self, self, pad)

# Центрирует единственное окно: не шире и не выше доступного места.
# fill = true — окно занимает всю разрешённую высоту (под ScrollContainer), иначе по содержимому.
class CenterBox extends Container:
	var max_size: Vector2
	var fill: bool

	func _init(limit: Vector2, fill_height: bool) -> void:
		max_size = limit
		fill = fill_height
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN:
			return
		for c in get_children():
			var w: float = minf(max_size.x, size.x)
			var h: float = minf(max_size.y, size.y)
			if not fill:
				h = minf(c.get_combined_minimum_size().y, h)
			fit_child_in_rect(c, Rect2(((size - Vector2(w, h)) / 2.0).floor(), Vector2(w, h)))

# Окно по центру безопасной зоны. Возвращает панель (PanelContainer) без содержимого и стиля.
static func center_panel(overlay: Control, max_size: Vector2, fill: bool, pad: Vector4 = Vector4(30, 30, 30, 30)) -> PanelContainer:
	var margin := SafeMargin.new(pad)
	overlay.add_child(margin)
	var center := CenterBox.new(max_size, fill)
	margin.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	return panel

# Метки типа применения артефакта: ключ -> [текст, цвет]
const TAGS: Dictionary = {
	"turn": ["tag.turn", Color("#3F7D4E")],
	"kit": ["tag.kit", Color("#3E6FA8")],
	"mini": ["tag.mini", Color("#3E6FA8")],
	"skip": ["tag.skip", Color("#6B5B8C")],
	"dungeon": ["tag.dungeon", Color("#9B6B1E")],
	"roll": ["tag.roll", Color("#2F6E8A")],
	"react": ["tag.react", Color("#8A3B3B")],
	"passive": ["tag.passive", Color("#6B5B8C")],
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

# [подпись на текущем языке, цвет]
static func tag_info(key: String) -> Array:
	return [I18n.t(TAGS[key][0]), TAGS[key][1]]

# Панель окна: тёмно-синий фон, золотая рамка, тёмный контур
static func window_style() -> StyleBoxFlat:
	var s := box(NAVY, GOLD, 3, 20, Vector4(28, 28, 28, 28))
	s.shadow_color = Color(OUTLINE, 0.8)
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
static func style_button(b: Button, kind: String = "stone", font_size: int = 34) -> void:
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	var disabled: StyleBoxFlat
	var fc: Color = CREAM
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
		normal = box(NAVY, GOLD, 3, 12, m)
		hover = box(NAVY_LIGHT, GOLD_LIGHT, 3, 12, m)
		pressed = box(NAVY_DARK, GOLD_LIGHT, 3, 12, m)
		disabled = box(NAVY_DARK, Color("#3A4A66"), 2, 12, m)
	if kind == "view":
		# выбранная кнопка обзора подсвечена золотом (toggle_mode)
		var sel := box(GOLD_DARK, GOLD, 3, 12, m)
		b.add_theme_stylebox_override("hover_pressed", sel)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		pressed = sel
	for sb in [normal, hover, pressed, disabled]:
		sb.shadow_color = OUTLINE
		sb.shadow_size = 3
	b.add_theme_font_override("font", bold_font())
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
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func make_chip(text: String, color: Color, size: int = 24, font_color: Color = Color.WHITE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", chip_style(color))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(make_label(text, size, font_color, false))
	return p

# Метки типа применения артефакта по его полю use
static func artifact_tags(aid: String) -> Array:
	var a: Dictionary = GameData.ARTIFACTS[aid]
	var tags: Array = []
	for k in ["turn", "roll", "skip", "react", "passive"]:
		if k in a["use"]:
			tags.append(k)
	if a.get("dungeon_only", false):
		tags.append("dungeon")
	if GameData.is_kit(aid):
		tags.append("kit")
	if GameData.is_mini(aid):
		tags.append("mini")
	return tags

# Карточка выбора: пергамент + прозрачная кнопка поверх (hover/pressed/disabled).
# card = {title, subtitle, tags: Array[String], desc, hint, note, icon: Texture2D, icon_round: bool, icon_size: float, icon_bg: Color}
# icon может отсутствовать или быть null — тогда карточка без картинки
# interactive = false — информационная карточка без кнопки (энциклопедия, памятка)
static func make_card(card: Dictionary, disabled: bool, interactive: bool = true) -> PanelContainer:
	var root := PanelContainer.new()
	root.custom_minimum_size = Vector2(0, 220)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_stylebox_override("panel", card_style(disabled))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	# С иллюстрацией шапка идёт в ряд: картинка слева, название и метки справа; описание — на всю ширину
	var head: VBoxContainer = v
	var icon: Texture2D = card.get("icon")
	if icon != null:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		row.add_child(make_art(icon, card.get("icon_size", CARD_ICON_SIZE), card.get("icon_round", false), card.get("icon_bg", Color.TRANSPARENT)))
		head = VBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(head)
	head.add_child(make_label(card.get("title", ""), 38, INK))
	var sub: String = card.get("subtitle", "")
	if not sub.is_empty():
		head.add_child(make_label(sub, 28, GOLD_DARK))
	var tags: Array = card.get("tags", [])
	if not tags.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for t in tags:
			var info: Array = tag_info(t)
			flow.add_child(make_chip(info[0], info[1]))
		head.add_child(flow)
	var desc: String = card.get("desc", "")
	if not desc.is_empty():
		v.add_child(make_label(desc, 30, INK))
	var hint: String = card.get("hint", "")
	if not hint.is_empty():
		v.add_child(make_label(hint, 26, Color("#2F6B3A")))
	var note: String = card.get("note", "")
	if not note.is_empty():
		v.add_child(make_label(note, 26, Color("#8A2F2F")))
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

# Квадратная (или круглая) иллюстрация со скруглением и тонкой золотой рамкой
# bg — подложка под картинкой с прозрачным фоном
static func make_art(texture: Texture2D, side: float, round_shape: bool = false, bg: Color = Color.TRANSPARENT) -> TextureRect:
	var art := TextureRect.new()
	art.name = "Art"
	art.texture = texture
	art.custom_minimum_size = Vector2(side, side)
	art.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.material = art_material(0.5 if round_shape else 0.1)
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := box(Color.TRANSPARENT, GOLD_DARK, 3, int(side * (0.5 if round_shape else 0.1)))
	style.draw_center = false
	frame.add_theme_stylebox_override("panel", style)
	art.add_child(frame)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	if bg.a > 0.0:
		var back := Panel.new()
		back.show_behind_parent = true
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_theme_stylebox_override("panel", box(bg, Color.TRANSPARENT, 0, int(side * (0.5 if round_shape else 0.1))))
		art.add_child(back)
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
	return art

# Обрезка картинки по скруглённому квадрату; radius — доля стороны (0.5 — круг)
static func art_material(radius: float) -> ShaderMaterial:
	if not _art_materials.has(radius):
		var shader := Shader.new()
		shader.code = """shader_type canvas_item;
uniform float radius = 0.1;
void fragment() {
	vec2 d = max(abs(UV - vec2(0.5)) - vec2(0.5 - radius), vec2(0.0));
	COLOR.a *= 1.0 - smoothstep(radius - 0.008, radius, length(d));
}
"""
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("radius", radius)
		_art_materials[radius] = material
	return _art_materials[radius]

# Затемнённый полноэкранный фон окна (перехватывает нажатия)
static func make_overlay() -> ColorRect:
	var ov := ColorRect.new()
	ov.color = SHADE
	ov.position = Vector2.ZERO
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	return ov

# Окно по центру безопасной зоны. Возвращает контейнер для содержимого.
static func make_window(overlay: Control, max_size: Vector2, fill: bool = false) -> VBoxContainer:
	var panel := center_panel(overlay, max_size, fill)
	panel.add_theme_stylebox_override("panel", window_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	panel.add_child(vb)
	return vb

static func make_title(text: String) -> Label:
	var t := Label.new()
	t.text = text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_font_override("font", bold_font())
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

# Поле ввода в стиле окон: тёмное, золотая рамка, крупный золотой текст по центру
static func make_line_edit(placeholder: String, size: int = 64, height: float = 128.0) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.custom_minimum_size = Vector2(0, height)
	e.add_theme_font_override("font", bold_font())
	e.add_theme_font_size_override("font_size", size)
	e.add_theme_color_override("font_color", GOLD_LIGHT)
	e.add_theme_color_override("font_placeholder_color", Color(CREAM, 0.35))
	e.add_theme_color_override("caret_color", GOLD_LIGHT)
	e.add_theme_color_override("selection_color", Color(GOLD, 0.4))
	var m := Vector4(20, 14, 20, 14)
	e.add_theme_stylebox_override("normal", box(NAVY_DARK, GOLD_DARK, 3, 12, m))
	e.add_theme_stylebox_override("focus", box(NAVY_DARK, GOLD_LIGHT, 3, 12, m))
	e.add_theme_stylebox_override("read_only", box(NAVY_DARK, GOLD_DARK, 3, 12, m))
	return e

# Плашки из макета меню без надписей (tools/cut_button_text.gd): растягиваются как nine-patch, подпись рисует игра
const PLATE_GOLD: String = "res://assets/art/ui/menu/btn_gold.png"
const PLATE_NAVY: String = "res://assets/art/ui/menu/btn_navy.png"
const PLATE_GOLD_TEXT := Color("#2A1400")

# Кнопка на плашке. Выключенная приглушена, но остаётся в своём цвете
static func make_plate_button(text: String, gold: bool, size: int = 42, height: float = 116.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state in [["normal", Color.WHITE], ["hover", Color(1.12, 1.12, 1.12)], ["pressed", Color(0.75, 0.75, 0.75)], ["disabled", Color(0.62, 0.62, 0.66)]]:
		var sb := StyleBoxTexture.new()
		sb.texture = load(PLATE_GOLD if gold else PLATE_NAVY)
		sb.texture_margin_left = 70
		sb.texture_margin_right = 70
		sb.texture_margin_top = 28
		sb.texture_margin_bottom = 28
		sb.set_content_margin_all(0)
		sb.content_margin_left = 60
		sb.content_margin_right = 60
		sb.modulate_color = state[1]
		b.add_theme_stylebox_override(state[0], sb)
	var ink: Color = PLATE_GOLD_TEXT if gold else CREAM
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(key, ink)
	b.add_theme_color_override("font_disabled_color", Color(ink, 0.8))
	b.add_theme_font_override("font", bold_font())
	b.add_theme_font_size_override("font_size", size)
	return b

# Подтверждение: окно с вопросом и кнопками «да» / «отмена». Возвращает true, если нажали «да».
static func confirm(parent: Node, title: String, text: String, yes_text: String = "", no_text: String = "") -> bool:
	if yes_text.is_empty():
		yes_text = I18n.t("ui.yes")
	if no_text.is_empty():
		no_text = I18n.t("ui.cancel")
	var ov := make_overlay()
	ov.add_user_signal("answered", [{"name": "value", "type": TYPE_BOOL}])
	parent.add_child(ov)
	var vb := make_window(ov, Vector2(900, 1200))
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

# Цвет подсветки героя по цвету игрока
static func glow_color(player_color: Color) -> Color:
	return P1_GLOW if player_color.b > player_color.r else P2_GLOW
