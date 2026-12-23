class_name HeroPanel
extends RefCounted
# Нижние портреты и окно ходящего героя: сила и артефакты на руках.

var board: Node2D # game_board.gd

var _slot_sig: String = "" # состояние кнопок героев в HUD, чтобы не перерисовывать каждый кадр

func _init(p_board: Node2D) -> void:
	board = p_board

# Чей герой в правом нижнем углу («Инвентарь»): против ИИ и по сети — всегда свой, вдвоём на одном устройстве — ходящего
func viewer_idx() -> int:
	if board.net != null:
		return board.net.player
	if board.game_mode == "ai" and board.players.size() == 2:
		return 1 if board.players[0].is_ai else 0
	return board.current_turn

# Свой ход человека — окно с действиями; соперник, ИИ, анимация или автопропуск — только просмотр
func on_portrait_pressed(player_idx: int, only_artifacts: bool = false) -> void:
	if player_idx < 0 or board.players.size() < 2 or board.players[player_idx].hero_id.is_empty():
		return
	if board._intro_active or board.is_modal_open or board.victory.overlay.visible:
		return
	var can_act: bool = player_idx == board.current_turn and not board.players[player_idx].is_ai and not board.online.is_remote(player_idx) \
		and not (board.is_busy or board.game_over or board.is_auto_test or board.replay != null or board._auto_skip_running)
	if can_act:
		open(player_idx, only_artifacts)
	else:
		board.player_info.show(player_idx)

# Единое окно ходящего героя: способность сверху, под ней артефакты на руках
func open(player_idx: int, only_artifacts: bool = false) -> void:
	var p: PlayerState = board.players[player_idx]
	var power_note: String = board._hero_power_block_reason(player_idx)
	var power: Dictionary = {
		"title": GameData.hero_ability(p.hero_id), "subtitle": I18n.t("hero.power_subtitle") % p.hero_uses,
		"desc": GameData.hero_desc(p.hero_id), "note": power_note.strip_edges(),
		"icon": ArtAssets.hero_portrait(p.hero_id), "icon_round": true, "icon_size": 144.0,
	}
	if power_note.is_empty():
		power["hint"] = I18n.t("hero.tap_to_use")
	var opts: Array = [{
		"label": "%s%s\n%s" % [GameData.hero_ability(p.hero_id), power_note, GameData.hero_desc(p.hero_id)],
		"value": "__hero__", "disabled": not power_note.is_empty(), "card": power, "wide": true,
		"caption": I18n.t("hero.no_artifacts") if p.artifacts.is_empty() else I18n.t("hero.artifacts") % p.artifacts.size(),
	}]
	if only_artifacts: # верхняя кнопка «Артефакты»: те же карточки без силы героя
		opts.clear()
	for aid in p.artifacts:
		var title: String = board._artifact_title(player_idx, aid)
		var note: String = board._artifact_block_reason(player_idx, aid)
		var card: Dictionary = board.modal.artifact_card(aid, title, note.strip_edges())
		if note.is_empty():
			card["hint"] = artifact_hint(player_idx, aid)
		opts.append({"label": "%s%s\n%s" % [title, note, GameData.artifact_desc(aid)],
			"value": aid, "disabled": not note.is_empty(), "card": card})
	opts.append({"label": I18n.t("ui.close"), "value": "__cancel__"})

	board.modal.inventory_head = head_of(player_idx)
	board.modal.inventory_items = items_of(player_idx, only_artifacts)
	# use_grid = false: это не выбор клетки, кнопки обзора поля здесь не нужны
	var about_text: String = I18n.t("hero.no_artifacts") if p.artifacts.is_empty() else ""
	if not only_artifacts:
		about_text = I18n.t("hero.window_desc")
	var chosen = await board.modal.ask(I18n.t("hud.artifacts") if only_artifacts else p.display_name(), about_text, opts, false, player_idx)
	if board._is_cancel(chosen):
		board.turn_screen.prepare()
		return

	board.is_busy = true
	if chosen == "__hero__":
		await board.do_command({"c": "hero", "p": player_idx})
	else:
		await board.do_command({"c": "artifact", "p": player_idx, "id": chosen})
		# «Мантия фортуны»: число назначено — герой идёт сразу, «БРОСИТЬ» нажимать не нужно
		if p.fixed_roll > 0 and board.turn_phase == board.TurnPhase.PRE_ROLL and board.current_turn == player_idx and not board.game_over:
			await board.do_command({"c": "turn"})
			return
	board.is_busy = false
	board.turn_screen.prepare()

const PICK_CELL: Array[String] = ["diamond_arrow", "sword_of_honor", "portal_scroll", "lords_mark", "joker_trap"] # после «Применить» игра спросит клетку

