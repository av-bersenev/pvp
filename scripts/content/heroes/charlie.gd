extends HeroDef
# Чарли, «Сторожевой пёс»: один ход соперник не может пройти мимо него (сам запрет — MoveRules.resolve_destination).

func _init() -> void:
	bot_value = 3.0
	bot_likes = {"pathfinder_boots": 2.0}

func activate(ctx: RulesContext, idx: int) -> void:
	var p: PlayerState = ctx.state.players[idx]
	p.hero_uses -= 1
	p.guard_active = true
	ctx.view.event(I18n.t("log.guard") % p.display_name())
	print("Сила Чарли активирована на клетке %d" % p.step)
	await ctx.view.pause(1.0)

# держит пса, пока соперник не окажется позади него на общем треке
func bot_should_use(board: Node, idx: int) -> bool:
	var step: int = board.players[idx].step
	return step >= GameData.SHARED_START and board.players[1 - idx].step < step
