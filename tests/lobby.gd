extends SceneTree
# Проверка экрана «Игра по сети» (scripts/online_lobby.gd) без окна, против настоящего ретранслятора:
# создание комнаты, вход по коду, ошибки (нет комнаты, занята, другая версия, нет связи),
# отмена ожидания, вход по ссылке-приглашению, разбор вставленного кода.
#   -- --server=URL
# Код выхода: 0 — всё прошло, 1 — есть провалы.

const DEADLINE_MS: int = 30000

var fails: int = 0
var checks: int = 0
var url: String = ""

func _initialize() -> void:
	_run.call_deferred()

func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("ПРОВАЛ: " + what)

func _arg(key: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + key + "="):
			return arg.trim_prefix("--" + key + "=")
	return ""

# Экран комнаты в дереве; connected пишется в results[lobby]
func _lobby(results: Dictionary, invite: String = "", server: String = "", build: String = "") -> OnlineLobby:
	var lobby := OnlineLobby.new(invite)
	lobby.server = server if not server.is_empty() else url
	lobby.build = build
	lobby.connected.connect(func(link: NetSession): results[lobby] = link)
	root.add_child(lobby)
	return lobby

func _button(lobby: Node, text: String) -> Button:
	for b in lobby.find_children("*", "Button", true, false):
		if (b as Button).text == text:
			return b
	return null

func _press(lobby: Node, text: String) -> void:
	var b: Button = _button(lobby, text)
	check(b != null and not b.disabled, "на экране есть кнопка «%s»" % text)
	if b != null:
		b.pressed.emit()

func _until(cond: Callable) -> bool:
	var started: int = Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - started > DEADLINE_MS:
			return false
		await process_frame
	return true

func _error_label(lobby: Node) -> Label:
	return lobby.find_child("ErrorLabel", true, false) as Label

# Попытка войти по коду через экран: возвращает экран, чтобы посмотреть, что на нём
func _try_join(code: String, server: String = "", build: String = "") -> OnlineLobby:
	var guest: OnlineLobby = _lobby({}, "", server, build)
	_press(guest, I18n.t("online.join"))
	guest.code_edit.text = code
	guest.code_edit.text_changed.emit(code)
	_press(guest, I18n.t("online.join_go"))
	await _until(func(): return guest.state != "busy")
	return guest

