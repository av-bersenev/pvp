class_name BoardShows
extends RefCounted
# Показ событий на поле: артефакты, щит, мантия, выстрелы клеток, чудища, вызов на поединок.
# Состояние партии к этому моменту уже изменено правилами: показ ничего не решает.

var board: Node2D # game_board.gd

const SHOT_FOLLOW_SPEED: float = 40.0 # за летящим снарядом: иначе он уходит из кадра
# Показ артефакта 07–20 (scripts/fx/): камера, удар по герою в момент касания, следы на герое. Тап пропускает.
# Состояние партии к этому моменту уже изменено правилами, эффект ничего не решает.
const RELIC_HIT: Dictionary = {"poison_arrow": true, "sorcery_curse": false, "dream_scepter": true, "chief_talisman": true, "void_lasso": true,
	"silence_sphere": false, "crown_of_power": true, "voodoo_doll": true, "clan_harpoon": false, "joker_hit": true} # значение — сильный удар
const RELIC_FLAT: Array = ["spellbook", "double_dragon", "silence_sphere"] # играют на обычном виде карты, без приближения

var current_relic: RelicFX = null # идущий показ артефакта: тап пропускает его
var marks_hold: bool = false # следы артефактов на героях ждут удара

func _init(p_board: Node2D) -> void:
	board = p_board

# «Щит героя» в деле: щит встаёт со стороны source. during — что происходит во время удара (выпад чудища)
func play_shield(victim_idx: int, source: Vector2, with_arrow: bool, during: Callable = Callable()) -> void:
	if board._fast_mode():
		if during.is_valid():
			await during.call()
		return
	var p: PlayerState = board.players[victim_idx]
	await board.cam.begin_turn_zoom(victim_idx)
	var shield := ShieldFX.new()
	shield.start(board, p.token.sprite.get_parent(), p.token.route[p.step], source, with_arrow)
	if during.is_valid():
		await shield.until(0.75)
		await during.call()
	if is_instance_valid(shield):
		await shield.wait_end()
	await board.cam.end_turn_zoom()

# Между показом отменяемого артефакта и показом защиты камера не отъезжает на всю карту
var _held: bool = false

func hold_camera(idx: int) -> void:
	if board._fast_mode() or _held:
		return
	_held = true
	await board.cam.begin_turn_zoom(idx)

func release_camera() -> void:
	if _held:
		_held = false
		await board.cam.end_turn_zoom()

