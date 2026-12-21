extends Node2D

const AUTO_TEST_SPEED: float = 3.0
const SESSION_SCRIPT := preload("res://scripts/game_session.gd")
const AUTO_TEST_HERO_CHANCE: float = 0.2 # шанс применить силу героя перед ходом в автотесте
const AUTO_TEST_DEFER_CHANCE: float = 0.5 # шанс придержать силу или артефакт на ход после движения
const MAX_CHAIN_DEPTH: int = 12
const REPLAY_TIME_SCALE: float = 40.0 # повтор партии идёт без зрителя
const CHOICES_SEED_SALT: int = 0x2545F4914F6CDD1D # разводит два потока случайности одной партии

# --- Камера и зоны поля ---
const WORLD_W: float = 1080.0
const TOTAL_H: float = 2979.0 * WORLD_W / 2048.0 # 1570.96 — высота единой карты PvP_Map.png в мире
const MOUNTAIN_H: float = 1692.0 * WORLD_W / 2048.0 # 892.27 — Y стыка Горы и Подземелья
const DUNGEON_H: float = TOTAL_H - MOUNTAIN_H # 678.69
const START_OVERHANG: float = 24.0 # «СТАРТ» слегка нависает над стыком: зона «Гора» захватывает его целиком
const ZONE_ZOOM: float = 1.6 # крупность камеры на зоне
const START_ZOOM: float = 2.6 # крупный план старта
const TURN_ZOOM: float = 4.2 # крупность камеры на время хода (× от «весь стол»): герой крупно, на той же карте
const TURN_FOLLOW_SPEED: float = 7.0 # резкость слежения камеры за героем, 1/с
const INTRO_SECONDS: float = 1.5
const ZONE_MOUNTAIN: String = "mountain"
const ZONE_DUNGEON: String = "dungeon"
const ZONE_ALL: String = "all"
const ZONE_FREE: String = "free" # камеру сдвинули мышкой/пальцем

signal _modal_selected(value: Variant)
signal _intro_done
signal _net_halt # не срабатывает никогда: на нём замирает партия, которую нельзя продолжать
const NET_SILENT_NOTICE: float = 20.0 # с какой секунды тишины соперника показывать отсчёт до победы по неявке

enum TurnPhase { PRE_ROLL, POST_MOVE } # до броска / после движения (до «ЗАВЕРШИТЬ ХОД»)
const AUTO_SKIP_PAUSE: float = 0.6 # баннер «пропускает ход» (быстрее прежних 1.05 с)
# Паузы стартового драфта в игровых секундах (на 1x в жизни на четверть дольше)
const DRAFT_PICK_PAUSE: float = 0.4 # между выборами людей; не даёт двойному клику выбрать за второго
const DRAFT_AI_PAUSE: float = 1.2 # чтобы успеть прочитать, что взял ИИ
const RECENT_KEEP: int = 20 # записей ленты в памяти
const RECENT_SHOWN: int = 5
const RECENT_SAVED: int = 10
const TOKEN_TAP_RADIUS: float = 40.0
const TOKEN_SPREAD: float = 15.0 # разведение фишек в стороны, когда они на одной клетке
const TOKEN_PAIR_SCALE: float = 0.85 # на одной клетке фишки чуть меньше, чтобы не лезть на соседние

class PlayerState:
	var base_name: String
	var side: String
	var sprite: Sprite2D # невидимый якорь позиции и раскладки; рисует героя actor
	var actor: HeroActor
	var route: Array[Vector2]
	var offset: Vector2
	var hero_id: String = ""
	var hero_uses: int = 0
	var artifacts: Array[String] = []
	var dice_modifier: int = 0
	var step: int = 0
	var skip_turns: int = 0
	var king_attacked: bool = false # Король Бездны уже напал в этом пребывании в логове (сбрасывается выходом из логова)
	var guard_active: bool = false
	var shadow_active: bool = false
	var shield_active: bool = false # «Щит героя» включён заранее и отразит ближайшую атаку
	var fixed_roll: int = 0 # число «Мантии фортуны» вместо ближайшего броска хода
	var double_next_roll: bool = false # «Двойной дракон»: ближайший основной бросок удваивается
	var advantage_next_roll: bool = false # «Книга заклинаний»: ближайший основной бросок — лучший из двух кубиков
	var voodoo: bool = false # «Кукла Вуду»: в свой ближайший настоящий ход игрок не может играть артефакты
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
			return I18n.player_name(base_name)
		return "%s (%s)" % [GameData.hero_short(hero_id), I18n.player_name(base_name)]

@onready var path_p1_node: Node2D = $Cells/Patch_P1
@onready var path_p2_node: Node2D = $Cells/Patch_P2
@onready var path_shared_node: Node2D = $Cells/Patch_Shared

@onready var player1_sprite: Sprite2D = $Players/Player1
@onready var player2_sprite: Sprite2D = $Players/Player2
@onready var _token_scale: Vector2 = player1_sprite.scale # размер одиночной фишки задан в сцене

@onready var ui_layer: CanvasLayer = $UI
@onready var status_label: Label = $UI/StatusLabel
@onready var auto_test_button: Button = $UI/AutoTestButton

# Динамический UI (создаётся кодом)
const HUD_SCENE := preload("res://scenes/ui/GameHUD.tscn")
const ZOOM_STEP: float = 1.25
var hud: GameHUD
var board_viewport: SubViewport
var roll_button: Button
const VIEW_HEIGHT: float = 84.0
const VIEW_GAP: float = 16.0
const TAP_SLOP: float = 22.0 # тап пальцем отличается от перетаскивания этим сдвигом, px
var view_menu: HBoxContainer # «Гора / Подземелье / Весь стол», видно только при выборе клетки
var _slot_sig: String = "" # состояние кнопок героев в HUD, чтобы не перерисовывать каждый кадр
var modal_overlay: ColorRect
var modal_title: Label
var modal_desc: Label
var modal_art: TextureRect # картинка в шапке окна (атакующее чудище), обычно скрыта
var modal_list_container: VBoxContainer
var modal_grid_container: GridContainer
var modal_card_grid: GridContainer # 1 колонка карточек (артефакты, герои)
var modal_footer: VBoxContainer # кнопки под карточками («Закрыть», «Пропустить»), вне прокрутки
var victory_overlay: ColorRect
var victory_title: Label
var victory_desc: Label
var victory_header: Label # «ПОБЕДА» / «ПОРАЖЕНИЕ»
var victory_again_button: Button
var victory_portrait: TextureRect
var victory_stats_grid: GridContainer
var ai_difficulty: String = "experienced" # сложность бота: "novice" | "experienced" (GameSession.AI_*)
var match_stats: Dictionary = _empty_match_stats() # счётчики партии по игрокам [0, 1] для экрана итогов
var player_chip_boxes: Array[HFlowContainer] = []
var pause_button: Button
var results_button: Button # «Итоги»: снова открыть статистику законченной партии
var _move_effect: String = "" # артефакт, чей эффект заменяет обычный шаг в ближайшем перемещении
var hero_select: HeroSelect # экран выбора героя внутри modal_overlay
var artifact_select: ArtifactSelect # экран выбора стартового артефакта внутри modal_overlay
var _starter_line: String = "" # «Игрок 1 · Чарли» и портрет героя для экрана стартового артефакта
var _starter_portrait: Texture2D
var draft_menu_button: Button # «← В главное меню» на экранах драфта (не входит в варианты выбора)
var _in_draft: bool = false
var start_mark: StartMark
var draft_recommend_button: Button # «Рекомендуемый для новичка» на выборе стартового артефакта (тоже вне options)
var _starter_choice: bool = false # открыт выбор стартового артефакта
const NEWBIE_ARTIFACTS: Array[String] = ["sword_of_honor", "hero_shield", "double_dragon", "spellbook"]
# --- подсказки первой партии ---
var force_onboarding_in_tests: bool = false
var _onboarding_popup: Control = null
var _onboarding_step: String = "" # id открытой подсказки
var _onboarding_seen: Dictionary = {} # id шага -> true в текущей партии
var _onboarding_turn_key: String = ""
var _onboarding_active_game: bool = false # в этой партии подсказки уже показывались
var _onboarding_skipped: bool = false # нажато «Пропустить обучение»
var _human_turns_started: int = 0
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
const SKELETON_MAP_SCALE: float = 0.32 # кадр скелета 256 → ~82 единицы карты, фигура чуть ниже героя
var hud_layer: CanvasLayer # поверх модального окна, чтобы обзор работал и во время выбора
var view_buttons: Dictionary = {} # зона -> Button
var player_cards: Array[Label] = []
var player_card_panels: Array[PanelContainer] = []
var peek_back_button: Button
var intro_overlay: ColorRect
var intro_cards: Array[Label] = []
var intro_portraits: Array[TextureRect] = []
var camera: Camera2D
var fx: CombatFX # слой CombatVFXLayer поверх героев
var world_animator: WorldAnimator # живая карта: атмосфера, чудища, объекты и миньоны Волны А3
var dice_overlay: DiceOverlay # анимация кубика поверх области карты
var view_mode: String = ZONE_ALL
var _cam_tween: Tween
var _intro_active: bool = false
var modal_picks_cells: bool = false # открыто окно выбора клетки на карте (обзор разрешён)
var _dragging: bool = false
var _turn_zoom_depth: int = 0 # вложенность действий хода: приближение держится, пока не закончится вся цепочка
var _turn_zoom_focus: Array[int] = [] # за кем следит камера (стек вложенных действий)
var _turn_zoom_active: bool = false # камера приближена к герою
var _turn_follow_on: bool = false # камера плавно едет за героем
var _turn_saved_view: Dictionary = {} # вид до приближения: режим, позиция, масштаб
var _wait_skip: bool = false
var _waiting_readable: bool = false
var _unread_event: String = ""
var _touches: Dictionary = {} # индекс касания -> позиция (жест двумя пальцами)
var _pinch_dist: float = 0.0
var _pinch_mid: Vector2 = Vector2.ZERO
var finish_marker: Node2D
var _intro_id: int = 0
var force_cinematic: bool = false # тест анимаций камеры без окна: не пропускать их в headless

var players: Array[PlayerState] = []
var available_artifacts: Array[String] = [] # каждый артефакт существует в одном экземпляре на партию
var traps: Array = [] # [{cell: int, owner: int, node: Node2D}]

var turn_phase: int = TurnPhase.PRE_ROLL
var recent_events: Array[Dictionary] = [] # лента событий: {turn: int, text: String}
var highlight_layer: BoardHighlights
var symbols_overlay: Sprite2D # SymbolsOverlay (assets/PvP_Symbols.png)
const SYMBOLS_PATH: String = "res://assets/PvP_Symbols.png"
const PATTERNS_PATH: String = "res://assets/PvP_Patterns.png" # трещины и кости на тропах Горы
const MAP_MARGIN_PATH: String = "res://assets/art/world/map_margin.png" # продолжение рисунка за краями карты (tools/make_map_margin.gd)
const MAP_MARGIN_PX := Vector2i(190, 142) # поля слева-справа и сверху-снизу в пикселях этой картинки; равно MARGIN_PX в инструменте
var last_board_highlights: Array = [] # подсветка последнего выбора на карте (для тестов)
var end_turn_highlighted: bool = false # кнопка «ЗАВЕРШИТЬ ХОД» выделена: действий нет
var force_timer_in_tests: bool = false
var _turn_executing: bool = false
var _auto_skip_running: bool = false
var _skip_announced: bool = false
var _turn_time_left: float = 0.0
var _turn_timer_key: String = "" # «номер хода:игрок», для которого заведён таймер
var _turn_timer_limit: int = 0
var _turn_timed_out: bool = false
var _monster_pending: bool = false # ходящий встал в логово: чудище нападёт в конце хода, если он не уйдёт
var _timeout_pending: bool = false # ждём освобождения партии, чтобы сделать автоход
var _modal_who: int = -1 # кому адресовано открытое окно или выбор цели
var _modal_timeout_call: Callable # чем закрыть окно по тайм-ауту; считается, только если время вышло
const REACTION_TIME_LIMIT: float = 15.0 # на окно соперника: реакция или выбор не в свой ход
const DRAFT_PICK_LIMIT: float = 60.0 # на выбор героя или артефакта в драфте партии по сети
var _reaction_time_left: float = 0.0
var _reaction_timer_limit: float = 0.0
var _modal_timer_box: VBoxContainer # остаток времени внутри модального окна
var _modal_timer_label: Label
var _modal_timer_bar: ColorRect
var _board_choice: Array = [] # варианты выбора на карте; пусто — режим выключен
var _board_hint: PanelContainer
var _board_hint_top: bool = false
var _info_popup: Control
var _event_panel: PanelContainer
var _event_rows: VBoxContainer
var _event_indicator: Label
var _event_tween: Tween
var _events_open: bool = false

var current_turn: int = 0
var is_busy: bool = false
var is_modal_open: bool = false
var game_over: bool = false
var is_auto_test: bool = false
var net: NetSession = null # партия по сети; null — обычная
var net_error: String = "" # непустая — сетевая партия остановлена
var _net_banner: Label # полоса «нет связи» / «соперник не на связи»
var _skipped_turn: bool = false # идущий ход пропущен: Кукла Вуду на нём не тратится
var _rejoin_cover: CanvasLayer # занавес «Возвращаем вас в партию…»
var _replay_speed: float = 1.0 # скорость игры до повтора
var _replay_live: bool = false # повтор записи закончился посреди действия и передал партию живой игре
var _net_waiting: bool = false # уже ждём действие соперника
var _pause_menu_open: bool = false
var _auto_running: bool = false # идёт цикл _run_auto_test (сценарии ставят is_auto_test и без него)
var auto_defer_chance: float = AUTO_TEST_DEFER_CHANCE # 0 — боты играют всё сразу (прогоны баланса)
var turn_cancelled: bool = false # «Сфера безмолвия» отменила текущий ход
# Случайность партии (scripts/core/game_rng.gd): по номеру партии она повторяется
var game_seed: int = 0
var next_seed: int = 0 # номер следующей новой партии (тесты, повтор); 0 — случайный
var rng_rules := GameRng.new()
var rng_choices := GameRng.new()
# Решения партии (scripts/decisions/decision_log.gd): по номеру и записи партия проигрывается заново
var decision_log := DecisionLog.new()
var replay: DecisionLog = null # не null — идёт повтор: решения берутся из записи
var replay_error: String = ""
var _auto_draft: bool = false # был ли драфт случайным с самого начала (входит в запись партии)
# Тестовые подстановки (tests/scenarios.gd): значения кубика и ответы на модальные окна по порядку
var test_rolls: Array[int] = []
var test_choices: Array = []
var last_modal_options: Array = [] # опции последнего окна (проверка, что в выборе все артефакты)
var bot_smart: bool = false # осмысленные боты (tests/autorun.gd): силы, артефакты и реакции применяются всегда
var event_log: Array = [] # журнал для статистики баланса: {kind: got|used|hero, player, id}
var turn_count: int = 0 # ходов в текущей партии (включая пропущенные)
var play_stats: Dictionary = {} # счётчики событий партии для автотеста: ключ -> сколько раз

func _ready() -> void:
	camera = $Camera
	_build_game_hud()
	_build_dynamic_ui()
	_build_hud()
	_build_victory_overlay()
	_build_event_feed()
	overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 10
	add_child(overlay_layer)
	_build_start_mark()
	_move_board_into_hud()
	_mount_world_animator()
	hud.apply_language()
	auto_test_button.text = I18n.t("dev.autotest")
	if _session() != null:
		_session().language_changed.connect(_on_language_changed)
	_camera_to(Vector2(WORLD_W / 2.0, TOTAL_H / 2.0), _fit_zoom(), 0.0)
	
	roll_button.pressed.connect(_on_roll_button_pressed)
	auto_test_button.pressed.connect(_on_auto_test_button_pressed)
	hud.left_hero_pressed.connect(_on_side_hero_pressed.bind("left"))
	hud.right_hero_pressed.connect(_on_side_hero_pressed.bind("right"))
	hud.hero_pressed.connect(func(): _on_player_panel_pressed(current_turn))
	pause_button.pressed.connect(_on_pause_pressed)
	hud.settings_pressed.connect(_on_settings_pressed)
	hud.zoom_in_pressed.connect(_zoom_by.bind(ZOOM_STEP))
	hud.zoom_out_pressed.connect(_zoom_by.bind(1.0 / ZOOM_STEP))
	
	# Прямой запуск сцены (тесты, F6) идёт без главного меню: режим по умолчанию — сразу драфт
	var sess: Node = _session()
	if DisplayServer.get_name() != "headless":
		_apply_anim_speed()
	if sess != null and sess.mode == sess.MODE_AI:
		game_mode = "ai"
		ai_difficulty = sess.ai_difficulty
	if sess != null and sess.mode == sess.MODE_ONLINE:
		_setup_online(sess.online)
		if bool(sess.online.get("again", false)):
			_rejoin_game() # вернулись в начатую партию: запись придёт с сервера
		else:
			start_new_game()
	elif sess != null and sess.mode == sess.MODE_CONTINUE and not SaveManager.read().is_empty():
		_continue_game(SaveManager.read())
	else:
		start_new_game()

# Подпись «СТАРТ / START» на кружке клетки 0: в картинке клеток её нет
class StartMark extends Node2D:
	const MAX_SIZE: int = 22
	const MAX_WIDTH: float = 52.0 # внутренняя ширина кружка в мировых единицах
	var text: String = ""

	func refresh() -> void:
		text = I18n.t("board.start")
		queue_redraw()

	func _draw() -> void:
		var font: Font = UITheme.bold_font()
		var size: int = MAX_SIZE
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		while width > MAX_WIDTH:
			size -= 1
			width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var pos := Vector2(-width / 2.0, (font.get_ascent(size) - font.get_descent(size)) / 2.0)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color("#D9BD75"))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("#181A1F"))

func _build_start_mark() -> void:
	start_mark = StartMark.new()
	start_mark.name = "StartMark"
	add_child(start_mark)
	move_child(start_mark, $Players.get_index()) # поверх клеток и подсветки, под фишками
	start_mark.global_position = path_p1_node.get_child(0).global_position
	start_mark.refresh()

# Темп анимаций из настроек (без менеджера сессии — базовый «1x»)
func _apply_anim_speed() -> void:
	var sess: Node = _session()
	if sess != null:
		sess.apply_speed()
	else:
		Engine.time_scale = SESSION_SCRIPT.BASE_ANIM_SCALE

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
	var sess: Node = _session()
	if sess != null and sess.language_changed.is_connected(_on_language_changed):
		sess.language_changed.disconnect(_on_language_changed)

# --- ИГРОВОЙ HUD ---
func _build_game_hud() -> void:
	hud = HUD_SCENE.instantiate()
	hud.layer = 0 # модальные окна ($UI) и hud_layer лежат выше
	add_child(hud)
	roll_button = hud.get_node("%RollButton")
	pause_button = hud.get_node("%MenuButton")
	hud.set_board_insets(124.0, 100.0)
	var overlay: Control = hud.get_board_overlay()
	
	status_label.reparent(overlay, false)
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_label.offset_left = 36
	status_label.offset_right = -36
	status_label.offset_top = -104
	status_label.custom_minimum_size = Vector2(0, 84)
	status_label.offset_bottom = -20
	status_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.mouse_filter = Control.MOUSE_FILTER_STOP
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.clip_text = false
	status_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	status_label.gui_input.connect(_on_status_input)
	status_label.add_theme_font_size_override("font_size", 32)
	status_label.add_theme_stylebox_override("normal", UITheme.box(Color("#0B2547"), Color("#E6B34A"), 3, 12, Vector4(18, 8, 110, 8)))
	
	auto_test_button.reparent(overlay, false)
	auto_test_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	auto_test_button.offset_left = -204
	auto_test_button.offset_right = -36
	auto_test_button.offset_top = -134
	auto_test_button.offset_bottom = -100
	auto_test_button.focus_mode = Control.FOCUS_NONE
	UITheme.style_button(auto_test_button, "stone", 18)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = auto_test_button.get_theme_stylebox(st).duplicate()
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		auto_test_button.add_theme_stylebox_override(st, sb)
	auto_test_button.visible = _dev_tools_enabled()

	results_button = UITheme.make_button(I18n.t("hud.results"), "gold", 20)
	results_button.set_meta("i18n_key", "hud.results")
	results_button.focus_mode = Control.FOCUS_NONE
	results_button.visible = false
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = results_button.get_theme_stylebox(st).duplicate()
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		results_button.add_theme_stylebox_override(st, sb)
	overlay.add_child(results_button)
	results_button.custom_minimum_size = Vector2.ZERO
	results_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	results_button.offset_left = 36
	results_button.offset_right = 204
	results_button.offset_top = -134
	results_button.offset_bottom = -100
	results_button.pressed.connect(_on_results_pressed)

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

# --- ЗУМ ХОДА ---
# Бросок кубика идёт на обычном виде карты, потом камера приближается к герою и едет за ним по той же карте:
# те же текстуры, символы, порталы и анимации, что и на карте. Вложенные вызовы держат приближение до конца цепочки.
# focus_idx — за чьим героем ехать (по умолчанию за тем, чей ход). В быстром режиме камера не двигается.
func _begin_turn_zoom(focus_idx: int = -1) -> void:
	_turn_zoom_depth += 1
	_turn_zoom_focus.append(focus_idx if focus_idx >= 0 else current_turn)
	if _fast_mode() or players.size() < 2 or camera == null or not is_inside_tree():
		return
	if _turn_zoom_active:
		return
	_turn_zoom_active = true
	_turn_follow_on = false
	_turn_saved_view = {"mode": view_mode, "pos": camera.position, "zoom": camera.zoom.x}
	hud.set_zoom_visible(false)
	var z: float = _fit_zoom() * TURN_ZOOM
	var anchor: Vector2 = players[_turn_zoom_focus.back()].sprite.global_position
	_camera_to(_clamped_center(anchor, _zone_rect(ZONE_ALL), z), z, 0.6)
	if _cam_tween != null and _cam_tween.is_valid():
		await _cam_tween.finished
	_turn_follow_on = _turn_zoom_active

func _end_turn_zoom() -> void:
	_turn_zoom_depth = maxi(0, _turn_zoom_depth - 1)
	if not _turn_zoom_focus.is_empty():
		_turn_zoom_focus.pop_back()
	if _turn_zoom_depth > 0 or not _turn_zoom_active:
		return
	_reset_turn_zoom(true)
	if _cam_tween != null and _cam_tween.is_valid():
		await _cam_tween.finished

# Вернуть камеру на вид до хода; animate = false — без анимации (новая партия, загрузка)
func _reset_turn_zoom(animate: bool) -> void:
	var was_active: bool = _turn_zoom_active
	_turn_zoom_active = false
	_turn_follow_on = false
	if hud != null:
		hud.set_zoom_visible(true)
	if not was_active or players.size() < 2 or camera == null:
		_turn_saved_view = {}
		return
	var duration: float = 0.6 if animate and not _fast_mode() else 0.0
	var mode: String = _turn_saved_view.get("mode", ZONE_ALL)
	if mode == ZONE_FREE:
		_camera_to(_turn_saved_view["pos"], _turn_saved_view["zoom"], duration)
		view_mode = ZONE_FREE
	else:
		_view_zone(mode, Vector2.INF, duration)
	_turn_saved_view = {}

# Камера плавно едет за героем, пока идёт ход (вызывается каждый кадр)
func _update_turn_follow(delta: float) -> void:
	if not _turn_follow_on or _turn_zoom_focus.is_empty() or camera == null or players.size() < 2:
		return
	var anchor: Vector2 = players[_turn_zoom_focus.back()].sprite.global_position
	var target: Vector2 = _clamped_center(anchor, _zone_rect(ZONE_ALL), camera.zoom.x)
	camera.position = camera.position.lerp(target, 1.0 - exp(-TURN_FOLLOW_SPEED * delta))

# Живая карта между WorldMap и WorldCellsLayer: MapAmbientFX под чудищами, MapProps над ними
func _mount_world_animator() -> void:
	var lairs: Node2D = board_viewport.get_node_or_null("DungeonMonsters")
	if lairs == null:
		return
	world_animator = WorldAnimator.new()
	world_animator.mount(board_viewport, lairs)
	var shared: Array[Vector2] = []
	for cell in path_shared_node.get_children():
		shared.append(cell.global_position)
	world_animator.set_routes(_build_route(path_p1_node).slice(0, 32), shared)

func _on_board_resized() -> void:
	if view_mode == ZONE_FREE:
		_camera_to(_clamped_center(camera.position, _zone_rect(ZONE_ALL), camera.zoom.x), camera.zoom.x, 0.0)
	elif players.size() == 2:
		_view_zone(view_mode, Vector2.INF, 0.0)
	else:
		_camera_to(_zone_rect(ZONE_ALL).get_center(), _fit_zoom(), 0.0)

