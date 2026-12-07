extends Node2D

const AUTO_TEST_SPEED: float = 3.0
const AUTO_TEST_HERO_CHANCE: float = 0.2 # шанс применить силу героя перед ходом в автотесте
const MAX_CHAIN_DEPTH: int = 12

# --- Камера и зоны поля ---
const MOUNTAIN_H: float = 1158.0 * 1080.0 / 1358.0 # высота блока «Гора» в мире
const DUNGEON_H: float = 2576.0 * 1080.0 / 4074.0 # высота блока «Подземелье»
const WORLD_W: float = 1080.0
const ZONE_ZOOM: float = 1.6 # крупность камеры на зоне
const START_ZOOM: float = 2.6 # крупный план старта
const INTRO_SECONDS: float = 1.5
const ZONE_MOUNTAIN: String = "mountain"
const ZONE_DUNGEON: String = "dungeon"
const ZONE_ALL: String = "all"
const ZONE_FREE: String = "free" # камеру сдвинули мышкой/пальцем

signal _modal_selected(value: Variant)
signal _intro_done

class PlayerState:
	var base_name: String
	var side: String
	var sprite: Sprite2D
	var route: Array[Vector2]
	var offset: Vector2
	var hero_id: String = ""
	var hero_uses: int = 0
	var artifacts: Array[String] = []
	var dice_modifier: int = 0
	var step: int = 0
	var skip_turns: int = 0
	var guard_active: bool = false
	var shadow_active: bool = false
	var shield_active: bool = false # «Щит героя» включён заранее и отразит ближайшую атаку
	var fixed_roll: int = 0 # число «Мантии фортуны» вместо ближайшего броска хода
	var artifact_charges: Dictionary = {} # заряды артефактов с ограничением (Книга заклинаний)
	var is_ai: bool = false # игрок управляется ИИ (режим «Против ИИ»)

	func _init(p_name: String, p_side: String, p_sprite: Sprite2D, p_route: Array[Vector2], p_offset: Vector2) -> void:
		base_name = p_name
		side = p_side
		sprite = p_sprite
		route = p_route
		offset = p_offset

	func display_name() -> String:
		if hero_id.is_empty():
			return base_name
		return "%s (%s)" % [GameData.HEROES[hero_id]["short_name"], base_name]

@onready var path_p1_node: Node2D = $Cells/Patch_P1
@onready var path_p2_node: Node2D = $Cells/Patch_P2
@onready var path_shared_node: Node2D = $Cells/Patch_Shared

@onready var player1_sprite: Sprite2D = $Players/Player1
@onready var player2_sprite: Sprite2D = $Players/Player2

@onready var ui_layer: CanvasLayer = $UI
@onready var status_label: Label = $UI/StatusLabel
@onready var auto_test_button: Button = $UI/AutoTestButton

# Динамический UI (создаётся кодом)
const HUD_SCENE := preload("res://scenes/ui/GameHUD.tscn")
const ZOOM_STEP: float = 1.25
var hud: GameHUD
var board_viewport: SubViewport
var roll_button: Button
var artifacts_button: Button # мешок
var heroes_button: Button # аватар
var view_menu: HBoxContainer # «Гора / Подземелье / Весь стол», открывается кнопкой карты
var _view_menu_open: bool = false
var modal_overlay: ColorRect
var modal_title: Label
var modal_desc: Label
var modal_list_container: VBoxContainer
var modal_grid_container: GridContainer
var modal_card_grid: GridContainer # 2 колонки карточек (артефакты, герои)
var modal_footer: VBoxContainer # кнопки под карточками («Закрыть», «Пропустить»), вне прокрутки
var victory_overlay: ColorRect
var victory_title: Label
var victory_desc: Label
var player_chip_boxes: Array[HFlowContainer] = []
var pause_button: Button
var draft_menu_button: Button # «← В главное меню» на экранах драфта (не входит в варианты выбора)
var _in_draft: bool = false
var game_mode: String = "hotseat" # "hotseat" | "ai": режим текущей партии
var _ai_turn_running: bool = false
var overlay_layer: CanvasLayer # энциклопедия, памятка, настройки и подтверждения поверх всего
var _cell_popover: Control # подсказка по клетке (фон + плашка), null — закрыта
var _cell_points: Array = [] # [{pos: Vector2, idx: int, lane: String}] для попадания тапом по клетке
var _press_pos: Vector2 = Vector2.ZERO
var _press_moved: bool = false
var _game_started: bool = false # драфт и вступление завершены: состояние можно сохранять
var _card_sig: Array[String] = ["", ""]
var _card_active: Array[int] = [-1, -1]
var skeleton_markers_root: Node2D
var hud_layer: CanvasLayer # поверх модального окна, чтобы обзор работал и во время выбора
var view_buttons: Dictionary = {} # зона -> Button
var player_cards: Array[Label] = []
var player_card_panels: Array[PanelContainer] = []
var peek_back_button: Button
var intro_overlay: ColorRect
var intro_cards: Array[Label] = []
var camera: Camera2D
var view_mode: String = ZONE_ALL
var _cam_tween: Tween
var _intro_active: bool = false
var modal_picks_cells: bool = false # открыто окно выбора клетки на карте (обзор разрешён)
var _dragging: bool = false
var finish_marker: Node2D
var _intro_id: int = 0
var force_cinematic: bool = false # тест анимаций камеры без окна: не пропускать их в headless

var players: Array[PlayerState] = []
var available_artifacts: Array[String] = [] # каждый артефакт существует в одном экземпляре на партию
var traps: Array = [] # [{cell: int, owner: int, node: Node2D}]

var current_turn: int = 0
var is_busy: bool = false
var is_modal_open: bool = false
var game_over: bool = false
var is_auto_test: bool = false
var turn_cancelled: bool = false # «Сфера безмолвия» отменила текущий ход
# Тестовые подстановки (tests/scenarios.gd): значения кубика и ответы на модальные окна по порядку
var test_rolls: Array[int] = []
var test_choices: Array = []
var last_modal_options: Array = [] # опции последнего окна (проверка, что в выборе все артефакты)
var bot_smart: bool = false # осмысленные боты (tests/autorun.gd): силы, артефакты и реакции применяются всегда
var event_log: Array = [] # журнал для статистики баланса: {kind: got|used|hero, player, id}
var turn_count: int = 0 # ходов в текущей партии (включая пропущенные)
var play_stats: Dictionary = {} # счётчики событий партии для автотеста: ключ -> сколько раз

func _ready() -> void:
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	camera = $Camera
	_build_game_hud()
	_build_dynamic_ui()
	_build_hud()
	_build_victory_overlay()
	overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 10
	add_child(overlay_layer)
	_move_board_into_hud()
	_camera_to(Vector2(WORLD_W / 2.0, (MOUNTAIN_H + DUNGEON_H) / 2.0), _fit_zoom(), 0.0)
	
	heroes_button.pressed.connect(func(): _view_menu_open = false; _refresh_view_ui())
	roll_button.pressed.connect(_on_roll_button_pressed)
	auto_test_button.pressed.connect(_on_auto_test_button_pressed)
	artifacts_button.pressed.connect(_on_artifacts_button_pressed)
	heroes_button.pressed.connect(_on_heroes_button_pressed)
	pause_button.pressed.connect(_on_pause_pressed)
	hud.settings_pressed.connect(_on_settings_pressed)
	hud.map_pressed.connect(_on_map_pressed)
	hud.zoom_in_pressed.connect(_zoom_by.bind(ZOOM_STEP))
	hud.zoom_out_pressed.connect(_zoom_by.bind(1.0 / ZOOM_STEP))
	
	# Прямой запуск сцены (тесты, F6) идёт без главного меню: режим по умолчанию — сразу драфт
	var sess: Node = _session()
	if sess != null and DisplayServer.get_name() != "headless":
		sess.apply_speed()
	if sess != null and sess.mode == sess.MODE_AI:
		game_mode = "ai"
	if sess != null and sess.mode == sess.MODE_CONTINUE and not SaveManager.read().is_empty():
		_continue_game(SaveManager.read())
	else:
		start_new_game()

# Менеджер сессии (autoload). Может отсутствовать, если сцену запустили без проекта.
func _session() -> Node:
	return get_node_or_null("/root/GameSession")

func _follow_enabled() -> bool:
	var sess: Node = _session()
	return sess == null or sess.camera_follow

func _notification(what: int) -> void:
	# Сворачивание или закрытие приложения: сохраняем партию, если сейчас не идёт ход
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not is_busy:
			_autosave()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# --- ИГРОВОЙ HUD ---
func _build_game_hud() -> void:
	hud = HUD_SCENE.instantiate()
	hud.layer = 0 # модальные окна ($UI) и hud_layer лежат выше
	add_child(hud)
	roll_button = hud.get_node("%RollButton")
	artifacts_button = hud.get_node("%BagButton")
	heroes_button = hud.get_hero_button()
	pause_button = hud.get_node("%MenuButton")
	hud.set_board_insets(124.0, 96.0)
	var overlay: Control = hud.get_board_overlay()
	
	status_label.reparent(overlay, false)
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_label.offset_left = 22
	status_label.offset_right = -22
	status_label.offset_top = -94
	status_label.offset_bottom = -20
	status_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_label.add_theme_font_size_override("font_size", 26)
	status_label.add_theme_stylebox_override("normal", UITheme.box(Color("#0B2547"), Color("#E6B34A"), 2, 10, Vector4(14, 4, 14, 4)))
	
	auto_test_button.reparent(overlay, false)
	auto_test_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	auto_test_button.offset_left = -190
	auto_test_button.offset_right = -22
	auto_test_button.offset_top = -134
	auto_test_button.offset_bottom = -100
	auto_test_button.focus_mode = Control.FOCUS_NONE
	UITheme.style_button(auto_test_button, "stone", 18)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = auto_test_button.get_theme_stylebox(st).duplicate()
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		auto_test_button.add_theme_stylebox_override(st, sb)

# Поле переезжает в SubViewport внутри рамки HUD. Пути узлов в сцене остаются прежними.
func _move_board_into_hud() -> void:
	board_viewport = hud.get_board_viewport()
	var preview: Node = board_viewport.get_node("BoardPreview")
	board_viewport.remove_child(preview)
	preview.queue_free()
	board_viewport.transparent_bg = true
	for node in get_children():
		if node is Node2D:
			node.reparent(board_viewport, false)
	camera.make_current()
	board_viewport.size_changed.connect(_on_board_resized)
	hud.get_map_container().gui_input.connect(_on_map_input)

func _on_board_resized() -> void:
	if view_mode == ZONE_FREE:
		_camera_to(_clamped_center(camera.position, _zone_rect(ZONE_ALL), camera.zoom.x), camera.zoom.x, 0.0)
	elif players.size() == 2:
		_view_zone(view_mode, Vector2.INF, 0.0)
	else:
		_camera_to(_zone_rect(ZONE_ALL).get_center(), _fit_zoom(), 0.0)

func _zoom_by(factor: float) -> void:
	if _intro_active:
		return
	var z: float = clampf(camera.zoom.x * factor, _fit_zoom(), _fit_zoom() * START_ZOOM)
	_camera_to(_clamped_center(camera.position, _zone_rect(ZONE_ALL), z), z, 0.2)
	view_mode = ZONE_FREE
	_update_view_buttons()

func _on_map_pressed() -> void:
	_view_menu_open = not _view_menu_open
	_refresh_view_ui()

func _on_settings_pressed() -> void:
	if is_busy or is_modal_open or is_auto_test:
		return
	var sp := SettingsPanel.new()
	sp.in_game = true
	await _show_overlay(sp)

# --- СОЗДАНИЕ МОДАЛЬНОГО ОКНА ---
func _build_dynamic_ui() -> void:
	skeleton_markers_root = Node2D.new()
	skeleton_markers_root.name = "SkeletonMarkers"
	add_child(skeleton_markers_root)
	move_child(skeleton_markers_root, $Players.get_index()) # значки ловушек лежат под фишками
	
	modal_overlay = ColorRect.new()
	modal_overlay.color = UITheme.SHADE
	modal_overlay.position = Vector2.ZERO
	modal_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_overlay.visible = false
	ui_layer.add_child(modal_overlay)
	
	var panel := PanelContainer.new()
	panel.position = Vector2(40, 190)
	panel.size = Vector2(1000, 1500)
	panel.add_theme_stylebox_override("panel", UITheme.window_style())
	modal_overlay.add_child(panel)
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)
	
	modal_title = Label.new()
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_title.add_theme_font_size_override("font_size", 36)
	modal_title.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	modal_title.add_theme_stylebox_override("normal", UITheme.title_style())
	vbox.add_child(modal_title)
	
	modal_desc = Label.new()
	modal_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_desc.add_theme_font_size_override("font_size", 25)
	modal_desc.add_theme_color_override("font_color", UITheme.PARCHMENT)
	vbox.add_child(modal_desc)
	
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)
	
	var content_holder := VBoxContainer.new()
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_holder.add_theme_constant_override("separation", 14)
	scroll.add_child(content_holder)
	
	modal_list_container = VBoxContainer.new()
	modal_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_list_container.add_theme_constant_override("separation", 14)
	content_holder.add_child(modal_list_container)
	
	modal_card_grid = GridContainer.new()
	modal_card_grid.columns = 2
	modal_card_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_card_grid.add_theme_constant_override("h_separation", 16)
	modal_card_grid.add_theme_constant_override("v_separation", 16)
	content_holder.add_child(modal_card_grid)
	
	modal_grid_container = GridContainer.new()
	modal_grid_container.columns = 6
	modal_grid_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_grid_container.add_theme_constant_override("h_separation", 10)
	modal_grid_container.add_theme_constant_override("v_separation", 10)
	content_holder.add_child(modal_grid_container)
	
	modal_footer = VBoxContainer.new()
	modal_footer.add_theme_constant_override("separation", 12)
	vbox.add_child(modal_footer)
	
	# Выход из драфта: отдельная кнопка вне options, чтобы не менять варианты выбора и test_choices
	draft_menu_button = UITheme.make_button("← В главное меню", "stone", 28)
	draft_menu_button.visible = false
	draft_menu_button.pressed.connect(_on_draft_menu_pressed)
	vbox.add_child(draft_menu_button)

