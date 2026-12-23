class_name HarpoonFX
extends RelicFX
# «Гарпун клана Ветвей»: лоза хватает соперника, герои на рывке меняются местами. Фишки двигает эффект через data.pose(кто, точка).

const S: float = CELL_D / 174.0 * 1.15
const GREEN := Color("#8DFF13")
const GOLD := Color("#FFBC34")

func _init() -> void:
	hit_kind = Hit.LIGHT
	star_me = true

func stage(_board: Node, p: PlayerState, opp: PlayerState) -> void:
	data["pose"] = func(mine: bool, pos: Vector2):
		var who: PlayerState = p if mine else opp
		who.token.sprite.global_position = pos + who.token.offset
	for who in [p, opp]:
		var dx: float = (foe_cell.x - me_cell.x) * (1.0 if who == p else -1.0)
		if absf(dx) > 0.5:
			who.token.actor.set_facing(dx < 0.0)

func frame() -> Array:
	return [me_cell, foe_cell]

# Точные места после показа; a и b — клетки игрока и соперника до обмена. Обмен отменён — остаются на своих
static func settle(p: PlayerState, opp: PlayerState, d: Dictionary) -> void:
	var halt: bool = d.get("halt", false)
	p.token.sprite.global_position = p.token.route[d["a" if halt else "b"]] + p.token.offset
	opp.token.sprite.global_position = opp.token.route[d["b" if halt else "a"]] + opp.token.offset

func _prepare() -> void:
	pace = [[0.0, 0.17], [0.55, 1.5], [0.75, 1.75], [1.1, 2.45], [1.65, 3.35], [2.2, 4.5]]
	at(1.75, strike)

func _p() -> float:
	return clampf((time - 2.45) / 0.9, 0.0, 1.0)

func _caster() -> Vector2:
	var p: float = _p()
	return me_cell.lerp(foe_cell, p * p / 0.8 if p < 0.8 else 1.0 - (1.0 - p) * (1.0 - p) / 0.2)

func _target() -> Vector2:
	var u: float = smoothstep(0.11, 1.0, _p())
	var d: Vector2 = (foe_cell - me_cell).normalized()
	var side := Vector2(d.y, -d.x)
	if side.y > 0.0:
		side = -side
	return foe_cell.lerp(me_cell, u) + side * 38.0 * S * sin(PI * u)

func _tick() -> void:
	set_dim(0.66, 0.17, 0.52, 3.3, 4.2)
	data["pose"].call(true, _caster())
	data["pose"].call(false, _target())

func _wrap(l: CanvasItem, sheet: String) -> void:
	seq(l, sheet, 1.74, 20.0, _target() + BODY, S)

func paint_back(l: CanvasItem) -> void:
	var d: Vector2 = foe_cell - me_cell
	for i in 2:
		var here: Vector2 = feet(_caster() if i == 0 else _target())
		var flip: float = signf(d.x) if d.x != 0.0 else 1.0
		var angle: float = (d * flip).angle()
		if i == 1:
			flip = -flip
		one(l, "glow", feet(me_cell if i == 0 else foe_cell), 1.1 * S, 0.7 * window(1.73, 2.38, 3.27, 3.88), 0.0, GOLD if i == 0 else GREEN)
		fr(l, "gold_streak" if i == 0 else "green_streak", floori((time - 2.594) * 24.0), here + Vector2(0, -20),
			Vector2(flip * clampf(d.length() / (514.0 * S), 0.38, 1.25), 1) * S, 1.0, angle)
	_wrap(l, "wrap_back")

func paint_front(l: CanvasItem) -> void:
	_wrap(l, "wrap_front")
	_weapon(l)
	for pos in [me_cell, foe_cell]:
		seq(l, "leaves", 2.45, 20.0, feet(pos) + Vector2(0, -8), S)
		seq(l, "flash", 3.34, 20.0, feet(pos) + Vector2(0, -7), 0.95 * S)

func _weapon(l: CanvasItem) -> void:
	if time > 2.65:
		return
	var start: Vector2 = me_cell + BODY
	var target: Vector2 = foe_cell + BODY
	var gap: float = start.distance_to(target)
	if gap < 0.01:
		return
	var d: Vector2 = (target - start) / gap
	var face: float = 1.0 if d.x >= 0.0 else -1.0
	var heading: float = (d * face).angle()
	var k: float = minf(S, gap / 430.0) * 1.3
	var up: float = ramp(0.18, 0.58)
	var aim: float = ramp(0.85, 1.31)
	var charge: float = ramp(1.22, 1.5)
	var recoil: float = window(1.5, 1.57, 1.57, 1.77)
	var intro: Vector2 = (me_cell + foe_cell) * 0.5 + Vector2(66.0 * face, -250.0 + 91.0 * (1.0 - up)) * S
	var muzzle: Vector2 = intro.lerp(start + d * (120.0 - 30.0 * charge - 23.0 * recoil) * k, aim)
	var size: float = lerpf((0.22 + 0.33 * up) * S, 0.265 * k, aim)
	var rot: float = heading * aim + face * (0.07 + 0.452 * aim - 0.1 * recoil)
	var a: float = window(0.17, 0.48, 2.24, 2.53)
	var sc: Vector2 = Vector2(-face, 1) * size
	if time < 1.5:
		one(l, "glow", muzzle, 2.4 * S, a * (1.0 - aim) * 0.4, 0.0, GREEN)
		fr(l, "harpoon", 0, muzzle, sc, a, rot)
		return
	var fly: float = clampf((time - 1.5) / 0.25, 0.0, 1.0)
	var fade: float = ramp(1.75, 1.98)
	var dart: Vector2 = muzzle.lerp(target - d * 20.0 * k, pow(fly, 1.3))
	var line: Vector2 = dart - muzzle
	if line.length() > 1.0:
		fr(l, "vine", mini(19, floori((time - 1.5) * 20.0)), muzzle, Vector2(line.length() / 336.0, k), window(1.5, 1.55, 2.41, 2.61), line.angle())
	fr(l, "barrel", 0, muzzle, sc, a, rot)
	fr(l, "point", 0, dart, Vector2(-face, 1) * 0.265 * k, 1.0 - fade, heading + face * 0.522)
	seq(l, "flash", 1.5, 20.0, muzzle, 0.8 * k)
	seq(l, "flash", 1.75, 20.0, target, 1.42 * k)