func _zoom_by(factor: float) -> void:
	if _intro_active or _turn_zoom_active:
		return
	var z: float = clampf(camera.zoom.x * factor, _fit_zoom(), _fit_zoom() * START_ZOOM)
	_camera_to(_clamped_center(camera.position, _zone_rect(ZONE_ALL), z), z, 0.2)
	view_mode = ZONE_FREE
	_update_view_buttons()

func _on_settings_pressed() -> void:
	if is_busy or is_modal_open or is_auto_test:
		return
	var sp := SettingsPanel.new()
	sp.in_game = true
	await _show_overlay(sp)

# --- СОЗДАНИЕ МОДАЛЬНОГО ОКНА ---
func _build_dynamic_ui() -> void:
	# слой символов клеток и стрелок телепортов: 1:1 поверх PvP_Cells.png, под подсветкой и героями
	var cells_layer: Sprite2D = $WorldCellsLayer
	# поля за краями карты: при «Весь стол» на высоком или широком экране вместо пустых полос продолжается рисунок
	if ResourceLoader.exists(MAP_MARGIN_PATH):
		var margin := Sprite2D.new()
		margin.name = "MapMargin"
		margin.centered = false
		margin.texture = load(MAP_MARGIN_PATH)
		var inner: Vector2 = margin.texture.get_size() - Vector2(MAP_MARGIN_PX) * 2.0
		margin.scale = ($WorldMap.texture.get_size() * $WorldMap.scale) / inner
		margin.position = -Vector2(MAP_MARGIN_PX) * margin.scale
		add_child(margin)
		move_child(margin, $WorldMap.get_index()) # под картой
	# трещины и кости: сразу над картой и ПОД клетками, иначе они перечёркивают номера
	if ResourceLoader.exists(PATTERNS_PATH):
		var patterns := Sprite2D.new()
		patterns.name = "PatternsOverlay"
		patterns.centered = false
		patterns.texture = load(PATTERNS_PATH)
		# файл может быть меньше карты: растягиваем на всю ширину мира
		var map_width: float = $WorldMap.texture.get_width() * $WorldMap.scale.x
		patterns.scale = Vector2.ONE * (map_width / patterns.texture.get_width())
		add_child(patterns)
		move_child(patterns, $WorldMap.get_index() + 1)
	symbols_overlay = Sprite2D.new()
	symbols_overlay.name = "SymbolsOverlay"
	symbols_overlay.centered = cells_layer.centered
	symbols_overlay.position = cells_layer.position
	symbols_overlay.scale = cells_layer.scale
	symbols_overlay.texture = load(SYMBOLS_PATH) if ResourceLoader.exists(SYMBOLS_PATH) else null
	symbols_overlay.visible = symbols_overlay.texture != null
	add_child(symbols_overlay)
	move_child(symbols_overlay, cells_layer.get_index() + 1)
	highlight_layer = BoardHighlights.new()
	highlight_layer.name = "HighlightLayer"
	add_child(highlight_layer)
	move_child(highlight_layer, symbols_overlay.get_index() + 1) # над кружками и символами клеток, под значками и фишками
	skeleton_markers_root = Node2D.new()
	skeleton_markers_root.name = "SkeletonMarkers"
	add_child(skeleton_markers_root)
	move_child(skeleton_markers_root, $Players.get_index()) # значки ловушек лежат под фишками
	fx = CombatFX.new()
	fx.name = "CombatVFXLayer"
	add_child(fx)
	move_child(fx, $Players.get_index() + 1) # эффекты поверх героев
	
	modal_overlay = ColorRect.new()
	modal_overlay.color = UITheme.SHADE
	modal_overlay.position = Vector2.ZERO
	modal_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_overlay.visible = false
	ui_layer.add_child(modal_overlay)
	
	var panel := UITheme.center_panel(modal_overlay, Vector2(1000, 1500), true)
	panel.add_theme_stylebox_override("panel", UITheme.window_style())
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)
	
	modal_title = Label.new()
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_title.add_theme_font_size_override("font_size", 40)
	modal_title.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	modal_title.add_theme_stylebox_override("normal", UITheme.title_style())
	vbox.add_child(modal_title)
	
	# Таймер внутри окна: само окно перекрывает плашку хода с основным таймером
	_modal_timer_box = VBoxContainer.new()
	_modal_timer_box.add_theme_constant_override("separation", 4)
	_modal_timer_box.visible = false
	vbox.add_child(_modal_timer_box)
	_modal_timer_label = Label.new()
	_modal_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_timer_label.add_theme_font_size_override("font_size", 26)
	_modal_timer_box.add_child(_modal_timer_label)
	var timer_track := Control.new()
	timer_track.custom_minimum_size = Vector2(0, 6)
	_modal_timer_box.add_child(timer_track)
	_modal_timer_bar = ColorRect.new()
	_modal_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_track.add_child(_modal_timer_bar)
	_modal_timer_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	modal_art = UITheme.make_art(null, 160.0, false, UITheme.PARCHMENT)
	modal_art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	modal_art.visible = false
	vbox.add_child(modal_art)
	
	modal_desc = Label.new()
	modal_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_desc.add_theme_font_size_override("font_size", 31)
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
	modal_card_grid.columns = 1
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
	
	hero_select = HeroSelect.new()
	hero_select.name = "HeroSelect"
	hero_select.visible = false
	hero_select.chosen.connect(_on_modal_btn_pressed)
	hero_select.back_pressed.connect(_on_draft_menu_pressed)
	modal_overlay.add_child(hero_select) # последним: непрозрачный экран поверх обычного окна
	artifact_select = ArtifactSelect.new()
	artifact_select.name = "ArtifactSelect"
	artifact_select.visible = false
	artifact_select.chosen.connect(_on_modal_btn_pressed)
	artifact_select.back_pressed.connect(_on_draft_menu_pressed)
	modal_overlay.add_child(artifact_select)
	
	# Выход из драфта: отдельная кнопка вне options, чтобы не менять варианты выбора и test_choices
	draft_recommend_button = UITheme.make_button(I18n.t("draft.recommended"), "gold", 30)
	draft_recommend_button.set_meta("i18n_key", "draft.recommended")
	draft_recommend_button.visible = false
	draft_recommend_button.pressed.connect(_on_draft_recommend_pressed)
	vbox.add_child(draft_recommend_button)
	draft_menu_button = UITheme.make_button(I18n.t("draft.menu"), "stone", 28)
	draft_menu_button.set_meta("i18n_key", "draft.menu")
	draft_menu_button.visible = false
	draft_menu_button.pressed.connect(_on_draft_menu_pressed)
	vbox.add_child(draft_menu_button)

# Данные карточки артефакта: иллюстрация, название, метки типа применения, описание, причина недоступности
func _artifact_card(aid: String, title: String, note: String = "") -> Dictionary:
	var a: Dictionary = GameData.ARTIFACTS[aid]
	return {"title": title, "tags": UITheme.artifact_tags(a["use"], a.get("dungeon_only", false)), "desc": GameData.artifact_desc(aid), "note": note, "icon": ArtAssets.artifact_icon(aid)}

func _hero_card(hid: String) -> Dictionary:
	return {"title": GameData.hero_name(hid), "subtitle": "«%s»" % GameData.hero_ability(hid), "desc": GameData.hero_desc(hid),
		"icon": ArtAssets.hero_portrait(hid), "icon_round": true, "icon_size": 144.0}

# Ответ бота на окно выбора: сценарные ответы теста (test_choices), решение BotAI или случайный вариант.
# who — индекс игрока, которому адресовано окно (-1 — не определён).
func _bot_answer(about: Dictionary, title: String, options: Array, who: int) -> Variant:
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
		var smart: Variant = BotAI.pick(self, who, about, valid)
		if smart != null:
			return smart
	return rng_choices.pick(valid)["value"]

# Плавная пауза в действиях ИИ (0.6–0.9 с). Таймер идёт со скоростью анимаций (1x/2x), в тестах пропускается.
func _ai_pause() -> void:
	if _fast_mode():
		return
	await _wait_readable(randf_range(0.6, 0.9), status_label.text)

# Объявить выбор ИИ в статусе и выдержать паузу, чтобы игрок успел заметить действие
func _ai_announce_choice(title: String, options: Array, value: Variant) -> void:
	var label: String = ""
	for o in options:
		if typeof(o["value"]) == typeof(value) and o["value"] == value:
			label = str(o["label"])
	var short_name: String = label.get_slice("\n", 0)
	var text: String = ""
	if title.begins_with(I18n.t("modal.reaction_prefix")):
		text = I18n.t("ai.answers") % short_name.get_slice(":", 0)
	elif title.begins_with(I18n.t("modal.reroll_prefix")):
		if typeof(value) == TYPE_BOOL and value:
			text = I18n.t("ai.reroll")
	elif value is String and GameData.HEROES.has(value):
		text = I18n.t("ai.picks_hero") % GameData.hero_short(value)
	elif value is String and GameData.ARTIFACTS.has(value):
		text = I18n.t("ai.picks_artifact") % GameData.artifact_name(value)
	if text.is_empty():
		return
	# в драфте о выбранном артефакте скажет сообщение о получении, здесь не повторяемся
	if _in_draft and value is String and GameData.ARTIFACTS.has(value):
		return
	status_label.text = text
	if _in_draft:
		await _wait_readable(DRAFT_AI_PAUSE)
	else:
		await _ai_pause()

# Только показ вопроса и получение ответа. Решения игры идут через _decide, чтобы попасть в запись.
func _ask_modal(title: String, desc: String, options: Array, use_grid: bool = false, who: int = -1, header_art: Texture2D = null, hero_line: String = "", about: Dictionary = {}) -> Variant:
	last_modal_options = options
	if is_auto_test:
		await get_tree().create_timer(0.15).timeout
		return _bot_answer(about, title, options, who)
	# Окно адресовано ИИ: решение принимает BotAI, человеку окно не показывается
	if _is_ai_player(who):
		var ai_value: Variant = _bot_answer(about, title, options, who)
		await _ai_announce_choice(title, options, ai_value)
		return ai_value
	# Время хода уже вышло: за текущего игрока отвечает игра, артефакты не тратятся
	if _turn_timed_out and who == current_turn:
		return _timeout_choice(options, use_grid)
	
	_close_player_info()
	_close_cell_popover()
	_modal_who = who
	_modal_timeout_call = _draft_timeout_choice.bind(options, use_grid) if _in_draft else _timeout_choice.bind(options, use_grid)
	_start_reaction_timer()
	is_modal_open = true
	_set_main_buttons_disabled(true)
	
	modal_title.text = title
	modal_desc.text = desc
	modal_desc.visible = not desc.is_empty()
	modal_art.texture = header_art
	modal_art.visible = header_art != null
	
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
			if opt.get("wide", false): # карточка во всю ширину над сеткой и подпись под ней
				modal_list_container.add_child(card)
				var caption := UITheme.make_label(opt.get("caption", ""), 28, UITheme.GOLD_LIGHT)
				caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				modal_list_container.add_child(caption)
			else:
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
	draft_recommend_button.visible = _starter_choice
	peek_back_button.visible = false
	modal_picks_cells = use_grid
	_refresh_view_ui()
	_refresh_modal_timer()
	# выбор героя показывается отдельным экраном; варианты и ответ — те же, что у обычного окна
	if not hero_line.is_empty():
		var free: Array = options.filter(func(o): return GameData.HEROES.has(str(o["value"]))).map(func(o): return o["value"])
		hero_select.open(hero_line, free, options.any(func(o): return str(o["value"]) == "__random_all__"))
	else:
		hero_select.close()
	# стартовый артефакт тоже отдельным экраном; варианты и ответ — те же, что у карточек
	if _starter_choice:
		var shown: Array = options.filter(func(o): return not o.get("disabled", false) and GameData.ARTIFACTS.has(str(o["value"]))).map(func(o): return str(o["value"]))
		var recommended: String = ""
		for aid in NEWBIE_ARTIFACTS:
			if aid in shown:
				recommended = aid
				break
		artifact_select.open(_starter_line, _starter_portrait, shown, recommended)
	else:
		artifact_select.close()
	_refresh_modal_timer() # экраны выбора только что открылись: время на них
	modal_overlay.visible = true
	var chosen: Variant = await _modal_selected
	modal_overlay.visible = false
	hero_select.close()
	artifact_select.close()
	peek_back_button.visible = false
	modal_picks_cells = false
	is_modal_open = false
	_modal_who = -1
	_refresh_view_ui()
	return chosen

func _is_ai_player(who: int) -> bool:
	return who >= 0 and who < players.size() and players[who].is_ai

# Чем закрыть окно по истечении времени: оставить бросок, пропустить реакцию, отменить выбор,
# а обязательный выбор награды — случайный доступный артефакт
func _timeout_choice(options: Array, use_grid: bool) -> Variant:
	var values: Array = []
	for o in options:
		if not o.get("disabled", false):
			values.append(o["value"])
	for key in ["__keep__", "__pass__", "__cancel__"]:
		if values.has(key):
			return key
	if values.has(false):
		return false
	if use_grid or values.is_empty():
		return "__cancel__"
	return rng_choices.pick(values)

# Время на выбор в драфте вышло: стартовый артефакт — рекомендуемый для новичка, иначе как обычно
func _draft_timeout_choice(options: Array, use_grid: bool) -> Variant:
	if _starter_choice:
		var shown: Array = options.filter(func(o): return not o.get("disabled", false)).map(func(o): return o["value"])
		for aid in NEWBIE_ARTIFACTS:
			if aid in shown:
				return aid
	return _timeout_choice(options, use_grid)

# Безопасная проверка отмены: значения опций бывают int/bool/String,
# а сравнение int == String в Godot 4 — ошибка выполнения.
func _is_cancel(val: Variant) -> bool:
	return val == null or (val is String and val == "__cancel__")

# Перед выходом в меню: законченную партию не оставляем в «Продолжить», идущую сохраняем
func _save_before_menu() -> void:
	if net != null: # сетевая партия не сохраняется и чужое сохранение не трогает
		return
	if game_over:
		SaveManager.delete()
	elif _save_enabled():
		_autosave()

# «В главное меню» в драфте и на экране итогов (в драфте партия ещё не начата и не пишется)
func _on_draft_menu_pressed() -> void:
	if net != null and not game_over and net_error.is_empty():
		if not await _confirm_online_leave():
			return
		OnlineSave.delete()
		await net.leave() # выход — это сдача: соперник получает победу сразу
	_save_before_menu()
	var sess: Node = _session()
	if sess != null:
		sess.go_to_menu()
	else:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _on_modal_btn_pressed(val: Variant) -> void:
	_modal_selected.emit(val)

func _set_main_buttons_disabled(disabled: bool) -> void:
	roll_button.disabled = disabled
	auto_test_button.disabled = disabled and not is_auto_test
	if disabled: # идёт ход, окно или ход ИИ: подсказки на поле и свечение кнопки гасим
		highlight_layer.clear()
		_set_end_turn_highlight(false)

# --- СТАТИСТИКА ПАРТИИ ---
const STAT_KEYS: Array[String] = ["artifacts_used", "hero_powers", "traps_triggered", "duels_won", "monster_hits"]

static func _empty_match_stats() -> Dictionary:
	return {"artifacts_used": [0, 0], "hero_powers": [0, 0], "traps_triggered": [0, 0], "duels_won": [0, 0], "monster_hits": [0, 0]}

func _reset_match_stats() -> void:
	match_stats = _empty_match_stats()

func _count_stat(key: String, player_idx: int) -> void:
	match_stats[key][player_idx] += 1

# Номер партии задаёт оба потока случайности
func _seed_game(value: int) -> void:
	game_seed = value
	rng_rules.reseed(value)
	rng_choices.reseed(value ^ CHOICES_SEED_SALT)

static func _random_seed() -> int:
	return randi_range(1, 999999999)

# --- РЕШЕНИЯ ИГРОКОВ ---
# Всё, что делает или выбирает игрок (человек, бот, тайм-аут, повтор), проходит через эти функции
# и попадает в decision_log. Иначе партию не повторить и не передать сопернику по сети.

# Действие по своей воле: ход, конец хода, сила героя, артефакт (формат — в decision_log.gd)
func do_command(command: Dictionary) -> void:
	var share: bool = net != null and replay == null and not _is_remote(current_turn) # при повторе сервер всё это уже знает
	decision_log.add_command(command)
	if share: # вместе с отпечатком состояния: соперник сверит его со своим
		_share_decision({"h": state_hash()})
	match str(command["c"]):
		"turn":
			await _execute_turn()
		"end":
			await _end_turn()
		"hero":
			await _activate_hero_power(int(command["p"]))
		"artifact":
			await _use_artifact(int(command["p"]), str(command["id"]))

# Вопрос игры окном выбора. about — {"kind": вид вопроса для BotAI и записи, …подробности};
# "auto" / "ai" в нём — готовый ответ автотеста / ИИ там, где вопрос им не задаётся.
func _decide(about: Dictionary, title: String, desc: String, options: Array, who: int, header_art: Texture2D = null, hero_line: String = "") -> Variant:
	await _replay_end_check()
	if replay == null and _is_remote(who):
		return await _remote_answer(about, who, options)
	var replayed: bool = replay != null # ответ взят из записи: серверу его слать не нужно
	var known: Array = _known_answer(about, who, options)
	var value: Variant = null
	if known.is_empty():
		value = await _ask_modal(title, desc, options, false, who, header_art, hero_line, about)
	else:
		value = known[0]
	if not net_error.is_empty(): # окно закрылось уже после остановки сетевой партии
		await _net_halt
	decision_log.add_answer(str(about["kind"]), who, value)
	if net != null and not replayed:
		_share_decision()
	return value

# То же для выбора клетки на карте
func _decide_board(about: Dictionary, title: String, desc: String, options: Array, highlights: Array, who: int) -> Variant:
	await _replay_end_check()
	if replay == null and _is_remote(who):
		return await _remote_answer(about, who, options)
	var replayed: bool = replay != null
	var known: Array = _known_answer(about, who, options)
	var value: Variant = null
	if known.is_empty():
		value = await _ask_board_choice(title, desc, options, highlights, who, about)
	else:
		value = known[0]
	if not net_error.is_empty(): # окно закрылось уже после остановки сетевой партии
		await _net_halt
	decision_log.add_answer(str(about["kind"]), who, value)
	if net != null and not replayed:
		_share_decision()
	return value

# Возврат в сетевую партию: запись кончилась посреди вопроса — дальше игра идёт вживую
func _replay_end_check() -> void:
	if replay == null or net == null or replay.has_next():
		return
	_replay_go_live()
	if not net_error.is_empty():
		await _net_halt

# [значение], если спрашивать никого не нужно: идёт повтор или у бота ответ готов; иначе []
func _known_answer(about: Dictionary, who: int, options: Array) -> Array:
	if replay != null:
		return [_replay_answer(str(about["kind"]), who, options)]
	if is_auto_test and about.has("auto"):
		return [about["auto"]]
	if _is_ai_player(who) and about.has("ai"):
		return [about["ai"]]
	return []

func _replay_answer(kind: String, who: int, options: Array) -> Variant:
	var entry: Dictionary = replay.take()
	if str(entry.get("a", "")) == kind and int(entry.get("p", -2)) == who:
		var value: Variant = entry.get("v")
		if _is_cancel(value):
			return value
		for o in options:
			if not o.get("disabled", false) and typeof(o["value"]) == typeof(value) and o["value"] == value:
				return value
	_replay_fail("на вопрос «%s» игроку %d в записи: %s" % [kind, who, entry])
	# ответ всё равно должен быть допустимым, чтобы действие дошло до конца и повтор остановился
	for o in options:
		if not o.get("disabled", false):
			return o["value"]
	return "__cancel__"

func _replay_fail(text: String) -> void:
	if replay_error.is_empty():
		replay_error = text
		print("ПОВТОР РАЗОШЁЛСЯ: " + text)

# Запись партии для replay_record. {} — начало партии не записано (старое сохранение)
func game_record() -> Dictionary:
	if not decision_log.complete:
		return {}
	return {"build": BuildInfo.STAMP, "seed": game_seed, "mode": game_mode, "ai_difficulty": ai_difficulty,
		"auto_draft": _auto_draft, "decisions": decision_log.entries.duplicate(true)}

# Проиграть записанную партию заново (в тестах; в онлайне — вернуть соперника после обрыва связи).
# Возвращает false, если повтор разошёлся с записью. Партия остаётся там, где запись кончилась.
func replay_record(record: Dictionary) -> bool:
	_replay_speed = Engine.time_scale
	_replay_live = false
	Engine.time_scale = REPLAY_TIME_SCALE
	replay = DecisionLog.from_entries(record["decisions"])
	replay_error = ""
	game_mode = str(record["mode"])
	ai_difficulty = str(record["ai_difficulty"])
	next_seed = int(record["seed"])
	await start_new_game(bool(record["auto_draft"]))
	while replay != null and replay_error.is_empty() and replay.has_next() and not game_over:
		var command: Dictionary = replay.take()
		if not command.has("c"):
			_replay_fail("ждали действие, в записи %s" % command)
			break
		if net != null and command.has("h") and str(command["h"]) != state_hash():
			_replay_fail("отпечаток состояния перед действием %s не совпал: правила этой версии другие" % command)
			break
		command = command.duplicate()
		command.erase("h")
		await _apply_command(command)
	if _replay_live: # запись кончилась посреди действия, дальше партия пошла сама (_replay_go_live)
		return replay_error.is_empty()
	if replay_error.is_empty() and replay.has_next():
		_replay_fail("партия закончилась, а в записи остались решения")
	replay = null
	Engine.time_scale = _replay_speed
	_prepare_turn_ui()
	return replay_error.is_empty()

# Запись сетевой партии кончилась, а партия продолжается: дальше решения принимаются вживую
func _replay_go_live() -> void:
	replay = null
	_replay_live = true
	Engine.time_scale = _replay_speed
	_show_rejoin_cover(false)
	if not net.forfeit_entry().is_empty(): # партия, пока нас не было, закончилась неявкой или сдачей
		_on_net_forfeit(net.forfeit_entry())

# Вернуться в начатую партию: сервер хранит все решения, игра на этом устройстве проходит их заново
# (тем же повтором, что и в тестах) и на последнем решении переходит в обычную партию.
func _rejoin_game() -> void:
	_show_rejoin_cover(true)
	var record: Dictionary = {"seed": net.seed_value, "mode": "online", "ai_difficulty": ai_difficulty, "auto_draft": false,
		"decisions": net.log_entries()}
	var ok: bool = await replay_record(record)
	_show_rejoin_cover(false)
	if not ok and net_error.is_empty():
		_net_fail("запись партии не повторилась: " + replay_error, "online.rejoin_failed")
		return
	if not net.forfeit_entry().is_empty() and not game_over:
		_on_net_forfeit(net.forfeit_entry())

# Занавес на время возврата: игра за ним быстро проходит запись партии
func _show_rejoin_cover(on: bool) -> void:
	if not on:
		if _rejoin_cover != null:
			_rejoin_cover.queue_free()
			_rejoin_cover = null
		return
	if _rejoin_cover != null:
		return
	var layer := CanvasLayer.new()
	layer.layer = 50
	var back := ColorRect.new()
	back.color = UITheme.SLATE_DARK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(back)
	var label: Label = UITheme.make_label(I18n.t("online.rejoining"), 44, UITheme.PARCHMENT)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back.add_child(label)
	add_child(layer)
	_rejoin_cover = layer

# Действие не с кнопки (повтор, сеть). Сила и артефакт — как из окна героя: партия на это время занята
func _apply_command(command: Dictionary) -> void:
	var from_menu: bool = command["c"] in ["hero", "artifact"]
	if from_menu:
		is_busy = true
	await do_command(command)
	if from_menu:
		is_busy = false
		_prepare_turn_ui()

# --- ПАРТИЯ ПО СЕТИ ---
# Оба телефона ведут одну и ту же партию и пересылают друг другу только решения (scripts/net/net_session.gd).
# Решение принимает тот, кому оно адресовано; второй ждёт его из сети вместо окна.

func _setup_online(data: Dictionary) -> void:
	net = NetSession.new()
	add_child(net)
	net.setup(data)
	net.failed.connect(func(reason: String): _net_fail("обмен прерван: " + reason, "online.lost"))
	net.forfeit.connect(_on_net_forfeit)
	net.start_sync() # с этой минуты сервер знает, что мы на связи
	_build_net_banner()
	game_mode = "online"
	next_seed = net.seed_value

# Игрок who играет на другом телефоне
func _is_remote(who: int) -> bool:
	return net != null and who >= 0 and who != net.player

# Отправить сопернику только что записанное решение
func _share_decision(extra: Dictionary = {}) -> void:
	var index: int = decision_log.entries.size() - 1
	var entry: Dictionary = decision_log.entries[index].duplicate()
	entry.merge(extra)
	net.send(index, entry)

