extends Node2D

const SESSION_SCRIPT := preload("res://scripts/game_session.gd")
const MAX_CHAIN_DEPTH: int = MoveRules.MAX_CHAIN_DEPTH
const CHOICES_SEED_SALT: int = 0x2545F4914F6CDD1D # разводит два потока случайности одной партии

# --- Камера и зоны поля ---
const WORLD_W: float = BoardCamera.WORLD_W
const TOTAL_H: float = BoardCamera.TOTAL_H
const PAUSE_K: float = 0.6 # темп пауз после событий: доля от времени, которое просят правила

signal _modal_selected(value: Variant)
signal _intro_done
signal _net_halt # не срабатывает никогда: на нём замирает партия, которую нельзя продолжать

const TurnPhase = GameState.TurnPhase # до броска / после движения (до «ЗАВЕРШИТЬ ХОД»)
const AUTO_SKIP_PAUSE: float = 0.6 # баннер «пропускает ход» (быстрее прежних 1.05 с)
# Паузы стартового драфта в игровых секундах (на 1x в жизни на четверть дольше)
const DRAFT_PICK_PAUSE: float = 0.4 # между выборами людей; не даёт двойному клику выбрать за второго
const DRAFT_AI_PAUSE: float = 1.2 # чтобы успеть прочитать, что взял ИИ
const TOKEN_SPREAD: float = 15.0 # разведение фишек в стороны, когда они на одной клетке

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
var ai_difficulty: String = "experienced" # сложность бота: "novice" | "experienced" (GameSession.AI_*)
var pause_button: BaseButton
var results_button: Button # «Итоги»: снова открыть статистику законченной партии
var _move_effect: String: # артефакт, чей эффект заменяет обычный шаг в ближайшем перемещении
	get: return state.move_effect
	set(value): state.move_effect = value
var _in_draft: bool = false
# --- подсказки первой партии ---
var game_mode: String = "hotseat" # "hotseat" | "ai": режим текущей партии
var overlay_layer: CanvasLayer # энциклопедия, памятка, настройки и подтверждения поверх всего
var _game_started: bool = false # драфт и вступление завершены: состояние можно сохранять
var skeleton_markers_root: Node2D
var hud_layer: CanvasLayer # поверх модального окна, чтобы обзор работал и во время выбора
var camera: Camera2D
var fx: CombatFX # слой CombatVFXLayer поверх героев
var world_animator: WorldAnimator # живая карта: атмосфера, чудища, объекты и миньоны Волны А3
var dice_overlay: DiceOverlay # анимация кубика поверх области карты
var _intro_active: bool = false
var _wait_skip: bool = false
var phrases: PhraseOverlay = null # крупные фразы и комбо
var _waiting_readable: bool = false
var force_cinematic: bool = false # тест анимаций камеры без окна: не пропускать их в headless

# «Пульт» правил к экрану (scripts/core/rules/rules_view.gd; рабочая версия — scripts/presentation/board_view.gd)
var view: RulesView = BoardView.new(self)
var saves := MatchSave.new(self) # сохранение партии
var draft := MatchDraft.new(self) # выбор героев
var ai_player := AiPlayer.new(self) # ход и ответы ИИ
var autotest := AutoTest.new(self) # автотест
var replayer := MatchReplay.new(self) # повтор партии по записи
var online := OnlineMatch.new(self) # партия по сети
var timer := TurnTimer.new(self) # время на ход и на ответ
var intro := MatchIntro.new(self) # вступление партии
var cards := PlayerCards.new(self) # карточки игроков
var hero_panel := HeroPanel.new(self) # окно героя и портреты
var picker := BoardPicker.new(self) # выбор клетки на карте
var modal := ModalWindow.new(self) # окно выбора
var map_layers := MapLayers.new(self) # слои карты и фишки
var marks := BoardMarks.new(self) # метки на карте
var shows := BoardShows.new(self) # показ событий на поле
var moves := HeroMoves.new(self) # движение героев по полю
var cam := BoardCamera.new(self) # камера поля
var victory := VictoryScreen.new(self) # экран победы
var player_info := PlayerInfo.new(self) # сведения об игроке
var pause_menu := PauseMenu.new(self) # меню партии
var onboarding := Onboarding.new(self) # обучение первой партии
var cell_hints := CellHints.new(self) # подсказки по клеткам
var feed := EventFeed.new(self) # лента событий
# Данные партии лежат в одном объекте (scripts/core/game_state.gd); прежние имена пересылают в него
var state := GameState.new()
var players: Array[PlayerState]:
	get: return state.players
	set(value): state.players = value
