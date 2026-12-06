extends Node2D

const AUTO_TEST_SPEED: float = 3.0
const AUTO_TEST_HERO_CHANCE: float = 0.2 # шанс применить силу героя перед ходом в автотесте
const MAX_CHAIN_DEPTH: int = 12

signal _modal_selected(value: Variant)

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
@onready var roll_button: Button = $UI/RollButton
@onready var auto_test_button: Button = $UI/AutoTestButton

# Динамический UI (создаётся кодом)
var artifacts_button: Button
var heroes_button: Button
var modal_overlay: ColorRect
var modal_title: Label
var modal_desc: Label
var modal_list_container: VBoxContainer
var modal_grid_container: GridContainer
var skeleton_markers_root: Node2D

var players: Array[PlayerState] = []
var available_artifacts: Array[String] = [] # каждый артефакт существует в одном экземпляре на партию
var skeleton_traps: Array = [] # [{cell: int, owner: int, node: Node2D}]

var current_turn: int = 0
var is_busy: bool = false
var is_modal_open: bool = false
var game_over: bool = false
var is_auto_test: bool = false

func _ready() -> void:
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_dynamic_ui()
	
	roll_button.pressed.connect(_on_roll_button_pressed)
	auto_test_button.pressed.connect(_on_auto_test_button_pressed)
	artifacts_button.pressed.connect(_on_artifacts_button_pressed)
	heroes_button.pressed.connect(_on_heroes_button_pressed)
	
	start_new_game()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# --- СОЗДАНИЕ ДОПОЛНИТЕЛЬНЫХ КНОПОК И МОДАЛЬНОГО ОКНА ---
func _build_dynamic_ui() -> void:
	skeleton_markers_root = Node2D.new()
	skeleton_markers_root.name = "SkeletonMarkers"
	add_child(skeleton_markers_root)
	
	artifacts_button = Button.new()
	artifacts_button.text = "Артефакты (0)"
	artifacts_button.position = Vector2(80, 1825)
	artifacts_button.size = Vector2(440, 80)
	artifacts_button.add_theme_font_size_override("font_size", 28)
	ui_layer.add_child(artifacts_button)
	
	heroes_button = Button.new()
	heroes_button.text = "Силы героев"
	heroes_button.position = Vector2(560, 1825)
	heroes_button.size = Vector2(440, 80)
	heroes_button.add_theme_font_size_override("font_size", 28)
	ui_layer.add_child(heroes_button)
	
	modal_overlay = ColorRect.new()
	modal_overlay.color = Color(0, 0, 0, 0.78)
	modal_overlay.position = Vector2.ZERO
	modal_overlay.size = Vector2(1080, 1920)
	modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_overlay.visible = false
	ui_layer.add_child(modal_overlay)
	
	var panel := PanelContainer.new()
	panel.position = Vector2(60, 220)
	panel.size = Vector2(960, 1460)
	modal_overlay.add_child(panel)
	
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)
	
	modal_title = Label.new()
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_title.add_theme_font_size_override("font_size", 36)
	vbox.add_child(modal_title)
	
	modal_desc = Label.new()
	modal_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_desc.add_theme_font_size_override("font_size", 24)
	vbox.add_child(modal_desc)
	
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	
	var content_holder := VBoxContainer.new()
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_holder.add_theme_constant_override("separation", 14)
	scroll.add_child(content_holder)
	
	modal_list_container = VBoxContainer.new()
	modal_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_list_container.add_theme_constant_override("separation", 14)
	content_holder.add_child(modal_list_container)
	
	modal_grid_container = GridContainer.new()
	modal_grid_container.columns = 6
	modal_grid_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_grid_container.add_theme_constant_override("h_separation", 10)
	modal_grid_container.add_theme_constant_override("v_separation", 10)
	content_holder.add_child(modal_grid_container)