# Отпечаток партии без того, что у телефонов может различаться
func state_hash() -> String:
	var state: Dictionary = _serialize_state()
	for key in ["rng_choices", "recent_events", "decisions", "ai_difficulty"]:
		state.erase(key)
	return JSON.stringify(state).md5_text()

# Ответ соперника на вопрос игры: ждём его из сети и записываем, как свой
func _remote_answer(about: Dictionary, who: int, options: Array) -> Variant:
	status_label.text = I18n.t("online.wait_opponent")
	var entry: Dictionary = await net.wait_entry(decision_log.entries.size())
	if str(entry.get("c", "")) == "forfeit":
		await _net_halt # партию заканчивает _on_net_forfeit
	var kind: String = str(about["kind"])
	var value: Variant = entry.get("v")
	var fits: bool = str(entry.get("a", "")) == kind and int(entry.get("p", -2)) == who and (_is_cancel(value) \
		or options.any(func(o): return not o.get("disabled", false) and typeof(o["value"]) == typeof(value) and o["value"] == value))
	if not fits:
		if not entry.is_empty():
			_net_fail("партии разошлись: на вопрос «%s» игроку %d пришло %s" % [kind, who, entry], "online.desync")
		await _net_halt
	decision_log.add_answer(kind, who, value)
	return value

# Ход соперника: его действия приходят из сети по одному
func _net_take_command() -> void:
	if _net_waiting or net == null or not net_error.is_empty() or game_over or is_busy \
			or not _game_started or not _is_remote(current_turn):
		return
	_net_waiting = true
	var entry: Dictionary = await net.wait_entry(decision_log.entries.size())
	# пока открыто меню или окно, чужое действие подождёт
	while is_modal_open or _pause_menu_open or overlay_layer.get_child_count() > 0:
		await get_tree().process_frame
	_net_waiting = false
	if entry.is_empty() or str(entry.get("c", "")) == "forfeit": # пусто — обмен окончен; неявку обрабатывает _on_net_forfeit
		return
	if not entry.has("c") or str(entry.get("h", "")) != state_hash():
		_net_fail("партии разошлись: перед действием соперника %s состояние другое" % entry, "online.desync")
		return
	var command: Dictionary = entry.duplicate()
	command.erase("h")
	await _apply_command(command)

# Сервер дописал в партию победу по неявке или сдачу: партия окончена, все ждущие вопросы замирают
func _on_net_forfeit(entry: Dictionary) -> void:
	if game_over or not net_error.is_empty():
		return
	var loser: int = int(entry.get("p", -1))
	var why: String = str(entry.get("why", "silence"))
	if loser < 0 or loser >= players.size():
		return
	net_error = "forfeit" # так же, как остановка по ошибке: решения и окна больше ничего не пишут, но без сообщения об ошибке
	game_over = true
	_set_main_buttons_disabled(true)
	highlight_layer.clear()
	if is_modal_open:
		_modal_selected.emit("__cancel__") # открытое окно или выбор клетки закрываем: итог важнее
	var mine: bool = loser == net.player
	var key: String = "online.forfeit_%s_%s" % ["lose" if mine else "win", "left" if why == "left" else "silence"]
	var note: String = I18n.t(key) % (net.forfeit_after / 60) if key.ends_with("lose_silence") else I18n.t(key)
	print("ПОБЕДА ПО НЕЯВКЕ: проиграл игрок %d (%s)" % [loser + 1, why])
	_push_event(I18n.t("log.forfeit_%s" % ("left" if why == "left" else "silence")) % players[loser].display_name())
	_close_player_info()
	_close_cell_popover()
	_show_victory(players[1 - loser], note)
	_prepare_turn_ui()

# Узкая полоса сверху: «нет связи» или «соперник не на связи, победа через…»; обновляется дважды в секунду
func _build_net_banner() -> void:
	if _net_banner != null:
		return
	_net_banner = UITheme.make_label("", 26, UITheme.PARCHMENT)
	_net_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_net_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_net_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_net_banner.offset_top = 238.0
	_net_banner.offset_bottom = 294.0
	_net_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_net_banner.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.SLATE_DARK, 0.92), UITheme.GOLD, 3, 10, Vector4(24, 10, 24, 10)))
	_net_banner.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	_net_banner.visible = false
	hud_layer.add_child(_net_banner)
	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.ignore_time_scale = true
	timer.timeout.connect(_refresh_net_banner)
	_net_banner.add_child(timer)
	timer.start()

func _refresh_net_banner() -> void:
	if _net_banner == null or net == null:
		return
	var text: String = _net_status_text()
	_net_banner.visible = not text.is_empty() and not game_over
	_net_banner.text = text

# Что сказать игроку о связи; пусто — всё хорошо
func _net_status_text() -> String:
	if net.offline_seconds() >= 4.0:
		return I18n.t("online.offline")
	var silent: float = net.silent_now()
	if silent >= NET_SILENT_NOTICE:
		var left: int = maxi(0, int(ceil(float(net.forfeit_after) - silent)))
		return I18n.t("online.peer_silent") % ("%d:%02d" % [left / 60, left % 60])
	return ""

# Подтверждение выхода из сетевой партии: выход — это сдача
func _confirm_online_leave() -> bool:
	var was_modal: bool = is_modal_open
	is_modal_open = true
	var ok: bool = await UITheme.confirm(overlay_layer, I18n.t("online.leave_title"), I18n.t("online.leave_text") % (net.forfeit_after / 60), I18n.t("online.leave_yes"), I18n.t("online.leave_no"))
	is_modal_open = was_modal
	return ok

# Продолжать нельзя: показываем причину и отпускаем только в меню
func _net_fail(log_text: String, message_key: String) -> void:
	if not net_error.is_empty():
		return
	OnlineSave.delete() # продолжать нечего: возвращаться в эту партию больше не из чего
	net_error = log_text
	print("СЕТЬ: " + log_text)
	_set_main_buttons_disabled(true)
	await _ask_modal(I18n.t("online.stopped"), I18n.t(message_key), [{"label": I18n.t("victory.menu"), "value": "menu"}])
	_on_draft_menu_pressed()

# --- НОВАЯ ПАРТИЯ И ДРАФТ ---
func start_new_game(auto_draft: bool = false) -> void:
	_turn_zoom_depth = 0
	_turn_zoom_focus.clear()
	_reset_turn_zoom(false)
	game_over = false
	_game_started = false
	victory_overlay.visible = false
	is_busy = true
	current_turn = 0
	turn_count = 0
	event_log.clear()
	_reset_match_stats()
	_reset_turn_state()
	_reset_onboarding()
	recent_events.clear()
	_refresh_event_feed()
	status_label.text = ""
	highlight_layer.clear()
	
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
	_seed_game(next_seed if next_seed != 0 else _random_seed())
	next_seed = 0
	rng_rules.shuffle(candidates)
	
	players = [
		PlayerState.new(candidates[0]["name"] + " Л", "left", candidates[0]["sprite"], left_route, Vector2(-TOKEN_SPREAD, 0)),
		PlayerState.new(candidates[1]["name"] + " П", "right", candidates[1]["sprite"], right_route, Vector2(TOKEN_SPREAD, 0))
	]
	
	for p in players:
		p.sprite.global_position = p.route[0] + p.offset
		_make_actor(p)
	players[1].is_ai = (game_mode == "ai") # человек — игрок 1, бот — игрок 2
	
	decision_log.clear()
	_auto_draft = auto_draft or is_auto_test
	var mode_name: String = {"ai": "против ИИ", "online": "по сети"}.get(game_mode, "2 игрока")
	print("=== НОВАЯ ПАРТИЯ №%d (%s) ===" % [game_seed, mode_name])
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
			var hid: String = rng_rules.pick(free_heroes)
			_assign_hero(players[i], hid)
			free_heroes.erase(hid)
			continue
		
		var opts: Array = []
		if i == 0 and net == null: # в сети каждый выбирает только за себя
			opts.append({"label": I18n.t("draft.random"), "value": "__random_all__"})
		for hid in free_heroes:
			opts.append({
				"label": "%s — «%s»\n%s" % [GameData.hero_name(hid), GameData.hero_ability(hid), GameData.hero_desc(hid)],
				"value": hid,
				"card": _hero_card(hid)
			})
		
		var chosen = await _decide({"kind": "hero"}, I18n.t("draft.hero_title") % I18n.player_name(players[i].base_name), I18n.t("draft.hero_desc"), opts, i,
			null, I18n.t("draft.player_line") % [i + 1, I18n.player_name(players[i].base_name)])
		if chosen == "__random_all__":
			quick_random = true
			var hid: String = rng_rules.pick(free_heroes)
			_assign_hero(players[i], hid)
			free_heroes.erase(hid)
		else:
			_assign_hero(players[i], chosen)
			free_heroes.erase(chosen)
	
	# 2. Выбор 1 стартового артефакта каждому игроку
	for i in players.size():
		if quick_random and not players[i].is_ai:
			var aid: String = rng_rules.pick(_artifact_pool(false))
			available_artifacts.erase(aid)
			_give_artifact(i, aid)
			print("Старт: %s получил «%s»" % [players[i].display_name(), GameData.ARTIFACTS[aid]["name"]])
		else:
			await _grant_artifact_choice(i, I18n.t("draft.artifact_title") % players[i].display_name(), true)

func _assign_hero(p: PlayerState, hid: String) -> void:
	p.hero_id = hid
	p.hero_uses = GameData.HEROES[hid]["uses"]
	print("Герой: %s -> %s" % [p.base_name, GameData.HEROES[hid]["name"]])
	if p.actor != null:
		p.actor.configure(hid, _token_color(p), p.sprite.texture)

# Живой герой на месте старой фишки: Sprite2D остаётся невидимым якорем позиции и раскладки пары
func _make_actor(p: PlayerState) -> void:
	if p.actor == null or not is_instance_valid(p.actor):
		var existing: Node = p.sprite.get_parent().get_node_or_null("Hero_" + p.sprite.name) # партия перезапущена или восстановлена
		if existing is HeroActor:
			p.actor = existing
		else:
			p.actor = HeroActor.new()
			p.actor.name = "Hero_" + p.sprite.name
			p.sprite.get_parent().add_child(p.actor)
	p.sprite.visible = false
	p.actor.reset_pose()
	p.actor.configure(p.hero_id, _token_color(p), p.sprite.texture)
	p.actor.global_position = p.sprite.global_position + p.sprite.offset * p.sprite.scale

# Каждый кадр: актёр стоит там, где визуальный центр фишки; статусы и режим быстрой игры
func _sync_actors() -> void:
	var fast: bool = _fast_mode()
	if world_animator != null:
		world_animator.fast_mode = fast
	if fx != null:
		fx.fast_mode = fast
	if dice_overlay != null:
		dice_overlay.fast_mode = fast
	for i in players.size():
		var p: PlayerState = players[i]
		if p.actor == null or not is_instance_valid(p.actor):
			continue
		p.actor.fast_mode = fast
		p.actor.show_ground_ring = true
		p.actor.global_position = p.sprite.global_position + p.sprite.offset * p.sprite.scale
		p.actor.set_pair_offset(Vector2.ZERO, p.sprite.scale.x / _token_scale.x, true)
		p.actor.set_statuses(p.shield_active, p.skip_turns > 0, p.guard_active, p.shadow_active,
			i == current_turn and not game_over and not _in_draft)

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
	if _turn_zoom_depth == 0 and _turn_zoom_active and not _turn_executing:
		_reset_turn_zoom(false) # в покое камера на обычном виде карты
	if game_over:
		hud.set_roll_mode(false)
		hud.set_roll_text(I18n.t("hud.again"))
		hud.set_turn_status(I18n.t("hud.over"), turn_count)
		roll_button.disabled = is_auto_test or net != null # реванша по сети пока нет
		if net != null:
			hud.set_roll_text(I18n.t("hud.over"))
		auto_test_button.disabled = net != null
		highlight_layer.clear()
		_set_end_turn_highlight(false)
		_close_onboarding()
		return
	
	var p: PlayerState = players[current_turn]
	var post: bool = turn_phase == TurnPhase.POST_MOVE
	var remote: bool = _is_remote(current_turn)
	_set_main_buttons_disabled(is_auto_test or replay != null or p.is_ai or remote)
	auto_test_button.disabled = p.is_ai or net != null
	if _follow_enabled():
		_view_zone(_zone_of(p.step))
	_autosave()
	_sync_turn_timer()
	
	_refresh_hero_slots()
	_refresh_turn_texts()
	
	_set_end_turn_highlight(post and not p.is_ai and not remote and not is_auto_test and not _has_post_move_actions(current_turn))
	_refresh_passive_highlights()
	_update_onboarding()
	
	if is_auto_test or replay != null: # ходы ведёт _run_auto_test или replay_record
		return
	if remote:
		_net_take_command.call_deferred()
	elif p.is_ai: # ход ИИ начинается сам
		_ai_take_turn.call_deferred()
	elif not post and p.skip_turns > 0 and not _auto_skip_running:
		_set_main_buttons_disabled(true)
		hud.set_roll_text(I18n.t("hud.skipping"))
		_auto_skip_running = true
		_auto_skip_turn.call_deferred()

# Шапка, кнопка броска и плашка событий для идущего хода
func _refresh_turn_texts() -> void:
	var p: PlayerState = players[current_turn]
	var post: bool = turn_phase == TurnPhase.POST_MOVE
	var turn_title: String = I18n.t("hud.turn_of") % p.display_name()
	if game_mode == "ai":
		turn_title = I18n.t("hud.ai_turn") if p.is_ai else I18n.t("hud.your_turn")
	elif net != null:
		turn_title = I18n.t("hud.opp_turn") if _is_remote(current_turn) else I18n.t("hud.your_turn")
	hud.set_turn_status(turn_title, _turn_number())

	hud.set_roll_mode(post)
	if _is_remote(current_turn):
		hud.set_roll_text(I18n.t("online.waiting"))
	elif post:
		hud.set_roll_text(I18n.t("hud.end_turn"))
	else:
		hud.set_roll_text(I18n.t("hud.skipping") if p.skip_turns > 0 else I18n.t("hud.roll"))

	# Плашка показывает последнее событие; приглашение к ходу — только пока лента пуста
	if recent_events.is_empty():
		status_label.text = I18n.t("hud.status") % [p.display_name(), p.step]
	else:
		status_label.text = recent_events.back()["text"]

# Смена языка во время партии (из настроек в меню паузы). Уже записанные события ленты остаются как были.
func _on_language_changed(_lang: String) -> void:
	hud.apply_language()
	for node in find_children("*", "", true, false):
		if node.has_meta("i18n_key"):
			node.set("text", I18n.t(node.get_meta("i18n_key")))
	auto_test_button.text = I18n.t("dev.stop" if is_auto_test else "dev.autotest")
	start_mark.refresh()
	_close_player_info()
	_close_cell_popover()
	if players.size() < 2:
		return
	_refresh_hero_slots()
	_refresh_event_feed()
	if game_over:
		hud.set_roll_text(I18n.t("hud.again"))
		hud.set_turn_status(I18n.t("hud.over"), turn_count)
		var shown: bool = victory_overlay.visible
		for p in players:
			if p.step >= p.route.size() - 1:
				_show_victory(p)
		victory_overlay.visible = shown
	elif _game_started:
		_refresh_turn_texts()
		status_label.text = I18n.t("hud.status") % [players[current_turn].display_name(), players[current_turn].step]
	if _onboarding_popup != null:
		var step: String = _onboarding_step
		_close_onboarding()
		_onboarding_seen.erase(step)
		_show_onboarding(step, I18n.t(ONBOARDING_STEPS[step][0]), I18n.t(ONBOARDING_STEPS[step][1]))

# Пропускаемый ход человека проходит сам после короткой паузы
func _auto_skip_turn() -> void:
	var idx: int = current_turn
	var p: PlayerState = players[idx]
	if game_over or is_auto_test or is_busy or is_modal_open or _timeout_pending or p.is_ai \
			or turn_phase != TurnPhase.PRE_ROLL or p.skip_turns <= 0:
		_auto_skip_running = false
		return
	is_busy = true
	_push_event(I18n.t("log.skips") % [p.display_name(), p.skip_turns - 1])
	var turn_before: int = turn_count
	await _show_skip_toast(p)
	_auto_skip_running = false
	if turn_before != turn_count or idx != current_turn or p != players[idx]:
		return # партию успели перезапустить
	_skip_announced = true
	await do_command({"c": "turn"})

# Заметный неблокирующий баннер «пропускает ход» по центру карты (~1 с); в быстром режиме без задержек
func _show_skip_toast(p: PlayerState) -> void:
	if _fast_mode() or hud == null:
		return
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.window_style())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var title := UITheme.make_label(I18n.t("toast.skips") % p.display_name(), 40, UITheme.GOLD_LIGHT, false)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	if p.skip_turns > 1:
		var sub := UITheme.make_label(I18n.t("toast.left") % (p.skip_turns - 1), 28, UITheme.PARCHMENT, false)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(sub)
	panel.modulate.a = 0.0
	var overlay: Control = hud.get_board_overlay()
	overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var tw := create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)
	tw.tween_interval(AUTO_SKIP_PAUSE - 0.4)
	tw.tween_property(panel, "modulate:a", 0.0, 0.2)
	await tw.finished
	if is_instance_valid(panel):
		panel.queue_free()

# Завершение хода: снять «Сторожевого пса» соперника и передать очередь
# Асинхронная: отложенная атака чудища может открыть окно реакции, на это время партия занята.
func _end_turn() -> void:
	_leave_onboarding()
	is_busy = true
	_set_main_buttons_disabled(true)
	if _monster_pending:
		_monster_pending = false
		var monster_id: String = GameData.monster_at(players[current_turn].step)
		if not monster_id.is_empty():
			await _begin_turn_zoom(current_turn)
			await _monster_attack(current_turn, monster_id)
			await _end_turn_zoom()
		else:
			_stat("lair_escape")
	var opp: PlayerState = players[1 - current_turn]
	opp.guard_active = false
	if not _skipped_turn:
		players[current_turn].voodoo = false # Кукла Вуду отработала весь этот ход (пропущенный ход её не тратит)
	_skipped_turn = false
	turn_phase = TurnPhase.PRE_ROLL
	_turn_executing = false
	_turn_timed_out = false
	_timeout_pending = false
	current_turn = 1 - current_turn
	is_busy = false
	_prepare_turn_ui()

func _reset_turn_state() -> void:
	_skipped_turn = false
	turn_phase = TurnPhase.PRE_ROLL
	_turn_executing = false
	_auto_skip_running = false
	_skip_announced = false
	_turn_timed_out = false
	_timeout_pending = false
	_monster_pending = false
	_turn_timer_key = ""
	_set_end_turn_highlight(false)

# Номер идущего хода: до броска он ещё не посчитан в turn_count
func _turn_number() -> int:
	return turn_count if _turn_executing or turn_phase == TurnPhase.POST_MOVE else turn_count + 1

# Есть ли после движения хоть один доступный артефакт или активная сила героя
func _has_post_move_actions(player_idx: int) -> bool:
	if _hero_power_block_reason(player_idx).is_empty():
		return true
	for aid in players[player_idx].artifacts:
		if _artifact_block_reason(player_idx, aid).is_empty():
			return true
	return false

func _set_end_turn_highlight(on: bool) -> void:
	if on == end_turn_highlighted:
		return
	end_turn_highlighted = on
	hud.set_end_turn_highlight(on, not _fast_mode())

# --- ОБРАБОТЧИКИ КНОПОК ---
func _on_roll_button_pressed() -> void:
	if is_auto_test or replay != null or is_busy or is_modal_open or (not game_over and players[current_turn].is_ai) \
			or (net != null and (game_over or _is_remote(current_turn))):
		return
	if game_over:
		await start_new_game(false)
		return
	if turn_phase == TurnPhase.POST_MOVE:
		await do_command({"c": "end"})
		return
	await do_command({"c": "turn"})

# Служебные кнопки (автотест) есть в редакторе и Debug-сборках, в Release скрыты
func _dev_tools_enabled() -> bool:
	return OS.is_debug_build() or OS.has_feature("editor")

func _on_auto_test_button_pressed() -> void:
	if not _dev_tools_enabled() or is_modal_open:
		return
	if is_auto_test:
		_stop_auto_test()
		return
	if is_busy:
		return
	
	is_auto_test = true
	Engine.time_scale = AUTO_TEST_SPEED
	auto_test_button.text = I18n.t("dev.stop")
	_set_main_buttons_disabled(true)
	
	if game_over:
		await start_new_game(true)
	elif turn_phase == TurnPhase.POST_MOVE:
		await do_command({"c": "end"})
	
	_run_auto_test()

func _run_auto_test() -> void:
	_auto_running = true
	while is_auto_test and not game_over:
		# Силу героя можно применить и в чужой ход, поэтому перед каждым ходом
		# каждый герой с доступной силой пробует её применить
		for i in players.size():
			if i == current_turn and players[i].skip_turns == 0 and rng_choices.chance(auto_defer_chance):
				continue # ходящий придержит силу до хода после движения
			is_busy = true
			await _auto_hero_power(i)
			is_busy = false
			if game_over or not is_auto_test:
				break
		if game_over or not is_auto_test:
			break

		is_busy = true
		await _auto_artifacts(current_turn)
		is_busy = false
		if game_over or not is_auto_test:
			break
		
		await do_command({"c": "turn"})
		if is_auto_test and not game_over:
			await get_tree().create_timer(0.35).timeout
	
	_auto_running = false
	_stop_auto_test()

# Бот автотеста применяет силу героя, если она доступна
func _auto_hero_power(idx: int) -> void:
	var use: bool = BotAI.should_use_hero(self, idx) if bot_smart else (_hero_power_block_reason(idx).is_empty() and rng_choices.chance(AUTO_TEST_HERO_CHANCE))
	if use:
		print("Автотест: %s применяет силу героя" % players[idx].display_name())
		await do_command({"c": "hero", "p": idx})

# Бот автотеста играет артефакты: умный — все подходящие, обычный — с шансом 40% один случайный.
# До броска часть придерживается (auto_defer_chance), чтобы прогоны проходили и ход после движения.
func _auto_artifacts(idx: int) -> void:
	var p: PlayerState = players[idx]
	var before_roll: bool = turn_phase == TurnPhase.PRE_ROLL
	if (before_roll and p.skip_turns > 0) or not (bot_smart or rng_choices.chance(0.4)):
		return
	var usable: Array = []
	if bot_smart:
		usable = BotAI.artifacts_to_play(self, idx)
	else:
		for aid in p.artifacts:
			if _artifact_block_reason(idx, aid).is_empty():
				usable.append(aid)
		if not usable.is_empty():
			usable = [rng_choices.pick(usable)]
	for aid in usable:
		if game_over or not is_auto_test:
			return
		if not (aid in p.artifacts) or not _artifact_block_reason(idx, aid).is_empty():
			continue
		if before_roll and rng_choices.chance(auto_defer_chance):
			continue
		await do_command({"c": "artifact", "p": idx, "id": aid})

# Ход после движения у бота автотеста (у человека это кнопки до «ЗАВЕРШИТЬ ХОД»)
func _auto_post_move(idx: int) -> void:
	await _auto_hero_power(idx)
	if not game_over and is_auto_test:
		await _auto_artifacts(idx)

func _stop_auto_test() -> void:
	is_auto_test = false
	_apply_anim_speed()
	auto_test_button.text = I18n.t("dev.start")
	# в окне после финиша автотеста статистика открывается сразу; прогонам без окна она не нужна
	if game_over and DisplayServer.get_name() != "headless":
		victory_overlay.visible = true
	if not is_busy and not is_modal_open:
		_prepare_turn_ui()

# --- КНОПКИ ГЕРОЕВ И ОКНО ГЕРОЯ ---
# Индекс игрока, идущего по ветке side ("left" / "right")
func _player_on_side(side: String) -> int:
	for i in players.size():
		if players[i].side == side:
			return i
	return -1

func _on_side_hero_pressed(side: String) -> void:
	_on_player_panel_pressed(_player_on_side(side))

# Свой ход человека — окно с действиями; соперник, ИИ, анимация или автопропуск — только просмотр
func _on_player_panel_pressed(player_idx: int) -> void:
	if player_idx < 0 or players.size() < 2 or players[player_idx].hero_id.is_empty():
		return
	if _intro_active or is_modal_open or victory_overlay.visible:
		return
	var can_act: bool = player_idx == current_turn and not players[player_idx].is_ai and not _is_remote(player_idx) \
		and not (is_busy or game_over or is_auto_test or replay != null or _auto_skip_running)
	if can_act:
		_open_hero_panel(player_idx)
	else:
		_show_player_info(player_idx)