var available_artifacts: Array[String]: # каждый артефакт существует в одном экземпляре на партию
	get: return state.available_artifacts
	set(value): state.available_artifacts = value
var traps: Array: # [{cell: int, owner: int, kind: String, node: Node2D}]
	get: return state.traps
	set(value): state.traps = value
var match_stats: Dictionary: # счётчики партии по игрокам [0, 1] для экрана итогов
	get: return state.match_stats
	set(value): state.match_stats = value
var turn_phase: int:
	get: return state.turn_phase
	set(value): state.turn_phase = value
var highlight_layer: BoardHighlights
var symbols_overlay: Sprite2D # SymbolsOverlay (assets/PvP_Symbols.png)
var end_turn_highlighted: bool = false # кнопка «ЗАВЕРШИТЬ ХОД» выделена: действий нет
var _turn_executing: bool = false
var _auto_skip_running: bool = false
var _skip_announced: bool = false
var _monster_pending: bool: # ходящий встал в логово: чудище нападёт в конце хода, если он не уйдёт
	get: return state.monster_pending
	set(value): state.monster_pending = value
var _modal_who: int = -1 # кому адресовано открытое окно или выбор цели

var current_turn: int:
	get: return state.current_turn
	set(value): state.current_turn = value
var is_busy: bool = false
var is_modal_open: bool = false
var game_over: bool: # партия окончена (не сохраняется)
	get: return state.game_over
	set(value): state.game_over = value
var is_auto_test: bool = false
var net: NetSession = null # партия по сети; null — обычная
var net_error: String = "" # непустая — сетевая партия остановлена
var _skipped_turn: bool: # идущий ход пропущен: Кукла Вуду на нём не тратится (не сохраняется)
	get: return state.skipped_turn
	set(value): state.skipped_turn = value
var _cell_pending: bool: # эффект клетки ходящего ждёт конца хода
	get: return state.cell_pending
	set(value): state.cell_pending = value
var turn_cancelled: bool: # «Сфера безмолвия» отменила текущий ход (не сохраняется)
	get: return state.turn_cancelled
	set(value): state.turn_cancelled = value
# Случайность партии (scripts/core/game_rng.gd): по номеру партии она повторяется
var game_seed: int = 0
var next_seed: int = 0 # номер следующей новой партии (тесты, повтор); 0 — случайный
var rng_rules := GameRng.new()
var rng_choices := GameRng.new()
# Решения партии (scripts/decisions/decision_log.gd): по номеру и записи партия проигрывается заново
var decision_log := DecisionLog.new()
var replay: DecisionLog = null # не null — идёт повтор: решения берутся из записи
var _auto_draft: bool = false # был ли драфт случайным с самого начала (входит в запись партии)
# Тестовые подстановки (tests/scenarios.gd): значения кубика и ответы на модальные окна по порядку
var test_rolls: Array[int] = []
var test_choices: Array = []
var event_log: Array: # журнал для статистики баланса: {kind: got|used|hero, player, id}
	get: return state.event_log
	set(value): state.event_log = value
var turn_count: int: # ходов в текущей партии (включая пропущенные)
	get: return state.turn_count
	set(value): state.turn_count = value
var play_stats: Dictionary = {} # счётчики событий партии для автотеста: ключ -> сколько раз
# Что правилам нужно кроме состояния: пульт к экрану, случайность, тестовые лазейки (scripts/core/rules/rules_context.gd)
var ctx := RulesContext.new(state, view, rng_rules, test_rolls, play_stats)

