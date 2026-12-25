class_name DiceRules
extends RefCounted
# Бросок кубика и всё, что может изменить выпавшее число. Работает на состоянии партии (ctx.state), показывает через ctx.view.
# Порядок основного броска хода: кубик (или число «Мантии фортуны») → Фатих соперника (заставить перебросить) → остановка:
# хозяин броска идёт или играет артефакт на своё число («Книга заклинаний», «Двойной дракон»). Новое число снова видит Фатих.
# Потом TurnRules спрашивает соперника о «Сфере» и «Короне». В поединках работает только Фатих.

const GO: String = "__go__" # ответ «Идти» на остановке после броска

static func roll_dice_for(ctx: RulesContext, player_idx: int, is_turn_roll: bool = false) -> int:
	var p: PlayerState = ctx.state.players[player_idx]
	var roll := TurnRoll.new()
	roll.fixed = is_turn_roll and p.fixed_roll > 0
	if roll.fixed:
		roll.raw = p.fixed_roll
		p.fixed_roll = 0
		print("Мантия фортуны: %s назначил бросок %d" % [p.display_name(), roll.raw])
	else:
		roll.raw = await _throw(ctx, player_idx, is_turn_roll)
	while true:
		roll.fresh = false
		while await Heroes.of(ctx.state.players[1 - player_idx].hero_id).on_foe_roll(ctx, 1 - player_idx, roll.total(p)):
			roll.fixed = false
			roll.raw = await _throw(ctx, player_idx, is_turn_roll)
		if is_turn_roll:
			await stop(ctx, player_idx, roll)
		if not roll.fresh:
			return roll.total(p)
	return 0

# Остановка после своего броска: «Идти» или артефакт на выпавшее число. Играть нечего — остановки нет. Заканчивается,
# когда герой идёт или выпало новое число (roll.fresh)
static func stop(ctx: RulesContext, idx: int, roll: TurnRoll) -> void:
	var p: PlayerState = ctx.state.players[idx]
	while not roll.fresh:
		var opts: Array = []
		for aid in p.artifacts:
			var def: ArtifactDef = Artifacts.of(aid)
			if def.fits_roll(roll) and ArtifactRules.block_reason(ctx.state, idx, aid, true).is_empty():
				opts.append({"label": def.roll_label(p, roll), "value": aid, "cells": def.roll_total(p, roll)})
		if opts.is_empty():
			return
		opts.append({"label": I18n.t("roll.go") % roll.total(p), "value": GO, "cells": roll.total(p)})
		var ans = await ctx.view.ask({"kind": "own_roll", "raw": roll.raw, "bonus": roll.bonus}, I18n.t("roll.title") % [p.display_name(), roll.raw],
			I18n.t("roll.desc"), opts, idx)
		if not (ans is String and GameData.ARTIFACTS.has(ans)):
			return
		ctx.state.roll_artifact = ""
		await ArtifactRules.use(ctx, idx, ans, true)
		if ctx.state.roll_artifact == ans: # соперник не отменил
			await Artifacts.of(ans).on_roll(ctx, idx, roll)

# Итог с постоянными модификаторами; минимум — 0
static func total(p: PlayerState, raw: int) -> int:
	return maxi(0, raw + p.dice_modifier)

static func _throw(ctx: RulesContext, player_idx: int, is_turn_roll: bool) -> int:
	var raw: int = ctx.base_roll()
	if is_turn_roll: # кубики поединка показывает сам поединок
		await ctx.view.show_turn_roll(player_idx, [raw], raw, false, total(ctx.state.players[player_idx], raw))
	return raw

static func mod_note(p: PlayerState) -> String:
	return I18n.t("modal.mod_note") % p.dice_modifier if p.dice_modifier != 0 else ""
