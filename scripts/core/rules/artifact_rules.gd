class_name ArtifactRules
extends RefCounted
# Правила артефактов, которым хватает данных партии: пул выбора, выдача, «можно ли сыграть сейчас»,
# запрет «Куклы Вуду». Розыгрыш артефакта (_use_artifact) и реакции пока в game_board.gd.

# Артефакты, из которых сейчас можно выбирать. До портала подземные не показываются; если выбирать
# не из чего — страховка: весь оставшийся пул
static func pool(state: GameState, allow_dungeon: bool) -> Array[String]:
	var result: Array[String] = []
	for aid in state.available_artifacts:
		if allow_dungeon or not bool(GameData.ARTIFACTS[aid].get("dungeon_only", false)):
			result.append(aid)
	if result.is_empty():
		result = state.available_artifacts.duplicate() # страховка: все карты Горы разобраны
	return result

# Выдать артефакт в руку (с зарядами, если они у артефакта есть)
static func give(state: GameState, player_idx: int, aid: String) -> void:
	var p: PlayerState = state.players[player_idx]
	p.artifacts.append(aid)
	state.log_event("got", player_idx, aid)
	if GameData.ARTIFACTS[aid].has("charges"):
		p.artifact_charges[aid] = int(GameData.ARTIFACTS[aid]["charges"])

static func title(state: GameState, player_idx: int, aid: String) -> String:
	var aname: String = GameData.artifact_name(aid)
	var p: PlayerState = state.players[player_idx]
	if p.artifact_charges.has(aid):
		return I18n.t("art.with_charges") % [aname, p.artifact_charges[aid]]
	return aname

# Убрать артефакт из руки (сыгран в ответ на событие)
static func consume(ctx: RulesContext, player_idx: int, aid: String) -> void:
	var state: GameState = ctx.state
	var p: PlayerState = state.players[player_idx]
	p.artifacts.erase(aid)
	p.artifact_charges.erase(aid)
	print("Применён артефакт: %s -> «%s»" % [p.display_name(), GameData.ARTIFACTS[aid]["name"]])
	ctx.stat("artifact:" + aid)
	state.log_event("used", player_idx, aid)
	state.count_stat("artifacts_used", player_idx)

# Почему артефакт сейчас нельзя сыграть ("" — можно). reactive = играется как реакция в чужой ход.
static func block_reason(state: GameState, player_idx: int, aid: String, reactive: bool = false) -> String:
	var p: PlayerState = state.players[player_idx]
	var opp: PlayerState = state.players[1 - player_idx]
	if not (aid in p.artifacts):
		return I18n.t("block.not_held")
	if voodoo_blocks(state, player_idx):
		return I18n.t("block.voodoo")
	var uses: Array = GameData.ARTIFACTS[aid]["use"]
	if not reactive:
		if not ("turn" in uses):
			return I18n.t("block.after_roll" if "roll" in uses else "block.later")
		if player_idx != state.current_turn:
			return I18n.t("block.own_turn")
		# в пропускаемый ход из своих артефактов играется только защитный «Щит героя» (Жезл чёрного короля и Шлем сомнений —
		# ответы, им пропуск не мешает); после движения пропуск, полученный в этом ходу, артефактам не мешает
		if p.skip_turns > 0 and state.turn_phase == GameState.TurnPhase.PRE_ROLL and aid != "hero_shield":
			return I18n.t("block.skipping")
	match aid:
		"fortune_mantle": # назначает бросок этого хода, герой идёт сразу
			if state.turn_phase == GameState.TurnPhase.POST_MOVE:
				return I18n.t("block.before_roll")
		"dream_scepter":
			var d := MoveRules.shared_distance(state, player_idx)
			if d < 0 or d > 1:
				var now: String = I18n.t("block.diff_branches") if d < 0 else I18n.t("block.now_n") % d
				return I18n.t("block.dist1") % now
		"chief_talisman":
			if GameData.monster_near(opp.step).is_empty():
				return I18n.t("block.lair_far") % opp.step
		"hero_shield":
			if p.shield_active:
				return I18n.t("block.shield_on")
		"voodoo_doll":
			if opp.voodoo:
				return I18n.t("block.voodoo_set")
		"clan_harpoon":
			var hd := MoveRules.shared_distance(state, player_idx)
			if hd < 1 or hd > 4:
				var now_h: String = I18n.t("block.diff_branches") if hd < 0 else I18n.t("block.now_n") % hd
				return I18n.t("block.dist4") % now_h
			if opp.guard_active and opp.step > p.step: # «Сторожевой пёс» не пускает вперёд, в том числе обменом
				return I18n.t("block.harpoon_guard")
	return ""

