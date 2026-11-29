extends Node2D

# Скорость автотеста (1.0 — обычная, 3.0 — быстрее в 3 раза)
const AUTO_TEST_SPEED: float = 3.0

# --- КОНФИГУРАЦИЯ КЛЕТОК ---
const LEFT_CELLS: Dictionary = {
	4:  {"skip": 1},
	5:  {"teleport": 10},
	9:  {"skip": 1},
	13: {"push_enemy": 4},
	16: {"duel": true},
	18: {"teleport": 10},
	22: {"teleport": 19},
	23: {"artifact": true},
	24: {"artifact": true},
	25: {"artifact": true},
	30: {"artifact": true, "duel": true},
}

const RIGHT_CELLS: Dictionary = {
	4:  {"skip": 1},
	5:  {"teleport": 10},
	7:  {"skip": 1},
	12: {"duel": true},
	16: {"push_enemy": 4},
	18: {"teleport": 10},
	22: {"teleport": 19},
	23: {"artifact": true},
	24: {"artifact": true},
	25: {"artifact": true},
	30: {"artifact": true, "duel": true},
}

const SHARED_CELLS: Dictionary = {
	32: {"teleport": 29},
	39: {"skip": 1},
	40: {"skip": 1},
	42: {"duel": true},
	44: {"skip": 2},
	45: {"skip": 2},
	46: {"skip": 2},
	47: {"skip": 2},
	53: {"push_enemy": 4},
	60: {"teleport": 56},
	62: {"artifact": true},
	63: {"artifact": true},
	66: {"skip": 2},
	67: {"skip": 2},
	68: {"skip": 2},
	69: {"skip": 2},
	75: {"push_enemy": 4},
	80: {"artifact": true},
}

const MONSTER_2_MIN: int = 81
const MONSTER_2_MAX: int = 86

# --- СОСТОЯНИЕ ИГРОКА ---
class PlayerState:
	var name: String
	var side: String
	var sprite: Sprite2D
	var route: Array[Vector2]
	var offset: Vector2
	var step: int = 0
	var skip_turns: int = 0
	var artifacts_count: int = 0
	var in_monster2_zone: bool = false

	func _init(p_name: String, p_side: String, p_sprite: Sprite2D, p_route: Array[Vector2], p_offset: Vector2) -> void:
		name = p_name
		side = p_side
		sprite = p_sprite
		route = p_route
		offset = p_offset

@onready var path_p1_node: Node2D = $Cells/Patch_P1
@onready var path_p2_node: Node2D = $Cells/Patch_P2
@onready var path_shared_node: Node2D = $Cells/Patch_Shared

@onready var player1_sprite: Sprite2D = $Players/Player1
@onready var player2_sprite: Sprite2D = $Players/Player2

@onready var status_label: Label = $UI/StatusLabel
@onready var roll_button: Button = $UI/RollButton
@onready var auto_test_button: Button = $UI/AutoTestButton

var players: Array[PlayerState] = []
var current_turn: int = 0
var is_busy: bool = false
var game_over: bool = false
var is_auto_test: bool = false

func _ready() -> void:
	roll_button.pressed.connect(_on_roll_button_pressed)
	auto_test_button.pressed.connect(_on_auto_test_button_pressed)
	start_new_game()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func start_new_game() -> void:
	game_over = false
	is_busy = false
	current_turn = 0
	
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
		PlayerState.new(candidates[0]["name"] + " (Л)", "left", candidates[0]["sprite"], left_route, Vector2(-14, 0)),
		PlayerState.new(candidates[1]["name"] + " (П)", "right", candidates[1]["sprite"], right_route, Vector2(14, 0))
	]
	
	for p in players:
		p.sprite.global_position = p.route[0] + p.offset
	
	print("=== НОВАЯ ПАРТИЯ (всего клеток: %d) ===" % (left_route.size() - 1))
	_prepare_turn_ui()

func _build_route(branch_node: Node2D) -> Array[Vector2]:
	var route: Array[Vector2] = []
	for cell in branch_node.get_children():
		route.append(cell.global_position)
	for cell in path_shared_node.get_children():
		route.append(cell.global_position)
	return route

