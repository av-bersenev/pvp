class_name ReactionRules
extends RefCounted
# Реакции на действия соперника (пока: Щит героя против силы героя). Работают на ctx.state, показывают через ctx.view.

# Реакция на способность героя hero_owner_idx, направленную на соперника: «Щит героя» отменяет её.
static func hero_negated(ctx: RulesContext, hero_owner_idx: int) -> bool:
	var victim_idx: int = 1 - hero_owner_idx
	var victim: PlayerState = ctx.state.players[victim_idx]
	var ability: String = GameData.hero_ability(ctx.state.players[hero_owner_idx].hero_id)

	if victim.shield_active:
		victim.shield_active = false
		ctx.view.event(I18n.t("log.shield_art") % ability)
		print("Щит героя (%s) отразил способность «%s»" % [victim.display_name(), ability])
		ctx.impact(victim_idx, "block")
		await ctx.view.shield(victim_idx, hero_owner_idx, false)
		await ctx.view.pause(0.8)
		return true
	if not ("hero_shield" in victim.artifacts):
		return false

	var opts: Array = [
		{"label": I18n.t("react.shield") % ability, "value": "hero_shield"},
		{"label": I18n.t("react.pass"), "value": "__pass__"},
	]
	var ans = await ctx.view.ask({"kind": "reaction"}, I18n.t("react.title") % victim.display_name(),
		I18n.t("react.hero_desc") % [ctx.state.players[hero_owner_idx].display_name(), ability], opts, victim_idx)
	if ans == "hero_shield":
		ArtifactRules.consume(ctx, victim_idx, "hero_shield")
		ctx.view.event(I18n.t("log.shield_art") % ability)
		ctx.impact(victim_idx, "block")
		await ctx.view.shield(victim_idx, hero_owner_idx, false)
		await ctx.view.pause(0.8)
		return true
	return false

static func artifact_negated(ctx: RulesContext, actor_idx: int, aid: String, choice: Dictionary = {}) -> bool:
	var victim_idx: int = 1 - actor_idx
	var victim: PlayerState = ctx.state.players[victim_idx]
	var aname: String = GameData.artifact_name(aid)
	var directed: bool = GameData.ARTIFACTS[aid].get("targets", false)

	# Щит, включённый заранее, срабатывает сам, без окна
	if directed and victim.shield_active:
		victim.shield_active = false
		ctx.view.event(I18n.t("log.shield_art") % aname)
		print("Щит героя (%s) отразил артефакт «%s»" % [victim.display_name(), aname])
		await ctx.view.artifact_try(aid, actor_idx, choice, "hero_shield") # сначала сам артефакт, потом защита от него
		ctx.impact(victim_idx, "block")
		await ctx.view.shield(victim_idx, actor_idx, aid == "diamond_arrow")
		await ctx.view.pause(0.8)
		return true

	var opts: Array = []
	if "black_king_rod" in victim.artifacts:
		opts.append({"label": I18n.t("react.rod") % aname, "value": "black_king_rod"})
	if directed and "hero_shield" in victim.artifacts:
		opts.append({"label": I18n.t("react.shield") % aname, "value": "hero_shield"})
	if opts.is_empty():
		return false
	opts.append({"label": I18n.t("react.pass"), "value": "__pass__"})

	var ans = await ctx.view.ask({"kind": "reaction", "against": aid}, I18n.t("react.title") % victim.display_name(),
		I18n.t("react.art_desc") % [ctx.state.players[actor_idx].display_name(), aname], opts, victim_idx)
	if ans == "black_king_rod" or ans == "hero_shield":
		ArtifactRules.consume(ctx, victim_idx, ans)
		ctx.view.event(I18n.t("log.cancelled") % [GameData.artifact_name(ans), aname])
		await ctx.view.artifact_try(aid, actor_idx, choice, ans)
		if ans == "hero_shield":
			ctx.impact(victim_idx, "block")
			await ctx.view.shield(victim_idx, actor_idx, aid == "diamond_arrow")
			await ctx.view.pause(0.8)
		else:
			ctx.impact(victim_idx, "negate")
			await ctx.view.relic("black_king_rod", victim_idx)
		return true
	return false

# Окно реакции после броска игрока roller_idx: соперник видит итог (result) и может сыграть «Сферу безмолвия»
# (отменить ход, герой не пойдёт) или «Корону власти» (пропуск 2 следующих ходов). Реакций можно сыграть несколько подряд.
static func roll_window(ctx: RulesContext, roller_idx: int, result: int) -> void:
	var responder_idx: int = 1 - roller_idx
	var responder: PlayerState = ctx.state.players[responder_idx]
	for _i in range(4):
		var opts: Array = []
		for aid in responder.artifacts:
			var a: Dictionary = GameData.ARTIFACTS[aid]
			if a.get("react_on", "") == "opp_turn" and ArtifactRules.block_reason(ctx.state, responder_idx, aid, true).is_empty():
				opts.append(ctx.view.artifact_option(aid))
		if opts.is_empty():
			return
		opts.append({"label": I18n.t("react.pass"), "value": "__pass__"})

		var ans = await ctx.view.ask({"kind": "reaction", "roll": result}, I18n.t("react.title") % responder.display_name(),
			I18n.t("react.roll_desc") % [ctx.state.players[roller_idx].display_name(), result], opts, responder_idx)
		if ans is String and GameData.ARTIFACTS.has(ans):
			await ArtifactRules.use(ctx, responder_idx, ans, true)
			if ctx.state.turn_cancelled or ctx.state.game_over:
				return
		else:
			return
