extends ArtifactDef
# «Корона власти»: соперник пропускает 2 хода. Играется и в ответ на его бросок.

func _init() -> void:
	bot_value = 16.0
	bot_reaction = 4
	group = "control"
	shelf = 2

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	punish(ctx, idx, 2)
	ctx.view.event(I18n.t("log.art_skip2") % [title(), ctx.state.players[1 - idx].display_name()])
	await ctx.view.relic(id, idx)

func hint(_state: GameState, _idx: int) -> String:
	return I18n.t("note.crown")