# Плитки инвентаря: сила героя (если не only_artifacts) и артефакты на руках
func items_of(player_idx: int, only_artifacts: bool = false) -> Array:
	var p: PlayerState = board.players[player_idx]
	var out: Array = []
	if not only_artifacts:
		out.append({"value": "__hero__", "icon": ArtAssets.hero_portrait(p.hero_id), "round": true,
			"title": GameData.hero_ability(p.hero_id), "timing": I18n.t("inv.power") % p.hero_uses, "desc": GameData.hero_desc(p.hero_id),
			"note": _plain(board._hero_power_block_reason(player_idx)), "hint": "", "badge": "",
			"action": I18n.t("inv.pick_cell" if p.hero_id == "skairon" else "inv.apply")})
	for aid in p.artifacts:
		var note: String = _plain(board._artifact_block_reason(player_idx, aid))
		out.append({"value": aid, "icon": ArtAssets.artifact_icon(aid), "title": GameData.artifact_name(aid),
			"timing": GameData.artifact_timing(aid), "desc": GameData.artifact_desc(aid), "note": note,
			"hint": artifact_hint(player_idx, aid) if note.is_empty() else "",
			"badge": "×%d" % p.artifact_charges[aid] if p.artifact_charges.has(aid) else "",
			"action": I18n.t("inv.pick_cell" if aid in PICK_CELL else ("inv.pick_number" if aid == "fortune_mantle" else "inv.apply"))})
	return out

# Причина «почему нельзя» приходит в квадратных скобках (так она дописывается к кнопкам списка)
static func _plain(reason: String) -> String:
	var text: String = reason.strip_edges().trim_prefix("[").trim_suffix("]")
	return text.left(1).to_upper() + text.substr(1)

# Шапка инвентаря: чей он, где герой и что на нём висит
func head_of(player_idx: int) -> Dictionary:
	var p: PlayerState = board.players[player_idx]
	var mine: bool = player_idx == viewer_idx()
	return {"title": I18n.t("inv.mine" if mine else "inv.foe"),
		"name": GameData.hero_name(p.hero_id).get_slice(" (", 0) + (" · " + board.cards.ai_label() if p.is_ai else ""),
		"color": UITheme.glow_color(board._token_color(p)), "info": board.player_info.short_line(player_idx),
		"portrait": ArtAssets.hero_portrait(p.hero_id)}

# Нижние портреты: слева соперник, справа свой герой
func refresh_slots() -> void:
	if board.players.size() < 2:
		return
	var sig: String = "%d|%s" % [board.current_turn, board.game_over]
	for p in board.players:
		sig += "|%s,%s,%s,%d,%s" % [p.side, p.base_name, p.hero_id, p.artifacts.size(), I18n.locale()]
	if sig == _slot_sig:
		return
	_slot_sig = sig
	for i in board.players.size():
		var p: PlayerState = board.players[i]
		var texture: Texture2D = null
		var initial: String = ""
		if not p.hero_id.is_empty():
			texture = ArtAssets.hero_portrait(p.hero_id)
			initial = String(GameData.hero_short(p.hero_id)).left(1)
		var active: bool = i == board.current_turn and not board.game_over
		board.hud.set_hero_slot(i != viewer_idx(), texture, initial, board._token_color(p), p.artifacts.size(), active)

# Краткая подсказка «что даст артефакт прямо сейчас» для карточки в мешке
func artifact_hint(player_idx: int, aid: String) -> String:
	var p: PlayerState = board.players[player_idx]
	var opp: PlayerState = board.players[1 - player_idx]
	match aid:
		"diamond_arrow":
			return I18n.t("note.arrow") % opp.step
		"lords_mark":
			return I18n.t("note.mark") % opp.step
		"sword_of_honor", "portal_scroll":
			return I18n.t("note.self") % p.step
		"fortune_mantle":
			return I18n.t("note.mantle")
		"poison_arrow":
			return I18n.t("note.poison") % board._resolve_destination(player_idx, p.step + 3)["step"]
		"pathfinder_boots":
			return I18n.t("note.boots") % (p.dice_modifier + 1)
		"sorcery_curse":
			return I18n.t("note.curse") % (opp.dice_modifier - 1)
		"dream_scepter":
			return I18n.t("note.scepter") % board._shared_distance(player_idx)
		"joker_trap":
			return I18n.t("note.joker") % opp.step
		"voodoo_doll":
			return I18n.t("note.voodoo") % opp.artifacts.size()
		"clan_harpoon":
			return I18n.t("note.harpoon") % [p.step, opp.step]
		"chief_talisman":
			var mid: String = GameData.monster_near(opp.step)
			return I18n.t("note.talisman") % [opp.step, GameData.monster_name(mid)]
		"crown_of_power":
			return I18n.t("note.crown")
		"hero_shield":
			return I18n.t("note.shield")
	return ""
