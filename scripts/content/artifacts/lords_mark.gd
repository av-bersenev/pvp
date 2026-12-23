extends ArtifactDef
# «Метка владыки»: соперник идёт на 1–3 клетки вперёд или назад.

func _init() -> void:
	bot_value = 12.0
	group = "move"
	shelf = 5
	action = "inv.pick_cell"

func choose(ctx: RulesContext, idx: int) -> Variant:
	return await ask_shift(ctx, idx, 1 - idx, [-3, -2, -1, 1, 2, 3], 1, I18n.t("choice.opp_where") % ctx.state.players[1 - idx].display_name())

func apply(ctx: RulesContext, idx: int, picked: Dictionary) -> void:
	ctx.view.event(I18n.t("log.art_shift") % [title(), ctx.state.players[1 - idx].display_name(), int(picked["value"])])
	await shift(ctx, 1 - idx, int(picked["value"]))

func bot_param(board: Node, who: int, v: int) -> Variant:
	return -float(v) - BotAI.landing_score(board, 1 - who, board.players[1 - who].step + v)

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.mark") % state.players[1 - idx].step
