extends HeroDef
# Джейн, «Шаг в тени»: после следующего перемещения соперника (до него не больше 2 клеток) встаёт сразу позади (MoveRules).

func _init() -> void:
	bot_value = 1.0

func block_reason(state: GameState, idx: int) -> String:
	var dist: int = MoveRules.shared_distance(state, idx)
	if dist < 0:
		return I18n.t("block.branches")
	return I18n.t("block.dist2") % dist if dist > 2 else ""

func activate(ctx: RulesContext, idx: int) -> void:
	var p: PlayerState = ctx.state.players[idx]
	var opp: PlayerState = ctx.state.players[1 - idx]
	p.hero_uses -= 1
	if await ReactionRules.hero_negated(ctx, idx):
		return
	p.shadow_active = true
	ctx.view.event(I18n.t("log.shadow_set") % [p.display_name(), opp.display_name()])
	print("Сила Джейн активирована (цель: %s)" % opp.display_name())
	await ctx.view.pause(1.0)
