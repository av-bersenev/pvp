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
		await ctx.view.shield(victim_idx, hero_owner_idx, false)
		await ctx.view.pause(0.8)
		return true
	return false
