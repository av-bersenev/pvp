class_name TrapRules
extends RefCounted
# Ловушки на карте: запись в состоянии партии (ctx.state.traps) и значок через ctx.view.

static func spawn(ctx: RulesContext, cell_idx: int, owner_idx: int, kind: String) -> void:
	ctx.state.traps.append({"cell": cell_idx, "owner": owner_idx, "kind": kind, "node": ctx.view.trap_marker(cell_idx, owner_idx, kind)})

static func remove(ctx: RulesContext, trap: Dictionary) -> void:
	ctx.state.traps.erase(trap)
	ctx.view.trap_removed(trap["node"])

static func clear(ctx: RulesContext) -> void:
	for trap in ctx.state.traps:
		ctx.view.trap_discarded(trap["node"])
	ctx.state.traps.clear()
