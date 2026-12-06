extends SceneTree
# Headless-прогон автотеста: играет N партий подряд без окна и без участия человека.
# Запуск (из корня репозитория):
#   $GODOT --headless --path . --script res://tests/autorun.gd -- --games=30
# Ошибки скриптов (SCRIPT ERROR) печатаются движком в вывод — ищите их grep'ом.
#
# Кроме «партия дошла до конца» после каждой партии проверяются инварианты правил,
# а в конце печатается покрытие: какие артефакты, герои и события реально сыграли.
# Код выхода 0 — все партии завершены и ни один инвариант не нарушен.

const DEFAULT_GAMES: int = 30
const TEST_TIME_SCALE: float = 40.0
const MAX_FRAMES_PER_GAME: int = 200000 # защита от зависания одной партии

var violations: int = 0
var total_stats: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _parse_games() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--games="):
			return maxi(1, arg.trim_prefix("--games=").to_int())
	return DEFAULT_GAMES

# Инварианты правил на конец партии
func _check_invariants(board: Node, game_no: int) -> void:
	var problems: Array[String] = []
	var max_index: int = board.players[0].route.size() - 1

	# Глобальная уникальность артефактов: ни в пуле, ни в руках нет дублей
	var seen: Dictionary = {}
	var holders: Array = [["пул", board.available_artifacts]]
	for i in board.players.size():
		holders.append(["рука %d" % i, board.players[i].artifacts])
	for h in holders:
		for aid in h[1]:
			if seen.has(aid):
				problems.append("артефакт %s встречается дважды (%s и %s)" % [aid, seen[aid], h[0]])
			seen[aid] = h[0]
			if not GameData.ARTIFACTS.has(aid):
				problems.append("неизвестный артефакт %s" % aid)

	for i in board.players.size():
		var p = board.players[i]
		if p.step < 0 or p.step > max_index:
			problems.append("игрок %d вне маршрута: клетка %d" % [i, p.step])
		if p.skip_turns < 0:
			problems.append("игрок %d: отрицательный счётчик пропусков %d" % [i, p.skip_turns])
		if p.hero_uses < 0:
			problems.append("игрок %d: отрицательные заряды героя %d" % [i, p.hero_uses])
		for aid in p.artifact_charges.keys():
			if p.artifact_charges[aid] <= 0 or not (aid in p.artifacts):
				problems.append("игрок %d: заряды у артефакта %s, которого нет в руке или заряды ≤ 0" % [i, aid])

	# Не более одной ловушки на клетку (скелеты и Джокер вместе)
	var trap_cells: Dictionary = {}
	for t in board.traps:
		if trap_cells.has(t["cell"]):
			problems.append("две ловушки на клетке %d" % t["cell"])
		trap_cells[t["cell"]] = true

	# Победитель стоит на финише
	var winners: int = 0
	for p in board.players:
		if p.step >= max_index:
			winners += 1
	if winners != 1:
		problems.append("на финише %d героев вместо одного" % winners)

	for text in problems:
		print("!!! ИНВАРИАНТ (партия %d): %s" % [game_no, text])
	violations += problems.size()

func _collect_stats(board: Node) -> void:
	for key in board.play_stats.keys():
		total_stats[key] = int(total_stats.get(key, 0)) + int(board.play_stats[key])
	board.play_stats.clear()

func _print_coverage() -> void:
	print(">>> ПОКРЫТИЕ (за все партии):")
	var not_played: Array[String] = []
	for aid in GameData.ARTIFACTS.keys():
		var n: int = int(total_stats.get("artifact:" + aid, 0))
		print("    артефакт %-18s %d" % [aid, n])
		if n == 0:
			not_played.append(aid)
	for hid in GameData.HEROES.keys():
		print("    герой    %-18s %d" % [hid, int(total_stats.get("hero:" + hid, 0))])
	for key in ["portal", "monster:spider", "monster:ash_born", "monster:abyss_king"]:
		print("    событие  %-18s %d" % [key, int(total_stats.get(key, 0))])
	if not_played.is_empty():
		print(">>> сыграны все %d артефактов" % GameData.ARTIFACTS.size())
	else:
		print(">>> НЕ сыграны за прогон (не ошибка, но увеличьте --games): %s" % str(not_played))

func _run() -> void:
	var games: int = _parse_games()
	var board = load("res://scenes/game_board.tscn").instantiate()
	root.add_child(board)
	await process_frame
	await process_frame
	# Первая партия стартует с ручного драфта — выбираем «Случайный драфт»
	board._modal_selected.emit("__random_all__")

	var finished: int = 0
	for g in games:
		while board.is_busy or board.is_modal_open:
			await process_frame
		board._on_auto_test_button_pressed()
		Engine.time_scale = TEST_TIME_SCALE
		var frames: int = 0
		while board.is_auto_test and frames < MAX_FRAMES_PER_GAME:
			frames += 1
			await process_frame
		if frames >= MAX_FRAMES_PER_GAME:
			push_error("Партия %d зависла (превышен лимит кадров)" % (g + 1))
			quit(1)
			return
		if board.game_over:
			finished += 1
			_check_invariants(board, g + 1)
		_collect_stats(board)
		print(">>> ПАРТИЯ %d/%d ЗАВЕРШЕНА, game_over=%s" % [g + 1, games, board.game_over])

	_print_coverage()
	print(">>> ИТОГ: доиграно %d из %d партий, нарушений инвариантов: %d" % [finished, games, violations])
	quit(0 if finished == games and violations == 0 else 1)
