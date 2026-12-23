class_name DragonFX
extends RelicFX
# Амулет «Двойной дракон»: огненный и ледяной драконы влетают в кубик, остаётся удвоенное число.
# data: raw — выпавшая грань, total — итог с модификатором, mod — модификатор.

func _init() -> void:
	shot = Shot.FLAT

func _prepare() -> void:
	pace = [[0.0, 1.5], [0.75, 2.5], [0.9, 2.62], [1.6, 3.4], [2.1, 4.2]]
	if data.has("shake"):
		at(2.5, data["shake"])
	if int(data.get("mod", 0)) != 0:
		at(2.75, func():
			var u: float = _u()
			say("(%+d) = %d" % [data["mod"], data["total"]], _center() + Vector2(0, 260) * u, u * 2.0))

func _u() -> float:
	return view_size().x / 1000.0

func _center() -> Vector2:
	return view_center() - Vector2(0, 60) * _u()

func _tick() -> void:
	set_dim(0.7, 1.5, 1.72, 3.6, 4.15)

func paint_front(l: CanvasItem) -> void:
	var u: float = _u()
	var c: Vector2 = _center()
	var raw: int = data["raw"]
	var fade: float = 1.0 - ramp(3.95, 4.2)
	seq(l, "dragons", 1.5, 24.0, c, 1.4286 * u)
	var a: float = ramp(1.5, 1.6) * (1.0 - ramp(2.55, 2.64))
	one(l, "halo", c, u, a)
	fr(l, "dice", raw - 1, c, Vector2.ONE * u * (1.03 + 0.05 * ramp(1.7, 2.5)) * (1.0 - ramp(2.58, 2.675)), a)
	seq(l, "impact", 2.3, 20.0, c, 2.8125 * u)
	if time >= 2.59:
		var pop: float = 0.3 + 0.7 * ramp(2.59, 2.74) + 0.25 * window(2.61, 2.77, 2.77, 3.0)
		fr(l, "number", raw - 1, c, Vector2.ONE * u * pop, ramp(2.59, 2.74) * fade)
		fr(l, "banner", raw + 1, c + Vector2(0, 190) * u, Vector2.ONE * u, ramp(2.6, 2.75) * fade)
