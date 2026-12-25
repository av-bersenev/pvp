extends SceneTree
# Headless-прогон автотеста: играет N партий подряд без окна и без участия человека.
# Запуск (из корня репозитория):
#   $GODOT --headless --path . --script res://tests/autorun.gd -- --games=25   (с --ai — режим «Против ИИ»)
# Большой прогон баланса в несколько процессов: tools/balance.sh (пишет --dump=, складывает --merge=).
# С --no-defer боты не придерживают силы и артефакты до конца хода: цифры баланса без искажения.
# Ошибки скриптов (SCRIPT ERROR) печатаются движком в вывод — ищите их grep'ом.
# Номера партий: --seed=N задаёт номер первой, дальше N+1, N+2…; без него номер случайный.
# Партия с тем же номером и флагами повторяется один в один: --seed=<номер из журнала> --games=1.
# --journal=<файл> пишет в файл всё, что напечатала игра в партиях (для сравнения прогонов).
# --replay после каждой партии проигрывает её заново по записи решений и сверяет ход и итог.
# --trace=<файл> на каждую напечатанную игрой строку берёт отпечаток состояния партии (state_hash)
#   и пишет по строке на партию: номер, сколько отпечатков взято, цепочка из них, итоговый отпечаток.
#   Перенос состояния в другие файлы не должен менять ни одной цепочки (tests/golden/*.trace).
#   --trace-full=<файл> кладёт рядом все отпечатки подряд: так ищут, где именно разошлись два прогона.
# --viewlog=<файл> пишет по строке на партию: сколько раз правила обратились к экрану через «пульт»
#   (board.view, ViewLog) и цепочку из этих обращений по порядку. Перенос правил по файлам не должен менять
#   ни одной цепочки (tests/golden/*.view); --viewlog-full=<файл> — все обращения подряд, для поиска расхождения.
#
# Кроме «партия дошла до конца» после каждой партии проверяются инварианты правил,
# а в конце печатается покрытие: какие артефакты, герои и события реально сыграли.
# Код выхода 0 — все партии завершены и ни один инвариант не нарушен.

const DEFAULT_GAMES: int = 25
const TEST_TIME_SCALE: float = 40.0
const MAX_FRAMES_PER_GAME: int = 200000 # защита от зависания одной партии

# Перехват всех print(): в файл журнала (в общем выводе есть ещё сообщения движка, а журнал
# сравнивается побайтово) и в память — чтобы сравнить партию с её повтором
class JournalLogger extends Logger:
	var file: FileAccess
	var to_file: bool = true
	var lines: PackedStringArray = []
	var mutex := Mutex.new()
	var board: Node = null # не null — снимать отпечаток состояния на каждую строку журнала
	var chain: String = ""
	var samples: int = 0
	var full: FileAccess = null

	func _log_message(message: String, error: bool) -> void:
		if error:
			return
		mutex.lock()
		lines.append(message)
		if to_file and file != null:
			file.store_string(message)
		if to_file and board != null and not message.begins_with("Автотест:"):
			var h: String = board.state_hash()
			chain = (chain + h).md5_text()
			samples += 1
			if full != null:
				full.store_line("%d %s" % [samples, h])
		mutex.unlock()

	# Строка трассы партии; счётчики начинаются заново
	func take_trace(game_seed: int, final_hash: String) -> String:
		var line: String = "партия №%d: отпечатков %d, цепочка %s, итог %s" % [game_seed, samples, chain, final_hash]
		chain = ""
		samples = 0
		return line

	# Напечатанное с прошлого вызова; реплики самого автотеста («Автотест: …») повтор не говорит
	func take_game_text() -> PackedStringArray:
		mutex.lock()
		var out: PackedStringArray = []
		for line in lines:
			if not line.begins_with("Автотест:"):
				out.append(line)
		lines.clear()
		mutex.unlock()
		return out

var violations: int = 0
var total_stats: Dictionary = {}
var records: Array = [] # по партии: {turns, winner, heroes, log}

func _initialize() -> void:
	_run.call_deferred()