func _ready() -> void:
	camera = $Camera
	_build_game_hud()
	map_layers.build()
	modal.build()
	_build_hud()
	victory.build()
	_build_board_overlays()
	feed.build()
	overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 10
	add_child(overlay_layer)
	marks.build_start()
	_move_board_into_hud()
	map_layers.mount_animator()
	hud.apply_language()
	auto_test_button.text = I18n.t("dev.autotest")
	if _session() != null:
		_session().language_changed.connect(_on_language_changed)
	cam.move_to(cam.whole_center(), cam.fit_zoom(), 0.0)
	
	roll_button.pressed.connect(_on_roll_button_pressed)
	auto_test_button.pressed.connect(autotest.toggle)
	hud.opponent_pressed.connect(func(): hero_panel.on_portrait_pressed(1 - hero_panel.viewer_idx()))
	hud.inventory_pressed.connect(func(): hero_panel.on_portrait_pressed(hero_panel.viewer_idx()))
	hud.artifacts_pressed.connect(func(): hero_panel.on_portrait_pressed(hero_panel.viewer_idx(), true))
	hud.fullscreen_changed.connect(_on_fullscreen_changed)
	hud.hero_pressed.connect(func(): hero_panel.on_portrait_pressed(current_turn))
	pause_button.pressed.connect(pause_menu.open)
	hud.settings_pressed.connect(_on_settings_pressed)
	hud.zoom_in_pressed.connect(cam.zoom_by.bind(ZOOM_STEP))
	hud.zoom_out_pressed.connect(cam.zoom_by.bind(1.0 / ZOOM_STEP))
	
	# Прямой запуск сцены (тесты, F6) идёт без главного меню: режим по умолчанию — сразу драфт
	var sess: Node = _session()
	if DisplayServer.get_name() != "headless":
		_apply_anim_speed()
	if sess != null and sess.mode == sess.MODE_AI:
		game_mode = "ai"
		ai_difficulty = sess.ai_difficulty
	if sess != null and sess.mode == sess.MODE_ONLINE:
		online.setup(sess.online)
		if bool(sess.online.get("again", false)):
			online.rejoin() # вернулись в начатую партию: запись придёт с сервера
		else:
			start_new_game()
	elif sess != null and sess.mode == sess.MODE_CONTINUE and not SaveManager.read().is_empty():
		saves.resume(SaveManager.read())
	else:
		start_new_game()

# Кубик и крупные фразы поверх карты, под списком ленты
func _build_board_overlays() -> void:
	dice_overlay = DiceOverlay.new()
	dice_overlay.name = "DiceOverlay"
	hud.get_board_overlay().add_child(dice_overlay)
	dice_overlay.free_field = cards.dice_field

	phrases = PhraseOverlay.new()
	hud.get_board_overlay().add_child(phrases)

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
			saves.write()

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
	var overlay: Control = hud.get_board_overlay()
	
	status_label.reparent(overlay, false)
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_label.offset_left = 10
	status_label.offset_right = -GameHUD.SIDE_W - 6.0
	status_label.offset_top = -86
	status_label.custom_minimum_size = Vector2(0, 80)
	status_label.offset_bottom = -6
	status_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.mouse_filter = Control.MOUSE_FILTER_STOP
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.clip_text = false
	status_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	status_label.gui_input.connect(feed.on_status_input)
	status_label.add_theme_font_size_override("font_size", 30)
	status_label.add_theme_stylebox_override("normal", UITheme.box(Color(0.008, 0.055, 0.125, 0.94), Color("#E6B34A"), 3, 14, Vector4(16, 6, 78, 6)))
	
	auto_test_button.reparent(overlay, false)
	auto_test_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT) # справа — кнопки масштаба
	auto_test_button.offset_left = 10
	auto_test_button.offset_right = 178
	auto_test_button.offset_top = -128
	auto_test_button.offset_bottom = -94
	auto_test_button.focus_mode = Control.FOCUS_NONE
	UITheme.style_button(auto_test_button, "stone", 18)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = auto_test_button.get_theme_stylebox(st).duplicate()
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		auto_test_button.add_theme_stylebox_override(st, sb)
	auto_test_button.visible = _dev_tools_enabled()

	results_button = UITheme.make_button(I18n.t("hud.results"), "gold", 28)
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
	results_button.offset_left = 10
	results_button.offset_right = 210
	results_button.offset_top = -202
	results_button.offset_bottom = -138
	results_button.pressed.connect(pause_menu.open_results)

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
	board_viewport.size_changed.connect(cam.on_board_resized)
	hud.get_map_container().gui_input.connect(cam.on_map_input)

# --- ЖИВАЯ КАРТА ---

func _on_settings_pressed() -> void:
	if is_busy or is_modal_open or is_auto_test:
		return
	var sp := SettingsPanel.new()
	sp.in_game = true
	await pause_menu.show_overlay(sp)

# --- СОЗДАНИЕ МОДАЛЬНОГО ОКНА ---