# Единое окно ходящего героя: способность сверху, под ней артефакты на руках
func _open_hero_panel(player_idx: int) -> void:
	var p: PlayerState = players[player_idx]
	var power_note: String = _hero_power_block_reason(player_idx)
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
	for aid in p.artifacts:
		var title: String = _artifact_title(player_idx, aid)
		var note: String = _artifact_block_reason(player_idx, aid)
		var card: Dictionary = _artifact_card(aid, title, note.strip_edges())
		if note.is_empty():
			card["hint"] = _artifact_hint(player_idx, aid)
		opts.append({"label": "%s%s\n%s" % [title, note, GameData.artifact_desc(aid)],
			"value": aid, "disabled": not note.is_empty(), "card": card})
	opts.append({"label": I18n.t("ui.close"), "value": "__cancel__"})

	# use_grid = false: это не выбор клетки, кнопки обзора поля здесь не нужны
	var chosen = await _ask_modal(p.display_name(), I18n.t("hero.window_desc"), opts, false, player_idx)
	if _is_cancel(chosen):
		_prepare_turn_ui()
		return

	is_busy = true
	if chosen == "__hero__":
		await do_command({"c": "hero", "p": player_idx})
	else:
		await do_command({"c": "artifact", "p": player_idx, "id": chosen})
	is_busy = false
	_prepare_turn_ui()

# Нижние кнопки героев и верхний медальон хода
func _refresh_hero_slots() -> void:
	if players.size() < 2:
		return
	var sig: String = "%d|%s" % [current_turn, game_over]
	for p in players:
		sig += "|%s,%s,%s,%d,%s" % [p.side, p.base_name, p.hero_id, p.artifacts.size(), I18n.locale()]
	if sig == _slot_sig:
		return
	_slot_sig = sig
	for i in players.size():
		var p: PlayerState = players[i]
		var texture: Texture2D = null
		var initial: String = ""
		if not p.hero_id.is_empty():
			texture = ArtAssets.hero_portrait(p.hero_id)
			initial = String(GameData.hero_short(p.hero_id)).left(1)
		var active: bool = i == current_turn and not game_over
		hud.set_hero_slot(p.side == "left", texture, initial, _token_color(p), p.artifacts.size(), active)
		if i == current_turn:
			hud.set_avatar(texture, initial, _token_color(p))

# Артефакты, доступные для выбора: «подземные» открываются только с Портала и в Подземелье
func _artifact_pool(allow_dungeon: bool) -> Array[String]:
	var pool: Array[String] = []
	for aid in available_artifacts:
		if allow_dungeon or not bool(GameData.ARTIFACTS[aid].get("dungeon_only", false)):
			pool.append(aid)
	if pool.is_empty():
		pool = available_artifacts.duplicate() # страховка: все карты Горы разобраны
	return pool

func _grant_artifact_choice(player_idx: int, title: String, starter: bool = false, allow_dungeon: bool = false) -> void:
	# Пул не пополняется: взятый или сыгранный артефакт изъят до конца партии
	if available_artifacts.is_empty():
		_push_event(I18n.t("log.pool_empty"))
		await _wait_readable(0.8, _take_event_text())
		return
	
	var pool: Array[String] = _artifact_pool(allow_dungeon)
	var opts: Array = []
	for aid in pool:
		var a: Dictionary = GameData.ARTIFACTS[aid]
		opts.append({"label": "%s\n%s" % [GameData.artifact_name(aid), GameData.artifact_desc(aid)], "value": aid, "card": _artifact_card(aid, GameData.artifact_name(aid))})
	
	var desc: String = I18n.t("draft.pick_one")
	_starter_choice = starter and not is_auto_test and not _is_ai_player(player_idx) and not _is_remote(player_idx)
	if _starter_choice:
		var hero: String = players[player_idx].hero_id
		_starter_line = I18n.t("draft.player_line") % [player_idx + 1, GameData.hero_short(hero).get_slice(" (", 0)]
		_starter_portrait = ArtAssets.hero_portrait(hero)
	if _starter_choice and _onboarding_enabled():
		desc = I18n.t("draft.pick_start")
	var chosen = await _decide({"kind": "artifact"}, title, desc, opts, player_idx)
	_starter_choice = false
	draft_recommend_button.visible = false
	if chosen != null and chosen in pool:
		available_artifacts.erase(chosen)
		_give_artifact(player_idx, chosen)
		var aname: String = GameData.artifact_name(chosen)
		_push_event(I18n.t("log.got") % [players[player_idx].display_name(), aname])
		print("Артефакт: %s выбрал «%s»" % [players[player_idx].display_name(), aname])
		var event_text: String = _take_event_text()
		if not starter:
			await _wait_readable(0.7, event_text)
		else: # в драфте без паузы на чтение: следующее окно само показывает, чья очередь
			await _wait_readable(DRAFT_AI_PAUSE if _is_ai_player(player_idx) or _is_remote(player_idx) else DRAFT_PICK_PAUSE)

# Сыграть артефакт. Возвращает true, если артефакт разыгран (даже если его отменили реакцией).
func _use_artifact(player_idx: int, aid: String, reactive: bool = false) -> bool:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	var aname: String = GameData.artifact_name(aid)

	if not _artifact_block_reason(player_idx, aid, reactive).is_empty():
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
			chosen_val = await _decide_board({"kind": "param", "artifact": aid}, aname, I18n.t("choice.push_back") % opp.display_name(), opts, _move_highlights(opp_idx, moves, "enemy"), player_idx)
		"sword_of_honor":
			var opts := []
			var moves := []
			for n in range(1, 6):
				opts.append({"label": I18n.t("choice.fwd_n") % n, "value": n})
				moves.append({"value": n, "delta": n, "label": "+%d" % n})
			opts.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
			chosen_val = await _decide_board({"kind": "param", "artifact": aid}, aname, I18n.t("choice.own_fwd"), opts, _move_highlights(player_idx, moves, "self"), player_idx)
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
			chosen_val = await _decide_board({"kind": "param", "artifact": aid}, aname, question, opts, _move_highlights(player_idx if own else opp_idx, moves, "self" if own else "enemy"), player_idx)
		"fortune_mantle":
			var opts := []
			var moves := []
			for n in range(1, 7):
				opts.append({"label": I18n.t("choice.roll_n") % n, "value": n, "icon": load("res://assets/art/fx/fortune_mantle/art/face_%d.png" % n)})
				moves.append({"value": n, "delta": maxi(0, n + p.dice_modifier), "label": str(n)})
			opts.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
			chosen_val = await _decide_board({"kind": "param", "artifact": aid}, aname, I18n.t("choice.roll_pick"), opts, _move_highlights(player_idx, moves, "self"), player_idx)
		"poison_arrow":
			# предпросмотр с подтверждением нужен только человеку: боты отвечают «да» сразу
			var opts := [{"label": I18n.t("choice.confirm3"), "value": 3}, {"label": I18n.t("ui.cancel"), "value": "__cancel__"}]
			chosen_val = await _decide_board({"kind": "param", "artifact": aid, "auto": 3, "ai": 3}, aname, I18n.t("choice.poison") % opp.display_name(), opts,
				_move_highlights(player_idx, [{"value": 3, "delta": 3, "label": "+3"}], "self"), player_idx)
		"clan_harpoon":
			# предпросмотр обмена с подтверждением нужен только человеку: боты отвечают «да» сразу
			var swap_opts := [{"label": I18n.t("choice.confirm_swap"), "value": 1}, {"label": I18n.t("ui.cancel"), "value": "__cancel__"}]
			var swap_marks: Array = _move_highlights(player_idx, [{"value": 1, "delta": opp.step - p.step, "label": "↔"}], "self") \
				+ _move_highlights(opp_idx, [{"value": 1, "delta": p.step - opp.step, "label": "↔"}], "enemy")
			chosen_val = await _decide_board({"kind": "param", "artifact": aid, "auto": 1, "ai": 1}, aname,
				I18n.t("choice.swap") % [opp.display_name(), opp.step], swap_opts, swap_marks, player_idx)
		"joker_trap":
			for slot in range(1, 3):
				var picked = await _pick_trap_cell(player_idx, "%s (%d/2)" % [aname, slot], I18n.t("choice.shared_cell"), GameData.SHARED_START, picked_cells)
				if _is_cancel(picked):
					return false
				picked_cells.append(int(picked))
	if aid in ["diamond_arrow", "sword_of_honor", "lords_mark", "portal_scroll", "fortune_mantle"] and _is_cancel(chosen_val):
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
	_stat("artifact:" + aid)
	if turn_phase == TurnPhase.POST_MOVE:
		_stat("post_move_artifact")
	_log_event("used", player_idx, aid)
	_count_stat("artifacts_used", player_idx)
	_push_event(I18n.t("log.uses") % [p.display_name(), aname])
	p.actor.play_cast()
	if aid == "poison_arrow": # у стрелы и метки свои эффекты
		_fx_projectile(player_idx, opp_idx, Color("#9FE870"))
	
	# 3) реакция соперника (Жезл чёрного короля / Щит героя) может отменить действие
	if await _artifact_negated(player_idx, aid):
		return true
	
	# 4) эффект
	match aid:
		"diamond_arrow":
			if _fast_mode():
				opp.actor.play_hit()
			_push_event(I18n.t("log.art_back") % [aname, opp.display_name(), chosen_val])
			await _wait_readable(0.7, _take_event_text())
			_move_effect = aid
			await _move_player_to(opp_idx, opp.step - int(chosen_val))
			_move_effect = ""
		"sword_of_honor":
			_push_event(I18n.t("log.art_fwd") % [aname, p.display_name(), chosen_val])
			await _wait_readable(0.7, _take_event_text())
			_move_effect = "sword_of_honor"
			await _move_player_to(player_idx, p.step + int(chosen_val))
			_move_effect = ""
		"lords_mark":
			var delta: int = int(chosen_val)
			_push_event(I18n.t("log.art_shift") % [aname, opp.display_name(), delta])
			await _wait_readable(0.7, _take_event_text())
			_move_effect = aid
			await _move_player_to(opp_idx, opp.step + delta)
			_move_effect = ""
		"portal_scroll":
			var delta: int = int(chosen_val)
			_push_event(I18n.t("log.art_shift") % [aname, p.display_name(), delta])
			await _wait_readable(0.7, _take_event_text())
			_move_effect = aid
			await _move_player_to(player_idx, p.step + delta)
			_move_effect = ""
		"poison_arrow":
			opp.actor.play_hit(true)
			opp.skip_turns += 1
			_push_event(I18n.t("log.art_poison") % [aname, p.display_name(), opp.display_name()])
			await _wait_readable(0.8, _take_event_text())
			await _move_player_to(player_idx, p.step + 3)
		"pathfinder_boots":
			p.dice_modifier += 1
			_push_event(I18n.t("log.art_plus") % [aname, p.display_name()])
			await _wait_readable(0.9, _take_event_text())
		"sorcery_curse":
			opp.dice_modifier -= 1
			_push_event(I18n.t("log.art_minus") % [aname, opp.display_name()])
			await _wait_readable(0.9, _take_event_text())
		"crown_of_power":
			opp.skip_turns += 2
			_push_event(I18n.t("log.art_skip2") % [aname, opp.display_name()])
			await _wait_readable(0.9, _take_event_text())
		"silence_sphere":
			turn_cancelled = true
			_push_event(I18n.t("log.art_cancel") % [aname, opp.display_name()])
			await _wait_readable(0.9, _take_event_text())
		"hero_shield":
			p.shield_active = true
			_push_event(I18n.t("log.art_shield") % [aname, p.display_name()])
			await _wait_readable(0.9, _take_event_text())
		"fortune_mantle":
			p.fixed_roll = int(chosen_val)
			_push_event(I18n.t("log.art_fixed") % [aname, p.fixed_roll])
			await _play_mantle(p.fixed_roll)
			await _wait_readable(0.8, _take_event_text())
		"double_dragon":
			p.double_next_roll = true
			_push_event(I18n.t("log.art_double") % [aname, p.display_name()])
			await _wait_readable(0.8, _take_event_text())
		"spellbook":
			p.advantage_next_roll = true
			_push_event(I18n.t("log.art_advantage") % [aname, p.display_name()])
			await _wait_readable(0.8, _take_event_text())
		"dream_scepter":
			opp.skip_turns += 3
			_push_event(I18n.t("log.art_skip3") % [aname, opp.display_name()])
			await _wait_readable(0.9, _take_event_text())
		"joker_trap":
			for c in picked_cells:
				_spawn_trap(c, player_idx, "joker")
			_push_event(I18n.t("log.art_traps") % [aname, picked_cells[0], picked_cells[1]])
			print("Ловушки Джокера: клетки %s" % [str(picked_cells)])
			await _wait_readable(0.9, _take_event_text())
		"voodoo_doll":
			opp.voodoo = true
			opp.actor.play_hit(true)
			if not _fast_mode():
				fx.flash(opp.route[opp.step], Color("#B06CD8"), 40.0, 0.5)
			_push_event(I18n.t("log.art_voodoo") % [aname, opp.display_name()])
			print("Кукла Вуду: %s не сможет играть артефакты в свой следующий ход" % opp.display_name())
			await _wait_readable(0.9, _take_event_text())
		"clan_harpoon":
			_push_event(I18n.t("log.art_swap") % [aname, p.display_name(), opp.display_name()])
			await _wait_readable(0.7, _take_event_text())
			await _swap_places(player_idx)
		"chief_talisman":
			var mid: String = GameData.monster_near(opp.step)
			if not mid.is_empty():
				var m: Dictionary = GameData.MONSTERS[mid]
				opp.skip_turns += int(m["skip"])
				_push_event(I18n.t("log.art_talisman") % [aname, GameData.monster_name(mid), opp.display_name(), m["skip"]])
				print("Талисман вождя: %s +%d пропуск(а) от «%s»" % [opp.display_name(), m["skip"], m["name"]])
				await _wait_readable(0.9, _take_event_text())
	return true

# --- СИЛЫ ГЕРОЕВ (МОЖНО В СВОЙ И В ЧУЖОЙ ХОД) ---
# Почему сила героя сейчас недоступна ("" — можно применять).
# Общая проверка для окна героя и для автотеста.
func _hero_power_block_reason(player_idx: int) -> String:
	var p: PlayerState = players[player_idx]
	if p.hero_uses <= 0:
		return I18n.t("block.spent")
	if p.hero_id == "fatih":
		return I18n.t("block.auto")
	# Активные способности — только в свой непропускаемый ход
	if player_idx != current_turn:
		return I18n.t("block.own_turn")
	if p.skip_turns > 0 and turn_phase == TurnPhase.PRE_ROLL:
		return I18n.t("block.skipping")
	# Дистанции считаются только на общем треке: ветки 0–31 у героев разные
	var dist := _shared_distance(player_idx)
	match p.hero_id:
		"jane":
			if dist < 0:
				return I18n.t("block.branches")
			if dist > 2:
				return I18n.t("block.dist2") % dist
		"chuck":
			if dist < 0:
				return I18n.t("block.branches")
			if dist < 1 or dist > 2:
				return I18n.t("block.dist12") % dist
	return ""

func _activate_hero_power(player_idx: int) -> void:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]

	if not _hero_power_block_reason(player_idx).is_empty():
		return
	if turn_phase == TurnPhase.POST_MOVE:
		_stat("post_move_hero")

	if p.hero_id != "skairon": # Скайрона можно отменить на выборе клеток
		_stat("hero:" + p.hero_id)
		_count_stat("hero_powers", player_idx)
		_log_event("hero", player_idx, p.hero_id)
		_push_event(I18n.t("log.uses") % [p.display_name(), GameData.hero_ability(p.hero_id)])
	p.actor.play_action()
	match p.hero_id:
		"charlie":
			p.hero_uses -= 1
			p.guard_active = true
			_push_event(I18n.t("log.guard") % p.display_name())
			print("Сила Чарли активирована на клетке %d" % p.step)
			await _wait_readable(1.0, _take_event_text())

		"jane":
			p.hero_uses -= 1
			if await _hero_negated(player_idx):
				return
			p.shadow_active = true
			_push_event(I18n.t("log.shadow_set") % [p.display_name(), opp.display_name()])
			print("Сила Джейн активирована (цель: %s)" % opp.display_name())
			await _wait_readable(1.0, _take_event_text())

		"chuck":
			var diff: int = opp.step - p.step
			p.hero_uses -= 1
			if await _hero_negated(player_idx):
				return
			var target_step: int = p.step + (3 if diff > 0 else -3)
			_push_event(I18n.t("log.roar") % [p.display_name(), opp.display_name(), clampi(target_step, 0, opp.route.size() - 1)])
			print("Сила Чака: %s (%d -> %d)" % [opp.display_name(), opp.step, target_step])
			if not _fast_mode():
				fx.ring(p.route[p.step], Color("#E5483A"), 70.0, 0.55)
			opp.actor.play_hit()
			await _wait_readable(0.8, _take_event_text())
			await _move_player_to(opp_idx, target_step)

		"skairon":
			var picked_cells: Array[int] = []
			for slot in range(1, 3):
				var chosen = await _pick_trap_cell(player_idx, I18n.t("choice.bones") % slot, I18n.t("choice.skeleton_cell"), 1, picked_cells)
				if _is_cancel(chosen):
					return
				picked_cells.append(int(chosen))

			p.hero_uses -= 1
			_stat("hero:skairon")
			_count_stat("hero_powers", player_idx)
			_log_event("hero", player_idx, "skairon")
			for c in picked_cells:
				_spawn_trap(c, player_idx, "skeleton")
			_push_event(I18n.t("log.skeletons") % [picked_cells[0], picked_cells[1]])
			print("Сила Скайрона: скелеты на клетках %s" % [str(picked_cells)])
			await _wait_readable(1.0, _take_event_text())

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

# Сработавший скелет исчезает с поля: живой скелет уходит в дым (despawn), в fast_mode узел удаляется сразу
func _remove_trap(trap: Dictionary) -> void:
	traps.erase(trap)
	var node: Node = trap["node"]
	if not is_instance_valid(node):
		return
	var a: AnimatedSprite2D = node.get_meta("anim") if node.has_meta("anim") else null
	if a != null and not _fast_mode() and a.sprite_frames.has_animation("despawn"):
		a.play("despawn")
		a.animation_finished.connect(node.queue_free)
		return
	node.queue_free()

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
		var shown_rolls: Array = [] # кубики для анимации
		var doubled: bool = false
		if is_turn_roll and p.fixed_roll > 0:
			raw = p.fixed_roll
			shown_rolls = [raw]
			p.fixed_roll = 0
			print("Мантия фортуны: %s назначил бросок %d" % [p.display_name(), raw])
		elif is_turn_roll and p.advantage_next_roll:
			p.advantage_next_roll = false
			var r1: int = _base_roll()
			var r2: int = _base_roll()
			raw = maxi(r1, r2)
			shown_rolls = [r1, r2]
			_push_event(I18n.t("log.spellbook") % [p.display_name(), r1, r2, raw])
			print("Книга заклинаний: %s (%d, %d -> %d)" % [p.display_name(), r1, r2, raw])
		else:
			raw = _base_roll()
			shown_rolls = [raw]
		var chosen_raw: int = raw
		if is_turn_roll and p.double_next_roll:
			p.double_next_roll = false
			doubled = true
			raw *= 2
			_push_event(I18n.t("log.double") % [p.display_name(), raw])
			print("Двойной дракон: %s удвоил бросок до %d" % [p.display_name(), raw])
		var result: int = maxi(0, raw + p.dice_modifier) # минимум после модификаторов — 0
		if is_turn_roll and dice_overlay != null:
			await dice_overlay.show_turn_roll(p.display_name(), _token_color(p), shown_rolls, chosen_raw, doubled, p.dice_modifier, result)

		# Проверка реактивной способности Фатиха у противника
		if opp.hero_id == "fatih" and opp.hero_uses > 0:
			var mod_note := I18n.t("modal.mod_note") % p.dice_modifier if p.dice_modifier != 0 else ""
			var opts := [
				{"label": I18n.t("modal.force_reroll") % opp.hero_uses, "value": true},
				{"label": I18n.t("modal.keep") % result, "value": false}
			]
			var ans = await _decide({"kind": "reroll", "result": result, "auto": result >= 5},
				I18n.t("modal.reroll_title") % opp.display_name(), I18n.t("modal.reroll_desc") % [p.display_name(), result, mod_note], opts, opp_idx)
			var reroll: bool = (ans == true)

			if reroll:
				opp.hero_uses -= 1
				if await _hero_negated(opp_idx):
					print("Переброс Фатиха отменён Щитом героя, остаётся %d" % result)
				else:
					_stat("hero:fatih")
					_count_stat("hero_powers", opp_idx)
					_log_event("hero", opp_idx, "fatih")
					_push_event(I18n.t("log.reroll") % result)
					opp.actor.play_action()
					print("Фатих заставил %s перебросить %d (ост. зарядов: %d)" % [p.display_name(), result, opp.hero_uses])
					await _wait_readable(0.7, _take_event_text())
					continue

		return result
	return 1

# Ход: бросок идёт на обычном виде карты, камера приближается к герою уже при движении (_move_player_to)
func _execute_turn() -> void:
	await _execute_turn_body()

func _execute_turn_body() -> void:
	var idx: int = current_turn
	var p: PlayerState = players[idx]
	_leave_onboarding()
	is_busy = true
	turn_count += 1
	_turn_executing = true
	_set_main_buttons_disabled(true)

	if p.skip_turns > 0:
		p.skip_turns -= 1
		_skipped_turn = true
		if _skip_announced:
			_skip_announced = false
		else:
			_push_event(I18n.t("log.skipped") % [p.display_name(), p.skip_turns])
		print("%s пропустил ход (осталось: %d)" % [p.display_name(), p.skip_turns])
		if is_auto_test:
			await get_tree().create_timer(0.45).timeout
		await _end_turn()
		return
	_skip_announced = false

	# Окно реакции соперника перед броском: Сфера безмолвия / Корона власти
	turn_cancelled = false
	await _turn_start_window(idx)
	if turn_cancelled:
		turn_cancelled = false
		_push_event(I18n.t("log.silence") % p.display_name())
		print("Сфера безмолвия: ход %s отменён" % p.display_name())
		await _wait_readable(0.6, _take_event_text())
		p.fixed_roll = 0
		p.double_next_roll = false
		p.advantage_next_roll = false
		_monster_pending = false # отменённый ход не заканчивается атакой чудища
		await _end_turn()
		return
	
	var dice: int = await _roll_dice_for(idx, true)
	var target_step: int = p.step + dice

	_push_event(I18n.t("log.rolled") % [p.display_name(), dice])
	print("%s бросил %d (%d -> %d)" % [p.display_name(), dice, p.step, mini(target_step, p.route.size() - 1)])

	if dice > 0:
		await _move_player_to(idx, target_step)
	else:
		# 0 шагов: герой стоит на месте, эффект клетки повторно не срабатывает
		_push_event(I18n.t("log.rolled0") % p.display_name())
		await _wait_readable(0.7, _take_event_text())

	if game_over:
		_turn_executing = false
		is_busy = false
		_prepare_turn_ui()
		return
	turn_phase = TurnPhase.POST_MOVE
	_turn_executing = false
	if replay != null: # дальше решает запись
		is_busy = false
		_prepare_turn_ui()
		return
	if _turn_timed_out: # время вышло: игра сама завершает ход — обычным действием, оно попадёт в запись
		await do_command({"c": "end"})
		return
	if is_auto_test:
		# боты цикла автотеста играют и ход после движения; сценарии завершают ход сразу
		if _auto_running:
			await _auto_post_move(idx)
			if game_over:
				is_busy = false
				_prepare_turn_ui()
				return
		if is_auto_test: # автотест могли остановить во время действий бота
			await do_command({"c": "end"})
			return
	if p.is_ai:
		await _ai_finish_turn()
		return
	is_busy = false
	_prepare_turn_ui()

# Куда на самом деле придёт герой: границы маршрута, портал и «Сторожевой пёс».
# Возвращает {step, via_portal, blocked}. Общий расчёт для движения и подсветки клеток.
func _resolve_destination(player_idx: int, new_step: int, is_teleport: bool = false) -> Dictionary:
	var p: PlayerState = players[player_idx]
	var opp: PlayerState = players[1 - player_idx]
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

	# «Сторожевой пёс» Чарли: вперёд (в т.ч. телепортом) нельзя пройти через его клетку
	# или встать на неё — остановка за 1 клетку до Чарли. Откат назад не блокируется.
	# Работает только когда Чарли стоит на общем треке (32+): личные ветки героев не пересекаются.
	var blocked: bool = false
	if opp.guard_active and opp.step >= GameData.SHARED_START and new_step > old_step \
			and old_step < opp.step and new_step >= opp.step:
		var stop_step: int = opp.step - 1
		# Перенос порталом на клетку Чарли разрешён: герой встаёт на 34 и дальше не идёт
		if via_portal and opp.step == GameData.PORTAL_TO:
			stop_step = GameData.PORTAL_TO
		new_step = stop_step
		blocked = true

	# Если Чарли не пустил даже на 33 (стоит на 33 или раньше), портал не пройден
	if via_portal and new_step < GameData.PORTAL_TO:
		via_portal = false
	return {"step": new_step, "via_portal": via_portal, "blocked": blocked}

