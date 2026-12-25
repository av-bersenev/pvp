class_name TurnRules
extends RefCounted
# Правила одного хода: пропуск, бросок, окно реакции соперника, шаг, конец хода (атака чудища из логова, эффект клетки,
# сброс одноходовых эффектов, передача хода). Экран, кнопки, таймеры, ИИ и автотест вокруг хода остаются в game_board.gd:
# он вызывает play() и finish(), а между ними решает, что показать и кто ходит дальше.

# Чем закончилась первая половина хода (play)
enum Outcome {
	SKIPPED, # ход пропущен
	CANCELLED, # «Сфера безмолвия» отменила ход
	MOVED, # бросок и шаг сделаны, герой в фазе «после движения»
	GAME_OVER, # партия закончилась во время шага
}

# Начало хода: счётчик, пропуск, бросок, реакция соперника на выпавшее число и шаг.
# skip_announced: пропуск уже показан плашкой, строку в ленту не дублируем.
static func play(ctx: RulesContext, idx: int, skip_announced: bool) -> int:
	var state: GameState = ctx.state
	var p: PlayerState = state.players[idx]
	state.turn_count += 1

	if p.skip_turns > 0:
		p.skip_turns -= 1
		ctx.stat("turn_skipped")
		state.skipped_turn = true
		if not skip_announced:
			ctx.view.event(I18n.t("log.skipped") % [p.display_name(), p.skip_turns])
		print("%s пропустил ход (осталось: %d)" % [p.display_name(), p.skip_turns])
		return Outcome.SKIPPED

	_refund_old_cards(p)
	var dice: int = await DiceRules.roll_dice_for(ctx, idx, true)

	# соперник видит выпавшее число и может ответить: Сфера безмолвия / Корона власти
	state.turn_cancelled = false
	await ReactionRules.roll_window(ctx, idx, dice)
	if state.turn_cancelled:
		state.turn_cancelled = false
		ctx.view.event(I18n.t("log.silence") % p.display_name())
		print("Сфера безмолвия: ход %s отменён (выпало %d)" % [p.display_name(), dice])
		await ctx.view.pause(0.6)
		state.monster_pending = false # отменённый ход не заканчивается ни атакой чудища, ни эффектом клетки
		state.cell_pending = false
		return Outcome.CANCELLED

	var target_step: int = p.step + dice

	ctx.view.event(I18n.t("log.rolled") % [p.display_name(), dice])
	print("%s бросил %d (%d -> %d)" % [p.display_name(), dice, p.step, mini(target_step, GameData.FINISH_STEP)])

	if dice > 0:
		state.roll_walk = true
		await MoveRules.move_player_to(ctx, idx, target_step)
		state.roll_walk = false
	else:
		# 0 шагов: герой стоит на месте, эффект клетки повторно не срабатывает
		ctx.view.event(I18n.t("log.rolled0") % p.display_name())
		await ctx.view.pause(0.7)

	if state.game_over:
		return Outcome.GAME_OVER
	state.turn_phase = GameState.TurnPhase.POST_MOVE
	return Outcome.MOVED

# До 22.12.2026 «Двойной дракон» и «Книга» включались заранее. В старом сохранении такая карта вернётся в руку
static func _refund_old_cards(p: PlayerState) -> void:
	if p.double_next_roll:
		p.double_next_roll = false
		p.artifacts.append("double_dragon")
	if p.advantage_next_roll:
		p.advantage_next_roll = false
		if not ("spellbook" in p.artifacts):
			p.artifacts.append("spellbook")
		p.artifact_charges["spellbook"] = int(p.artifact_charges.get("spellbook", 0)) + 1

# Конец хода: атака чудища (если герой всё ещё в логове), отложенный эффект клетки, сброс одноходовых эффектов,
# ход переходит к сопернику. Всё, что случится по цепочке, срабатывает уже сразу (turn_ending).
static func finish(ctx: RulesContext) -> void:
	var state: GameState = ctx.state
	var idx: int = state.current_turn
	state.turn_ending = true
	if state.monster_pending:
		state.monster_pending = false
		var monster_id: String = GameData.monster_at(state.players[idx].step)
		if not monster_id.is_empty():
			await ctx.view.zoom_begin(idx, true)
			await MonsterRules.attack(ctx, idx, monster_id)
			await ctx.view.zoom_end()
		else:
			ctx.stat("lair_escape")
	if state.cell_pending:
		state.cell_pending = false
		ctx.stat("cell_at_end")
		await ctx.view.zoom_begin(idx, true)
		await CellRules.resolve_late(ctx, idx, 0)
		await ctx.view.zoom_end()
	state.turn_ending = false
	if state.game_over: # поединок на клетке мог довести героя до финиша
		return
	var opp: PlayerState = state.players[1 - state.current_turn]
	opp.guard_active = false
	if not state.skipped_turn:
		state.players[state.current_turn].voodoo = false # Кукла Вуду отработала весь этот ход (пропущенный ход её не тратит)
	state.skipped_turn = false
	state.fate["combo"] = 0
	state.turn_phase = GameState.TurnPhase.PRE_ROLL
	state.current_turn = 1 - state.current_turn
