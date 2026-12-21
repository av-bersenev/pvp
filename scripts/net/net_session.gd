class_name NetSession
extends Node
# Связь с ретранслятором (server/relay.py): комната и общий список решений партии.
# Обычные короткие HTTP-запросы: свои решения уходят по очереди, чужие забираются опросом.
# Обрыв связи не ошибка — запрос повторяется. Что делать с решениями, знает game_board.gd.

signal failed(reason: String) # обмен невозможен: комнаты нет, запись не сошлась и т. п.
signal forfeit(entry: Dictionary) # сервер дописал в партию победу по неявке или сдачу: {"c": "forfeit", "p": кто проиграл, "why": "silence"|"left"}
signal synced # после каждого ответа сервера (или отказа): будит тех, кто ждёт чужое решение

const REQUEST_TIMEOUT: float = 10.0
const RETRY_PAUSE: float = 1.0
const JOIN_WAIT: float = 30.0 # сколько ждать появления комнаты (обе копии запущены разом)
const HEARTBEAT: float = 3.0 # как часто «я на связи», пока никто не ждёт чужого решения; сервер по этим обращениям считает тишину
const POLL_STEP: float = 0.1

var server: String = ""
var code: String = ""
var player: int = -1 # 0 — создал комнату, 1 — вошёл по коду
var seed_value: int = 0
var options: Dictionary = {} # настройки комнаты от создателя: {"turn": секунд на ход}; у обоих игроков одни и те же
var error: String = "" # непустая — обмена больше нет
var poll_interval: float = 0.7
var connected: bool = true # последний запрос к серверу получил ответ
var peer_silent: int = -1 # сколько секунд молчит соперник по последнему ответу сервера; -1 — неизвестно или не вошёл
var forfeit_after: int = 180 # через сколько секунд тишины сервер присудит победу (сообщает сервер)
var finished: bool = false # партия закончена: неявка, сдача или обычная победа; новые решения не принимаются

var _token: String = ""
var _inbox: Array[Dictionary] = [] # копия списка решений с сервера, с начала
var _outbox: Array = [] # ещё не принятые сервером: [номер, запись]
var _sending: bool = false
var _cancelled: bool = false
var _syncing: bool = false # фоновый опрос запущен
var _stopped: bool = false # сеанс закончен (вышли, сдались, партия сыграна)
var _waiters: int = 0 # сколько мест ждёт чужого решения: тогда опрос частый
var _offline_since: int = 0 # когда пропала связь (мс), 0 — связь есть
var _status_at: int = 0 # когда пришёл последний ответ сервера (мс)

# Данные комнаты, чтобы передать соединение из лобби в партию
func config() -> Dictionary:
	return {"server": server, "code": code, "player": player, "seed": seed_value, "token": _token, "options": options}

# Чтобы вернуться после закрытия вкладки или перезапуска: всё, что нужно, кроме самой записи партии (она на сервере)
func saved_config(build: String) -> Dictionary:
	var data: Dictionary = config()
	data["build"] = build
	data["saved_at"] = int(Time.get_unix_time_from_system())
	return data

func setup(data: Dictionary) -> void:
	server = str(data["server"])
	code = str(data["code"])
	player = int(data["player"])
	seed_value = int(data["seed"])
	_token = str(data["token"])
	_read_options(data)
	if data.has("entries"): # возврат в партию: запись, полученная при входе
		_inbox.clear()
		for entry in data["entries"]:
			_inbox.append(entry)

func create_room(url: String, build: String, game_seed: int, wanted_code: String = "", room_options: Dictionary = {}) -> bool:
	server = url
	var body: Dictionary = {"build": build, "seed": game_seed}
	if not wanted_code.is_empty():
		body["code"] = wanted_code
	if not room_options.is_empty():
		body["options"] = room_options
	return _enter(await _request(HTTPClient.METHOD_POST, "/rooms", body))

# patience — сколько секунд ждать, пока комната появится: тестам с двумя копиями, запущенными
# разом, нужно ждать, человеку с неверным кодом — сразу получить отказ (0)
func join_room(url: String, wanted_code: String, build: String, patience: float = JOIN_WAIT) -> bool:
	server = url
	var deadline: int = Time.get_ticks_msec() + int(patience * 1000.0)
	while true:
		var res: Dictionary = await _request(HTTPClient.METHOD_POST, "/rooms/%s/join" % wanted_code.uri_encode(), {"build": build})
		if (res["status"] == 404 or res["status"] == 0) and Time.get_ticks_msec() < deadline:
			await _pause(RETRY_PAUSE)
			continue
		return _enter(res)
	return false