# Флаг --ai: партии идут в режиме «Против ИИ» (игрок 2 помечен ботом)
func _ai_mode() -> bool:
	return "--ai" in OS.get_cmdline_user_args()

# Флаг --novice (вместе с --ai): боты играют на сложности «Новичок»
func _novice_mode() -> bool:
	return "--novice" in OS.get_cmdline_user_args()

func _arg(key: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.trim_prefix(key + "=")
	return ""

func _parse_games() -> int:
	var value: String = _arg("--games")
	return DEFAULT_GAMES if value.is_empty() else maxi(1, value.to_int())

# --dump=<файл>: сохранить итоги прогона, чтобы сложить их с другими
func _dump(path: String, games: int, finished: int) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Не записан файл прогона: " + path)
		violations += 1
		return
	f.store_string(JSON.stringify({"games": games, "finished": finished, "violations": violations, "stats": total_stats, "records": records}))

# --merge=<файл,файл,…>: общий отчёт по нескольким прогонам, партии не играются
func _merge(files: PackedStringArray) -> void:
	var games: int = 0
	var finished: int = 0
	for path in files:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (data is Dictionary):
			push_error("Не прочитан файл прогона: " + path)
			quit(1)
			return
		games += int(data["games"])
		finished += int(data["finished"])
		violations += int(data["violations"])
		for key in data["stats"]:
			total_stats[key] = int(total_stats.get(key, 0)) + int(data["stats"][key])
		for r in data["records"]: # числа из JSON — float
			r["turns"] = int(r["turns"])
			for key in ["winner", "skipped", "portal_first", "choice_turns"]:
				r[key] = int(r[key])
			records.append(r)
	_report(games, finished)

func _report(games: int, finished: int) -> void:
	_print_coverage()
	_print_balance()
	print(">>> ИТОГ: доиграно %d из %d партий, нарушений инвариантов: %d" % [finished, games, violations])
	quit(0 if finished == games and violations == 0 else 1)

# Инварианты правил на конец партии
func _check_invariants(board: Node) -> void:
	var problems: Array[String] = []
	var max_index: int = board.players[0].token.route.size() - 1

	# Глобальная уникальность артефактов: ни в пуле, ни в руках нет дублей
	var seen: Dictionary = {}
	var holders: Array = [["пул", board.available_artifacts]]
	for i in board.players.size():
		holders.append(["рука %d" % i, board.players[i].artifacts])
	for h in holders:
		for aid in h[1]:
			if GameData.is_mini(aid): # одинаковых может быть несколько, но не в пуле
				if h[0] == "пул":
					problems.append("мини-артефакт %s в пуле" % aid)
				continue
			if GameData.is_kit(aid): # «Огненный шар» и «Подкова» есть у обоих, но не в пуле и не за порталом
				if h[0] == "пул" or h[1].count(aid) > 1 or board.players[holders.find(h) - 1].portal_passed:
					problems.append("лишний артефакт %s (%s)" % [aid, h[0]])
				continue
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
		var key: int = t["cell"] if t["cell"] >= GameData.SHARED_START else t["cell"] - 100 * (1 + int(t["owner"])) # на Горе у каждой ветки свои клетки
		if trap_cells.has(key):
			problems.append("две ловушки на клетке %d" % t["cell"])
		trap_cells[key] = true

	# Победитель стоит на финише
	var winners: int = 0
	for p in board.players:
		if p.step >= max_index:
			winners += 1
	if winners != 1:
		problems.append("на финише %d героев вместо одного" % winners)

	for text in problems:
		print("!!! ИНВАРИАНТ (партия №%d): %s" % [board.game_seed, text])
	violations += problems.size()

# Состояние партии для сравнения: без того, что зависит от способа игры
func _snapshot(board: Node) -> String:
	var state: Dictionary = board.saves.to_dict()
	for key in ["rng_choices", "recent_events", "decisions"]:
		state.erase(key)
	return JSON.stringify(state)

# --replay: партия проигрывается по записи решений и должна пройти так же
func _check_replay(board: Node, logger: JournalLogger) -> void:
	var played: PackedStringArray = logger.take_game_text()
	var record: Dictionary = JSON.parse_string(JSON.stringify(board.replayer.game_record()))
	var state: String = _snapshot(board)
	logger.to_file = false
	var view_log_was: bool = board.view.log != null and board.view.log.enabled
	if board.view.log != null:
		board.view.log.enabled = false # повтор по записи в журнал обращений не идёт
	var ok: bool = await board.replayer.replay_record(record)
	if board.view.log != null:
		board.view.log.enabled = view_log_was
	var replayed: PackedStringArray = logger.take_game_text()
	logger.to_file = true
	var problem: String = ""
	if played.size() < 10: # пустое сравнение ничего не доказывает
		problem = "журнал партии не перехвачен"
	elif not ok:
		problem = board.replayer.replay_error
	elif _snapshot(board) != state:
		problem = "итог партии другой"
	elif replayed != played:
		var i: int = 0
		while i < mini(played.size(), replayed.size()) and played[i] == replayed[i]:
			i += 1
		problem = "журнал другой со строки %d: «%s» вместо «%s»" % [i,
			replayed[i].strip_edges() if i < replayed.size() else "", played[i].strip_edges() if i < played.size() else ""]
	if not problem.is_empty():
		print("!!! ИНВАРИАНТ (партия №%d): повтор разошёлся — %s" % [board.game_seed, problem])
		violations += 1
	board.play_stats.clear() # события повтора в покрытие не считаем
	logger.take_game_text()

# Запись партии для отчёта по балансу
func _record_game(board: Node) -> void:
	var max_index: int = board.players[0].token.route.size() - 1
	var winner: int = -1
	for i in 2:
		if board.players[i].step >= max_index:
			winner = i
	var first: int = -1 # кто первым прошёл портал
	for i in 2:
		if board.play_stats.has("portal_first:%d" % i):
			first = i
	records.append({
		"turns": board.turn_count,
		"skipped": int(board.play_stats.get("turn_skipped", 0)),
		"portal_first": first,
		"choice_turns": _choice_turns(board.decision_log.entries),
		"winner": winner,
		"heroes": [board.players[0].hero_id, board.players[1].hero_id],
		"log": board.event_log.duplicate(true),
	})

# В скольких ходах ходящий что-то выбирал, кроме «Бросить» и «Завершить ход»: сыграл артефакт или силу, ответил на вопрос.
# Ходы идут по очереди, поэтому k-й «turn» принадлежит игроку k % 2; после «end» действия относятся уже к следующему ходу.
func _choice_turns(entries: Array) -> int:
	var turns: Dictionary = {}
	var k: int = -1
	var ended: bool = true
	for e in entries:
		if e.has("c"):
			match str(e["c"]):
				"turn":
					k += 1
					ended = false
				"end":
					ended = true
				_:
					turns[k + 1 if ended or int(e["p"]) != k % 2 else k] = true
		elif k >= 0 and int(e["p"]) == ((k + 1) % 2 if ended else k % 2):
			turns[k + 1 if ended else k] = true
	return turns.size()

func _pct(a: int, b: int) -> String:
	return "—" if b == 0 else "%.1f%%" % (100.0 * a / b)

func _row(cells: Array, widths: Array) -> String:
	var out: String = ""
	for i in cells.size():
		var t: String = str(cells[i])
		out += t.rpad(widths[i]) if i == 0 else t.lpad(widths[i])
		out += "  "
	return out

func _print_table(title: String, header: Array, rows: Array, widths: Array) -> void:
	print("")
	print(">>> " + title)
	var line: String = _row(header, widths)
	print(line)
	print("-".repeat(line.length()))
	for r in rows:
		print(_row(r, widths))

func _print_balance() -> void:
	var n: int = records.size()
	if n == 0:
		return
	var sum_t: int = 0
	var min_t: int = 1 << 30
	var max_t: int = 0
	var wins: Array[int] = [0, 0]
	var skipped: int = 0
	var choices: int = 0
	var leaders: int = 0
	var leader_wins: int = 0
	for r in records:
		sum_t += r["turns"]
		skipped += r["skipped"]
		choices += r["choice_turns"]
		if r["portal_first"] >= 0:
			leaders += 1
			if r["winner"] == r["portal_first"]:
				leader_wins += 1
		min_t = mini(min_t, r["turns"])
		max_t = maxi(max_t, r["turns"])
		if r["winner"] >= 0:
			wins[r["winner"]] += 1
	_print_table("ОБЩАЯ СВОДКА", ["показатель", "значение"], [
		["партий", n],
		["длительность, ходов: средняя", "%.1f" % (float(sum_t) / n)],
		["длительность, ходов: мин", min_t],
		["длительность, ходов: макс", max_t],
		["победы 1-го игрока (ходит первым)", "%d (%s)" % [wins[0], _pct(wins[0], n)]],
		["победы 2-го игрока", "%d (%s)" % [wins[1], _pct(wins[1], n)]],
		["победы первого у портала", "%d (%s)" % [leader_wins, _pct(leader_wins, leaders)]],
		["пропущено ходов за партию", "%.1f (%s)" % [float(skipped) / n, _pct(skipped, sum_t)]],
		["ходов, где ходящий что-то выбирал", "%.1f (%s)" % [float(choices) / n, _pct(choices, sum_t)]],
	], [38, 16])

	# Герои
	var hero_rows: Array = []
	for hid in GameData.HEROES.keys():
		var g: int = 0
		var w: int = 0
		var uses: int = 0
		for r in records:
			for i in 2:
				if r["heroes"][i] != hid:
					continue
				g += 1
				if r["winner"] == i:
					w += 1
				for e in r["log"]:
					if e["kind"] == "hero" and e["player"] == i and e["id"] == hid:
						uses += 1
		hero_rows.append([GameData.HEROES[hid]["short_name"], g, w, _pct(w, g), "—" if g == 0 else "%.2f" % (float(uses) / g)])
	_print_table("ГЕРОИ", ["герой", "партий", "побед", "винрейт", "применений/партию"], hero_rows, [14, 8, 8, 9, 18])

	# Артефакты: считаем по «партия-игрок», где артефакт был получен / сыгран
	var art_rows: Array = []
	for aid in GameData.ARTIFACTS.keys():
		var got: int = 0
		var used: int = 0
		var got_g: int = 0
		var got_w: int = 0
		var used_g: int = 0
		var used_w: int = 0
		for r in records:
			for i in 2:
				var has_got: bool = false
				var has_used: bool = false
				for e in r["log"]:
					if e["id"] != aid or e["player"] != i:
						continue
					if e["kind"] == "got":
						got += 1
						has_got = true
					elif e["kind"] == "used":
						used += 1
						has_used = true
				if has_got:
					got_g += 1
					if r["winner"] == i:
						got_w += 1
				if has_used:
					used_g += 1
					if r["winner"] == i:
						used_w += 1
		art_rows.append([GameData.ARTIFACTS[aid]["name"], got, used, _pct(got_w, got_g), _pct(used_w, used_g)])
	_print_table("АРТЕФАКТЫ (винрейт — доля побед игрока, получившего / сыгравшего артефакт)",
		["артефакт", "получен", "сыгран", "винрейт (получил)", "винрейт (сыграл)"], art_rows, [26, 8, 8, 18, 17])
	print("")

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
	for key in ["portal", "monster:spider", "monster:ash_born", "monster:abyss_king", "post_move_artifact", "post_move_hero", "lair_escape", "cell_at_end", "cell_escape"]:
		print("    событие  %-18s %d" % [key, int(total_stats.get(key, 0))])
	if not_played.is_empty():
		print(">>> сыграны все %d артефактов" % GameData.ARTIFACTS.size())
	else:
		print(">>> НЕ сыграны за прогон (не ошибка, но увеличьте --games): %s" % str(not_played))

func _run() -> void:
	if not _arg("--merge").is_empty():
		_merge(_arg("--merge").split(",", false))
		return
	var games: int = _parse_games()
	var first_seed: int = _arg("--seed").to_int() if not _arg("--seed").is_empty() else randi_range(1, 900000000)
	var board = load("res://scenes/game_board.tscn").instantiate()
	root.add_child(board)
	await process_frame
	await process_frame
	# При открытии сцены идёт ручной драфт: завершаем его, партии ниже начинаются заново
	board._modal_selected.emit("__random_all__")
	while board.is_busy or board.is_modal_open:
		await process_frame
	board.ai_player.bot_smart = true # осмысленные боты: силы, артефакты и реакции применяются всегда
	if "--no-defer" in OS.get_cmdline_user_args():
		board.autotest.defer_chance = 0.0
	if _ai_mode():
		board.game_mode = "ai"
		board.players[1].is_ai = true
		if _novice_mode():
			board.ai_difficulty = "novice"
	print(">>> СЛОЖНОСТЬ ИИ: %s, режим: %s" % [board.ai_difficulty, "против ИИ" if _ai_mode() else "2 игрока"])

	print(">>> НОМЕРА ПАРТИЙ: %d..%d" % [first_seed, first_seed + games - 1])

	var replay_check: bool = "--replay" in OS.get_cmdline_user_args()
	var logger: JournalLogger = null
	var trace_file: FileAccess = null
	if replay_check or not _arg("--journal").is_empty() or not _arg("--trace").is_empty():
		logger = JournalLogger.new()
		if not _arg("--trace").is_empty():
			trace_file = FileAccess.open(_arg("--trace"), FileAccess.WRITE)
			if trace_file == null:
				push_error("Не открыт файл трассы: " + _arg("--trace"))
				quit(1)
				return
			logger.board = board
			if not _arg("--trace-full").is_empty():
				logger.full = FileAccess.open(_arg("--trace-full"), FileAccess.WRITE)
		if not _arg("--journal").is_empty():
			logger.file = FileAccess.open(_arg("--journal"), FileAccess.WRITE)
			if logger.file == null:
				push_error("Не открыт файл журнала: " + _arg("--journal"))
				quit(1)
				return
		OS.add_logger(logger)

	var view_file: FileAccess = null
	if not _arg("--viewlog").is_empty():
		view_file = FileAccess.open(_arg("--viewlog"), FileAccess.WRITE)
		if view_file == null:
			push_error("Не открыт файл журнала обращений к экрану: " + _arg("--viewlog"))
			quit(1)
			return
		board.view.log = ViewLog.new()
		if not _arg("--viewlog-full").is_empty():
			board.view.log.full = FileAccess.open(_arg("--viewlog-full"), FileAccess.WRITE)

	var finished: int = 0
	for g in games:
		while board.is_busy or board.is_modal_open:
			await process_frame
		# каждая партия стартует одинаково, поэтому повторяется и отдельно от серии
		board.next_seed = first_seed + g
		if replay_check:
			logger.take_game_text() # в сравнение идёт только сама партия
		if view_file != null:
			board.view.log.reset()
		await board.start_new_game(true)
		board.autotest.toggle()
		Engine.time_scale = TEST_TIME_SCALE
		var frames: int = 0
		while board.is_auto_test and frames < MAX_FRAMES_PER_GAME:
			frames += 1
			await process_frame
		if frames >= MAX_FRAMES_PER_GAME:
			push_error("Партия №%d зависла (превышен лимит кадров)" % board.game_seed)
			quit(1)
			return
		if board.game_over:
			finished += 1
			_check_invariants(board)
			_record_game(board)
		if trace_file != null:
			trace_file.store_line(logger.take_trace(board.game_seed, board.state_hash()))
		if view_file != null:
			view_file.store_line(board.view.log.take(board.game_seed))
		_collect_stats(board)
		if replay_check and board.game_over:
			await _check_replay(board, logger)
		if games <= 50 or (g + 1) % 50 == 0:
			print(">>> ПАРТИЯ №%d ЗАВЕРШЕНА, game_over=%s" % [board.game_seed, board.game_over])

	if logger != null:
		OS.remove_logger(logger)
		if logger.file != null:
			logger.file.close()
		if logger.full != null:
			logger.full.close()
	if trace_file != null:
		trace_file.close()
	if view_file != null:
		view_file.close()
		if board.view.log.full != null:
			board.view.log.full.close()

	if not _arg("--dump").is_empty():
		_dump(_arg("--dump"), games, finished)
	_report(games, finished)