func _is_ai_player(who: int) -> bool:
	return who >= 0 and who < players.size() and players[who].is_ai

func _set_main_buttons_disabled(disabled: bool) -> void:
	roll_button.disabled = disabled
	auto_test_button.disabled = disabled and not is_auto_test
	if disabled: # идёт ход, окно или ход ИИ: подсказки на поле и свечение кнопки гасим
		highlight_layer.clear()
		_set_end_turn_highlight(false)

# --- СТАТИСТИКА ПАРТИИ ---
# Правила счётчиков — в scripts/core/match_stats.gd; _empty_match_stats оставлен для проверок
static func _empty_match_stats() -> Dictionary:
	return MatchStats.empty()

func _reset_match_stats() -> void:
	match_stats = MatchStats.empty()
	state.fate = Fate.empty()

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
	var share: bool = net != null and replay == null and not online.is_remote(current_turn) # при повторе сервер всё это уже знает
	decision_log.add_command(command)
	if share: # вместе с отпечатком состояния: соперник сверит его со своим
		online.share_decision({"h": state_hash()})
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
	await replayer.end_check()
	if replay == null and online.is_remote(who):
		return await online.remote_answer(about, who, options)
	var replayed: bool = replay != null # ответ взят из записи: серверу его слать не нужно
	var known: Array = replayer.known_answer(about, who, options)
	var value: Variant = null
	if known.is_empty():
		value = await modal.ask(title, desc, options, false, who, header_art, hero_line, about)
	else:
		value = known[0]
	if not net_error.is_empty(): # окно закрылось уже после остановки сетевой партии
		await _net_halt
	decision_log.add_answer(str(about["kind"]), who, value)
	if net != null and not replayed:
		online.share_decision()
	return value

# То же для выбора клетки на карте
func _decide_board(about: Dictionary, title: String, desc: String, options: Array, highlights: Array, who: int) -> Variant:
	await replayer.end_check()
	if replay == null and online.is_remote(who):
		return await online.remote_answer(about, who, options)
	var replayed: bool = replay != null
	var known: Array = replayer.known_answer(about, who, options)
	var value: Variant = null
	if known.is_empty():
		value = await picker.ask(title, desc, options, highlights, who, about)
	else:
		value = known[0]
	if not net_error.is_empty(): # окно закрылось уже после остановки сетевой партии
		await _net_halt
	decision_log.add_answer(str(about["kind"]), who, value)
	if net != null and not replayed:
		online.share_decision()
	return value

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

# Отпечаток партии без того, что у телефонов может различаться
func state_hash() -> String:
	return GameState.hash_of(saves.to_dict())

# --- НОВАЯ ПАРТИЯ И ДРАФТ ---
func start_new_game(auto_draft: bool = false) -> void:
	cam.turn_zoom_depth = 0
	cam.turn_zoom_focus.clear()
	cam.reset_turn_zoom(false)
	game_over = false
	_game_started = false
	victory.overlay.visible = false
	is_busy = true
	current_turn = 0
	turn_count = 0
	event_log.clear()
	_reset_match_stats()
	_reset_turn_state()
	onboarding.reset()
	feed.recent_events.clear()
	feed.refresh()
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
		{"name": "Синий", "sprite": map_layers.sprite_for_color("Синий")},
		{"name": "Красный", "sprite": map_layers.sprite_for_color("Красный")}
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
		map_layers.make_actor(p)
	players[1].is_ai = (game_mode == "ai") # человек — игрок 1, бот — игрок 2
	
	decision_log.clear()
	_auto_draft = auto_draft or is_auto_test
	var mode_name: String = {"ai": "против ИИ", "online": "по сети"}.get(game_mode, "2 игрока")
	print("=== НОВАЯ ПАРТИЯ №%d (%s) ===" % [game_seed, mode_name])
	_in_draft = true
	await draft.run(auto_draft)
	_in_draft = false
	modal.draft_menu_button.visible = false
	await intro.play()
	
	_game_started = true
	is_busy = false
	_prepare_turn_ui() # здесь же происходит первое автосохранение

func _build_route(branch_node: Node2D) -> Array[Vector2]:
	var route: Array[Vector2] = []
	for cell in branch_node.get_children():
		route.append(cell.global_position)
	for cell in path_shared_node.get_children():
		route.append(cell.global_position)
	return route

