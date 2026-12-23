extends ArtifactDef
# «Книга заклинаний»: увидел своё число — перебросил. Новое окончательное, если не потратить ещё один заряд.

func _init() -> void:
	bot_value = 7.0
	group = "dice"
	shelf = 3

func apply(ctx: RulesContext, _idx: int, _picked: Dictionary) -> void:
	ctx.state.roll_artifact = id # само число меняет on_roll

func on_roll(ctx: RulesContext, idx: int, raw: int) -> int:
	var p: PlayerState = ctx.state.players[idx]
	while ArtifactRules.block_reason(ctx.state, idx, id, true).is_empty():
		if not await play_on_roll(ctx, idx, raw, I18n.t("roll.reroll"), I18n.t("roll.reroll_desc") % [DiceRules.total(p, raw), DiceRules.mod_note(p)]):
			break
		if ctx.state.roll_artifact != id:
			continue # соперник отменил Книгу
		var old: int = raw
		raw = ctx.base_roll()
		ctx.impact(idx, "reroll")
		await ctx.view.relic(id, idx, {"from": old, "to": raw, "total": DiceRules.total(p, raw), "mod": p.dice_modifier})
		ctx.view.event(I18n.t("log.spellbook") % [p.display_name(), old, raw])
		print("Книга заклинаний: %s перебросил %d -> %d" % [p.display_name(), old, raw])
	return raw

# перебросить, если средний бросок лучше выпавшего
func bot_on_roll(board: Node, who: int, raw: int) -> bool:
	if BotAI.is_novice(board):
		return raw <= 2
	var mod: int = board.players[who].dice_modifier
	var average: float = 0.0
	for n in range(1, 7):
		average += BotAI.roll_value(board, who, maxi(n + mod, 0)) / 6.0
	return BotAI.roll_value(board, who, maxi(raw + mod, 0)) < average - 0.5