# Действует ли на игрока «Кукла Вуду»: только в его собственном настоящем ходу (пропускаемый ход не считается);
# в чужой ход, в том числе в ответ на артефакт или атаку, играть можно
static func voodoo_blocks(state: GameState, player_idx: int) -> bool:
	var p: PlayerState = state.players[player_idx]
	return p.voodoo and player_idx == state.current_turn and not (p.skip_turns > 0 and state.turn_phase == GameState.TurnPhase.PRE_ROLL)

static func grant_choice(ctx: RulesContext, player_idx: int, title: String, starter: bool = false, allow_dungeon: bool = false) -> void:
	# Пул не пополняется: взятый или сыгранный артефакт изъят до конца партии
	if ctx.state.available_artifacts.is_empty():
		ctx.view.event(I18n.t("log.pool_empty"))
		await ctx.view.pause(0.8)
		return
	
	var pool: Array[String] = ArtifactRules.pool(ctx.state, allow_dungeon)
	var opts: Array = []
	for aid in pool:
		opts.append(ctx.view.artifact_option(aid))
	
	var desc: String = ctx.view.artifact_pick_begin(player_idx, starter)
	var chosen = await ctx.view.ask({"kind": "artifact"}, title, desc, opts, player_idx)
	ctx.view.artifact_pick_end()
	if chosen != null and chosen in pool:
		ctx.state.available_artifacts.erase(chosen)
		ArtifactRules.give(ctx.state, player_idx, chosen)
		var aname: String = GameData.artifact_name(chosen)
		ctx.view.event(I18n.t("log.got") % [ctx.state.players[player_idx].display_name(), aname])
		print("Артефакт: %s выбрал «%s»" % [ctx.state.players[player_idx].display_name(), aname])
		if not starter:
			ctx.impact(player_idx, "artifact")
			await ctx.view.pause(0.7)
		else: # в драфте без паузы на чтение: следующее окно само показывает, чья очередь
			ctx.view.forget_event()
			await ctx.view.draft_pause(player_idx)

