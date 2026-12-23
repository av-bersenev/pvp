extends HeroDef
# Чак Кроули, «Яростный рёв»: отталкивает соперника, стоящего в 1–2 клетках, на 3 клетки от себя.

func _init() -> void:
	bot_value = 4.0
	bot_likes = {"lords_mark": 2.0}

func block_reason(state: GameState, idx: int) -> String:
	var dist: int = MoveRules.shared_distance(state, idx)
	if dist < 0:
		return I18n.t("block.branches")
	return I18n.t("block.dist12") % dist if dist < 1 or dist > 2 else ""

func activate(ctx: RulesContext, idx: int) -> void:
	var p: PlayerState = ctx.state.players[idx]
	var opp: PlayerState = ctx.state.players[1 - idx]
	var diff: int = opp.step - p.step
	p.hero_uses -= 1
	if await ReactionRules.hero_negated(ctx, idx):
		return
	var target_step: int = p.step + (3 if diff > 0 else -3)
	ctx.view.event(I18n.t("log.roar") % [p.display_name(), opp.display_name(), clampi(target_step, 0, GameData.FINISH_STEP)])
	print("Сила Чака: %s (%d -> %d)" % [opp.display_name(), opp.step, target_step])
	ctx.view.fx_ring(idx, p.step, Color("#E5483A"), 70.0, 0.55)
	ctx.view.hero_hit(1 - idx)
	await ctx.view.pause(0.8)
	await MoveRules.move_player_to(ctx, 1 - idx, target_step)
