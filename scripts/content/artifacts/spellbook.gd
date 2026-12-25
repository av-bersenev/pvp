extends ArtifactDef
# «Книга заклинаний»: увидел своё число — перебросил. Новое окончательное, если не потратить ещё один заряд.

func _init() -> void:
	bot_value = 7.0
	group = "dice"
	shelf = 3

func apply(ctx: RulesContext, _idx: int, _picked: Dictionary) -> void:
	ctx.state.roll_artifact = id # само число меняет on_roll

# назначенное «Мантией» число — не бросок, а изменённое другим артефактом перебрасывать поздно
func fits_roll(roll: TurnRoll) -> bool:
	return not roll.fixed and not roll.changed

func roll_label(_p: PlayerState, _roll: TurnRoll) -> String:
	return I18n.t("roll.reroll")

func on_roll(ctx: RulesContext, idx: int, roll: TurnRoll) -> void:
	var p: PlayerState = ctx.state.players[idx]
	var old: int = roll.raw
	roll.raw = ctx.base_roll()
	roll.fresh = true
	ctx.impact(idx, "reroll")
	await ctx.view.relic(id, idx, {"from": old, "to": roll.raw, "total": roll.total(p), "mod": p.dice_modifier + roll.bonus})
	ctx.view.event(I18n.t("log.art_reroll") % [title(), p.display_name(), old, roll.raw])
	print("%s: %s перебросил %d -> %d" % [GameData.ARTIFACTS[id]["name"], p.display_name(), old, roll.raw])

# перебросить, если средний бросок лучше выпавшего
func bot_on_roll(board: Node, who: int, roll: TurnRoll) -> bool:
	var raw: int = roll.raw
	if BotAI.is_novice(board):
		return raw <= 2
	var mod: int = board.players[who].dice_modifier
	var average: float = 0.0
	for n in range(1, 7):
		average += BotAI.roll_value(board, who, maxi(n + mod, 0)) / 6.0
	return BotAI.roll_value(board, who, maxi(raw + mod, 0)) < average - 0.5
