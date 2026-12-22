class_name HeroRules
extends RefCounted
# Правила сил героев, которым хватает данных партии. Применение силы (_activate_hero_power) пока в game_board.gd.

# Почему сила героя сейчас недоступна ("" — можно применять).
# Общая проверка для окна героя и для автотеста.
static func power_block_reason(state: GameState, player_idx: int) -> String:
	var p: PlayerState = state.players[player_idx]
	if p.hero_uses <= 0:
		return I18n.t("block.spent")
	if p.hero_id == "fatih":
		return I18n.t("block.auto")
	# Активные способности — только в свой непропускаемый ход
	if player_idx != state.current_turn:
		return I18n.t("block.own_turn")
	if p.skip_turns > 0 and state.turn_phase == GameState.TurnPhase.PRE_ROLL:
		return I18n.t("block.skipping")
	# Дистанции считаются только на общем треке: ветки 0–31 у героев разные
	var dist := MoveRules.shared_distance(state, player_idx)
	match p.hero_id:
		"jane":
			if dist < 0:
				return I18n.t("block.branches")
			if dist > 2:
				return I18n.t("block.dist2") % dist
		"chuck":
			if dist < 0:
				return I18n.t("block.branches")
			if dist < 1 or dist > 2:
				return I18n.t("block.dist12") % dist
	return ""

static func activate(ctx: RulesContext, player_idx: int) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = ctx.state.players[opp_idx]

	if not HeroRules.power_block_reason(ctx.state, player_idx).is_empty():
		return
	if ctx.state.turn_phase == GameState.TurnPhase.POST_MOVE:
		ctx.stat("post_move_hero")

	if p.hero_id != "skairon": # Скайрона можно отменить на выборе клеток
		ctx.stat("hero:" + p.hero_id)
		ctx.state.count_stat("hero_powers", player_idx)
		ctx.state.log_event("hero", player_idx, p.hero_id)
		ctx.view.event(I18n.t("log.uses") % [p.display_name(), GameData.hero_ability(p.hero_id)])
	if p.hero_id == "false_richard":
		await ctx.view.duel_call(player_idx)
	else:
		ctx.view.hero_action(player_idx)
	match p.hero_id:
		"charlie":
			p.hero_uses -= 1
			p.guard_active = true
			ctx.view.event(I18n.t("log.guard") % p.display_name())
			print("Сила Чарли активирована на клетке %d" % p.step)
			await ctx.view.pause(1.0)

		"jane":
			p.hero_uses -= 1
			if await ReactionRules.hero_negated(ctx, player_idx):
				return
			p.shadow_active = true
			ctx.view.event(I18n.t("log.shadow_set") % [p.display_name(), opp.display_name()])
			print("Сила Джейн активирована (цель: %s)" % opp.display_name())
			await ctx.view.pause(1.0)

		"chuck":
			var diff: int = opp.step - p.step
			p.hero_uses -= 1
			if await ReactionRules.hero_negated(ctx, player_idx):
				return
			var target_step: int = p.step + (3 if diff > 0 else -3)
			ctx.view.event(I18n.t("log.roar") % [p.display_name(), opp.display_name(), clampi(target_step, 0, GameData.FINISH_STEP)])
			print("Сила Чака: %s (%d -> %d)" % [opp.display_name(), opp.step, target_step])
			ctx.view.fx_ring(player_idx, p.step, Color("#E5483A"), 70.0, 0.55)
			ctx.view.hero_hit(opp_idx)
			await ctx.view.pause(0.8)
			await MoveRules.move_player_to(ctx, opp_idx, target_step)

		"skairon":
			var picked_cells: Array[int] = []
			for slot in range(1, 3):
				var chosen = await ctx.view.pick_trap_cell(player_idx, I18n.t("choice.bones") % slot, I18n.t("choice.skeleton_cell"), 1, picked_cells)
				if RulesContext.is_cancel(chosen):
					return
				picked_cells.append(int(chosen))

			p.hero_uses -= 1
			ctx.stat("hero:skairon")
			ctx.state.count_stat("hero_powers", player_idx)
			ctx.state.log_event("hero", player_idx, "skairon")
			for c in picked_cells:
				TrapRules.spawn(ctx, c, player_idx, "skeleton")
			ctx.view.event(I18n.t("log.skeletons") % [picked_cells[0], picked_cells[1]])
			print("Сила Скайрона: скелеты на клетках %s" % [str(picked_cells)])
			await ctx.view.pause(1.0)

		"false_richard":
			p.hero_uses -= 1
			if await ReactionRules.hero_negated(ctx, player_idx):
				return
			await CellRules.run_duel(ctx, player_idx, true)