# Артефакт, который отменят «Щитом героя» или «Жезлом»: сначала виден он сам, до мига удара, потом показ защиты.
# Состояние партии не изменилось: ни удара, ни следов, ни движения фишек нет.
func attempt(id: String, idx: int, choice: Dictionary, by: String) -> void:
	if board._fast_mode():
		return
	var p: PlayerState = board.players[idx]
	var opp: PlayerState = board.players[1 - idx]
	var heroes: Node = p.token.sprite.get_parent()
	var steps: int = int(choice["value"]) if choice.get("value") is int else 0
	match id:
		"diamond_arrow":
			if by == "hero_shield": # щит ловит стрелу в полёте: выстрел показывает ShieldFX
				return
			await board.cam.begin_turn_zoom(1 - idx, hero_cell(idx))
			var arrow := ArrowFX.new()
			arrow.lead = board.cam.lead_to
			var at_foe: Array[Vector2] = [hero_cell(1 - idx)]
			arrow.start(board, heroes, opp.token.actor, at_foe, hero_cell(idx))
			await arrow.until(arrow.hit_time() - 0.05)
			if is_instance_valid(arrow):
				arrow.stop()
			await board.cam.end_turn_zoom()
		"sword_of_honor", "portal_scroll", "lords_mark":
			var target: PlayerState = opp if id == "lords_mark" else p
			var to: int = board._resolve_destination(board.players.find(target), target.step + steps)["step"]
			if to == target.step:
				return
			var cells: Array[Vector2] = []
			for i in range(target.step, to + signi(to - target.step), signi(to - target.step)):
				cells.append(target.token.route[i])
			await board.cam.begin_turn_zoom(board.players.find(target))
			var effect: Node
			if id == "sword_of_honor":
				effect = SwordFX.new()
				effect.start(board, heroes.get_parent(), heroes, cells)
				await board.get_tree().create_timer(SwordFX.HERO_START / ArtifactFX.PACE + 0.35).timeout
			elif id == "portal_scroll":
				effect = ScrollFX.new()
				effect.start(board, heroes, p.token.actor, cells[0], cells[cells.size() - 1], to - p.step)
				await effect.until(ScrollFX.SWAP * 0.5)
			else:
				effect = MarkFX.new()
				effect.start(board, heroes, opp.token.actor, cells, to - opp.step)
				await effect.until(MarkFX.WALK_START)
			if is_instance_valid(effect):
				effect.stop()
			await board.cam.end_turn_zoom()
		"fortune_mantle":
			await play_mantle(steps)
		"chief_talisman":
			await relic(id, idx, {"monster": GameData.monster_near(opp.step), "halt": true})
		"clan_harpoon":
			await relic(id, idx, {"a": p.step, "b": opp.step, "halt": true})
		"joker_trap":
			await relic(id, idx, {"cells": choice["cells"], "halt": true})
		"spellbook", "double_dragon", "hero_shield":
			await board._wait_readable(0.5) # герой уже показал, что играет карту; новое число до отмены не раскрываем
		_:
			await relic(id, idx, {"halt": true})

func relic(id: String, idx: int, data: Dictionary = {}) -> void:
	var p: PlayerState = board.players[idx]
	var opp: PlayerState = board.players[1 - idx]
	var struck: HeroActor = p.token.actor if id == "joker_hit" else opp.token.actor
	var lair: Variant = board.world_animator.monster_position(data["monster"]) if data.has("monster") and board.world_animator != null else null
	if board._fast_mode() or (data.has("monster") and lair == null):
		if RELIC_HIT.has(id):
			struck.play_hit(RELIC_HIT[id])
		return
	var effect: RelicFX = RelicFX.make(id)
	effect.data = data.duplicate()
	effect.data["shake"] = board.cam.shake.bind(5.0)
	effect.me = p.token.actor
	effect.foe = opp.token.actor
	effect.me_cell = hero_cell(idx)
	effect.foe_cell = hero_cell(1 - idx)
	effect.hit = func():
		if data.get("halt", false): # артефакт отменяют
			effect.halted = true
			return
		marks_hold = false
		if RELIC_HIT.has(id):
			struck.play_hit(RELIC_HIT[id])
			if RELIC_HIT[id]:
				board.cam.shake(4.0)
	if lair != null:
		effect.data["monster"] = lair
		effect.data["attack"] = func():
			_fade_cells(0.08)
			await board.world_animator.play_monster_attack(data["monster"], effect.foe_cell if is_instance_valid(effect) else lair)
			_fade_cells(1.0)
	marks_hold = true
	var frame: Array = [] # что должно быть в кадре; пусто — крупно один герой
	match id:
		"poison_arrow", "void_lasso":
			effect.lead = board.cam.lead_to.bind(14.0)
			await board.cam.begin_turn_zoom(1 - idx if id == "poison_arrow" else idx, effect.me_cell)
		"chief_talisman":
			frame = [lair, effect.foe_cell]
		"clan_harpoon":
			frame = [effect.me_cell, effect.foe_cell]
			effect.data["pose"] = func(mine: bool, pos: Vector2):
				var who: PlayerState = p if mine else opp
				who.token.sprite.global_position = pos + who.token.offset
			for who in [p, opp]:
				var dx: float = (effect.foe_cell.x - effect.me_cell.x) * (1.0 if who == p else -1.0)
				if absf(dx) > 0.5:
					who.token.actor.set_facing(dx < 0.0)
		"joker_trap":
			effect.data["cells"] = data["cells"].map(func(c): return opp.token.route[c])
			frame = effect.data["cells"]
		"voodoo_doll":
			effect.data["side"] = -1.0 if effect.foe_cell.x > board.WORLD_W * 0.5 else 1.0
	var zooms: bool = id not in RELIC_FLAT and id not in ["poison_arrow", "void_lasso"]
	if zooms:
		var star: int = idx if id in ["pathfinder_boots", "joker_hit", "clan_harpoon"] else 1 - idx
		var look := Vector2(0, -40) # выше ног: корона, флакон и посох появляются над головой
		if id == "voodoo_doll": # рядом с героем — кукла
			look.x = 38.0 * float(effect.data["side"])
		elif id == "joker_hit":
			look.x = -22.0 if effect.me_cell.x > TrapHitFX.FLIP_X else 22.0
		await board.cam.begin_turn_zoom(star, hero_cell(star) + look)
	if not frame.is_empty():
		await board.cam.frame_points(frame)
	if not board.is_inside_tree():
		return
	current_relic = effect
	effect.begin(board, p.token.sprite.get_parent(), id)
	await effect.wait_end()
	current_relic = null
	marks_hold = false
	if id == "clan_harpoon":
		var halted: bool = data.get("halt", false)
		p.token.sprite.global_position = p.token.route[data["a" if halted else "b"]] + p.token.offset
		opp.token.sprite.global_position = opp.token.route[data["b" if halted else "a"]] + opp.token.offset
	if not board.is_inside_tree():
		return
	if id not in RELIC_FLAT:
		await board.cam.end_turn_zoom()

