class_name HeroMoves
extends RefCounted
# Как герои двигаются по полю: шаг, прыжок, полёт, дым, меч и показ перемещений артефактами.
# Правил не знает: конечная клетка уже решена. Показы не вызываются в быстром режиме.

var board: Node2D # game_board.gd

const WALK_STEP: float = 0.13 # секунд на клетку бега

func _init(p_board: Node2D) -> void:
	board = p_board

# Плавная ходьба по клеткам от from_step до to_step (вперёд или назад)
func walk(p: PlayerState, from_step: int, to_step: int) -> void:
	if from_step == to_step:
		return
	if p.token.actor.has_blink_move():
		await blink(p, to_step)
		return
	if p.token.actor.has_leap_move():
		await leap(p, from_step, to_step)
		return
	var direction: int = 1 if to_step > from_step else -1
	if p.token.actor.has_flight_move():
		await fly(p, from_step, to_step, direction)
		return
	var tween := board.create_tween()
	var prev: int = from_step
	p.token.actor.play_run()
	for idx in range(from_step + direction, to_step + direction, direction):
		tween.tween_callback(walk_step_fx.bind(p, p.token.route[prev], p.token.route[idx]))
		tween.tween_property(p.token.sprite, "global_position", p.token.route[idx] + p.token.offset, WALK_STEP)
		prev = idx
	await tween.finished
	p.token.actor.play_idle()

# Артефакты, которые двигают героя своим эффектом. У каждого класса: carry — показать и передвинуть фишку,
# tease — только начало, если артефакт отменят (стрелу отменяют в полёте, её показывает BoardShows.attempt)
const EFFECTS: Dictionary = {
	"sword_of_honor": preload("res://scripts/sword_fx.gd"), "diamond_arrow": preload("res://scripts/arrow_fx.gd"),
	"lords_mark": preload("res://scripts/mark_fx.gd"), "portal_scroll": preload("res://scripts/scroll_fx.gd"),
	"fireball": preload("res://scripts/fx/fireball_fx.gd"),
}

func by_artifact(effect_id: String, player_idx: int, from_step: int, to_step: int) -> void:
	if EFFECTS.has(effect_id):
		await EFFECTS[effect_id].carry(board, board.players[player_idx], from_step, to_step)
	else:
		await walk(board.players[player_idx], from_step, to_step)

# Герой проходит путь внутри показа артефакта за seconds секунд, каждый по-своему: бегом, полётом, дымом Джейн, прыжком
# Лжеричарда VII. Дым и прыжок короче бега: герой ждёт и приходит на место в тот же миг. pace — скорость листа бега
func carried(p: PlayerState, from_step: int, to_step: int, seconds: float, pace: float = 1.0) -> void:
	var actor: HeroActor = p.token.actor
	if actor.has_blink_move():
		await _hold_until(seconds - actor.blink_out_time())
		await blink(p, to_step)
		return
	if actor.has_leap_move():
		await _hold_until(seconds - leap_time(to_step - from_step))
		await leap(p, from_step, to_step)
		return
	actor.play_run()
	actor.set_run_speed(pace)
	var cells: Array[Vector2] = path(p, from_step, to_step)
	var tween := board.create_tween()
	for i in range(1, cells.size()):
		tween.tween_callback(walk_step_fx.bind(p, cells[i - 1], cells[i]))
		tween.tween_property(p.token.sprite, "global_position", cells[i] + p.token.offset, seconds / (cells.size() - 1))
	await tween.finished
	actor.play_idle()

func _hold_until(seconds: float) -> void:
	if seconds > 0.0:
		await board.get_tree().create_timer(seconds).timeout

# Центры клеток пути от from_step до to_step включительно
static func path(p: PlayerState, from_step: int, to_step: int) -> Array[Vector2]:
	var cells: Array[Vector2] = []
	var direction: int = 1 if to_step > from_step else -1
	for i in range(from_step, to_step + direction, direction):
		cells.append(p.token.route[i])
	return cells

# Полёт по маршруту: взлёт, плавный пролёт по клеткам без подскоков и пыли, посадка
func fly(p: PlayerState, from_step: int, to_step: int, direction: int) -> void:
	if board._fast_mode():
		p.token.sprite.global_position = p.token.route[to_step] + p.token.offset
		return
	var first: Vector2 = p.token.route[from_step + direction]
	if absf(first.x - p.token.route[from_step].x) > 0.5:
		p.token.actor.set_facing(first.x < p.token.route[from_step].x)
	await p.token.actor.play_run_start()
	p.token.actor.play_run()
	var tween := board.create_tween()
	var prev: int = from_step
	for idx in range(from_step + direction, to_step + direction, direction):
		var a: Vector2 = p.token.route[prev]
		var b: Vector2 = p.token.route[idx]
		if absf(b.x - a.x) > 0.5:
			tween.tween_callback(p.token.actor.set_facing.bind(b.x < a.x))
		tween.tween_property(p.token.sprite, "global_position", b + p.token.offset, WALK_STEP)
		prev = idx
	await tween.finished
	await p.token.actor.play_run_end()