# Данные карточки артефакта: название, метки типа применения, описание, причина недоступности
func _artifact_card(a: Dictionary, title: String, note: String = "") -> Dictionary:
	return {"title": title, "tags": UITheme.artifact_tags(a["use"]), "desc": a["desc"], "note": note}

func _hero_card(h: Dictionary, owner: String = "", extra: String = "", note: String = "") -> Dictionary:
	var sub: String = "«%s»" % h["ability"]
	if not owner.is_empty():
		sub = "%s\n%s" % [owner, sub]
	var desc: String = h["desc"]
	if not extra.is_empty():
		desc += "\n" + extra
	return {"title": h["name"] if owner.is_empty() else h["short_name"], "subtitle": sub, "desc": desc, "note": note}

# Ответ бота на окно выбора: сценарные ответы теста (test_choices), решение BotAI или случайный вариант.
# who — индекс игрока, которому адресовано окно (-1 — не определён).
func _bot_answer(title: String, desc: String, options: Array, use_grid: bool, who: int) -> Variant:
	var valid: Array = options.filter(func(o): return not o.get("disabled", false) and not _is_cancel(o.get("value")))
	if valid.is_empty():
		return null
	if not test_choices.is_empty():
		var want: Variant = test_choices.pop_front()
		if _is_cancel(want):
			return want
		for o in valid:
			if typeof(o["value"]) == typeof(want) and o["value"] == want:
				return want
		print("ТЕСТ: ответ «%s» не найден среди вариантов окна «%s»" % [str(want), title])
	var is_ai_player: bool = who >= 0 and who < players.size() and players[who].is_ai
	if bot_smart or is_ai_player:
		var smart: Variant = BotAI.pick(self, who, title, desc, valid, use_grid)
		if smart != null:
			return smart
	return valid.pick_random()["value"]

# Плавная пауза в действиях ИИ (0.6–0.9 с). Таймер идёт со скоростью анимаций (1x/2x), в тестах пропускается.
func _ai_pause() -> void:
	if _fast_mode():
		return
	await get_tree().create_timer(randf_range(0.6, 0.9)).timeout

# Объявить выбор ИИ в статусе и выдержать паузу, чтобы игрок успел заметить действие
func _ai_announce_choice(title: String, options: Array, value: Variant) -> void:
	var label: String = ""
	for o in options:
		if typeof(o["value"]) == typeof(value) and o["value"] == value:
			label = str(o["label"])
	var short_name: String = label.get_slice("\n", 0)
	var text: String = ""
	if title.begins_with("Реакция"):
		text = "ИИ отвечает: %s" % short_name.get_slice(":", 0)
	elif title.begins_with("Невидимые страницы"):
		if typeof(value) == TYPE_BOOL and value:
			text = "ИИ применяет силу: Невидимые страницы"
	elif title.begins_with("Бросок"):
		if value is String and GameData.ARTIFACTS.has(value):
			text = "ИИ применяет: %s" % GameData.ARTIFACTS[value]["name"]
	elif value is String and GameData.HEROES.has(value):
		text = "ИИ выбирает героя: %s" % GameData.HEROES[value]["short_name"]
	elif value is String and GameData.ARTIFACTS.has(value):
		text = "ИИ выбирает артефакт: %s" % GameData.ARTIFACTS[value]["name"]
	if text.is_empty():
		return
	status_label.text = text
	await _ai_pause()

func _ask_modal(title: String, desc: String, options: Array, use_grid: bool = false, who: int = -1) -> Variant:
	last_modal_options = options
	if is_auto_test:
		await get_tree().create_timer(0.15).timeout
		return _bot_answer(title, desc, options, use_grid, who)
	# Окно адресовано ИИ: решение принимает BotAI, человеку окно не показывается
	if who >= 0 and who < players.size() and players[who].is_ai:
		var ai_value: Variant = _bot_answer(title, desc, options, use_grid, who)
		await _ai_announce_choice(title, options, ai_value)
		return ai_value
	
	is_modal_open = true
	_set_main_buttons_disabled(true)
	
	modal_title.text = title
	modal_desc.text = desc
	modal_desc.visible = not desc.is_empty()
	
	for box in [modal_list_container, modal_grid_container, modal_card_grid, modal_footer]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	
	var has_cards: bool = options.any(func(o): return o.has("card"))
	modal_list_container.visible = not use_grid
	modal_grid_container.visible = use_grid
	modal_card_grid.visible = has_cards
	var seen_card: bool = false
	
	for opt in options:
		var disabled: bool = opt.get("disabled", false)
		if opt.has("card"):
			seen_card = true
			var card: PanelContainer = UITheme.make_card(opt["card"], disabled)
			var cbtn: Button = card.get_child(card.get_child_count() - 1)
			cbtn.pressed.connect(_on_modal_btn_pressed.bind(opt["value"]))
			modal_card_grid.add_child(card)
			continue
		var btn := Button.new()
		btn.text = opt["label"]
		btn.disabled = disabled
		btn.custom_minimum_size = Vector2(130, 90) if use_grid else Vector2(0, 100)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var is_gold: bool = opt.get("gold", false) or (opt["value"] is String and opt["value"] == "__random_all__")
		UITheme.style_button(btn, "gold" if is_gold else "stone", 26)
		btn.pressed.connect(_on_modal_btn_pressed.bind(opt["value"]))
		if has_cards and seen_card:
			modal_footer.add_child(btn)
		elif use_grid:
			modal_grid_container.add_child(btn)
		else:
			modal_list_container.add_child(btn) # при карточках — кнопки над ними
	
	draft_menu_button.visible = _in_draft
	peek_back_button.visible = false
	modal_picks_cells = use_grid
	_refresh_view_ui()
	modal_overlay.visible = true
	var chosen: Variant = await _modal_selected
	modal_overlay.visible = false
	peek_back_button.visible = false
	modal_picks_cells = false
	is_modal_open = false
	_refresh_view_ui()
	return chosen

# Безопасная проверка отмены: значения опций бывают int/bool/String,
# а сравнение int == String в Godot 4 — ошибка выполнения.
func _is_cancel(val: Variant) -> bool:
	return val == null or (val is String and val == "__cancel__")

func _on_draft_menu_pressed() -> void:
	var sess: Node = _session()
	if sess != null:
		sess.go_to_menu()
	else:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _on_modal_btn_pressed(val: Variant) -> void:
	_modal_selected.emit(val)

func _set_main_buttons_disabled(disabled: bool) -> void:
	roll_button.disabled = disabled
	artifacts_button.disabled = disabled
	heroes_button.disabled = disabled
	auto_test_button.disabled = disabled and not is_auto_test

# --- НОВАЯ ПАРТИЯ И ДРАФТ ---
func start_new_game(auto_draft: bool = false) -> void:
	game_over = false
	_game_started = false
	victory_overlay.visible = false
	is_busy = true
	current_turn = 0
	turn_count = 0
	event_log.clear()
	
	available_artifacts.clear()
	for id in GameData.ARTIFACTS.keys():
		available_artifacts.append(id)
	_clear_traps()
	
	var left_route: Array[Vector2] = _build_route(path_p1_node)
	var right_route: Array[Vector2] = _build_route(path_p2_node)
	if right_route.is_empty():
		right_route = left_route.duplicate()
	
	var candidates := [
		{"name": "Синий", "sprite": _sprite_for_color("Синий")},
		{"name": "Красный", "sprite": _sprite_for_color("Красный")}
	]
	candidates.shuffle()
	
	players = [
		PlayerState.new(candidates[0]["name"] + " Л", "left", candidates[0]["sprite"], left_route, Vector2(-14, 0)),
		PlayerState.new(candidates[1]["name"] + " П", "right", candidates[1]["sprite"], right_route, Vector2(14, 0))
	]
	
	for p in players:
		p.sprite.global_position = p.route[0] + p.offset
	players[1].is_ai = (game_mode == "ai") # человек — игрок 1, бот — игрок 2
	
	print("=== НОВАЯ ПАРТИЯ (%s) ===" % ("против ИИ" if game_mode == "ai" else "2 игрока"))
	_in_draft = true
	await _run_draft(auto_draft)
	_in_draft = false
	draft_menu_button.visible = false
	await _play_intro()
	
	_game_started = true
	is_busy = false
	_prepare_turn_ui() # здесь же происходит первое автосохранение

func _run_draft(force_random: bool = false) -> void:
	var free_heroes: Array[String] = []
	for hid in GameData.HEROES.keys():
		free_heroes.append(hid)
	
	var quick_random: bool = force_random or is_auto_test
	
	# 1. Выбор героев
	for i in players.size():
		if quick_random and not players[i].is_ai:
			var hid: String = free_heroes.pick_random()
			_assign_hero(players[i], hid)
			free_heroes.erase(hid)
			continue
		
		var opts: Array = []
		if i == 0:
			opts.append({"label": "🎲 Случайный драфт (быстрый старт)", "value": "__random_all__"})
		for hid in free_heroes:
			var h: Dictionary = GameData.HEROES[hid]
			opts.append({
				"label": "%s — «%s»\n%s" % [h["name"], h["ability"], h["desc"]],
				"value": hid,
				"card": _hero_card(h)
			})
		
		var chosen = await _ask_modal("Выбор героя: %s" % players[i].base_name, "Выберите персонажа для партии", opts, false, i)
		if chosen == "__random_all__":
			quick_random = true
			var hid: String = free_heroes.pick_random()
			_assign_hero(players[i], hid)
			free_heroes.erase(hid)
		else:
			_assign_hero(players[i], chosen)
			free_heroes.erase(chosen)
	
	# 2. Выбор 1 стартового артефакта каждому игроку
	for i in players.size():
		if quick_random and not players[i].is_ai:
			var aid: String = available_artifacts.pick_random()
			available_artifacts.erase(aid)
			_give_artifact(i, aid)
			print("Старт: %s получил «%s»" % [players[i].display_name(), GameData.ARTIFACTS[aid]["name"]])
		else:
			await _grant_artifact_choice(i, "Стартовый артефакт: %s" % players[i].display_name())

func _assign_hero(p: PlayerState, hid: String) -> void:
	p.hero_id = hid
	p.hero_uses = GameData.HEROES[hid]["uses"]
	print("Герой: %s -> %s" % [p.base_name, GameData.HEROES[hid]["name"]])

# Спрайт фишки по цвету игрока. В сцене Player1 окрашен красным, Player2 — синим:
# цвет названия («Синий»/«Красный») всегда совпадает с цветом фишки.
func _sprite_for_color(color_name: String) -> Sprite2D:
	return player2_sprite if color_name.begins_with("Синий") else player1_sprite

func _build_route(branch_node: Node2D) -> Array[Vector2]:
	var route: Array[Vector2] = []
	for cell in branch_node.get_children():
		route.append(cell.global_position)
	for cell in path_shared_node.get_children():
		route.append(cell.global_position)
	return route

func _prepare_turn_ui() -> void:
	if game_over:
		hud.set_roll_text("ЗАНОВО")
		hud.set_turn_status("Партия окончена", turn_count)
		roll_button.disabled = is_auto_test
		artifacts_button.disabled = true
		heroes_button.disabled = true
		auto_test_button.disabled = false
		return
	
	var p: PlayerState = players[current_turn]
	_set_main_buttons_disabled(is_auto_test or p.is_ai)
	auto_test_button.disabled = p.is_ai
	if _follow_enabled():
		_view_zone(_zone_of(p.step))
	_autosave()
	
	hud.set_bag_count(p.artifacts.size())
	hud.set_hero_uses(p.hero_uses)
	var turn_title: String = "Ходит %s" % p.display_name()
	if game_mode == "ai":
		turn_title = "Ход ИИ" if p.is_ai else "Твой ход"
	hud.set_turn_status(turn_title, turn_count + 1)
	
	var mod_txt: String = ""
	if p.dice_modifier != 0:
		mod_txt = " | Куб:%+d" % p.dice_modifier
	if p.shield_active:
		mod_txt += " | Щит"
	
	if p.skip_turns > 0:
		hud.set_roll_text("ПРОПУСТИТЬ")
		status_label.text = "%s пропускает ход (осталось: %d)" % [p.display_name(), p.skip_turns]
	else:
		hud.set_roll_text("БРОСИТЬ")
		status_label.text = "Ходит %s | Кл:%d%s" % [p.display_name(), p.step, mod_txt]
	
	# Ход ИИ начинается сам (в автотесте ходы ведёт _run_auto_test)
	if p.is_ai and not is_auto_test:
		_ai_take_turn.call_deferred()

