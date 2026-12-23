extends HeroDef
# Лжеричард VII, «Поединок веры»: вызывает соперника на поединок, победитель +3 клетки, проигравший −3.

func _init() -> void:
	bot_value = 2.5

func show_call(ctx: RulesContext, idx: int) -> void:
	await ctx.view.duel_call(idx)

func activate(ctx: RulesContext, idx: int) -> void:
	ctx.state.players[idx].hero_uses -= 1
	if await ReactionRules.hero_negated(ctx, idx):
		return
	await CellRules.run_duel(ctx, idx, true)