func _prepare_turn_ui() -> void:
	if cam.turn_zoom_depth == 0 and cam.turn_zoom_active and not _turn_executing:
		cam.reset_turn_zoom(false) # в покое камера на обычном виде карты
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
		onboarding.close()
		return
	
	var p: PlayerState = players[current_turn]
	var post: bool = turn_phase == TurnPhase.POST_MOVE
	var remote: bool = online.is_remote(current_turn)
	_set_main_buttons_disabled(is_auto_test or replay != null or p.is_ai or remote)
	auto_test_button.disabled = p.is_ai or net != null
	if _follow_enabled():
		cam.view_zone(cam.zone_of(p.step))
	saves.write()
	if hud.fullscreen and not post and not p.is_ai and not remote:
		hud.set_fullscreen(false) # начался ход игрока: ему нужны кнопки
	timer.sync_turn_timer()
	
	hero_panel.refresh_slots()
	_refresh_turn_texts()
	
	_set_end_turn_highlight(post and not p.is_ai and not remote and not is_auto_test and not _has_post_move_actions(current_turn))
	picker.refresh_passive_highlights()
	onboarding.update()
	
	if is_auto_test or replay != null: # ходы ведёт _run_auto_test или replay_record
		return
	if remote:
		online.take_command.call_deferred()
	elif p.is_ai: # ход ИИ начинается сам
		ai_player.take_turn.call_deferred()
	elif not post and p.skip_turns > 0 and not _auto_skip_running:
		_set_main_buttons_disabled(true)
		hud.set_roll_text(I18n.t("hud.skipping"))
		_auto_skip_running = true
		_auto_skip_turn.call_deferred()

# Шапка, кнопка броска и плашка событий для идущего хода
func _refresh_turn_texts() -> void:
	var p: PlayerState = players[current_turn]
	var post: bool = turn_phase == TurnPhase.POST_MOVE
	var turn_title: String = I18n.t("hud.turn_of") % (GameData.hero_short(p.hero_id) if not p.hero_id.is_empty() else p.display_name())
	if game_mode == "ai":
		turn_title = I18n.t("hud.ai_turn") if p.is_ai else I18n.t("hud.your_turn")
	elif net != null:
		turn_title = I18n.t("hud.opp_turn") if online.is_remote(current_turn) else I18n.t("hud.your_turn")
	hud.set_turn_status(turn_title, _turn_number())

	hud.set_roll_mode(post)
	if online.is_remote(current_turn):
		hud.set_roll_text(I18n.t("online.waiting"))
	elif post:
		hud.set_roll_text(I18n.t("hud.end_turn"))
	else:
		hud.set_roll_text(I18n.t("hud.skipping") if p.skip_turns > 0 else I18n.t("hud.roll"))

	# Плашка показывает последнее событие; приглашение к ходу — только пока лента пуста
	if feed.recent_events.is_empty():
		status_label.text = I18n.t("hud.status") % [p.display_name(), p.step]
	else:
		status_label.text = feed.recent_events.back()["text"]

# Смена языка во время партии (из настроек в меню паузы). Уже записанные события ленты остаются как были.
func _on_language_changed(_lang: String) -> void:
	hud.apply_language()
	for node in find_children("*", "", true, false):
		if node.has_meta("i18n_key"):
			node.set("text", I18n.t(node.get_meta("i18n_key")))
	auto_test_button.text = I18n.t("dev.stop" if is_auto_test else "dev.autotest")
	marks.start_mark.refresh()
	player_info.close()
	cell_hints.close()
	if players.size() < 2:
		return
	hero_panel.refresh_slots()
	feed.refresh()
	if game_over:
		hud.set_roll_text(I18n.t("hud.again"))
		hud.set_turn_status(I18n.t("hud.over"), turn_count)
		var shown: bool = victory.overlay.visible
		for p in players:
			if p.step >= p.route.size() - 1:
				victory.show(p)
		victory.overlay.visible = shown
	elif _game_started:
		_refresh_turn_texts()
		status_label.text = I18n.t("hud.status") % [players[current_turn].display_name(), players[current_turn].step]
	if onboarding.popup != null:
		var step: String = onboarding.current_step
		onboarding.close()
		onboarding.seen.erase(step)
		onboarding.show(step, I18n.t(onboarding.STEPS[step][0]), I18n.t(onboarding.STEPS[step][1]))