func _prepare_turn_ui() -> void:
	if game_over:
		return
	var p: PlayerState = players[current_turn]
	roll_button.disabled = is_auto_test
	
	if p.skip_turns > 0:
		roll_button.text = "Пропустить ход (%d)" % p.skip_turns
		status_label.text = "%s пропускает ход (осталось: %d)" % [p.name, p.skip_turns]
	else:
		roll_button.text = "Бросить кубик"
		status_label.text = "Ходит %s | Кл: %d | Арт: %d" % [p.name, p.step, p.artifacts_count]

func _on_roll_button_pressed() -> void:
	if is_auto_test:
		return
	if game_over:
		start_new_game()
		return
	if is_busy:
		return
	
	await _execute_turn()

func _on_auto_test_button_pressed() -> void:
	if is_auto_test:
		_stop_auto_test()
		return
	
	# Не запускаем автотест, пока не завершилась текущая ручная анимация
	if is_busy:
		return
	
	if game_over:
		start_new_game()
	
	is_auto_test = true
	Engine.time_scale = AUTO_TEST_SPEED
	auto_test_button.text = "Стоп тест"
	roll_button.disabled = true
	_run_auto_test()

func _run_auto_test() -> void:
	while is_auto_test and not game_over:
		await _execute_turn()
		if is_auto_test and not game_over:
			await get_tree().create_timer(0.35).timeout
	
	_stop_auto_test()

func _stop_auto_test() -> void:
	is_auto_test = false
	Engine.time_scale = 1.0
	auto_test_button.text = "Запустить тест"
	if not is_busy:
		if game_over:
			roll_button.disabled = false
		else:
			_prepare_turn_ui()

func _execute_turn() -> void:
	var p: PlayerState = players[current_turn]
	is_busy = true
	roll_button.disabled = true
	
	if p.skip_turns > 0:
		p.skip_turns -= 1
		status_label.text = "%s пропустил ход (осталось: %d)" % [p.name, p.skip_turns]
		print("%s пропустил ход (осталось пропусков: %d)" % [p.name, p.skip_turns])
		if is_auto_test:
			await get_tree().create_timer(0.5).timeout
		current_turn = 1 - current_turn
		is_busy = false
		_prepare_turn_ui()
		return
	
	var dice: int = randi_range(1, 6)
	var target_step: int = p.step + dice
	
	status_label.text = "%s выбросил %d" % [p.name, dice]
	print("%s бросил %d (%d -> %d)" % [p.name, dice, p.step, mini(target_step, p.route.size() - 1)])
	
	await _move_player_to(current_turn, target_step)
	
	if not game_over:
		current_turn = 1 - current_turn
		is_busy = false
		_prepare_turn_ui()
	else:
		is_busy = false

func _move_player_to(player_idx: int, new_step: int, is_teleport: bool = false) -> void:
	var p: PlayerState = players[player_idx]
	var max_index: int = p.route.size() - 1
	new_step = clampi(new_step, 0, max_index)
	
	if new_step != p.step:
		var tween := create_tween()
		if is_teleport:
			var target_pos: Vector2 = p.route[new_step] + p.offset
			tween.tween_property(p.sprite, "global_position", target_pos, 0.35) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		else:
			var direction: int = 1 if new_step > p.step else -1
			for idx in range(p.step + direction, new_step + direction, direction):
				var target_pos: Vector2 = p.route[idx] + p.offset
				tween.tween_property(p.sprite, "global_position", target_pos, 0.16)
		await tween.finished
	
	p.step = new_step
	
	if p.step >= max_index:
		game_over = true
		status_label.text = "Победил: %s!" % p.name
		roll_button.text = "Сыграть еще раз"
		roll_button.disabled = false
		print("ПОБЕДА: %s достиг клетки %d" % [p.name, p.step])
		return
	
	var now_in_m2: bool = p.step >= MONSTER_2_MIN and p.step <= MONSTER_2_MAX
	if now_in_m2 and not p.in_monster2_zone:
		p.in_monster2_zone = true
		p.skip_turns += 3
		status_label.text = "Клетка %d: %s пропускает 3 хода!" % [p.step, p.name]
		print("%s вошёл в зону 81-86 (+3 пропуска, всего: %d)" % [p.name, p.skip_turns])
		await get_tree().create_timer(1.0).timeout
		return
	elif not now_in_m2:
		p.in_monster2_zone = false
	
	await _resolve_cell_effect(player_idx)