func _move_player_to(player_idx: int, new_step: int, is_teleport: bool = false, chain_depth: int = 0) -> void:
	if game_over or chain_depth > MAX_CHAIN_DEPTH:
		return
	await _begin_turn_zoom(player_idx)
	await _move_player_body(player_idx, new_step, is_teleport, chain_depth)
	await _end_turn_zoom()

func _move_player_body(player_idx: int, new_step: int, is_teleport: bool = false, chain_depth: int = 0) -> void:
	if game_over or chain_depth > MAX_CHAIN_DEPTH:
		return

	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	var old_step: int = p.step
	var max_index: int = p.route.size() - 1
	var effect_id: String = _move_effect
	_move_effect = "" # цепочка клеток (телепорт, отбрасывание) идёт уже без эффекта артефакта
	var dest: Dictionary = _resolve_destination(player_idx, new_step, is_teleport)
	new_step = dest["step"]
	var via_portal: bool = dest["via_portal"]
	if dest["blocked"]:
		_push_event(I18n.t("log.stopped") % [p.display_name(), new_step])
		print("Чарли заблокировал проход %s на клетке %d" % [p.display_name(), new_step])
		if new_step != old_step:
			await get_tree().create_timer(0.4).timeout

	# Движения нет (0 шагов, полная блокировка, упор в границу) — эффект клетки повторно не срабатывает
	if new_step == old_step:
		return

	_push_event(I18n.t("log.moved") % [p.display_name(), old_step, new_step])

	if via_portal:
		# 1) дойти (или прыгнуть) до 33, 2) перенос на 34, 3) сразу выбор артефакта, 4) дошагать остаток
		_follow_move(p, GameData.PORTAL_FROM)
		if is_teleport:
			await _animate_jump(p, GameData.PORTAL_FROM)
		else:
			await _animate_walk(p, old_step, GameData.PORTAL_FROM)
		if not _fast_mode():
			fx.spiral(p.route[GameData.PORTAL_FROM], Color("#5FE8D6"))
		await p.actor.play_portal_out(p.route[GameData.PORTAL_FROM])
		_push_event(I18n.t("log.portal") % [p.display_name(), GameData.PORTAL_TO])
		print("Портал: %s (%d -> %d)" % [p.display_name(), GameData.PORTAL_FROM, GameData.PORTAL_TO])
		_stat("portal")
		await get_tree().create_timer(0.5).timeout
		if not _turn_zoom_active: # при приближении камеру ведёт слежение за героем
			_view_zone(ZONE_DUNGEON, p.route[GameData.PORTAL_TO], 1.0) # камера переезжает в Подземелье
		if _fast_mode():
			await _animate_jump(p, GameData.PORTAL_TO)
		else:
			p.sprite.global_position = p.route[GameData.PORTAL_TO] + p.offset
			await p.actor.play_portal_in(p.route[GameData.PORTAL_TO])
		p.step = GameData.PORTAL_TO
		await _grant_artifact_choice(player_idx, I18n.t("draft.portal_title") % [GameData.PORTAL_FROM, GameData.PORTAL_TO, p.display_name()], false, true)
		await _animate_walk(p, GameData.PORTAL_TO, new_step)
	elif is_teleport:
		_follow_move(p, new_step)
		await _animate_jump(p, new_step)
	else:
		_follow_move(p, new_step)
		if effect_id.is_empty() or _fast_mode():
			await _animate_walk(p, old_step, new_step)
		else:
			await _animate_artifact(effect_id, player_idx, old_step, new_step)

	p.step = new_step
	await _arrive_at_cell(player_idx, chain_depth)

# Всё, что происходит, когда герой встал на клетку p.step: победа, «Шаг в тени», ловушки, чудища, эффект клетки.
# Общая часть обычного движения и обмена местами («Гарпун клана Ветвей»).
func _arrive_at_cell(player_idx: int, chain_depth: int = 0) -> void:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	var max_index: int = p.route.size() - 1
	if p.king_attacked and GameData.monster_at(p.step) != "abyss_king":
		p.king_attacked = false # вышел за клетки логова: Король снова может напасть

	# Проверка победы
	if p.step >= max_index:
		game_over = true
		p.actor.play_cast()
		if not _fast_mode():
			fx.fireworks(p.route[max_index])
			if world_animator != null:
				world_animator.play_victory() # кубок вспыхивает; экран победы — после короткой паузы (тап пропускает)
				await _wait_readable(1.8)
		_push_event(I18n.t("log.won") % p.display_name())
		highlight_layer.clear()
		_close_player_info()
		_show_victory(p)
		# и под автотестом: сохранение могло остаться от ручной части той же партии
		if net == null:
			SaveManager.delete() # партия окончена — «Продолжить» больше не нужно
		print("ПОБЕДА: %s достиг клетки %d" % [p.display_name(), p.step])
		return

	# Срабатывание «Шага в тени» Джейн после перемещения цели
	if opp.shadow_active and p.step >= GameData.SHARED_START:
		opp.shadow_active = false
		var shadow_dest: int = maxi(0, p.step - 1)
		_push_event(I18n.t("log.shadow_move") % [opp.display_name(), shadow_dest])
		print("Джейн переносится вслед за %s на клетку %d" % [p.display_name(), shadow_dest])
		opp.actor.flash(Color("#3A1F5C"), 40.0, 0.45)
		await _wait_readable(0.6, _take_event_text())
		await _move_player_to(opp_idx, shadow_dest, true, chain_depth + 1)
		if game_over:
			return

	# Проверка скелетов Скайрона
	for trap in traps:
		if trap["cell"] == p.step and trap["owner"] != player_idx:
			_remove_trap(trap)
			_count_stat("traps_triggered", player_idx)
			if not _fast_mode():
				fx.flash(p.route[p.step], Color("#FF7A59") if trap["kind"] == "skeleton" else Color("#C58CFF"), 40.0, 0.4)
			p.actor.play_hit(trap["kind"] == "joker")
			if trap["kind"] == "joker":
				p.skip_turns += 2
				_push_event(I18n.t("log.joker") % [p.step, p.display_name()])
				print("Ловушка Джокера на %d: %s +2 пропуска" % [p.step, p.display_name()])
				await _wait_readable(0.8, _take_event_text())
				break # герой остаётся на клетке: эффекты клетки и чудища ниже тоже срабатывают
			_push_event(I18n.t("log.skeleton") % [p.step, p.display_name()])
			print("Скелет-ловушка на %d отбросил %s на -2" % [p.step, p.display_name()])
			await _wait_readable(0.75, _take_event_text())
			await _move_player_to(player_idx, p.step - 2, false, chain_depth + 1)
			return

	# Чудища: каждая остановка на клетке логова. Ходящий может уйти до конца хода (атака в _end_turn),
	# по не ходящему чудище бьёт сразу.
	var monster_id: String = GameData.monster_at(p.step)
	if not monster_id.is_empty():
		if GameData.MONSTERS[monster_id].get("once", false) and p.king_attacked:
			_push_event(I18n.t("log.lair_spent") % [p.step, GameData.monster_name(monster_id), p.display_name()])
			print("Логово «%s» (клетка %d): уже напал на %s, повторно не бьёт" % [GameData.MONSTERS[monster_id]["name"], p.step, p.display_name()])
			return
		if player_idx == current_turn:
			_monster_pending = true
			var m: Dictionary = GameData.MONSTERS[monster_id]
			_push_event(I18n.t("log.lair") % [p.step, GameData.monster_name(monster_id), m["skip"]])
			print("Логово «%s» (клетка %d): %s может уйти до конца хода" % [m["name"], p.step, p.display_name()])
		else:
			await _monster_attack(player_idx, monster_id)
		return

	await _resolve_cell_effect(player_idx, chain_depth)

# Плавная ходьба по клеткам от from_step до to_step (вперёд или назад)
func _animate_walk(p: PlayerState, from_step: int, to_step: int) -> void:
	if from_step == to_step:
		return
	if p.actor.has_blink_move():
		await _animate_blink(p, to_step)
		return
	if p.actor.has_leap_move():
		await _animate_leap(p, from_step, to_step)
		return
	var direction: int = 1 if to_step > from_step else -1
	if p.actor.has_flight_move():
		await _animate_flight(p, from_step, to_step, direction)
		return
	var tween := create_tween()
	var prev: int = from_step
	p.actor.play_run()
	for idx in range(from_step + direction, to_step + direction, direction):
		tween.tween_callback(_walk_step_fx.bind(p, p.route[prev], p.route[idx]))
		tween.tween_property(p.sprite, "global_position", p.route[idx] + p.offset, 0.16)
		prev = idx
	await tween.finished
	p.actor.play_idle()

# Перемещение артефактом с его эффектом: картинка своя, фишку по-прежнему двигает поле
func _animate_artifact(effect_id: String, player_idx: int, from_step: int, to_step: int) -> void:
	var p: PlayerState = players[player_idx]
	var direction: int = 1 if to_step > from_step else -1
	var cells: Array[Vector2] = []
	for i in range(from_step, to_step + direction, direction):
		cells.append(p.route[i])
	var heroes: Node = p.sprite.get_parent()
	match effect_id:
		"sword_of_honor":
			await _animate_sword(p, from_step, to_step)
		"diamond_arrow":
			var arrow := ArrowFX.new()
			var shooter: PlayerState = players[1 - player_idx]
			arrow.start(self, heroes, p.actor, cells, shooter.route[shooter.step])
			await arrow.until(ArrowFX.KNOCK_START)
			# откат: герой не разворачивается, подскакивает на каждой клетке
			for i in range(from_step + direction, to_step + direction, direction):
				p.actor.step_hop(ArrowFX.STEP)
				var tween := create_tween()
				tween.tween_property(p.sprite, "global_position", p.route[i] + p.offset, ArrowFX.STEP)
				await tween.finished
			if is_instance_valid(arrow):
				await arrow.wait_end()
			p.actor.play_idle()
		"lords_mark":
			var mark := MarkFX.new()
			mark.start(self, heroes, p.actor, cells, to_step - from_step)
			await mark.until(MarkFX.WALK_START)
			p.actor.play_run()
			p.actor.set_run_speed(0.65)
			var tween := create_tween()
			for i in range(1, cells.size()):
				var turn: float = cells[i].x - cells[i - 1].x
				if absf(turn) > 0.5:
					tween.tween_callback(p.actor.set_facing.bind(turn < 0.0))
				tween.tween_property(p.sprite, "global_position", cells[i] + p.offset, MarkFX.CELL_TIME)
			await tween.finished
			p.actor.play_idle()
			if is_instance_valid(mark):
				await mark.wait_end()
		"portal_scroll":
			var scroll := ScrollFX.new()
			scroll.start(self, heroes, p.actor, p.route[from_step], p.route[to_step], to_step - from_step)
			await scroll.until(ScrollFX.SWAP)
			p.sprite.global_position = p.route[to_step] + p.offset
			if is_instance_valid(scroll):
				await scroll.until(ScrollFX.LAND)
			_shake_camera(5.0)
			if is_instance_valid(scroll):
				await scroll.wait_end()
			p.actor.play_idle()
		_:
			await _animate_walk(p, from_step, to_step)

# «Щит героя» в деле: щит встаёт со стороны source. during — что происходит во время удара (выпад чудища)
func _play_shield(victim_idx: int, source: Vector2, with_arrow: bool, during: Callable = Callable()) -> void:
	if _fast_mode():
		if during.is_valid():
			await during.call()
		return
	var p: PlayerState = players[victim_idx]
	await _begin_turn_zoom(victim_idx)
	var shield := ShieldFX.new()
	shield.start(self, p.sprite.get_parent(), p.route[p.step], source, with_arrow)
	if during.is_valid():
		await shield.until(0.75)
		await during.call()
	if is_instance_valid(shield):
		await shield.wait_end()
	await _end_turn_zoom()

func _hero_cell(player_idx: int) -> Vector2:
	return players[player_idx].route[players[player_idx].step]

# «Мантия фортуны»: подтверждение выбранной грани посреди видимого поля
func _play_mantle(value: int) -> void:
	if _fast_mode():
		return
	var mantle := MantleFX.new()
	mantle.start(self, players[0].sprite.get_parent(), camera.get_screen_center_position(),
		board_viewport.size.x / camera.zoom.x, value)
	await mantle.wait_end()

# «Меч чести»: меч летит по клеткам впереди, герой идёт следом тем же маршрутом
func _animate_sword(p: PlayerState, from_step: int, to_step: int) -> void:
	var cells: Array[Vector2] = []
	for i in range(from_step, to_step + 1):
		cells.append(p.route[i])
	var effect := SwordFX.new()
	var heroes: Node = p.sprite.get_parent()
	effect.start(self, heroes.get_parent(), heroes, cells)
	var steps: int = to_step - from_step
	var step_time: float = (SwordFX.hero_arrive(steps) - SwordFX.HERO_START) / steps
	await get_tree().create_timer(SwordFX.HERO_START).timeout
	p.actor.play_run()
	var tween := create_tween()
	for idx in range(from_step + 1, to_step + 1):
		tween.tween_callback(_walk_step_fx.bind(p, p.route[idx - 1], p.route[idx]))
		tween.tween_property(p.sprite, "global_position", p.route[idx] + p.offset, step_time)
	await tween.finished
	p.actor.play_idle()
	if is_instance_valid(effect) and not effect.done:
		await effect.finished

# Полёт по маршруту: взлёт, плавный пролёт по клеткам без подскоков и пыли, посадка
func _animate_flight(p: PlayerState, from_step: int, to_step: int, direction: int) -> void:
	if _fast_mode():
		p.sprite.global_position = p.route[to_step] + p.offset
		return
	var first: Vector2 = p.route[from_step + direction]
	if absf(first.x - p.route[from_step].x) > 0.5:
		p.actor.set_facing(first.x < p.route[from_step].x)
	await p.actor.play_run_start()
	p.actor.play_run()
	var tween := create_tween()
	var prev: int = from_step
	for idx in range(from_step + direction, to_step + direction, direction):
		var a: Vector2 = p.route[prev]
		var b: Vector2 = p.route[idx]
		if absf(b.x - a.x) > 0.5:
			tween.tween_callback(p.actor.set_facing.bind(b.x < a.x))
		tween.tween_property(p.sprite, "global_position", b + p.offset, 0.16)
		prev = idx
	await tween.finished
	await p.actor.play_run_end()

# Героический прыжок (Лжеричард VII): дуга над маршрутом прямо к целевой клетке, удар меча — в миг приземления.
# Якорь скользит по самому маршруту (дробный индекс), поэтому карта и диорама показывают один и тот же прыжок;
# высоту дуги даёт подъём тела актёра, тень остаётся на земле.
func _animate_leap(p: PlayerState, from_step: int, to_step: int) -> void:
	var to: Vector2 = p.route[to_step] + p.offset
	if _fast_mode() or from_step == to_step:
		p.sprite.global_position = to
		return
	var cells: int = absi(to_step - from_step)
	var land: float = clampf(0.55 + 0.03 * cells, 0.55, 0.70) # миг приземления = кадр удара
	var take_off: float = land * 0.3 # присед перед прыжком (кадры 0–1)
	var peak: float = minf(16.0 + 3.0 * cells, 46.0)
	if absf(to.x - p.sprite.global_position.x) > 0.5:
		p.actor.set_facing(to.x < p.sprite.global_position.x)
	p.actor.play_leap(land)
	var tween := create_tween()
	tween.tween_interval(take_off)
	tween.tween_method(func(u: float):
		p.sprite.global_position = _route_point(p, lerpf(float(from_step), float(to_step), u)) + p.offset
		p.actor.set_leap_lift(4.0 * peak * u * (1.0 - u)), 0.0, 1.0, land - take_off)
	await tween.finished
	p.sprite.global_position = to
	p.actor.set_leap_lift(0.0)
	fx.ring(p.route[to_step], Color("#8FE3FF"), 60.0, 0.45) # ледяной удар меча
	_shake_camera(4.0)
	var guard: int = 0
	while p.actor.is_leaping() and guard < 120: # дожидаемся кадра «на колене»
		guard += 1
		await get_tree().process_frame

# Точка маршрута по дробному индексу (между соседними клетками — по прямой)
func _route_point(p: PlayerState, f: float) -> Vector2:
	var i: int = clampi(floori(f), 0, p.route.size() - 1)
	var j: int = mini(i + 1, p.route.size() - 1)
	return p.route[i].lerp(p.route[j], f - float(i))

# Дымовой телепорт: исчезнуть здесь, появиться сразу на финальной клетке
func _animate_blink(p: PlayerState, to_step: int) -> void:
	var to: Vector2 = p.route[to_step] + p.offset
	if _fast_mode():
		p.sprite.global_position = to
		return
	if absf(to.x - p.sprite.global_position.x) > 0.5:
		p.actor.set_facing(to.x < p.sprite.global_position.x)
	await p.actor.play_blink_out()
	p.sprite.global_position = to
	_sync_actors() # актёр скрыт и переезжает вместе с якорем; дым сразу вспыхивает на новой клетке
	await p.actor.play_blink_in()

# Один шаг: поворот по горизонтали, прыжок и облачко пыли под ногами
func _walk_step_fx(p: PlayerState, from: Vector2, to: Vector2) -> void:
	if to.x < from.x - 0.5:
		p.actor.set_facing(true)
	elif to.x > from.x + 0.5:
		p.actor.set_facing(false)
	p.actor.step_hop(0.16)
	if not _fast_mode():
		fx.dust(from)

# Прыжок на клетку (телепорт, портал): вспышка-дымок, перенос, вспышка на новом месте
func _animate_jump(p: PlayerState, to_step: int) -> void:
	if world_animator != null:
		world_animator.trigger_nearby(p.sprite.global_position)
	if p.actor.has_blink_move():
		await _animate_blink(p, to_step) # чистый телепорт, без пролёта спрайта по экрану
		return
	if p.actor.has_leap_move():
		await _animate_leap(p, p.step, to_step)
		return
	await p.actor.play_teleport_out()
	var tween := create_tween()
	tween.tween_property(p.sprite, "global_position", p.route[to_step] + p.offset, 0.35) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	await p.actor.play_teleport_in()

# «Гарпун клана Ветвей»: герои меняются клетками общего трека. Потом для каждого срабатывает всё, что бывает при остановке
# на клетке (ловушки, чудища, эффект клетки), сначала для того, кто сыграл артефакт. Обмен телепортом: порталом это не проход.
func _swap_places(player_idx: int) -> void:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	var a: int = p.step # клетка того, кто играет
	var b: int = opp.step # клетка соперника
	await _begin_turn_zoom(player_idx)
	_fx_projectile(player_idx, opp_idx, Color("#7FC36B"))
	# оба переходят одновременно: сначала свои движения, потом общее ожидание
	var pending: Array = [2]
	var done := func(): pending[0] -= 1
	var go_a := func():
		await _animate_jump(p, b)
		done.call()
	var go_b := func():
		await _animate_jump(opp, a)
		done.call()
	go_a.call()
	go_b.call()
	while pending[0] > 0:
		await get_tree().process_frame
	p.step = b
	opp.step = a
	_push_event(I18n.t("log.moved") % [p.display_name(), a, b])
	_push_event(I18n.t("log.moved") % [opp.display_name(), b, a])
	print("Гарпун: %s и %s меняются местами (%d <-> %d)" % [p.display_name(), opp.display_name(), a, b])
	await _arrive_at_cell(player_idx)
	# если эффекты клетки уже сдвинули соперника с места обмена (например, отбросили), второй раз ничего не срабатывает
	if not game_over and opp.step == a:
		await _arrive_at_cell(opp_idx)
	await _end_turn_zoom()

# Короткая тряска камеры при ударе чудища
func _shake_camera(strength: float = 7.0) -> void:
	if _fast_mode() or camera == null:
		return
	var tw := create_tween()
	for i in 5:
		tw.tween_property(camera, "offset", Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * (1.0 - i / 5.0), 0.04)
	tw.tween_property(camera, "offset", Vector2.ZERO, 0.04)

# Летящий световой снаряд от героя from_idx к герою to_idx
func _fx_projectile(from_idx: int, to_idx: int, color: Color) -> void:
	if _fast_mode():
		return
	fx.beam(players[from_idx].route[players[from_idx].step], players[to_idx].route[players[to_idx].step], color)

# Грозный выпад чудища в сторону клетки героя (покадровый attack или рывок статичной картинки)
func _fx_monster_lunge(monster_id: String, target_pos: Vector2) -> void:
	if _fast_mode() or world_animator == null:
		return
	await world_animator.play_monster_attack(monster_id, target_pos)

# Атака чудища по остановившемуся герою. Реакции: Щит героя (отражает), Шлем сомнений (на противника).
func _monster_attack(player_idx: int, monster_id: String) -> void:
	var p: PlayerState = players[player_idx]
	var opp: PlayerState = players[1 - player_idx]
	var m: Dictionary = GameData.MONSTERS[monster_id]
	var skip: int = int(m["skip"])

	_stat("monster:" + monster_id)
	if m.get("once", false):
		p.king_attacked = true # атака «потрачена», даже если её отразили или перенаправили
	var reaction: String = await _monster_window(player_idx, monster_id)
	if reaction == "negated":
		var lair: Variant = world_animator.monster_position(monster_id) if world_animator != null else null
		await _play_shield(player_idx, lair if lair != null else p.route[p.step] + Vector2(1, 0), false,
			_fx_monster_lunge.bind(monster_id, p.route[p.step]))
	else:
		await _fx_monster_lunge(monster_id, p.route[p.step])
	if reaction == "negated":
		_push_event(I18n.t("log.monster_blocked") % GameData.monster_name(monster_id))
		p.actor.flash(Color("#6FB7FF"), 44.0, 0.5)
		await _wait_readable(0.9, _take_event_text())
		return
	if reaction == "redirected":
		if not _fast_mode():
			fx.bolt(p.route[p.step], opp.route[opp.step], Color("#B58CFF"))
		opp.actor.play_hit(true)
		_count_stat("monster_hits", 1 - player_idx)
		opp.skip_turns += skip
		_push_event(I18n.t("log.lasso") % [GameData.monster_name(monster_id), opp.display_name(), skip])
		print("Шлем сомнений: «%s» перенаправлен на %s (+%d пропуск(а))" % [m["name"], opp.display_name(), skip])
		await _wait_readable(0.9, _take_event_text())
		return

	_count_stat("monster_hits", player_idx)
	p.skip_turns += skip
	p.actor.play_hit(true)
	_shake_camera()
	_push_event(I18n.t("log.monster_hit") % [p.step, GameData.monster_name(monster_id), p.display_name(), skip])
	print("Чудище «%s» (клетка %d): %s +%d пропуск(а)" % [m["name"], p.step, p.display_name(), skip])
	await _wait_readable(0.9, _take_event_text())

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
		await _grant_artifact_choice(player_idx, I18n.t("draft.cell_title") % [p.step, p.display_name()], false, p.step >= GameData.PORTAL_TO)
	
	if effect.has("skip"):
		var amount: int = effect["skip"]
		p.skip_turns += amount
		_push_event(I18n.t("log.cell_skip") % [p.step, p.display_name(), amount])
		print("Клетка %d: %s +%d пропуск(а)" % [p.step, p.display_name(), amount])
		await _wait_readable(0.9, _take_event_text())
		return
	
	if effect.has("teleport"):
		var dest: int = effect["teleport"]
		_push_event(I18n.t("log.cell_tp") % [p.step, p.display_name(), dest])
		print("Переход: %s (%d -> %d)" % [p.display_name(), p.step, dest])
		await _wait_readable(0.75, _take_event_text())
		await _move_player_to(player_idx, dest, true, chain_depth + 1)
		return
	
	if effect.has("push_enemy"):
		var steps_back: int = effect["push_enemy"]
		var opp_idx: int = 1 - player_idx
		var opp: PlayerState = players[opp_idx]
		if world_animator != null:
			world_animator.trigger_nearby(opp.route[opp.step])
			world_animator.on_hero_landed(p.step) # клетки 53 и 75: стреляет катапульта / баллиста (на остальных клетках ничего)
		_push_event(I18n.t("log.cell_push") % [p.step, opp.display_name(), steps_back])
		print("Отбрасывание: %s (кл. %d) толкает %s на -%d" % [p.display_name(), p.step, opp.display_name(), steps_back])
		await _wait_readable(0.8, _take_event_text())
		await _move_player_to(opp_idx, opp.step - steps_back, false, chain_depth + 1)
		return
	
	if effect.get("duel", false):
		await _run_duel(player_idx, false, chain_depth)

