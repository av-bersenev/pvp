class_name InkPhrase
extends Control
# Одна рисованная надпись в стиле художника (InkFX, 23.12.2026): готовая картинка целиком или любые слова
# из кода — буквы со штриховкой, обрамлённые деталями тех же картинок (tools/cut_ink_fx.gd). Размеры — в пикселях рисунка.

const DIR: String = "res://assets/art/fx/ink_words/"
const LETTERS := preload("res://assets/shaders/ink_letters.gdshader")
const MAIN_PX: int = 104
const COMBO_PX: int = 54
const NAME_PX: int = 34
const MAX_TEXT: float = 620.0
const INK := Color("#080A14")
# цвета: верх, середина, низ, штрих, торец букв
const GOOD: Array = [Color("#C9FFC8"), Color("#5FD88C"), Color("#3FB274"), Color("#0F5A3C"), Color("#D9941F")]
const BAD: Array = [Color("#D6CBEE"), Color("#9A8BC0"), Color("#C9583F"), Color("#33234F"), Color("#C4260F")]
const GOLD: Array = [Color("#FFF0B0"), Color("#F0B03A"), Color("#C97A14"), Color("#7A3F05"), Color("#7A3F05")]

static var _font: FontVariation

# picture — готовый рисунок (null — собрать из слов); sign_of — хорошо (1), плохо (-1), просто событие (0)
func setup(who: String, who_color: Color, text: String, combo: String, sign_of: int, picture: String = "") -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var y: float = 0.0
	var parts: Array = [] # [узел, ширина, высота, y]
	if not text.is_empty() or not picture.is_empty():
		var name_line: Line = _line(who, NAME_PX, [who_color, who_color, who_color, who_color, INK], 0.0)
		parts.append([name_line, y])
		y += name_line.size.y
	if not picture.is_empty():
		var whole: TextureRect = _art(picture)
		parts.append([whole, y])
		y += whole.size.y
		_stack(parts, y)
		return
	var set_name: String = "bad" if sign_of < 0 else "good"
	var crest: TextureRect = _art(set_name + "_crest")
	var base: TextureRect = _art(set_name + "_base")
	var lines: Array[Line] = []
	parts.append([crest, y])
	y += crest.size.y - 16.0
	var letters_top: float = y
	if not combo.is_empty():
		var c: Line = _line(combo, COMBO_PX if not text.is_empty() else 84, GOLD, 5.0)
		parts.append([c, y])
		y += c.size.y - 6.0
		lines.append(c)
	if not text.is_empty():
		letters_top = y
		var face: Array = GOLD if sign_of == 0 else (GOOD if sign_of > 0 else BAD)
		var m: Line = _line(text, MAIN_PX, face, 10.0)
		parts.append([m, y])
		y += m.size.y - 4.0
		lines.append(m)
	y -= 14.0
	parts.append([base, y])
	y += base.size.y
	var wide: float = lines[-1].size.x
	_stack(parts, y, wide + 90.0)
	for side in [-1.0, 1.0]: # крылья по краям главной строки, буквы ложатся поверх
		var wing: TextureRect = _art(set_name + "_wing")
		wing.flip_h = side > 0.0
		var reach: float = wide * 0.5 + -16.0
		var x: float = size.x * 0.5 + side * (reach + wing.size.x * 0.5)
		wing.position = Vector2(x - wing.size.x * 0.5, letters_top + 10.0)
		add_child(wing)
		move_child(wing, 0)

func _stack(parts: Array, height: float, at_least: float = 0.0) -> void:
	size = Vector2(at_least, height)
	for p in parts:
		size.x = maxf(size.x, p[0].size.x)
	for p in parts:
		p[0].position = Vector2((size.x - p[0].size.x) * 0.5, p[1])
		add_child(p[0])
		if p[0] is TextureRect: # буквы поверх рамки
			move_child(p[0], 0)

func _art(file: String) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load(DIR + file + ".webp")
	r.size = r.texture.get_size()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _line(text: String, px: int, colors: Array, depth: float) -> Line:
	var l := Line.new()
	l.build(text, px, colors, depth)
	return l

static func font() -> Font:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = UITheme.bold_font()
		_font.variation_embolden = 0.7
	return _font

# Строка букв: чёрная обводка, торец снизу, лицо со штриховкой. Буквы чуть повёрнуты, как нарисованные от руки.
class Line extends Control:
	func build(text: String, px: int, colors: Array, depth: float) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f: Font = InkPhrase.font()
		var wide: float = _width(f, text, px)
		if wide > InkPhrase.MAX_TEXT:
			px = floori(px * InkPhrase.MAX_TEXT / wide)
			wide = _width(f, text, px)
		size = Vector2(wide + 24.0, px * 1.02 + depth)
		var edge: int = roundi(px * 0.21)
		for spec in [["ink", depth, edge, InkPhrase.INK], ["side", depth, roundi(px * 0.045), colors[4]], ["face", 0.0, 0, Color.WHITE]]:
			var layer := Letters.new()
			layer.name = spec[0]
			layer.text = text
			layer.px = px
			layer.depth = spec[1]
			layer.outline = spec[2]
			layer.color = spec[3]
			layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if spec[0] == "face":
				var mat := ShaderMaterial.new()
				mat.shader = InkPhrase.LETTERS
				mat.set_shader_parameter("top", colors[0])
				mat.set_shader_parameter("middle", colors[1])
				mat.set_shader_parameter("low", colors[2])
				mat.set_shader_parameter("ink", colors[3])
				mat.set_shader_parameter("height", px * 0.95)
				layer.material = mat
			add_child(layer)

	static func _width(f: Font, text: String, px: int) -> float:
		return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

class Letters extends Control:
	var text: String
	var px: int
	var depth: float
	var outline: int
	var color: Color

	func _draw() -> void:
		var f: Font = InkPhrase.font()
		var x: float = 12.0
		var base: float = px * 0.84
		for i in text.length():
			var w: float = f.get_string_size(text.substr(0, i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x - f.get_string_size(text.substr(0, i), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var tilt: float = sin(i * 2.3 + 0.7) * 0.03
			var drop: float = sin(i * 1.7) * px * 0.015
			var steps: int = ceili(depth / 2.0)
			for s in range(steps, -1, -1): # торец: та же буква, сдвинутая вниз
				var shift := Vector2(0, depth * s / maxf(steps, 1.0))
				draw_set_transform(Vector2(x + w * 0.5, base + drop) + shift, tilt)
				if outline > 0:
					draw_string_outline(f, Vector2(-w * 0.5, 0), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, outline, color)
				draw_string(f, Vector2(-w * 0.5, 0), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
			x += w
		draw_set_transform(Vector2.ZERO)
