extends ArtifactDef
# «Ржавый кинжал» (мини-артефакт): свой герой идёт на 1 клетку вперёд, и клетка, куда он попал, срабатывает.

const LATE: int = 75

func _init() -> void:
	bot_value = 5.4
	self_moves = [1]
	group = "mini"
	shelf = 3

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	var p: PlayerState = ctx.state.players[idx]
	ctx.view.event(I18n.t("log.art_fwd") % [title(), p.display_name(), 1])
	await ctx.view.zoom_begin(idx)
	await ctx.view.relic(id, idx)
	await MoveRules.move_player_to(ctx, idx, p.step + 1)
	await ctx.view.zoom_end()

# Бережём для полезной клетки впереди или чтобы сойти с плохой
func bot_worth(board: Node, idx: int) -> bool:
	if BotAI._must_escape(board, idx):
		return BotAI._escapes(board, idx, 1)
	return 1.0 + BotAI.landing_score(board, idx, board.players[idx].step + 1) >= (1.0 if board.players[idx].step >= LATE else 3.0)

func bot_negate(_board: Node, _who: int) -> bool:
	return false

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.dagger") % MoveRules.resolve_destination(state, idx, state.players[idx].step + 1)["step"]