# --- ОБРАБОТЧИКИ КНОПОК ---
func _on_roll_button_pressed() -> void:
	if is_auto_test or is_busy or is_modal_open or (not game_over and players[current_turn].is_ai):
		return
	if game_over:
		await start_new_game(false)
		return
	await _execute_turn()

func _on_auto_test_button_pressed() -> void:
	if is_modal_open:
		return
	if is_auto_test:
		_stop_auto_test()
		return
	if is_busy:
		return
	
	is_auto_test = true
	Engine.time_scale = AUTO_TEST_SPEED
	auto_test_button.text = "Стоп тест"
	_set_main_buttons_disabled(true)
	
	if game_over:
		await start_new_game(true)
	
	_run_auto_test()

func _run_auto_test() -> void:
	while is_auto_test and not game_over:
		# Силу героя можно применить и в чужой ход, поэтому перед каждым ходом
		# каждый герой с доступной силой пробует её применить
		for i in players.size():
			var use_hero: bool = BotAI.should_use_hero(self, i) if bot_smart else (_hero_power_block_reason(i).is_empty() and randf() < AUTO_TEST_HERO_CHANCE)
			if use_hero:
				print("Автотест: %s применяет силу героя" % players[i].display_name())
				is_busy = true
				await _activate_hero_power(i)
				is_busy = false
				if game_over or not is_auto_test:
					break
		if game_over or not is_auto_test:
			break

		# В автотесте с шансом 40% игрок пробует использовать артефакт перед броском
		var p: PlayerState = players[current_turn]
		if p.skip_turns == 0 and (bot_smart or randf() < 0.4):
			var usable: Array = []
			if bot_smart:
				usable = BotAI.artifacts_to_play(self, current_turn) # умный бот играет все подходящие артефакты
			else:
				for aid in p.artifacts:
					if _artifact_block_reason(current_turn, aid).is_empty():
						usable.append(aid)
				if not usable.is_empty():
					usable = [usable.pick_random()]
			for aid in usable:
				if not (aid in p.artifacts) or not _artifact_block_reason(current_turn, aid).is_empty():
					continue
				is_busy = true
				await _use_artifact(current_turn, aid)
				is_busy = false
				if game_over or not is_auto_test:
					break
			if game_over or not is_auto_test:
				break
		
		await _execute_turn()
		if is_auto_test and not game_over:
			await get_tree().create_timer(0.35).timeout
	
	_stop_auto_test()

func _stop_auto_test() -> void:
	is_auto_test = false
	var sess: Node = _session()
	Engine.time_scale = sess.anim_speed if sess != null else 1.0
	auto_test_button.text = "Запустить тест"
	if not is_busy and not is_modal_open:
		_prepare_turn_ui()

func _on_artifacts_button_pressed() -> void:
	if is_busy or is_modal_open or game_over or is_auto_test or players[current_turn].is_ai:
		return

	var p: PlayerState = players[current_turn]
	var opts: Array = []
	for aid in p.artifacts:
		var a: Dictionary = GameData.ARTIFACTS[aid]
		var note: String = _artifact_block_reason(current_turn, aid)
		opts.append({
			"label": "%s%s\n%s" % [_artifact_title(current_turn, aid), note, a["desc"]],
			"value": aid,
			"disabled": not note.is_empty(),
			"card": _artifact_card(a, _artifact_title(current_turn, aid), note.strip_edges())
		})
	opts.append({"label": "Закрыть", "value": "__cancel__"})

	var desc := "Выберите артефакт для применения" if not p.artifacts.is_empty() else "У вас пока нет артефактов"
	var chosen = await _ask_modal("Артефакты: %s" % p.display_name(), desc, opts)
	if _is_cancel(chosen):
		_prepare_turn_ui()
		return

	is_busy = true
	await _use_artifact(current_turn, chosen)
	is_busy = false
	_prepare_turn_ui()

func _grant_artifact_choice(player_idx: int, title: String) -> void:
	# Пул не пополняется: взятый или сыгранный артефакт изъят до конца партии
	if available_artifacts.is_empty():
		status_label.text = "Свободных артефактов больше нет"
		await get_tree().create_timer(0.8).timeout
		return
	
	var opts: Array = []
	for aid in available_artifacts:
		var a: Dictionary = GameData.ARTIFACTS[aid]
		opts.append({"label": "%s\n%s" % [a["name"], a["desc"]], "value": aid, "card": _artifact_card(a, a["name"])})
	
	var chosen = await _ask_modal(title, "Выберите один артефакт из доступных:", opts, false, player_idx)
	if chosen != null and chosen in available_artifacts:
		available_artifacts.erase(chosen)
		_give_artifact(player_idx, chosen)
		var aname: String = GameData.ARTIFACTS[chosen]["name"]
		status_label.text = "%s получил: %s" % [players[player_idx].display_name(), aname]
		print("Артефакт: %s выбрал «%s»" % [players[player_idx].display_name(), aname])
		await get_tree().create_timer(0.7).timeout

# Сыграть артефакт. Возвращает true, если артефакт разыгран (даже если его отменили реакцией).
func _use_artifact(player_idx: int, aid: String, reactive: bool = false) -> bool:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	var aname: String = GameData.ARTIFACTS[aid]["name"]

	if not _artifact_block_reason(player_idx, aid, reactive).is_empty():
		return false

	# 1) выбор параметров (отмена на этом шаге ничего не тратит)
	var chosen_val: Variant = null
	var picked_cells: Array[int] = []
	match aid:
		"diamond_arrow":
			var opts := []
			for n in range(1, 6):
				opts.append({"label": "Назад на %d" % n, "value": n})
			opts.append({"label": "Отмена", "value": "__cancel__"})
			chosen_val = await _ask_modal(aname, "На сколько клеток отодвинуть %s назад?" % opp.display_name(), opts, false, player_idx)
			if _is_cancel(chosen_val):
				return false
		"sword_of_honor":
			var opts := []
			for n in range(1, 6):
				opts.append({"label": "Вперёд на %d" % n, "value": n})
			opts.append({"label": "Отмена", "value": "__cancel__"})
			chosen_val = await _ask_modal(aname, "На сколько клеток продвинуть своего героя вперёд?", opts, false, player_idx)
			if _is_cancel(chosen_val):
				return false
		"lords_mark":
			var opts := []
			for delta in [-3, -2, -1, 1, 2, 3]:
				var dir_txt := "Вперёд на %d" % delta if delta > 0 else "Назад на %d" % abs(delta)
				opts.append({"label": dir_txt, "value": delta})
			opts.append({"label": "Отмена", "value": "__cancel__"})
			chosen_val = await _ask_modal(aname, "Куда передвинуть %s?" % opp.display_name(), opts, false, player_idx)
			if _is_cancel(chosen_val):
				return false
		"portal_scroll":
			var opts := []
			for delta in [-3, -2, -1, 1, 2, 3]:
				var dir_txt := "Вперёд на %d" % delta if delta > 0 else "Назад на %d" % abs(delta)
				opts.append({"label": dir_txt, "value": delta})
			opts.append({"label": "Отмена", "value": "__cancel__"})
			chosen_val = await _ask_modal(aname, "Куда передвинуть своего героя?", opts, false, player_idx)
			if _is_cancel(chosen_val):
				return false
		"fortune_mantle":
			var opts := []
			for n in range(1, 7):
				opts.append({"label": "Бросок %d" % n, "value": n})
			opts.append({"label": "Отмена", "value": "__cancel__"})
			chosen_val = await _ask_modal(aname, "Какое число назначить вместо броска кубика?", opts, false, player_idx)
			if _is_cancel(chosen_val):
				return false
		"joker_trap":
			var max_cell: int = opp.route.size() - 2
			for slot in range(1, 3):
				var grid_opts: Array = []
				for c in range(GameData.SHARED_START, max_cell + 1):
					# не более одной ловушки на клетку (общий лимит со скелетами Скайрона)
					grid_opts.append({"label": str(c), "value": c, "disabled": c in picked_cells or _has_trap_at(c)})
				var picked = await _ask_modal("%s (%d/2)" % [aname, slot], "Выберите клетку общего трека:", grid_opts, true, player_idx)
				if _is_cancel(picked):
					return false
				picked_cells.append(int(picked))

	# 2) артефакт уходит из руки насовсем
	p.artifacts.erase(aid)
	p.artifact_charges.erase(aid)
	print("Применён артефакт: %s -> «%s»" % [p.display_name(), aname])
	_stat("artifact:" + aid)
	_log_event("used", player_idx, aid)
	
	# 3) реакция соперника (Жезл чёрного короля / Щит героя) может отменить действие
	if await _artifact_negated(player_idx, aid):
		return true
	
	# 4) эффект
	match aid:
		"diamond_arrow":
			status_label.text = "%s: %s отходит на %d назад!" % [aname, opp.display_name(), chosen_val]
			await get_tree().create_timer(0.7).timeout
			await _move_player_to(opp_idx, opp.step - int(chosen_val))
		"sword_of_honor":
			status_label.text = "%s: %s идёт на %d вперёд!" % [aname, p.display_name(), chosen_val]
			await get_tree().create_timer(0.7).timeout
			await _move_player_to(player_idx, p.step + int(chosen_val))
		"lords_mark":
			var delta: int = int(chosen_val)
			status_label.text = "%s: %s сдвигается на %+d!" % [aname, opp.display_name(), delta]
			await get_tree().create_timer(0.7).timeout
			await _move_player_to(opp_idx, opp.step + delta)
		"portal_scroll":
			var delta: int = int(chosen_val)
			status_label.text = "%s: %s сдвигается на %+d!" % [aname, p.display_name(), delta]
			await get_tree().create_timer(0.7).timeout
			await _move_player_to(player_idx, p.step + delta)
		"poison_arrow":
			opp.skip_turns += 1
			status_label.text = "%s: %s +3 вперёд, %s пропустит ход!" % [aname, p.display_name(), opp.display_name()]
			await get_tree().create_timer(0.8).timeout
			await _move_player_to(player_idx, p.step + 3)
		"pathfinder_boots":
			p.dice_modifier += 1
			status_label.text = "%s: %s теперь получает +1 к броскам!" % [aname, p.display_name()]
			await get_tree().create_timer(0.9).timeout
		"sorcery_curse":
			opp.dice_modifier -= 1
			status_label.text = "%s: %s теперь получает −1 к броскам!" % [aname, opp.display_name()]
			await get_tree().create_timer(0.9).timeout
		"crown_of_power":
			opp.skip_turns += 2
			status_label.text = "%s: %s пропустит 2 хода!" % [aname, opp.display_name()]
			await get_tree().create_timer(0.9).timeout
		"silence_sphere":
			turn_cancelled = true
			status_label.text = "%s: ход %s отменён!" % [aname, opp.display_name()]
			await get_tree().create_timer(0.9).timeout
		"hero_shield":
			p.shield_active = true
			status_label.text = "%s: %s под защитой до ближайшей атаки" % [aname, p.display_name()]
			await get_tree().create_timer(0.9).timeout
		"fortune_mantle":
			p.fixed_roll = int(chosen_val)
			status_label.text = "%s: вместо броска будет %d" % [aname, p.fixed_roll]
			await get_tree().create_timer(0.8).timeout
		"dream_scepter":
			opp.skip_turns += 3
			status_label.text = "%s: %s пропустит 3 хода!" % [aname, opp.display_name()]
			await get_tree().create_timer(0.9).timeout
		"joker_trap":
			for c in picked_cells:
				_spawn_trap(c, player_idx, "joker")
			status_label.text = "%s: ловушки на клетках %d и %d!" % [aname, picked_cells[0], picked_cells[1]]
			print("Ловушки Джокера: клетки %s" % [str(picked_cells)])
			await get_tree().create_timer(0.9).timeout
		"chief_talisman":
			var mid: String = GameData.monster_near(opp.step)
			if not mid.is_empty():
				var m: Dictionary = GameData.MONSTERS[mid]
				opp.skip_turns += int(m["skip"])
				status_label.text = "%s: «%s» приручено, %s пропустит ходов: %d" % [aname, m["name"], opp.display_name(), m["skip"]]
				print("Талисман вождя: %s +%d пропуск(а) от «%s»" % [opp.display_name(), m["skip"], m["name"]])
				await get_tree().create_timer(0.9).timeout
	return true

