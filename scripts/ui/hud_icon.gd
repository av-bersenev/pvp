@tool
extends TextureRect
# Слот под PNG-иконку. Пока texture пустая, рисуется процедурная заглушка.

enum Kind { MENU, GEAR, DIE, MAP, BAG, PLUS, MINUS, PERSON }

@export var kind: Kind = Kind.MENU:
	set(value):
		kind = value
		queue_redraw()

const GOLD := Color("#E6B34A")
const OUTLINE := Color("#060F1C")
const PARCHMENT := Color("#EED9AE")
const INK := Color("#1C1206")

func _draw() -> void:
	if texture != null:
		return
	# Все заглушки нарисованы в сетке 100×100 и масштабируются под слот
	var s := minf(size.x, size.y) / 100.0
	draw_set_transform((size - Vector2(100, 100) * s) / 2.0, 0.0, Vector2(s, s))
	match kind:
		Kind.MENU:
			for y in [22, 45, 68]:
				_rect(Rect2(14, y, 72, 11), GOLD)
		Kind.PLUS:
			_shape([Vector2(42, 14), Vector2(58, 14), Vector2(58, 42), Vector2(86, 42), Vector2(86, 58), Vector2(58, 58),
				Vector2(58, 86), Vector2(42, 86), Vector2(42, 58), Vector2(14, 58), Vector2(14, 42), Vector2(42, 42)], GOLD)
		Kind.MINUS:
			_rect(Rect2(14, 42, 72, 16), GOLD)
		Kind.GEAR:
			var points: Array = []
			for tooth in 8:
				for step in [[-0.30, 34], [-0.18, 47], [0.18, 47], [0.30, 34]]:
					var a: float = TAU * tooth / 8.0 + step[0]
					points.append(Vector2(50, 50) + Vector2(cos(a), sin(a)) * step[1])
			_shape(points, GOLD)
			draw_circle(Vector2(50, 50), 15, OUTLINE)
		Kind.DIE:
			_shape([Vector2(50, 4), Vector2(92, 24), Vector2(50, 44), Vector2(8, 24)], Color("#FFFDF5"))
			_shape([Vector2(8, 24), Vector2(50, 44), Vector2(50, 96), Vector2(8, 74)], Color("#E9E2CF"))
			_shape([Vector2(50, 44), Vector2(92, 24), Vector2(92, 74), Vector2(50, 96)], Color("#CFC6AE"))
			for p in [Vector2(50, 24), Vector2(19, 41), Vector2(29, 60), Vector2(39, 79), Vector2(62, 76), Vector2(80, 44)]:
				draw_circle(p, 5.5, INK)
		Kind.MAP:
			_shape([Vector2(14, 20), Vector2(38, 12), Vector2(62, 22), Vector2(88, 14), Vector2(86, 80),
				Vector2(62, 88), Vector2(38, 78), Vector2(12, 86)], PARCHMENT)
			draw_dashed_line(Vector2(24, 70), Vector2(48, 40), INK, 3.5, 7)
			draw_dashed_line(Vector2(48, 40), Vector2(70, 62), INK, 3.5, 7)
			_shape([Vector2(56, 40), Vector2(68, 22), Vector2(80, 40)], Color("#2E5C8A"))
			draw_circle(Vector2(72, 64), 6, Color("#B5372A"))
		Kind.BAG:
			_shape([Vector2(36, 30), Vector2(24, 10), Vector2(42, 16), Vector2(50, 8), Vector2(60, 16), Vector2(76, 10),
				Vector2(64, 30), Vector2(84, 52), Vector2(90, 76), Vector2(74, 92), Vector2(26, 92), Vector2(10, 76), Vector2(16, 52)], Color("#9A5B2A"))
			_rect(Rect2(32, 28, 36, 10), Color("#6B3A17"))
			_rect(Rect2(44, 34, 12, 36), GOLD)
		Kind.PERSON:
			_shape([Vector2(14, 98), Vector2(20, 72), Vector2(50, 60), Vector2(80, 72), Vector2(86, 98)], GOLD)
			draw_circle(Vector2(50, 38), 20, GOLD)

func _shape(points: Array, color: Color) -> void:
	var packed := PackedVector2Array(points)
	draw_colored_polygon(packed, color)
	packed.append(packed[0])
	draw_polyline(packed, OUTLINE, 3.5, true)

func _rect(r: Rect2, color: Color) -> void:
	_shape([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)], color)
