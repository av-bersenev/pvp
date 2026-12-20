class_name ArrowFX
extends ArtifactFX
# «Алмазная стрела»: натяжение, выстрел, иней на цели, раскол льда и откат по клеткам (PvP_Artifacts_Guide_02).

const HIT: float = 0.933
const KNOCK_START: float = 1.45
const STEP: float = 0.38 # на клетку отката

var target: HeroActor
var steps: int = 0
var _from: Vector2 # клетка цели до выстрела
var _dir: Vector2 # от стрелка к цели
var _aim: Vector2 # где наконечник перед натяжением
var _arrow: Sprite2D
var _trail: Line2D
var _ice: Array[Sprite2D] = []

static func arrive_time(step_count: int) -> float:
	return KNOCK_START + STEP * step_count

# cells — центры клеток отката от текущей до конечной; shooter — клетка стрелка
func start(host: Node, heroes: Node, victim: HeroActor, cells: Array[Vector2], shooter: Vector2) -> void:
	setup(host, heroes, "diamond_arrow")
	target = victim
	steps = cells.size() - 1
	_from = cells[0]
	var gap: Vector2 = _from - shooter
	_dir = gap.normalized() if gap.length() > 1.0 else Vector2.RIGHT
	# стрелок может быть далеко за краем кадра: стрела появляется не дальше четырёх клеток от цели
	_aim = _from + BODY - _dir * clampf(gap.length() - CELL_D * 0.5, CELL_D * 1.5, CELL_D * 4.0)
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
	at(HIT, _on_hit)
	sound_at(1.006, "frost")
	at(1.435, _break.bind(_from, 0.68, 1.0))
	sound_at(1.435, "break")
	for i in range(1, steps + 1):
		sound_at(KNOCK_START + STEP * i, "land")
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
	var flight: float = clampf((time - 0.767) / (HIT - 0.767), 0.0, 1.0)
	_arrow.position = tip.lerp(_from + BODY, flight)
	_arrow.scale = Vector2.ONE * float(_arrow.get_meta("base_scale")) * lerpf(0.8, 1.0, ramp(0.0, 0.22))
	_arrow.modulate.a = ramp(0.0, 0.22) * (1.0 if time < HIT else 0.0)
	if flight > 0.0:
		_trail.points = PackedVector2Array([tip, _arrow.position])
	_trail.modulate.a = 1.0 - ramp(HIT, HIT + 0.3)

	# иней на фигуре и кристаллы вокруг
	var frost: float = window(HIT, HIT + 0.28, arrive - 0.2, arrive + 0.07)
	target.set_fx_tint(frost, 0.0)
	var grow: float = window(0.953, 1.183, 1.47, 1.63)
	for crystals in _ice:
		crystals.visible = grow > 0.01
		crystals.position = _from + Vector2(0, 8)
		var base: float = crystals.get_meta("base_scale")
		crystals.scale = Vector2(base, base * grow)
		crystals.modulate.a = grow

func _cleanup() -> void:
	if is_instance_valid(target):
		target.clear_fx()