# --- СИЛЫ ГЕРОЕВ (МОЖНО В СВОЙ И В ЧУЖОЙ ХОД) ---
func _on_heroes_button_pressed() -> void:
	if is_busy or is_modal_open or game_over or is_auto_test or players[current_turn].is_ai:
		return
	
	var opts: Array = []
	for i in players.size():
		var p: PlayerState = players[i]
		var h: Dictionary = GameData.HEROES[p.hero_id]
		var note: String = _hero_power_block_reason(i)

		opts.append({
			"label": "%s — «%s» (ост: %d)%s\n%s" % [p.display_name(), h["ability"], p.hero_uses, note, h["desc"]],
			"value": i,
			"disabled": not note.is_empty(),
			"card": _hero_card(h, p.display_name(), "Осталось применений: %d" % p.hero_uses, note.strip_edges())
		})
	opts.append({"label": "Закрыть", "value": "__cancel__"})
	
	var chosen = await _ask_modal("Силы героев", "Активную силу героя можно применить только в свой ход", opts)
	if _is_cancel(chosen):
		_prepare_turn_ui()
		return
	
	is_busy = true
	await _activate_hero_power(int(chosen))
	is_busy = false
	_prepare_turn_ui()

# Почему сила героя сейчас недоступна ("" — можно применять).
# Общая проверка для кнопки «Силы героев» и для автотеста.
func _hero_power_block_reason(player_idx: int) -> String:
	var p: PlayerState = players[player_idx]
	if p.hero_uses <= 0:
		return " [заряды израсходованы]"
	if p.hero_id == "fatih":
		return " [авто-вопрос при броске врага]"
	# Активные способности — только в свой непропускаемый ход
	if player_idx != current_turn:
		return " [только в свой ход]"
	if p.skip_turns > 0:
		return " [ход пропускается]"
	# Дистанции считаются только на общем треке: ветки 0–31 у героев разные
	var dist := _shared_distance(player_idx)
	match p.hero_id:
		"jane":
			if dist < 0:
				return " [герои на разных ветках]"
			if dist > 2:
				return " [нужна дистанция <= 2, сейчас %d]" % dist
		"chuck":
			if dist < 0:
				return " [герои на разных ветках]"
			if dist < 1 or dist > 2:
				return " [нужна дистанция 1–2, сейчас %d]" % dist
	return ""

func _activate_hero_power(player_idx: int) -> void:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]

	if not _hero_power_block_reason(player_idx).is_empty():
		return

	_stat("hero:" + p.hero_id)
	_log_event("hero", player_idx, p.hero_id)
	match p.hero_id:
		"charlie":
			p.hero_uses -= 1
			p.guard_active = true
			status_label.text = "Сторожевой пёс! %s не пропустит врага в следующий ход" % p.display_name()
			print("Сила Чарли активирована на клетке %d" % p.step)
			await get_tree().create_timer(1.0).timeout

		"jane":
			p.hero_uses -= 1
			if await _hero_negated(player_idx):
				return
			p.shadow_active = true
			status_label.text = "Шаг в тени! %s привязалась к %s" % [p.display_name(), opp.display_name()]
			print("Сила Джейн активирована (цель: %s)" % opp.display_name())
			await get_tree().create_timer(1.0).timeout

		"chuck":
			var diff: int = opp.step - p.step
			p.hero_uses -= 1
			if await _hero_negated(player_idx):
				return
			var target_step: int = p.step + (3 if diff > 0 else -3)
			status_label.text = "Яростный рёв! %s отталкивает %s на клетку %d" % [p.display_name(), opp.display_name(), clampi(target_step, 0, opp.route.size() - 1)]
			print("Сила Чака: %s (%d -> %d)" % [opp.display_name(), opp.step, target_step])
			await get_tree().create_timer(0.8).timeout
			await _move_player_to(opp_idx, target_step)

		"skairon":
			var max_cell: int = opp.route.size() - 2
			var picked_cells: Array[int] = []
			for slot in range(1, 3):
				var grid_opts: Array = []
				for c in range(1, max_cell + 1):
					# не более одной ловушки на клетку
					grid_opts.append({"label": str(c), "value": c, "disabled": c in picked_cells or _has_trap_at(c)})
				var chosen = await _ask_modal("Бросить кости (%d/2)" % slot, "Выберите клетку для скелета:", grid_opts, true, player_idx)
				if chosen == null:
					return
				picked_cells.append(int(chosen))

			p.hero_uses -= 1
			for c in picked_cells:
				_spawn_trap(c, player_idx, "skeleton")
			status_label.text = "Скайрон призвал скелетов на клетки %d и %d!" % [picked_cells[0], picked_cells[1]]
			print("Сила Скайрона: скелеты на клетках %s" % [str(picked_cells)])
			await get_tree().create_timer(1.0).timeout

		"false_richard":
			p.hero_uses -= 1
			if await _hero_negated(player_idx):
				return
			await _run_duel(player_idx, true)

func _has_trap_at(cell_idx: int) -> bool:
	for trap in traps:
		if trap["cell"] == cell_idx:
			return true
	return false

# Сработавший скелет исчезает с поля
func _remove_trap(trap: Dictionary) -> void:
	traps.erase(trap)
	if is_instance_valid(trap["node"]):
		trap["node"].queue_free()

func _clear_traps() -> void:
	for trap in traps:
		if is_instance_valid(trap["node"]):
			trap["node"].queue_free()
	traps.clear()

# is_turn_roll — основной бросок хода: на нём работают Мантия фортуны, Книга заклинаний и Амулет.
# В поединках эти артефакты не действуют.
func _roll_dice_for(player_idx: int, is_turn_roll: bool = false) -> int:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]

	while true:
		var raw: int
		if is_turn_roll and p.fixed_roll > 0:
			raw = p.fixed_roll
			p.fixed_roll = 0
			print("Мантия фортуны: %s назначил бросок %d" % [p.display_name(), raw])
		else:
			raw = _base_roll()
		if is_turn_roll:
			raw = await _post_roll_artifacts(player_idx, raw)
		var result: int = maxi(0, raw + p.dice_modifier) # минимум после модификаторов — 0

		# Проверка реактивной способности Фатиха у противника
		if opp.hero_id == "fatih" and opp.hero_uses > 0:
			var mod_note := " (с учётом %+d)" % p.dice_modifier if p.dice_modifier != 0 else ""
			var opts := [
				{"label": "Заставить перебросить (ост: %d)" % opp.hero_uses, "value": true},
				{"label": "Оставить результат %d" % result, "value": false}
			]
			var reroll: bool = false
			if is_auto_test:
				reroll = result >= 5
			else:
				var ans = await _ask_modal("Невидимые страницы (%s)" % opp.display_name(), "%s выбросил %d%s. Перебросить?" % [p.display_name(), result, mod_note], opts, false, opp_idx)
				reroll = (ans == true)

			if reroll:
				opp.hero_uses -= 1
				if await _hero_negated(opp_idx):
					print("Переброс Фатиха отменён Щитом героя, остаётся %d" % result)
				else:
					_stat("hero:fatih")
					_log_event("hero", opp_idx, "fatih")
					status_label.text = "Фатих отменяет бросок %d! Переброс..." % result
					print("Фатих заставил %s перебросить %d (ост. зарядов: %d)" % [p.display_name(), result, opp.hero_uses])
					await get_tree().create_timer(0.7).timeout
					continue

		return result
	return 1

func _execute_turn() -> void:
	var p: PlayerState = players[current_turn]
	var opp: PlayerState = players[1 - current_turn]
	is_busy = true
	turn_count += 1
	_set_main_buttons_disabled(true)

	if p.skip_turns > 0:
		p.skip_turns -= 1
		status_label.text = "%s пропустил ход (осталось: %d)" % [p.display_name(), p.skip_turns]
		print("%s пропустил ход (осталось: %d)" % [p.display_name(), p.skip_turns])
		if is_auto_test:
			await get_tree().create_timer(0.45).timeout
		if opp.guard_active:
			opp.guard_active = false
		current_turn = 1 - current_turn
		is_busy = false
		_prepare_turn_ui()
		return

	# Окно реакции соперника перед броском: Сфера безмолвия / Корона власти
	turn_cancelled = false
	await _turn_start_window(current_turn)
	if turn_cancelled:
		turn_cancelled = false
		status_label.text = "Сфера безмолвия! Ход %s отменён" % p.display_name()
		print("Сфера безмолвия: ход %s отменён" % p.display_name())
		await get_tree().create_timer(0.6).timeout
		if opp.guard_active:
			opp.guard_active = false
		p.fixed_roll = 0
		current_turn = 1 - current_turn
		is_busy = false
		_prepare_turn_ui()
		return
	
	var dice: int = await _roll_dice_for(current_turn, true)
	var target_step: int = p.step + dice

	status_label.text = "%s выбросил %d" % [p.display_name(), dice]
	print("%s бросил %d (%d -> %d)" % [p.display_name(), dice, p.step, mini(target_step, p.route.size() - 1)])

	if dice > 0:
		await _move_player_to(current_turn, target_step)
	else:
		# 0 шагов: герой стоит на месте, эффект клетки повторно не срабатывает
		status_label.text = "%s выбросил 0 и остаётся на месте" % p.display_name()
		await get_tree().create_timer(0.7).timeout

	# Снимаем эффект Чарли после завершения хода противника
	if opp.guard_active:
		opp.guard_active = false
	p.fixed_roll = 0

	if not game_over:
		current_turn = 1 - current_turn
		is_busy = false
		_prepare_turn_ui()
	else:
		is_busy = false
		_prepare_turn_ui()

func _move_player_to(player_idx: int, new_step: int, is_teleport: bool = false, chain_depth: int = 0) -> void:
	if game_over or chain_depth > MAX_CHAIN_DEPTH:
		return

	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	var old_step: int = p.step
	var max_index: int = p.route.size() - 1
	new_step = clampi(new_step, 0, max_index)

	# Портал 33 → 34 срабатывает при проходе мимо 33 или остановке на ней (только вперёд).
	# Телепорт «проходом» не считается — только если он приземляется ровно на 33.
	# Шаг на клетку 33 — это шаг, перенос на 34 бесплатный, поэтому итоговая клетка сдвигается на +1.
	var via_portal: bool = false
	if new_step > old_step and old_step < GameData.PORTAL_FROM and new_step >= GameData.PORTAL_FROM \
			and (not is_teleport or new_step == GameData.PORTAL_FROM):
		via_portal = true
		new_step = mini(new_step + 1, max_index)

	# Проверка «Сторожевого пса» Чарли: вперёд (в т.ч. телепортом) нельзя пройти через его клетку
	# или встать на неё — остановка за 1 клетку до Чарли. Откат назад не блокируется.
	# Работает только когда Чарли стоит на общем треке (32+): личные ветки героев не пересекаются.
	if opp.guard_active and opp.step >= GameData.SHARED_START and new_step > old_step \
			and old_step < opp.step and new_step >= opp.step:
		var stop_step: int = opp.step - 1
		# Перенос порталом на клетку Чарли разрешён: герой встаёт на 34 и дальше не идёт
		if via_portal and opp.step == GameData.PORTAL_TO:
			stop_step = GameData.PORTAL_TO
		new_step = stop_step
		status_label.text = "Сторожевой пёс! %s остановлен на клетке %d" % [p.display_name(), new_step]
		print("Чарли заблокировал проход %s на клетке %d" % [p.display_name(), new_step])
		if new_step != old_step:
			await get_tree().create_timer(0.4).timeout

	# Если Чарли не пустил даже на 33 (стоит на 33 или раньше), портал не пройден
	if via_portal and new_step < GameData.PORTAL_TO:
		via_portal = false

	# Движения нет (0 шагов, полная блокировка, упор в границу) — эффект клетки повторно не срабатывает
	if new_step == old_step:
		return

	if via_portal:
		# 1) дойти (или прыгнуть) до 33, 2) перенос на 34, 3) сразу выбор артефакта, 4) дошагать остаток
		_follow_move(p, GameData.PORTAL_FROM)
		if is_teleport:
			await _animate_jump(p, GameData.PORTAL_FROM)
		else:
			await _animate_walk(p, old_step, GameData.PORTAL_FROM)
		status_label.text = "Портал! %s переносится на клетку %d" % [p.display_name(), GameData.PORTAL_TO]
		print("Портал: %s (%d -> %d)" % [p.display_name(), GameData.PORTAL_FROM, GameData.PORTAL_TO])
		_stat("portal")
		await get_tree().create_timer(0.5).timeout
		_view_zone(ZONE_DUNGEON, p.route[GameData.PORTAL_TO], 1.0) # камера переезжает в Подземелье
		await _animate_jump(p, GameData.PORTAL_TO)
		p.step = GameData.PORTAL_TO
		await _grant_artifact_choice(player_idx, "Портал %d → %d — Новый артефакт (%s)" % [GameData.PORTAL_FROM, GameData.PORTAL_TO, p.display_name()])
		await _animate_walk(p, GameData.PORTAL_TO, new_step)
	elif is_teleport:
		_follow_move(p, new_step)
		await _animate_jump(p, new_step)
	else:
		_follow_move(p, new_step)
		await _animate_walk(p, old_step, new_step)

	p.step = new_step

	# Проверка победы
	if p.step >= max_index:
		game_over = true
		status_label.text = "Победил: %s!" % p.display_name()
		_show_victory(p)
		if _save_enabled():
			SaveManager.delete() # партия окончена — «Продолжить» больше не нужно
		print("ПОБЕДА: %s достиг клетки %d" % [p.display_name(), p.step])
		return

	# Срабатывание «Шага в тени» Джейн после перемещения цели
	if opp.shadow_active and p.step >= GameData.SHARED_START:
		opp.shadow_active = false
		var shadow_dest: int = maxi(0, p.step - 1)
		status_label.text = "Шаг в тени! %s переносится на клетку %d!" % [opp.display_name(), shadow_dest]
		print("Джейн переносится вслед за %s на клетку %d" % [p.display_name(), shadow_dest])
		await get_tree().create_timer(0.6).timeout
		await _move_player_to(opp_idx, shadow_dest, true, chain_depth + 1)
		if game_over:
			return

	# Проверка скелетов Скайрона
	for trap in traps:
		if trap["cell"] == p.step and trap["owner"] != player_idx:
			_remove_trap(trap)
			if trap["kind"] == "joker":
				p.skip_turns += 2
				status_label.text = "Ловушка Джокера на клетке %d! %s пропускает 2 хода" % [p.step, p.display_name()]
				print("Ловушка Джокера на %d: %s +2 пропуска" % [p.step, p.display_name()])
				await get_tree().create_timer(0.8).timeout
				break # герой остаётся на клетке: эффекты клетки и чудища ниже тоже срабатывают
			status_label.text = "Скелет на клетке %d! %s отходит на 2 назад" % [p.step, p.display_name()]
			print("Скелет-ловушка на %d отбросил %s на -2" % [p.step, p.display_name()])
			await get_tree().create_timer(0.75).timeout
			await _move_player_to(player_idx, p.step - 2, false, chain_depth + 1)
			return

	# Чудища: атака при каждой остановке на клетке логова
	var monster_id: String = GameData.monster_at(p.step)
	if not monster_id.is_empty():
		await _monster_attack(player_idx, monster_id)
		return

	await _resolve_cell_effect(player_idx, chain_depth)