# Вернуться в начатую партию: комната, место и ключ взяты из сохранённого. Сервер отдаёт всю запись партии,
# по ней игра на этом устройстве доигрывается до текущего места (game_board.gd, replay_record).
# true — вернулись; false — error: "no_room" (комнаты нет), "other_build" (игра обновилась), "no_connection".
func rejoin(saved: Dictionary, build: String) -> bool:
	setup(saved)
	var res: Dictionary = await _request(HTTPClient.METHOD_GET, "/rooms/%s?from=0&build=%s" % [code.uri_encode(), build.uri_encode()])
	if res["status"] != 200:
		error = "no_connection" if res["status"] == 0 or res["status"] >= 500 else ("no_room" if res["status"] in [403, 404] else str(res["data"].get("error", "http_%d" % res["status"])))
		return false
	var data: Dictionary = res["data"]
	if not bool(data.get("joined", false)):
		error = "no_room" # партия ещё не началась: возвращаться некуда
		return false
	_inbox.clear()
	for entry in data.get("entries", []):
		_inbox.append(DecisionLog.normalize(entry))
	_status_at = Time.get_ticks_msec()
	peer_silent = int(data["silent"]) if data.get("silent") != null else -1
	forfeit_after = int(data.get("forfeit_after", forfeit_after))
	finished = bool(data.get("finished", false))
	return true

# Копия всего, что пришло с сервера (передаётся из меню в партию при возвращении)
func inbox_copy() -> Array:
	return _inbox.duplicate(true)

# Решения партии, пришедшие с сервера (без записи о неявке)
func log_entries() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for entry in _inbox:
		if str(entry.get("c", "")) != "forfeit":
			list.append(entry)
	return list

# Запись о неявке или сдаче, если партия уже закончена ею; иначе {}
func forfeit_entry() -> Dictionary:
	if not _inbox.is_empty() and str(_inbox[_inbox.size() - 1].get("c", "")) == "forfeit":
		return _inbox[_inbox.size() - 1]
	return {}

# Создатель комнаты ждёт, пока войдёт соперник; false — обмен прерван или ожидание отменено
func wait_opponent() -> bool:
	while error.is_empty() and not _cancelled:
		var res: Dictionary = await _request(HTTPClient.METHOD_GET, "/rooms/%s?from=0" % code)
		if _cancelled:
			break
		if res["status"] == 200:
			if bool(res["data"].get("joined", false)):
				return true
			await _pause(poll_interval)
		else:
			await _retry_or_fail(res)
	return false

# Создатель передумал: ожидание прекращается, код освобождается (если связи нет — комната сама истечёт)
func cancel_wait() -> void:
	_cancelled = true
	if not code.is_empty() and not _token.is_empty():
		await _request(HTTPClient.METHOD_POST, "/rooms/%s/close" % code, {})

# Начать постоянный опрос сервера: он и приносит чужие решения, и служит сигналом «я на связи».
# Запускается один раз, как только партия началась (повторный вызов ничего не делает).
func start_sync() -> void:
	if _syncing or _stopped or finished or not error.is_empty():
		return
	_syncing = true
	_sync_loop()

func _sync_loop() -> void:
	while _syncing and not _stopped and error.is_empty():
		await _poll_once()
		if finished:
			break # новых записей уже не будет, всё прежнее получено в этом же ответе
		var waited: float = 0.0
		while _syncing and not _stopped:
			var need: float = poll_interval if _waiters > 0 else HEARTBEAT # кто-то ждёт чужое решение — опрашиваем часто
			if waited >= need:
				break
			var step: float = minf(POLL_STEP, need) # короткие шаги: так замечаем, что кто-то начал ждать
			await _pause(step)
			waited += step
	_syncing = false
	synced.emit()

# Один запрос «что нового»; записи дописываются в _inbox, статус соперника обновляется
func _poll_once() -> void:
	var start: int = _inbox.size()
	var res: Dictionary = await _request(HTTPClient.METHOD_GET, "/rooms/%s?from=%d" % [code, start])
	if _stopped or not error.is_empty():
		return
	if res["status"] == 200:
		_set_connected(true)
		var data: Dictionary = res["data"]
		var news: Array[Dictionary] = []
		if start == _inbox.size(): # пока шёл запрос, ничего не добавилось другим опросом
			for entry in data.get("entries", []):
				var normal: Dictionary = DecisionLog.normalize(entry)
				_inbox.append(normal)
				if str(normal.get("c", "")) == "forfeit":
					news.append(normal)
		_status_at = Time.get_ticks_msec()
		peer_silent = int(data["silent"]) if data.get("silent") != null else -1
		forfeit_after = int(data.get("forfeit_after", forfeit_after))
		if bool(data.get("finished", false)):
			finished = true
		if not news.is_empty():
			_outbox.clear() # партия закончена: свои решения больше не принимаются
		for entry in news:
			forfeit.emit(entry) # раньше synced: игра успевает завершиться, прежде чем ждущие получат запись
		synced.emit()
	elif res["status"] == 0 or res["status"] >= 500:
		_set_connected(false)
		synced.emit()
	else:
		_fail(res)

func _set_connected(value: bool) -> void:
	connected = value
	if value:
		_offline_since = 0
	elif _offline_since == 0:
		_offline_since = Time.get_ticks_msec()

