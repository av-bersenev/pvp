class_name TurnRules
extends RefCounted
# Правила одного хода: пропуск, окно реакции соперника, бросок и шаг, конец хода (атака чудища из логова,
# сброс одноходовых эффектов, передача хода). Экран, кнопки, таймеры, ИИ и автотест вокруг хода остаются в game_board.gd:
# он вызывает play() и finish(), а между ними решает, что показать и кто ходит дальше.

# Чем закончилась первая половина хода (play)
enum Outcome {
	SKIPPED, # ход пропущен
	CANCELLED, # «Сфера безмолвия» отменила ход
	MOVED, # бросок и шаг сделаны, герой в фазе «после движения»
	GAME_OVER, # партия закончилась во время шага
}

# Начало хода: счётчик, пропуск, реакция соперника перед броском, бросок и шаг.
# skip_announced: пропуск уже показан плашкой, строку в ленту не дублируем.
static func play(ctx: RulesContext, idx: int, skip_announced: bool) -> int:
	var state: GameState = ctx.state
	var p: PlayerState = state.players[idx]
	state.turn_count += 1

	if p.skip_turns > 0:
		p.skip_turns -= 1
		state.skipped_turn = true
		if not skip_announced:
			ctx.view.event(I18n.t("log.skipped") % [p.display_name(), p.skip_turns])
		print("%s пропустил ход (осталось: %d)" % [p.display_name(), p.skip_turns])
		return Outcome.SKIPPED

	# Окно реакции соперника перед броском: Сфера безмолвия / Корона власти
	state.turn_cancelled = false
	await ReactionRules.turn_start_window(ctx, idx)
	if state.turn_cancelled:
		state.turn_cancelled = false
		ctx.view.event(I18n.t("log.silence") % p.display_name())
		print("Сфера безмолвия: ход %s отменён" % p.display_name())
		await ctx.view.pause(0.6)
		p.fixed_roll = 0
		p.double_next_roll = false
		p.advantage_next_roll = false
		state.monster_pending = false # отменённый ход не заканчивается атакой чудища
		return Outcome.CANCELLED

	var dice: int = await DiceRules.roll_dice_for(ctx, idx, true)
	var target_step: int = p.step + dice

	ctx.view.event(I18n.t("log.rolled") % [p.display_name(), dice])
	print("%s бросил %d (%d -> %d)" % [p.display_name(), dice, p.step, mini(target_step, GameData.FINISH_STEP)])

	if dice > 0:
		await MoveRules.move_player_to(ctx, idx, target_step)
	else:
		# 0 шагов: герой стоит на месте, эффект клетки повторно не срабатывает
		ctx.view.event(I18n.t("log.rolled0") % p.display_name())
		await ctx.view.pause(0.7)

	if state.game_over:
		return Outcome.GAME_OVER
	state.turn_phase = GameState.TurnPhase.POST_MOVE
	return Outcome.MOVED

# Конец хода: отложенная атака чудища (если герой всё ещё в логове), сброс одноходовых эффектов, ход переходит к сопернику
static func finish(ctx: RulesContext) -> void:
	var state: GameState = ctx.state
	if state.monster_pending:
		state.monster_pending = false
		var monster_id: String = GameData.monster_at(state.players[state.current_turn].step)
		if not monster_id.is_empty():
			await ctx.view.zoom_begin(state.current_turn)
			await MonsterRules.attack(ctx, state.current_turn, monster_id)
			await ctx.view.zoom_end()
		else:
			ctx.stat("lair_escape")
	var opp: PlayerState = state.players[1 - state.current_turn]
	opp.guard_active = false
	if not state.skipped_turn:
		state.players[state.current_turn].voodoo = false # Кукла Вуду отработала весь этот ход (пропущенный ход её не тратит)
	state.skipped_turn = false
	state.turn_phase = GameState.TurnPhase.PRE_ROLL
	state.current_turn = 1 - state.current_turn
