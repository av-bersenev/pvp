extends ArtifactDef
# «Двойной дракон»: удвоить уже выпавшее (или назначенное Мантией) число, до модификаторов.

func _init() -> void:
	bot_value = 8.0
	group = "dice"
	shelf = 5

const BOT_GAIN: float = 3.5 # удвоение должно дать хотя бы столько

func apply(ctx: RulesContext, _idx: int, _picked: Dictionary) -> void:
	ctx.state.roll_artifact = id # само число меняет on_roll

func fits_roll(_roll: TurnRoll) -> bool:
	return true

func roll_label(p: PlayerState, roll: TurnRoll) -> String:
	return I18n.t("roll.double") % roll_total(p, roll)

func roll_total(p: PlayerState, roll: TurnRoll) -> int:
	return maxi(0, roll.raw * 2 + roll.bonus + p.dice_modifier)

func on_roll(ctx: RulesContext, idx: int, roll: TurnRoll) -> void:
	var p: PlayerState = ctx.state.players[idx]
	var raw: int = roll.raw
	roll.raw = raw * 2
	roll.changed = true
	ctx.view.event(I18n.t("log.double") % [p.display_name(), roll.raw])
	print("Двойной дракон: %s удвоил бросок до %d" % [p.display_name(), roll.raw])
	ctx.impact(idx, "double")
	await ctx.view.relic(id, idx, {"raw": raw, "total": roll.total(p), "mod": p.dice_modifier + roll.bonus})

func bot_on_roll(board: Node, who: int, raw: int, bonus: int) -> bool:
	if BotAI.is_novice(board):
		return raw >= 3
	var mod: int = board.players[who].dice_modifier + bonus
	return BotAI.roll_value(board, who, maxi(raw * 2 + mod, 0)) - BotAI.roll_value(board, who, maxi(raw + mod, 0)) >= BOT_GAIN
