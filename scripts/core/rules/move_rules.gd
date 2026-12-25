class_name MoveRules
extends RefCounted
const MAX_CHAIN_DEPTH: int = 12 # предел цепочки перемещений (телепорт, отбрасывание, поединок): защита от зацикливания

# Правила расстояний и перемещения, которым хватает данных партии: куда на самом деле придёт герой,
# что лежит на клетке, есть ли на ней ловушка. Само движение с анимациями (_move_player_to) пока в game_board.gd.

# Расстояние между героями на общем треке (клетки 32–90). -1, если кто-то из них ещё на личной ветке:
# левая и правая ветки — разные дорожки, герои на них не пересекаются.
static func shared_distance(state: GameState, player_idx: int) -> int:
	var a: PlayerState = state.players[player_idx]
	var b: PlayerState = state.players[1 - player_idx]
	if a.step < GameData.SHARED_START or b.step < GameData.SHARED_START:
		return -1
	return absi(a.step - b.step)

# Куда на самом деле придёт герой: границы маршрута, портал и «Сторожевой пёс».
# Возвращает {step, via_portal, blocked}. Общий расчёт для движения и подсветки клеток.
static func resolve_destination(state: GameState, player_idx: int, new_step: int, is_teleport: bool = false) -> Dictionary:
	var p: PlayerState = state.players[player_idx]
	var opp: PlayerState = state.players[1 - player_idx]
	var old_step: int = p.step
	var max_index: int = GameData.FINISH_STEP
	new_step = clampi(new_step, 0, max_index)

	# Портал 33 → 34 срабатывает при проходе мимо 33 или остановке на ней (только вперёд).
	# Телепорт «проходом» не считается — только если он приземляется ровно на 33.
	# Шаг на клетку 33 — это шаг, перенос на 34 бесплатный, поэтому итоговая клетка сдвигается на +1.
	var via_portal: bool = false
	if new_step > old_step and old_step < GameData.PORTAL_FROM and new_step >= GameData.PORTAL_FROM \
			and (not is_teleport or new_step == GameData.PORTAL_FROM):
		via_portal = true
		new_step = mini(new_step + 1, max_index)

	# «Сторожевой пёс» Чарли: вперёд (в т.ч. телепортом) нельзя пройти через его клетку
	# или встать на неё — остановка за 1 клетку до Чарли. Откат назад не блокируется.
	# Работает только когда Чарли стоит на общем треке (32+): личные ветки героев не пересекаются.
	var blocked: bool = false
	if opp.guard_active and opp.step >= GameData.SHARED_START and new_step > old_step \
			and old_step < opp.step and new_step >= opp.step:
		var stop_step: int = opp.step - 1
		# Перенос порталом на клетку Чарли разрешён: герой встаёт на 34 и дальше не идёт
		if via_portal and opp.step == GameData.PORTAL_TO:
			stop_step = GameData.PORTAL_TO
		new_step = stop_step
		blocked = true

	# Если Чарли не пустил даже на 33 (стоит на 33 или раньше), портал не пройден
	if via_portal and new_step < GameData.PORTAL_TO:
		via_portal = false
	return {"step": new_step, "via_portal": via_portal, "blocked": blocked}

# Эффект клетки, на которой стоит игрок (пусто — клетка обычная). Ветки 0–31 у героев свои.
static func cell_effect(p: PlayerState) -> Dictionary:
	if p.step <= 31:
		var branch := GameData.LEFT_CELLS if p.side == "left" else GameData.RIGHT_CELLS
		return branch.get(p.step, {})
	return GameData.SHARED_CELLS.get(p.step, {})

# Занята ли клетка ловушкой. Клетки 1–31 у каждой ветки свои: ловушка лежит на ветке соперника её владельца,
# поэтому там мешает только ловушка того же владельца (owner_idx; -1 — любая)
static func has_trap_at(state: GameState, cell_idx: int, owner_idx: int = -1) -> bool:
	for trap in state.traps:
		if trap["cell"] == cell_idx and (owner_idx < 0 or cell_idx >= GameData.SHARED_START or trap["owner"] == owner_idx):
			return true
	return false

