class_name MatchReplay
extends RefCounted
# Повтор партии по записи решений: ответы берутся из записи, расхождение останавливает повтор.
# Идёт, пока board.replay не null; после возвращения в сетевую партию передаёт её живой игре.

var board: Node2D # game_board.gd

const REPLAY_TIME_SCALE: float = 40.0 # повтор партии идёт без зрителя

var _speed: float = 1.0 # скорость игры до повтора
var live: bool = false # повтор записи закончился посреди действия и передал партию живой игре
var replay_error: String = ""

func _init(p_board: Node2D) -> void:
	board = p_board

# Возврат в сетевую партию: запись кончилась посреди вопроса — дальше игра идёт вживую
func end_check() -> void:
	if board.replay == null or board.net == null or board.replay.has_next():
		return
	go_live()
	if not board.net_error.is_empty():
		await board._net_halt

# [значение], если спрашивать никого не нужно: идёт повтор или у бота ответ готов; иначе []
func known_answer(about: Dictionary, who: int, options: Array) -> Array:
	if board.replay != null:
		return [answer(str(about["kind"]), who, options)]
	if board.is_auto_test and about.has("auto"):
		return [about["auto"]]
	if board._is_ai_player(who) and about.has("ai"):
		return [about["ai"]]
	return []

func answer(kind: String, who: int, options: Array) -> Variant:
	var entry: Dictionary = board.replay.take()
	if str(entry.get("a", "")) == kind and int(entry.get("p", -2)) == who:
		var value: Variant = entry.get("v")
		if board._is_cancel(value):
			return value
		for o in options:
			if not o.get("disabled", false) and typeof(o["value"]) == typeof(value) and o["value"] == value:
				return value
	fail("на вопрос «%s» игроку %d в записи: %s" % [kind, who, entry])
	# ответ всё равно должен быть допустимым, чтобы действие дошло до конца и повтор остановился
	for o in options:
		if not o.get("disabled", false):
			return o["value"]
	return "__cancel__"

func fail(text: String) -> void:
	if replay_error.is_empty():
		replay_error = text
		print("ПОВТОР РАЗОШЁЛСЯ: " + text)

# Запись партии для replay_record. {} — начало партии не записано (старое сохранение)
func game_record() -> Dictionary:
	if not board.decision_log.complete:
		return {}
	return {"build": BuildInfo.STAMP, "seed": board.game_seed, "mode": board.game_mode, "ai_difficulty": board.ai_difficulty,
		"auto_draft": board._auto_draft, "decisions": board.decision_log.entries.duplicate(true)}

# Проиграть записанную партию заново (в тестах; в онлайне — вернуть соперника после обрыва связи).
# Возвращает false, если повтор разошёлся с записью. Партия остаётся там, где запись кончилась.
func replay_record(record: Dictionary) -> bool:
	_speed = Engine.time_scale
	live = false
	Engine.time_scale = REPLAY_TIME_SCALE
	board.replay = DecisionLog.from_entries(record["decisions"])
	replay_error = ""
	board.game_mode = str(record["mode"])
	board.ai_difficulty = str(record["ai_difficulty"])
	board.next_seed = int(record["seed"])
	await board.start_new_game(bool(record["auto_draft"]))
	while board.replay != null and replay_error.is_empty() and board.replay.has_next() and not board.game_over:
		var command: Dictionary = board.replay.take()
		if not command.has("c"):
			fail("ждали действие, в записи %s" % command)
			break
		if board.net != null and command.has("h") and str(command["h"]) != board.state_hash():
			fail("отпечаток состояния перед действием %s не совпал: правила этой версии другие" % command)
			break
		command = command.duplicate()
		command.erase("h")
		await board._apply_command(command)
	if live: # запись кончилась посреди действия, дальше партия пошла сама (_replay_go_live)
		return replay_error.is_empty()
	if replay_error.is_empty() and board.replay.has_next():
		fail("партия закончилась, а в записи остались решения")
	board.replay = null
	Engine.time_scale = _speed
	board.turn_screen.prepare()
	return replay_error.is_empty()

# Запись сетевой партии кончилась, а партия продолжается: дальше решения принимаются вживую
func go_live() -> void:
	board.replay = null
	live = true
	board.clock.partial = true # сколько шла партия до возвращения, здесь неизвестно
	Engine.time_scale = _speed
	board.online.show_rejoin_cover(false)
	if not board.net.forfeit_entry().is_empty(): # партия, пока нас не было, закончилась неявкой или сдачей
		board.online.on_forfeit(board.net.forfeit_entry())