# Плавная ходьба по клеткам от from_step до to_step (вперёд или назад)
func _animate_walk(p: PlayerState, from_step: int, to_step: int) -> void:
	if from_step == to_step:
		return
	var direction: int = 1 if to_step > from_step else -1
	var tween := create_tween()
	for idx in range(from_step + direction, to_step + direction, direction):
		tween.tween_property(p.sprite, "global_position", p.route[idx] + p.offset, 0.16)
	await tween.finished

# Прыжок на клетку (телепорт, портал)
func _animate_jump(p: PlayerState, to_step: int) -> void:
	var tween := create_tween()
	tween.tween_property(p.sprite, "global_position", p.route[to_step] + p.offset, 0.35) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tween.finished

# Атака чудища по остановившемуся герою. Реакции: Щит героя (отражает), Аркан пустоты (на противника).
func _monster_attack(player_idx: int, monster_id: String) -> void:
	var p: PlayerState = players[player_idx]
	var opp: PlayerState = players[1 - player_idx]
	var m: Dictionary = GameData.MONSTERS[monster_id]
	var skip: int = int(m["skip"])

	_stat("monster:" + monster_id)
	var reaction: String = await _monster_window(player_idx, monster_id)
	if reaction == "negated":
		status_label.text = "Атака чудища «%s» отражена!" % m["name"]
		await get_tree().create_timer(0.9).timeout
		return
	if reaction == "redirected":
		opp.skip_turns += skip
		status_label.text = "Аркан пустоты! «%s» нападает на %s: пропуск ходов: %d" % [m["name"], opp.display_name(), skip]
		print("Аркан пустоты: «%s» перенаправлен на %s (+%d пропуск(а))" % [m["name"], opp.display_name(), skip])
		await get_tree().create_timer(0.9).timeout
		return

	p.skip_turns += skip
	status_label.text = "Клетка %d: %s! %s пропускает ходов: %d" % [p.step, m["name"], p.display_name(), skip]
	print("Чудище «%s» (клетка %d): %s +%d пропуск(а)" % [m["name"], p.step, p.display_name(), skip])
	await get_tree().create_timer(0.9).timeout

func _get_cell_effect(p: PlayerState) -> Dictionary:
	if p.step <= 31:
		var branch := GameData.LEFT_CELLS if p.side == "left" else GameData.RIGHT_CELLS
		return branch.get(p.step, {})
	return GameData.SHARED_CELLS.get(p.step, {})

func _resolve_cell_effect(player_idx: int, chain_depth: int) -> void:
	var p: PlayerState = players[player_idx]
	var effect: Dictionary = _get_cell_effect(p)
	if effect.is_empty():
		return
	
	if effect.get("artifact", false):
		await _grant_artifact_choice(player_idx, "Клетка %d — Новый артефакт (%s)" % [p.step, p.display_name()])
	
	if effect.has("skip"):
		var amount: int = effect["skip"]
		p.skip_turns += amount
		status_label.text = "Клетка %d: %s пропускает ход (+%d)" % [p.step, p.display_name(), amount]
		print("Клетка %d: %s +%d пропуск(а)" % [p.step, p.display_name(), amount])
		await get_tree().create_timer(0.9).timeout
		return
	
	if effect.has("teleport"):
		var dest: int = effect["teleport"]
		status_label.text = "Клетка %d: %s переходит на %d!" % [p.step, p.display_name(), dest]
		print("Переход: %s (%d -> %d)" % [p.display_name(), p.step, dest])
		await get_tree().create_timer(0.75).timeout
		await _move_player_to(player_idx, dest, true, chain_depth + 1)
		return
	
	if effect.has("push_enemy"):
		var steps_back: int = effect["push_enemy"]
		var opp_idx: int = 1 - player_idx
		var opp: PlayerState = players[opp_idx]
		status_label.text = "Клетка %d: %s отходит на %d назад!" % [p.step, opp.display_name(), steps_back]
		print("Отбрасывание: %s (кл. %d) толкает %s на -%d" % [p.display_name(), p.step, opp.display_name(), steps_back])
		await get_tree().create_timer(0.8).timeout
		await _move_player_to(opp_idx, opp.step - steps_back, false, chain_depth + 1)
		return
	
	if effect.get("duel", false):
		await _run_duel(player_idx, false, chain_depth)

func _run_duel(initiator_idx: int, is_richard_duel: bool = false, chain_depth: int = 0) -> void:
	var opp_idx: int = 1 - initiator_idx
	var p_a: PlayerState = players[initiator_idx]
	var p_b: PlayerState = players[opp_idx]
	var title := "Поединок веры!" if is_richard_duel else "Между собойчик!"
	
	status_label.text = "%s Бросаем кубики..." % title
	print("=== %s (инициатор: %s) ===" % [title, p_a.display_name()])
	await get_tree().create_timer(0.7).timeout
	
	var roll_a: int = await _roll_dice_for(initiator_idx)
	var roll_b: int = await _roll_dice_for(opp_idx)
	
	while roll_a == roll_b:
		status_label.text = "%s Ничья (%d : %d)! Переброс..." % [title, roll_a, roll_b]
		print("  Ничья %d : %d — переброс" % [roll_a, roll_b])
		await get_tree().create_timer(0.75).timeout
		roll_a = await _roll_dice_for(initiator_idx)
		roll_b = await _roll_dice_for(opp_idx)
	
	var winner_idx: int = initiator_idx if roll_a > roll_b else opp_idx
	var loser_idx: int = opp_idx if roll_a > roll_b else initiator_idx
	var winner_roll: int = maxi(roll_a, roll_b)
	var loser_roll: int = mini(roll_a, roll_b)
	
	var win_move: int = 3 if is_richard_duel else winner_roll
	var lose_move: int = 3 if is_richard_duel else loser_roll
	
	var winner: PlayerState = players[winner_idx]
	var loser: PlayerState = players[loser_idx]
	
	status_label.text = "%s %s (%d) > %s (%d)" % [title, winner.display_name(), winner_roll, loser.display_name(), loser_roll]
	print("  Итог: %s (+%d) победил %s (-%d)" % [winner.display_name(), win_move, loser.display_name(), lose_move])
	await get_tree().create_timer(0.95).timeout
	
	await _move_player_to(winner_idx, winner.step + win_move, false, chain_depth + 1)
	if game_over:
		return
	
	await _move_player_to(loser_idx, loser.step - lose_move, false, chain_depth + 1)

# Расстояние между героями на общем треке (клетки 32–90). -1, если кто-то из них ещё на личной ветке:
# левая и правая ветки — разные дорожки, герои на них не пересекаются.
func _shared_distance(player_idx: int) -> int:
	var a: PlayerState = players[player_idx]
	var b: PlayerState = players[1 - player_idx]
	if a.step < GameData.SHARED_START or b.step < GameData.SHARED_START:
		return -1
	return absi(a.step - b.step)

# Выдать артефакт в руку (с зарядами, если они у артефакта есть)
func _give_artifact(player_idx: int, aid: String) -> void:
	var p: PlayerState = players[player_idx]
	p.artifacts.append(aid)
	_log_event("got", player_idx, aid)
	if GameData.ARTIFACTS[aid].has("charges"):
		p.artifact_charges[aid] = int(GameData.ARTIFACTS[aid]["charges"])

func _artifact_title(player_idx: int, aid: String) -> String:
	var aname: String = GameData.ARTIFACTS[aid]["name"]
	var p: PlayerState = players[player_idx]
	if p.artifact_charges.has(aid):
		return "%s (заряды: %d)" % [aname, p.artifact_charges[aid]]
	return aname

# Почему артефакт сейчас нельзя сыграть ("" — можно). reactive = играется как реакция в чужой ход.
func _artifact_block_reason(player_idx: int, aid: String, reactive: bool = false) -> String:
	var p: PlayerState = players[player_idx]
	var opp: PlayerState = players[1 - player_idx]
	if not (aid in p.artifacts):
		return " [нет в руке]"
	var uses: Array = GameData.ARTIFACTS[aid]["use"]
	if not reactive:
		if not ("turn" in uses):
			return " [применяется после броска]" if "after_roll" in uses else " [только как реакция]"
		if player_idx != current_turn:
			return " [только в свой ход]"
		if p.skip_turns > 0:
			return " [ход пропускается]"
	match aid:
		"dream_scepter":
			var d := _shared_distance(player_idx)
			if d < 0 or d > 1:
				return " [нужна дистанция <= 1 на общем треке]"
		"chief_talisman":
			if GameData.monster_near(opp.step).is_empty():
				return " [противник не рядом с логовом]"
		"hero_shield":
			if p.shield_active:
				return " [защита уже включена]"
	return ""

# Ловушка на клетке маршрута противника. kind: "skeleton" (Скайрон) или "joker" (Ловушка Джокера).
func _spawn_trap(cell_idx: int, owner_idx: int, kind: String) -> void:
	var opp: PlayerState = players[1 - owner_idx]
	var marker := Node2D.new()
	marker.global_position = opp.route[cell_idx]
	marker.z_index = 1

	# значок поверх клетки: красный — скелет Скайрона, фиолетовый — Ловушка Джокера
	var color: Color = Color(0.85, 0.12, 0.12) if kind == "skeleton" else Color(0.55, 0.2, 0.85)
	var badge := Polygon2D.new()
	badge.polygon = _circle_points(15.0)
	badge.color = color
	marker.add_child(badge)
	var ring := Line2D.new()
	ring.points = _circle_points(15.0)
	ring.closed = true
	ring.width = 3.0
	ring.default_color = Color.WHITE
	marker.add_child(ring)

	var lbl := Label.new()
	lbl.text = "СК" if kind == "skeleton" else "ДЖ"
	lbl.size = Vector2(30, 30)
	lbl.position = Vector2(-15, -15)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	marker.add_child(lbl)

	skeleton_markers_root.add_child(marker)
	traps.append({"cell": cell_idx, "owner": owner_idx, "kind": kind, "node": marker})