static func move_player_to(ctx: RulesContext, player_idx: int, new_step: int, is_teleport: bool = false, chain_depth: int = 0) -> void:
	if ctx.state.game_over or chain_depth > MoveRules.MAX_CHAIN_DEPTH:
		return
	await ctx.view.zoom_begin(player_idx, not ctx.state.move_effect.is_empty())
	await MoveRules.move_player_body(ctx, player_idx, new_step, is_teleport, chain_depth)
	await ctx.view.zoom_end()

static func move_player_body(ctx: RulesContext, player_idx: int, new_step: int, is_teleport: bool = false, chain_depth: int = 0) -> void:
	if ctx.state.game_over or chain_depth > MoveRules.MAX_CHAIN_DEPTH:
		return

	var p: PlayerState = ctx.state.players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = ctx.state.players[opp_idx]
	var old_step: int = p.step
	var max_index: int = GameData.FINISH_STEP
	var effect_id: String = ctx.state.move_effect
	var by_roll: bool = ctx.state.roll_walk
	var by_duel: bool = ctx.state.duel_move
	ctx.state.roll_walk = false
	ctx.state.duel_move = false
	ctx.state.move_effect = "" # цепочка клеток (телепорт, отбрасывание) идёт уже без эффекта артефакта
	var dest: Dictionary = MoveRules.resolve_destination(ctx.state, player_idx, new_step, is_teleport)
	new_step = dest["step"]
	var via_portal: bool = dest["via_portal"]
	if dest["blocked"]:
		ctx.view.event(I18n.t("log.stopped") % [p.display_name(), new_step])
		print("Чарли заблокировал проход %s на клетке %d" % [p.display_name(), new_step])
		if new_step != old_step:
			await ctx.view.delay(0.4)

	# Движения нет (0 шагов, полная блокировка, упор в границу) — эффект клетки повторно не срабатывает
	if new_step == old_step:
		return

	ctx.view.event(I18n.t("log.moved") % [p.display_name(), old_step, new_step])
	var shift: int = new_step - old_step
	if not by_roll and effect_id.is_empty(): # у перемещений артефактом фраза после их показа
		ctx.impact(player_idx, "forward" if shift > 0 else "back", shift)

	if via_portal:
		# 1) дойти (или прыгнуть) до 33, 2) перенос на 34, 3) сразу выбор артефакта, 4) дошагать остаток
		ctx.view.follow(player_idx, GameData.PORTAL_FROM)
		if is_teleport:
			await ctx.view.jump(player_idx, GameData.PORTAL_FROM)
		else:
			await ctx.view.walk(player_idx, old_step, GameData.PORTAL_FROM)
		await ctx.view.portal_out(player_idx)
		ctx.view.event(I18n.t("log.portal") % [p.display_name(), GameData.PORTAL_TO])
		print("Портал: %s (%d -> %d)" % [p.display_name(), GameData.PORTAL_FROM, GameData.PORTAL_TO])
		if not ctx.play_stats.has("portal"): # кто первым дошёл до портала: показатель баланса
			ctx.stat("portal_first:%d" % player_idx)
		ctx.stat("portal")
		await ctx.view.delay(0.5)
		ctx.view.camera_to_dungeon(player_idx)
		await ctx.view.portal_in(player_idx)
		p.step = GameData.PORTAL_TO
		ArtifactRules.drop_kit(ctx, player_idx)
		if p.portal_passed:
			ctx.view.event(I18n.t("log.portal_again") % p.display_name())
		else:
			p.portal_passed = true
			await ArtifactRules.grant_choice(ctx, player_idx, I18n.t("draft.portal_title") % [GameData.PORTAL_FROM, GameData.PORTAL_TO, p.display_name()], false, true)
		await ctx.view.walk(player_idx, GameData.PORTAL_TO, new_step)
	elif is_teleport:
		ctx.view.follow(player_idx, new_step)
		await ctx.view.jump(player_idx, new_step)
	else:
		ctx.view.follow(player_idx, new_step)
		await ctx.view.walk_or_effect(effect_id, player_idx, old_step, new_step)
	if not by_roll and not effect_id.is_empty():
		ctx.impact(player_idx, "forward" if shift > 0 else "back", shift)

	p.step = new_step
	MoveRules.left_cell(ctx, player_idx, old_step, by_duel)
	await MoveRules.arrive_at_cell(ctx, player_idx, chain_depth)