func _show_duel_dice(p_a: PlayerState, roll_a: int, p_b: PlayerState, roll_b: int, title: String = "") -> void:
	if dice_overlay != null:
		await dice_overlay.show_duel_roll(p_a.display_name(), _token_color(p_a), roll_a, p_b.display_name(), _token_color(p_b), roll_b, roll_a == roll_b, title)

func _run_duel(initiator_idx: int, is_richard_duel: bool = false, chain_depth: int = 0) -> void:
	var opp_idx: int = 1 - initiator_idx
	var p_a: PlayerState = players[initiator_idx]
	var p_b: PlayerState = players[opp_idx]
	var title := I18n.t("duel.faith_bang") if is_richard_duel else I18n.t("duel.clash_bang")
	
	_push_event(I18n.t("log.duel_roll") % title)
	print("=== %s (инициатор: %s) ===" % [title, p_a.display_name()])
	await _wait_readable(0.7, _take_event_text())
	
	var roll_a: int = await _roll_dice_for(initiator_idx)
	var roll_b: int = await _roll_dice_for(opp_idx)
	await _show_duel_dice(p_a, roll_a, p_b, roll_b, I18n.t("duel.faith") if is_richard_duel else I18n.t("duel.clash"))
	
	while roll_a == roll_b:
		_push_event(I18n.t("log.duel_tie") % [title, roll_a, roll_b])
		print("  Ничья %d : %d — переброс" % [roll_a, roll_b])
		await _wait_readable(0.75, _take_event_text())
		roll_a = await _roll_dice_for(initiator_idx)
		roll_b = await _roll_dice_for(opp_idx)
		await _show_duel_dice(p_a, roll_a, p_b, roll_b, I18n.t("duel.faith") if is_richard_duel else I18n.t("duel.clash"))
	
	var winner_idx: int = initiator_idx if roll_a > roll_b else opp_idx
	var loser_idx: int = opp_idx if roll_a > roll_b else initiator_idx
	var winner_roll: int = maxi(roll_a, roll_b)
	var loser_roll: int = mini(roll_a, roll_b)
	
	var win_move: int = 3 if is_richard_duel else winner_roll
	var lose_move: int = 3 if is_richard_duel else loser_roll
	
	_count_stat("duels_won", winner_idx)
	var winner: PlayerState = players[winner_idx]
	var loser: PlayerState = players[loser_idx]
	
	_push_event("%s %s (%d) > %s (%d)" % [title, winner.display_name(), winner_roll, loser.display_name(), loser_roll])
	print("  Итог: %s (+%d) победил %s (-%d)" % [winner.display_name(), win_move, loser.display_name(), lose_move])
	await _wait_readable(0.95, _take_event_text())
	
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
	var aname: String = GameData.artifact_name(aid)
	var p: PlayerState = players[player_idx]
	if p.artifact_charges.has(aid):
		return I18n.t("art.with_charges") % [aname, p.artifact_charges[aid]]
	return aname

# Почему артефакт сейчас нельзя сыграть ("" — можно). reactive = играется как реакция в чужой ход.
func _artifact_block_reason(player_idx: int, aid: String, reactive: bool = false) -> String:
	var p: PlayerState = players[player_idx]
	var opp: PlayerState = players[1 - player_idx]
	if not (aid in p.artifacts):
		return I18n.t("block.not_held")
	if _voodoo_blocks(player_idx):
		return I18n.t("block.voodoo")
	var uses: Array = GameData.ARTIFACTS[aid]["use"]
	if not reactive:
		if not ("turn" in uses):
			return I18n.t("block.later")
		if player_idx != current_turn:
			return I18n.t("block.own_turn")
		# в пропускаемый ход из своих артефактов играется только защитный «Щит героя» (Жезл чёрного короля и Шлем сомнений —
		# ответы, им пропуск не мешает); после движения пропуск, полученный в этом ходу, артефактам не мешает
		if p.skip_turns > 0 and turn_phase == TurnPhase.PRE_ROLL and aid != "hero_shield":
			return I18n.t("block.skipping")
	match aid:
		"double_dragon":
			if p.double_next_roll:
				return I18n.t("block.armed_m")
		"spellbook":
			if p.advantage_next_roll:
				return I18n.t("block.armed_f")
		"dream_scepter":
			var d := _shared_distance(player_idx)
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
			var hd := _shared_distance(player_idx)
			if hd < 1 or hd > 4:
				var now_h: String = I18n.t("block.diff_branches") if hd < 0 else I18n.t("block.now_n") % hd
				return I18n.t("block.dist4") % now_h
			if opp.guard_active and opp.step > p.step: # «Сторожевой пёс» не пускает вперёд, в том числе обменом
				return I18n.t("block.harpoon_guard")
	return ""

# Действует ли на игрока «Кукла Вуду»: только в его собственном настоящем ходу (пропускаемый ход не считается);
# в чужой ход, в том числе в ответ на артефакт или атаку, играть можно
func _voodoo_blocks(player_idx: int) -> bool:
	var p: PlayerState = players[player_idx]
	return p.voodoo and player_idx == current_turn and not (p.skip_turns > 0 and turn_phase == TurnPhase.PRE_ROLL)

# Ловушка на клетке маршрута противника. kind: "skeleton" (Скайрон) или "joker" (Ловушка Джокера).
func _spawn_trap(cell_idx: int, owner_idx: int, kind: String) -> void:
	var opp: PlayerState = players[1 - owner_idx]
	var marker := Node2D.new()
	marker.global_position = opp.route[cell_idx]
	marker.z_index = 1

	var skel: SpriteFrames = ArtAssets.skeleton_frames() if kind == "skeleton" else null
	if skel != null: # живой скелет из фиолетового дыма вместо значка
		var a := AnimatedSprite2D.new()
		a.name = "Skeleton"
		a.sprite_frames = skel
		a.centered = false
		a.scale = Vector2.ONE * SKELETON_MAP_SCALE
		a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		# ступни (90% кадра) чуть позади и правее центра клетки: герой, наступивший на клетку, стоит перед ним
		a.position = Vector2(14.0 - ArtAssets.FRAME_SIZE * 0.5 * SKELETON_MAP_SCALE, -6.0 - ArtAssets.FRAME_SIZE * 0.9 * SKELETON_MAP_SCALE)
		var spawning: bool = not _fast_mode() and skel.has_animation("spawn")
		a.play("spawn" if spawning else "idle")
		a.animation_finished.connect(func(): if a.animation == "spawn": a.play("idle"))
		marker.add_child(a)
		marker.set_meta("anim", a)
		skeleton_markers_root.add_child(marker)
		traps.append({"cell": cell_idx, "owner": owner_idx, "kind": kind, "node": marker})
		return

	var trap_tex: Texture2D = ArtAssets.world_texture("trap_skeleton.png" if kind == "skeleton" else "trap_joker.png")
	if trap_tex != null: # картинка Волны А3 вместо кружка с буквами
		var icon := Sprite2D.new()
		icon.texture = trap_tex
		icon.scale = Vector2.ONE * (34.0 / maxf(trap_tex.get_width(), trap_tex.get_height()))
		marker.add_child(icon)
		skeleton_markers_root.add_child(marker)
		traps.append({"cell": cell_idx, "owner": owner_idx, "kind": kind, "node": marker})
		return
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
	lbl.text = I18n.t("mark.skeleton") if kind == "skeleton" else I18n.t("mark.joker")
	lbl.set_meta("i18n_key", "mark.skeleton" if kind == "skeleton" else "mark.joker")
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

# Клетка 90 (Финиш): белый круг с ободом и подпись. Кубок — большой живой (DungeonObjects, Партия 21.12) стоит рядом;
# без его листов на круге рисуется маленький процедурный кубок
func _build_finish_marker() -> void:
	finish_marker = Node2D.new()
	finish_marker.name = "FinishMarker"
	finish_marker.z_index = 1
	finish_marker.global_position = path_shared_node.get_child(path_shared_node.get_child_count() - 1).global_position
	var big_cup: bool = ArtAssets.world_texture(DungeonObjects.CUP_FILE) != null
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
	if not big_cup:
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
	lbl.text = I18n.t("mark.finish")
	lbl.set_meta("i18n_key", "mark.finish")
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
	return rng_rules.range_i(1, 6)

# Убрать артефакт из руки (сыгран в ответ на событие)
func _consume_artifact(player_idx: int, aid: String) -> void:
	var p: PlayerState = players[player_idx]
	p.artifacts.erase(aid)
	p.artifact_charges.erase(aid)
	print("Применён артефакт: %s -> «%s»" % [p.display_name(), GameData.ARTIFACTS[aid]["name"]])
	_stat("artifact:" + aid)
	_log_event("used", player_idx, aid)
	_count_stat("artifacts_used", player_idx)

# Реакция на розыгрыш артефакта игроком actor_idx. Соперник может отменить действие
# «Жезлом чёрного короля» (любой артефакт) или «Щитом героя» (только направленный на него).
# Возвращает true, если действие артефакта отменено.
func _artifact_negated(actor_idx: int, aid: String) -> bool:
	var victim_idx: int = 1 - actor_idx
	var victim: PlayerState = players[victim_idx]
	var aname: String = GameData.artifact_name(aid)
	var directed: bool = GameData.ARTIFACTS[aid].get("targets", false)

	# Щит, включённый заранее, срабатывает сам, без окна
	if directed and victim.shield_active:
		victim.shield_active = false
		_push_event(I18n.t("log.shield_art") % aname)
		print("Щит героя (%s) отразил артефакт «%s»" % [victim.display_name(), aname])
		await _play_shield(victim_idx, _hero_cell(actor_idx), aid == "diamond_arrow")
		await _wait_readable(0.8, _take_event_text())
		return true

	var opts: Array = []
	if "black_king_rod" in victim.artifacts:
		opts.append({"label": I18n.t("react.rod") % aname, "value": "black_king_rod"})
	if directed and "hero_shield" in victim.artifacts:
		opts.append({"label": I18n.t("react.shield") % aname, "value": "hero_shield"})
	if opts.is_empty():
		return false
	opts.append({"label": I18n.t("react.pass"), "value": "__pass__"})

	var ans = await _decide({"kind": "reaction"}, I18n.t("react.title") % victim.display_name(),
		I18n.t("react.art_desc") % [players[actor_idx].display_name(), aname], opts, victim_idx)
	if ans == "black_king_rod" or ans == "hero_shield":
		_consume_artifact(victim_idx, ans)
		_push_event(I18n.t("log.cancelled") % [GameData.artifact_name(ans), aname])
		if ans == "hero_shield":
			await _play_shield(victim_idx, _hero_cell(actor_idx), aid == "diamond_arrow")
		await _wait_readable(0.8, _take_event_text())
		return true
	return false

# Реакция на способность героя hero_owner_idx, направленную на соперника: «Щит героя» отменяет её.
func _hero_negated(hero_owner_idx: int) -> bool:
	var victim_idx: int = 1 - hero_owner_idx
	var victim: PlayerState = players[victim_idx]
	var ability: String = GameData.hero_ability(players[hero_owner_idx].hero_id)

	if victim.shield_active:
		victim.shield_active = false
		_push_event(I18n.t("log.shield_art") % ability)
		print("Щит героя (%s) отразил способность «%s»" % [victim.display_name(), ability])
		await _play_shield(victim_idx, _hero_cell(hero_owner_idx), false)
		await _wait_readable(0.8, _take_event_text())
		return true
	if not ("hero_shield" in victim.artifacts):
		return false

	var opts: Array = [
		{"label": I18n.t("react.shield") % ability, "value": "hero_shield"},
		{"label": I18n.t("react.pass"), "value": "__pass__"},
	]
	var ans = await _decide({"kind": "reaction"}, I18n.t("react.title") % victim.display_name(),
		I18n.t("react.hero_desc") % [players[hero_owner_idx].display_name(), ability], opts, victim_idx)
	if ans == "hero_shield":
		_consume_artifact(victim_idx, "hero_shield")
		_push_event(I18n.t("log.shield_art") % ability)
		await _play_shield(victim_idx, _hero_cell(hero_owner_idx), false)
		await _wait_readable(0.8, _take_event_text())
		return true
	return false

# Реакция на атаку чудища по игроку victim_idx. Возвращает "negated" (Щит героя),
# "redirected" (Шлем сомнений) или "" (реакции нет).
func _monster_window(victim_idx: int, monster_id: String) -> String:
	var victim: PlayerState = players[victim_idx]
	var m: Dictionary = GameData.MONSTERS[monster_id]

	if victim.shield_active:
		victim.shield_active = false
		print("Щит героя (%s) отразил атаку чудища «%s»" % [victim.display_name(), m["name"]])
		return "negated"

	var opts: Array = []
	if _voodoo_blocks(victim_idx): # Кукла Вуду: в свой ход артефакты не играются, в том числе в ответ на удар чудища
		return ""
	if "hero_shield" in victim.artifacts:
		opts.append({"label": I18n.t("react.shield_monster"), "value": "hero_shield"})
	if "void_lasso" in victim.artifacts:
		opts.append({"label": I18n.t("react.lasso"), "value": "void_lasso"})
	if opts.is_empty():
		return ""
	opts.append({"label": I18n.t("react.pass"), "value": "__pass__"})

	var ans = await _decide({"kind": "reaction"}, I18n.t("react.title") % victim.display_name(),
		I18n.t("react.monster_desc") % [GameData.monster_name(monster_id), m["skip"]], opts, victim_idx, ArtAssets.monster_icon(monster_id))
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
				opts.append({"label": "%s\n%s" % [GameData.artifact_name(aid), GameData.artifact_desc(aid)], "value": aid, "card": _artifact_card(aid, GameData.artifact_name(aid))})
		if opts.is_empty():
			return
		opts.append({"label": I18n.t("react.pass"), "value": "__pass__"})

		var ans = await _decide({"kind": "reaction"}, I18n.t("react.title") % responder.display_name(),
			I18n.t("react.roll_desc") % players[roller_idx].display_name(), opts, responder_idx)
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
	return not force_cinematic and (is_auto_test or replay != null or DisplayServer.get_name() == "headless")

# --- ЧИТАЕМЫЕ ПАУЗЫ ---
# Пауза после события. С текстом длится не меньше clamp(1.4 + 0.022 * длина, 1.6, 2.8) с, чтобы сообщение успели прочитать.
# Тап, клик, Space или Enter завершают её сразу (первые 0.2 с — защита от двойного тапа). В _fast_mode() не ждёт.
func _wait_readable(seconds: float, text: String = "") -> void:
	if _fast_mode():
		return
	var need: float = seconds
	if not text.is_empty():
		need = maxf(seconds, clampf(1.4 + float(text.length()) * 0.022, 1.6, 2.8))
	_wait_skip = false
	_waiting_readable = true
	var t: float = 0.0
	while t < need and is_inside_tree():
		await get_tree().process_frame
		t += get_process_delta_time()
		if _wait_skip and t >= 0.2:
			break
		_wait_skip = _wait_skip and t >= 0.2
	_waiting_readable = false

# Текст последнего события, ещё не «отдежуренного» паузой (чтобы пауза после события учитывала его длину)
func _take_event_text() -> String:
	var t: String = _unread_event
	_unread_event = ""
	return t

func _zone_of(step: int) -> String:
	return ZONE_MOUNTAIN if step <= GameData.PORTAL_FROM else ZONE_DUNGEON

func _zone_title(step: int) -> String:
	return I18n.t("zone.mountain") if step <= GameData.PORTAL_FROM else I18n.t("zone.dungeon")

func _zone_rect(zone: String) -> Rect2:
	if zone == ZONE_MOUNTAIN:
		return Rect2(0, 0, WORLD_W, MOUNTAIN_H + START_OVERHANG)
	if zone == ZONE_DUNGEON:
		return Rect2(0, MOUNTAIN_H, WORLD_W, DUNGEON_H)
	return Rect2(0, 0, WORLD_W, TOTAL_H)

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
	if _turn_zoom_active:
		return # камера уже следит за героем (_update_turn_follow)
	if view_mode == ZONE_ALL or view_mode == ZONE_FREE or not _follow_enabled():
		return
	_view_zone(_zone_of(to_step), p.route[to_step], 0.5)

func _update_view_buttons() -> void:
	for zone in view_buttons.keys():
		view_buttons[zone].button_pressed = (zone == view_mode)

# Кнопки обзора видны только в окне выбора клетки; в обычной игре — «+»/«−», перетаскивание и Tab
func _refresh_view_ui() -> void:
	view_menu.visible = is_modal_open and modal_picks_cells
	_place_view_ui()

# Кнопки обзора стоят наверху, под вырезом экрана
func _place_view_ui() -> void:
	if view_menu == null or peek_back_button == null:
		return
	var screen: Vector2 = get_viewport_rect().size
	var safe: Vector4 = UITheme.safe_insets(self)
	view_menu.position = Vector2(safe.x + 20.0, safe.y + VIEW_GAP)
	view_menu.size = Vector2(screen.x - safe.x - safe.z - 40.0, VIEW_HEIGHT)
	peek_back_button.position = Vector2((screen.x - 600.0) / 2.0, safe.y + VIEW_HEIGHT + VIEW_GAP * 4.0)

func _on_view_button_pressed(zone: String) -> void:
	if is_modal_open and not modal_picks_cells:
		return
	_view_zone(zone)
	_peek_modal()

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
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 2:
				_pinch_start()
		else:
			_touches.erase(event.index)
			if _touches.size() < 2:
				_pinch_dist = 0.0
		return
	if event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 2 and _pinch_dist > 10.0:
			_pinch_update()
		return
	if _touches.size() >= 2 and (event is InputEventMouseButton or event is InputEventMouseMotion):
		return # эмулированная мышь не мешает жесту двумя пальцами
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_pos = event.position
			_press_moved = false
		elif not _press_moved and event.position.distance_to(_press_pos) < TAP_SLOP:
			if _board_choice.is_empty():
				_try_cell_tap(event.position)
			else:
				_try_board_pick(event.position)
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if event.position.distance_to(_press_pos) >= TAP_SLOP:
			_press_moved = true
		if _turn_zoom_active:
			return # пока идёт ход, ручной сдвиг камеры заблокирован
		if _cam_tween != null and _cam_tween.is_valid():
			_cam_tween.kill()
		var z: float = camera.zoom.x
		camera.position = _clamped_center(camera.position - event.relative / z, _zone_rect(ZONE_ALL), z)
		if view_mode != ZONE_FREE:
			view_mode = ZONE_FREE
			_update_view_buttons()

func _pinch_points() -> Array:
	var pts: Array = _touches.values()
	return [pts[0].distance_to(pts[1]), (pts[0] + pts[1]) / 2.0]

func _pinch_start() -> void:
	var pp: Array = _pinch_points()
	_pinch_dist = pp[0]
	_pinch_mid = pp[1]
	_dragging = false
	_press_moved = true # отпускание пальцев после жеста — не тап по клетке

func _pinch_update() -> void:
	if _turn_zoom_active:
		return
	var pp: Array = _pinch_points()
	var d: float = pp[0]
	var mid: Vector2 = pp[1]
	if _cam_tween != null and _cam_tween.is_valid():
		_cam_tween.kill()
	var z0: float = camera.zoom.x
	var z: float = clampf(z0 * d / _pinch_dist, _fit_zoom(), _fit_zoom() * START_ZOOM)
	var pos: Vector2 = camera.position - (mid - _pinch_mid) / z0
	camera.zoom = Vector2(z, z)
	camera.position = _clamped_center(pos, _zone_rect(ZONE_ALL), z)
	_pinch_dist = d
	_pinch_mid = mid
	_press_moved = true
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
	if _waiting_readable and ((event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventKey and event.pressed and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])):
		_wait_skip = true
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
	cards_row.offset_left = 36
	cards_row.offset_top = 22
	cards_row.offset_right = -118 # справа кнопки масштаба
	cards_row.add_theme_constant_override("separation", 10)
	cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.get_board_overlay().add_child(cards_row)
	for i in 2:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(0, 104)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.gui_input.connect(_on_player_card_input.bind(i))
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
	
	var titles := {ZONE_MOUNTAIN: I18n.t("zone.mountain"), ZONE_DUNGEON: I18n.t("zone.dungeon"), ZONE_ALL: I18n.t("zone.all")}
	view_menu = HBoxContainer.new()
	view_menu.add_theme_constant_override("separation", 10)
	hud_layer.add_child(view_menu)
	for zone in [ZONE_MOUNTAIN, ZONE_DUNGEON, ZONE_ALL]:
		var b := Button.new()
		b.text = titles[zone]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE # Tab не должен переключать фокус кнопок
		b.custom_minimum_size = Vector2(0, VIEW_HEIGHT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.style_button(b, "view", 30)
		b.pressed.connect(_on_view_button_pressed.bind(zone))
		view_menu.add_child(b)
		view_buttons[zone] = b
	_update_view_buttons()
	_build_finish_marker()
	
	peek_back_button = Button.new()
	peek_back_button.text = I18n.t("hud.back_to_choice")
	peek_back_button.set_meta("i18n_key", "hud.back_to_choice")
	peek_back_button.size = Vector2(600, 90)
	UITheme.style_button(peek_back_button, "gold", 30)
	peek_back_button.visible = false
	peek_back_button.pressed.connect(_on_peek_back_pressed)
	hud_layer.add_child(peek_back_button)
	get_viewport().size_changed.connect(func(): _place_view_ui.call_deferred())
	_refresh_view_ui()
	
	intro_overlay = ColorRect.new()
	intro_overlay.color = Color(UITheme.SLATE, 0.6)
	intro_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_overlay.visible = false
	hud_layer.add_child(intro_overlay)
	var intro_margin := UITheme.SafeMargin.new(Vector4(20, 20, 20, 20))
	intro_overlay.add_child(intro_margin)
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
	var vb: VBoxContainer = UITheme.make_window(victory_overlay, Vector2(960, 1500), false)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	victory_header = UITheme.make_label(I18n.t("victory.win"), 84, UITheme.GOLD_LIGHT, false)
	victory_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(victory_header)

	var center := CenterContainer.new()
	vb.add_child(center)
	var frame := PanelContainer.new() # круглая золотая рамка 160×160
	frame.custom_minimum_size = Vector2(160, 160)
	frame.add_theme_stylebox_override("panel", UITheme.box(UITheme.NAVY_DARK, UITheme.GOLD, 5, 80, Vector4(7, 7, 7, 7)))
	center.add_child(frame)
	victory_portrait = TextureRect.new()
	victory_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	victory_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	victory_portrait.material = UITheme.art_material(0.5)
	frame.add_child(victory_portrait)

	victory_title = UITheme.make_label("", 44, UITheme.PARCHMENT)
	victory_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(victory_title)
	victory_desc = UITheme.make_label("", 28, UITheme.PARCHMENT_DARK)
	victory_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(victory_desc)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.card_style())
	vb.add_child(card)
	victory_stats_grid = GridContainer.new()
	victory_stats_grid.columns = 3
	victory_stats_grid.add_theme_constant_override("h_separation", 24)
	victory_stats_grid.add_theme_constant_override("v_separation", 8)
	card.add_child(victory_stats_grid)

	var again := UITheme.make_button(I18n.t("victory.rematch"), "gold", 44, 120.0)
	again.set_meta("i18n_key", "victory.rematch")
	again.pressed.connect(_on_victory_again_pressed)
	vb.add_child(again)
	victory_again_button = again
	var menu := UITheme.make_button(I18n.t("victory.menu"), "stone", 30, 90.0)
	menu.set_meta("i18n_key", "victory.menu")
	menu.pressed.connect(_on_draft_menu_pressed)
	vb.add_child(menu)
	var view := UITheme.make_button(I18n.t("victory.board"), "stone", 30, 90.0)
	view.set_meta("i18n_key", "victory.board")
	view.pressed.connect(func(): victory_overlay.visible = false)
	vb.add_child(view)

# Заполняет экран итогов; показывается только вне быстрого режима
func _show_victory(p: PlayerState, note: String = "") -> void:
	if net != null:
		OnlineSave.delete() # партия окончена, возвращаться некуда
		net.finish() # партия сыграна: сервер больше ничего не присуждает (после неявки уже закрыта)
	var lost: bool = (game_mode == "ai" and p.is_ai) or _is_remote(players.find(p))
	victory_header.text = I18n.t("victory.lose") if lost else I18n.t("victory.win")
	victory_again_button.visible = net == null
	victory_portrait.texture = ArtAssets.hero_portrait(p.hero_id)
	victory_title.text = p.display_name()
	victory_title.add_theme_color_override("font_color", _token_color(p))
	victory_desc.text = I18n.t("victory.desc") % [p.step, turn_count, _turns_word(turn_count)]
	if not note.is_empty():
		victory_desc.text = note # победа по неявке: «достиг клетки…» к ней не подходит, клетки видны в таблице
	_fill_victory_stats()
	victory_overlay.visible = not _fast_mode()

static func _turns_word(n: int) -> String:
	return I18n.word("plural.turn", n)