func _circle_points(radius: float, count: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in count:
		var a: float = TAU * float(i) / float(count)
		pts.append(Vector2(cos(a), sin(a)) * radius)
	return pts

# Заметный кубок на клетке 90 (Финиш)
func _build_finish_marker() -> void:
	finish_marker = Node2D.new()
	finish_marker.name = "FinishMarker"
	finish_marker.z_index = 1
	finish_marker.global_position = path_shared_node.get_child(path_shared_node.get_child_count() - 1).global_position
	var gold := Color(1.0, 0.82, 0.15)
	var dark := Color(0.45, 0.3, 0.0)
	var disc := Polygon2D.new()
	disc.polygon = _circle_points(27.0, 32)
	disc.color = Color(1, 1, 1, 0.85)
	finish_marker.add_child(disc)
	var ring := Line2D.new()
	ring.points = _circle_points(27.0, 32)
	ring.closed = true
	ring.width = 4.0
	ring.default_color = dark
	finish_marker.add_child(ring)
	# чаша, ножка и основание кубка
	for shape in [
		[PackedVector2Array([Vector2(-13, -15), Vector2(13, -15), Vector2(10, 1), Vector2(4, 7), Vector2(-4, 7), Vector2(-10, 1)]), gold],
		[PackedVector2Array([Vector2(-3, 7), Vector2(3, 7), Vector2(3, 13), Vector2(-3, 13)]), gold],
		[PackedVector2Array([Vector2(-10, 13), Vector2(10, 13), Vector2(10, 18), Vector2(-10, 18)]), dark],
	]:
		var poly := Polygon2D.new()
		poly.polygon = shape[0]
		poly.color = shape[1]
		finish_marker.add_child(poly)
		var edge := Line2D.new()
		edge.points = shape[0]
		edge.closed = true
		edge.width = 2.0
		edge.default_color = dark
		finish_marker.add_child(edge)
	for side in [-1.0, 1.0]: # ручки
		var handle := Line2D.new()
		handle.points = PackedVector2Array([Vector2(13 * side, -12), Vector2(20 * side, -10), Vector2(18 * side, -2), Vector2(10 * side, 0)])
		handle.width = 3.0
		handle.default_color = dark
		finish_marker.add_child(handle)
	var lbl := Label.new()
	lbl.text = "ФИНИШ"
	lbl.position = Vector2(-60, 28)
	lbl.size = Vector2(120, 30)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", Color(1, 0.9, 0.3))
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 8)
	finish_marker.add_child(lbl)
	add_child(finish_marker)
	move_child(finish_marker, $Players.get_index()) # под фишками героев
	if not _fast_mode():
		var tw := finish_marker.create_tween().set_loops()
		tw.tween_property(finish_marker, "scale", Vector2(1.12, 1.12), 0.8).set_trans(Tween.TRANS_SINE)
		tw.tween_property(finish_marker, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)

# Один бросок d6 (в тестах значения можно подменить через test_rolls)
func _base_roll() -> int:
	if not test_rolls.is_empty():
		return test_rolls.pop_front()
	return randi_range(1, 6)

# Артефакты «сразу после своего броска»: Книга заклинаний (переброс) и Амулет «Двойной дракон» (×2).
# Возвращает значение кубика (до модификаторов) после всех решений игрока.
func _post_roll_artifacts(player_idx: int, raw: int) -> int:
	var p: PlayerState = players[player_idx]
	while true:
		var opts: Array = []
		var charges: int = int(p.artifact_charges.get("spellbook", 0))
		if "spellbook" in p.artifacts and charges > 0:
			opts.append({"label": "Книга заклинаний: перебросить (заряды: %d)" % charges, "value": "spellbook"})
		if "double_dragon" in p.artifacts:
			opts.append({"label": "Амулет «Двойной дракон»: удвоить (%d → %d)" % [raw, raw * 2], "value": "double_dragon"})
		if opts.is_empty():
			break
		opts.append({"label": "Оставить %d" % raw, "value": "__keep__"})

		var ans = await _ask_modal("Бросок: %s" % p.display_name(), "Выпало %d. Применить артефакт?" % raw, opts, false, player_idx)
		if ans == "spellbook":
			_stat("artifact:spellbook")
			_log_event("used", player_idx, "spellbook")
			p.artifact_charges["spellbook"] = charges - 1
			if p.artifact_charges["spellbook"] <= 0:
				p.artifacts.erase("spellbook")
				p.artifact_charges.erase("spellbook")
			var old_raw := raw
			raw = _base_roll()
			status_label.text = "Книга заклинаний: бросок %d → %d" % [old_raw, raw]
			print("Книга заклинаний: %s перебросил %d -> %d" % [p.display_name(), old_raw, raw])
			await get_tree().create_timer(0.6).timeout
		elif ans == "double_dragon":
			_stat("artifact:double_dragon")
			_log_event("used", player_idx, "double_dragon")
			p.artifacts.erase("double_dragon")
			raw *= 2
			status_label.text = "Двойной дракон: бросок удвоен до %d" % raw
			print("Двойной дракон: %s удвоил бросок до %d" % [p.display_name(), raw])
			await get_tree().create_timer(0.6).timeout
		else:
			break
	return raw

# Убрать артефакт из руки (сыгран в ответ на событие)
func _consume_artifact(player_idx: int, aid: String) -> void:
	var p: PlayerState = players[player_idx]
	p.artifacts.erase(aid)
	p.artifact_charges.erase(aid)
	print("Применён артефакт: %s -> «%s»" % [p.display_name(), GameData.ARTIFACTS[aid]["name"]])
	_stat("artifact:" + aid)
	_log_event("used", player_idx, aid)

# Реакция на розыгрыш артефакта игроком actor_idx. Соперник может отменить действие
# «Жезлом чёрного короля» (любой артефакт) или «Щитом героя» (только направленный на него).
# Возвращает true, если действие артефакта отменено.
func _artifact_negated(actor_idx: int, aid: String) -> bool:
	var victim_idx: int = 1 - actor_idx
	var victim: PlayerState = players[victim_idx]
	var aname: String = GameData.ARTIFACTS[aid]["name"]
	var directed: bool = GameData.ARTIFACTS[aid].get("targets", false)

	# Щит, включённый заранее, срабатывает сам, без окна
	if directed and victim.shield_active:
		victim.shield_active = false
		status_label.text = "Щит героя отражает «%s»!" % aname
		print("Щит героя (%s) отразил артефакт «%s»" % [victim.display_name(), aname])
		await get_tree().create_timer(0.8).timeout
		return true

	var opts: Array = []
	if "black_king_rod" in victim.artifacts:
		opts.append({"label": "Жезл чёрного короля: отменить «%s»" % aname, "value": "black_king_rod"})
	if directed and "hero_shield" in victim.artifacts:
		opts.append({"label": "Щит героя: отразить «%s»" % aname, "value": "hero_shield"})
	if opts.is_empty():
		return false
	opts.append({"label": "Пропустить", "value": "__pass__"})

	var ans = await _ask_modal("Реакция: %s" % victim.display_name(),
		"%s разыгрывает «%s». Ответить?" % [players[actor_idx].display_name(), aname], opts, false, victim_idx)
	if ans == "black_king_rod" or ans == "hero_shield":
		_consume_artifact(victim_idx, ans)
		status_label.text = "%s: «%s» отменён!" % [GameData.ARTIFACTS[ans]["name"], aname]
		await get_tree().create_timer(0.8).timeout
		return true
	return false

# Реакция на способность героя hero_owner_idx, направленную на соперника: «Щит героя» отменяет её.
func _hero_negated(hero_owner_idx: int) -> bool:
	var victim_idx: int = 1 - hero_owner_idx
	var victim: PlayerState = players[victim_idx]
	var ability: String = GameData.HEROES[players[hero_owner_idx].hero_id]["ability"]

	if victim.shield_active:
		victim.shield_active = false
		status_label.text = "Щит героя отражает «%s»!" % ability
		print("Щит героя (%s) отразил способность «%s»" % [victim.display_name(), ability])
		await get_tree().create_timer(0.8).timeout
		return true
	if not ("hero_shield" in victim.artifacts):
		return false

	var opts: Array = [
		{"label": "Щит героя: отразить «%s»" % ability, "value": "hero_shield"},
		{"label": "Пропустить", "value": "__pass__"},
	]
	var ans = await _ask_modal("Реакция: %s" % victim.display_name(),
		"%s применяет «%s». Ответить?" % [players[hero_owner_idx].display_name(), ability], opts, false, victim_idx)
	if ans == "hero_shield":
		_consume_artifact(victim_idx, "hero_shield")
		status_label.text = "Щит героя отражает «%s»!" % ability
		await get_tree().create_timer(0.8).timeout
		return true
	return false

# Реакция на атаку чудища по игроку victim_idx. Возвращает "negated" (Щит героя),
# "redirected" (Аркан пустоты) или "" (реакции нет).
func _monster_window(victim_idx: int, monster_id: String) -> String:
	var victim: PlayerState = players[victim_idx]
	var m: Dictionary = GameData.MONSTERS[monster_id]

	if victim.shield_active:
		victim.shield_active = false
		print("Щит героя (%s) отразил атаку чудища «%s»" % [victim.display_name(), m["name"]])
		return "negated"

	var opts: Array = []
	if "hero_shield" in victim.artifacts:
		opts.append({"label": "Щит героя: отразить атаку", "value": "hero_shield"})
	if "void_lasso" in victim.artifacts:
		opts.append({"label": "Аркан пустоты: направить атаку на противника", "value": "void_lasso"})
	if opts.is_empty():
		return ""
	opts.append({"label": "Пропустить", "value": "__pass__"})

	var ans = await _ask_modal("Реакция: %s" % victim.display_name(),
		"Чудище «%s» нападает (пропуск ходов: %d). Ответить?" % [m["name"], m["skip"]], opts, false, victim_idx)
	if ans == "hero_shield":
		_consume_artifact(victim_idx, "hero_shield")
		return "negated"
	if ans == "void_lasso":
		_consume_artifact(victim_idx, "void_lasso")
		return "redirected"
	return ""

# Окно реакции перед броском игрока roller_idx: соперник может сыграть «Сферу безмолвия»
# (отменить ход) или «Корону власти» (пропуск 2 ходов). Реакций можно сыграть несколько подряд.
func _turn_start_window(roller_idx: int) -> void:
	var responder_idx: int = 1 - roller_idx
	var responder: PlayerState = players[responder_idx]
	for _i in range(4):
		var opts: Array = []
		for aid in responder.artifacts:
			var a: Dictionary = GameData.ARTIFACTS[aid]
			if a.get("react_on", "") == "opp_turn" and _artifact_block_reason(responder_idx, aid, true).is_empty():
				opts.append({"label": "%s\n%s" % [a["name"], a["desc"]], "value": aid, "card": _artifact_card(a, a["name"])})
		if opts.is_empty():
			return
		opts.append({"label": "Пропустить", "value": "__pass__"})

		var ans = await _ask_modal("Реакция: %s" % responder.display_name(),
			"%s собирается бросить кубик. Ответить?" % players[roller_idx].display_name(), opts, false, responder_idx)
		if ans is String and GameData.ARTIFACTS.has(ans):
			await _use_artifact(responder_idx, ans, true)
			if turn_cancelled or game_over:
				return
		else:
			return

# Счётчик событий для автотеста (см. tests/autorun.gd)
func _log_event(kind: String, player_idx: int, id: String) -> void:
	event_log.append({"kind": kind, "player": player_idx, "id": id})

func _stat(key: String) -> void:
	play_stats[key] = int(play_stats.get(key, 0)) + 1

# --- КАМЕРА ---
# В автотесте и в headless (tests/) все анимации камеры и паузы вступления пропускаются
func _fast_mode() -> bool:
	return not force_cinematic and (is_auto_test or DisplayServer.get_name() == "headless")

func _zone_of(step: int) -> String:
	return ZONE_MOUNTAIN if step <= GameData.PORTAL_FROM else ZONE_DUNGEON

func _zone_title(step: int) -> String:
	return "Гора" if step <= GameData.PORTAL_FROM else "Подземелье"

func _zone_rect(zone: String) -> Rect2:
	if zone == ZONE_MOUNTAIN:
		return Rect2(0, 0, WORLD_W, MOUNTAIN_H)
	if zone == ZONE_DUNGEON:
		return Rect2(0, MOUNTAIN_H, WORLD_W, DUNGEON_H)
	return Rect2(0, 0, WORLD_W, MOUNTAIN_H + DUNGEON_H)

# Масштаб, при котором весь стол помещается в окно
func _fit_zoom() -> float:
	var vs: Vector2 = Vector2(board_viewport.size) if board_viewport != null else get_viewport_rect().size
	var all_rect: Rect2 = _zone_rect(ZONE_ALL)
	return minf(vs.x / all_rect.size.x, vs.y / all_rect.size.y)

# Центр камеры: следуем за точкой, но не выходим за границы зоны
func _clamped_center(target: Vector2, rect: Rect2, zoom: float) -> Vector2:
	var half: Vector2 = Vector2(board_viewport.size) / zoom / 2.0
	var c := Vector2.ZERO
	c.x = rect.get_center().x if rect.size.x <= half.x * 2.0 else clampf(target.x, rect.position.x + half.x, rect.end.x - half.x)
	c.y = rect.get_center().y if rect.size.y <= half.y * 2.0 else clampf(target.y, rect.position.y + half.y, rect.end.y - half.y)
	# зона ниже окна: не показывать пустоту за краем поля
	var world: Rect2 = _zone_rect(ZONE_ALL)
	if world.size.y > half.y * 2.0:
		c.y = clampf(c.y, half.y, world.size.y - half.y)
	return c

func _camera_to(pos: Vector2, zoom: float, duration: float = 0.9) -> void:
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	if duration <= 0.0 or _fast_mode():
		camera.position = pos
		camera.zoom = Vector2(zoom, zoom)
		return
	_cam_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(camera, "position", pos, duration)
	_cam_tween.tween_property(camera, "zoom", Vector2(zoom, zoom), duration)