# Герой ушёл с клетки from. В Подземелье пропадают артефакты Горы. Вышел из логова — его пропуски от этого чудища больше ни с чем не связаны;
# если вывел поединок, они сняты совсем, а пропуски от артефактов и клеток остаются
static func left_cell(ctx: RulesContext, player_idx: int, from: int, by_duel: bool = false) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	if p.step >= GameData.PORTAL_TO: # в Подземелье попадают и мимо портала: гарпун, «Шаг в тени»
		ArtifactRules.drop_kit(ctx, player_idx)
	var lair: String = GameData.monster_at(from)
	if p.lair_skips <= 0 or (GameData.monster_at(p.step) == lair and not lair.is_empty()):
		return
	var back: int = p.lair_skips
	p.lair_skips = 0
	if not by_duel or lair.is_empty():
		return
	p.skip_turns -= back
	ctx.stat("lair_freed")
	ctx.impact(player_idx, "freed", back)
	ctx.view.event(I18n.t("log.freed") % [p.display_name(), GameData.monster_name(lair), back])
	print("Поединок вывел %s из логова «%s»: пропуски сняты (%d)" % [p.display_name(), GameData.MONSTERS[lair]["name"], back])

# Всё, что происходит, когда герой встал на клетку p.step: победа, «Шаг в тени», ловушки, чудища, эффект клетки.
# Общая часть обычного движения и обмена местами («Гарпун клана Ветвей»).
static func arrive_at_cell(ctx: RulesContext, player_idx: int, chain_depth: int = 0) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = ctx.state.players[opp_idx]
	var max_index: int = GameData.FINISH_STEP
	# чудища и эффекты клеток ходящего ждут конца его хода; в самом конце хода и для соперника — сразу
	var wait_for_end: bool = player_idx == ctx.state.current_turn and not ctx.state.turn_ending
	if player_idx == ctx.state.current_turn and ctx.state.cell_pending: # прежняя клетка покинута до конца хода
		ctx.state.cell_pending = false
		ctx.stat("cell_escape")
	if p.king_attacked and GameData.monster_at(p.step) != "abyss_king":
		p.king_attacked = false # вышел за клетки логова: Король снова может напасть

	# Проверка победы
	if p.step >= max_index:
		ctx.state.game_over = true
		await ctx.view.victory(player_idx) # салют, кубок, строка в ленту, экран победы, удаление сохранения
		print("ПОБЕДА: %s достиг клетки %d" % [p.display_name(), p.step])
		return

	# Срабатывание «Шага в тени» Джейн после перемещения цели
	if opp.shadow_active and p.step >= GameData.SHARED_START:
		opp.shadow_active = false
		var shadow_dest: int = maxi(0, p.step - 1)
		ctx.view.event(I18n.t("log.shadow_move") % [opp.display_name(), shadow_dest])
		print("Джейн переносится вслед за %s на клетку %d" % [p.display_name(), shadow_dest])
		ctx.view.hero_flash(opp_idx, Color("#3A1F5C"), 40.0, 0.45)
		await ctx.view.pause(0.6)
		await MoveRules.move_player_to(ctx, opp_idx, shadow_dest, true, chain_depth + 1)
		if ctx.state.game_over:
			return

	# Проверка скелетов Скайрона
	for trap in ctx.state.traps:
		if trap["cell"] == p.step and trap["owner"] != player_idx:
			TrapRules.remove(ctx, trap)
			ctx.state.count_stat("traps_triggered", player_idx)
			if trap["kind"] == "joker":
				p.skip_turns += 2
				ctx.impact(player_idx, "skip", 2)
				ctx.view.event(I18n.t("log.joker") % [p.step, p.display_name()])
				print("Ловушка Джокера на %d: %s +2 пропуска" % [p.step, p.display_name()])
				await ctx.view.relic("joker_hit", player_idx)
				break # герой остаётся на клетке: эффекты клетки и чудища ниже тоже срабатывают
			ctx.view.fx_flash(player_idx, p.step, Color("#FF7A59"), 40.0, 0.4)
			ctx.view.hero_hit(player_idx)
			ctx.view.event(I18n.t("log.skeleton") % [p.step, p.display_name()])
			print("Скелет-ловушка на %d отбросил %s на -2" % [p.step, p.display_name()])
			await ctx.view.pause(0.75)
			await MoveRules.move_player_to(ctx, player_idx, p.step - 2, false, chain_depth + 1)
			return

	# Чудища: каждая остановка на клетке логова. Ходящий может уйти до конца хода (атака в _end_turn),
	# по не ходящему чудище бьёт сразу.
	var monster_id: String = GameData.monster_at(p.step)
	if not monster_id.is_empty():
		if GameData.MONSTERS[monster_id].get("once", false) and p.king_attacked:
			ctx.view.event(I18n.t("log.lair_spent") % [p.step, GameData.monster_name(monster_id), p.display_name()])
			print("Логово «%s» (клетка %d): уже напал на %s, повторно не бьёт" % [GameData.MONSTERS[monster_id]["name"], p.step, p.display_name()])
			return
		if wait_for_end:
			ctx.state.monster_pending = true
			var m: Dictionary = GameData.MONSTERS[monster_id]
			ctx.view.event(I18n.t("log.lair") % [p.step, GameData.monster_name(monster_id), m["skip"]])
			print("Логово «%s» (клетка %d): %s может уйти до конца хода" % [m["name"], p.step, p.display_name()])
		else:
			await MonsterRules.attack(ctx, player_idx, monster_id)
		return

	if wait_for_end:
		await CellRules.stop_in_own_turn(ctx, player_idx)
	else:
		await CellRules.resolve_cell_effect(ctx, player_idx, chain_depth)