func _run() -> void:
	await process_frame
	url = _arg("server")

	# --- разбор вставленного текста ---
	check(OnlineLobby.clean_code("ab-c d2") == "ABCD2", "код очищается от пробелов и знаков и становится заглавным")
	check(OnlineLobby.clean_code("https://x.io/play/?room=ab12c&x=1") == "AB12C", "код берётся из вставленной ссылки")
	check(OnlineLobby.clean_code("  ") == "", "пустой ввод — пустой код")
	check(OnlineLobby.clean_code("ABCDEFGHJKLMNP").length() == OnlineLobby.CODE_MAX, "слишком длинный код обрезается")

	# --- создание комнаты и вход по коду ---
	var results: Dictionary = {}
	var host: OnlineLobby = _lobby(results)
	check(host.state == "choice", "экран начинается с выбора")
	_press(host, I18n.t("online.create"))
	check(host.state == "create", "«Создать комнату» открывает настройки")
	_press(host, I18n.t("settings.seconds") % 30)
	_press(host, I18n.t("online.create_go"))
	check(await _until(func(): return host.state == "wait"), "комната создана, экран ожидания")
	var code: String = host.room_code
	check(code.length() == 5, "код комнаты из 5 знаков: «%s»" % code)
	host._link.poll_interval = 0.05
	_press(host, I18n.t("online.copy_code"))
	check(_button(host, I18n.t("online.copied")) != null, "после копирования кнопка сообщает «Скопировано»")

	var guest: OnlineLobby = _lobby(results)
	_press(guest, I18n.t("online.join"))
	check(guest.state == "join" and guest.join_button.disabled, "вход: пока кода нет, кнопка «Войти» выключена")
	var typed: String = " " + code.to_lower().insert(2, "-")
	guest.code_edit.text = typed
	guest.code_edit.text_changed.emit(typed)
	check(guest.code_edit.text == code, "введённый код нормализуется: «%s»" % guest.code_edit.text)
	check(not guest.join_button.disabled, "с кодом кнопка «Войти» включена")
	_press(guest, I18n.t("online.join_go"))
	check(await _until(func(): return results.has(host) and results.has(guest)), "оба экрана получили connected")
	if results.has(host) and results.has(guest):
		var hl: NetSession = results[host]
		var gl: NetSession = results[guest]
		check(hl.player == 0 and gl.player == 1, "создатель — игрок 0, вошедший — игрок 1")
		check(hl.seed_value == gl.seed_value and hl.code == gl.code, "номер партии и код одинаковы у обоих")
		check(hl.options == {"turn": 30} and gl.options == {"turn": 30}, "лимит хода 30 с получили оба: %s / %s" % [hl.options, gl.options])

	# --- отказы сервера ---
	var wrong: OnlineLobby = await _try_join("ZZZZZ")
	check(wrong.error_key == "no_room" and wrong.state == "join", "неизвестный код: отказ no_room, остаёмся на входе")
	check(_error_label(wrong) != null and _error_label(wrong).visible and _error_label(wrong).text == I18n.t("online.err.no_room"), "под полем текст «нет такой комнаты»")
	check(wrong.code_edit.text == "ZZZZZ", "введённый код остался в поле")
	wrong.code_edit.text_changed.emit("ZZZZ")
	check(not _error_label(wrong).visible, "при правке кода сообщение об ошибке скрывается")

	var full: OnlineLobby = await _try_join(code)
	check(full.error_key == "room_full" and _error_label(full).text == I18n.t("online.err.room_full"), "комната с двумя игроками: room_full")

	var results2: Dictionary = {}
	var host2: OnlineLobby = _lobby(results2)
	_press(host2, I18n.t("online.create"))
	_press(host2, I18n.t("online.create_go"))
	await _until(func(): return host2.state == "wait")
	host2._link.poll_interval = 0.05
	var other: OnlineLobby = await _try_join(host2.room_code, "", "другая-сборка")
	check(other.error_key == "other_build" and _error_label(other).text == I18n.t("online.err.other_build"), "другая версия игры: other_build")

	var offline: OnlineLobby = await _try_join("ABCDE", "http://127.0.0.1:1")
	check(offline.error_key == "no_connection" and _error_label(offline).text == I18n.t("online.err.no_connection"), "сервер недоступен: no_connection")
	check(I18n.t("online.err.other") % "x" != "", "запасной текст ошибки есть")

	# --- отмена ожидания освобождает код ---
	_press(host2, I18n.t("ui.cancel"))
	check(await _until(func(): return host2.state == "choice"), "«Отмена» возвращает к выбору")
	var gone: OnlineLobby = await _try_join(host2.room_code)
	check(gone.error_key == "no_room", "после отмены комнаты больше нет")

	# --- вход по ссылке-приглашению: без нажатий ---
	var results3: Dictionary = {}
	var host3: OnlineLobby = _lobby(results3)
	_press(host3, I18n.t("online.create"))
	_press(host3, I18n.t("settings.off"))
	_press(host3, I18n.t("online.create_go"))
	await _until(func(): return host3.state == "wait")
	host3._link.poll_interval = 0.05
	var invited: OnlineLobby = _lobby(results3, host3.room_code)
	check(await _until(func(): return results3.has(host3) and results3.has(invited)), "ссылка-приглашение входит в комнату сама")
	if results3.has(invited):
		check(results3[invited].options == {"turn": 0}, "без лимита хода: настройка дошла до гостя: %s" % [results3[invited].options])
	var bad_invite: OnlineLobby = _lobby({}, "NOPE9")
	await _until(func(): return bad_invite.state != "busy")
	check(bad_invite.state == "join" and bad_invite.error_key == "no_room" and bad_invite.code_edit.text == "NOPE9", "неверная ссылка: вход с кодом в поле и сообщением")

	# --- отмена во время подключения ---
	var impatient: OnlineLobby = _lobby({}, "", "http://10.255.255.1:9") # адрес, который не отвечает
	_press(impatient, I18n.t("online.join"))
	impatient.code_edit.text = "ABCDE"
	impatient.code_edit.text_changed.emit("ABCDE")
	_press(impatient, I18n.t("online.join_go"))
	check(impatient.state == "busy", "идёт подключение")
	_press(impatient, I18n.t("ui.cancel"))
	check(impatient.state == "join" and impatient.code_edit.text == "ABCDE", "«Отмена» при подключении возвращает ко входу с тем же кодом")

	await _rejoin_checks(results3, host3)

	print(">>> ЭКРАН КОМНАТЫ: проверок %d, провалено %d" % [checks, fails])
	quit(1 if fails > 0 else 0)