# Пропускаемый ход человека проходит сам после короткой паузы
func _auto_skip_turn() -> void:
	var idx: int = current_turn
	var p: PlayerState = players[idx]
	if game_over or is_auto_test or is_busy or is_modal_open or timer.pending or p.is_ai \
			or turn_phase != TurnPhase.PRE_ROLL or p.skip_turns <= 0:
		_auto_skip_running = false
		return
	is_busy = true
	feed.push(I18n.t("log.skips") % [p.display_name(), p.skip_turns - 1])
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
	onboarding.leave()
	is_busy = true
	_set_main_buttons_disabled(true)
	await TurnRules.finish(ctx) # атака чудища, сброс одноходовых эффектов, передача хода
	_turn_executing = false
	timer.timed_out = false
	timer.pending = false
	is_busy = false
	_prepare_turn_ui()

func _reset_turn_state() -> void:
	_skipped_turn = false
	turn_phase = TurnPhase.PRE_ROLL
	_turn_executing = false
	_auto_skip_running = false
	_skip_announced = false
	timer.timed_out = false
	timer.pending = false
	_monster_pending = false
	_cell_pending = false
	state.turn_ending = false
	state.roll_walk = false
	state.linked = false
	if phrases != null:
		phrases.clear()
	timer.turn_key = ""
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
			or (net != null and (game_over or online.is_remote(current_turn))):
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

# --- КНОПКИ ГЕРОЕВ И ОКНО ГЕРОЯ ---

# Карта на весь экран: панели, карточки и лента спрятаны, камера заново вписывает поле
func _on_fullscreen_changed(on: bool) -> void:
	cards.row_box.visible = not on
	status_label.visible = not on
	auto_test_button.visible = not on and _dev_tools_enabled()
	if on and feed.is_open:
		feed.toggle()
	cam.on_board_resized()

# Ход: бросок идёт на обычном виде карты, камера приближается к герою уже при движении (_move_player_to)
func _execute_turn() -> void:
	await _execute_turn_body()

func _execute_turn_body() -> void:
	var idx: int = current_turn
	var p: PlayerState = players[idx]
	onboarding.leave()
	is_busy = true
	_turn_executing = true
	_set_main_buttons_disabled(true)

	# правила хода — в TurnRules.play; здесь только то, что касается экрана, таймеров, ИИ и автотеста
	var announced: bool = _skip_announced
	_skip_announced = false
	var outcome: int = await TurnRules.play(ctx, idx, announced)
	if outcome == TurnRules.Outcome.SKIPPED:
		if is_auto_test:
			await get_tree().create_timer(0.45).timeout
		await _end_turn()
		return
	if outcome == TurnRules.Outcome.CANCELLED:
		await _end_turn()
		return

	if outcome == TurnRules.Outcome.GAME_OVER:
		_turn_executing = false
		is_busy = false
		_prepare_turn_ui()
		return
	_turn_executing = false
	if replay != null: # дальше решает запись
		is_busy = false
		_prepare_turn_ui()
		return
	if timer.timed_out: # время вышло: игра сама завершает ход — обычным действием, оно попадёт в запись
		await do_command({"c": "end"})
		return
	if is_auto_test:
		# боты цикла автотеста играют и ход после движения; сценарии завершают ход сразу
		if autotest.running:
			await autotest.auto_post_move(idx)
			if game_over:
				is_busy = false
				_prepare_turn_ui()
				return
		if is_auto_test: # автотест могли остановить во время действий бота
			await do_command({"c": "end"})
			return
	if p.is_ai:
		await ai_player.finish_turn()
		return
	is_busy = false
	_prepare_turn_ui()

# --- ПРАВИЛА ПАРТИИ: переходники ---
# Сами правила лежат в scripts/core/rules/*_rules.gd (статические функции над RulesContext: состояние партии + пульт к экрану).
# Здесь остались однострочные переходники под прежними именами: их зовут тесты, ИИ, автотест и сеть.

# Безопасная проверка отмены: значения опций бывают int/bool/String,
# а сравнение int == String в Godot 4 — ошибка выполнения.
func _is_cancel(val: Variant) -> bool:
	return RulesContext.is_cancel(val)

func _count_stat(key: String, player_idx: int) -> void:
	state.count_stat(key, player_idx)

