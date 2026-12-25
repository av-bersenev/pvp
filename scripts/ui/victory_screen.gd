class_name VictoryScreen
extends RefCounted
# Экран победы: кто выиграл, статистика партии, «Реванш», меню, посмотреть поле.

var board: Node2D # game_board.gd

var overlay: ColorRect
var title: Label
var desc: Label
var time_label: Label # сколько длилась партия
var header: Label # «ПОБЕДА» / «ПОРАЖЕНИЕ»
var again_button: Button
var portrait: TextureRect
var stats_grid: GridContainer

func _init(p_board: Node2D) -> void:
	board = p_board

func build() -> void:
	overlay = ColorRect.new()
	overlay.color = Color(UITheme.SLATE_DARK, 0.78)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	board.hud_layer.add_child(overlay)
	var vb: VBoxContainer = UITheme.make_window(overlay, Vector2(960, 1500), false)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	header = UITheme.make_label(I18n.t("victory.win"), 84, UITheme.GOLD_LIGHT, false)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(header)

	var center := CenterContainer.new()
	vb.add_child(center)
	var frame := PanelContainer.new() # круглая золотая рамка 160×160
	frame.custom_minimum_size = Vector2(160, 160)
	frame.add_theme_stylebox_override("panel", UITheme.box(UITheme.NAVY_DARK, UITheme.GOLD, 5, 80, Vector4(7, 7, 7, 7)))
	center.add_child(frame)
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.material = UITheme.art_material(0.5)
	frame.add_child(portrait)

	title = UITheme.make_label("", 44, UITheme.PARCHMENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	desc = UITheme.make_label("", 28, UITheme.PARCHMENT_DARK)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(desc)
	time_label = UITheme.make_label("", 28, UITheme.PARCHMENT_DARK)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_label.visible = false
	vb.add_child(time_label)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.card_style())
	vb.add_child(card)
	stats_grid = GridContainer.new()
	stats_grid.columns = 3
	stats_grid.add_theme_constant_override("h_separation", 24)
	stats_grid.add_theme_constant_override("v_separation", 8)
	card.add_child(stats_grid)

	var again := UITheme.make_button(I18n.t("victory.rematch"), "gold", 44, 120.0)
	again.set_meta("i18n_key", "victory.rematch")
	again.pressed.connect(_on_again_pressed)
	vb.add_child(again)
	again_button = again
	var menu := UITheme.make_button(I18n.t("victory.menu"), "stone", 30, 90.0)
	menu.set_meta("i18n_key", "victory.menu")
	menu.pressed.connect(board.draft.leave_to_menu)
	vb.add_child(menu)
	var view := UITheme.make_button(I18n.t("victory.board"), "stone", 30, 90.0)
	view.set_meta("i18n_key", "victory.board")
	view.pressed.connect(func(): overlay.visible = false)
	vb.add_child(view)

# Заполняет экран итогов; показывается только вне быстрого режима
func show(p: PlayerState, note: String = "") -> void:
	if board.net != null:
		OnlineSave.delete() # партия окончена, возвращаться некуда
		board.net.finish() # партия сыграна: сервер больше ничего не присуждает (после неявки уже закрыта)
	var lost: bool = (board.game_mode == "ai" and p.is_ai) or board.online.is_remote(board.players.find(p))
	header.text = I18n.t("victory.lose") if lost else I18n.t("victory.win")
	again_button.visible = board.net == null
	portrait.texture = ArtAssets.hero_portrait(p.hero_id)
	title.text = p.display_name()
	title.add_theme_color_override("font_color", board._token_color(p))
	desc.text = I18n.t("victory.desc") % [p.step, board.turn_count, board._turns_word(board.turn_count)]
	if not note.is_empty():
		desc.text = note # победа по неявке: «достиг клетки…» к ней не подходит, клетки видны в таблице
	var minutes: int = board.clock.minutes()
	time_label.visible = minutes > 0
	time_label.text = I18n.t("victory.time") % minutes
	if board.clock.turns > 0:
		time_label.text += "\n" + I18n.t("victory.turn_time") % [maxi(1, roundi(board.clock.average_turn())), maxi(1, roundi(board.clock.longest))]
	_fill_stats()
	overlay.visible = not board._fast_mode()

func _fill_stats() -> void:
	for c in stats_grid.get_children():
		stats_grid.remove_child(c)
		c.queue_free()
	var header: Array = [I18n.t("stats.header")]
	for q in board.players:
		header.append(GameData.hero_short(q.hero_id) if not q.hero_id.is_empty() else I18n.player_name(q.base_name))
	var rows: Array = [header, [I18n.t("stats.cell"), board.players[0].step, board.players[1].step]]
	var titles: Dictionary = {"artifacts_used": I18n.t("stats.artifacts"), "hero_powers": I18n.t("stats.power"), "duels_won": I18n.t("stats.duels"),
		"traps_triggered": I18n.t("stats.traps"), "monster_hits": I18n.t("stats.monsters")}
	for key in titles:
		rows.append([titles[key], board.match_stats[key][0], board.match_stats[key][1]])
	for key in [["good", "stats.good"], ["bad", "stats.bad"], ["best", "stats.combo"]]:
		rows.append([I18n.t(key[1]), board.state.fate[key[0]][0], board.state.fate[key[0]][1]])
	for r in rows.size():
		for col in 3:
			var color: Color = UITheme.INK
			if r == 0 and col > 0:
				color = board._token_color(board.players[col - 1]).darkened(0.35)
			var lbl := UITheme.make_label(str(rows[r][col]), 30 if r > 0 else 28, color, false)
			if col == 0:
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			else:
				lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				lbl.custom_minimum_size = Vector2(180, 0)
			stats_grid.add_child(lbl)

func _on_again_pressed() -> void:
	overlay.visible = false
	if board.game_over and not board.is_busy and not board.is_modal_open:
		await board.start_new_game(false)
