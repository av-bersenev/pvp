extends HeroDef
# Фатих, «Невидимые страницы»: заставляет соперника перебросить кубик, в том числе в поединке.

func _init() -> void:
	bot_value = 6.0
	bot_likes = {"hero_shield": 3.0} # Щит защищает и его самого

func is_automatic() -> bool:
	return true

func on_foe_roll(ctx: RulesContext, idx: int, result: int) -> bool:
	var me: PlayerState = ctx.state.players[idx]
	var roller: PlayerState = ctx.state.players[1 - idx]
	if me.hero_uses <= 0:
		return false
	var opts := [
		{"label": I18n.t("modal.force_reroll") % me.hero_uses, "value": true},
		{"label": I18n.t("modal.keep") % result, "value": false}
	]
	var ans = await ctx.view.ask({"kind": "reroll", "result": result, "auto": result >= 5},
		I18n.t("modal.reroll_title") % me.display_name(), I18n.t("modal.reroll_desc") % [roller.display_name(), result, DiceRules.mod_note(roller)], opts, idx)
	if ans != true:
		return false
	me.hero_uses -= 1
	if await ReactionRules.hero_negated(ctx, idx):
		print("Переброс Фатиха отменён Щитом героя, остаётся %d" % result)
		return false
	count_use(ctx, idx)
	ctx.view.event(I18n.t("log.reroll") % result)
	await ctx.view.hero_call(idx)
	ctx.impact(1 - idx, "reroll")
	print("Фатих заставил %s перебросить %d (ост. зарядов: %d)" % [roller.display_name(), result, me.hero_uses])
	await ctx.view.pause(0.7)
	return true

func bot_reroll(board: Node, result: int) -> bool:
	return result >= (6 if BotAI.is_novice(board) else 4)
