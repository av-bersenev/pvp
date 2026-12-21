class_name NetSession
extends Node
# Связь с ретранслятором (server/relay.py): комната и общий список решений партии.
# Обычные короткие HTTP-запросы: свои решения уходят по очереди, чужие забираются опросом.
# Обрыв связи не ошибка — запрос повторяется. Что делать с решениями, знает game_board.gd.

signal failed(reason: String) # обмен невозможен: комнаты нет, запись не сошлась и т. п.

const REQUEST_TIMEOUT: float = 10.0
const RETRY_PAUSE: float = 1.0
const JOIN_WAIT: float = 30.0 # сколько ждать появления комнаты (обе копии запущены разом)

var server: String = ""
var code: String = ""
var player: int = -1 # 0 — создал комнату, 1 — вошёл по коду
var seed_value: int = 0
var options: Dictionary = {} # настройки комнаты от создателя: {"turn": секунд на ход}; у обоих игроков одни и те же
var error: String = "" # непустая — обмена больше нет
var poll_interval: float = 0.7

var _token: String = ""
var _inbox: Array[Dictionary] = [] # копия списка решений с сервера, с начала
var _outbox: Array = [] # ещё не принятые сервером: [номер, запись]
var _sending: bool = false
var _cancelled: bool = false

# Данные комнаты, чтобы передать соединение из лобби в партию
func config() -> Dictionary:
	return {"server": server, "code": code, "player": player, "seed": seed_value, "token": _token, "options": options}

func setup(data: Dictionary) -> void:
	server = str(data["server"])
	code = str(data["code"])
	player = int(data["player"])
	seed_value = int(data["seed"])
	_token = str(data["token"])
	_read_options(data)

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

# Отправить своё решение с номером index в списке партии. Ждать не нужно.
func send(index: int, entry: Dictionary) -> void:
	_outbox.append([index, entry])
	if not _sending:
		_flush()

# Всё своё уже на сервере
func is_idle() -> bool:
	return _outbox.is_empty() and not _sending

# Решение с номером index; ждёт, пока оно появится. {} — обмен прерван (см. failed)
func wait_entry(index: int) -> Dictionary:
	while error.is_empty():
		if index < _inbox.size():
			return _inbox[index]
		var start: int = _inbox.size()
		var res: Dictionary = await _request(HTTPClient.METHOD_GET, "/rooms/%s?from=%d" % [code, start])
		if res["status"] != 200:
			await _retry_or_fail(res)
			continue
		if start == _inbox.size():
			for entry in res["data"].get("entries", []):
				_inbox.append(DecisionLog.normalize(entry))
		if index >= _inbox.size():
			await _pause(poll_interval)
	return {}

func _flush() -> void:
	_sending = true
	while not _outbox.is_empty() and error.is_empty():
		var item: Array = _outbox[0]
		var res: Dictionary = await _request(HTTPClient.METHOD_POST, "/rooms/%s/entries" % code, {"from": item[0], "entries": [item[1]]})
		if res["status"] == 200:
			_outbox.pop_front()
		else:
			await _retry_or_fail(res)
	_sending = false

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
