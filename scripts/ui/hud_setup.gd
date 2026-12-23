class_name HudSetup
extends RefCounted
# Сборка экрана партии при запуске: HUD дизайнера, плашки поверх поля, перенос карты в HUD.

var board: Node2D # game_board.gd

# Динамический UI (создаётся кодом)
const HUD_SCENE := preload("res://scenes/ui/GameHUD.tscn")
const VIEW_HEIGHT: float = 84.0

func _init(p_board: Node2D) -> void:
	board = p_board

# Кубик и крупные фразы поверх карты, под списком ленты
func build_overlays() -> void:
	board.dice_overlay = DiceOverlay.new()
	board.dice_overlay.name = "DiceOverlay"
	board.hud.get_board_overlay().add_child(board.dice_overlay)
	board.dice_overlay.free_field = board.cards.dice_field

	board.phrases = PhraseOverlay.new()
	board.phrases.busy_areas = board.shows.hero_areas
	board.hud.get_board_overlay().add_child(board.phrases)

func build_frame() -> void:
	board.hud = HUD_SCENE.instantiate()
	board.hud.layer = 0 # модальные окна ($UI) и hud_layer лежат выше
	board.add_child(board.hud)
	board.roll_button = board.hud.get_node("%RollButton")
	board.pause_button = board.hud.get_node("%MenuButton")
	var overlay: Control = board.hud.get_board_overlay()
	
	board.status_label.reparent(overlay, false)
	board.status_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	board.status_label.offset_left = 10
	board.status_label.offset_right = -GameHUD.SIDE_W - 6.0
	board.status_label.offset_top = -86
	board.status_label.custom_minimum_size = Vector2(0, 80)
	board.status_label.offset_bottom = -6
	board.status_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	board.status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	board.status_label.mouse_filter = Control.MOUSE_FILTER_STOP
	board.status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	board.status_label.clip_text = false
	board.status_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	board.status_label.gui_input.connect(board.feed.on_status_input)
	board.status_label.add_theme_font_size_override("font_size", 30)
	board.status_label.add_theme_stylebox_override("normal", UITheme.box(Color(0.008, 0.055, 0.125, 0.94), Color("#E6B34A"), 3, 14, Vector4(16, 6, 78, 6)))
	
	board.auto_test_button.reparent(overlay, false)
	board.auto_test_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT) # справа — кнопки масштаба
	board.auto_test_button.offset_left = 10
	board.auto_test_button.offset_right = 178
	board.auto_test_button.offset_top = -128
	board.auto_test_button.offset_bottom = -94
	board.auto_test_button.focus_mode = Control.FOCUS_NONE
	UITheme.style_button(board.auto_test_button, "stone", 18)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = board.auto_test_button.get_theme_stylebox(st).duplicate()
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		board.auto_test_button.add_theme_stylebox_override(st, sb)
	board.auto_test_button.visible = board._dev_tools_enabled()

	board.results_button = UITheme.make_button(I18n.t("hud.results"), "gold", 28)
	board.results_button.set_meta("i18n_key", "hud.results")
	board.results_button.focus_mode = Control.FOCUS_NONE
	board.results_button.visible = false
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = board.results_button.get_theme_stylebox(st).duplicate()
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		board.results_button.add_theme_stylebox_override(st, sb)
	overlay.add_child(board.results_button)
	board.results_button.custom_minimum_size = Vector2.ZERO
	board.results_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	board.results_button.offset_left = 10
	board.results_button.offset_right = 210
	board.results_button.offset_top = -202
	board.results_button.offset_bottom = -138
	board.results_button.pressed.connect(board.pause_menu.open_results)

# Поле переезжает в SubViewport внутри рамки HUD. Пути узлов в сцене остаются прежними.
func mount_board() -> void:
	board.board_viewport = board.hud.get_board_viewport()
	var preview: Node = board.board_viewport.get_node("BoardPreview")
	board.board_viewport.remove_child(preview)
	preview.queue_free()
	board.board_viewport.transparent_bg = true
	for node in board.get_children():
		if node is Node2D:
			node.reparent(board.board_viewport, false)
	board.camera.make_current()
	board.board_viewport.size_changed.connect(board.cam.on_board_resized)
	board.hud.get_map_container().gui_input.connect(board.cam.on_map_input)

func build_layers() -> void:
	board.hud_layer = CanvasLayer.new()
	board.hud_layer.layer = 5
	board.add_child(board.hud_layer)
	board.cards.build()
	_build_view_menu()
	board.marks.build_finish()
	board.modal.build_peek_button()
	board.get_viewport().size_changed.connect(func(): board.cam.place_view_ui.call_deferred())
	board.cam.refresh_view_ui()
	board.intro.build()

# Кнопки обзора «Гора / Подземелье / Весь стол»: видны, пока выбирают клетку
func _build_view_menu() -> void:
	var titles := {board.cam.ZONE_MOUNTAIN: I18n.t("zone.mountain"), board.cam.ZONE_DUNGEON: I18n.t("zone.dungeon"), board.cam.ZONE_ALL: I18n.t("zone.all")}
	board.cam.view_menu = HBoxContainer.new()
	board.cam.view_menu.add_theme_constant_override("separation", 10)
	board.hud_layer.add_child(board.cam.view_menu)
	for zone in [board.cam.ZONE_MOUNTAIN, board.cam.ZONE_DUNGEON, board.cam.ZONE_ALL]:
		var b := Button.new()
		b.text = titles[zone]
		b.set_meta("i18n_key", "zone." + zone)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE # Tab не должен переключать фокус кнопок
		b.custom_minimum_size = Vector2(0, VIEW_HEIGHT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.style_button(b, "view", 30)
		b.pressed.connect(board.cam.on_view_button_pressed.bind(zone))
		board.cam.view_menu.add_child(b)
		board.cam.view_buttons[zone] = b
	board.cam.update_view_buttons()
