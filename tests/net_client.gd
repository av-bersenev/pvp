extends SceneTree
# Одна сторона партии по сети для tools/test_net.sh: играет за своего игрока как человек —
# жмёт кнопки, отвечает в окнах, открывает паузу и иногда даёт истечь таймеру.
#   -- --role=host|join --server=URL --room=КОД --seed=N --out=ФАЙЛ [--sabotage=N] [--turn=СЕК] [--poll=СЕК]
# --turn=СЕК: создатель комнаты задаёт лимит хода, обе стороны обязаны получить именно его.
# В ФАЙЛ пишутся журнал партии, список решений и отпечаток конца: у обеих сторон они обязаны совпасть.
# --sabotage=N после N-го решения портит своё состояние — расхождение должно быть замечено.
# --rejoin=1: не создавать и не входить в комнату, а вернуться в запомненную (после --vanish): партия доигрывается по записи сервера.
# --vanish=N после N-го решения «закрывает вкладку» (процесс просто заканчивается); --surrender=N после N-го решения
# сдаётся, как из меню. Вторая сторона обязана закончить партию победой по неявке / сдачей (код 10 → «>>> КОНЕЦ ПО НЕЯВКЕ»).
# Код выхода: 0 — партия доиграна, 2 — партии разошлись или связь потеряна, 3 — зависла.

const TEST_TIME_SCALE: float = 40.0
const DEADLINE_MS: int = 120000
# печатается только на том телефоне, где решали
const LOCAL_LINES: Array[String] = ["Время вышло:", "Время реакции вышло:", "Время на выбор вышло:", "СЕТЬ:"]

class JournalLogger extends Logger:
	var lines: PackedStringArray = []
	var mutex := Mutex.new()

	func _log_message(message: String, error: bool) -> void:
		if error:
			return
		mutex.lock()
		lines.append(message)
		mutex.unlock()

var rng := RandomNumberGenerator.new()
var timeouts: int = 0
var draft_timeouts: int = 0
var pauses: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _arg(key: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + key + "="):
			return arg.trim_prefix("--" + key + "=")
	return ""

func _run() -> void:
	await process_frame
	var host: bool = _arg("role") == "host"
	var game_seed: int = _arg("seed").to_int()
	rng.seed = game_seed * 2 + (0 if host else 1)

	var link := NetSession.new()
	root.add_child(link)
	var sess: Node = root.get_node("GameSession")
	RunMode.allow("online_save", true) # запомненная комната нужна для возврата в партию; файл у каждой стороны свой
	OnlineSave.path = "user://test_online_%s_%s.json" % [_arg("room"), _arg("role")]
	var rejoin: bool = not _arg("rejoin").is_empty()
	var ok: bool = false
	if rejoin:
		var saved: Dictionary = sess.saved_online()
		if saved.is_empty():
			print(">>> НЕТ СОХРАНЁННОЙ ПАРТИИ")
			quit(2)
			return
		ok = await link.rejoin(saved, BuildInfo.STAMP)
	elif host:
		var options: Dictionary = {"turn": _arg("turn").to_int()} if not _arg("turn").is_empty() else {}
		ok = await link.create_room(_arg("server"), BuildInfo.STAMP, game_seed, _arg("room"), options)
		if ok:
			ok = await link.wait_opponent()
	else:
		ok = await link.join_room(_arg("server"), _arg("room"), BuildInfo.STAMP)
	if not ok:
		print(">>> НЕ ПОДКЛЮЧИЛИСЬ: " + link.error)
		quit(2)
		return
	sess.mode = sess.MODE_ONLINE
	sess.prepare_online(link, rejoin)

	var logger := JournalLogger.new()
	OS.add_logger(logger)
	Engine.time_scale = TEST_TIME_SCALE
	var board: Node = load("res://scenes/game_board.tscn").instantiate()
	root.add_child(board)
	board.net.poll_interval = _arg("poll").to_float() if not _arg("poll").is_empty() else 0.02
	if not _arg("turn").is_empty() and board.timer.turn_limit() != _arg("turn").to_int():
		print(">>> ЛИМИТ ХОДА НЕ СОВПАЛ: ждали %s, у партии %d" % [_arg("turn"), board.timer.turn_limit()])
		quit(2)
		return
	var code: int = await _play(board)
	OS.remove_logger(logger)
	if code >= 20: # пропал или сдался нарочно: так и задумано
		quit(0)
		return
	if code == 10: # сервер присудил победу по неявке или принял сдачу соперника
		var shown: bool = board.victory.desc.text.length() > 10 # окно итога в headless не показывается, текст в нём уже готов
		print(">>> КОНЕЦ ПО НЕЯВКЕ: итог на экране %s, %s" % ["показан" if shown else "НЕ ПОКАЗАН", board.victory.desc.text.replace("\n", " / ")])
		quit(0 if shown and board.game_over else 2)
		return

	if code == 0:
		while not board.net.is_idle(): # соперник ещё ждёт наши последние решения
			await process_frame
		var journal: String = ""
		for line in logger.lines:
			if not LOCAL_LINES.any(func(prefix): return line.begins_with(prefix)):
				journal += line
		var f := FileAccess.open(_arg("out"), FileAccess.WRITE)
		f.store_string(journal)
		for entry in board.decision_log.entries:
			f.store_line(JSON.stringify(entry))
		f.store_line("отпечаток " + board.state_hash())
		f.close()
	var kinds: Dictionary = {}
	for entry in board.decision_log.entries:
		var kind: String = str(entry.get("c", entry.get("a", "")))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
	print(">>> %s: код %d, ходов %d, таймаутов %d (в драфте %d), пауз %d, решения %s%s" % [_arg("role"), code, board.turn_count, timeouts, draft_timeouts, pauses, kinds,
		"" if board.net_error.is_empty() else " — " + board.net_error])
	quit(code)

