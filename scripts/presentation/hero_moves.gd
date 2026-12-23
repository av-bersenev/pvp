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

# Перемещение артефактом с его эффектом: картинка своя, фишку по-прежнему двигает поле
func by_artifact(effect_id: String, player_idx: int, from_step: int, to_step: int) -> void:
	var p: PlayerState = board.players[player_idx]
	var direction: int = 1 if to_step > from_step else -1
	var cells: Array[Vector2] = []
	for i in range(from_step, to_step + direction, direction):
		cells.append(p.token.route[i])
	var heroes: Node = p.token.sprite.get_parent()
	match effect_id:
		"sword_of_honor":
			await by_sword(p, from_step, to_step)
		"diamond_arrow":
			var arrow := ArrowFX.new()
			var shooter: PlayerState = board.players[1 - player_idx]
			arrow.lead = board.cam.lead_to
			arrow.start(board, heroes, p.token.actor, cells, shooter.token.route[shooter.step])
			await arrow.until(arrow.knock_start())
			# откат: герой не разворачивается, подскакивает на каждой клетке
			for i in range(from_step + direction, to_step + direction, direction):
				p.token.actor.step_hop(ArrowFX.STEP / ArtifactFX.PACE)
				var tween := board.create_tween()
				tween.tween_property(p.token.sprite, "global_position", p.token.route[i] + p.token.offset, ArrowFX.STEP / ArtifactFX.PACE)
				await tween.finished
			if is_instance_valid(arrow):
				await arrow.wait_end()
			p.token.actor.play_idle()
		"lords_mark":
			var mark := MarkFX.new()
			mark.start(board, heroes, p.token.actor, cells, to_step - from_step)
			await mark.until(MarkFX.WALK_START)
			p.token.actor.play_run()
			p.token.actor.set_run_speed(0.65)
			var tween := board.create_tween()
			for i in range(1, cells.size()):
				var turn: float = cells[i].x - cells[i - 1].x
				if absf(turn) > 0.5:
					tween.tween_callback(p.token.actor.set_facing.bind(turn < 0.0))
				tween.tween_property(p.token.sprite, "global_position", cells[i] + p.token.offset, MarkFX.CELL_TIME / ArtifactFX.PACE)
			await tween.finished
			p.token.actor.play_idle()
			if is_instance_valid(mark):
				await mark.wait_end()
		"portal_scroll":
			var scroll := ScrollFX.new()
			scroll.start(board, heroes, p.token.actor, p.token.route[from_step], p.token.route[to_step], to_step - from_step)
			await scroll.until(ScrollFX.SWAP)
			p.token.sprite.global_position = p.token.route[to_step] + p.token.offset
			if is_instance_valid(scroll):
				await scroll.until(ScrollFX.LAND)
			board.cam.shake(5.0)
			if is_instance_valid(scroll):
				await scroll.wait_end()
			p.token.actor.play_idle()
		_:
			await walk(p, from_step, to_step)

# «Меч чести»: меч летит по клеткам впереди, герой идёт следом тем же маршрутом
func by_sword(p: PlayerState, from_step: int, to_step: int) -> void:
	var cells: Array[Vector2] = []
	for i in range(from_step, to_step + 1):
		cells.append(p.token.route[i])
	var effect := SwordFX.new()
	var heroes: Node = p.token.sprite.get_parent()
	effect.start(board, heroes.get_parent(), heroes, cells)
	var steps: int = to_step - from_step
	var step_time: float = (SwordFX.hero_arrive(steps) - SwordFX.HERO_START) / steps / ArtifactFX.PACE
	await board.get_tree().create_timer(SwordFX.HERO_START / ArtifactFX.PACE).timeout
	p.token.actor.play_run()
	var tween := board.create_tween()
	for idx in range(from_step + 1, to_step + 1):
		tween.tween_callback(walk_step_fx.bind(p, p.token.route[idx - 1], p.token.route[idx]))
		tween.tween_property(p.token.sprite, "global_position", p.token.route[idx] + p.token.offset, step_time)
	await tween.finished
	p.token.actor.play_idle()
	if is_instance_valid(effect) and not effect.done:
		await effect.finished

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

# Героический прыжок (Лжеричард VII): дуга над маршрутом прямо к целевой клетке, удар меча — в миг приземления.
# Якорь скользит по самому маршруту (дробный индекс), поэтому карта и диорама показывают один и тот же прыжок;
# высоту дуги даёт подъём тела актёра, тень остаётся на земле.
func leap(p: PlayerState, from_step: int, to_step: int) -> void:
	var to: Vector2 = p.token.route[to_step] + p.token.offset
	if board._fast_mode() or from_step == to_step:
		p.token.sprite.global_position = to
		return
	var cells: int = absi(to_step - from_step)
	var land: float = clampf(0.55 + 0.03 * cells, 0.55, 0.70) # миг приземления = кадр удара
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
