extends ArtifactDef
# «Огненный шар»: соперник отлетает на 2 клетки назад. Есть у каждого с начала партии, пропадает за порталом.

const BACK: int = 2

func _init() -> void:
	bot_value = 8.5
	group = "move"
	shelf = 7

func block_reason(state: GameState, idx: int) -> String:
	return I18n.t("block.foe_at_start") if state.players[1 - idx].step <= 0 else ""

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	ctx.view.arrow_hit(1 - idx)
	ctx.view.event(I18n.t("log.art_back") % [title(), ctx.state.players[1 - idx].display_name(), BACK])
	await shift(ctx, 1 - idx, -BACK)

# Бережём для клетки, на которой соперник ещё и потеряет ход; перед порталом бросаем, если хоть чем-то вредит
func bot_worth(board: Node, idx: int) -> bool:
	var foe: PlayerState = board.players[1 - idx]
	var gain: float = float(BACK) - BotAI.landing_score(board, 1 - idx, maxi(foe.step - BACK, 0)) + BotAI.landing_score(board, 1 - idx, foe.step) * 0.5
	return gain >= (1.0 if board.players[idx].step >= LAST_CHANCE else 3.5)

const LAST_CHANCE: int = 25 # отсюда портал может случиться уже в этот или следующий ход

func hint(state: GameState, idx: int) -> String:
	var at: int = state.players[1 - idx].step
	return I18n.t("note.fireball") % [at, maxi(at - BACK, 0)]