# Через сколько секунд после начала прыжка меч входит в землю
static func leap_time(cells: int) -> float:
	return clampf(0.55 + 0.03 * absi(cells), 0.55, 0.70)

# Героический прыжок (Лжеричард VII): дуга над маршрутом прямо к целевой клетке, удар меча — в миг приземления.
# Якорь скользит по самому маршруту (дробный индекс), поэтому карта и диорама показывают один и тот же прыжок;
# высоту дуги даёт подъём тела актёра, тень остаётся на земле.
func leap(p: PlayerState, from_step: int, to_step: int) -> void:
	var to: Vector2 = p.token.route[to_step] + p.token.offset
	if board._fast_mode() or from_step == to_step:
		p.token.sprite.global_position = to
		return
	var cells: int = absi(to_step - from_step)
	var land: float = leap_time(cells) # миг приземления = кадр удара
	var take_off: float = land * 0.3 # присед перед прыжком (кадры 0–1)
	var peak: float = minf(16.0 + 3.0 * cells, 46.0)
	if absf(to.x - p.token.sprite.global_position.x) > 0.5:
		p.token.actor.set_facing(to.x < p.token.sprite.global_position.x)
	p.token.actor.play_leap(land)
	var tween := board.create_tween()
	tween.tween_interval(take_off)
	tween.tween_method(func(u: float):
		p.token.sprite.global_position = _route_point(p, lerpf(float(from_step), float(to_step), u)) + p.token.offset
		p.token.actor.set_leap_lift(4.0 * peak * u * (1.0 - u)), 0.0, 1.0, land - take_off)
	await tween.finished
	p.token.sprite.global_position = to
	p.token.actor.set_leap_lift(0.0)
	board.fx.ring(p.token.route[to_step], Color("#8FE3FF"), 60.0, 0.45) # ледяной удар меча
	board.cam.shake(4.0)
	var guard: int = 0
	while p.token.actor.is_leaping() and guard < 120: # дожидаемся кадра «на колене»
		guard += 1
		await board.get_tree().process_frame

# Точка маршрута по дробному индексу (между соседними клетками — по прямой)
func _route_point(p: PlayerState, f: float) -> Vector2:
	var i: int = clampi(floori(f), 0, p.token.route.size() - 1)
	var j: int = mini(i + 1, p.token.route.size() - 1)
	return p.token.route[i].lerp(p.token.route[j], f - float(i))

# Дымовой телепорт: исчезнуть здесь, появиться сразу на финальной клетке
func blink(p: PlayerState, to_step: int) -> void:
	var to: Vector2 = p.token.route[to_step] + p.token.offset
	if board._fast_mode():
		p.token.sprite.global_position = to
		return
	if absf(to.x - p.token.sprite.global_position.x) > 0.5:
		p.token.actor.set_facing(to.x < p.token.sprite.global_position.x)
	await p.token.actor.play_blink_out()
	p.token.sprite.global_position = to
	board.map_layers.sync_actors() # актёр скрыт и переезжает вместе с якорем; дым сразу вспыхивает на новой клетке
	await p.token.actor.play_blink_in()

# Один шаг: поворот по горизонтали, прыжок и облачко пыли под ногами
func walk_step_fx(p: PlayerState, from: Vector2, to: Vector2) -> void:
	if to.x < from.x - 0.5:
		p.token.actor.set_facing(true)
	elif to.x > from.x + 0.5:
		p.token.actor.set_facing(false)
	p.token.actor.step_hop(WALK_STEP)
	if not board._fast_mode():
		board.fx.dust(from)

# Прыжок на клетку (телепорт, портал): герой рассыпается на частицы и собирается на новом месте
func jump(p: PlayerState, to_step: int) -> void:
	if board.world_animator != null:
		board.world_animator.trigger_nearby(p.token.sprite.global_position)
	if p.token.actor.has_blink_move():
		await blink(p, to_step) # у Джейн свой телепорт: дым
		return
	var to: Vector2 = p.token.route[to_step] + p.token.offset
	if board._fast_mode():
		p.token.sprite.global_position = to
		return
	await p.token.actor.play_teleport_out() # герой рассыпается на искры
	p.token.sprite.global_position = to
	board.map_layers.sync_actors()
	await board.cam.settle(1.2) # невидимого героя камера провожает до новой клетки
	await p.token.actor.play_teleport_in()
