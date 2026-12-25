extends ArtifactDef
# «Подкова»: +2 клетки к своему выпавшему числу, только на этот бросок. Есть у каждого с начала партии, пропадает за порталом.

const BONUS: int = 2

func _init() -> void:
	bot_value = 7.5
	group = "dice"
	shelf = 6

func apply(ctx: RulesContext, _idx: int, _picked: Dictionary) -> void:
	ctx.state.roll_artifact = id # само число меняет on_roll

func fits_roll(_roll: TurnRoll) -> bool:
	return true

func roll_label(p: PlayerState, roll: TurnRoll) -> String:
	return I18n.t("roll.bonus") % [BONUS, roll_total(p, roll)]

func roll_total(p: PlayerState, roll: TurnRoll) -> int:
	return maxi(0, roll.raw + roll.bonus + BONUS + p.dice_modifier)

func on_roll(ctx: RulesContext, idx: int, roll: TurnRoll) -> void:
	var p: PlayerState = ctx.state.players[idx]
	roll.bonus += BONUS
	ctx.view.event(I18n.t("log.horseshoe") % [p.display_name(), BONUS, roll.total(p)])
	print("Подкова: %s прибавил %d к броску, итог %d" % [p.display_name(), BONUS, roll.total(p)])
	ctx.impact(idx, "bonus", BONUS)
	await ctx.view.relic(id, idx, {"raw": roll.raw, "bonus": BONUS, "total": roll.total(p), "mod": p.dice_modifier})

# Две клетки пригодятся всегда, поэтому ждём хорошей клетки; если этим ходом уже портал — играем, лишь бы не во вред
func bot_on_roll(board: Node, who: int, raw: int, bonus: int) -> bool:
	var p: PlayerState = board.players[who]
	var now: int = maxi(0, raw + bonus + p.dice_modifier)
	var gain: float = BotAI.roll_value(board, who, now + BONUS) - BotAI.roll_value(board, who, now)
	if p.step + now >= GameData.PORTAL_FROM:
		return gain > 0.0
	return gain >= (2.0 if p.step + now >= 26 else 4.0)
