@tool
extends Control
# Декоративные золотые линии и рамки HUD. Всё считается от размеров и положения узлов, без жёстких координат.

enum Kind { TITLE_LINE_LEFT, TITLE_LINE_RIGHT, TOP_BAR, BANNER, ACTION_BAR, PARCHMENT_EDGE }

@export var kind: Kind = Kind.TITLE_LINE_LEFT
## Узлы, силуэт которых повторяет рамка (кнопки верхней и нижней панели)
@export var targets: Array[NodePath] = []

const GOLD := Color("#E6B34A")
const GOLD_LIGHT := Color("#F9D87E")
const OUTLINE := Color("#060F1C")
const NAVY := Color("#0B2547")
const PARCHMENT := Color("#EED9AE")
const Capsule := preload("res://scripts/ui/hud_button.gd")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	for path in targets:
		var node := get_node_or_null(path) as Control
		if node != null:
			node.item_rect_changed.connect(queue_redraw)
	# контейнеры расставляют детей отложенно: перерисоваться после раскладки
	queue_redraw.call_deferred()

func _draw() -> void:
	match kind:
		Kind.TITLE_LINE_LEFT:
			_title_line(false)
		Kind.TITLE_LINE_RIGHT:
			_title_line(true)
		Kind.TOP_BAR:
			_top_bar()
		Kind.BANNER:
			var r := Rect2(Vector2.ZERO, size).grow(-8.0)
			var c := 13.0
			_gold_line(PackedVector2Array([
				r.position + Vector2(c, 0), Vector2(r.end.x - c, r.position.y), Vector2(r.end.x, r.position.y + c),
				r.end - Vector2(0, c), r.end - Vector2(c, 0), Vector2(r.position.x + c, r.end.y),
				Vector2(r.position.x, r.end.y - c), r.position + Vector2(0, c), r.position + Vector2(c, 0)]), 1.5, 3.0)
		Kind.ACTION_BAR:
			_action_bar()
		Kind.PARCHMENT_EDGE:
			_parchment_edge()

func _gold_line(points: PackedVector2Array, width: float = 3.0, outline: float = 7.0) -> void:
	draw_polyline(points, OUTLINE, outline, true)
	draw_polyline(points, GOLD, width, true)

func _title_line(mirrored: bool) -> void:
	var y := size.y / 2.0
	var tip := 0.0 if mirrored else size.x
	var dir := 1.0 if mirrored else -1.0
	_gold_line(PackedVector2Array([Vector2(tip + dir * 18.0, y), Vector2(size.x - tip, y)]))
	var center := Vector2(tip + dir * 10.0, y)
	var diamond := PackedVector2Array([center + Vector2(0, -8), center + Vector2(9, 0), center + Vector2(0, 8), center + Vector2(-9, 0)])
	draw_colored_polygon(diamond, GOLD_LIGHT)
	diamond.append(diamond[0])
	draw_polyline(diamond, OUTLINE, 2.0, true)

func _target_rect(index: int) -> Rect2:
	var node := get_node_or_null(targets[index]) as Control
	if node == null:
		return Rect2()
	return get_global_transform().affine_inverse() * node.get_global_rect()

# Линия под верхней панелью, плавно огибающая боковые кнопки
func _top_bar() -> void:
	if targets.size() < 2:
		return
	var a := _target_rect(0).grow(10.0)
	var b := _target_rect(1).grow(10.0)
	var base := size.y - 3.0
	var left := PackedVector2Array()
	var radius := a.size.y / 2.0
	# от нижней кромки слева, вокруг кнопки сверху и S-изгибом вниз к базовой линии
	for i in 25:
		var t := PI / 2.0 + PI * i / 24.0
		left.append(a.get_center() + Vector2(cos(t), sin(t)) * radius)
	var from := Vector2(a.get_center().x + 14.0, a.position.y)
	var to := Vector2(a.end.x + 70.0, base)
	for i in 25:
		var t := i / 24.0
		left.append(from.bezier_interpolate(from + Vector2(66, 0), to - Vector2(56, 0), to, t))
	var points := left.duplicate()
	var axis := a.get_center().x + b.get_center().x
	for i in range(left.size() - 1, -1, -1):
		points.append(Vector2(axis - left[i].x, left[i].y))
	_gold_line(points)

# Общая окантовка нижней панели: объединение силуэтов трёх кнопок и перемычки между ними
func _action_bar() -> void:
	if targets.size() < 3:
		return
	var left := _target_rect(0)
	var mid := _target_rect(1)
	var right := _target_rect(2)
	var band := Rect2(left.get_center().x, left.get_center().y - left.size.y * 0.4,
		right.get_center().x - left.get_center().x, left.size.y * 0.8)
	var outline := PackedVector2Array([band.position, Vector2(band.end.x, band.position.y), band.end, Vector2(band.position.x, band.end.y)])
	for r in [left.grow(14.0), mid.grow(13.0), right.grow(14.0)]:
		for merged in Geometry2D.merge_polygons(outline, Capsule.capsule(r)):
			if not Geometry2D.is_polygon_clockwise(merged):
				outline = merged
				break
	draw_colored_polygon(outline, NAVY)
	outline.append(outline[0])
	_gold_line(outline, 3.5, 8.0)

# Рваный пергаментный край поверх карты (только пока нет текстуры)
func _parchment_edge() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 # край не должен «дрожать» при перерисовке
	var outer := _torn(Rect2(Vector2.ZERO, size).grow(-4.0), 4.0, rng)
	var inner := _torn(Rect2(Vector2.ZERO, size).grow(-17.0), 3.0, rng)
	for i in outer.size():
		var j := (i + 1) % outer.size()
		for tri in [[outer[i], outer[j], inner[j]], [outer[i], inner[j], inner[i]]]:
			draw_primitive(PackedVector2Array(tri), PackedColorArray([PARCHMENT, PARCHMENT, PARCHMENT]), PackedVector2Array())
	outer.append(outer[0])
	inner.append(inner[0])
	draw_polyline(outer, OUTLINE, 3.0, true)
	draw_polyline(inner, Color("#5A3A1A"), 2.0, true)

func _torn(r: Rect2, jitter: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var points := PackedVector2Array()
	for side in 4:
		var from: Vector2 = corners[side]
		var to: Vector2 = corners[(side + 1) % 4]
		var normal := (to - from).normalized().orthogonal()
		# фиксированное число зубцов на сторону: внешний и внутренний контуры совпадают по индексам
		var count := 40 if side % 2 == 0 else 60
		for i in count:
			points.append(from.lerp(to, float(i) / count) + normal * rng.randf_range(-jitter, jitter))
	return points