# --- возврат в начатую партию: запомненная комната, вход обратно, отказы, кнопка в меню ---
func _rejoin_checks(results: Dictionary, host: OnlineLobby) -> void:
	var sess: Node = root.get_node("GameSession")
	RunMode.allow("online_save", true)
	OnlineSave.path = "user://test_online_lobby.json"
	OnlineSave.delete()
	var build: String = BuildInfo.STAMP
	check(sess.saved_online().is_empty(), "возврат: пока ничего не запомнено, возвращаться некуда")

	var link: NetSession = results[host]
	var saved: Dictionary = link.saved_config(build)
	OnlineSave.write(saved)
	var back: Dictionary = sess.saved_online()
	check(back.get("code", "") == link.code and int(back.get("player", -1)) == link.player, "возврат: комната и место запомнены")
	check(not OnlineSave.valid(saved, "другая-сборка"), "возврат: запись от другой версии игры не годится")
	var old: Dictionary = saved.duplicate()
	old["saved_at"] = int(Time.get_unix_time_from_system()) - OnlineSave.MAX_AGE - 5
	check(not OnlineSave.valid(old, build), "возврат: запись старше суток не годится")

	# кнопка в главном меню
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	check(menu._rejoin_button != null, "меню: при запомненной партии есть «Вернуться в партию»")
	menu.queue_free()

	# вход обратно в живую комнату: приходит вся запись; соперник при этом никуда не делся
	var again := NetSession.new()
	root.add_child(again)
	again.poll_interval = 0.05
	check(await again.rejoin(back, build), "возврат: вход в комнату получился (%s)" % again.error)
	check(again.player == link.player and again.seed_value == link.seed_value, "возврат: то же место и номер партии")
	check(again.log_entries().is_empty() and again.forfeit_entry().is_empty(), "возврат: записи партии пока пусты")
	# решения, записанные до возврата, приходят все сразу
	link.send(0, {"a": "hero", "p": 0, "v": "charlie"})
	link.send(1, {"c": "turn", "p": 0, "h": "abc"})
	await _until(func(): return link.is_idle())
	var again2 := NetSession.new()
	root.add_child(again2)
	check(await again2.rejoin(back, build) and again2.log_entries().size() == 2, "возврат: решения до возвращения пришли с сервера (%d)" % again2.log_entries().size())
	var carried: Dictionary = {}
	sess.prepare_online(again2, true)
	carried = sess.online
	check(bool(carried.get("again")) and (carried.get("entries", []) as Array).size() == 2, "возврат: партии передаются запись и признак возвращения")
	check(not OnlineSave.read(build).is_empty(), "возврат: после входа комната остаётся запомненной")

	# отказы: чужая версия, нет комнаты, нет связи
	var other := NetSession.new()
	root.add_child(other)
	check(not await other.rejoin(back, "другая-сборка") and other.error == "other_build", "возврат: другая версия игры — other_build (%s)" % other.error)
	var ghost := NetSession.new()
	root.add_child(ghost)
	var lost: Dictionary = back.duplicate()
	lost["code"] = "ZZZZZ"
	check(not await ghost.rejoin(lost, build) and ghost.error == "no_room", "возврат: комнаты нет — no_room (%s)" % ghost.error)
	var wrong_key := NetSession.new()
	root.add_child(wrong_key)
	var stolen: Dictionary = back.duplicate()
	stolen["token"] = "x".repeat(32)
	check(not await wrong_key.rejoin(stolen, build) and wrong_key.error == "no_room", "возврат: чужой ключ не пускает (%s)" % wrong_key.error)
	var offline := NetSession.new()
	root.add_child(offline)
	var far: Dictionary = back.duplicate()
	far["server"] = "http://127.0.0.1:1"
	check(not await offline.rejoin(far, build) and offline.error == "no_connection", "возврат: сервер недоступен — no_connection (%s)" % offline.error)

	OnlineSave.delete()
	check(sess.saved_online().is_empty(), "возврат: запись можно стереть")
	for n in [link, again, again2, other, ghost, wrong_key, offline]:
		n.stop()
