class_name MatchIntro
extends RefCounted
# Вступление: крупный план старта и «герой VS герой», затем общий план и наезд на Гору.

var board: Node2D # game_board.gd

const INTRO_SECONDS: float = 1.5

var overlay: ColorRect
var intro_cards: Array[Label] = []
var intro_portraits: Array[TextureRect] = []
var _intro_id: int = 0

func _init(p_board: Node2D) -> void:
	board = p_board

# Вступление: «герой VS герой» поверх крупного плана старта
func build() -> void:
	overlay = ColorRect.new()
	overlay.color = Color(UITheme.SLATE, 0.6)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	board.hud_layer.add_child(overlay)
	var intro_margin := UITheme.SafeMargin.new(Vector4(20, 20, 20, 20))
	overlay.add_child(intro_margin)
	var intro_col := VBoxContainer.new()
	intro_col.alignment = BoxContainer.ALIGNMENT_CENTER
	intro_col.add_theme_constant_override("separation", 30)
	intro_margin.add_child(intro_col)
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 600)
	row.add_theme_constant_override("separation", 12)
	intro_col.add_child(row)
	for i in 2:
		if i == 1:
			var vs := Label.new()
			vs.text = "VS"
			vs.add_theme_font_size_override("font_size", 64)
			vs.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
			vs.add_theme_color_override("font_outline_color", UITheme.SLATE_DARK)
			vs.add_theme_constant_override("outline_size", 14)
			vs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(vs)
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", UITheme.card_style())
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 16)
		panel.add_child(column)
		var portrait: TextureRect = UITheme.make_art(null, 260.0, true)
		portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(portrait)
		intro_portraits.append(portrait)
		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 27)
		lbl.add_theme_color_override("font_color", UITheme.INK)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(lbl)
		row.add_child(panel)
		intro_cards.append(lbl)
	var hint := Label.new()
	hint.text = I18n.t("intro.skip")
	hint.set_meta("i18n_key", "intro.skip")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 28)
	hint.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	intro_col.add_child(hint)

# Вступление: крупный план старта + VS-оверлей, затем общий план и наезд на Гору
func play() -> void:
	var start_pos: Vector2 = board.players[0].token.route[0]
	board.cam.view_mode = board.cam.ZONE_ALL
	board.cam.update_view_buttons()
	if board._fast_mode():
		board.cam.view_zone(board.cam.ZONE_MOUNTAIN)
		return
	board.cam.move_to(start_pos, board.cam.fit_zoom() * board.cam.START_ZOOM, 0.0)
	for i in 2:
		var p: PlayerState = board.players[i]
		var art: String = "—"
		if not p.artifacts.is_empty():
			art = GameData.artifact_name(p.artifacts[0])
		intro_portraits[i].texture = ArtAssets.hero_portrait(p.hero_id)
		intro_cards[i].text = I18n.t("intro.card") % [I18n.player_name(p.base_name), GameData.hero_name(p.hero_id), GameData.hero_ability(p.hero_id), GameData.hero_desc(p.hero_id), art]
		intro_cards[i].add_theme_color_override("font_color", board._token_color(p))
	overlay.visible = true
	board._intro_active = true
	_intro_id += 1
	var my_id: int = _intro_id
	board.get_tree().create_timer(INTRO_SECONDS).timeout.connect(func(): if board._intro_active and _intro_id == my_id: board._intro_done.emit())
	await board._intro_done
	board._intro_active = false
	overlay.visible = false
	board.cam.view_zone(board.cam.ZONE_ALL, Vector2.INF, 1.0)
	await board.get_tree().create_timer(1.1).timeout
	board.cam.view_zone(board.cam.ZONE_MOUNTAIN, Vector2.INF, 1.0)
	await board.get_tree().create_timer(1.0).timeout
