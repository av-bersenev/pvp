extends ArtifactDef
# «Сломанный щит» (мини-артефакт): отменяет пропуск, с которого начался бы ход, — герой ходит. Остальные пропуски остаются.
# Предлагает его сама игра (TurnRules), из инвентаря не играется.

func _init() -> void:
	bot_value = 5.2
	group = "mini"
	shelf = 5
	in_skipped_turn = true

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	var p: PlayerState = ctx.state.players[idx]
	p.skip_turns -= 1
	p.lair_skips = mini(p.lair_skips, p.skip_turns)
	ctx.state.skip_lifted = true
	ctx.impact(idx, "freed", 1)
	ctx.view.event(I18n.t("log.broken_shield") % [title(), p.display_name()])
	print("Сломанный щит: %s отменил пропуск (осталось: %d)" % [p.display_name(), p.skip_turns])
	await ctx.view.relic(id, idx)

func bot_negate(_board: Node, _who: int) -> bool:
	return false