func hero_cell(player_idx: int) -> Vector2:
	return board.players[player_idx].token.route[board.players[player_idx].step]

# «Мантия фортуны»: подтверждение выбранной грани посреди видимого поля
func play_mantle(value: int) -> void:
	if board._fast_mode():
		return
	var mantle := MantleFX.new()
	mantle.start(board, board.players[0].token.sprite.get_parent(), board.camera.get_screen_center_position(),
		board.board_viewport.size.x / board.camera.zoom.x, value)
	await mantle.wait_end()

# Грозный выпад чудища в сторону клетки героя (покадровый attack или рывок статичной картинки)
func monster_lunge(monster_id: String, target_pos: Vector2) -> void:
	if board._fast_mode() or board.world_animator == null:
		return
	var lair: Variant = board.world_animator.monster_position(monster_id)
	if lair != null and board.cam.turn_zoom_active: # в кадре и чудище, и герой
		board.cam.lead_to((lair as Vector2).lerp(target_pos, 0.5))
		await board.cam.settle(0.3)
	_fade_cells(0.08) # кружки клеток лежат поверх чудища: на время удара они не мешают
	await board.world_animator.play_monster_attack(monster_id, target_pos)
	_fade_cells(1.0)

# Кружки и значки клеток плавно уходят (alpha < 1) и возвращаются
func _fade_cells(alpha: float) -> void:
	var tw := board.create_tween().set_parallel()
	for layer_name in ["WorldCellsLayer", "SymbolsOverlay"]:
		var layer: CanvasItem = board.board_viewport.get_node_or_null(layer_name)
		if layer != null:
			tw.tween_property(layer, "modulate:a", alpha, 0.15)