# Показать зону поля. Точка фокуса по умолчанию — активный игрок, если он в этой зоне.
func _view_zone(zone: String, focus: Vector2 = Vector2.INF, duration: float = 0.8) -> void:
	if players.is_empty():
		return
	view_mode = zone
	_update_view_buttons()
	if zone == ZONE_ALL:
		_camera_to(_zone_rect(ZONE_ALL).get_center(), _fit_zoom(), duration)
		return
	if focus == Vector2.INF:
		focus = _zone_rect(zone).get_center()
		for idx in [current_turn, 1 - current_turn]:
			var q: PlayerState = players[idx]
			if _zone_of(q.step) == zone:
				focus = q.route[q.step]
				break
	var zoom: float = _fit_zoom() * ZONE_ZOOM
	_camera_to(_clamped_center(focus, _zone_rect(zone), zoom), zoom, duration)

# Камера едет за ходящим героем, если игрок не выбрал «Весь стол»
func _follow_move(p: PlayerState, to_step: int) -> void:
	if view_mode == ZONE_ALL or view_mode == ZONE_FREE or not _follow_enabled():
		return
	_view_zone(_zone_of(to_step), p.route[to_step], 0.5)

func _update_view_buttons() -> void:
	for zone in view_buttons.keys():
		view_buttons[zone].button_pressed = (zone == view_mode)

# Меню обзора открывается кнопкой карты; в окне выбора клетки видно всегда (наверху), в текстовых окнах скрыто
func _refresh_view_ui() -> void:
	if is_modal_open:
		_view_menu_open = false
	var picking: bool = is_modal_open and modal_picks_cells
	view_menu.visible = picking or _view_menu_open
	view_menu.position = Vector2(20, 60.0 if picking else get_viewport_rect().size.y - 300.0)

func _on_view_button_pressed(zone: String) -> void:
	if is_modal_open and not modal_picks_cells:
		return
	_view_zone(zone)
	_peek_modal()
	if not is_modal_open:
		_view_menu_open = false
		_refresh_view_ui()

func _cycle_view() -> void:
	if is_modal_open and not modal_picks_cells:
		return
	var order: Array = [ZONE_ALL, ZONE_MOUNTAIN, ZONE_DUNGEON]
	_view_zone(order[(order.find(view_mode) + 1) % order.size()])
	_peek_modal()

# Свободное перетаскивание камеры мышкой/пальцем в пределах поля
func _on_map_input(event: InputEvent) -> void:
	if _intro_active or camera == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_pos = event.position
			_press_moved = false
		elif not _press_moved and event.position.distance_to(_press_pos) < 14.0:
			_try_cell_tap(event.position)
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if event.position.distance_to(_press_pos) >= 14.0:
			_press_moved = true
		if _cam_tween != null and _cam_tween.is_valid():
			_cam_tween.kill()
		var z: float = camera.zoom.x
		camera.position = _clamped_center(camera.position - event.relative / z, _zone_rect(ZONE_ALL), z)
		if view_mode != ZONE_FREE:
			view_mode = ZONE_FREE
			_update_view_buttons()

# Во время выбора в модальном окне обзор прячет окно, пока игрок не вернётся к выбору
func _peek_modal() -> void:
	if is_modal_open and modal_overlay.visible:
		modal_overlay.visible = false
		peek_back_button.visible = true

func _on_peek_back_pressed() -> void:
	if is_modal_open:
		modal_overlay.visible = true
	peek_back_button.visible = false

func _input(event: InputEvent) -> void:
	if _intro_active:
		var skip: bool = (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventKey and event.pressed and event.keycode == KEY_SPACE)
		if skip:
			_intro_done.emit()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		_cycle_view()
		get_viewport().set_input_as_handled()

# --- HUD: карточки игроков, кнопки обзора, вступление ---
func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 5
	add_child(hud_layer)
	
	var cards_row := HBoxContainer.new()
	cards_row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	cards_row.offset_left = 20
	cards_row.offset_top = 20
	cards_row.offset_right = -112 # справа кнопки масштаба
	cards_row.add_theme_constant_override("separation", 10)
	cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.get_board_overlay().add_child(cards_row)
	for i in 2:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(0, 104)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", _player_card_style(i, false))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		panel.add_child(vb)
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 26)
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vb.add_child(lbl)
		var chips := HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", 6)
		chips.add_theme_constant_override("v_separation", 4)
		vb.add_child(chips)
		cards_row.add_child(panel)
		player_card_panels.append(panel)
		player_cards.append(lbl)
		player_chip_boxes.append(chips)
	
	var titles := {ZONE_MOUNTAIN: "Гора", ZONE_DUNGEON: "Подземелье", ZONE_ALL: "Весь стол"}
	view_menu = HBoxContainer.new()
	view_menu.size = Vector2(1040, 84)
	view_menu.add_theme_constant_override("separation", 10)
	hud_layer.add_child(view_menu)
	for zone in [ZONE_MOUNTAIN, ZONE_DUNGEON, ZONE_ALL]:
		var b := Button.new()
		b.text = titles[zone]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE # Tab не должен переключать фокус кнопок
		b.custom_minimum_size = Vector2(0, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.style_button(b, "view", 30)
		b.pressed.connect(_on_view_button_pressed.bind(zone))
		view_menu.add_child(b)
		view_buttons[zone] = b
	_update_view_buttons()
	_refresh_view_ui()
	_build_finish_marker()
	
	peek_back_button = Button.new()
	peek_back_button.text = "Вернуться к выбору"
	peek_back_button.position = Vector2(240, 230)
	peek_back_button.size = Vector2(600, 90)
	UITheme.style_button(peek_back_button, "gold", 30)
	peek_back_button.visible = false
	peek_back_button.pressed.connect(_on_peek_back_pressed)
	hud_layer.add_child(peek_back_button)
	
	intro_overlay = ColorRect.new()
	intro_overlay.color = Color(UITheme.SLATE, 0.6)
	intro_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_overlay.visible = false
	hud_layer.add_child(intro_overlay)
	var row := HBoxContainer.new()
	row.position = Vector2(20, 230)
	row.size = Vector2(1040, 600)
	row.add_theme_constant_override("separation", 12)
	intro_overlay.add_child(row)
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
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 27)
		lbl.add_theme_color_override("font_color", UITheme.INK)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_child(lbl)
		row.add_child(panel)
		intro_cards.append(lbl)
	var hint := Label.new()
	hint.text = "Клик или Space — пропустить"
	hint.position = Vector2(0, 860)
	hint.size = Vector2(1080, 50)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 28)
	hint.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	intro_overlay.add_child(hint)

func _token_color(p: PlayerState) -> Color:
	return UITheme.P1_COLOR if p.base_name.begins_with("Синий") else UITheme.P2_COLOR

# Карточка игрока вверху: цветная полоса слева, золотая рамка у активного
func _player_card_style(i: int, active: bool) -> StyleBoxFlat:
	var col: Color = UITheme.P1_COLOR if i == 0 else UITheme.P2_COLOR
	if players.size() == 2:
		col = _token_color(players[i])
	var st := UITheme.box(Color(UITheme.SLATE, 0.92), UITheme.GOLD if active else col.darkened(0.2), 3 if active else 2, 12, Vector4(18, 6, 12, 6))
	st.border_width_left = 12
	if active:
		st.shadow_color = Color(UITheme.GOLD, 0.45)
		st.shadow_size = 10
	return st

func _build_victory_overlay() -> void:
	victory_overlay = ColorRect.new()
	victory_overlay.color = Color(UITheme.SLATE_DARK, 0.78)
	victory_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	victory_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	victory_overlay.visible = false
	hud_layer.add_child(victory_overlay)
	var panel := PanelContainer.new()
	panel.position = Vector2(90, 560)
	panel.size = Vector2(900, 640)
	panel.add_theme_stylebox_override("panel", UITheme.window_style())
	victory_overlay.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vb)
	var crown := UITheme.make_label("ПОБЕДА", 84, UITheme.GOLD_LIGHT, false)
	crown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(crown)
	victory_title = UITheme.make_label("", 44, UITheme.PARCHMENT)
	victory_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(victory_title)
	victory_desc = UITheme.make_label("", 28, UITheme.PARCHMENT_DARK)
	victory_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(victory_desc)
	var again := Button.new()
	again.text = "Новая партия"
	again.custom_minimum_size = Vector2(0, 120)
	UITheme.style_button(again, "gold", 44)
	again.pressed.connect(_on_victory_again_pressed)
	vb.add_child(again)
	var view := Button.new()
	view.text = "Посмотреть поле"
	view.custom_minimum_size = Vector2(0, 90)
	UITheme.style_button(view, "stone", 30)
	view.pressed.connect(func(): victory_overlay.visible = false)
	vb.add_child(view)

func _show_victory(p: PlayerState) -> void:
	if _fast_mode():
		return
	victory_title.text = p.display_name()
	victory_desc.text = "Достиг клетки %d и выиграл партию" % p.step
	victory_overlay.visible = true

func _on_victory_again_pressed() -> void:
	victory_overlay.visible = false
	if game_over and not is_busy and not is_modal_open:
		await start_new_game(false)

func _process(_delta: float) -> void:
	if pause_button != null:
		pause_button.disabled = is_busy or is_modal_open or is_auto_test or game_over or (players.size() == 2 and players[current_turn].is_ai)
	if players.size() < 2 or player_cards.size() < 2:
		return
	for i in 2:
		var p: PlayerState = players[i]
		var txt: String = p.display_name()
		if player_cards[i].text != txt:
			player_cards[i].text = txt
		player_cards[i].add_theme_color_override("font_color", _token_color(p))
		var active: bool = i == current_turn and not game_over
		var sig: String = "%d|%d|%d|%d|%d|%d|%s|%s" % [p.step, p.hero_uses, p.dice_modifier, p.skip_turns, 1 if p.shield_active else 0, 1 if p.is_ai else 0, p.hero_id, p.base_name]
		if sig != _card_sig[i]:
			_card_sig[i] = sig
			_rebuild_chips(i, p)
		var st_key: int = (1 if active else 0) + (2 if p.base_name.begins_with("Синий") else 0)
		if _card_active[i] != st_key:
			_card_active[i] = st_key
			player_card_panels[i].add_theme_stylebox_override("panel", _player_card_style(i, active))
		player_card_panels[i].modulate = Color.WHITE if active else Color(1, 1, 1, 0.7)

# Плашки статуса: зона и клетка, заряды силы, модификатор кубика, пропуски хода, щит
func _rebuild_chips(i: int, p: PlayerState) -> void:
	var box: HFlowContainer = player_chip_boxes[i]
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	if p.is_ai:
		box.add_child(UITheme.make_chip("ИИ", UITheme.TAGS["passive"][1], 20))
	box.add_child(UITheme.make_chip("%s · кл. %d" % [_zone_title(p.step), p.step], UITheme.SLATE_LIGHT, 20, UITheme.PARCHMENT))
	if not p.hero_id.is_empty():
		box.add_child(UITheme.make_chip("Сила: %d" % p.hero_uses, UITheme.GOLD_DARK if p.hero_uses > 0 else Color("#4A4636"), 20))
	if p.dice_modifier != 0:
		box.add_child(UITheme.make_chip("Куб %+d" % p.dice_modifier, Color("#3F7D4E") if p.dice_modifier > 0 else Color("#8A3B3B"), 20))
	if p.skip_turns > 0:
		box.add_child(UITheme.make_chip("Пропуск ×%d" % p.skip_turns, Color("#8A3B3B"), 20))
	if p.shield_active:
		box.add_child(UITheme.make_chip("Щит", Color("#3C6EA5"), 20))

# Вступление: крупный план старта + VS-оверлей, затем общий план и наезд на Гору
func _play_intro() -> void:
	var start_pos: Vector2 = players[0].route[0]
	view_mode = ZONE_ALL
	_update_view_buttons()
	if _fast_mode():
		_view_zone(ZONE_MOUNTAIN)
		return
	_camera_to(start_pos, _fit_zoom() * START_ZOOM, 0.0)
	for i in 2:
		var p: PlayerState = players[i]
		var h: Dictionary = GameData.HEROES[p.hero_id]
		var art: String = "—"
		if not p.artifacts.is_empty():
			art = GameData.ARTIFACTS[p.artifacts[0]]["name"]
		intro_cards[i].text = "%s\n\n%s\n«%s»\n%s\n\nСтартовый артефакт:\n%s" % [p.base_name, h["name"], h["ability"], h["desc"], art]
		intro_cards[i].add_theme_color_override("font_color", _token_color(p))
	intro_overlay.visible = true
	_intro_active = true
	_intro_id += 1
	var my_id: int = _intro_id
	get_tree().create_timer(INTRO_SECONDS).timeout.connect(func(): if _intro_active and _intro_id == my_id: _intro_done.emit())
	await _intro_done
	_intro_active = false
	intro_overlay.visible = false
	_view_zone(ZONE_ALL, Vector2.INF, 1.0)
	await get_tree().create_timer(1.1).timeout
	_view_zone(ZONE_MOUNTAIN, Vector2.INF, 1.0)
	await get_tree().create_timer(1.0).timeout