# Артефакты, доступные для выбора: «подземные» открываются только с Портала и в Подземелье
# Правила без ожиданий лежат в scripts/core/rules/*_rules.gd; здесь переходники с прежними именами
func _artifact_pool(allow_dungeon: bool) -> Array[String]:
	return ArtifactRules.pool(state, allow_dungeon)

func _grant_artifact_choice(player_idx: int, title: String, starter: bool = false, allow_dungeon: bool = false) -> void:
	await ArtifactRules.grant_choice(ctx, player_idx, title, starter, allow_dungeon)

func _use_artifact(player_idx: int, aid: String, reactive: bool = false) -> bool:
	return await ArtifactRules.use(ctx, player_idx, aid, reactive)

# Почему сила героя сейчас недоступна ("" — можно применять).
# Общая проверка для окна героя и для автотеста.
func _hero_power_block_reason(player_idx: int) -> String:
	return HeroRules.power_block_reason(state, player_idx)

func _activate_hero_power(player_idx: int) -> void:
	await HeroRules.activate(ctx, player_idx)

func _has_trap_at(cell_idx: int) -> bool:
	return MoveRules.has_trap_at(state, cell_idx)

func _remove_trap(trap: Dictionary) -> void:
	TrapRules.remove(ctx, trap)

func _clear_traps() -> void:
	TrapRules.clear(ctx)

func _roll_dice_for(player_idx: int, is_turn_roll: bool = false) -> int:
	return await DiceRules.roll_dice_for(ctx, player_idx, is_turn_roll)

# Куда на самом деле придёт герой: границы маршрута, портал и «Сторожевой пёс».
# Возвращает {step, via_portal, blocked}. Общий расчёт для движения и подсветки клеток.
func _resolve_destination(player_idx: int, new_step: int, is_teleport: bool = false) -> Dictionary:
	return MoveRules.resolve_destination(state, player_idx, new_step, is_teleport)

func _move_player_to(player_idx: int, new_step: int, is_teleport: bool = false, chain_depth: int = 0) -> void:
	await MoveRules.move_player_to(ctx, player_idx, new_step, is_teleport, chain_depth)

func _move_player_body(player_idx: int, new_step: int, is_teleport: bool = false, chain_depth: int = 0) -> void:
	await MoveRules.move_player_body(ctx, player_idx, new_step, is_teleport, chain_depth)

func _arrive_at_cell(player_idx: int, chain_depth: int = 0) -> void:
	await MoveRules.arrive_at_cell(ctx, player_idx, chain_depth)

func _swap_places(player_idx: int) -> void:
	await MoveRules.swap_places(ctx, player_idx)

func _monster_attack(player_idx: int, monster_id: String) -> void:
	await MonsterRules.attack(ctx, player_idx, monster_id)

func _get_cell_effect(p: PlayerState) -> Dictionary:
	return MoveRules.cell_effect(p)

func _resolve_cell_effect(player_idx: int, chain_depth: int) -> void:
	await CellRules.resolve_cell_effect(ctx, player_idx, chain_depth)

func _run_duel(initiator_idx: int, is_richard_duel: bool = false, chain_depth: int = 0) -> void:
	await CellRules.run_duel(ctx, initiator_idx, is_richard_duel, chain_depth)

# Расстояние между героями на общем треке (клетки 32–90). -1, если кто-то из них ещё на личной ветке:
# левая и правая ветки — разные дорожки, герои на них не пересекаются.
func _shared_distance(player_idx: int) -> int:
	return MoveRules.shared_distance(state, player_idx)

func _give_artifact(player_idx: int, aid: String) -> void:
	ArtifactRules.give(state, player_idx, aid)

func _artifact_title(player_idx: int, aid: String) -> String:
	return ArtifactRules.title(state, player_idx, aid)

func _artifact_block_reason(player_idx: int, aid: String, reactive: bool = false) -> String:
	return ArtifactRules.block_reason(state, player_idx, aid, reactive)

func _voodoo_blocks(player_idx: int) -> bool:
	return ArtifactRules.voodoo_blocks(state, player_idx)

func _spawn_trap(cell_idx: int, owner_idx: int, kind: String) -> void:
	TrapRules.spawn(ctx, cell_idx, owner_idx, kind)

# Один бросок d6 (в тестах значения можно подменить через test_rolls)
func _base_roll() -> int:
	return ctx.base_roll()