func _get_cell_effect(p: PlayerState) -> Dictionary:
	if p.step <= 31:
		var branch := LEFT_CELLS if p.side == "left" else RIGHT_CELLS
		return branch.get(p.step, {})
	return SHARED_CELLS.get(p.step, {})

func _resolve_cell_effect(player_idx: int) -> void:
	var p: PlayerState = players[player_idx]
	var effect: Dictionary = _get_cell_effect(p)
	if effect.is_empty():
		return
	
	if effect.get("artifact", false):
		p.artifacts_count += 1
		status_label.text = "[ТЕСТ] %s получил артефакт! (Всего: %d)" % [p.name, p.artifacts_count]
		print("[ТЕСТ АРТЕФАКТ] Клетка %d: %s получил артефакт (всего: %d)" % [p.step, p.name, p.artifacts_count])
		await get_tree().create_timer(1.0).timeout
	
	if effect.has("skip"):
		var amount: int = effect["skip"]
		p.skip_turns += amount
		status_label.text = "Клетка %d: %s пропускает ход (+%d)" % [p.step, p.name, amount]
		print("Клетка %d: %s +%d пропуск(а) (всего: %d)" % [p.step, p.name, amount, p.skip_turns])
		await get_tree().create_timer(1.0).timeout
		return
	
	if effect.has("teleport"):
		var dest: int = effect["teleport"]
		status_label.text = "Клетка %d: %s переходит на %d!" % [p.step, p.name, dest]
		print("Переход: %s (%d -> %d)" % [p.name, p.step, dest])
		await get_tree().create_timer(0.8).timeout
		await _move_player_to(player_idx, dest, true)
		return
	
	if effect.has("push_enemy"):
		var steps_back: int = effect["push_enemy"]
		var opp_idx: int = 1 - player_idx
		var opp: PlayerState = players[opp_idx]
		status_label.text = "Клетка %d: %s отходит на %d назад!" % [p.step, opp.name, steps_back]
		print("Отбрасывание: %s (кл. %d) толкает %s на -%d" % [p.name, p.step, opp.name, steps_back])
		await get_tree().create_timer(0.9).timeout
		await _move_player_to(opp_idx, opp.step - steps_back)
		return
	
	if effect.get("duel", false):
		await _run_duel(player_idx)

func _run_duel(initiator_idx: int) -> void:
	var opp_idx: int = 1 - initiator_idx
	var p_a: PlayerState = players[initiator_idx]
	var p_b: PlayerState = players[opp_idx]
	
	status_label.text = "Между собойчик! Бросаем кубики..."
	print("=== МЕЖДУ СОБОЙЧИК (инициатор: %s на кл. %d) ===" % [p_a.name, p_a.step])
	await get_tree().create_timer(0.8).timeout
	
	var roll_a: int = randi_range(1, 6)
	var roll_b: int = randi_range(1, 6)
	
	while roll_a == roll_b:
		status_label.text = "Ничья (%d : %d)! Переброс..." % [roll_a, roll_b]
		print("  Ничья %d : %d — переброс" % [roll_a, roll_b])
		await get_tree().create_timer(0.9).timeout
		roll_a = randi_range(1, 6)
		roll_b = randi_range(1, 6)
	
	var winner_idx: int = initiator_idx if roll_a > roll_b else opp_idx
	var loser_idx: int = opp_idx if roll_a > roll_b else initiator_idx
	var winner_roll: int = maxi(roll_a, roll_b)
	var loser_roll: int = mini(roll_a, roll_b)
	
	var winner: PlayerState = players[winner_idx]
	var loser: PlayerState = players[loser_idx]
	
	status_label.text = "Дуэль: %s (%d) > %s (%d)" % [winner.name, winner_roll, loser.name, loser_roll]
	print("  Итог: %s (+%d) победил %s (-%d)" % [winner.name, winner_roll, loser.name, loser_roll])
	await get_tree().create_timer(1.1).timeout
	
	await _move_player_to(winner_idx, winner.step + winner_roll)
	if game_over:
		return
	
	await _move_player_to(loser_idx, loser.step - loser_roll)
