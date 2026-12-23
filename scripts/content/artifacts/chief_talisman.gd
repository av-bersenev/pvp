extends ArtifactDef
# «Талисман вождя»: чудище рядом с соперником бьёт его, даже если он не в логове.

func _init() -> void:
	bot_value = 3.0
	group = "defense"
	shelf = 2

func block_reason(state: GameState, idx: int) -> String:
	var step: int = state.players[1 - idx].step
	return I18n.t("block.lair_far") % step if GameData.monster_near(step).is_empty() else ""

func apply(ctx: RulesContext, idx: int, picked: Dictionary) -> void:
	var opp: PlayerState = ctx.state.players[1 - idx]
	var mid: String = GameData.monster_near(opp.step)
	if mid.is_empty():
		return
	var m: Dictionary = GameData.MONSTERS[mid]
	punish(ctx, idx, int(m["skip"]))
	ctx.view.event(I18n.t("log.art_talisman") % [title(), GameData.monster_name(mid), opp.display_name(), m["skip"]])
	print("Талисман вождя: %s +%d пропуск(а) от «%s»" % [opp.display_name(), m["skip"], m["name"]])
	await ctx.view.relic(id, idx, show_data(ctx.state, idx, picked))

func show_data(state: GameState, idx: int, _picked: Dictionary) -> Dictionary:
	return {"monster": GameData.monster_near(state.players[1 - idx].step)}

func hint(state: GameState, idx: int) -> String:
	var step: int = state.players[1 - idx].step
	return I18n.t("note.talisman") % [step, GameData.monster_name(GameData.monster_near(step))]
