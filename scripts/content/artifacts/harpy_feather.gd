extends ArtifactDef
# «Перо гарпии» (мини-артефакт): +1 или −1 к своему выпавшему числу, на выбор. Прибавка не удваивается «Двойным драконом».

const LATE: int = 75

func _init() -> void:
	bot_value = 4.4
	roll_picks = [1, -1]
	group = "mini"
	shelf = 4

func apply(ctx: RulesContext, _idx: int, _picked: Dictionary) -> void:
	ctx.state.roll_artifact = id # само число меняет on_roll

func fits_roll(_roll: TurnRoll) -> bool:
	return true

func roll_label(p: PlayerState, roll: TurnRoll) -> String:
	return I18n.t("roll.bonus" if roll.pick > 0 else "roll.malus") % [absi(roll.pick), roll_total(p, roll)]

func roll_total(p: PlayerState, roll: TurnRoll) -> int:
	return maxi(0, roll.raw + roll.bonus + roll.pick + p.dice_modifier)

func on_roll(ctx: RulesContext, idx: int, roll: TurnRoll) -> void:
	var p: PlayerState = ctx.state.players[idx]
	roll.bonus += roll.pick
	ctx.view.event(I18n.t("log.feather") % [title(), p.display_name(), "+1" if roll.pick > 0 else "−1", roll.total(p)])
	print("Перо гарпии: %s меняет бросок на %+d, итог %d" % [p.display_name(), roll.pick, roll.total(p)])
	ctx.impact(idx, "bonus", roll.pick)
	await ctx.view.relic(id, idx, {"raw": roll.raw, "bonus": roll.pick, "total": roll.total(p), "mod": p.dice_modifier + roll.bonus - roll.pick})

# Ради одной клетки не тратим: ждём броска, который она спасёт или сделает удачным
func bot_on_roll(board: Node, who: int, roll: TurnRoll) -> bool:
	var p: PlayerState = board.players[who]
	var gain: float = BotAI.roll_value(board, who, roll_total(p, roll)) - BotAI.roll_value(board, who, roll.total(p))
	return gain >= (1.0 if p.step >= LATE else 3.0)

func bot_negate(_board: Node, _who: int) -> bool:
	return false
