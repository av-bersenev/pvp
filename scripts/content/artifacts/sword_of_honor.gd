extends ArtifactDef
# «Меч чести»: свой герой идёт на 1–5 клеток вперёд.

func _init() -> void:
	bot_value = 10.0
	self_moves = [1, 2, 3, 4, 5]
	group = "move"
	shelf = 1
	action = "inv.pick_cell"

func choose(ctx: RulesContext, idx: int) -> Variant:
	return await ask_shift(ctx, idx, idx, range(1, 6), 1, I18n.t("choice.own_fwd"))

func apply(ctx: RulesContext, idx: int, picked: Dictionary) -> void:
	ctx.view.event(I18n.t("log.art_fwd") % [title(), ctx.state.players[idx].display_name(), picked["value"]])
	await shift(ctx, idx, int(picked["value"]))

func bot_param(board: Node, who: int, v: int) -> Variant:
	return float(v) + BotAI.landing_score(board, who, board.players[who].step + v)

func bot_own_step(_me: PlayerState, v: int) -> Variant:
	return v

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.self") % state.players[idx].step
