@tool
extends Button
# Кнопка HUD: StyleBoxFlat из темы + второе золотое кольцо (круглые) или объёмный градиент (овальная).
# Дочерние узлы (иконка, подпись) опускаются на 2 px при нажатии.

@export var pill := false # овальная золотая кнопка «Бросить»

var _shift := 0.0

func _draw() -> void:
	var mode := get_draw_mode()
	var down := mode == DRAW_PRESSED or mode == DRAW_HOVER_PRESSED
	var shift := 2.0 if down else 0.0
	if shift != _shift:
		for child in get_children():
			if child is Control:
				child.position.y += shift - _shift
		_shift = shift
	var rect := Rect2(Vector2(0, shift), size)
	if pill:
		for child in get_children():
			child.modulate.a = 0.55 if disabled else 1.0
		_draw_pill(rect, mode)
	else:
		var color := Color("#6E6650") if disabled else Color("#E6B34A")
		var radius := minf(size.x, size.y) / 2.0
		draw_arc(rect.get_center(), radius - 10.0, 0, TAU, 64, color, 2.0, true)
		draw_arc(rect.get_center(), radius - 2.0, PI * 1.1, PI * 1.9, 32, Color("#F9D87E", 0.35 if disabled else 1.0), 2.0, true)

func _draw_pill(rect: Rect2, mode: DrawMode) -> void:
	var inner := rect.grow(-5.0)
	var points := capsule(inner)
	var top := Color("#F7C856")
	var bottom := Color("#D38B20")
	match mode:
		DRAW_HOVER:
			top = top.lightened(0.12)
			bottom = bottom.lightened(0.1)
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			top = top.darkened(0.12)
			bottom = bottom.darkened(0.12)
		DRAW_DISABLED:
			top = Color("#8D8368")
			bottom = Color("#625A45")
	var colors := PackedColorArray()
	for p in points:
		colors.append(top.lerp(bottom, clampf((p.y - inner.position.y) / inner.size.y, 0.0, 1.0)))
	draw_polygon(points, colors)
	var bevel := capsule(rect.grow(-9.0))
	bevel.append(bevel[0])
	draw_polyline(bevel, Color(1.0, 0.93, 0.62, 0.3 if disabled else 0.85), 2.5, true)

# Контур «таблетки», вписанной в прямоугольник (используется и окантовкой нижней панели)
static func capsule(r: Rect2, steps: int = 24) -> PackedVector2Array:
	var rad := r.size.y / 2.0
	var points := PackedVector2Array()
	for side in 2:
		var cx := r.end.x - rad if side == 0 else r.position.x + rad
		var from := -PI / 2.0 if side == 0 else PI / 2.0
		for i in steps + 1:
			var a := from + PI * i / steps
			points.append(Vector2(cx, r.position.y + rad) + Vector2(cos(a), sin(a)) * rad)
	return points
