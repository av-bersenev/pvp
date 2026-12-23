extends ArtifactDef
# «Двойной дракон»: удвоить уже выпавшее (или назначенное Мантией) число, до модификаторов.

func _init() -> void:
	bot_value = 8.0
	group = "dice"
	shelf = 5

const BOT_GAIN: float = 3.5 # удвоение должно дать хотя бы столько

func apply(ctx: RulesContext, _idx: int, _picked: Dictionary) -> void:
	ctx.state.roll_artifact = id # само число меняет on_roll

func on_roll(ctx: RulesContext, idx: int, raw: int) -> int:
	var p: PlayerState = ctx.state.players[idx]
	if not ArtifactRules.block_reason(ctx.state, idx, id, true).is_empty():
		return raw
	if not await play_on_roll(ctx, idx, raw, I18n.t("roll.double") % DiceRules.total(p, raw * 2), I18n.t("roll.double_desc") % [DiceRules.total(p, raw), DiceRules.mod_note(p)]):
		return raw
	if ctx.state.roll_artifact != id:
		return raw
	ctx.view.event(I18n.t("log.double") % [p.display_name(), raw * 2])
	print("Двойной дракон: %s удвоил бросок до %d" % [p.display_name(), raw * 2])
	ctx.impact(idx, "double")
	await ctx.view.relic(id, idx, {"raw": raw, "total": DiceRules.total(p, raw * 2), "mod": p.dice_modifier})
	return raw * 2

func bot_on_roll(board: Node, who: int, raw: int) -> bool:
	if BotAI.is_novice(board):
		return raw >= 3
	var mod: int = board.players[who].dice_modifier
	return BotAI.roll_value(board, who, maxi(raw * 2 + mod, 0)) - BotAI.roll_value(board, who, maxi(raw + mod, 0)) >= BOT_GAIN
