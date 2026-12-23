extends ArtifactDef
# «Отравленная стрела»: свой герой идёт на 3 клетки вперёд, соперник пропускает ход.

func _init() -> void:
	bot_value = 13.0
	self_moves = [3]
	group = "move"
	shelf = 3

func choose(ctx: RulesContext, idx: int) -> Variant:
	return await ask_confirm(ctx, idx, 3, I18n.t("choice.confirm3"), I18n.t("choice.poison") % ctx.state.players[1 - idx].display_name(),
		ctx.view.move_marks(idx, [{"value": 3, "delta": 3, "label": "+3"}], "self"))

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	var p: PlayerState = ctx.state.players[idx]
	punish(ctx, idx, 1)
	ctx.view.event(I18n.t("log.art_poison") % [title(), p.display_name(), ctx.state.players[1 - idx].display_name()])
	await ctx.view.zoom_begin(idx) # выстрел и бег стрелка — одним планом
	await ctx.view.relic(id, idx)
	ctx.state.linked = true # яд и шаг стрелка — одно событие
	await MoveRules.move_player_to(ctx, idx, p.step + 3)
	ctx.state.linked = false
	await ctx.view.zoom_end()

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.poison") % MoveRules.resolve_destination(state, idx, state.players[idx].step + 3)["step"]
