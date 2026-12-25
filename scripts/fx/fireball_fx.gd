class_name FireballFX
extends RelicFX
# «Огненный шар» (комплект художника от 25.12.2026): шар собирается над головой, летит, вспыхивает, соперник отлетает
# на свои клетки. Показ сам двигает фишку, правила уже всё решили. Время — секунды ролика художника.

const LAUNCH: float = 1.38
const HIT: float = 1.73
const KNOCK: float = 1.775
const LANDED: float = 2.53
const S: float = 93.0 / 280.0 # герой ролика → герой на карте
const CHEST: float = 48.0 # грудь соперника над серединой клетки, пиксели мира
const HOP: float = 32.0 # высота отлёта

var token: PlayerToken # кто отлетает
var cells: Array[Vector2] = [] # центры клеток отлёта, первая — где стоял
var _start: Vector2
var _led: bool = false

func _init() -> void:
	hit_kind = Hit.HEAVY

func _prepare() -> void:
	# полёт длиннее, если соперник далеко: камера должна успеть
	var fly: float = clampf(me_cell.distance_to(foe_cell) / 1000.0, HIT - LAUNCH, 0.9)
	pace = [[0.0, 0.18], [0.85, LAUNCH], [0.85 + fly, HIT], [1.65 + fly, LANDED], [2.15 + fly, 3.15]]
	_start = token.sprite.global_position
	Sfx.play(_host, "sorcery_curse", "summon") # своих звуков у шара пока нет
	at(LAUNCH, func(): _borrow("poison_arrow", "release"))
	at(HIT, func():
		_borrow("poison_arrow", "impact")
		strike())
	at(LANDED, func(): _borrow("diamond_arrow", "land"))
	at(2.25, func(): say(signed(1 - cells.size()), cells.back() + HEAD, 1.1, Color("#FFD34D")))

func _borrow(group: String, sound: String) -> void:
	if not _skipping:
		Sfx.play(_host, group, sound)

# Шар над головой стрелка: поднимается и чуть качается
func _over_head() -> Vector2:
	return me_cell + Vector2(0, -78.0) + Vector2.UP * 132.0 * S

func _tick() -> void:
	set_dim(0.62, 0.18, 0.68, 2.5, 3.1)
	var p: float = clampf((time - KNOCK) / (LANDED - KNOCK), 0.0, 1.0)
	if is_instance_valid(token.sprite) and p > 0.0:
		token.sprite.global_position = _along(1.0 - pow(1.0 - p, 1.76)) + (_start - cells[0]).lerp(token.offset, p)
		foe.set_fx_pose(Vector2(0, -HOP * sin(p * PI)), 0.0, 1.0)
	if not lead.is_valid() or _led:
		return
	if time < LAUNCH:
		lead.call(me_cell + Vector2(0, -70))
	elif time < HIT:
		lead.call(_ball(), 40.0)
	else:
		_led = true
		lead.call(null) # дальше камера снова за тем, кто отлетает

# Точка пути отлёта: u от 0 до 1 по клеткам
func _along(u: float) -> Vector2:
	var at_cell: float = u * (cells.size() - 1)
	var i: int = mini(floori(at_cell), cells.size() - 2)
	return cells[i].lerp(cells[i + 1], at_cell - i)

func _flight() -> float:
	var u: float = clampf((time - LAUNCH) / (HIT - LAUNCH), 0.0, 1.0)
	return 0.31 * u + 0.69 * u * u

func _ball() -> Vector2:
	var k: float = _flight()
	return _over_head().lerp(foe_cell + Vector2.UP * CHEST, k) + Vector2.UP * 27.0 * S * sin(PI * k)

func paint_front(l: CanvasItem) -> void:
	if time < LAUNCH:
		var from: Vector2 = _over_head() + Vector2.DOWN * S * (42.0 * (1.0 - smoothstep(0.18, 1.04, time)) + 4.0 * sin(time * 9.0))
		seq(l, "charge", 0.18, 30.0 / 1.2, from, S / 0.53)
	elif time < HIT:
		var way: Vector2 = _over_head() - (foe_cell + Vector2.UP * CHEST) + Vector2.DOWN * 27.0 * PI * S * cos(PI * _flight())
		fr(l, "flight", clampi(floori((time - LAUNCH) / (HIT - LAUNCH) * 12.0), 0, 11), _ball(), Vector2.ONE * S / 0.55, 1.0, way.angle())
	else:
		seq(l, "impact", HIT, 25.0 / 1.32, foe_cell + Vector2.UP * CHEST, S / 0.375)

func _cleanup() -> void:
	if is_instance_valid(foe):
		foe.clear_fx()

# --- показ на поле (HeroMoves.EFFECTS) ---
# Готовый к броску шар: летит в игрока victim, путь отлёта — path (одна клетка: бросок отменят)
static func aim(board: Node, victim: int, path: Array[Vector2]) -> FireballFX:
	var ball := FireballFX.new()
	ball.token = board.players[victim].token
	ball.foe = ball.token.actor
	ball.me = board.players[1 - victim].token.actor
	ball.me_cell = board.shows.hero_cell(1 - victim)
	ball.cells = path
	ball.foe_cell = path[0]
	ball.lead = board.cam.lead_to
	return ball

static func carry(board: Node, p: PlayerState, from_step: int, to_step: int) -> void:
	var ball: FireballFX = aim(board, board.players.find(p), HeroMoves.path(p, from_step, to_step))
	ball.hit = func():
		p.token.actor.play_hit(true)
		board.cam.shake(4.0)
	board.shows.current_relic = ball # тап пропускает показ
	ball.begin(board, p.token.sprite.get_parent(), "fireball")
	await ball.wait_end()
	board.shows.current_relic = null
	if not board.is_inside_tree():
		return
	p.token.sprite.global_position = p.token.route[to_step] + p.token.offset
	p.token.actor.play_idle()
