class_name DiceRules
extends RefCounted
# Бросок кубика с модификаторами и реакцией Фатиха. Работает на состоянии партии (ctx.state), показывает через ctx.view.

static func roll_dice_for(ctx: RulesContext, player_idx: int, is_turn_roll: bool = false) -> int:
	var p: PlayerState = ctx.state.players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = ctx.state.players[opp_idx]

	while true:
		var raw: int
		var shown_rolls: Array = [] # кубики для анимации
		var doubled: bool = false
		if is_turn_roll and p.fixed_roll > 0:
			raw = p.fixed_roll
			shown_rolls = [raw]
			p.fixed_roll = 0
			print("Мантия фортуны: %s назначил бросок %d" % [p.display_name(), raw])
		elif is_turn_roll and p.advantage_next_roll:
			p.advantage_next_roll = false
			var r1: int = ctx.base_roll()
			var r2: int = ctx.base_roll()
			raw = maxi(r1, r2)
			shown_rolls = [r1, r2]
			ctx.view.event(I18n.t("log.spellbook") % [p.display_name(), r1, r2, raw])
			print("Книга заклинаний: %s (%d, %d -> %d)" % [p.display_name(), r1, r2, raw])
		else:
			raw = ctx.base_roll()
			shown_rolls = [raw]
		var chosen_raw: int = raw
		if is_turn_roll and p.double_next_roll:
			p.double_next_roll = false
			doubled = true
			raw *= 2
			ctx.view.event(I18n.t("log.double") % [p.display_name(), raw])
			print("Двойной дракон: %s удвоил бросок до %d" % [p.display_name(), raw])
		var result: int = maxi(0, raw + p.dice_modifier) # минимум после модификаторов — 0
		if is_turn_roll:
			await ctx.view.show_turn_roll(player_idx, shown_rolls, chosen_raw, doubled, result)

		# Проверка реактивной способности Фатиха у противника
		if opp.hero_id == "fatih" and opp.hero_uses > 0:
			var mod_note := I18n.t("modal.mod_note") % p.dice_modifier if p.dice_modifier != 0 else ""
			var opts := [
				{"label": I18n.t("modal.force_reroll") % opp.hero_uses, "value": true},
				{"label": I18n.t("modal.keep") % result, "value": false}
			]
			var ans = await ctx.view.ask({"kind": "reroll", "result": result, "auto": result >= 5},
				I18n.t("modal.reroll_title") % opp.display_name(), I18n.t("modal.reroll_desc") % [p.display_name(), result, mod_note], opts, opp_idx)
			var reroll: bool = (ans == true)

			if reroll:
				opp.hero_uses -= 1
				if await ReactionRules.hero_negated(ctx, opp_idx):
					print("Переброс Фатиха отменён Щитом героя, остаётся %d" % result)
				else:
					ctx.stat("hero:fatih")
					ctx.state.count_stat("hero_powers", opp_idx)
					ctx.state.log_event("hero", opp_idx, "fatih")
					ctx.view.event(I18n.t("log.reroll") % result)
					ctx.view.hero_action(opp_idx)
					print("Фатих заставил %s перебросить %d (ост. зарядов: %d)" % [p.display_name(), result, opp.hero_uses])
					await ctx.view.pause(0.7)
					continue

		return result
	return 1
