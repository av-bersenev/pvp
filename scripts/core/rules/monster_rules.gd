class_name MonsterRules
extends RefCounted
# Атаки чудищ и окно реакции жертвы. Работает на состоянии партии (ctx.state), показывает через ctx.view.

# Атака чудища по остановившемуся герою. Реакции: Щит героя (отражает), Шлем сомнений (на противника).
static func attack(ctx: RulesContext, player_idx: int, monster_id: String) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	var opp: PlayerState = ctx.state.players[1 - player_idx]
	var m: Dictionary = GameData.MONSTERS[monster_id]
	var skip: int = int(m["skip"])

	ctx.stat("monster:" + monster_id)
	if m.get("once", false):
		p.king_attacked = true # атака «потрачена», даже если её отразили или перенаправили
	var reaction: String = await MonsterRules.window(ctx, player_idx, monster_id)
	if reaction == "negated":
		ctx.impact(player_idx, "block")
		await ctx.view.monster_shield(player_idx, monster_id)
	elif reaction != "redirected": # перенаправленный удар показывает «Шлем сомнений»
		await ctx.view.monster_lunge(player_idx, monster_id)
	if reaction == "negated":
		ctx.view.event(I18n.t("log.monster_blocked") % GameData.monster_name(monster_id))
		ctx.view.hero_flash(player_idx, Color("#6FB7FF"), 44.0, 0.5)
		await ctx.view.pause(0.9)
		return
	if reaction == "redirected":
		ctx.state.count_stat("monster_hits", 1 - player_idx)
		skip = GameData.HELM_SKIP # не зависит от чудища
		opp.skip_turns += skip
		ctx.impact(1 - player_idx, "skip", skip)
		ctx.view.event(I18n.t("log.lasso") % [GameData.monster_name(monster_id), opp.display_name(), skip])
		print("Шлем сомнений: «%s» перенаправлен на %s (+%d пропуск(а))" % [m["name"], opp.display_name(), skip])
		await ctx.view.relic("void_lasso", player_idx, {"monster": monster_id})
		return

	ctx.state.count_stat("monster_hits", player_idx)
	p.skip_turns += skip
	ctx.impact(player_idx, "skip", skip)
	ctx.view.hero_hit(player_idx, true)
	ctx.view.shake()
	ctx.view.event(I18n.t("log.monster_hit") % [p.step, GameData.monster_name(monster_id), p.display_name(), skip])
	print("Чудище «%s» (клетка %d): %s +%d пропуск(а)" % [m["name"], p.step, p.display_name(), skip])
	await ctx.view.pause(0.9)

# Реакция на атаку чудища по игроку victim_idx. Возвращает "negated" (Щит героя),
# "redirected" (Шлем сомнений) или "" (реакции нет).
static func window(ctx: RulesContext, victim_idx: int, monster_id: String) -> String:
	var victim: PlayerState = ctx.state.players[victim_idx]
	var m: Dictionary = GameData.MONSTERS[monster_id]

	if victim.shield_active:
		victim.shield_active = false
		print("Щит героя (%s) отразил атаку чудища «%s»" % [victim.display_name(), m["name"]])
		return "negated"

	var opts: Array = []
	if ArtifactRules.voodoo_blocks(ctx.state, victim_idx): # Кукла Вуду: в свой ход артефакты не играются, в том числе в ответ на удар чудища
		return ""
	if "hero_shield" in victim.artifacts:
		opts.append({"label": I18n.t("react.shield_monster"), "value": "hero_shield"})
	if "void_lasso" in victim.artifacts:
		opts.append({"label": I18n.t("react.lasso"), "value": "void_lasso"})
	if opts.is_empty():
		return ""
	opts.append({"label": I18n.t("react.pass"), "value": "__pass__"})

	var ans = await ctx.view.ask({"kind": "reaction"}, I18n.t("react.title") % victim.display_name(),
		I18n.t("react.monster_desc") % [GameData.monster_name(monster_id), m["skip"]], opts, victim_idx, ctx.view.monster_art(monster_id))
	if ans == "hero_shield":
		ArtifactRules.consume(ctx, victim_idx, "hero_shield")
		return "negated"
	if ans == "void_lasso":
		ArtifactRules.consume(ctx, victim_idx, "void_lasso")
		return "redirected"
	return ""
