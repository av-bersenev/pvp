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
			return I18n.t("block.later")
		if player_idx != state.current_turn:
			return I18n.t("block.own_turn")
		# в пропускаемый ход из своих артефактов играется только защитный «Щит героя» (Жезл чёрного короля и Шлем сомнений —
		# ответы, им пропуск не мешает); после движения пропуск, полученный в этом ходу, артефактам не мешает
		if p.skip_turns > 0 and state.turn_phase == GameState.TurnPhase.PRE_ROLL and aid != "hero_shield":
			return I18n.t("block.skipping")
	match aid:
		"double_dragon":
			if p.double_next_roll:
				return I18n.t("block.armed_m")
		"spellbook":
			if p.advantage_next_roll:
				return I18n.t("block.armed_f")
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
			await ctx.view.pause(0.7)
		else: # в драфте без паузы на чтение: следующее окно само показывает, чья очередь
			ctx.view.forget_event()
			await ctx.view.draft_pause(player_idx)
