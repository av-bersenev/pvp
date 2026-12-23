extends ArtifactDef
# «Скипетр сновидений»: соперник не дальше 1 клетки пропускает 3 хода.

func _init() -> void:
	bot_value = 5.0
	group = "control"
	shelf = 1

func block_reason(state: GameState, idx: int) -> String:
	var dist: int = MoveRules.shared_distance(state, idx)
	if dist < 0 or dist > 1:
		return I18n.t("block.dist1") % (I18n.t("block.diff_branches") if dist < 0 else I18n.t("block.now_n") % dist)
	return ""

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	punish(ctx, idx, 3)
	ctx.view.event(I18n.t("log.art_skip3") % [title(), ctx.state.players[1 - idx].display_name()])
	await ctx.view.relic(id, idx)

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.scepter") % MoveRules.shared_distance(state, idx)
