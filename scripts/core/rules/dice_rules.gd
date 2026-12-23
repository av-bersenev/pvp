class_name DiceRules
extends RefCounted
# Бросок кубика и всё, что может изменить выпавшее число. Работает на состоянии партии (ctx.state), показывает через ctx.view.
# Порядок основного броска хода: кубик (или число «Мантии фортуны») → «Книга заклинаний» (перебросить) → Фатих соперника
# (заставить перебросить) → «Двойной дракон» (удвоить). Потом TurnRules спрашивает соперника о «Сфере» и «Короне».
# В поединках работает только Фатих.

static func roll_dice_for(ctx: RulesContext, player_idx: int, is_turn_roll: bool = false) -> int:
	var p: PlayerState = ctx.state.players[player_idx]
	var raw: int
	var fixed: bool = is_turn_roll and p.fixed_roll > 0
	if fixed:
		raw = p.fixed_roll
		p.fixed_roll = 0
		print("Мантия фортуны: %s назначил бросок %d" % [p.display_name(), raw])
	else:
		raw = await _throw(ctx, player_idx, is_turn_roll)
	while true:
		if is_turn_roll and not fixed: # назначенное число — не бросок, перебрасывать нечего
			raw = await Artifacts.of("spellbook").on_roll(ctx, player_idx, raw)
		if not await Heroes.of(ctx.state.players[1 - player_idx].hero_id).on_foe_roll(ctx, 1 - player_idx, total(p, raw)):
			break
		fixed = false
		raw = await _throw(ctx, player_idx, is_turn_roll)
	if is_turn_roll:
		raw = await Artifacts.of("double_dragon").on_roll(ctx, player_idx, raw)
	return total(p, raw)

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
