extends SceneTree
# Детерминированные сценарии правил: расставляем фишки вручную и проверяем итог.
# Дополняет случайный автотест (autorun.gd), который редко попадает в нужные ситуации.
# Запуск (из корня репозитория):
#   $GODOT --headless --path . --script res://tests/scenarios.gd
# Код выхода 0 — все проверки прошли. Ошибки скриптов ищите grep'ом по SCRIPT ERROR.

const TEST_TIME_SCALE: float = 40.0

var board: Node
var failed: int = 0
var passed: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("  ok   — %s" % what)
	else:
		failed += 1
		print("  FAIL — %s" % what)

# Чистое состояние: фишки на клетках s0/s1, пустые руки, полный пул артефактов
func _setup(s0: int, s1: int) -> void:
	board.game_over = false
	board.is_busy = false
	board.current_turn = 0
	board._clear_skeletons()
	board.available_artifacts.clear()
	for id in GameData.ARTIFACTS.keys():
		board.available_artifacts.append(id)
	var steps := [s0, s1]
	for i in 2:
		var p = board.players[i]
		p.step = steps[i]
		p.sprite.global_position = p.route[steps[i]] + p.offset
		p.skip_turns = 0
		p.dice_modifier = 0
		p.guard_active = false
		p.shadow_active = false
		p.artifacts.clear()
		p.hero_uses = 1

func _run() -> void:
	board = load("res://scenes/game_board.tscn").instantiate()
	root.add_child(board)
	await process_frame
	await process_frame
	Engine.time_scale = TEST_TIME_SCALE
	board.is_auto_test = true # модальные окна отвечают случайно и сразу
	await board.start_new_game(true)
	board.is_auto_test = true
	var p0 = board.players[0]
	var p1 = board.players[1]
	board._assign_hero(p0, "false_richard") # без реакций на бросок, не мешает сценариям
	board._assign_hero(p1, "charlie")

	print("== Портал 33 → 34")
	_setup(31, 80)
	await board._move_player_to(0, 34)
	_check(p0.step == 35, "31 + 3 через портал → клетка 35 (шаг на 33 считается, перенос бесплатный)")
	_check(p0.artifacts.size() == 1, "проход мимо портала дал 1 артефакт")

	_setup(30, 80)
	await board._move_player_to(0, 33)
	_check(p0.step == 34, "остановка на 33 → клетка 34")
	_check(p0.artifacts.size() == 1, "остановка на портале дала 1 артефакт")

	_setup(32, 80)
	await board._move_player_to(0, 33)
	_check(p0.step == 34 and p0.artifacts.size() == 1, "32 → 33 → 34 и артефакт")

	_setup(36, 80)
	await board._move_player_to(0, 31)
	_check(p0.step == 31 and p0.artifacts.is_empty(), "откат назад через портал артефакт не даёт")

	_setup(30, 80)
	await board._move_player_to(0, 41, true)
	_check(p0.step == 41 and p0.artifacts.is_empty(), "телепорт мимо 33 портал не задействует")

	_setup(30, 80)
	await board._move_player_to(0, 33, true)
	_check(p0.step == 34 and p0.artifacts.size() == 1, "телепорт ровно на 33 → 34 и артефакт")

	print("== Нулевое движение")
	_setup(4, 80) # клетка 4 — пропуск хода
	await board._move_player_to(0, 4)
	_check(p0.skip_turns == 0, "движение на месте не повторяет эффект клетки 4")

	_setup(4, 80)
	p0.dice_modifier = -10
	board.current_turn = 0
	await board._execute_turn()
	_check(p0.step == 4 and p0.skip_turns == 0, "бросок 0 после модификаторов: герой на месте, эффект не повторён")
	_check(board.current_turn == 1, "после броска 0 ход переходит сопернику")

	print("== Чудища")
	_setup(81, 10)
	await board._move_player_to(0, 83)
	_check(p0.skip_turns == 3, "Король Бездны: остановка 81 → 83 даёт +3 пропуска")
	await board._move_player_to(0, 85)
	_check(p0.skip_turns == 6, "повторная остановка внутри логова снова атакует (флаг одноразовости убран)")

	_setup(43, 10)
	await board._move_player_to(0, 45)
	_check(p0.skip_turns == 2, "Паук-Сапиенс: остановка на 45 даёт +2 пропуска")

	_setup(64, 10)
	await board._move_player_to(0, 70) # пролёт через 66–69 без остановки
	_check(p0.skip_turns == 0, "пролёт мимо логова Рождённого в пепле не атакует")

	print("== Сторожевой пёс Чарли")
	_setup(48, 50)
	p1.guard_active = true
	await board._move_player_to(0, 50)
	_check(p0.step == 49, "бросок ровно на клетку Чарли → стоп за 1 клетку до него")

	_setup(48, 50)
	p1.guard_active = true
	await board._move_player_to(0, 52)
	_check(p0.step == 49, "проход через Чарли → стоп за 1 клетку до него")

	_setup(48, 50)
	p1.guard_active = true
	await board._move_player_to(0, 55, true)
	_check(p0.step == 49, "телепорт вперёд через Чарли блокируется")

	_setup(49, 50)
	p1.guard_active = true
	await board._move_player_to(0, 52)
	_check(p0.step == 49, "вплотную к Чарли двинуться вперёд нельзя, эффект клетки не повторён")

	_setup(52, 50)
	p1.guard_active = true
	await board._move_player_to(0, 51)
	_check(p0.step == 51, "откат назад Чарли не блокирует")

	_setup(48, 50)
	p1.guard_active = false
	await board._move_player_to(0, 52)
	_check(p0.step == 52, "без активного Чарли проход свободен")

	_setup(31, 34)
	p1.guard_active = true
	await board._move_player_to(0, 36)
	_check(p0.step == 33 and p0.artifacts.is_empty(), "Чарли на 34: портал не пройден, стоп на 33 без артефакта")

	print("== Скелеты Скайрона")
	_setup(49, 10)
	board._spawn_skeleton_trap(50, 1)
	_check(board._has_trap_at(50), "скелет поставлен на клетку 50")
	await board._move_player_to(0, 50)
	_check(p0.step == 48, "остановка на скелете → отход на 2 назад")
	_check(board.skeleton_traps.is_empty(), "сработавший скелет исчез с поля")
	await board._move_player_to(0, 50)
	_check(p0.step == 50, "повторная остановка на 50 уже без скелета")

	print("== Способности героев только в свой ход")
	_setup(10, 12)
	p0.hero_uses = 1
	p1.hero_uses = 1
	board.current_turn = 0
	_check(board._hero_power_block_reason(0).is_empty(), "Лжеричард доступен в свой ход")
	_check(not board._hero_power_block_reason(1).is_empty(), "Чарли недоступен в чужой ход")
	p0.skip_turns = 1
	_check(not board._hero_power_block_reason(0).is_empty(), "в пропускаемый ход способность недоступна")
	p0.skip_turns = 0

	print("== Пул артефактов не пополняется")
	_setup(10, 12)
	p0.artifacts.append("pathfinder_boots")
	board.available_artifacts.erase("pathfinder_boots")
	await board._use_artifact(0, "pathfinder_boots")
	_check(not ("pathfinder_boots" in board.available_artifacts), "сыгранный артефакт не возвращается в пул")

	print(">>> СЦЕНАРИИ: пройдено %d, провалено %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
