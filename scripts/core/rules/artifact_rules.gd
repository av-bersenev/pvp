class_name ArtifactRules
extends RefCounted
# Общее для всех артефактов: пул выбора, выдача, общие запреты и порядок розыгрыша (вопрос → трата → ответ соперника → действие).
# Что спрашивает и делает каждый — scripts/content/artifacts/<id>.gd (основа ArtifactDef).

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

# «Огненный шар» и «Подкова»: по одному каждому игроку сверх выбранного артефакта, один раз за партию.
# Кто уже прошёл портал (старое сохранение), не получает
static func give_kit(state: GameState, player_idx: int) -> void:
	var p: PlayerState = state.players[player_idx]
	if p.kit_given:
		return
	p.kit_given = true
	if p.portal_passed:
		return
	for aid in GameData.kit_ids():
		give(state, player_idx, aid)

# Герой в Подземелье: несыгранные «Огненный шар» и «Подкова» пропали до конца партии
static func drop_kit(ctx: RulesContext, player_idx: int) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	var lost: Array = p.artifacts.filter(GameData.is_kit)
	if lost.is_empty():
		return
	for aid in lost:
		p.artifacts.erase(aid)
	var names: String = ", ".join(lost.map(func(aid): return GameData.artifact_name(aid)))
	ctx.view.event(I18n.t("log.kit_gone") % [p.display_name(), names])
	print("За порталом пропали: %s -> %s" % [p.display_name(), ", ".join(lost)])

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
	var def: ArtifactDef = Artifacts.of(aid)
	if not (aid in p.artifacts):
		return I18n.t("block.not_held")
	if voodoo_blocks(state, player_idx):
		return I18n.t("block.voodoo")
	var uses: Array = GameData.ARTIFACTS[aid]["use"]
	if not reactive:
		if not ("turn" in uses):
			return I18n.t("block.after_roll" if "roll" in uses else ("block.on_skip" if "skip" in uses else "block.later"))
		if player_idx != state.current_turn:
			return I18n.t("block.own_turn")
		# в пропускаемый ход из своих артефактов играется только защитный «Щит героя» (Жезл чёрного короля и Шлем сомнений —
		# ответы, им пропуск не мешает); после движения пропуск, полученный в этом ходу, артефактам не мешает
		if state.skips_now(player_idx) and not def.in_skipped_turn:
			return I18n.t("block.skipping")
	return def.block_reason(state, player_idx)

# Действует ли на игрока «Кукла Вуду»: только в его собственном настоящем ходу (пропускаемый ход не считается);
# в чужой ход, в том числе в ответ на артефакт или атаку, играть можно
static func voodoo_blocks(state: GameState, player_idx: int) -> bool:
	var p: PlayerState = state.players[player_idx]
	return p.voodoo and player_idx == state.current_turn and not state.skips_now(player_idx)

static func grant_choice(ctx: RulesContext, player_idx: int, title: String, starter: bool = false, allow_dungeon: bool = false) -> void:
	# Пул не пополняется: взятый или сыгранный артефакт изъят до конца партии
	if ctx.state.available_artifacts.is_empty():
		ctx.view.event(I18n.t("log.pool_empty"))
		await ctx.view.pause(0.8)
		return
	
	var chosen: String = await _pick(ctx, player_idx, title, ArtifactRules.pool(ctx.state, allow_dungeon), starter)
	if not chosen.is_empty():
		ctx.state.available_artifacts.erase(chosen)
		_take(ctx, player_idx, chosen)
		if not starter:
			ctx.impact(player_idx, "artifact")
			await ctx.view.pause(0.7)
		else: # в драфте без паузы на чтение: следующее окно само показывает, чья очередь
			ctx.view.forget_event()
			await ctx.view.draft_pause(player_idx)
		if Artifacts.of(chosen).on_take:
			await turn_on(ctx, player_idx, chosen)

# Клетка с мешком: один из пяти мини-артефактов. Они не из пула: не кончаются, и одинаковых в руке может быть несколько
static func grant_mini(ctx: RulesContext, player_idx: int, title: String) -> void:
	var chosen: String = await _pick(ctx, player_idx, title, GameData.mini_ids(), false)
	if not chosen.is_empty():
		_take(ctx, player_idx, chosen)
		ctx.impact(player_idx, "artifact")
		await ctx.view.pause(0.7)

# Окно выбора из списка; "" — ничего не выбрано
static func _pick(ctx: RulesContext, player_idx: int, title: String, ids: Array, starter: bool) -> String:
	var opts: Array = []
	for aid in ids:
		opts.append(ctx.view.artifact_option(aid))
	var desc: String = ctx.view.artifact_pick_begin(player_idx, starter)
	var chosen = await ctx.view.ask({"kind": "artifact"}, title, desc, opts, player_idx)
	ctx.view.artifact_pick_end()
	return chosen if chosen is String and chosen in ids else ""

static func _take(ctx: RulesContext, player_idx: int, aid: String) -> void:
	ArtifactRules.give(ctx.state, player_idx, aid)
	var aname: String = GameData.artifact_name(aid)
	ctx.view.event(I18n.t("log.got") % [ctx.state.players[player_idx].display_name(), aname])
	print("Артефакт: %s выбрал «%s»" % [ctx.state.players[player_idx].display_name(), aname])

# Включить артефакт, который работает сам (on_take): в руке не лежит, ответить на него соперник не может
static func turn_on(ctx: RulesContext, player_idx: int, aid: String) -> void:
	consume(ctx, player_idx, aid)
	await Artifacts.of(aid).apply(ctx, player_idx, {})

# Сыграть артефакт. Возвращает true, если артефакт разыгран (даже если его отменили реакцией).
static func use(ctx: RulesContext, player_idx: int, aid: String, reactive: bool = false) -> bool:
	var p: PlayerState = ctx.state.players[player_idx]
	var aname: String = GameData.artifact_name(aid)
	var def: ArtifactDef = Artifacts.of(aid)

	if not ArtifactRules.block_reason(ctx.state, player_idx, aid, reactive).is_empty():
		return false

	# 1) выбор параметров (отмена на этом шаге ничего не тратит)
	var picked: Variant = await def.choose(ctx, player_idx)
	if picked == null:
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
	if await ReactionRules.artifact_negated(ctx, player_idx, aid, picked):
		return true
	
	# 4) эффект
	await def.apply(ctx, player_idx, picked)
	return true
