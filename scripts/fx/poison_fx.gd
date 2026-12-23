class_name PoisonFX
extends RelicFX
# «Отравленная стрела»: выстрел, раскрытая пасть черепа, укус. Шаг стрелка на +3 идёт после, обычным ходом.

const S: float = 93.0 / 170.0 * 0.9

func _init() -> void:
	hit_kind = Hit.HEAVY
	shot = Shot.LEAD

func _prepare() -> void:
	pace = [[0.0, 0.05], [0.4, 0.76], [0.62, 1.0], [0.95, 1.47], [1.1, 1.83], [1.25, 2.02], [1.55, 2.45], [2.05, 3.07]]
	for s in [[0.06, "summon"], [0.3, "draw"], [0.8, "release"], [1.0, "impact"], [1.1, "open"], [1.83, "bite"], [2.1, "poison"]]:
		sound_at(s[0], s[1])
	at(1.95, strike)

func _tip() -> Vector2:
	var a: Vector2 = me_cell + BODY
	var b: Vector2 = foe_cell + BODY
	var dir: Vector2 = (b - a).normalized()
	var rest: Vector2 = a + dir * (34.0 - 24.0 * ramp(0.26, 0.755))
	return rest.lerp(b - dir * 6.0, clampf((time - 0.8) / 0.2, 0.0, 1.0))

func _tick() -> void:
	set_dim(0.61, 0.02, 0.31, 2.5, 3.05)
	if lead.is_valid():
		lead.call(_tip() if time < 1.0 else foe_cell + Vector2(0, -44))
	var shut: float = ramp(1.83, 2.0)
	foe.modulate.a = 1.0 - ramp(1.9, 1.98) * (1.0 - ramp(2.58, 2.89))
	foe.set_fx_pose(Vector2.ZERO, 0.0, 1.0 - 0.2 * window(1.1, 1.4, 2.6, 2.89) - 0.2 * shut * (1.0 - ramp(2.6, 2.89)))
	foe.set_fx_tint(0.0, 0.0)

func paint_back(l: CanvasItem) -> void:
	var c: Vector2 = foe_cell + BODY
	seq(l, "mist", 1.0, 15.0, c, 2.0 * S)
	seq(l, "mouth", 32 / 30.0, 30.0, c, 1.25 * S)

func paint_front(l: CanvasItem) -> void:
	var c: Vector2 = foe_cell + BODY
	seq(l, "skull", 32 / 30.0, 30.0, c, S)
	seq(l, "impact", 1.0, 30.0, c, 1.333 * S)
	var dir: Vector2 = foe_cell - me_cell
	var flip: float = -1.0 if dir.x < 0.0 else 1.0
	fr(l, "projectile", floori(time * 30.0 - 3.0), _tip(), Vector2(flip, 1) * S * 0.8, 1.0, (dir * flip).angle())

func _cleanup() -> void:
	if is_instance_valid(foe):
		foe.modulate.a = 1.0
		foe.clear_fx()
