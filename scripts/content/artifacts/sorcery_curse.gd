extends ArtifactDef
# «Колдовские чары»: −1 к броскам соперника до конца партии.

func _init() -> void:
	bot_value = 20.0
	group = "dice"
	shelf = 2

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	var opp: PlayerState = ctx.state.players[1 - idx]
	opp.dice_modifier -= 1
	ctx.impact(1 - idx, "die_down", -1)
	ctx.view.event(I18n.t("log.art_minus") % [title(), opp.display_name()])
	await ctx.view.relic(id, idx)

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.curse") % (state.players[1 - idx].dice_modifier - 1)
