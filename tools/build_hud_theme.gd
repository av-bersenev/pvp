extends SceneTree
# Генератор темы игрового HUD: общие StyleBoxFlat и шрифты в assets/ui/hud_theme.tres.
# Запуск: Godot --headless --path . --script res://tools/build_hud_theme.gd

const NAVY := Color("#0B2547")
const GOLD := Color("#E6B34A")
const GOLD_LIGHT := Color("#F9D87E")
const GOLD_DARK := Color("#8A5812")
const OUTLINE := Color("#060F1C")
const CREAM := Color("#F7E5BC")
const SHADOW := Color("#050E1A")
const INK := Color("#1C1206")
const PARCHMENT := Color("#EED9AE")

func _init() -> void:
	var theme := Theme.new()
	var symbols: Font = load("res://assets/fonts/DejaVuSans.ttf") # значки ← → ▲ ▼ ♥ ≡, без системных шрифтов (так работает и в браузере)
	var emoji := SystemFont.new()
	emoji.font_names = PackedStringArray(["Apple Color Emoji", "Noto Color Emoji", "Segoe UI Emoji"])
	var fallbacks: Array[Font] = [symbols, emoji]
	var serif := _font("res://assets/fonts/PTSerif-Regular.ttf", fallbacks)
	var bold := _font("res://assets/fonts/PTSerif-Bold.ttf", fallbacks)
	theme.default_font = serif
	theme.default_font_size = 34

	theme.set_color("font_color", "Label", CREAM)
	theme.set_color("font_shadow_color", "Label", SHADOW)
	theme.set_constant("shadow_offset_x", "Label", 2)
	theme.set_constant("shadow_offset_y", "Label", 3)

	_label(theme, "HudTitle", bold, 44, CREAM, SHADOW)
	_label(theme, "HudRollText", bold, 42, INK, Color(1, 0.93, 0.65, 0.55))

	# Верхние кнопки: рамка дизайнера (tools/cut_hud_art.gd), надпись рисует игра
	theme.set_type_variation("HudPlateButton", "Button")
	for state in ["normal", "hover", "pressed", "disabled"]:
		var st := StyleBoxTexture.new()
		st.texture = load("res://assets/art/ui/hud/plate.png")
		st.set_texture_margin(SIDE_LEFT, 50)
		st.set_texture_margin(SIDE_RIGHT, 50)
		st.set_texture_margin(SIDE_TOP, 44)
		st.set_texture_margin(SIDE_BOTTOM, 44)
		st.content_margin_left = 26
		st.content_margin_right = 24
		st.content_margin_top = 8
		st.content_margin_bottom = 8
		st.modulate_color = {"hover": Color(1.2, 1.2, 1.2), "pressed": Color(0.75, 0.75, 0.75)}.get(state, Color.WHITE)
		theme.set_stylebox(state, "HudPlateButton", st)
	theme.set_stylebox("focus", "HudPlateButton", StyleBoxEmpty.new())
	theme.set_font("font", "HudPlateButton", bold)
	theme.set_font_size("font_size", "HudPlateButton", 34)
	theme.set_constant("h_separation", "HudPlateButton", 10)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		theme.set_color(state, "HudPlateButton", CREAM)

	var err := ResourceSaver.save(theme, "res://assets/ui/hud_theme.tres")
	print("hud_theme.tres: ", error_string(err))
	quit(err)

# PT Serif с подстановками для спецсимволов (так же, как UITheme._load_bundled_font)
func _font(path: String, fallbacks: Array[Font]) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = load(path)
	fv.fallbacks = fallbacks
	return fv

func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.corner_detail = 16
	s.shadow_color = OUTLINE
	s.shadow_size = 3
	return s

func _label(theme: Theme, type: String, font: Font, size: int, color: Color, shadow: Color) -> void:
	theme.set_type_variation(type, "Label")
	theme.set_font("font", type, font)
	theme.set_font_size("font_size", type, size)
	theme.set_color("font_color", type, color)
	theme.set_color("font_shadow_color", type, shadow)

func _buttons(theme: Theme, type: String, bg: Color, border: Color, width: int, radius: int) -> void:
	theme.set_type_variation(type, "Button")
	var normal := _box(bg, border, width, radius)
	var hover := _box(bg.lightened(0.08), GOLD_LIGHT, width, radius)
	var pressed := _box(bg.darkened(0.18), border.darkened(0.12), width, radius)
	pressed.expand_margin_top = -2.0 # нажатие: кнопка опускается на 2 px
	pressed.expand_margin_bottom = 2.0
	var disabled := _box(bg.lerp(Color("#3A4050"), 0.65), Color("#6E6650"), width, radius)
	theme.set_stylebox("normal", type, normal)
	theme.set_stylebox("hover", type, hover)
	theme.set_stylebox("pressed", type, pressed)
	theme.set_stylebox("hover_pressed", type, pressed)
	theme.set_stylebox("disabled", type, disabled)
	theme.set_stylebox("focus", type, StyleBoxEmpty.new())