# Выстрел катапульты (53 и 16 справа) или баллисты (75 и 13 слева): камера на механизме, потом едет за снарядом до соперника
func cell_shot(idx: int, opp_idx: int) -> void:
	if board.world_animator == null:
		return
	var step: int = board.players[idx].step
	var side: String = board.players[idx].side
	if board._fast_mode():
		board.world_animator.on_hero_landed(step, side)
		return
	var from: Variant = board.world_animator.shooter_position(step, side)
	if from == null:
		return
	board.cam.lead_to((from as Vector2).lerp(hero_cell(idx) + ArtifactFX.BODY, 0.35))
	await board.cam.settle(0.3)
	board.world_animator.on_hero_landed(step, side)
	await board.get_tree().create_timer(board.world_animator.shot_release(step)).timeout
	from = board.world_animator.dungeon.shot_exit(step) # отсюда снаряд продолжает полёт, начатый на листе
	var to: Vector2 = hero_cell(opp_idx) + ArtifactFX.BODY
	var gap: float = (from as Vector2).distance_to(to)
	var flight: float = clampf(gap / 950.0, 0.4, 1.0)
	var bolt: bool = DungeonObjects.is_ballista(step)
	var arc: float = 14.0 if bolt else clampf(gap * 0.25, 30.0, 120.0)
	var shot: Sprite2D = board.world_animator.dungeon.make_projectile(step)
	board.fx.add_child(shot)
	var t: float = 0.0
	while t < flight:
		var u: float = t / flight
		var pos: Vector2 = (from as Vector2).lerp(to, u) - Vector2(0, arc * 4.0 * u * (1.0 - u))
		shot.position = pos
		shot.rotation = (to - from - Vector2(0, arc * 4.0 * (1.0 - 2.0 * u))).angle() + DungeonObjects.SPEAR_ANGLE if bolt else t * -9.0
		board.cam.lead_to(pos, SHOT_FOLLOW_SPEED)
		await board.get_tree().process_frame
		if not board.is_inside_tree():
			return
		t += board.get_process_delta_time()
	shot.queue_free()
	board.cam.lead_to(hero_cell(opp_idx)) # здесь виден удар и откат
	board.fx.flash(to, Color("#FFB36B"), 40.0, 0.35)
	board.fx.burst(to, Color("#C9A27A"), 0.7)
	board.cam.shake(5.0)

# Лжеричард VII вызывает на поединок: камера подъезжает к нему, он играет свой вызов
func duel_call(idx: int) -> void:
	var actor: HeroActor = board.players[idx].token.actor
	if board._fast_mode():
		actor.play_action()
		return
	await board.cam.begin_turn_zoom(idx)
	actor.play_action()
	board.fx.ring(hero_cell(idx), Color("#F9D87E"), 70.0, 0.6)
	var t: float = 0.0
	while actor.state == HeroActor.State.ACTION and t < 1.5 and board.is_inside_tree():
		await board.get_tree().process_frame
		t += board.get_process_delta_time()
	await board.cam.end_turn_zoom()

func duel_dice(p_a: PlayerState, roll_a: int, p_b: PlayerState, roll_b: int, title: String = "") -> void:
	if board.dice_overlay != null:
		await board.dice_overlay.show_duel_roll(p_a.display_name(), board._token_color(p_a), roll_a, p_b.display_name(), board._token_color(p_b), roll_b, roll_a == roll_b, title)

# Идёт показ, который крупная фраза закрыла бы: эффект артефакта, защита, кубики
func on_stage() -> bool:
	return marks_hold or _held or current_relic != null \
		or (board.dice_overlay != null and not board.dice_overlay.is_idle()) \
		or not board.get_tree().get_nodes_in_group("artifact_show").is_empty()

# Где на экране поля стоят герои (вместе с табличкой пропусков над головой)
func hero_areas() -> Array:
	var out: Array = []
	var view: Transform2D = board.board_viewport.get_canvas_transform()
	var shift: Vector2 = board.board_viewport.get_parent().position # карта заходит под шапку
	for p in board.players:
		if p.token != null:
			out.append(Rect2(shift + view * (p.token.sprite.global_position + Vector2(-45, -135)), Vector2(90, 165) * view.get_scale()))
	return out

func phrase(idx: int, kind: String, amount: int, combo: int) -> void:
	if board._fast_mode() or board.phrases == null:
		return
	var p: PlayerState = board.players[idx]
	board.phrases.push(GameData.hero_short(p.hero_id) if not p.hero_id.is_empty() else p.display_name(), UITheme.glow_color(board._token_color(p)), kind, amount, combo)
