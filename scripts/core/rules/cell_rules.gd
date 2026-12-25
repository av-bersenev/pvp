class_name CellRules
extends RefCounted
# Правила эффектов клеток и поединков. Работают на состоянии партии (ctx.state) и показывают всё через ctx.view.

const LATE_EFFECTS: Array[String] = ["skip", "teleport", "push_enemy", "duel"]

# Эффект клетки целиком и сразу: для соперника ходящего и для цепочек в конце хода
static func resolve_cell_effect(ctx: RulesContext, player_idx: int, chain_depth: int) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	var effect: Dictionary = MoveRules.cell_effect(p)
	if effect.is_empty():
		return
	
	await CellRules.give_reward(ctx, player_idx, effect)
	await CellRules.resolve_late(ctx, player_idx, chain_depth)

# Остановка ходящего: артефакт с кубка и мини-артефакт из мешка — сразу, остальное (пропуск, стрелки, отбрасывание, поединок) ждёт «ЗАВЕРШИТЬ ХОД»:
# до этого герой ещё может уйти с клетки артефактом
static func stop_in_own_turn(ctx: RulesContext, player_idx: int) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	var effect: Dictionary = MoveRules.cell_effect(p)
	await CellRules.give_reward(ctx, player_idx, effect)
	if LATE_EFFECTS.any(func(key): return effect.has(key)):
		ctx.state.cell_pending = true
		ctx.view.event(I18n.t("log.cell_wait") % p.step)
		print("Клетка %d: эффект сработает в конце хода %s" % [p.step, p.display_name()])

# Награда клетки: артефакт из общего пула (кубок) или мини-артефакт (мешок)
static func give_reward(ctx: RulesContext, player_idx: int, effect: Dictionary) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	if effect.get("artifact", false):
		await ArtifactRules.grant_choice(ctx, player_idx, I18n.t("draft.cell_title") % [p.step, p.display_name()], false, p.step >= GameData.PORTAL_TO)
	if effect.get("mini", false):
		await ArtifactRules.grant_mini(ctx, player_idx, I18n.t("draft.mini_title") % [p.step, p.display_name()])

# Всё, кроме наград
static func resolve_late(ctx: RulesContext, player_idx: int, chain_depth: int) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	var effect: Dictionary = MoveRules.cell_effect(p)
	if effect.has("skip"):
		var amount: int = effect["skip"]
		p.skip_turns += amount
		ctx.impact(player_idx, "skip", amount)
		await ctx.view.cell_skip(player_idx) # на клетке 9 слева сверху падает камень
		ctx.view.event(I18n.t("log.cell_skip") % [p.step, p.display_name(), amount])
		print("Клетка %d: %s +%d пропуск(а)" % [p.step, p.display_name(), amount])
		await ctx.view.pause(0.9)
		return
	
	if effect.has("teleport"):
		var dest: int = effect["teleport"]
		ctx.view.event(I18n.t("log.cell_tp") % [p.step, p.display_name(), dest])
		print("Переход: %s (%d -> %d)" % [p.display_name(), p.step, dest])
		await ctx.view.pause(0.75)
		await MoveRules.move_player_to(ctx, player_idx, dest, true, chain_depth + 1)
		return
	
	if effect.has("push_enemy"):
		var steps_back: int = effect["push_enemy"]
		var opp_idx: int = 1 - player_idx
		var opp: PlayerState = ctx.state.players[opp_idx]
		await ctx.view.cell_shot(player_idx, opp_idx) # клетки 53 и 75: стреляет катапульта / баллиста
		ctx.view.hero_hit(opp_idx)
		ctx.view.event(I18n.t("log.cell_push") % [p.step, opp.display_name(), steps_back])
		print("Отбрасывание: %s (кл. %d) толкает %s на -%d" % [p.display_name(), p.step, opp.display_name(), steps_back])
		await ctx.view.pause(0.8)
		await MoveRules.move_player_to(ctx, opp_idx, opp.step - steps_back, false, chain_depth + 1)
		return
	
	if effect.get("duel", false):
		await CellRules.run_duel(ctx, player_idx, false, chain_depth)

static func run_duel(ctx: RulesContext, initiator_idx: int, is_richard_duel: bool = false, chain_depth: int = 0) -> void:
	var opp_idx: int = 1 - initiator_idx
	var p_a: PlayerState = ctx.state.players[initiator_idx]
	var p_b: PlayerState = ctx.state.players[opp_idx]
	var title := I18n.t("duel.faith_bang") if is_richard_duel else I18n.t("duel.clash_bang")
	
	ctx.view.event(I18n.t("log.duel_roll") % title)
	print("=== %s (инициатор: %s) ===" % [title, p_a.display_name()])
	await ctx.view.pause(0.7)
	
	var roll_a: int = await DiceRules.roll_dice_for(ctx, initiator_idx)
	var roll_b: int = await DiceRules.roll_dice_for(ctx, opp_idx)
	await ctx.view.show_duel(initiator_idx, roll_a, opp_idx, roll_b, I18n.t("duel.faith") if is_richard_duel else I18n.t("duel.clash"))
	
	while roll_a == roll_b:
		ctx.view.event(I18n.t("log.duel_tie") % [title, roll_a, roll_b])
		print("  Ничья %d : %d — переброс" % [roll_a, roll_b])
		await ctx.view.pause(0.75)
		roll_a = await DiceRules.roll_dice_for(ctx, initiator_idx)
		roll_b = await DiceRules.roll_dice_for(ctx, opp_idx)
		await ctx.view.show_duel(initiator_idx, roll_a, opp_idx, roll_b, I18n.t("duel.faith") if is_richard_duel else I18n.t("duel.clash"))
	
	var winner_idx: int = initiator_idx if roll_a > roll_b else opp_idx
	var loser_idx: int = opp_idx if roll_a > roll_b else initiator_idx
	var winner_roll: int = maxi(roll_a, roll_b)
	var loser_roll: int = mini(roll_a, roll_b)
	
	var win_move: int = 3 if is_richard_duel else winner_roll
	var lose_move: int = 3 if is_richard_duel else loser_roll
	
	ctx.state.count_stat("duels_won", winner_idx)
	var winner: PlayerState = ctx.state.players[winner_idx]
	var loser: PlayerState = ctx.state.players[loser_idx]
	
	ctx.view.event("%s %s (%d) > %s (%d)" % [title, winner.display_name(), winner_roll, loser.display_name(), loser_roll])
	print("  Итог: %s (+%d) победил %s (-%d)" % [winner.display_name(), win_move, loser.display_name(), lose_move])
	ctx.view.hero_hit(loser_idx)
	await ctx.view.pause(0.95)
	
	ctx.state.duel_move = true
	await MoveRules.move_player_to(ctx, winner_idx, winner.step + win_move, false, chain_depth + 1)
	ctx.state.duel_move = false
	if ctx.state.game_over:
		return
	
	ctx.state.linked = true # победа и поражение — одно событие
	ctx.state.duel_move = true
	await MoveRules.move_player_to(ctx, loser_idx, loser.step - lose_move, false, chain_depth + 1)
	ctx.state.duel_move = false
	ctx.state.linked = false