func _fill_victory_stats() -> void:
	for c in victory_stats_grid.get_children():
		victory_stats_grid.remove_child(c)
		c.queue_free()
	var header: Array = [I18n.t("stats.header")]
	for q in players:
		header.append(GameData.hero_short(q.hero_id) if not q.hero_id.is_empty() else I18n.player_name(q.base_name))
	var rows: Array = [header, [I18n.t("stats.cell"), players[0].step, players[1].step]]
	var titles: Dictionary = {"artifacts_used": I18n.t("stats.artifacts"), "hero_powers": I18n.t("stats.power"), "duels_won": I18n.t("stats.duels"),
		"traps_triggered": I18n.t("stats.traps"), "monster_hits": I18n.t("stats.monsters")}
	for key in titles:
		rows.append([titles[key], match_stats[key][0], match_stats[key][1]])
	for r in rows.size():
		for col in 3:
			var color: Color = UITheme.INK
			if r == 0 and col > 0:
				color = _token_color(players[col - 1]).darkened(0.35)
			var lbl := UITheme.make_label(str(rows[r][col]), 30 if r > 0 else 28, color, false)
			if col == 0:
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			else:
				lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				lbl.custom_minimum_size = Vector2(180, 0)
			victory_stats_grid.add_child(lbl)

func _on_victory_again_pressed() -> void:
	victory_overlay.visible = false
	if game_over and not is_busy and not is_modal_open:
		await start_new_game(false)

func _process(delta: float) -> void:
	_layout_onboarding()
	# отсчёт идёт в реальном времени, скорость анимаций 2x его не ускоряет
	_tick_turn_timer(delta / maxf(Engine.time_scale, 0.001))
	if pause_button != null:
		pause_button.disabled = _pause_blocked()
	if results_button != null:
		results_button.visible = game_over and not victory_overlay.visible and not is_auto_test and not is_modal_open
	if world_animator != null:
		world_animator.fast_mode = _fast_mode()
	if players.size() < 2 or player_cards.size() < 2:
		return
	_refresh_hero_slots()
	_layout_tokens(delta)
	_sync_actors()
	_update_turn_follow(delta)
	for i in 2:
		var p: PlayerState = players[i]
		var txt: String = p.display_name()
		if player_cards[i].text != txt:
			player_cards[i].text = txt
		player_cards[i].add_theme_color_override("font_color", _token_color(p).lerp(Color.WHITE, 0.35))
		var active: bool = i == current_turn and not game_over
		var sig: String = "%d|%d|%d|%d|%d|%d|%d|%d|%d|%s|%s" % [p.step, p.hero_uses, p.dice_modifier, p.skip_turns, 1 if p.shield_active else 0, 1 if p.is_ai else 0, 1 if p.double_next_roll else 0, 1 if p.advantage_next_roll else 0, 1 if p.voodoo else 0, p.hero_id, p.base_name] + ai_difficulty + I18n.locale()
		if sig != _card_sig[i]:
			_card_sig[i] = sig
			_rebuild_chips(i, p)
		var st_key: int = (1 if active else 0) + (2 if p.base_name.begins_with("Синий") else 0)
		if _card_active[i] != st_key:
			_card_active[i] = st_key
			player_card_panels[i].add_theme_stylebox_override("panel", _player_card_style(i, active))
		player_card_panels[i].modulate = Color.WHITE if active else Color(1, 1, 1, 0.7)

# Позиция фишки всегда «клетка + offset игрока». Пока на клетке она одна, картинка сдвигается
# обратно в центр; когда фишки на одной клетке — стоят рядом и чуть уменьшаются.
func _layout_tokens(delta: float) -> void:
	var shared: bool = players[0].route[players[0].step].distance_to(players[1].route[players[1].step]) < 1.0
	var weight: float = 1.0 if _fast_mode() else minf(delta * 12.0, 1.0)
	for p in players:
		var size: Vector2 = _token_scale * (TOKEN_PAIR_SCALE if shared else 1.0)
		p.sprite.scale = p.sprite.scale.lerp(size, weight)
		var shift: Vector2 = Vector2.ZERO if shared else -p.offset
		p.sprite.offset = p.sprite.offset.lerp(shift / p.sprite.scale, weight)

func _ai_label() -> String:
	return I18n.t("chip.ai_novice") if ai_difficulty == "novice" else I18n.t("chip.ai_experienced")

# Плашки статуса: зона и клетка, заряды силы, модификатор кубика, пропуски хода, щит
func _rebuild_chips(i: int, p: PlayerState) -> void:
	var box: HFlowContainer = player_chip_boxes[i]
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	if p.is_ai:
		box.add_child(UITheme.make_chip(_ai_label(), UITheme.TAGS["passive"][1], 20))
	box.add_child(UITheme.make_chip(I18n.t("chip.zone") % [_zone_title(p.step), p.step], UITheme.SLATE_LIGHT, 20, UITheme.PARCHMENT))
	if not p.hero_id.is_empty():
		box.add_child(UITheme.make_chip(I18n.t("chip.power") % p.hero_uses, UITheme.GOLD_DARK if p.hero_uses > 0 else Color("#4A4636"), 20))
	if p.dice_modifier != 0:
		box.add_child(UITheme.make_chip(I18n.t("chip.die") % p.dice_modifier, Color("#3F7D4E") if p.dice_modifier > 0 else Color("#8A3B3B"), 20))
	if p.skip_turns > 0:
		box.add_child(UITheme.make_chip(I18n.t("chip.skip") % p.skip_turns, Color("#8A3B3B"), 20))
	if p.shield_active:
		box.add_child(UITheme.make_chip(I18n.t("chip.shield"), Color("#3C6EA5"), 20))
	if p.double_next_roll:
		box.add_child(UITheme.make_chip(I18n.t("chip.double"), Color("#3F7D4E"), 20))
	if p.advantage_next_roll:
		box.add_child(UITheme.make_chip(I18n.t("chip.two_dice"), Color("#3F7D4E"), 20))
	if p.voodoo:
		box.add_child(UITheme.make_chip(I18n.t("chip.voodoo"), Color("#7A3E8E"), 20))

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
		var art: String = "—"
		if not p.artifacts.is_empty():
			art = GameData.artifact_name(p.artifacts[0])
		intro_portraits[i].texture = ArtAssets.hero_portrait(p.hero_id)
		intro_cards[i].text = I18n.t("intro.card") % [I18n.player_name(p.base_name), GameData.hero_name(p.hero_id), GameData.hero_ability(p.hero_id), GameData.hero_desc(p.hero_id), art]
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
	return SaveManager.enabled() and not is_auto_test and replay == null and net == null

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
			"king_attacked": p.king_attacked,
			"dice_mod": p.dice_modifier,
			"hero_charges": p.hero_uses,
			"artifacts": p.artifacts.duplicate(),
			"artifact_charges": p.artifact_charges.duplicate(),
			"guard_active": p.guard_active,
			"shadow_active": p.shadow_active,
			"shield_active": p.shield_active,
			"fixed_roll": p.fixed_roll,
			"double_next_roll": p.double_next_roll,
			"advantage_next_roll": p.advantage_next_roll,
			"voodoo": p.voodoo,
			"is_ai": p.is_ai,
		})
	var tlist: Array = []
	for t in traps:
		tlist.append({"step": t["cell"], "type": t["kind"], "owner_idx": t["owner"]})
	return {
		"save_version": SaveManager.SAVE_VERSION,
		"mode": game_mode,
		"ai_difficulty": ai_difficulty,
		"match_stats": match_stats.duplicate(true),
		"turn_count": turn_count,
		"current_player_idx": current_turn,
		"players": plist,
		"available_artifacts": available_artifacts.duplicate(),
		"traps": tlist,
		"event_log": event_log.duplicate(true),
		"turn_phase": turn_phase,
		"monster_pending": _monster_pending,
		"seed": game_seed,
		"rng_rules": rng_rules.state_text(),
		"rng_choices": rng_choices.state_text(),
		"auto_draft": _auto_draft,
		"decisions": decision_log.entries.duplicate(true) if decision_log.complete else null,
		"recent_events": recent_events.slice(maxi(0, recent_events.size() - RECENT_SAVED)).duplicate(true),
	}

# Восстановить состояние из словаря (уже проверенного SaveManager.validate). Числа из JSON — float, приводим к int.
func _restore_state(d: Dictionary) -> void:
	game_over = false
	victory_overlay.visible = false
	game_mode = str(d.get("mode", "hotseat"))
	# номер партии и положение в потоках случайности; в старых сохранениях их нет — берём новый номер
	var saved_seed: int = int(d.get("seed", 0))
	_seed_game(saved_seed if saved_seed != 0 else _random_seed())
	if d.has("rng_rules") and d.has("rng_choices"):
		rng_rules.restore(str(d["rng_rules"]))
		rng_choices.restore(str(d["rng_choices"]))
	_auto_draft = bool(d.get("auto_draft", false))
	var saved_decisions: Variant = d.get("decisions")
	decision_log = DecisionLog.from_entries(saved_decisions if saved_decisions is Array else [])
	decision_log.complete = saved_decisions is Array
	ai_difficulty = "novice" if str(d.get("ai_difficulty", "")) == "novice" else "experienced"
	_reset_match_stats()
	_reset_onboarding()
	var saved_stats: Dictionary = d.get("match_stats", {}) # в старых сохранениях нет — нули
	for key in STAT_KEYS:
		var arr: Array = saved_stats.get(key, [0, 0])
		for i in mini(2, arr.size()):
			match_stats[key][i] = int(arr[i])
	_clear_traps()
	var left_route: Array[Vector2] = _build_route(path_p1_node)
	var right_route: Array[Vector2] = _build_route(path_p2_node)
	players = []
	for pd in d["players"]:
		var base: String = str(pd.get("base_name", "Синий Л"))
		var sprite: Sprite2D = _sprite_for_color(base)
		var left: bool = str(pd["side"]) == "left"
		var p := PlayerState.new(base, str(pd["side"]), sprite, left_route if left else right_route, Vector2(-TOKEN_SPREAD, 0) if left else Vector2(TOKEN_SPREAD, 0))
		p.hero_id = str(pd["hero_id"])
		p.hero_uses = int(pd.get("hero_charges", 0))
		for aid in pd["artifacts"]:
			p.artifacts.append(str(aid))
		for aid in pd.get("artifact_charges", {}).keys():
			p.artifact_charges[str(aid)] = int(pd["artifact_charges"][aid])
		p.dice_modifier = int(pd.get("dice_mod", 0))
		p.step = int(pd["step"])
		p.skip_turns = int(pd.get("skips", 0))
		p.king_attacked = bool(pd.get("king_attacked", false))
		p.guard_active = bool(pd.get("guard_active", false))
		p.shadow_active = bool(pd.get("shadow_active", false))
		p.shield_active = bool(pd.get("shield_active", false))
		p.fixed_roll = int(pd.get("fixed_roll", 0))
		p.double_next_roll = bool(pd.get("double_next_roll", false))
		p.advantage_next_roll = bool(pd.get("advantage_next_roll", false))
		p.voodoo = bool(pd.get("voodoo", false))
		p.is_ai = bool(pd.get("is_ai", false))
		p.sprite.global_position = p.route[p.step] + p.offset
		_make_actor(p)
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
	_reset_turn_state()
	turn_phase = TurnPhase.POST_MOVE if int(d.get("turn_phase", 0)) == TurnPhase.POST_MOVE else TurnPhase.PRE_ROLL
	_monster_pending = bool(d.get("monster_pending", false))
	recent_events.clear()
	for e in d.get("recent_events", []):
		recent_events.append({"turn": int(e.get("turn", 0)), "text": str(e.get("text", ""))})
	_refresh_event_feed()
	status_label.text = ""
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
	if _ai_turn_running or game_over or is_auto_test or replay != null or players.size() < 2:
		return
	var idx: int = current_turn
	var p: PlayerState = players[idx]
	if not p.is_ai or is_busy or is_modal_open:
		return
	_ai_turn_running = true
	is_busy = true
	_set_main_buttons_disabled(true)
	if turn_phase == TurnPhase.POST_MOVE: # партия восстановлена после движения бота
		_ai_turn_running = false
		await _ai_finish_turn()
		return
	if p.skip_turns == 0:
		await _ai_actions(idx)
	if game_over:
		_ai_turn_running = false
		is_busy = false
		_prepare_turn_ui()
		return
	if p.skip_turns > 0:
		status_label.text = I18n.t("ai.skips")
		await _show_skip_toast(p)
	else:
		status_label.text = I18n.t("ai.rolls")
		await _ai_pause()
	_ai_turn_running = false
	await do_command({"c": "turn"})

# Сила героя и артефакты бота (до броска или после движения)
func _ai_actions(idx: int) -> void:
	var p: PlayerState = players[idx]
	if BotAI.should_use_hero(self, idx):
		status_label.text = I18n.t("ai.power") % GameData.hero_ability(p.hero_id)
		await _ai_pause()
		await do_command({"c": "hero", "p": idx})
	for aid in BotAI.artifacts_to_play(self, idx):
		if game_over:
			break
		if not (aid in p.artifacts) or not _artifact_block_reason(idx, aid).is_empty():
			continue
		status_label.text = I18n.t("ai.plays") % GameData.artifact_name(aid)
		await _ai_pause()
		await do_command({"c": "artifact", "p": idx, "id": aid})

# Фаза после движения у бота: доиграть карты и завершить ход
func _ai_finish_turn() -> void:
	is_busy = true
	await _ai_actions(current_turn)
	if game_over:
		is_busy = false
		_prepare_turn_ui()
		return
	await do_command({"c": "end"})

# --- МЕНЮ ПАУЗЫ ---
# Меню ≡ закрыто во время анимаций, окон и хода ИИ; после конца партии доступно всегда
func _pause_blocked() -> bool:
	var ai_turn: bool = not game_over and players.size() == 2 and players[current_turn].is_ai
	return is_busy or is_modal_open or is_auto_test or replay != null or victory_overlay.visible or ai_turn

func _on_results_pressed() -> void:
	if game_over and not is_busy and not is_modal_open:
		victory_overlay.visible = true

# Меню законченной партии
func _finished_menu_options() -> Array:
	return [
		{"label": I18n.t("pause.summary"), "value": "summary", "gold": true},
		{"label": I18n.t("menu.rules"), "value": "rules"},
		{"label": I18n.t("menu.encyclopedia"), "value": "encyclopedia"},
		{"label": I18n.t("menu.settings"), "value": "settings"},
		{"label": I18n.t("victory.rematch"), "value": "restart"},
		{"label": I18n.t("victory.menu"), "value": "menu"},
		{"label": I18n.t("ui.close"), "value": "resume"},
	]

func _on_pause_pressed() -> void:
	if _pause_blocked():
		return
	_pause_menu_open = true
	while true:
		var opts: Array = [
			{"label": I18n.t("pause.resume"), "value": "resume", "gold": true},
			{"label": I18n.t("menu.rules"), "value": "rules"},
			{"label": I18n.t("menu.encyclopedia"), "value": "encyclopedia"},
			{"label": I18n.t("menu.settings"), "value": "settings"},
			{"label": I18n.t("pause.restart"), "value": "restart"},
			{"label": I18n.t("victory.menu"), "value": "menu"},
		]
		if game_over:
			opts = _finished_menu_options()
		if net != null: # переиграть по сети пока нельзя
			opts = opts.filter(func(o): return o["value"] != "restart")
		var title: String = I18n.t("hud.over") if game_over else I18n.t("pause.title")
		var choice: Variant = await _ask_modal(title, I18n.t("hud.turn_n") % _turn_number(), opts)
		match choice:
			"summary":
				victory_overlay.visible = true
			"rules":
				await _show_overlay(RulesGuide.new())
				continue
			"encyclopedia":
				await _show_overlay(Encyclopedia.new())
				continue
			"settings":
				var sp := SettingsPanel.new()
				sp.in_game = true
				var was_done: bool = _onboarding_done()
				await _show_overlay(sp)
				_onboarding_setting_changed(was_done)
				continue
			"restart":
				if game_over or await _confirm_in_game(I18n.t("pause.restart_title"), I18n.t("pause.restart_text"), I18n.t("pause.restart")):
					if _save_enabled():
						SaveManager.delete()
					_pause_menu_open = false
					await start_new_game(false)
					return
				continue
			"menu":
				if net != null and not game_over and net_error.is_empty():
					if not await _confirm_online_leave():
						continue
					OnlineSave.delete()
					await net.leave()
				_save_before_menu()
				var sess: Node = _session()
				if sess != null:
					sess.go_to_menu()
				else:
					get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
				return
		break # «Продолжить» или закрытие окна
	_pause_menu_open = false
	_prepare_turn_ui()

# Показать оверлей (памятка, энциклопедия, настройки) и дождаться его закрытия
func _show_overlay(ov: Control) -> void:
	is_modal_open = true
	highlight_layer.clear()
	overlay_layer.add_child(ov)
	await ov.closed
	ov.queue_free()
	is_modal_open = false
	_refresh_passive_highlights()

func _confirm_in_game(title: String, text: String, yes_text: String) -> bool:
	is_modal_open = true
	var ok: bool = await UITheme.confirm(overlay_layer, title, text, yes_text, I18n.t("ui.cancel"))
	is_modal_open = false
	return ok

# --- ОНБОРДИНГ ПЕРВОЙ ПАРТИИ ---
const ONBOARDING_STEPS: Dictionary = {
	"first_turn": ["hint.first_turn.title", "hint.first_turn.body"],
	"first_post_move": ["hint.post_move.title", "hint.post_move.body"],
	"second_turn": ["hint.second_turn.title", "hint.second_turn.body"],
	"first_lair": ["hint.lair.title", "hint.lair.body"],
}

func _on_draft_recommend_pressed() -> void:
	if not _starter_choice or last_modal_options.is_empty():
		return
	var shown: Array = last_modal_options.map(func(o): return o["value"])
	var pick: String = shown[0]
	for aid in NEWBIE_ARTIFACTS:
		if aid in shown:
			pick = aid
			break
	_modal_selected.emit(pick)

# Может ли подсказка вообще появиться: не в автотесте и не в headless-прогонах без принудительного флага
func _onboarding_possible() -> bool:
	if is_auto_test or replay != null or game_over or net != null:
		return false
	return DisplayServer.get_name() != "headless" or force_onboarding_in_tests

func _onboarding_enabled() -> bool:
	if not _onboarding_possible():
		return false
	var sess: Node = _session()
	if sess == null:
		return force_onboarding_in_tests
	return not sess.onboarding_done

func _onboarding_done() -> bool:
	var sess: Node = _session()
	return sess != null and sess.onboarding_done

func _finish_onboarding() -> void:
	var sess: Node = _session()
	if sess != null:
		sess.onboarding_done = true
		sess.save_settings()

func _reset_onboarding() -> void:
	_close_onboarding()
	_onboarding_seen.clear()
	_onboarding_turn_key = ""
	_onboarding_active_game = false
	_onboarding_skipped = false
	_human_turns_started = 0

# Переключатель в настройках из паузы: выключили — убрать подсказки, включили — показывать заново
func _onboarding_setting_changed(was_done: bool) -> void:
	if was_done == _onboarding_done():
		return
	if was_done:
		_reset_onboarding()
	else:
		_close_onboarding()
		_onboarding_skipped = true

# Вызывается при каждом обновлении интерфейса хода
func _update_onboarding() -> void:
	if players.size() < 2 or not _onboarding_possible() or players[current_turn].is_ai:
		_close_onboarding()
		return
	var p: PlayerState = players[current_turn]
	var post: bool = turn_phase == TurnPhase.POST_MOVE
	var in_lair: bool = post and _monster_pending and not GameData.monster_at(p.step).is_empty()
	if _onboarding_step == "first_lair" and not in_lair:
		_close_onboarding() # уже ушёл из логова
	if not post:
		if p.skip_turns > 0:
			return
		var key: String = "%d:%d" % [turn_count, current_turn]
		if key != _onboarding_turn_key:
			_onboarding_turn_key = key
			_human_turns_started += 1
	if _onboarding_skipped:
		return
	# подсказка логова доживает до конца первой партии, даже если базовое обучение уже пройдено
	if in_lair and not _onboarding_seen.has("first_lair") and (_onboarding_enabled() or _onboarding_active_game):
		_show_onboarding("first_lair", I18n.t(ONBOARDING_STEPS["first_lair"][0]), I18n.t(ONBOARDING_STEPS["first_lair"][1]))
		return
	if not _onboarding_enabled():
		return
	var step: String = ""
	if post:
		step = "first_post_move"
	elif _human_turns_started == 1:
		step = "first_turn"
	elif _human_turns_started == 2:
		step = "second_turn"
	if not step.is_empty():
		_show_onboarding(step, I18n.t(ONBOARDING_STEPS[step][0]), I18n.t(ONBOARDING_STEPS[step][1]))

# Плашка поверх области карты: не перекрывает шапку и нижнюю панель, нажатия мимо неё проходят на поле
func _show_onboarding(step_id: String, title: String, body: String) -> void:
	if _onboarding_seen.has(step_id):
		return
	_close_onboarding()
	_onboarding_seen[step_id] = true
	_onboarding_active_game = true
	_onboarding_step = step_id

	var root_box := Control.new()
	root_box.name = "Onboarding"
	root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.theme = UITheme.base_theme()
	hud_layer.add_child(root_box)
	var center := UITheme.CenterBox.new(Vector2(960, 900), false)
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_box.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.window_style())
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	panel.add_child(vb)
	vb.add_child(UITheme.make_title(title))
	var text := UITheme.make_label(body, 30, UITheme.PARCHMENT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(text)
	var ok := UITheme.make_button(I18n.t("ui.got_it"), "gold", 32)
	ok.pressed.connect(dismiss_onboarding)
	vb.add_child(ok)
	var skip := UITheme.make_button(I18n.t("hint.skip_all"), "stone", 26, 80.0)
	skip.pressed.connect(skip_onboarding)
	vb.add_child(skip)
	_onboarding_popup = root_box
	_layout_onboarding()

# Держит плашку над картой и прячет её под окнами выбора и экраном победы
func _layout_onboarding() -> void:
	if _onboarding_popup == null:
		return
	var map: Rect2 = hud.get_map_container().get_global_rect()
	_onboarding_popup.position = map.position + Vector2(20, 0)
	_onboarding_popup.size = map.size - Vector2(40, 0)
	_onboarding_popup.visible = not is_modal_open and not victory_overlay.visible

func dismiss_onboarding() -> void:
	var step: String = _onboarding_step
	_close_onboarding()
	if step == "second_turn":
		_finish_onboarding()
	_sync_turn_timer()

func skip_onboarding() -> void:
	_close_onboarding()
	_onboarding_skipped = true
	_finish_onboarding()
	_sync_turn_timer()

# Игрок пошёл дальше, не нажав кнопку: плашка убирается, последний шаг считается прочитанным
func _leave_onboarding() -> void:
	if _onboarding_step == "second_turn":
		_finish_onboarding()
	_close_onboarding()

func _close_onboarding() -> void:
	_onboarding_step = ""
	if _onboarding_popup != null:
		_onboarding_popup.queue_free()
		_onboarding_popup = null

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
	if is_modal_open or modal_picks_cells or _intro_active or _cell_popover != null or victory_overlay.visible:
		return
	if players.size() < 2:
		return
	var world: Vector2 = board_viewport.get_canvas_transform().affine_inverse() * local_pos
	# Сначала фишки: сведения об игроке открываются и во время чужого движения
	var token: int = _token_at(world)
	if token >= 0:
		_show_player_info(token)
		return
	var hit: Dictionary = _cell_at(world)
	if hit.is_empty():
		if world_animator != null: # пасхалка: тап по миньону, только если не попали ни по герою, ни по клетке
			world_animator.try_tap_minion(world)
		return
	if is_busy or is_auto_test:
		return
	_show_cell_popover(_cell_info(hit["idx"], hit["lane"]), hud.get_map_container().global_position + local_pos)

# Описание клетки для подсказки: {title, zone, lane, effects: Array[String], traps: Array[String]}
func _cell_info(idx: int, lane: String) -> Dictionary:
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
	if fx.has("duel"):
		effects.append(I18n.t("cell.duel"))
	var mid: String = GameData.monster_at(idx)
	if not mid.is_empty():
		var m: Dictionary = GameData.MONSTERS[mid]
		effects.append(I18n.t("cell.lair_once" if m.get("once", false) else "cell.lair") % [GameData.monster_name(mid), m["skip"]])
	var trap_lines: Array[String] = []
	for t in traps:
		if t["cell"] == idx and lane == "shared":
			var owner_name: String = players[t["owner"]].display_name()
			if t["kind"] == "skeleton":
				trap_lines.append(I18n.t("cell.skeleton") % owner_name)
			else:
				trap_lines.append(I18n.t("cell.joker") % owner_name)
	if effects.is_empty() and trap_lines.is_empty():
		effects.append(I18n.t("cell.plain"))
	return {"title": I18n.t("cell.title") % idx, "zone": _zone_title(idx), "lane": lane_title, "effects": effects, "traps": trap_lines}

func _show_cell_popover(info: Dictionary, screen_pos: Vector2) -> void:
	var back := Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			_close_cell_popover())
	hud_layer.add_child(back)
	_cell_popover = back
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
	var close := UITheme.make_button(I18n.t("ui.close"), "stone", 30)
	close.pressed.connect(_close_cell_popover)
	vb.add_child(close)
	await get_tree().process_frame # размер плашки известен после раскладки
	if not is_instance_valid(panel):
		return
	var sz: Vector2 = panel.size
	var safe: Vector4 = UITheme.safe_insets(self)
	panel.position = Vector2(
		clampf(screen_pos.x - sz.x / 2.0, 20.0, 1060.0 - sz.x),
		clampf(screen_pos.y - sz.y - 40.0 if screen_pos.y > 900.0 else screen_pos.y + 40.0, safe.y + 230.0, get_viewport_rect().size.y - safe.w - 200.0 - sz.y))

