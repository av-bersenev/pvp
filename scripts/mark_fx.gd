class_name MarkFX
extends ArtifactFX
# «Метка Владыки»: знамя на клетке-цели, соперник под заклятием сам тяжело идёт к нему (PvP_Artifacts_Guide_05).
# Один эффект на всех героев: обычное перемещение героя в замедлении, наклон, тон и знак над головой.
# Ускорен вдвое по списку 24.12.2026: три клетки — около 4 с вместо 8.

const WALK_START: float = 1.55
const CELL_TIME: float = 0.55 # на клетку: тяжёлая походка
const TEMPO: float = 1.06 # весь показ, отдельно от общего ArtifactFX.PACE

var target: HeroActor
var steps: int = 0 # со знаком
var _from: Vector2
var _to: Vector2
var _lean: float = 0.0
var _arrive: float = 0.0 # когда герой дошёл
var _banner: Sprite2D
var _seal: Sprite2D
var _halo: Sprite2D
var _crest: Sprite2D

# Сколько герой идёт к знамени. Дым Джейн и прыжок Лжеричарда VII короче ходьбы: стоять и ждать им незачем
static func walk_time(hero: HeroActor, step_count: int) -> float:
	if hero.has_blink_move():
		return hero.blink_out_time() * TEMPO + 0.2
	if hero.has_leap_move():
		return HeroMoves.leap_time(step_count) * TEMPO + 0.15
	return CELL_TIME * absi(step_count)

# cells — центры клеток пути цели от текущей до конечной
func start(host: Node, heroes: Node, victim: HeroActor, cells: Array[Vector2], step_count: int) -> void:
	tempo = TEMPO
	setup(host, heroes, "lords_mark")
	target = victim
	steps = step_count
	_from = cells[0]
	_to = cells[cells.size() - 1]
	_lean = 0.12 * signf(cells[1].x - cells[0].x)
	var arrive: float = WALK_START + walk_time(victim, steps)
	_arrive = arrive
	duration = arrive + 1.05

	_seal = sprite(back, "fx/seal.png", 224.0, Vector2(112, 112), K)
	_halo = sprite(back, "fx/halo.png", 224.0, Vector2(112, 112), K)
	_banner = sprite(self, "art/banner.png", 369.0, Vector2(184, 389), 0.66 * K)
	_crest = sprite(self, "fx/crest.png", 176.0, Vector2(88, 88), K * 0.6)
	_seal.position = _to
	_halo.position = _to

	sound_at(0.03, "summon")
	sound_at(0.27, "drop")
	sound_at(0.692, "strike")
	at(0.70, func(): _flash("fx/strike.png", _to))
	sound_at(0.9, "bind")
	at(0.93, func(): _flash("fx/bind.png", _from + BODY))
	sound_at(1.02, "spell")
	# касания: два на клетку, звуки по кругу из восьми
	var contacts: int = int((arrive - WALK_START) / CELL_TIME * 2.0 + 0.01)
	for i in contacts:
		var t: float = WALK_START + 0.1 + CELL_TIME * 0.5 * i
		sound_at(t, "step_%d" % (i % 8 + 1))
		at(t, _dust)
	sound_at(arrive, "release")
	at(arrive, func():
		_flash("fx/release.png", _to + BODY)
		label(signed(steps), _to + HEAD + Vector2(0, -26), Color("#FFD27A")))
	_tick()

func _flash(file: String, at_pos: Vector2) -> void:
	burst(self, [file], 12, Vector2(480, 320), Vector2(240, 160), K, 0.53, at_pos)

func _dust() -> void:
	if target.state != HeroActor.State.RUN or target.has_flight_move():
		return # летящий, прыгающий и дымный герои не шагают
	burst(back, ["fx/step.png"], 12, Vector2(224, 128), Vector2(112, 72), K, 0.29, target.global_position + Vector2(0, HeroActor.FEET_Y))

func _tick() -> void:
	var arrive: float = _arrive
	set_dim(0.61, 0.0, 0.38, arrive + 0.1, arrive + 0.86)

	var drop: float = clampf((time - 0.32) / 0.38, 0.0, 1.0)
	_banner.position = _to + Vector2(0, -33.0 - 75.0 * (1.0 - drop * drop)) * K
	_banner.modulate.a = window(0.3, 0.42, arrive - 0.81, arrive - 0.22)
	for mark in [_seal, _halo]:
		mark.modulate.a = window(0.7, 0.9, arrive, arrive + 0.3)
	_halo.rotation = time * 0.58

	_crest.position = target.global_position + HEAD
	_crest.modulate.a = window(0.82, 1.2, arrive, arrive + 0.5)
	var spell: float = window(0.82, 1.2, arrive, arrive + 0.5)
	target.set_fx_tint(0.0, spell)
	var bow: float = window(0.91, WALK_START, arrive, arrive + 0.6)
	var sway: float = sin(time * 9.0) * 0.025 if time > WALK_START and time < arrive else 0.0
	target.set_fx_pose(Vector2.ZERO, _lean * bow + sway, 1.0 - 0.05 * bow)

func _cleanup() -> void:
	if is_instance_valid(target):
		target.clear_fx()

# --- показ на поле (HeroMoves.EFFECTS): фишку двигает сам показ, правила уже всё решили ---

static func carry(board: Node, p: PlayerState, from_step: int, to_step: int) -> void:
	var mark: Node = await tease(board, p, from_step, to_step)
	await board.moves.carried(p, from_step, to_step, walk_time(p.token.actor, to_step - from_step) / TEMPO, 0.8)
	if is_instance_valid(mark):
		await mark.wait_end()

# Печать ставится, герой ещё стоит
static func tease(board: Node, p: PlayerState, from_step: int, to_step: int) -> Node:
	var mark := MarkFX.new()
	mark.start(board, p.token.sprite.get_parent(), p.token.actor, HeroMoves.path(p, from_step, to_step), to_step - from_step)
	board.cam.lead_to((mark._from + mark._to) * 0.5 + BODY) # знамя и герой в кадре вместе, потом камера идёт за героем
	await mark.until(WALK_START)
	board.cam.lead_to(null)
	return mark
