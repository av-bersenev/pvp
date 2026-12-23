extends ArtifactDef
# «Мантия фортуны»: назначить число своего броска в этом ходу; герой идёт сразу.

func _init() -> void:
	bot_value = 1.0
	group = "dice"
	shelf = 4
	action = "inv.pick_number"

func block_reason(state: GameState, _idx: int) -> String:
	return I18n.t("block.before_roll") if state.turn_phase == GameState.TurnPhase.POST_MOVE else ""

func choose(ctx: RulesContext, idx: int) -> Variant:
	var opts := []
	var moves := []
	for n in range(1, 7):
		opts.append({"label": I18n.t("choice.roll_n") % n, "value": n, "icon": ctx.view.dice_face_icon(n)})
		moves.append({"value": n, "delta": bot_own_step(ctx.state.players[idx], n), "label": str(n)})
	opts.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
	var ans = await ctx.view.ask_board({"kind": "param", "artifact": id}, title(), I18n.t("choice.roll_pick"), opts, ctx.view.move_marks(idx, moves, "self"), idx)
	return null if RulesContext.is_cancel(ans) else choice(ans)

func apply(ctx: RulesContext, idx: int, picked: Dictionary) -> void:
	var p: PlayerState = ctx.state.players[idx]
	p.fixed_roll = int(picked["value"])
	ctx.view.event(I18n.t("log.art_fixed") % [title(), p.fixed_roll])
	await ctx.view.mantle(p.fixed_roll)
	await ctx.view.pause(0.8)

func bot_param(board: Node, who: int, v: int) -> Variant:
	return BotAI.roll_value(board, who, bot_own_step(board.players[who], v))

func bot_own_step(me: PlayerState, v: int) -> Variant:
	return maxi(v + me.dice_modifier, 0)

func hint(_state: GameState, _idx: int) -> String:
	return I18n.t("note.mantle")
