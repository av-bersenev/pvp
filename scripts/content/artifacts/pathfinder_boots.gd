extends ArtifactDef
# «Сапоги следопыта»: +1 к своим броскам до конца партии. Включаются сами, как только получены.

func _init() -> void:
	bot_value = 19.0
	group = "dice"
	shelf = 1
	on_take = true

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	ctx.state.players[idx].dice_modifier += 1
	ctx.impact(idx, "die_up", 1)
	ctx.view.event(I18n.t("log.art_plus") % [title(), ctx.state.players[idx].display_name()])
	await ctx.view.relic(id, idx)

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.boots") % (state.players[idx].dice_modifier + 1)
