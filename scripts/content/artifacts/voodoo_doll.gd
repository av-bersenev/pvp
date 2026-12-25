extends ArtifactDef
# «Кукла Вуду»: в свой следующий настоящий ход соперник не играет артефакты (запрет — ArtifactRules.voodoo_blocks).

func _init() -> void:
	bot_value = 6.0
	group = "control"
	shelf = 5

func block_reason(state: GameState, idx: int) -> String:
	return I18n.t("block.voodoo_set") if state.players[1 - idx].voodoo else ""

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	var opp: PlayerState = ctx.state.players[1 - idx]
	opp.voodoo = true
	ctx.impact(1 - idx, "ban")
	ctx.view.event(I18n.t("log.art_voodoo") % [title(), opp.display_name()])
	print("Кукла Вуду: %s не сможет играть артефакты в свой следующий ход" % opp.display_name())
	await ctx.view.relic(id, idx)

# запрет бьёт только по тому, у кого есть что играть; ради одних «Шара» и «Подковы» куклу не тратим
func bot_worth(board: Node, idx: int) -> bool:
	return board.players[1 - idx].artifacts.any(func(aid): return not GameData.is_kit(aid))

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.voodoo") % state.players[1 - idx].artifacts.size()
