extends ArtifactDef
# «Гарпун клана Ветвей»: герои меняются местами, если до соперника 1–4 клетки общего трека.

func _init() -> void:
	bot_value = 4.0
	group = "move"
	shelf = 6

func block_reason(state: GameState, idx: int) -> String:
	var p: PlayerState = state.players[idx]
	var opp: PlayerState = state.players[1 - idx]
	var dist: int = MoveRules.shared_distance(state, idx)
	if dist < 1 or dist > 4:
		return I18n.t("block.dist4") % (I18n.t("block.diff_branches") if dist < 0 else I18n.t("block.now_n") % dist)
	if opp.guard_active and opp.step > p.step: # «Сторожевой пёс» не пускает вперёд, в том числе обменом
		return I18n.t("block.harpoon_guard")
	return ""

func choose(ctx: RulesContext, idx: int) -> Variant:
	var p: PlayerState = ctx.state.players[idx]
	var opp: PlayerState = ctx.state.players[1 - idx]
	var marks: Array = ctx.view.move_marks(idx, [{"value": 1, "delta": opp.step - p.step, "label": "↔"}], "self") \
		+ ctx.view.move_marks(1 - idx, [{"value": 1, "delta": p.step - opp.step, "label": "↔"}], "enemy")
	return await ask_confirm(ctx, idx, 1, I18n.t("choice.confirm_swap"), I18n.t("choice.swap") % [opp.display_name(), opp.step], marks)

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	ctx.view.event(I18n.t("log.art_swap") % [title(), ctx.state.players[idx].display_name(), ctx.state.players[1 - idx].display_name()])
	await MoveRules.swap_places(ctx, idx)

# обмен показывает MoveRules.swap_places; отсюда данные берёт только показ отменённого гарпуна
func show_data(state: GameState, idx: int, _picked: Dictionary) -> Dictionary:
	return {"a": state.players[idx].step, "b": state.players[1 - idx].step}

# обмен выгоден тому, кто сзади, и только если новая клетка не хуже прежней
func bot_worth(board: Node, idx: int) -> bool:
	var me = board.players[idx]
	var opp = board.players[1 - idx]
	return opp.step > me.step and BotAI.landing_score(board, idx, opp.step) >= BotAI.landing_score(board, 1 - idx, me.step) - 1.0 \
		and BotAI.landing_score(board, idx, opp.step) > -5.0

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.harpoon") % [state.players[idx].step, state.players[1 - idx].step]
