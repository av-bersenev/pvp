extends ArtifactDef
# «Корона власти»: соперник пропускает 2 хода. Сыграна в ответ на его бросок — он остаётся на месте, и этот ход уже
# первый из двух.

const TURNS: int = 2

func _init() -> void:
	bot_value = 16.0
	bot_reaction = 4
	group = "control"
	shelf = 2

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	var foe: PlayerState = ctx.state.players[1 - idx]
	var answer: bool = idx != ctx.state.current_turn
	if answer:
		ctx.state.turn_cancelled = true
	foe.skip_turns += TURNS - 1 if answer else TURNS
	ctx.impact(1 - idx, "skip", TURNS)
	ctx.view.event(I18n.t("log.crown_answer" if answer else "log.art_skip2") % [title(), foe.display_name()])
	await ctx.view.relic(id, idx)

func hint(_state: GameState, _idx: int) -> String:
	return I18n.t("note.crown")