func _ask_modal(title: String, desc: String, options: Array, use_grid: bool = false) -> Variant:
	if is_auto_test:
		await get_tree().create_timer(0.15).timeout
		var valid: Array = options.filter(func(o): return not o.get("disabled", false) and not _is_cancel(o.get("value")))
		if valid.is_empty():
			return null
		return valid.pick_random()["value"]
	
	is_modal_open = true
	_set_main_buttons_disabled(true)
	
	modal_title.text = title
	modal_desc.text = desc
	modal_desc.visible = not desc.is_empty()
	
	for child in modal_list_container.get_children():
		child.queue_free()
	for child in modal_grid_container.get_children():
		child.queue_free()
	
	modal_list_container.visible = not use_grid
	modal_grid_container.visible = use_grid
	var target_box: Container = modal_grid_container if use_grid else modal_list_container
	
	for opt in options:
		var btn := Button.new()
		btn.text = opt["label"]
		btn.disabled = opt.get("disabled", false)
		btn.custom_minimum_size = Vector2(130, 82) if use_grid else Vector2(0, 96)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 26 if use_grid else 24)
		btn.pressed.connect(_on_modal_btn_pressed.bind(opt["value"]))
		target_box.add_child(btn)
	
	modal_overlay.visible = true
	var chosen: Variant = await _modal_selected
	modal_overlay.visible = false
	is_modal_open = false
	return chosen

# Безопасная проверка отмены: значения опций бывают int/bool/String,
# а сравнение int == String в Godot 4 — ошибка выполнения.
func _is_cancel(val: Variant) -> bool:
	return val == null or (val is String and val == "__cancel__")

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
	is_busy = true
	current_turn = 0
	
	available_artifacts.clear()
	for id in GameData.ARTIFACTS.keys():
		available_artifacts.append(id)
	_clear_skeletons()
	
	var left_route: Array[Vector2] = _build_route(path_p1_node)
	var right_route: Array[Vector2] = _build_route(path_p2_node)
	if right_route.is_empty():
		right_route = left_route.duplicate()
	
	var candidates := [
		{"name": "Синий", "sprite": player1_sprite},
		{"name": "Красный", "sprite": player2_sprite}
	]
	candidates.shuffle()
	
	players = [
		PlayerState.new(candidates[0]["name"] + " Л", "left", candidates[0]["sprite"], left_route, Vector2(-14, 0)),
		PlayerState.new(candidates[1]["name"] + " П", "right", candidates[1]["sprite"], right_route, Vector2(14, 0))
	]
	
	for p in players:
		p.sprite.global_position = p.route[0] + p.offset
	
	print("=== НОВАЯ ПАРТИЯ ===")
	await _run_draft(auto_draft)
	
	is_busy = false
	_prepare_turn_ui()

func _run_draft(force_random: bool = false) -> void:
	var free_heroes: Array[String] = []
	for hid in GameData.HEROES.keys():
		free_heroes.append(hid)
	
	var quick_random: bool = force_random or is_auto_test
	
	# 1. Выбор героев
	for i in players.size():
		if quick_random:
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
				"value": hid
			})
		
		var chosen = await _ask_modal("Выбор героя: %s" % players[i].base_name, "Выберите персонажа для партии", opts)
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
		if quick_random:
			var aid: String = available_artifacts.pick_random()
			available_artifacts.erase(aid)
			players[i].artifacts.append(aid)
			print("Старт: %s получил «%s»" % [players[i].display_name(), GameData.ARTIFACTS[aid]["name"]])
		else:
			await _grant_artifact_choice(i, "Стартовый артефакт: %s" % players[i].display_name())

func _assign_hero(p: PlayerState, hid: String) -> void:
	p.hero_id = hid
	p.hero_uses = GameData.HEROES[hid]["uses"]
	print("Герой: %s -> %s" % [p.base_name, GameData.HEROES[hid]["name"]])

func _build_route(branch_node: Node2D) -> Array[Vector2]:
	var route: Array[Vector2] = []
	for cell in branch_node.get_children():
		route.append(cell.global_position)
	for cell in path_shared_node.get_children():
		route.append(cell.global_position)
	return route

func _prepare_turn_ui() -> void:
	if game_over:
		roll_button.text = "Сыграть еще раз"
		roll_button.disabled = is_auto_test
		artifacts_button.disabled = true
		heroes_button.disabled = true
		auto_test_button.disabled = false
		return
	
	var p: PlayerState = players[current_turn]
	_set_main_buttons_disabled(is_auto_test)
	auto_test_button.disabled = false
	
	artifacts_button.text = "Артефакты (%d)" % p.artifacts.size()
	heroes_button.text = "Сила героя (%d)" % p.hero_uses
	
	var mod_txt: String = ""
	if p.dice_modifier != 0:
		mod_txt = " | Куб:%+d" % p.dice_modifier
	
	if p.skip_turns > 0:
		roll_button.text = "Пропустить ход (%d)" % p.skip_turns
		status_label.text = "%s пропускает ход (осталось: %d)" % [p.display_name(), p.skip_turns]
	else:
		roll_button.text = "Бросить кубик"
		status_label.text = "Ходит %s | Кл:%d%s" % [p.display_name(), p.step, mod_txt]

