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
			raw = await _offer_spellbook(ctx, player_idx, raw)
		if not await _fatih_rerolls(ctx, player_idx, total(p, raw)):
			break
		fixed = false
		raw = await _throw(ctx, player_idx, is_turn_roll)
	if is_turn_roll:
		raw = await _offer_double_dragon(ctx, player_idx, raw)
	return total(p, raw)

# Итог с постоянными модификаторами; минимум — 0
static func total(p: PlayerState, raw: int) -> int:
	return maxi(0, raw + p.dice_modifier)

static func _throw(ctx: RulesContext, player_idx: int, is_turn_roll: bool) -> int:
	var raw: int = ctx.base_roll()
	if is_turn_roll: # кубики поединка показывает сам поединок
		await ctx.view.show_turn_roll(player_idx, [raw], raw, false, total(ctx.state.players[player_idx], raw))
	return raw

static func _mod_note(p: PlayerState) -> String:
	return I18n.t("modal.mod_note") % p.dice_modifier if p.dice_modifier != 0 else ""

# Спросить хозяина броска, играть ли артефакт на выпавшее число. true — сыгран и не отменён соперником
static func _play_on_roll(ctx: RulesContext, player_idx: int, aid: String, raw: int, use_label: String, desc: String) -> bool:
	var opts: Array = [{"label": use_label, "value": true},
		{"label": I18n.t("modal.keep") % total(ctx.state.players[player_idx], raw), "value": false}]
	var ans = await ctx.view.ask({"kind": "own_roll", "artifact": aid, "raw": raw}, ArtifactRules.title(ctx.state, player_idx, aid), desc, opts, player_idx)
	if ans != true:
		return false
	ctx.state.roll_artifact = ""
	await ArtifactRules.use(ctx, player_idx, aid, true)
	return true

# «Книга заклинаний»: увидел число — перебросил. Новое число окончательное, если не потратить ещё один заряд
static func _offer_spellbook(ctx: RulesContext, player_idx: int, raw: int) -> int:
	var p: PlayerState = ctx.state.players[player_idx]
	while ArtifactRules.block_reason(ctx.state, player_idx, "spellbook", true).is_empty():
		if not await _play_on_roll(ctx, player_idx, "spellbook", raw, I18n.t("roll.reroll"), I18n.t("roll.reroll_desc") % [total(p, raw), _mod_note(p)]):
			break
		if ctx.state.roll_artifact != "spellbook":
			continue # соперник отменил Книгу
		var old: int = raw
		raw = ctx.base_roll()
		ctx.impact(player_idx, "reroll")
		await ctx.view.relic("spellbook", player_idx, {"from": old, "to": raw, "total": total(p, raw), "mod": p.dice_modifier})
		ctx.view.event(I18n.t("log.spellbook") % [p.display_name(), old, raw])
		print("Книга заклинаний: %s перебросил %d -> %d" % [p.display_name(), old, raw])
	return raw

# «Двойной дракон»: удвоить уже выпавшее (или назначенное Мантией) число, до модификаторов
static func _offer_double_dragon(ctx: RulesContext, player_idx: int, raw: int) -> int:
	var p: PlayerState = ctx.state.players[player_idx]
	if not ArtifactRules.block_reason(ctx.state, player_idx, "double_dragon", true).is_empty():
		return raw
	if not await _play_on_roll(ctx, player_idx, "double_dragon", raw, I18n.t("roll.double") % total(p, raw * 2), I18n.t("roll.double_desc") % [total(p, raw), _mod_note(p)]):
		return raw
	if ctx.state.roll_artifact != "double_dragon":
		return raw
	ctx.view.event(I18n.t("log.double") % [p.display_name(), raw * 2])
	print("Двойной дракон: %s удвоил бросок до %d" % [p.display_name(), raw * 2])
	ctx.impact(player_idx, "double")
	await ctx.view.relic("double_dragon", player_idx, {"raw": raw, "total": total(p, raw * 2), "mod": p.dice_modifier})
	return raw * 2

# Реактивная способность Фатиха у противника бросающего. true — бросок надо повторить
static func _fatih_rerolls(ctx: RulesContext, player_idx: int, result: int) -> bool:
	var p: PlayerState = ctx.state.players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = ctx.state.players[opp_idx]
	if opp.hero_id != "fatih" or opp.hero_uses <= 0:
		return false
	var opts := [
		{"label": I18n.t("modal.force_reroll") % opp.hero_uses, "value": true},
		{"label": I18n.t("modal.keep") % result, "value": false}
	]
	var ans = await ctx.view.ask({"kind": "reroll", "result": result, "auto": result >= 5},
		I18n.t("modal.reroll_title") % opp.display_name(), I18n.t("modal.reroll_desc") % [p.display_name(), result, _mod_note(p)], opts, opp_idx)
	if ans != true:
		return false
	opp.hero_uses -= 1
	if await ReactionRules.hero_negated(ctx, opp_idx):
		print("Переброс Фатиха отменён Щитом героя, остаётся %d" % result)
		return false
	ctx.stat("hero:fatih")
	ctx.state.count_stat("hero_powers", opp_idx)
	ctx.state.log_event("hero", opp_idx, "fatih")
	ctx.view.event(I18n.t("log.reroll") % result)
	ctx.view.hero_action(opp_idx)
	ctx.impact(player_idx, "reroll")
	print("Фатих заставил %s перебросить %d (ост. зарядов: %d)" % [p.display_name(), result, opp.hero_uses])
	await ctx.view.pause(0.7)
	return true
