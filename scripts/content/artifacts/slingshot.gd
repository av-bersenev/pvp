extends ArtifactDef
# «Рогатка» (мини-артефакт): соперник отходит на 1 клетку назад, и клетка, куда он попал, срабатывает.

const BACK: int = 1
const LATE: int = 75 # отсюда бережливость уже не окупится

func _init() -> void:
	bot_value = 4.6
	group = "mini"
	shelf = 1

func block_reason(state: GameState, idx: int) -> String:
	return I18n.t("block.foe_at_start") if state.players[1 - idx].step <= 0 else ""

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	var foe: PlayerState = ctx.state.players[1 - idx]
	ctx.view.event(I18n.t("log.art_back") % [title(), foe.display_name(), BACK])
	await ctx.view.zoom_begin(1 - idx) # камень и шаг назад — одним планом
	await ctx.view.relic(id, idx)
	await MoveRules.move_player_to(ctx, 1 - idx, foe.step - BACK)
	await ctx.view.zoom_end()

# Одна клетка — мелочь: ждём, когда за спиной у соперника логово, ловушка или пропуск
func bot_worth(board: Node, idx: int) -> bool:
	return _harm(board, 1 - idx) >= (1.0 if board.players[idx].step >= LATE else 3.0)

func bot_negate(board: Node, who: int) -> bool:
	return _harm(board, who) >= 4.0

# Во что обойдётся герою шаг назад
func _harm(board: Node, victim: int) -> float:
	return float(BACK) - BotAI.landing_score(board, victim, maxi(board.players[victim].step - BACK, 0))

func hint(state: GameState, idx: int) -> String:
	var at: int = state.players[1 - idx].step
	return I18n.t("note.fireball") % [at, maxi(at - BACK, 0)]
