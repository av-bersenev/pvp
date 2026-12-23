class_name ArrowFX
extends ArtifactFX
# «Алмазная стрела»: натяжение, выстрел, иней на цели, раскол льда и откат по клеткам (PvP_Artifacts_Guide_02).

const RELEASE: float = 0.767 # тетива отпущена
const HIT: float = 0.933 # попадание в ролике; у нас полёт длиннее (flight), всё после него сдвинуто на _late
const KNOCK_START: float = 1.45
const STEP: float = 0.38 # на клетку отката

var target: HeroActor
var steps: int = 0
var lead: Callable # камера: куда смотреть (точка, резкость), null — снова на героя
var flight: float = HIT - RELEASE # время полёта: зависит от расстояния, чтобы камера успевала за стрелой
var _late: float = 0.0
var _lead_done: bool = false
var _shooter: Vector2
var _from: Vector2 # клетка цели до выстрела
var _dir: Vector2 # от стрелка к цели
var _aim: Vector2 # где наконечник перед натяжением
var _arrow: Sprite2D
var _trail: Line2D
var _ice: Array[Sprite2D] = []

func hit_time() -> float:
	return HIT + _late

func knock_start() -> float:
	return KNOCK_START + _late

func arrive_time(step_count: int) -> float:
	return knock_start() + STEP * step_count

# cells — центры клеток отката от текущей до конечной; shooter — клетка стрелка
func start(host: Node, heroes: Node, victim: HeroActor, cells: Array[Vector2], shooter: Vector2) -> void:
	setup(host, heroes, "diamond_arrow")
	target = victim
	steps = cells.size() - 1
	_from = cells[0]
	var gap: Vector2 = _from - shooter
	_dir = gap.normalized() if gap.length() > 1.0 else Vector2.RIGHT
	_shooter = shooter
	flight = clampf(gap.length() / 1100.0, HIT - RELEASE, 0.9)
	_late = RELEASE + flight - HIT
	# наконечник — перед стрелком; вплотную к цели стрела всё равно появляется в полутора клетках от неё
	_aim = _from + BODY - _dir * maxf(gap.length() - CELL_D, CELL_D * 1.5)
	var arrive: float = arrive_time(steps)
	duration = arrive + 1.0

	_trail = Line2D.new()
	_trail.texture = load(path_of("fx/trail.png"))
	_trail.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	_trail.width = CELL_D * 0.4
	add_child(_trail)
	_arrow = sprite(self, "art/arrow.png", 375.0, Vector2(352, 49), 0.627 * K * 1.2)
	_arrow.rotation = _dir.angle() + deg_to_rad(45.3)
	for spec in [[back, "fx/back.png"], [self, "fx/front.png"]]:
		var crystals: Sprite2D = sprite(spec[0], spec[1], 340.0, Vector2(170, 255), HERO_K * 1.2)
		crystals.visible = false
		_ice.append(crystals)

	sound_at(0.03, "summon")
	sound_at(0.18, "pull")
	sound_at(0.765, "release")
	at(hit_time(), _on_hit)
	sound_at(1.006 + _late, "frost")
	at(1.435 + _late, _break.bind(_from, 0.68, 1.0))
	sound_at(1.435 + _late, "break")
	for i in range(1, steps + 1):
		sound_at(knock_start() + STEP * i, "land")
	sound_at(arrive - 0.035, "thaw")
	at(arrive - 0.05, _break.bind(cells[steps], 0.61, 0.84))
	sound_at(arrive + 0.01, "end")
	at(arrive, func(): label(signed(-steps), cells[steps] + HEAD, Color("#A9FAFF")))
	_tick()

func _on_hit() -> void:
	_sound("hit")
	burst(self, ["fx/hit_4x3.png"], 12, Vector2(512, 512), Vector2(256, 256), K * 0.5 * 1.4, 0.6, _from + BODY)
	target.play_hit()

func _break(at_cell: Vector2, seconds: float, size: float) -> void:
	burst(self, ["fx/break_4x3.png"], 12, Vector2(512, 512), Vector2(256, 256), K * 0.5 * 1.4 * size, seconds, at_cell + BODY)

func _tick() -> void:
	var arrive: float = arrive_time(steps)
	set_dim(0.52, 0.0, 0.29, arrive + 0.15, arrive + 0.6)

	var pull: float = 112.0 * K * ramp(0.18, 0.67)
	var tip: Vector2 = _aim - _dir * pull
	var hit: float = hit_time()
	var path: float = clampf((time - RELEASE) / flight, 0.0, 1.0)
	_arrow.position = tip.lerp(_from + BODY, path)
	_lead_camera(path)
	_arrow.scale = Vector2.ONE * float(_arrow.get_meta("base_scale")) * lerpf(0.8, 1.0, ramp(0.0, 0.22))
	_arrow.modulate.a = ramp(0.0, 0.22) * (1.0 if time < hit else 0.0)
	if path > 0.0: # хвост не длиннее пяти клеток
		_trail.points = PackedVector2Array([_arrow.position - _dir * minf(tip.distance_to(_arrow.position), CELL_D * 5.0), _arrow.position])
	_trail.modulate.a = 1.0 - ramp(hit, hit + 0.3)

	# иней на фигуре и кристаллы вокруг
	var frost: float = window(hit, hit + 0.28, arrive - 0.2, arrive + 0.07)
	target.set_fx_tint(frost, 0.0)
	var grow: float = window(0.953 + _late, 1.183 + _late, 1.47 + _late, 1.63 + _late)
	for crystals in _ice:
		crystals.visible = grow > 0.01
		crystals.position = _from + Vector2(0, 8)
		var base: float = crystals.get_meta("base_scale")
		crystals.scale = Vector2(base, base * grow)
		crystals.modulate.a = grow

# Камера: стрелок до выстрела, стрела в полёте, потом снова герой, в которого попали
func _lead_camera(path: float) -> void:
	if not lead.is_valid() or _lead_done:
		return
	if path <= 0.0:
		lead.call(_shooter.lerp(_aim, 0.5))
	elif path < 1.0:
		lead.call(_arrow.position, 40.0)
	else:
		_lead_done = true
		lead.call(null)

func _cleanup() -> void:
	if is_instance_valid(target):
		target.clear_fx()

# --- показ на поле (HeroMoves.EFFECTS): фишку двигает сам показ, правила уже всё решили ---

static func carry(board: Node, p: PlayerState, from_step: int, to_step: int) -> void:
	var direction: int = 1 if to_step > from_step else -1
	var arrow := ArrowFX.new()
	var shooter: PlayerState = board.players[1 - board.players.find(p)]
	arrow.lead = board.cam.lead_to
	arrow.start(board, p.token.sprite.get_parent(), p.token.actor, HeroMoves.path(p, from_step, to_step), shooter.token.route[shooter.step])
	await arrow.until(arrow.knock_start())
	# откат: герой не разворачивается, подскакивает на каждой клетке
	for i in range(from_step + direction, to_step + direction, direction):
		p.token.actor.step_hop(STEP / PACE)
		var tween := board.create_tween()
		tween.tween_property(p.token.sprite, "global_position", p.token.route[i] + p.token.offset, STEP / PACE)
		await tween.finished
	if is_instance_valid(arrow):
		await arrow.wait_end()
	p.token.actor.play_idle()
