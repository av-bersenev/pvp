extends SceneTree
# Одна сторона партии по сети для tools/test_net.sh: играет за своего игрока как человек —
# жмёт кнопки, отвечает в окнах, открывает паузу и иногда даёт истечь таймеру.
#   -- --role=host|join --server=URL --room=КОД --seed=N --out=ФАЙЛ [--sabotage=N] [--turn=СЕК] [--poll=СЕК]
# --turn=СЕК: создатель комнаты задаёт лимит хода, обе стороны обязаны получить именно его.
# В ФАЙЛ пишутся журнал партии, список решений и отпечаток конца: у обеих сторон они обязаны совпасть.
# --sabotage=N после N-го решения портит своё состояние — расхождение должно быть замечено.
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
	var ok: bool = false
	if host:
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
	var sess: Node = root.get_node("GameSession")
	sess.mode = sess.MODE_ONLINE
	sess.online = link.config()
	link.queue_free()

	var logger := JournalLogger.new()
	OS.add_logger(logger)
	Engine.time_scale = TEST_TIME_SCALE
	var board: Node = load("res://scenes/game_board.tscn").instantiate()
	root.add_child(board)
	board.net.poll_interval = _arg("poll").to_float() if not _arg("poll").is_empty() else 0.02
	if not _arg("turn").is_empty() and board._turn_limit() != _arg("turn").to_int():
		print(">>> ЛИМИТ ХОДА НЕ СОВПАЛ: ждали %s, у партии %d" % [_arg("turn"), board._turn_limit()])
		quit(2)
		return
	var code: int = await _play(board)
	OS.remove_logger(logger)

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
	while not board.game_over:
		await process_frame
		if not board.net_error.is_empty():
			return 2
		if Time.get_ticks_msec() - started > DEADLINE_MS:
			print(">>> ЗАВИСЛА: ход %d, решений %d, окно %s" % [board.turn_count, board.decision_log.entries.size(), board.is_modal_open])
			return 3
		if board.is_modal_open:
			await _answer(board)
			continue
		if not board._game_started or board.is_busy or board._pause_menu_open or board._auto_skip_running \
				or board._timeout_pending or board._turn_timed_out:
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
				board._on_pause_pressed()
	return 0

func _act(board: Node) -> void:
	if rng.randf() < 0.35:
		board._on_player_panel_pressed(board.current_turn)
	elif rng.randf() < 0.05:
		timeouts += 1
		board._on_turn_timeout()
	else:
		board._on_roll_button_pressed()

func _answer(board: Node) -> void:
	var values: Array = board.last_modal_options.filter(func(o): return not o.get("disabled", false)).map(func(o): return o["value"])
	if values.any(func(v): return v is String and v == "resume"):
		await create_timer(0.1, true, false, true).timeout
		board._modal_selected.emit("resume")
		return
	# в драфте время на выбор тоже иногда истекает (первое окно — всегда): отвечает игра, решение уходит соперникам
	if board._in_draft and board._modal_who >= 0 and (draft_timeouts == 0 or rng.randf() < 0.1):
		draft_timeouts += 1
		board._on_reaction_timeout()
		return
	if board._game_started and board._modal_who >= 0 and rng.randf() < 0.05:
		if board._modal_who != board.current_turn:
			timeouts += 1
			board._on_reaction_timeout()
			return
		if board._timer_applies():
			timeouts += 1
			board._on_turn_timeout()
			return
	var picks: Array = values.filter(func(v): return not (v is String and v == "__cancel__"))
	if picks.is_empty() or (picks.size() < values.size() and rng.randf() < 0.1):
		picks = values
	board._modal_selected.emit(picks[rng.randi_range(0, picks.size() - 1)])
