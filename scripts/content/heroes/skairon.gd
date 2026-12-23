extends HeroDef
# Скайрон Подземный, «Бросить кости»: два скелета на выбранных клетках; соперник, вставший на скелета, отходит на 2 клетки (MoveRules).

func _init() -> void:
	bot_value = 5.0
	bot_likes = {"joker_trap": 6.0} # две ловушки Скайрона и две Джокера перекрывают больше клеток
	action = "inv.pick_cell"
	counts_at_start = false

func activate(ctx: RulesContext, idx: int) -> void:
	var p: PlayerState = ctx.state.players[idx]
	var cells: Array[int] = []
	for slot in range(1, 3):
		var chosen = await ctx.view.pick_trap_cell(idx, I18n.t("choice.bones") % slot, I18n.t("choice.skeleton_cell"), 1, cells)
		if RulesContext.is_cancel(chosen):
			return
		cells.append(int(chosen))
	p.hero_uses -= 1
	count_use(ctx, idx)
	for c in cells:
		TrapRules.spawn(ctx, c, idx, "skeleton")
	ctx.view.event(I18n.t("log.skeletons") % [cells[0], cells[1]])
	print("Сила Скайрона: скелеты на клетках %s" % [str(cells)])
	await ctx.view.pause(1.0)
