extends ArtifactDef
# «Ловушка Джокера»: две ловушки на выбранных клетках; соперник, вставший на неё, пропускает 2 хода (см. MoveRules).

func _init() -> void:
	bot_value = 2.0
	group = "control"
	shelf = 4
	action = "inv.pick_cell"

func choose(ctx: RulesContext, idx: int) -> Variant:
	var cells: Array[int] = []
	for slot in range(1, 3):
		var picked = await ctx.view.pick_trap_cell(idx, "%s (%d/2)" % [title(), slot], I18n.t("choice.trap_cell"), 1, cells, [GameData.PORTAL_FROM])
		if RulesContext.is_cancel(picked):
			return null
		cells.append(int(picked))
	return choice(null, cells)

func apply(ctx: RulesContext, idx: int, picked: Dictionary) -> void:
	var cells: Array[int] = picked["cells"]
	await ctx.view.relic(id, idx, show_data(ctx.state, idx, picked)) # метки прилетают на клетки, потом встают ловушки
	for c in cells:
		TrapRules.spawn(ctx, c, idx, "joker")
	ctx.view.event(I18n.t("log.art_traps") % [title(), cells[0], cells[1]])
	print("Ловушки Джокера: клетки %s" % [str(cells)])

func show_data(_state: GameState, _idx: int, picked: Dictionary) -> Dictionary:
	return {"cells": picked["cells"]}

func hint(state: GameState, idx: int) -> String:
	return I18n.t("note.joker") % state.players[1 - idx].step
