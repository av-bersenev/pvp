class_name CellHints
extends RefCounted
# Подсказка по клетке: тап по кружку поля показывает её эффект и ловушки.

var board: Node2D # game_board.gd

const CELL_TAP_RADIUS: float = 38.0

var popover: Control # подсказка по клетке (фон + плашка), null — закрыта
var points: Array = [] # [{pos: Vector2, idx: int, lane: String}] для попадания тапом по клетке

func _init(p_board: Node2D) -> void:
	board = p_board

# Точки всех кружков поля: две личные ветки (0–31) и общий трек (32–90)
func ensure_points() -> void:
	if not points.is_empty():
		return
	var lanes: Array = [[board.path_p1_node, "left", 0], [board.path_p2_node, "right", 0], [board.path_shared_node, "shared", GameData.SHARED_START]]
	for ln in lanes:
		var i: int = ln[2]
		for cell in ln[0].get_children():
			points.append({"pos": cell.global_position, "idx": i, "lane": ln[1]})
			i += 1

# Клетка под точкой мира: {idx, lane} или {} — тап мимо кружков
func cell_at(world_pos: Vector2) -> Dictionary:
	ensure_points()
	var best: Dictionary = {}
	var best_d: float = CELL_TAP_RADIUS
	for c in points:
		var d: float = c["pos"].distance_to(world_pos)
		if d <= best_d:
			best_d = d
			best = c
	return best

func try_tap(local_pos: Vector2) -> void:
	if board.is_modal_open or board.picker.modal_picks_cells or board._intro_active or popover != null or board.victory.overlay.visible:
		return
	if board.players.size() < 2:
		return
	var world: Vector2 = board.board_viewport.get_canvas_transform().affine_inverse() * local_pos
	# Сначала фишки: сведения об игроке открываются и во время чужого движения
	var token: int = board.player_info.token_at(world)
	if token >= 0:
		board.player_info.show(token)
		return
	var hit: Dictionary = cell_at(world)
	if hit.is_empty():
		if board.world_animator != null: # пасхалка: тап по миньону, только если не попали ни по герою, ни по клетке
			board.world_animator.try_tap_minion(world)
		return
	if board.is_busy or board.is_auto_test:
		return
	show_popover(cell_info(hit["idx"], hit["lane"]), board.hud.get_map_container().global_position + local_pos)

# Описание клетки для подсказки: {title, zone, lane, effects: Array[String], traps: Array[String]}
func cell_info(idx: int, lane: String) -> Dictionary:
	var lane_title: String = I18n.t("cell.shared")
	var cells: Dictionary = GameData.SHARED_CELLS
	if lane == "left":
		lane_title = I18n.t("cell.left")
		cells = GameData.LEFT_CELLS
	elif lane == "right":
		lane_title = I18n.t("cell.right")
		cells = GameData.RIGHT_CELLS
	var effects: Array[String] = []
	if idx == 0:
		effects.append(I18n.t("cell.start"))
	if idx == GameData.PORTAL_FROM:
		effects.append(I18n.t("cell.portal") % GameData.PORTAL_TO)
	if idx == 90:
		effects.append(I18n.t("cell.finish"))
	var fx: Dictionary = cells.get(idx, {})
	if fx.has("skip"):
		effects.append(I18n.t("cell.skip") % int(fx["skip"]))
	if fx.has("teleport"):
		effects.append(I18n.t("cell.teleport") % int(fx["teleport"]))
	if fx.has("push_enemy"):
		effects.append(I18n.t("cell.push") % int(fx["push_enemy"]))
	if fx.has("artifact"):
		effects.append(I18n.t("cell.artifact"))
	if fx.has("mini"):
		effects.append(I18n.t("cell.mini"))
	if fx.has("duel"):
		effects.append(I18n.t("cell.duel"))
	var mid: String = GameData.monster_at(idx)
	if not mid.is_empty():
		var m: Dictionary = GameData.MONSTERS[mid]
		effects.append(I18n.t("cell.lair_once" if m.get("once", false) else "cell.lair") % [GameData.monster_name(mid), m["skip"]])
	var trap_lines: Array[String] = []
	for t in board.traps:
		# ловушка на ветке лежит на дорожке соперника того, кто её поставил
		if t["cell"] == idx and (lane == "shared" or board.players[1 - int(t["owner"])].side == lane):
			var owner_name: String = board.players[t["owner"]].display_name()
			if t["kind"] == "skeleton":
				trap_lines.append(I18n.t("cell.skeleton") % owner_name)
			else:
				trap_lines.append(I18n.t("cell.joker") % owner_name)
	if effects.is_empty() and trap_lines.is_empty():
		effects.append(I18n.t("cell.plain"))
	return {"title": I18n.t("cell.title") % idx, "zone": board.cam.zone_title(idx), "lane": lane_title, "effects": effects, "traps": trap_lines}

func show_popover(info: Dictionary, screen_pos: Vector2) -> void:
	var back := Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			close())
	board.hud_layer.add_child(back)
	popover = back
	back.theme = UITheme.base_theme()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.card_style())
	panel.custom_minimum_size = Vector2(620, 0)
	back.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	vb.add_child(UITheme.make_label(info["title"], 36, UITheme.INK))
	var tags := HFlowContainer.new()
	tags.add_theme_constant_override("h_separation", 8)
	tags.add_child(UITheme.make_chip(info["zone"], Color("#3C6EA5")))
	tags.add_child(UITheme.make_chip(info["lane"], UITheme.GOLD_DARK))
	vb.add_child(tags)
	for line in info["effects"]:
		vb.add_child(UITheme.make_label(line, 26, UITheme.INK))
	for line in info["traps"]:
		vb.add_child(UITheme.make_label(line, 26, Color("#8A2F2F")))
	var close_button := UITheme.make_button(I18n.t("ui.close"), "stone", 30)
	close_button.pressed.connect(close)
	vb.add_child(close_button)
	await board.get_tree().process_frame # размер плашки известен после раскладки
	if not is_instance_valid(panel):
		return
	var sz: Vector2 = panel.size
	var safe: Vector4 = UITheme.safe_insets(board)
	panel.position = Vector2(
		clampf(screen_pos.x - sz.x / 2.0, 20.0, 1060.0 - sz.x),
		clampf(screen_pos.y - sz.y - 40.0 if screen_pos.y > 900.0 else screen_pos.y + 40.0, safe.y + 230.0, board.get_viewport_rect().size.y - safe.w - 200.0 - sz.y))

func close() -> void:
	if popover != null and is_instance_valid(popover):
		popover.queue_free()
	popover = null
