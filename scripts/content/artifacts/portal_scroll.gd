extends ArtifactDef
# «Свиток портала»: свой герой переносится на 1–3 клетки вперёд или назад.

func _init() -> void:
	bot_value = 11.0
	self_moves = [-3, -2, -1, 1, 2, 3]
	group = "move"
	shelf = 4
	action = "inv.pick_cell"

func choose(ctx: RulesContext, idx: int) -> Variant:
	return await ask_shift(ctx, idx, idx, self_moves, 1, I18n.t("choice.own_where"))

func apply(ctx: RulesContext, idx: int, picked: Dictionary) -> void:
	ctx.view.event(I18n.t("log.art_shift") % [title(), ctx.state.players[idx].display_name(), int(picked["value"])])
	await shift(ctx, idx, int(picked["value"]))

func bot_param(board: Node, who: int, v: int) -> Variant:
	return float(v) + BotAI.landing_score(board, who, board.players[who].step + v)

func bot_own_step(_me: PlayerState, v: int) -> Variant:
	return v

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.self") % state.players[idx].step
