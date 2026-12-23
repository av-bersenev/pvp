class_name TrapCastFX
extends RelicFX
# «Ловушка Джокера», расстановка: шут из коробки по очереди бросает две метки. data: cells — центры двух клеток.

const MARK: float = CELL_D / 174.0 # размер метки на клетке

func stage(_board: Node, _p: PlayerState, opp: PlayerState) -> void:
	data["cells"] = data["cells"].map(func(c): return opp.token.route[c])

func frame() -> Array:
	return data["cells"]

func _prepare() -> void:
	pace = [[0.0, 0.1], [0.45, 0.84], [0.85, 1.42], [1.35, 2.1], [1.7, 2.5]]

func _tick() -> void:
	set_dim(0.55, 0.1, 0.4, 2.0, 2.5)

func _box_k() -> float:
	return view_size().x / 900.0

func _base() -> Vector2:
	return view_center() + Vector2(0, view_size().y * 0.3)

func _arc(i: int, u: float) -> Vector2:
	var k: float = _box_k()
	var src: Vector2 = _base() + (Vector2(-80, -283) if i == 0 else Vector2(68, -283)) * k
	var dst: Vector2 = data["cells"][i]
	return src.lerp(dst, u) + (Vector2(-60, -120) if i == 0 else Vector2(90, -130)) * k * sin(PI * u)

func paint_front(l: CanvasItem) -> void:
	seq(l, "cast", 0.0, 15.0, _base(), 1.39 * _box_k())
	for i in 2:
		var dt: float = time - (0.84 + i * 0.58)
		if dt < 0.0:
			continue
		var u: float = 1.0 - pow(1.0 - clampf(dt / 0.6, 0.0, 1.0), 1.4)
		one(l, "ring", data["cells"][i], MARK, smoothstep(0.5, 0.65, dt))
		one(l, "token", _arc(i, u), lerpf(_box_k() * 0.6, MARK * 0.83, u), 1.0, TAU * u * (-1.0 if i == 0 else 1.0))
		seq(l, "scatter", 0.84 + i * 0.58 + 0.56, 16.0, data["cells"][i], 1.4 * MARK)