# Сыграть артефакт. Возвращает true, если артефакт разыгран (даже если его отменили реакцией).
static func use(ctx: RulesContext, player_idx: int, aid: String, reactive: bool = false) -> bool:
	var p: PlayerState = ctx.state.players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = ctx.state.players[opp_idx]
	var aname: String = GameData.artifact_name(aid)

	if not ArtifactRules.block_reason(ctx.state, player_idx, aid, reactive).is_empty():
		return false

	# 1) выбор параметров (отмена на этом шаге ничего не тратит)
	var chosen_val: Variant = null
	var picked_cells: Array[int] = []
	match aid:
		"diamond_arrow":
			var opts := []
			var moves := []
			for n in range(1, 6):
				opts.append({"label": I18n.t("choice.back_n") % n, "value": n})
				moves.append({"value": n, "delta": -n, "label": "-%d" % n})
			opts.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
			chosen_val = await ctx.view.ask_board({"kind": "param", "artifact": aid}, aname, I18n.t("choice.push_back") % opp.display_name(), opts, ctx.view.move_marks(opp_idx, moves, "enemy"), player_idx)
		"sword_of_honor":
			var opts := []
			var moves := []
			for n in range(1, 6):
				opts.append({"label": I18n.t("choice.fwd_n") % n, "value": n})
				moves.append({"value": n, "delta": n, "label": "+%d" % n})
			opts.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
			chosen_val = await ctx.view.ask_board({"kind": "param", "artifact": aid}, aname, I18n.t("choice.own_fwd"), opts, ctx.view.move_marks(player_idx, moves, "self"), player_idx)
		"lords_mark", "portal_scroll":
			var own: bool = aid == "portal_scroll"
			var opts := []
			var moves := []
			for delta in [-3, -2, -1, 1, 2, 3]:
				var dir_txt := I18n.t("choice.fwd_n") % delta if delta > 0 else I18n.t("choice.back_n") % abs(delta)
				opts.append({"label": dir_txt, "value": delta})
				moves.append({"value": delta, "delta": delta, "label": "%+d" % delta})
			opts.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
			var question: String = I18n.t("choice.own_where") if own else I18n.t("choice.opp_where") % opp.display_name()
			chosen_val = await ctx.view.ask_board({"kind": "param", "artifact": aid}, aname, question, opts, ctx.view.move_marks(player_idx if own else opp_idx, moves, "self" if own else "enemy"), player_idx)
		"fortune_mantle":
			var opts := []
			var moves := []
			for n in range(1, 7):
				opts.append({"label": I18n.t("choice.roll_n") % n, "value": n, "icon": ctx.view.dice_face_icon(n)})
				moves.append({"value": n, "delta": maxi(0, n + p.dice_modifier), "label": str(n)})
			opts.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
			chosen_val = await ctx.view.ask_board({"kind": "param", "artifact": aid}, aname, I18n.t("choice.roll_pick"), opts, ctx.view.move_marks(player_idx, moves, "self"), player_idx)
		"poison_arrow":
			# предпросмотр с подтверждением нужен только человеку: боты отвечают «да» сразу
			var opts := [{"label": I18n.t("choice.confirm3"), "value": 3}, {"label": I18n.t("ui.cancel"), "value": "__cancel__"}]
			chosen_val = await ctx.view.ask_board({"kind": "param", "artifact": aid, "auto": 3, "ai": 3}, aname, I18n.t("choice.poison") % opp.display_name(), opts,
				ctx.view.move_marks(player_idx, [{"value": 3, "delta": 3, "label": "+3"}], "self"), player_idx)
		"clan_harpoon":
			# предпросмотр обмена с подтверждением нужен только человеку: боты отвечают «да» сразу
			var swap_opts := [{"label": I18n.t("choice.confirm_swap"), "value": 1}, {"label": I18n.t("ui.cancel"), "value": "__cancel__"}]
			var swap_marks: Array = ctx.view.move_marks(player_idx, [{"value": 1, "delta": opp.step - p.step, "label": "↔"}], "self") \
				+ ctx.view.move_marks(opp_idx, [{"value": 1, "delta": p.step - opp.step, "label": "↔"}], "enemy")
			chosen_val = await ctx.view.ask_board({"kind": "param", "artifact": aid, "auto": 1, "ai": 1}, aname,
				I18n.t("choice.swap") % [opp.display_name(), opp.step], swap_opts, swap_marks, player_idx)
		"joker_trap":
			for slot in range(1, 3):
				var picked = await ctx.view.pick_trap_cell(player_idx, "%s (%d/2)" % [aname, slot], I18n.t("choice.trap_cell"), 1, picked_cells, [GameData.PORTAL_FROM])
				if RulesContext.is_cancel(picked):
					return false
				picked_cells.append(int(picked))
	if aid in ["diamond_arrow", "sword_of_honor", "lords_mark", "portal_scroll", "fortune_mantle"] and RulesContext.is_cancel(chosen_val):
		return false
	if aid in ["poison_arrow", "clan_harpoon"] and chosen_val is String:
		return false

	# 2) артефакт уходит из руки насовсем
	if p.artifact_charges.has(aid) and int(p.artifact_charges[aid]) > 1:
		p.artifact_charges[aid] = int(p.artifact_charges[aid]) - 1 # многозарядный: остаётся в руке
	else:
		p.artifacts.erase(aid)
		p.artifact_charges.erase(aid)
	print("Применён артефакт: %s -> «%s»" % [p.display_name(), aname])
	ctx.stat("artifact:" + aid)
	if ctx.state.turn_phase == GameState.TurnPhase.POST_MOVE:
		ctx.stat("post_move_artifact")
	ctx.state.log_event("used", player_idx, aid)
	ctx.state.count_stat("artifacts_used", player_idx)
	ctx.view.event(I18n.t("log.uses") % [p.display_name(), aname])
	ctx.view.hero_cast(player_idx)

	# 3) реакция соперника (Жезл чёрного короля / Щит героя) может отменить действие
	if await ReactionRules.artifact_negated(ctx, player_idx, aid, {"value": chosen_val, "cells": picked_cells}):
		return true
	
	# 4) эффект
	match aid:
		"diamond_arrow":
			ctx.view.arrow_hit(opp_idx)
			ctx.view.event(I18n.t("log.art_back") % [aname, opp.display_name(), chosen_val])
			await ctx.view.pause(0.7)
			ctx.state.move_effect = aid
			await MoveRules.move_player_to(ctx, opp_idx, opp.step - int(chosen_val))
			ctx.state.move_effect = ""
		"sword_of_honor":
			ctx.view.event(I18n.t("log.art_fwd") % [aname, p.display_name(), chosen_val])
			await ctx.view.pause(0.7)
			ctx.state.move_effect = "sword_of_honor"
			await MoveRules.move_player_to(ctx, player_idx, p.step + int(chosen_val))
			ctx.state.move_effect = ""
		"lords_mark":
			var delta: int = int(chosen_val)
			ctx.view.event(I18n.t("log.art_shift") % [aname, opp.display_name(), delta])
			await ctx.view.pause(0.7)
			ctx.state.move_effect = aid
			await MoveRules.move_player_to(ctx, opp_idx, opp.step + delta)
			ctx.state.move_effect = ""
		"portal_scroll":
			var delta: int = int(chosen_val)
			ctx.view.event(I18n.t("log.art_shift") % [aname, p.display_name(), delta])
			await ctx.view.pause(0.7)
			ctx.state.move_effect = aid
			await MoveRules.move_player_to(ctx, player_idx, p.step + delta)
			ctx.state.move_effect = ""
		"poison_arrow":
			opp.skip_turns += 1
			ctx.impact(opp_idx, "skip", 1)
			ctx.view.event(I18n.t("log.art_poison") % [aname, p.display_name(), opp.display_name()])
			await ctx.view.zoom_begin(player_idx) # выстрел и бег стрелка — одним планом
			await ctx.view.relic(aid, player_idx)
			ctx.state.linked = true # яд и шаг стрелка — одно событие
			await MoveRules.move_player_to(ctx, player_idx, p.step + 3)
			ctx.state.linked = false
			await ctx.view.zoom_end()
		"pathfinder_boots":
			p.dice_modifier += 1
			ctx.impact(player_idx, "die_up", 1)
			ctx.view.event(I18n.t("log.art_plus") % [aname, p.display_name()])
			await ctx.view.relic(aid, player_idx)
		"sorcery_curse":
			opp.dice_modifier -= 1
			ctx.impact(opp_idx, "die_down", -1)
			ctx.view.event(I18n.t("log.art_minus") % [aname, opp.display_name()])
			await ctx.view.relic(aid, player_idx)
		"crown_of_power":
			opp.skip_turns += 2
			ctx.impact(opp_idx, "skip", 2)
			ctx.view.event(I18n.t("log.art_skip2") % [aname, opp.display_name()])
			await ctx.view.relic(aid, player_idx)
		"silence_sphere":
			ctx.state.turn_cancelled = true
			ctx.impact(opp_idx, "cancel")
			ctx.view.event(I18n.t("log.art_cancel") % [aname, opp.display_name()])
			await ctx.view.relic(aid, player_idx)
		"hero_shield":
			p.shield_active = true
			ctx.view.event(I18n.t("log.art_shield") % [aname, p.display_name()])
			await ctx.view.pause(0.9)
		"fortune_mantle":
			p.fixed_roll = int(chosen_val)
			ctx.view.event(I18n.t("log.art_fixed") % [aname, p.fixed_roll])
			await ctx.view.mantle(p.fixed_roll)
			await ctx.view.pause(0.8)
		"double_dragon", "spellbook":
			ctx.state.roll_artifact = aid # выпавшее число меняет DiceRules
		"dream_scepter":
			opp.skip_turns += 3
			ctx.impact(opp_idx, "skip", 3)
			ctx.view.event(I18n.t("log.art_skip3") % [aname, opp.display_name()])
			await ctx.view.relic(aid, player_idx)
		"joker_trap":
			await ctx.view.relic(aid, player_idx, {"cells": picked_cells}) # метки прилетают на клетки, потом встают ловушки
			for c in picked_cells:
				TrapRules.spawn(ctx, c, player_idx, "joker")
			ctx.view.event(I18n.t("log.art_traps") % [aname, picked_cells[0], picked_cells[1]])
			print("Ловушки Джокера: клетки %s" % [str(picked_cells)])
		"voodoo_doll":
			opp.voodoo = true
			ctx.impact(opp_idx, "ban")
			ctx.view.event(I18n.t("log.art_voodoo") % [aname, opp.display_name()])
			print("Кукла Вуду: %s не сможет играть артефакты в свой следующий ход" % opp.display_name())
			await ctx.view.relic(aid, player_idx)
		"clan_harpoon":
			ctx.view.event(I18n.t("log.art_swap") % [aname, p.display_name(), opp.display_name()])
			await MoveRules.swap_places(ctx, player_idx)
		"chief_talisman":
			var mid: String = GameData.monster_near(opp.step)
			if not mid.is_empty():
				var m: Dictionary = GameData.MONSTERS[mid]
				opp.skip_turns += int(m["skip"])
				ctx.impact(opp_idx, "skip", int(m["skip"]))
				ctx.view.event(I18n.t("log.art_talisman") % [aname, GameData.monster_name(mid), opp.display_name(), m["skip"]])
				print("Талисман вождя: %s +%d пропуск(а) от «%s»" % [opp.display_name(), m["skip"], m["name"]])
				await ctx.view.relic(aid, player_idx, {"monster": mid})
	return true