# --- АВТОСОХРАНЕНИЕ И ВОССТАНОВЛЕНИЕ ПАРТИИ ---
# Файл user://autosave.json: см. scripts/save_manager.gd. В headless и в автотесте запись отключена.
func _save_enabled() -> bool:
	return SaveManager.enabled() and not is_auto_test

func _autosave() -> void:
	if not _save_enabled() or not _game_started or game_over or players.size() < 2:
		return
	SaveManager.write(_serialize_state())

func _serialize_state() -> Dictionary:
	var plist: Array = []
	for p in players:
		plist.append({
			"hero_id": p.hero_id,
			"base_name": p.base_name,
			"side": p.side,
			"color": "blue" if p.base_name.begins_with("Синий") else "red",
			"step": p.step,
			"skips": p.skip_turns,
			"dice_mod": p.dice_modifier,
			"hero_charges": p.hero_uses,
			"artifacts": p.artifacts.duplicate(),
			"artifact_charges": p.artifact_charges.duplicate(),
			"guard_active": p.guard_active,
			"shadow_active": p.shadow_active,
			"shield_active": p.shield_active,
			"fixed_roll": p.fixed_roll,
			"is_ai": p.is_ai,
		})
	var tlist: Array = []
	for t in traps:
		tlist.append({"step": t["cell"], "type": t["kind"], "owner_idx": t["owner"]})
	return {
		"save_version": SaveManager.SAVE_VERSION,
		"mode": game_mode,
		"turn_count": turn_count,
		"current_player_idx": current_turn,
		"players": plist,
		"available_artifacts": available_artifacts.duplicate(),
		"traps": tlist,
		"event_log": event_log.duplicate(true),
	}

# Восстановить состояние из словаря (уже проверенного SaveManager.validate). Числа из JSON — float, приводим к int.
func _restore_state(d: Dictionary) -> void:
	game_over = false
	victory_overlay.visible = false
	game_mode = str(d.get("mode", "hotseat"))
	_clear_traps()
	var left_route: Array[Vector2] = _build_route(path_p1_node)
	var right_route: Array[Vector2] = _build_route(path_p2_node)
	players = []
	for pd in d["players"]:
		var base: String = str(pd.get("base_name", "Синий Л"))
		var sprite: Sprite2D = _sprite_for_color(base)
		var left: bool = str(pd["side"]) == "left"
		var p := PlayerState.new(base, str(pd["side"]), sprite, left_route if left else right_route, Vector2(-14, 0) if left else Vector2(14, 0))
		p.hero_id = str(pd["hero_id"])
		p.hero_uses = int(pd.get("hero_charges", 0))
		for aid in pd["artifacts"]:
			p.artifacts.append(str(aid))
		for aid in pd.get("artifact_charges", {}).keys():
			p.artifact_charges[str(aid)] = int(pd["artifact_charges"][aid])
		p.dice_modifier = int(pd.get("dice_mod", 0))
		p.step = int(pd["step"])
		p.skip_turns = int(pd.get("skips", 0))
		p.guard_active = bool(pd.get("guard_active", false))
		p.shadow_active = bool(pd.get("shadow_active", false))
		p.shield_active = bool(pd.get("shield_active", false))
		p.fixed_roll = int(pd.get("fixed_roll", 0))
		p.is_ai = bool(pd.get("is_ai", false))
		p.sprite.global_position = p.route[p.step] + p.offset
		players.append(p)
	available_artifacts.clear()
	for aid in d["available_artifacts"]:
		available_artifacts.append(str(aid))
	for t in d["traps"]:
		_spawn_trap(int(t["step"]), int(t["owner_idx"]), str(t["type"]))
	turn_count = int(d["turn_count"])
	current_turn = int(d["current_player_idx"])
	event_log.clear()
	for e in d.get("event_log", []):
		event_log.append({"kind": str(e.get("kind", "")), "player": int(e.get("player", 0)), "id": str(e.get("id", ""))})
	_card_sig = ["", ""]
	_card_active = [-1, -1]

# Продолжить партию из сохранения: без драфта и вступления
func _continue_game(d: Dictionary) -> void:
	is_busy = true
	_restore_state(d)
	print("=== ПАРТИЯ ВОССТАНОВЛЕНА (ход %d) ===" % turn_count)
	view_mode = ZONE_ALL
	_view_zone(_zone_of(players[current_turn].step), Vector2.INF, 0.0)
	_game_started = true
	is_busy = false
	_prepare_turn_ui()

# --- ХОД ИИ (режим «Против ИИ») ---
# Бот ходит как игрок: сила героя, артефакты, бросок. Каждое действие объявляется в статусе и
# предваряется паузой 0.6–0.9 с, чтобы человек успевал следить. Решения принимает BotAI.
func _ai_take_turn() -> void:
	if _ai_turn_running or game_over or is_auto_test or players.size() < 2:
		return
	var idx: int = current_turn
	var p: PlayerState = players[idx]
	if not p.is_ai or is_busy or is_modal_open:
		return
	_ai_turn_running = true
	is_busy = true
	_set_main_buttons_disabled(true)
	if p.skip_turns == 0:
		if BotAI.should_use_hero(self, idx):
			status_label.text = "ИИ применяет силу: %s" % GameData.HEROES[p.hero_id]["ability"]
			await _ai_pause()
			await _activate_hero_power(idx)
		if not game_over:
			for aid in BotAI.artifacts_to_play(self, idx):
				if game_over:
					break
				if not (aid in p.artifacts) or not _artifact_block_reason(idx, aid).is_empty():
					continue
				status_label.text = "ИИ разыгрывает: %s" % GameData.ARTIFACTS[aid]["name"]
				await _ai_pause()
				await _use_artifact(idx, aid)
	if game_over:
		_ai_turn_running = false
		is_busy = false
		_prepare_turn_ui()
		return
	status_label.text = "ИИ пропускает ход" if p.skip_turns > 0 else "ИИ бросает кубик..."
	await _ai_pause()
	_ai_turn_running = false
	await _execute_turn()

# --- МЕНЮ ПАУЗЫ ---
func _on_pause_pressed() -> void:
	if is_busy or is_modal_open or game_over or is_auto_test or players[current_turn].is_ai:
		return
	while true:
		var opts: Array = [
			{"label": "Продолжить", "value": "resume", "gold": true},
			{"label": "Как играть", "value": "rules"},
			{"label": "Герои и артефакты", "value": "encyclopedia"},
			{"label": "Настройки", "value": "settings"},
			{"label": "Начать заново", "value": "restart"},
			{"label": "В главное меню", "value": "menu"},
		]
		var choice: Variant = await _ask_modal("Пауза", "Ход %d" % (turn_count + 1), opts)
		match choice:
			"rules":
				await _show_overlay(RulesGuide.new())
				continue
			"encyclopedia":
				await _show_overlay(Encyclopedia.new())
				continue
			"settings":
				var sp := SettingsPanel.new()
				sp.in_game = true
				await _show_overlay(sp)
				continue
			"restart":
				if await _confirm_in_game("Начать заново?", "Текущая партия и её сохранение будут сброшены.", "Начать заново"):
					if _save_enabled():
						SaveManager.delete()
					await start_new_game(false)
					return
				continue
			"menu":
				if _save_enabled():
					_autosave()
				var sess: Node = _session()
				if sess != null:
					sess.go_to_menu()
				else:
					get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
				return
		break # «Продолжить» или закрытие окна
	_prepare_turn_ui()

# Показать оверлей (памятка, энциклопедия, настройки) и дождаться его закрытия
func _show_overlay(ov: Control) -> void:
	is_modal_open = true
	overlay_layer.add_child(ov)
	await ov.closed
	ov.queue_free()
	is_modal_open = false

func _confirm_in_game(title: String, text: String, yes_text: String) -> bool:
	is_modal_open = true
	var ok: bool = await UITheme.confirm(overlay_layer, title, text, yes_text, "Отмена")
	is_modal_open = false
	return ok

# --- ПОДСКАЗКИ ПО КЛЕТКАМ ---
const CELL_TAP_RADIUS: float = 38.0

# Точки всех кружков поля: две личные ветки (0–31) и общий трек (32–90)
func _ensure_cell_points() -> void:
	if not _cell_points.is_empty():
		return
	var lanes: Array = [[path_p1_node, "left", 0], [path_p2_node, "right", 0], [path_shared_node, "shared", GameData.SHARED_START]]
	for ln in lanes:
		var i: int = ln[2]
		for cell in ln[0].get_children():
			_cell_points.append({"pos": cell.global_position, "idx": i, "lane": ln[1]})
			i += 1

# Клетка под точкой мира: {idx, lane} или {} — тап мимо кружков
func _cell_at(world_pos: Vector2) -> Dictionary:
	_ensure_cell_points()
	var best: Dictionary = {}
	var best_d: float = CELL_TAP_RADIUS
	for c in _cell_points:
		var d: float = c["pos"].distance_to(world_pos)
		if d <= best_d:
			best_d = d
			best = c
	return best

func _try_cell_tap(local_pos: Vector2) -> void:
	if is_busy or is_modal_open or modal_picks_cells or is_auto_test or _intro_active or _cell_popover != null or victory_overlay.visible:
		return
	if players.size() < 2:
		return
	var hit: Dictionary = _cell_at(board_viewport.get_canvas_transform().affine_inverse() * local_pos)
	if hit.is_empty():
		return
	_show_cell_popover(_cell_info(hit["idx"], hit["lane"]), hud.get_map_container().global_position + local_pos)

# Описание клетки для подсказки: {title, zone, lane, effects: Array[String], traps: Array[String]}
func _cell_info(idx: int, lane: String) -> Dictionary:
	var lane_title: String = "Общий трек"
	var cells: Dictionary = GameData.SHARED_CELLS
	if lane == "left":
		lane_title = "Личная ветка (левая)"
		cells = GameData.LEFT_CELLS
	elif lane == "right":
		lane_title = "Личная ветка (правая)"
		cells = GameData.RIGHT_CELLS
	var effects: Array[String] = []
	if idx == 0:
		effects.append("Старт маршрута.")
	if idx == GameData.PORTAL_FROM:
		effects.append("Портал: проход мимо или остановка вперёд переносят на клетку %d и дают 1 артефакт." % GameData.PORTAL_TO)
	if idx == 90:
		effects.append("Финиш: первый, кто дойдёт или перешагнёт, побеждает.")
	var fx: Dictionary = cells.get(idx, {})
	if fx.has("skip"):
		effects.append("Пропуск хода: %d." % int(fx["skip"]))
	if fx.has("teleport"):
		effects.append("Телепорт на клетку %d." % int(fx["teleport"]))
	if fx.has("push_enemy"):
		effects.append("Противник отходит на %d клетки назад." % int(fx["push_enemy"]))
	if fx.has("duel"):
		effects.append("Поединок «Между собойчик»: победитель идёт вперёд, проигравший назад на выпавшие числа.")
	if fx.has("artifact"):
		effects.append("Выбор нового артефакта из пула.")
	var mid: String = GameData.monster_at(idx)
	if not mid.is_empty():
		var m: Dictionary = GameData.MONSTERS[mid]
		effects.append("Логово чудища «%s»: при каждой остановке пропуск ходов — %d." % [m["name"], m["skip"]])
	var trap_lines: Array[String] = []
	for t in traps:
		if t["cell"] == idx and lane == "shared":
			var owner_name: String = players[t["owner"]].display_name()
			if t["kind"] == "skeleton":
				trap_lines.append("Скелет Скайрона (ставил %s): остановившийся противник отступает на 2 клетки назад." % owner_name)
			else:
				trap_lines.append("Ловушка Джокера (ставил %s): остановившийся противник пропускает 2 хода." % owner_name)
	if effects.is_empty() and trap_lines.is_empty():
		effects.append("Обычная клетка, эффекта нет.")
	return {"title": "Клетка %d" % idx, "zone": _zone_title(idx), "lane": lane_title, "effects": effects, "traps": trap_lines}

func _show_cell_popover(info: Dictionary, screen_pos: Vector2) -> void:
	var back := Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			_close_cell_popover())
	hud_layer.add_child(back)
	_cell_popover = back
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
	var close := UITheme.make_button("Закрыть", "stone", 30)
	close.pressed.connect(_close_cell_popover)
	vb.add_child(close)
	await get_tree().process_frame # размер плашки известен после раскладки
	if not is_instance_valid(panel):
		return
	var sz: Vector2 = panel.size
	panel.position = Vector2(
		clampf(screen_pos.x - sz.x / 2.0, 20.0, 1060.0 - sz.x),
		clampf(screen_pos.y - sz.y - 40.0 if screen_pos.y > 900.0 else screen_pos.y + 40.0, 230.0, get_viewport_rect().size.y - 200.0 - sz.y))

func _close_cell_popover() -> void:
	if _cell_popover != null and is_instance_valid(_cell_popover):
		_cell_popover.queue_free()
	_cell_popover = null