# Сколько секунд уже нет связи с сервером (0 — связь есть)
func offline_seconds() -> float:
	return 0.0 if connected or _offline_since == 0 else float(Time.get_ticks_msec() - _offline_since) / 1000.0

# Сколько секунд молчит соперник с учётом времени, прошедшего после последнего ответа сервера; -1 — неизвестно
func silent_now() -> float:
	if peer_silent < 0 or finished or not connected:
		return -1.0
	return float(peer_silent) + float(Time.get_ticks_msec() - _status_at) / 1000.0

# Отправить своё решение с номером index в списке партии. Ждать не нужно.
func send(index: int, entry: Dictionary) -> void:
	if finished or _stopped:
		return
	_outbox.append([index, entry])
	if not _sending:
		_flush()

# Всё своё уже на сервере
func is_idle() -> bool:
	return _outbox.is_empty() and not _sending

# Решение с номером index; ждёт, пока оно появится. {} — обмен прерван (см. failed) или партия закончилась
func wait_entry(index: int) -> Dictionary:
	_waiters += 1
	start_sync() # обычно опрос уже идёт; здесь на случай, если партия его ещё не запускала
	var result: Dictionary = {}
	while error.is_empty() and not _stopped:
		if index < _inbox.size():
			result = _inbox[index]
			break
		if finished:
			break # партия закончена, такого решения уже не будет
		await synced
	_waiters -= 1
	return result

func _flush() -> void:
	_sending = true
	while not _outbox.is_empty() and error.is_empty() and not _stopped:
		var item: Array = _outbox[0]
		var res: Dictionary = await _request(HTTPClient.METHOD_POST, "/rooms/%s/entries" % code, {"from": item[0], "entries": [item[1]]})
		if res["status"] == 200:
			_set_connected(true)
			_outbox.pop_front()
		elif res["status"] == 409 and str(res["data"].get("error", "")) == "finished":
			_outbox.clear() # пока решение шло, партия закончилась (неявка); подробности придут с очередным опросом
			finished = true
			synced.emit()
		else:
			await _retry_or_fail(res)
	_sending = false

# Сдаться: сервер сразу дописывает проигрыш, соперник получает победу. Обмен на этом заканчивается.
func leave() -> void:
	if code.is_empty() or _token.is_empty() or finished or _stopped:
		stop()
		return
	await _request(HTTPClient.METHOD_POST, "/rooms/%s/leave" % code, {})
	stop()

# Партия сыграна до конца обычным образом: дожидаемся, пока всё своё ушло, и сообщаем серверу, что неявок больше не будет
func finish() -> void:
	if finished or _stopped or code.is_empty() or _token.is_empty():
		return
	finished = true
	while not is_idle() and error.is_empty():
		await _pause(POLL_STEP)
	await _request(HTTPClient.METHOD_POST, "/rooms/%s/done" % code, {})
	stop()

# Прекратить опрос и отправку (выход, конец партии)
func stop() -> void:
	_stopped = true
	_syncing = false
	_outbox.clear()
	synced.emit()

func _enter(res: Dictionary) -> bool:
	if res["status"] != 200:
		_fail(res)
		return false
	var data: Dictionary = res["data"]
	code = str(data["code"])
	player = int(data["player"])
	seed_value = int(data["seed"])
	_token = str(data["token"])
	_read_options(data)
	return true

func _read_options(data: Dictionary) -> void:
	var saved: Variant = data.get("options", {})
	options = DecisionLog.normalize(saved) if saved is Dictionary else {}

# Нет связи или сервер не справился — повторяем; отказ по существу прекращает обмен
func _retry_or_fail(res: Dictionary) -> void:
	if res["status"] == 0 or res["status"] >= 500:
		await _pause(RETRY_PAUSE)
	else:
		_fail(res)

func _fail(res: Dictionary) -> void:
	if not error.is_empty():
		return
	error = str(res["data"].get("error", "no_connection" if res["status"] == 0 else "http_%d" % res["status"]))
	failed.emit(error)
	synced.emit() # ждущие чужого решения просыпаются и видят error

# Паузы и пределы ожидания — в настоящих секундах, скорость анимаций на них не влияет
func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

# {"status": код HTTP или 0, если ответа нет; "data": разобранный ответ}
func _request(method: int, path: String, body: Variant = null) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT * maxf(1.0, Engine.time_scale)
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not _token.is_empty():
		headers.append("X-Token: " + _token)
	if http.request(server + path, headers, method, "" if body == null else JSON.stringify(body)) != OK:
		http.queue_free()
		return {"status": 0, "data": {}}
	var res: Array = await http.request_completed
	http.queue_free()
	var json := JSON.new()
	var data: Variant = {}
	if json.parse((res[3] as PackedByteArray).get_string_from_utf8()) == OK:
		data = json.data
	return {"status": int(res[1]) if res[0] == HTTPRequest.RESULT_SUCCESS else 0, "data": data if data is Dictionary else {}}