func _close_cell_popover() -> void:
	if _cell_popover != null and is_instance_valid(_cell_popover):
		_cell_popover.queue_free()
	_cell_popover = null

# --- ПОДСВЕТКА КЛЕТОК ---
# Куда может привести ближайший бросок игрока (с модификатором, Мантией, порталом и псом Чарли)
func _passive_highlights(player_idx: int) -> Array:
	var p: PlayerState = players[player_idx]
	var rolls: Array = [p.fixed_roll] if p.fixed_roll > 0 else range(1, 7)
	var seen: Dictionary = {}
	var out: Array = []
	for r in rolls:
		var dice: int = maxi(0, (r * 2 if p.double_next_roll else r) + p.dice_modifier)
		var dest: Dictionary = _resolve_destination(player_idx, p.step + dice)
		var cell: int = dest["step"]
		if dice == 0 or cell == p.step or seen.has(cell):
			continue
		seen[cell] = true
		out.append({"cell": cell, "pos": p.route[cell], "kind": _cell_kind(player_idx, cell, dest["via_portal"]), "label": "", "value": null})
	return out

func _cell_kind(player_idx: int, cell: int, via_portal: bool) -> String:
	var effect: Dictionary = BotAI.cell_effects(players[player_idx].side, cell)
	var danger: bool = not GameData.monster_at(cell).is_empty() or effect.has("skip")
	for t in traps:
		if t["cell"] == cell and t["owner"] != player_idx:
			danger = true
	if danger:
		return "danger"
	return "reward" if via_portal or effect.has("artifact") else "normal"

func _refresh_passive_highlights() -> void:
	highlight_layer.clear()
	if players.size() < 2 or game_over or is_auto_test or is_busy or is_modal_open or _intro_active \
			or turn_phase != TurnPhase.PRE_ROLL:
		return
	var p: PlayerState = players[current_turn]
	if p.is_ai or p.skip_turns > 0:
		return
	highlight_layer.set_items(_passive_highlights(current_turn))

# --- ВЫБОР ЦЕЛИ НА КАРТЕ ---
# Клетки перемещения героя target_idx. moves: [{value, delta, label}].
# Если несколько вариантов ведут на одну клетку, клетке достаётся наименьший по модулю.
func _move_highlights(target_idx: int, moves: Array, kind: String) -> Array:
	var p: PlayerState = players[target_idx]
	var by_cell: Dictionary = {}
	for m in moves:
		var cell: int = _resolve_destination(target_idx, p.step + int(m["delta"]))["step"]
		if not by_cell.has(cell) or absi(m["value"]) < absi(by_cell[cell]["value"]):
			by_cell[cell] = {"cell": cell, "pos": p.route[cell], "kind": kind, "label": m["label"], "value": m["value"]}
	return by_cell.values()

# Выбор клетки для ловушки. Координаты — по маршруту противника: клетки 1–31 лежат на его ветке.
func _pick_trap_cell(player_idx: int, title: String, desc: String, from_cell: int, picked: Array[int]) -> Variant:
	var opp: PlayerState = players[1 - player_idx]
	var opts: Array = []
	var marks: Array = []
	for c in range(from_cell, opp.route.size() - 1):
		# не более одной ловушки на клетку (общий лимит скелетов и Джокера)
		var taken: bool = c in picked or _has_trap_at(c)
		opts.append({"label": str(c), "value": c, "disabled": taken})
		if not taken:
			marks.append({"cell": c, "pos": opp.route[c], "kind": "trap", "label": "", "value": c})
		elif c in picked:
			marks.append({"cell": c, "pos": opp.route[c], "kind": "picked", "label": "1", "value": null})
	return await _decide_board({"kind": "cell"}, title, desc, opts, marks, player_idx)

# Выбор прямо на карте. Контракт тот же, что у _ask_modal: options/value, «__cancel__» — отмена.
# Бот, автотест и сценарии (test_choices) отвечают без показа подсказки.
func _ask_board_choice(title: String, desc: String, options: Array, highlights: Array, who: int, about: Dictionary = {}) -> Variant:
	last_modal_options = options
	last_board_highlights = highlights
	var grid: bool = highlights.any(func(h): return h["kind"] == "trap")
	if is_auto_test:
		await get_tree().create_timer(0.15).timeout
		return _bot_answer(about, title, options, who)
	if _is_ai_player(who):
		var ai_value: Variant = _bot_answer(about, title, options, who)
		await _ai_announce_choice(title, options, ai_value)
		return ai_value
	if not test_choices.is_empty():
		return _bot_answer(about, title, options, who)
	if _turn_timed_out and who == current_turn:
		return "__cancel__"

	_close_player_info()
	_close_cell_popover()
	_modal_who = who
	_modal_timeout_call = func() -> Variant: return "__cancel__"
	_start_reaction_timer()
	is_modal_open = true
	_set_main_buttons_disabled(true)
	_board_choice = highlights
	highlight_layer.set_items(highlights)
	modal_picks_cells = true
	var follow_before: bool = _turn_follow_on # на время выбора клетки камера не едет за героем
	_turn_follow_on = false
	_refresh_view_ui()
	_show_board_hint(title, desc, highlights)
	_aim_at_choice(highlights, who)
	var chosen: Variant = await _modal_selected
	_board_choice = []
	highlight_layer.clear()
	_board_hint.queue_free()
	_board_hint = null
	modal_picks_cells = false
	is_modal_open = false
	_modal_who = -1
	_refresh_view_ui()
	_turn_follow_on = follow_before and _turn_zoom_active

	if chosen is String and chosen == "__list__":
		var list: Array = options.duplicate()
		if not list.any(func(o): return o["value"] is String and o["value"] == "__cancel__"):
			list.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
		chosen = await _ask_modal(title, desc, list, grid, who, null, "", about)
		last_modal_options = options
	return chosen

# Камера: ловушки — на зону противника; перемещение — так, чтобы были видны герой и все варианты
func _aim_at_choice(highlights: Array, who: int) -> void:
	var own: bool = highlights.any(func(h): return h["kind"] == "self")
	var target: PlayerState = players[who if own else 1 - who]
	if highlights.any(func(h): return h["kind"] == "trap"):
		_view_zone(_zone_of(target.step), target.route[target.step], 0.6)
		return
	var box := Rect2(target.route[target.step], Vector2.ZERO)
	for h in highlights:
		box = box.expand(h["pos"])
	box = box.grow(70.0)
	var vs := Vector2(board_viewport.size)
	var zoom: float = clampf(minf(vs.x / box.size.x, vs.y / box.size.y), _fit_zoom(), _fit_zoom() * ZONE_ZOOM)
	var center: Vector2 = _clamped_center(box.get_center(), _zone_rect(ZONE_ALL), zoom)
	view_mode = ZONE_FREE
	_update_view_buttons()
	_camera_to(center, zoom, 0.6)
	# если варианты оказались под панелью внизу, переносим её наверх
	var panel: float = 240.0 if _pictured_options().is_empty() else 540.0
	_board_hint_top = highlights.any(func(h): return (h["pos"].y - center.y) * zoom + vs.y / 2.0 > vs.y - panel)
	_place_board_hint.call_deferred()

func _show_board_hint(title: String, desc: String, highlights: Array) -> void:
	_board_hint_top = false
	_board_hint = PanelContainer.new()
	_board_hint.theme = UITheme.base_theme()
	_board_hint.add_theme_stylebox_override("panel", UITheme.window_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_board_hint.add_child(vb)
	for spec in [[title, 32, UITheme.GOLD_LIGHT], [desc + I18n.t("choice.tap_cell"), 24, UITheme.PARCHMENT]]:
		var lbl := UITheme.make_label(spec[0], spec[1], spec[2])
		lbl.custom_minimum_size.x = 960 # без ширины перенос строк раздувает высоту панели
		vb.add_child(lbl)
	var pictured: Array = _pictured_options()
	if not pictured.is_empty(): # грани «Мантии фортуны»: два ряда по три
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 12)
		vb.add_child(grid)
		for o in pictured:
			var face := UITheme.make_button("", "stone", 28, 132.0)
			face.icon = o["icon"]
			face.expand_icon = true
			face.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			face.tooltip_text = o["label"]
			face.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			face.pressed.connect(_on_modal_btn_pressed.bind(o["value"]))
			grid.add_child(face)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var buttons: Array = [[I18n.t("ui.cancel"), "__cancel__", "stone"], [I18n.t("choice.list"), "__list__", "stone"]]
	if highlights.size() == 1: # предпросмотр с подтверждением
		buttons = [[I18n.t("ui.cancel"), "__cancel__", "stone"], [I18n.t("choice.confirm"), highlights[0]["value"], "gold"]]
	for spec in buttons:
		var btn := UITheme.make_button(spec[0], spec[2], 28, 76.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_modal_btn_pressed.bind(spec[1]))
		row.add_child(btn)
	hud_layer.add_child(_board_hint)
	_place_board_hint.call_deferred()
	_board_hint.resized.connect(_place_board_hint)

# Варианты текущего выбора, у которых есть картинка (тогда их можно нажать прямо в панели)
func _pictured_options() -> Array:
	return last_modal_options.filter(func(o): return o.has("icon"))

# Панель-подсказка внизу поля, над нижними кнопками
func _place_board_hint() -> void:
	if _board_hint == null:
		return
	var height: float = _board_hint.get_combined_minimum_size().y
	_board_hint.size = Vector2(1020, height)
	var safe: Vector4 = UITheme.safe_insets(self)
	_board_hint.position = Vector2(30, safe.y + 380.0 if _board_hint_top else get_viewport_rect().size.y - safe.w - 210.0 - height)

func _try_board_pick(local_pos: Vector2) -> void:
	var world: Vector2 = board_viewport.get_canvas_transform().affine_inverse() * local_pos
	var value: Variant = _board_value_at(world)
	if value != null:
		_modal_selected.emit(value)

# Значение варианта под точкой мира или null — тап мимо подсвеченных клеток
func _board_value_at(world: Vector2) -> Variant:
	var best: Variant = null
	var best_d: float = CELL_TAP_RADIUS
	for h in _board_choice:
		var d: float = h["pos"].distance_to(world)
		if h["value"] != null and d <= best_d:
			best_d = d
			best = h["value"]
	return best

# Краткая подсказка «что даст артефакт прямо сейчас» для карточки в мешке
func _artifact_hint(player_idx: int, aid: String) -> String:
	var p: PlayerState = players[player_idx]
	var opp: PlayerState = players[1 - player_idx]
	match aid:
		"diamond_arrow":
			return I18n.t("note.arrow") % opp.step
		"lords_mark":
			return I18n.t("note.mark") % opp.step
		"sword_of_honor", "portal_scroll":
			return I18n.t("note.self") % p.step
		"double_dragon":
			return I18n.t("note.double")
		"spellbook":
			return I18n.t("note.advantage")
		"fortune_mantle":
			return I18n.t("note.mantle")
		"poison_arrow":
			return I18n.t("note.poison") % _resolve_destination(player_idx, p.step + 3)["step"]
		"pathfinder_boots":
			return I18n.t("note.boots") % (p.dice_modifier + 1)
		"sorcery_curse":
			return I18n.t("note.curse") % (opp.dice_modifier - 1)
		"dream_scepter":
			return I18n.t("note.scepter") % _shared_distance(player_idx)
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

# --- СВЕДЕНИЯ ОБ ИГРОКЕ ---
# Фишка под точкой мира (-1 — нет). Если обе рядом, приоритет у противника ходящего.
func _token_at(world: Vector2) -> int:
	for idx in [1 - current_turn, current_turn]:
		if players[idx].sprite.global_position.distance_to(world) <= TOKEN_TAP_RADIUS:
			return idx
	return -1

func _on_player_card_input(event: InputEvent, player_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_show_player_info(player_idx)

# Всё об игроке открыто обоим, как за настольной игрой
func _player_info(player_idx: int) -> Dictionary:
	var p: PlayerState = players[player_idx]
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
	if p.double_next_roll:
		statuses.append(I18n.t("status.double"))
	if p.advantage_next_roll:
		statuses.append(I18n.t("status.advantage"))
	if p.voodoo:
		statuses.append(I18n.t("status.voodoo"))
	var trap_lines: Array[String] = []
	for kind in ["skeleton", "joker"]:
		var cells: Array = []
		for t in traps:
			if t["owner"] == player_idx and t["kind"] == kind:
				cells.append(t["cell"])
		if not cells.is_empty():
			cells.sort()
			var title: String = I18n.t("info.skeletons") if kind == "skeleton" else I18n.t("info.jokers")
			trap_lines.append(I18n.t("info.trap_line") % [title, ", ".join(cells.map(func(c): return str(c)))])
	var arts: Array = []
	for aid in p.artifacts:
		var a: Dictionary = GameData.ARTIFACTS[aid]
		arts.append({"id": aid, "title": _artifact_title(player_idx, aid), "tags": UITheme.artifact_tags(a["use"], a.get("dungeon_only", false)), "desc": GameData.artifact_desc(aid)})
	return {
		"name": p.display_name(), "color": _token_color(p), "is_ai": p.is_ai,
		"side": I18n.t("side.left") if p.side == "left" else I18n.t("side.right"),
		"zone": _zone_title(p.step), "step": p.step, "distance": _shared_distance(player_idx),
		"hero_name": GameData.hero_name(p.hero_id), "ability": GameData.hero_ability(p.hero_id), "hero_desc": GameData.hero_desc(p.hero_id), "hero_uses": p.hero_uses,
		"statuses": statuses, "traps": trap_lines, "artifacts": arts,
	}

func _show_player_info(player_idx: int) -> void:
	if players.size() < 2 or players[player_idx].hero_id.is_empty() or _intro_active or is_modal_open or victory_overlay.visible:
		return
	_close_player_info()
	_close_cell_popover()
	var info: Dictionary = _player_info(player_idx)
	var back := UITheme.make_overlay()
	back.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			_close_player_info())
	hud_layer.add_child(back)
	_info_popup = back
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
	var portrait: Texture2D = ArtAssets.hero_portrait(players[player_idx].hero_id)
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
		tags.add_child(UITheme.make_chip(_ai_label(), UITheme.TAGS["passive"][1], 24))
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
	var close := UITheme.make_button(I18n.t("ui.close"), "stone", 30)
	close.pressed.connect(_close_player_info)
	outer.add_child(close)

func _close_player_info() -> void:
	if _info_popup != null and is_instance_valid(_info_popup):
		_info_popup.queue_free()
	_info_popup = null

# --- ЛЕНТА СОБЫТИЙ ---
# Значимое событие партии: показать в плашке и добавить в ленту (event_log — отдельный, для баланса)
func _push_event(text: String) -> void:
	status_label.text = text
	_unread_event = text
	recent_events.append({"turn": _turn_number(), "text": text})
	while recent_events.size() > RECENT_KEEP:
		recent_events.pop_front()
	_refresh_event_feed()

func _build_event_feed() -> void:
	_event_indicator = UITheme.make_label("", 24, UITheme.GOLD_LIGHT, false)
	_event_indicator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_event_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.add_child(_event_indicator)
	_event_indicator.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_event_indicator.offset_left = -90
	_event_indicator.offset_right = -16

	dice_overlay = DiceOverlay.new()
	dice_overlay.name = "DiceOverlay"
	hud.get_board_overlay().add_child(dice_overlay)

	_event_panel = PanelContainer.new()
	_event_panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.043, 0.145, 0.278, 0.9), Color("#E6B34A"), 2, 10, Vector4(16, 10, 16, 10)))
	_event_panel.visible = false
	_event_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.get_board_overlay().add_child(_event_panel)
	_event_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_event_panel.offset_left = 22
	_event_panel.offset_right = -22
	_event_panel.offset_top = -100
	_event_panel.offset_bottom = -100
	_event_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_event_rows = VBoxContainer.new()
	_event_panel.add_child(_event_rows)
	_refresh_event_feed()

func _refresh_event_feed() -> void:
	if _event_rows == null:
		return
	var shown: Array = recent_events.slice(maxi(0, recent_events.size() - RECENT_SHOWN))
	_event_indicator.text = "▼" if _events_open else "▲ %d" % shown.size()
	for child in _event_rows.get_children():
		_event_rows.remove_child(child)
		child.queue_free()
	if shown.is_empty():
		_event_rows.add_child(UITheme.make_label(I18n.t("feed.empty"), 23, UITheme.PARCHMENT))
	for i in shown.size():
		var row := UITheme.make_label(I18n.t("feed.row") % [shown[i]["turn"], shown[i]["text"]], 23, UITheme.PARCHMENT)
		row.modulate.a = 1.0 - 0.13 * (shown.size() - 1 - i) # старые строки бледнее
		_event_rows.add_child(row)

func _on_status_input(event: InputEvent) -> void:
	if _waiting_readable:
		return # во время паузы тап пропускает её, а не открывает ленту
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_toggle_event_feed()

func _toggle_event_feed() -> void:
	_events_open = not _events_open
	_refresh_event_feed()
	if _event_tween != null and _event_tween.is_valid():
		_event_tween.kill()
	if _fast_mode():
		_event_panel.visible = _events_open
		_event_panel.modulate.a = 1.0
		return
	if _events_open:
		_event_panel.modulate.a = 0.0
		_event_panel.visible = true
		_event_tween = create_tween()
		_event_tween.tween_property(_event_panel, "modulate:a", 1.0, 0.2)
	else:
		_event_tween = create_tween()
		_event_tween.tween_property(_event_panel, "modulate:a", 0.0, 0.2)
		_event_tween.tween_callback(_event_panel.hide)

# --- ЛИМИТ ВРЕМЕНИ НА ХОД ---
func _turn_limit() -> int:
	if net != null: # по сети лимит один для обоих и задан создателем комнаты
		return int(net.options.get("turn", 45))
	var sess: Node = _session()
	return sess.turn_time_limit if sess != null else 45

# Новый ход (или новый лимит в настройках) — полный запас времени
func _sync_turn_timer() -> void:
	var key: String = "%d:%d" % [_turn_number(), current_turn]
	var limit: int = _turn_limit()
	if key != _turn_timer_key or limit != _turn_timer_limit:
		_turn_timer_key = key
		_turn_timer_limit = limit
		_turn_time_left = float(limit)

# Относится ли сейчас таймер к партии: ход человека, есть лимит
func _timer_applies() -> bool:
	return _turn_limit() > 0 and _game_started and not game_over and not is_auto_test and replay == null \
		and players.size() == 2 and not players[current_turn].is_ai and not _is_remote(current_turn)

func _should_tick_turn_timer() -> bool:
	if _onboarding_popup != null: # пока игрок читает подсказку, время не идёт
		return false
	if not _timer_applies() or _turn_timed_out or _intro_active or overlay_layer.get_child_count() > 0:
		return false
	if DisplayServer.get_name() == "headless" and not force_timer_in_tests:
		return false
	# в окне — только если оно адресовано ходящему; анимации и чужие реакции время не тратят
	if is_modal_open:
		return _modal_who == current_turn
	return not is_busy

func _tick_turn_timer(real_dt: float) -> void:
	if hud == null or overlay_layer == null:
		return
	var applies: bool = _timer_applies()
	if applies:
		_sync_turn_timer()
	if _should_tick_turn_timer():
		_turn_time_left -= real_dt
		if _turn_time_left <= 0.0:
			_on_turn_timeout()
	# окно соперника: свой отсчёт, основной таймер ходящего в это время стоит
	if _reaction_active() and _reaction_time_left > 0.0:
		_reaction_time_left -= real_dt
		if _reaction_time_left <= 0.0:
			_on_reaction_timeout()
	hud.set_turn_timer(_turn_time_left, float(_turn_limit()), _timer_applies() and not _skip_pending())
	_refresh_modal_timer()
	if _timeout_pending and not is_busy and not is_modal_open:
		_run_timeout_action()

func _on_turn_timeout() -> void:
	_turn_time_left = 0.0
	_turn_timed_out = true
	_push_event(I18n.t("timer.auto") % players[current_turn].display_name())
	print("Время вышло: %s" % players[current_turn].display_name())
	_close_player_info()
	_close_cell_popover()
	if not _turn_executing:
		_timeout_pending = true
	if is_modal_open and _modal_who == current_turn:
		_modal_selected.emit(_modal_timeout_call.call())

# Ходящий пропускает этот ход: статичный остаток времени в плашке не показываем
func _skip_pending() -> bool:
	if _auto_skip_running:
		return true
	return turn_phase == TurnPhase.PRE_ROLL and not _turn_executing and players[current_turn].skip_turns > 0

func _start_reaction_timer() -> void:
	_reaction_timer_limit = DRAFT_PICK_LIMIT if _in_draft else minf(REACTION_TIME_LIMIT, float(_turn_limit()))
	_reaction_time_left = _reaction_timer_limit

# Открыто окно живого не ходящего игрока (в том числе во время хода ИИ).
# В драфте партии по сети то же окно выбора своего героя или артефакта: на него есть DRAFT_PICK_LIMIT.
func _reaction_active() -> bool:
	if _turn_limit() <= 0 or game_over or is_auto_test or _intro_active or overlay_layer.get_child_count() > 0:
		return false
	if DisplayServer.get_name() == "headless" and not force_timer_in_tests:
		return false
	if _in_draft:
		return net != null and is_modal_open and _modal_who >= 0 and not _is_remote(_modal_who)
	if not _game_started:
		return false
	return is_modal_open and _modal_who >= 0 and _modal_who != current_turn and not _is_ai_player(_modal_who)

# Пропускается только эта реакция: ход текущего игрока продолжается
func _on_reaction_timeout() -> void:
	_reaction_time_left = 0.0
	var who_name: String = players[_modal_who].display_name()
	if _in_draft:
		_push_event(I18n.t("timer.pick_over") % who_name)
		print("Время на выбор вышло: %s" % who_name)
	else:
		_push_event(I18n.t("timer.react_over") % who_name)
		print("Время реакции вышло: %s" % who_name)
	_modal_selected.emit(_modal_timeout_call.call())

func _refresh_modal_timer() -> void:
	if _modal_timer_box == null:
		return
	var reaction: bool = _reaction_active()
	var own: bool = is_modal_open and _modal_who == current_turn and _timer_applies()
	_modal_timer_box.visible = reaction or own
	if not _modal_timer_box.visible:
		_show_screen_timer("", 0.0, false)
		return
	var left: float = _reaction_time_left if reaction else _turn_time_left
	var total: float = _reaction_timer_limit if reaction else float(_turn_limit())
	var secs: int = ceili(maxf(left, 0.0))
	var alarm: bool = secs <= (5 if reaction and not _in_draft else 10)
	var caption: String = I18n.t("timer.turn")
	if reaction:
		caption = I18n.t("timer.pick") if _in_draft else I18n.t("timer.react")
	_modal_timer_label.text = "%s: %d:%02d" % [caption, secs / 60, secs % 60]
	_modal_timer_label.add_theme_color_override("font_color", Color("#FF5040") if alarm else Color("#F9D87E"))
	_modal_timer_bar.color = Color("#E5372A") if alarm else Color("#E6B34A")
	_modal_timer_bar.anchor_right = clampf(left / total, 0.0, 1.0)
	_show_screen_timer(_modal_timer_label.text, left / total, alarm)

# Те же время и полоска на полноэкранных экранах выбора героя и артефакта (они закрывают обычное окно целиком)
func _show_screen_timer(text: String, fraction: float, alarm: bool) -> void:
	if hero_select != null:
		hero_select.set_timer(text, fraction, alarm)
	if artifact_select != null:
		artifact_select.set_timer(text, fraction, alarm)

# Автоход: до броска — бросок и движение (без POST_MOVE), после движения — конец хода
func _run_timeout_action() -> void:
	_timeout_pending = false
	if game_over:
		return
	if turn_phase == TurnPhase.POST_MOVE:
		await do_command({"c": "end"})
	else:
		do_command({"c": "turn"})
