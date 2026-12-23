extends ArtifactDef
# «Щит героя»: отражает следующую атаку на героя. Заранее включается здесь, в ответ играется из окон ReactionRules и MonsterRules.

func _init() -> void:
	bot_value = 17.0
	bot_reaction = 3
	group = "defense"
	shelf = 1
	in_skipped_turn = true

func block_reason(state: GameState, idx: int) -> String:
	return I18n.t("block.shield_on") if state.players[idx].shield_active else ""

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	ctx.state.players[idx].shield_active = true
	ctx.view.event(I18n.t("log.art_shield") % [title(), ctx.state.players[idx].display_name()])
	await ctx.view.pause(0.9)

func hint(_state: GameState, _idx: int) -> String:
	return I18n.t("note.shield")
