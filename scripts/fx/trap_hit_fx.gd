class_name TrapHitFX
extends RelicFX
# «Ловушка Джокера», срабатывание: из коробки на пружине вылетает перчатка. me — кто наступил.

const S: float = 93.0 / 273.0
const FLIP_X: float = 780.0 # правее этого коробка встаёт слева

func _init() -> void:
	hit_kind = Hit.HEAVY
	hits_me = true
	star_me = true

func look() -> Vector2:
	return Vector2(-22.0 if me_cell.x > FLIP_X else 22.0, -40)

func _prepare() -> void:
	pace = [[0.0, 0.0], [0.5, 0.567], [1.5, 1.9]]
	at(0.567, strike)

func _tick() -> void:
	set_dim(0.48, 0.0, 0.35, 1.46, 1.9)

func paint_back(l: CanvasItem) -> void:
	one(l, "ring", me_cell, CELL_D / 174.0 * (1.0 + 0.15 * sin(PI * clampf(time / 0.73, 0.0, 1.0))), 1.0 - ramp(0.7, 1.28))

func paint_front(l: CanvasItem) -> void:
	var side: float = -1.0 if me_cell.x > FLIP_X else 1.0 # коробка справа, у правого края — слева
	seq(l, "scatter", 0.0, 16.0, me_cell, 1.39 * S)
	seq(l, "punch", 0.0, 30.0, feet(me_cell), 1.19 * S, side)
	seq(l, "impact", 0.567, 15.0, feet(me_cell) + Vector2(side * 21, -217) * S, 1.136 * S, side)
