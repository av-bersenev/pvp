extends ArtifactDef
# «Алмазная стрела»: соперник отходит на 1–5 клеток назад.

func _init() -> void:
	bot_value = 9.0
	group = "move"
	shelf = 2
	action = "inv.pick_cell"

func choose(ctx: RulesContext, idx: int) -> Variant:
	return await ask_shift(ctx, idx, 1 - idx, range(1, 6), -1, I18n.t("choice.push_back") % ctx.state.players[1 - idx].display_name())

func apply(ctx: RulesContext, idx: int, picked: Dictionary) -> void:
	ctx.view.arrow_hit(1 - idx)
	ctx.view.event(I18n.t("log.art_back") % [title(), ctx.state.players[1 - idx].display_name(), picked["value"]])
	await shift(ctx, 1 - idx, -int(picked["value"]))

# чем дальше назад, тем лучше, особенно если соперник встанет на опасную клетку
func bot_param(board: Node, who: int, v: int) -> Variant:
	return float(v) - BotAI.landing_score(board, 1 - who, maxi(board.players[1 - who].step - v, 0))

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.arrow") % state.players[1 - idx].step