# --- ОБРАБОТЧИКИ КНОПОК ---
func _on_roll_button_pressed() -> void:
	if is_auto_test or is_busy or is_modal_open:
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
			if _hero_power_block_reason(i).is_empty() and randf() < AUTO_TEST_HERO_CHANCE:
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
		if p.skip_turns == 0 and not p.artifacts.is_empty() and randf() < 0.4:
			is_busy = true
			await _use_artifact(current_turn, p.artifacts[0])
			is_busy = false
			if game_over or not is_auto_test:
				break
		
		await _execute_turn()
		if is_auto_test and not game_over:
			await get_tree().create_timer(0.35).timeout
	
	_stop_auto_test()

func _stop_auto_test() -> void:
	is_auto_test = false
	Engine.time_scale = 1.0
	auto_test_button.text = "Запустить тест"
	if not is_busy and not is_modal_open:
		_prepare_turn_ui()

# --- АРТЕФАКТЫ ---
func _on_artifacts_button_pressed() -> void:
	if is_busy or is_modal_open or game_over or is_auto_test:
		return
	
	var p: PlayerState = players[current_turn]
	var opts: Array = []
	for aid in p.artifacts:
		var a: Dictionary = GameData.ARTIFACTS[aid]
		opts.append({"label": "%s\n%s" % [a["name"], a["desc"]], "value": aid})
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
		opts.append({"label": "%s\n%s" % [a["name"], a["desc"]], "value": aid})
	
	var chosen = await _ask_modal(title, "Выберите один артефакт из доступных:", opts)
	if chosen != null and chosen in available_artifacts:
		available_artifacts.erase(chosen)
		players[player_idx].artifacts.append(chosen)
		var aname: String = GameData.ARTIFACTS[chosen]["name"]
		status_label.text = "%s получил: %s" % [players[player_idx].display_name(), aname]
		print("Артефакт: %s выбрал «%s»" % [players[player_idx].display_name(), aname])
		await get_tree().create_timer(0.7).timeout

func _use_artifact(player_idx: int, aid: String) -> void:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	var aname: String = GameData.ARTIFACTS[aid]["name"]
	
	var chosen_val: Variant = null
	
	match aid:
		"diamond_arrow":
			var opts := []
			for n in range(1, 6):
				opts.append({"label": "Назад на %d" % n, "value": n})
			opts.append({"label": "Отмена", "value": "__cancel__"})
			chosen_val = await _ask_modal(aname, "На сколько клеток отодвинуть %s назад?" % opp.display_name(), opts)
			if _is_cancel(chosen_val):
				return
		"sword_of_honor":
			var opts := []
			for n in range(1, 6):
				opts.append({"label": "Вперёд на %d" % n, "value": n})
			opts.append({"label": "Отмена", "value": "__cancel__"})
			chosen_val = await _ask_modal(aname, "На сколько клеток продвинуть своего героя вперёд?", opts)
			if _is_cancel(chosen_val):
				return
		"lords_mark":
			var opts := []
			for delta in [-3, -2, -1, 1, 2, 3]:
				var dir_txt := "Вперёд на %d" % delta if delta > 0 else "Назад на %d" % abs(delta)
				opts.append({"label": dir_txt, "value": delta})
			opts.append({"label": "Отмена", "value": "__cancel__"})
			chosen_val = await _ask_modal(aname, "Куда передвинуть %s?" % opp.display_name(), opts)
			if _is_cancel(chosen_val):
				return
	
	# Сыгранный артефакт уходит из игры насовсем
	p.artifacts.erase(aid)
	print("Применён артефакт: %s -> «%s»" % [p.display_name(), aname])
	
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