func _consume_artifact(player_idx: int, aid: String) -> void:
	ArtifactRules.consume(ctx, player_idx, aid)

func _artifact_negated(actor_idx: int, aid: String) -> bool:
	return await ReactionRules.artifact_negated(ctx, actor_idx, aid)

func _hero_negated(hero_owner_idx: int) -> bool:
	return await ReactionRules.hero_negated(ctx, hero_owner_idx)

func _monster_window(victim_idx: int, monster_id: String) -> String:
	return await MonsterRules.window(ctx, victim_idx, monster_id)

func _roll_window(roller_idx: int, result: int = 0) -> void:
	await ReactionRules.roll_window(ctx, roller_idx, result)

# Запись в журнал событий партии для таблиц баланса (tests/autorun.gd)
func _log_event(kind: String, player_idx: int, id: String) -> void:
	state.log_event(kind, player_idx, id)

# Счётчик событий для автотеста (см. tests/autorun.gd)
func _stat(key: String) -> void:
	ctx.stat(key)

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
		need = maxf(seconds, clampf(0.45 + float(text.length()) * 0.012, 0.6, 1.3))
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

func _input(event: InputEvent) -> void:
	if (_waiting_readable or shows.current_relic != null) and ((event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventKey and event.pressed and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])):
		_wait_skip = true
		if is_instance_valid(shows.current_relic):
			shows.current_relic.skip()
	if _intro_active:
		var skip: bool = (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventKey and event.pressed and event.keycode == KEY_SPACE)
		if skip:
			_intro_done.emit()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		cam.cycle_view()
		get_viewport().set_input_as_handled()

# --- HUD: карточки игроков, кнопки обзора, вступление ---
func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 5
	add_child(hud_layer)
	cards.build()
	_build_view_menu()
	marks.build_finish()
	modal.build_peek_button()
	get_viewport().size_changed.connect(func(): cam.place_view_ui.call_deferred())
	cam.refresh_view_ui()
	intro.build()

# Кнопки обзора «Гора / Подземелье / Весь стол»: видны, пока выбирают клетку
func _build_view_menu() -> void:
	var titles := {cam.ZONE_MOUNTAIN: I18n.t("zone.mountain"), cam.ZONE_DUNGEON: I18n.t("zone.dungeon"), cam.ZONE_ALL: I18n.t("zone.all")}
	cam.view_menu = HBoxContainer.new()
	cam.view_menu.add_theme_constant_override("separation", 10)
	hud_layer.add_child(cam.view_menu)
	for zone in [cam.ZONE_MOUNTAIN, cam.ZONE_DUNGEON, cam.ZONE_ALL]:
		var b := Button.new()
		b.text = titles[zone]
		b.set_meta("i18n_key", "zone." + zone)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE # Tab не должен переключать фокус кнопок
		b.custom_minimum_size = Vector2(0, VIEW_HEIGHT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.style_button(b, "view", 30)
		b.pressed.connect(cam.on_view_button_pressed.bind(zone))
		cam.view_menu.add_child(b)
		cam.view_buttons[zone] = b
	cam.update_view_buttons()

func _token_color(p: PlayerState) -> Color:
	return UITheme.P1_COLOR if p.base_name.begins_with("Синий") else UITheme.P2_COLOR

static func _turns_word(n: int) -> String:
	return I18n.word("plural.turn", n)

func _process(delta: float) -> void:
	onboarding.layout()
	timer.tick(delta)
	if pause_button != null:
		pause_button.disabled = pause_menu.blocked()
	if results_button != null:
		results_button.visible = game_over and not victory.overlay.visible and not is_auto_test and not is_modal_open
	if world_animator != null:
		world_animator.fast_mode = _fast_mode()
	if players.size() < 2 or cards.names.size() < 2:
		return
	if phrases != null:
		phrases.held = shows.marks_hold # фраза появляется с ударом
	hero_panel.refresh_slots()
	map_layers.layout_tokens(delta)
	map_layers.sync_actors()
	cam.update_turn_follow(delta)
	cards.update()

# --- ОНБОРДИНГ ПЕРВОЙ ПАРТИИ ---

# --- ВЫБОР ЦЕЛИ НА КАРТЕ ---

# --- СВЕДЕНИЯ ОБ ИГРОКЕ ---

# --- КРУПНЫЕ ФРАЗЫ И КОМБО ---
