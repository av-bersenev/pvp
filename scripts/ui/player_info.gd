class_name PlayerInfo
extends RefCounted
# Окно «Сведения об игроке»: открыто обоим, только просмотр.

var board: Node2D # game_board.gd

const TOKEN_TAP_RADIUS: float = 40.0

var popup: Control

func _init(p_board: Node2D) -> void:
	board = p_board

# Фишка под точкой мира (-1 — нет). Если обе рядом, приоритет у противника ходящего.
func token_at(world: Vector2) -> int:
	for idx in [1 - board.current_turn, board.current_turn]:
		if board.players[idx].token.sprite.global_position.distance_to(world) <= TOKEN_TAP_RADIUS:
			return idx
	return -1

# Всё об игроке открыто обоим, как за настольной игрой
func info_of(player_idx: int) -> Dictionary:
	var p: PlayerState = board.players[player_idx]
	var statuses: Array[String] = []
	if p.dice_modifier != 0:
		statuses.append(I18n.t("status.die") % p.dice_modifier)
	if p.skip_turns > 0:
		statuses.append(I18n.t("status.skip") % p.skip_turns)
	if p.shield_active:
		statuses.append(I18n.t("status.shield"))
	if p.guard_active:
		statuses.append(I18n.t("status.guard"))
	if p.shadow_active:
		statuses.append(I18n.t("status.shadow"))
	if p.fixed_roll > 0:
		statuses.append(I18n.t("status.mantle") % p.fixed_roll)
	if p.voodoo:
		statuses.append(I18n.t("status.voodoo"))
	if board.state.fate["good"][player_idx] + board.state.fate["bad"][player_idx] > 0:
		statuses.append(I18n.t("info.fate") % [board.state.fate["good"][player_idx], board.state.fate["bad"][player_idx]])
	var trap_lines: Array[String] = []
	for kind in ["skeleton", "joker"]:
		var cells: Array = []
		for t in board.traps:
			if t["owner"] == player_idx and t["kind"] == kind:
				cells.append(t["cell"])
		if not cells.is_empty():
			cells.sort()
			var title: String = I18n.t("info.skeletons") if kind == "skeleton" else I18n.t("info.jokers")
			trap_lines.append(I18n.t("info.trap_line") % [title, ", ".join(cells.map(func(c): return str(c)))])
	var arts: Array = []
	for aid in p.artifacts:
		var a: Dictionary = GameData.ARTIFACTS[aid]
		arts.append({"id": aid, "title": board._artifact_title(player_idx, aid), "tags": UITheme.artifact_tags(a["use"], a.get("dungeon_only", false)), "desc": GameData.artifact_desc(aid)})
	return {
		"name": p.display_name(), "color": board._token_color(p), "is_ai": p.is_ai,
		"side": I18n.t("side.left") if p.side == "left" else I18n.t("side.right"),
		"zone": board.cam.zone_title(p.step), "step": p.step, "distance": board._shared_distance(player_idx),
		"hero_name": GameData.hero_name(p.hero_id), "ability": GameData.hero_ability(p.hero_id), "hero_desc": GameData.hero_desc(p.hero_id), "hero_uses": p.hero_uses,
		"statuses": statuses, "traps": trap_lines, "artifacts": arts,
	}

func show(player_idx: int) -> void:
	if board.players.size() < 2 or board.players[player_idx].hero_id.is_empty() or board._intro_active or board.is_modal_open or board.victory.overlay.visible:
		return
	close()
	board.cell_hints.close()
	var info: Dictionary = info_of(player_idx)
	var back := UITheme.make_overlay()
	back.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			close())
	board.hud_layer.add_child(back)
	popup = back
	var outer: VBoxContainer = UITheme.make_window(back, Vector2(960, 1400), true)
	outer.add_child(UITheme.make_title(info["name"]))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 14)
	scroll.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	vb.add_child(head)
	var portrait: Texture2D = ArtAssets.hero_portrait(board.players[player_idx].hero_id)
	if portrait != null:
		head.add_child(UITheme.make_art(portrait, 220.0, true))
	var tags := HFlowContainer.new()
	tags.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tags.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tags.add_theme_constant_override("h_separation", 10)
	tags.add_theme_constant_override("v_separation", 10)
	tags.add_child(UITheme.make_chip(I18n.t("info.token"), info["color"], 24))
	tags.add_child(UITheme.make_chip(I18n.t("info.branch") % info["side"], UITheme.GOLD_DARK, 24))
	tags.add_child(UITheme.make_chip(I18n.t("info.zone") % [info["zone"], info["step"]], Color("#3C6EA5"), 24))
	if info["is_ai"]:
		tags.add_child(UITheme.make_chip(board.cards.ai_label(), UITheme.TAGS["passive"][1], 24))
	if info["distance"] >= 0:
		tags.add_child(UITheme.make_chip(I18n.t("info.distance") % info["distance"], UITheme.NAVY_LIGHT, 24))
	head.add_child(tags)
	vb.add_child(UITheme.make_card({"title": info["hero_name"],
		"subtitle": I18n.t("info.power") % [info["ability"], info["hero_uses"]], "desc": info["hero_desc"]}, false, false))
	if not info["statuses"].is_empty() or not info["traps"].is_empty():
		vb.add_child(UITheme.make_label(I18n.t("info.effects"), 30, UITheme.GOLD_LIGHT))
		for line in info["statuses"] + info["traps"]:
			vb.add_child(UITheme.make_label("• " + line, 25, UITheme.PARCHMENT))
	vb.add_child(UITheme.make_label(I18n.t("hero.artifacts") % info["artifacts"].size(), 30, UITheme.GOLD_LIGHT))
	if info["artifacts"].is_empty():
		vb.add_child(UITheme.make_label(I18n.t("info.no_artifacts"), 25, UITheme.PARCHMENT))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	vb.add_child(grid)
	for a in info["artifacts"]:
		grid.add_child(UITheme.make_card({"title": a["title"], "tags": a["tags"], "desc": GameData.artifact_desc(a["id"]), "icon": ArtAssets.artifact_icon(a["id"])}, false, false))
	for child in vb.find_children("*", "Control", true, false):
		child.mouse_filter = Control.MOUSE_FILTER_PASS # прокрутка пальцем по тексту и карточкам
	var close_button := UITheme.make_button(I18n.t("ui.close"), "stone", 30)
	close_button.pressed.connect(close)
	outer.add_child(close_button)

func close() -> void:
	if popup != null and is_instance_valid(popup):
		popup.queue_free()
	popup = null