# --- СИЛЫ ГЕРОЕВ (МОЖНО В СВОЙ И В ЧУЖОЙ ХОД) ---
func _on_heroes_button_pressed() -> void:
	if is_busy or is_modal_open or game_over or is_auto_test:
		return
	
	var opts: Array = []
	for i in players.size():
		var p: PlayerState = players[i]
		var h: Dictionary = GameData.HEROES[p.hero_id]
		var note: String = _hero_power_block_reason(i)

		opts.append({
			"label": "%s — «%s» (ост: %d)%s\n%s" % [p.display_name(), h["ability"], p.hero_uses, note, h["desc"]],
			"value": i,
			"disabled": not note.is_empty()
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
	var dist := absi(p.step - players[1 - player_idx].step)
	match p.hero_id:
		"jane":
			if dist > 2:
				return " [нужна дистанция <= 2, сейчас %d]" % dist
		"chuck":
			if dist < 1 or dist > 2:
				return " [нужна дистанция 1–2, сейчас %d]" % dist
	return ""

func _activate_hero_power(player_idx: int) -> void:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	
	if not _hero_power_block_reason(player_idx).is_empty():
		return

	match p.hero_id:
		"charlie":
			p.hero_uses -= 1
			p.guard_active = true
			status_label.text = "Сторожевой пёс! %s не пропустит врага в следующий ход" % p.display_name()
			print("Сила Чарли активирована на клетке %d" % p.step)
			await get_tree().create_timer(1.0).timeout
			
		"jane":
			if absi(p.step - opp.step) > 2:
				return
			p.hero_uses -= 1
			p.shadow_active = true
			status_label.text = "Шаг в тени! %s привязалась к %s" % [p.display_name(), opp.display_name()]
			print("Сила Джейн активирована (цель: %s)" % opp.display_name())
			await get_tree().create_timer(1.0).timeout
			
		"chuck":
			var diff: int = opp.step - p.step
			if absi(diff) < 1 or absi(diff) > 2:
				return
			p.hero_uses -= 1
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
					grid_opts.append({"label": str(c), "value": c, "disabled": c in picked_cells or _has_trap_at(c)}) # не более одной ловушки на клетку
				var chosen = await _ask_modal("Бросить кости (%d/2)" % slot, "Выберите клетку для скелета:", grid_opts, true)
				if chosen == null:
					return
				picked_cells.append(int(chosen))
			
			p.hero_uses -= 1
			for c in picked_cells:
				_spawn_skeleton_trap(c, player_idx)
			status_label.text = "Скайрон призвал скелетов на клетки %d и %d!" % [picked_cells[0], picked_cells[1]]
			print("Сила Скайрона: скелеты на клетках %s" % [str(picked_cells)])
			await get_tree().create_timer(1.0).timeout
			
		"false_richard":
			p.hero_uses -= 1
			await _run_duel(player_idx, true)

func _spawn_skeleton_trap(cell_idx: int, owner_idx: int) -> void:
	var opp: PlayerState = players[1 - owner_idx]
	var marker := Node2D.new()
	marker.global_position = opp.route[cell_idx]
	
	var lbl := Label.new()
	lbl.text = "SK"
	lbl.position = Vector2(-18, -38)
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 6)
	marker.add_child(lbl)
	
	skeleton_markers_root.add_child(marker)
	skeleton_traps.append({"cell": cell_idx, "owner": owner_idx, "node": marker})

func _has_trap_at(cell_idx: int) -> bool:
	for trap in skeleton_traps:
		if trap["cell"] == cell_idx:
			return true
	return false

# Сработавший скелет исчезает с поля
func _remove_trap(trap: Dictionary) -> void:
	skeleton_traps.erase(trap)
	if is_instance_valid(trap["node"]):
		trap["node"].queue_free()

func _clear_skeletons() -> void:
	for trap in skeleton_traps:
		if is_instance_valid(trap["node"]):
			trap["node"].queue_free()
	skeleton_traps.clear()

# --- БРОСОК КУБИКА + РЕАКЦИЯ ФАТИХА ---
func _roll_dice_for(player_idx: int) -> int:
	var p: PlayerState = players[player_idx]
	var opp_idx: int = 1 - player_idx
	var opp: PlayerState = players[opp_idx]
	
	while true:
		var raw: int = randi_range(1, 6)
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
				var ans = await _ask_modal("Невидимые страницы (%s)" % opp.display_name(), "%s выбросил %d%s. Перебросить?" % [p.display_name(), result, mod_note], opts)
				reroll = (ans == true)
			
			if reroll:
				opp.hero_uses -= 1
				status_label.text = "Фатих отменяет бросок %d! Переброс..." % result
				print("Фатих заставил %s перебросить %d (ост. зарядов: %d)" % [p.display_name(), result, opp.hero_uses])
				await get_tree().create_timer(0.7).timeout
				continue
		
		return result
	return 1

# --- ОСНОВНОЙ ХОД И ДВИЖЕНИЕ ---
func _execute_turn() -> void:
	var p: PlayerState = players[current_turn]
	var opp: PlayerState = players[1 - current_turn]
	is_busy = true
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
	
	var dice: int = await _roll_dice_for(current_turn)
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
	if opp.guard_active and new_step > old_step and old_step < opp.step and new_step >= opp.step:
		new_step = opp.step - 1
		status_label.text = "Сторожевой пёс! %s остановлен на клетке %d" % [p.display_name(), new_step]
		print("Чарли заблокировал проход %s на клетке %d" % [p.display_name(), new_step])
		if new_step != old_step:
			await get_tree().create_timer(0.4).timeout

	# Если Чарли не пустил на 34, портал не пройден
	if via_portal and new_step < GameData.PORTAL_TO:
		via_portal = false

	# Движения нет (0 шагов, полная блокировка, упор в границу) — эффект клетки повторно не срабатывает
	if new_step == old_step:
		return

	if via_portal:
		# 1) дойти (или прыгнуть) до 33, 2) перенос на 34, 3) сразу выбор артефакта, 4) дошагать остаток
		if is_teleport:
			await _animate_jump(p, GameData.PORTAL_FROM)
		else:
			await _animate_walk(p, old_step, GameData.PORTAL_FROM)
		status_label.text = "Портал! %s переносится на клетку %d" % [p.display_name(), GameData.PORTAL_TO]
		print("Портал: %s (%d -> %d)" % [p.display_name(), GameData.PORTAL_FROM, GameData.PORTAL_TO])
		await get_tree().create_timer(0.5).timeout
		await _animate_jump(p, GameData.PORTAL_TO)
		p.step = GameData.PORTAL_TO
		await _grant_artifact_choice(player_idx, "Портал %d → %d — Новый артефакт (%s)" % [GameData.PORTAL_FROM, GameData.PORTAL_TO, p.display_name()])
		await _animate_walk(p, GameData.PORTAL_TO, new_step)
	elif is_teleport:
		await _animate_jump(p, new_step)
	else:
		await _animate_walk(p, old_step, new_step)

	p.step = new_step

	# Проверка победы
	if p.step >= max_index:
		game_over = true
		status_label.text = "Победил: %s!" % p.display_name()
		print("ПОБЕДА: %s достиг клетки %d" % [p.display_name(), p.step])
		return

	# Срабатывание «Шага в тени» Джейн после перемещения цели
	if opp.shadow_active:
		opp.shadow_active = false
		var shadow_dest: int = maxi(0, p.step - 1)
		status_label.text = "Шаг в тени! %s переносится на клетку %d!" % [opp.display_name(), shadow_dest]
		print("Джейн переносится вслед за %s на клетку %d" % [p.display_name(), shadow_dest])
		await get_tree().create_timer(0.6).timeout
		await _move_player_to(opp_idx, shadow_dest, true, chain_depth + 1)
		if game_over:
			return

	# Проверка скелетов Скайрона
	for trap in skeleton_traps:
		if trap["cell"] == p.step and trap["owner"] != player_idx:
			status_label.text = "Скелет на клетке %d! %s отходит на 2 назад" % [p.step, p.display_name()]
			print("Скелет-ловушка на %d отбросил %s на -2" % [p.step, p.display_name()])
			_remove_trap(trap)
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

# Атака чудища: пропуск ходов. Сюда же позже подключатся реакции (Щит героя, Аркан пустоты)
func _monster_attack(player_idx: int, monster_id: String) -> void:
	var p: PlayerState = players[player_idx]
	var m: Dictionary = GameData.MONSTERS[monster_id]
	p.skip_turns += int(m["skip"])
	status_label.text = "Клетка %d: %s! %s пропускает ходов: %d" % [p.step, m["name"], p.display_name(), m["skip"]]
	print("Чудище «%s» (клетка %d): %s +%d пропуск(а)" % [m["name"], p.step, p.display_name(), m["skip"]])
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
