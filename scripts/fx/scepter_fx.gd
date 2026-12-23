class_name ScepterFX
extends RelicFX
# «Скипетр сновидений»: над полем встаёт кровавая луна и падает соперник на голову. Звёзды потом держит RelicStatus.

const SPIN: Dictionary = {"rays": 0.09, "disc": 0.0, "rings": 0.0, "diamonds": -0.18, "blades": 0.57, "crescents": -0.46, "core": 0.12}

func _init() -> void:
	hit_kind = Hit.HEAVY

func _prepare() -> void:
	pace = [[0.0, 0.1], [0.35, 0.5], [0.8, 1.25], [1.35, 1.98], [1.75, 2.6], [2.25, 3.05]]
	at(2.6, strike)

func _tick() -> void:
	set_dim(0.6, 0.1, 0.44, 2.61, 3.04)

func paint_front(l: CanvasItem) -> void:
	var size: Vector2 = view_size()
	var u: float = size.x / 900.0
	var c: Vector2 = view_center()
	var crystal: Vector2 = c + Vector2(0, (-91.0 - 134.0 * ramp(0.1, 0.7)) * u)
	one(l, "scepter", crystal, (0.61 + 0.39 * ramp(0.1, 0.5)) * u, window(0.1, 0.44, 1.09, 1.38))
	one(l, "shine", crystal, 0.9 * u, window(0.3, 0.5, 0.9, 1.1))
	veil(l, Color("#890011", 0.42 * window(0.8, 1.35, 2.1, 2.6)))
	var night: float = window(0.94, 1.46, 2.0, 2.5)
	one(l, "sky", c, maxf(size.x / 1440.0, size.y / 810.0) * 1.1, night)
	# луна растёт из кристалла, потом сжимается в голову соперника
	var fall: float = ramp(1.98, 2.6)
	var r: float = (31.0 * ramp(0.47, 0.8) + 340.0 * ramp(0.94, 1.6)) * (1.0 - fall)
	var at_pos: Vector2 = crystal.lerp(c, ramp(0.94, 1.6)).lerp(foe_cell + Vector2(0, -82), fall)
	var spin: float = 1.54 * time - 1.32 + 2.0 * fall
	var engraved: float = ramp(0.9, 1.3)
	if r > 1.0:
		one(l, "glow", at_pos, r / 200.0 * u)
		for part in SPIN:
			one(l, part, at_pos, r / 200.0 * u, 1.0 if part in ["disc", "core"] else engraved, spin * float(SPIN[part]))
	for i in 4:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var y: float = size.y * [-0.42, -0.28, 0.3, 0.43][i]
		fr(l, "cloud", 0, c + Vector2(side * size.x * 0.12 * (time - 1.4), y), Vector2(side, 1) * u * 1.35, night)
	seq(l, "impact", 2.5, 30.0, foe_cell + Vector2(0, -82), 0.4)