func _play(board: Node) -> int:
	var started: int = Time.get_ticks_msec()
	var sabotage: int = _arg("sabotage").to_int()
	var waiting_turn: int = -1
	var vanish: int = _arg("vanish").to_int()
	var surrender: int = _arg("surrender").to_int()
	while not board.game_over:
		await process_frame
		if board.net_error == "forfeit":
			return 10
		if not board.net_error.is_empty():
			return 2
		if vanish > 0 and board.decision_log.entries.size() >= vanish:
			print(">>> ПРОПАЛ после %d решений" % board.decision_log.entries.size())
			return 20
		if surrender > 0 and board.decision_log.entries.size() >= surrender:
			print(">>> СДАЛСЯ после %d решений" % board.decision_log.entries.size())
			await board.net.leave()
			return 21
		if Time.get_ticks_msec() - started > DEADLINE_MS:
			print(">>> ЗАВИСЛА: ход %d, решений %d, окно %s" % [board.turn_count, board.decision_log.entries.size(), board.is_modal_open])
			return 3
		if board.is_modal_open:
			await _answer(board)
			continue
		if not board._game_started or board.is_busy or board.pause_menu.is_open or board._auto_skip_running \
				or board.timer.pending or board.timer.timed_out:
			continue
		if sabotage > 0 and board.decision_log.entries.size() >= sabotage:
			sabotage = 0
			board.players[0].dice_modifier += 1
		if board.current_turn == board.net.player:
			_act(board)
		elif waiting_turn != board.turn_count:
			waiting_turn = board.turn_count
			if rng.randf() < 0.15: # меню открыто, пока приходит действие соперника
				pauses += 1
				board.pause_menu.open()
	return 10 if board.net_error == "forfeit" else 0

func _act(board: Node) -> void:
	if rng.randf() < 0.35:
		board.hero_panel.on_portrait_pressed(board.current_turn)
	elif rng.randf() < 0.05:
		timeouts += 1
		board.timer.on_turn_timeout()
	else:
		board.turn_screen.on_roll_pressed()

func _answer(board: Node) -> void:
	var values: Array = board.picker.last_modal_options.filter(func(o): return not o.get("disabled", false)).map(func(o): return o["value"])
	if values.any(func(v): return v is String and v == "resume"):
		await create_timer(0.1, true, false, true).timeout
		board._modal_selected.emit("resume")
		return
	# в драфте время на выбор тоже иногда истекает (первое окно — всегда): отвечает игра, решение уходит соперникам
	if board._in_draft and board._modal_who >= 0 and (draft_timeouts == 0 or rng.randf() < 0.1):
		draft_timeouts += 1
		board.timer.on_reaction_timeout()
		return
	if board._game_started and board._modal_who >= 0 and rng.randf() < 0.05:
		if board._modal_who != board.current_turn:
			timeouts += 1
			board.timer.on_reaction_timeout()
			return
		if board.timer.timer_applies():
			timeouts += 1
			board.timer.on_turn_timeout()
			return
	var picks: Array = values.filter(func(v): return not (v is String and v == "__cancel__"))
	if picks.is_empty() or (picks.size() < values.size() and rng.randf() < 0.1):
		picks = values
	board._modal_selected.emit(picks[rng.randi_range(0, picks.size() - 1)])
