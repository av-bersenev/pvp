class_name TalismanFX
extends RelicFX
# «Талисман вождя»: талисман вселяется в чудище рядом с соперником, оно в багровом пламени бьёт.
# data: monster — центр чудища (Vector2), beast — его фигура, width — её ширина, attack — запустить его атаку.

const S: float = CELL_D / 138.0
var _from: Vector2
var _calm: float = 1.0 # масштаб чудища в покое
var _heroes: CanvasItem

func _init() -> void:
	hit_kind = Hit.HEAVY

func frame() -> Array:
	return [data["monster"], foe_cell]

func _prepare() -> void:
	pace = [[0.0, 0.05], [0.6, 0.75], [0.95, 1.15], [1.1, 1.44], [1.4, 2.55], [2.1, 3.5]]
	var m: Vector2 = data["monster"]
	_from = (m + foe_cell) * 0.5 + Vector2(0, -78)
	if is_instance_valid(data.get("beast")):
		_calm = data["beast"].scale.x
	_heroes = me.get_parent() if is_instance_valid(me) else null
	_lift(true)
	at(1.44, data["attack"])
	at(2.55, strike)

func _tick() -> void:
	set_dim(0.6, 0.05, 0.4, 2.9, 3.5)

# Чудище светлое, хотя поле темнеет: оно поднято над затемнением, герои — над чудищем, эффект — над всеми
func _lift(on: bool) -> void:
	var beast: Node2D = data.get("beast")
	if is_instance_valid(beast):
		beast.z_index = 1 if on else 0
	if is_instance_valid(_heroes):
		_heroes.z_index = 2 if on else 0
	z_index = 3 if on else 0

func _cleanup() -> void:
	_lift(false)

# Где сейчас чудище и во сколько раз оно выросло: в ударе пламя рвётся вперёд вместе с ним
func _beast_at() -> Vector2:
	return data["beast"].global_position if is_instance_valid(data.get("beast")) else data["monster"]

func _beast_k() -> float:
	var grow: float = data["beast"].scale.x / _calm if is_instance_valid(data.get("beast")) else 1.0
	return float(data.get("width", 160.0)) * grow

func paint_back(l: CanvasItem) -> void:
	one(l, "cell_ring", foe_cell, 0.65 * S, window(1.02, 1.44, 2.6, 3.0))
	var w: float = _beast_k()
	fr(l, "aura_back", _loop(), _beast_at() + Vector2(0, w * 0.2), Vector2.ONE * w / 400.0, window(1.02, 1.2, 2.84, 3.4))

func _loop() -> int:
	return maxi(0, floori((time - 1.025) * 15.0)) % 36

func paint_front(l: CanvasItem) -> void:
	var m: Vector2 = data["monster"]
	var w: float = _beast_k()
	fr(l, "aura_front", _loop(), _beast_at() + Vector2(0, w * 0.24), Vector2.ONE * w / 400.0, 0.85 * window(1.02, 1.2, 2.84, 3.4))
	var go: float = ramp(0.75, 1.12)
	var pos: Vector2 = _from.lerp(m, go) - Vector2(0, 18.0 * sin(PI * go))
	var k: float = S * lerpf(0.5 + 0.35 * ramp(0.05, 0.4), 0.2, go)
	var a: float = window(0.07, 0.3, 1.06, 1.16)
	one(l, "glow", pos, k * 2.0, a * 0.7, 0.0, Color("#62FFED").lerp(Color("#FF183B"), ramp(0.35, 0.65)))
	one(l, "talisman", pos, k, a)
	one(l, "eyes", pos, k * 0.735, a * ramp(0.4, 0.65))
	seq(l, "ignite", 1.1, 24.0, m, w / 420.0)
	seq(l, "impact", 2.52, 27.0, foe_cell + BODY, 0.8 * S)
