class_name DollFX
extends RelicFX
# «Кукла Вуду»: булавки входят в куклу и одновременно в соперника. Знак запрета над головой потом держит RelicStatus.

const BEATS: Array = [1.5, 2.3, 3.1]
const SOCKETS: Array = [Vector2(254, 472), Vector2(643, 440), Vector2(482, 148)]
const ROT: Array = [-2.37, -0.91, -1.26]
const HERO_ROT: Array = [-2.56, -0.56, -1.35]
const PINK := Color("#FF139A")
const H: float = 93.0 / 290.0 # булавки на герое

func _init() -> void:
	hit_kind = Hit.HEAVY

func stage(board: Node, _p: PlayerState, _opp: PlayerState) -> void:
	data["side"] = -1.0 if foe_cell.x > board.WORLD_W * 0.5 else 1.0

func look() -> Vector2: # рядом с героем — кукла
	return Vector2(38.0 * float(data["side"]), -40)

func _prepare() -> void:
	pace = [[0.0, 0.16], [0.4, 0.75], [0.8, 1.5], [1.15, 2.3], [1.5, 3.1], [1.8, 3.7], [2.3, 4.7]]
	at(3.1, strike)

func _tick() -> void:
	set_dim(0.7, 0.16, 0.6, 3.8, 4.65)

func paint_back(l: CanvasItem) -> void:
	var a: float = window(0.65, 1.32, 3.63, 4.33)
	one(l, "ground", feet(foe_cell), H, a)
	one(l, "glow", foe_cell + BODY, 1.28 * H, 0.5 * a, 0.0, Color("#9906FF"))

func _pin(l: CanvasItem, base: Transform2D, i: int, hero: bool, a: float) -> void:
	var dt: float = time - BEATS[i]
	if a <= 0.0 or dt < (0.0 if hero else -0.47):
		return
	var spin: float = 0.12 * sin(dt * 44.0) * exp(-dt * 11.0) if dt >= 0.0 else 0.0
	var angle: float = (HERO_ROT[i] if hero else ROT[i]) + spin
	var off: float = 0.0
	if dt < 0.0:
		off = 138.0 * (1.0 - pow(clampf(1.0 + dt / 0.23, 0.0, 1.0), 2.5)) + 38.0 * (1.0 - smoothstep(-0.47, -0.29, dt))
		a *= smoothstep(-0.47, -0.32, dt)
	fr_matrix(l, "pin", 0, base * Transform2D(angle, Vector2.from_angle(angle) * off).scaled_local(Vector2.ONE * (0.56 if hero else 0.93)), a)
	if dt >= 0.0:
		fr_matrix(l, "flash", floori(dt * 26.0), base.scaled_local(Vector2.ONE * (0.76 if hero else 1.23)), a)

func paint_front(l: CanvasItem) -> void:
	var gone: float = 1.0 - ramp(3.69, 4.04)
	for i in 3:
		var p: Vector2 = foe_cell + [Vector2(-11, -52), Vector2(12, -53), Vector2(0, -78)][i]
		_pin(l, Transform2D(0.0, p).scaled_local(Vector2.ONE * H), i, true, gone)
	# кукла рядом с героем, с той стороны, где больше места
	var a: float = window(0.2, 0.61, 3.73, 4.24)
	var lift: float = ramp(0.18, 0.67)
	var tilt: float = 0.022 * sin(time * 3.0) - 0.18 * (1.0 - lift)
	var kick: float = 0.0
	for i in 3:
		var dt: float = time - BEATS[i]
		if dt >= 0.0:
			var pop: float = sin(26.0 * dt) * exp(-9.0 * dt)
			tilt += [1.0, -1.0, 0.17][i] * 0.115 * pop
			kick += pop * 0.06
	var u: float = view_size().x / 1150.0
	var k: float = 0.54 * u * (0.36 + 0.64 * lift - 0.7 * ramp(3.69, 4.26) - kick)
	var side: float = data.get("side", 1.0)
	var c: Vector2 = view_center() + Vector2(side * 270.0, 20.0 + 54.0 * (1.0 - lift) + 8.0 * sin(time * 4.0)) * u
	if k <= 0.0:
		return
	one(l, "aura", c, 2.24 * k, a)
	var base := Transform2D(tilt, c).scaled_local(Vector2.ONE * k)
	fr_matrix(l, "doll", 0, base, a)
	one(l, "star", base * (Vector2(537, 246) - Vector2(447, 456)), k * (1.2 + 0.4 * sin(8.0 * time)), a, time)
	for i in 3:
		_pin(l, base.translated_local(SOCKETS[i] - Vector2(447, 456)), i, false, a)
