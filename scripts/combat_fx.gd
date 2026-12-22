class_name CombatFX
extends Node2D
# Слой «CombatVFXLayer» поверх героев: короткие эффекты (вспышки, кольца, лучи, снаряды, пыль, салют).
# Каждый эффект — временный узел, который сам исчезает. В fast_mode (headless, автотест) ничего не создаётся.

var fast_mode: bool = false

class Shape extends Node2D:
	var kind: String = "flash"
	var color: Color = Color.WHITE
	var radius: float = 30.0
	var target: Vector2 = Vector2.ZERO
	var p: float = 0.0: # прогресс 0..1
		set(v):
			p = v
			queue_redraw()
	func _draw() -> void:
		var fade: float = 1.0 - p
		match kind:
			"flash":
				draw_circle(Vector2.ZERO, radius * (0.4 + 0.9 * p), Color(color, 0.55 * fade))
			"ring":
				draw_arc(Vector2.ZERO, radius * (0.3 + 1.2 * p), 0.0, TAU, 48, Color(color, fade), 5.0 * fade + 1.0, true)
			"dust":
				for i in 3:
					var a: float = PI + i * PI / 2.0 - PI / 4.0
					draw_circle(Vector2(cos(a) * 9.0 * p * 2.0, -sin(a) * 4.0 * p - 2.0 - 5.0 * p), 4.0 * fade, Color(color, 0.5 * fade))
			"burst":
				for i in 14:
					var a: float = TAU * i / 14.0 + radius
					var d: float = 12.0 + 55.0 * p * (0.6 + 0.4 * sin(i * 3.1))
					draw_circle(Vector2(cos(a), sin(a)) * d + Vector2(0, 40.0 * p * p), 3.5 * fade + 1.0, Color(color.lerp(Color.WHITE, 0.3 * (i % 2)), fade))
			"spiral":
				var pts2 := PackedVector2Array()
				for i in 30:
					var t: float = i / 29.0
					var a: float = t * TAU * 2.5 + p * TAU * 2.0
					pts2.append(Vector2(cos(a), sin(a)) * radius * (1.0 - t * 0.9) * (1.0 - p * 0.4))
				draw_polyline(pts2, Color(color, 0.9 * fade), 4.0, true)

func _spawn(kind: String, at: Vector2, color: Color, radius: float, duration: float, target: Vector2 = Vector2.ZERO) -> Shape:
	if fast_mode:
		return null
	var s := Shape.new()
	s.kind = kind
	s.color = color
	s.radius = radius
	s.target = target
	s.position = at
	add_child(s)
	var tw := s.create_tween()
	tw.tween_property(s, "p", 1.0, duration)
	tw.tween_callback(s.queue_free)
	return s

func flash(at: Vector2, color: Color, radius: float = 36.0, duration: float = 0.35) -> void:
	_spawn("flash", at, color, radius, duration)

func ring(at: Vector2, color: Color, radius: float = 60.0, duration: float = 0.5) -> void:
	_spawn("ring", at, color, radius, duration)

func dust(at: Vector2) -> void:
	_spawn("dust", at, Color("#E9D9B0"), 0.0, 0.3)

func burst(at: Vector2, color: Color, duration: float = 0.9) -> void:
	_spawn("burst", at, color, randf() * TAU, duration)

func spiral(at: Vector2, color: Color, radius: float = 40.0, duration: float = 0.55) -> void:
	_spawn("spiral", at, color, radius, duration)

# Золотой салют вокруг кубка финиша
func fireworks(at: Vector2) -> void:
	if fast_mode:
		return
	for i in 4:
		var tw := create_tween()
		tw.tween_interval(0.18 * i)
		tw.tween_callback(func(): burst(at + Vector2(randf_range(-40, 40), randf_range(-30, 20)), Color("#F9D87E") if i % 2 == 0 else Color("#FFB347"), 1.0))

# Количество живых эффектов (для тестов: после анимаций узлы не должны висеть)
func active_count() -> int:
	return get_child_count()
