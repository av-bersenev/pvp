class_name HelmFX
extends RelicFX
# «Шлем сомнений»: рубин из шлема перелетает от жертвы к сопернику, чудище бьёт уже его.
# me — тот, на кого напали; data: monster — центр чудища, attack — запустить его атаку.

const S: float = 93.0 / 189.0

func _init() -> void:
	hit_kind = Hit.HEAVY
	shot = Shot.LEAD
	star_me = true

func _prepare() -> void:
	pace = [[0.0, 0.2], [0.25, 0.82], [0.7, 1.39], [1.25, 2.05], [1.6, 2.6], [2.2, 3.6]]
	at(2.1, data["attack"])
	at(2.6, strike)

func _ruby(u: float) -> Vector2:
	var a: Vector2 = me_cell + HEAD + Vector2(14, -52) * S
	var b: Vector2 = foe_cell + HEAD + Vector2(0, -20) * S
	return a.lerp(b, u) + Vector2.UP * maxf(57.0 * S, a.distance_to(b) * 0.12) * sin(PI * u)

func _tick() -> void:
	set_dim(0.6, 0.2, 0.6, 2.8, 3.55)
	if lead.is_valid():
		var u: float = ramp(1.39, 2.0)
		lead.call((me_cell + Vector2(0, -60)).lerp(foe_cell + Vector2(0, -45), u))

func paint_back(l: CanvasItem) -> void:
	seq(l, "turn", 0.84, 16.0, data["monster"], 0.69 * S)

func paint_front(l: CanvasItem) -> void:
	one(l, "target", me_cell + BODY, 0.5 * S * (1.3 - 0.3 * ramp(0.2, 0.5)), window(0.2, 0.4, 0.75, 0.9))
	seq(l, "helmet", 0.825, 20.5, me_cell + HEAD + Vector2(0, -45) * S, 0.78 * S)
	var u: float = clampf((time - 1.39) / 0.655, 0.0, 1.0)
	var a: float = window(1.39, 1.45, 1.98, 2.08)
	for i in range(30, 0, -1):
		var v: float = u - 0.009 * i
		if v >= 0.0:
			one(l, "trail", _ruby(v), 0.6 * S * (1.0 - i / 31.0), a * (1.0 - i / 31.0))
	one(l, "ruby", _ruby(u), 0.5 * S, a, TAU * u)
	one(l, "target", foe_cell + BODY, 0.5 * S * (1.4 - 0.4 * ramp(1.95, 2.15)), window(1.95, 2.1, 2.5, 2.65))
	seq(l, "lock", 2.01, 32.0, foe_cell + BODY, 0.67 * S)
	seq(l, "impact", 2.57, 27.0, foe_cell + BODY, 0.8 * S)
