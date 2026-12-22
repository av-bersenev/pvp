class_name CrownFX
extends RelicFX
# «Корона власти»: корона встаёт над соперником, цепи обвивают его от ног до груди, замок закрывается.

const S: float = CELL_D / 174.0

func _prepare() -> void:
	pace = [[0.0, 0.31], [0.55, 1.6], [0.7, 1.9], [1.4, 3.1], [1.8, 3.7], [2.3, 4.9]]
	at(3.1, strike)
	at(3.2, func(): say(I18n.t("fx.skip") % 2, foe_cell + HEAD + Vector2(0, -8), 0.5))

func _tick() -> void:
	set_dim(0.62, 0.31, 0.6, 3.9, 4.8)

func _chest() -> Vector2:
	return feet(foe_cell) + Vector2(0, -56)

func _chain(l: CanvasItem, sheet: String) -> void:
	var f: Vector2 = feet(foe_cell)
	var m := Transform2D(Vector2(36.0 / 112.0, 0) / 0.86, (f - _chest()) / (202.0 * 0.86), f)
	fr_matrix(l, sheet, floori((time - 1.9) * 18.0 + 0.00001), m)

func paint_back(l: CanvasItem) -> void:
	var f: Vector2 = feet(foe_cell)
	one(l, "seal", f, S, window(1.76, 1.92, 3.86, 4.57))
	one(l, "ring", foe_cell, S, window(1.83, 2.07, 4.3, 4.9))
	_chain(l, "chain_back")

func paint_front(l: CanvasItem) -> void:
	_chain(l, "chain_front")
	seq(l, "foot_light", 1.81, 20.0, feet(foe_cell), 1.333 * S)
	seq(l, "lock", 2.99, 16.0, _chest(), S * 1.1)
	seq(l, "click", 3.02, 20.0, _chest(), 1.515 * S)
	# корона: крупно посреди кадра, потом меньше и над головой
	var go: float = ramp(1.02, 1.6)
	var u: float = view_size().x / 900.0
	var pos: Vector2 = (view_center() + Vector2(0, 40.0 * (1.0 - ramp(0.31, 0.75)) - 40.0) * u).lerp(foe_cell + HEAD + Vector2(0, -10), go)
	var k: float = lerpf(u * (0.22 + 0.8 * ramp(0.31, 0.75)), 0.42 * S, go)
	var a: float = window(0.31, 0.6, 2.7, 3.1)
	var n: int = floori((time - 0.31) * 15.0)
	if n < 16:
		fr(l, "crown_large", n, pos, Vector2.ONE * k * 1.46, a)
	else:
		fr(l, "crown_small", n - 16, pos, Vector2.ONE * k * 2.94, a)