# «Гарпун клана Ветвей»: герои меняются клетками общего трека. Потом для каждого срабатывает всё, что бывает при остановке
# на клетке (ловушки, чудища, эффект клетки), сначала для того, кто сыграл артефакт. Обмен телепортом: порталом это не проход.
static func swap_places(ctx: RulesContext, player_idx: int) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = ctx.state.players[opp_idx]
	var a: int = p.step # клетка того, кто играет
	var b: int = opp.step # клетка соперника
	await ctx.view.zoom_begin(player_idx)
	await ctx.view.swap_jumps(player_idx, a, b) # гарпун: оба героя меняются местами одновременно
	p.step = b
	opp.step = a
	MoveRules.left_cell(ctx, player_idx, a)
	MoveRules.left_cell(ctx, opp_idx, b)
	if a != b: # обмен — одно событие для двоих
		ctx.impact(player_idx, "forward" if b > a else "back", b - a)
		ctx.state.linked = true
		ctx.impact(opp_idx, "forward" if a > b else "back", a - b)
	ctx.view.event(I18n.t("log.moved") % [p.display_name(), a, b])
	ctx.view.event(I18n.t("log.moved") % [opp.display_name(), b, a])
	print("Гарпун: %s и %s меняются местами (%d <-> %d)" % [p.display_name(), opp.display_name(), a, b])
	await MoveRules.arrive_at_cell(ctx, player_idx)
	# если эффекты клетки уже сдвинули соперника с места обмена (например, отбросили), второй раз ничего не срабатывает
	if not ctx.state.game_over and opp.step == a:
		await MoveRules.arrive_at_cell(ctx, opp_idx)
	await ctx.view.zoom_end()
