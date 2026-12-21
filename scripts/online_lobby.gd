class_name OnlineLobby
extends ColorRect
# Экран «Игра по сети»: создать комнату (с ожиданием соперника) или войти по коду.
# Связь с сервером — NetSession. Когда оба игрока в комнате, приходит connected(link):
# дальше главное меню запускает партию (GameSession.begin_online).

signal closed
signal connected(link: NetSession)

const TURN_LIMITS: Array[int] = [0, 30, 45, 60] # как в настройках (GameSession.TURN_LIMITS)
const CODE_MIN: int = 4
const CODE_MAX: int = 12 # как на сервере (server/relay.py, CODE_PATTERN)
const ERROR_COLOR := Color("#FF8A7A")

var server: String = "" # адрес сервера; пусто — GameSession.online_server()
var build: String = "" # метка сборки для сверки версий; пусто — BuildInfo.STAMP (тесты подменяют)
var state: String = "" # "choice" | "create" | "wait" | "join" | "busy"
var room_code: String = "" # код созданной комнаты
var error_key: String = "" # причина последнего отказа сервера (no_room, room_full, …)
var turn_limit: int = 45 # выбор создателя комнаты, секунды; 0 — без лимита
var code_edit: LineEdit
var join_button: Button
var copy_code_button: Button
var copy_link_button: Button

var _invite: String
var _session: Node
var _link: NetSession
var _attempt: int = 0 # номер попытки: ответ на отменённую попытку игнорируется
var _limit_buttons: Array[Button] = []

func _init(invite_code: String = "") -> void:
	_invite = invite_code
	color = UITheme.SHADE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_session = get_node_or_null("/root/GameSession")
	if server.is_empty():
		server = _session.online_server() if _session != null else "http://127.0.0.1:8765"
	if build.is_empty():
		build = BuildInfo.STAMP
	turn_limit = _session.turn_time_limit if _session != null else 45
	if _invite.is_empty():
		_show_choice()
	else:
		_join(_invite)

# Код комнаты из того, что ввели или вставили (в том числе из целой ссылки `…?room=ABCDE`)
static func clean_code(text: String) -> String:
	var raw: String = text.strip_edges()
	var at: int = raw.findn("room=")
	if at >= 0:
		raw = raw.substr(at + 5)
	var out: String = ""
	for ch in raw.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif not out.is_empty() and at >= 0:
			break # в ссылке код кончается на первом чужом знаке
	return out.substr(0, CODE_MAX)

# Окно с заголовком; прежнее содержимое убирается
func _window(title: String) -> VBoxContainer:
	for c in get_children():
		if c is NetSession: # связь живёт, пока меняются экраны
			continue
		remove_child(c)
		c.queue_free()
	code_edit = null
	join_button = null
	copy_code_button = null
	copy_link_button = null
	_limit_buttons.clear()
	var vb: VBoxContainer = UITheme.make_window(self, Vector2(940, 1300))
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(UITheme.make_title(title))
	return vb

func _centered(text: String, size: int, color: Color) -> Label:
	var l: Label = UITheme.make_label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _button(vb: Container, text: String, kind: String, cb: Callable, size: int = 34, height: float = 104.0) -> Button:
	var b: Button = UITheme.make_button(text, kind, size, height)
	b.pressed.connect(cb)
	vb.add_child(b)
	return b

func _error_text(reason: String) -> String:
	var key: String = "online.err." + reason
	var text: String = I18n.t(key)
	return text if text != key else I18n.t("online.err.other") % reason

# --- выбор: создать или войти ---
func _show_choice(error: String = "") -> void:
	state = "choice"
	var vb: VBoxContainer = _window(I18n.t("online.title"))
	if not error.is_empty():
		vb.add_child(_centered(error, 28, ERROR_COLOR))
	_button(vb, I18n.t("online.create"), "gold", _show_create, 38, 120.0)
	_button(vb, I18n.t("online.join"), "stone", func(): _show_join(), 38, 120.0)
	_button(vb, I18n.t("ui.back"), "stone", func(): closed.emit(), 30)

# --- создание: настройки комнаты ---
func _show_create() -> void:
	state = "create"
	var vb: VBoxContainer = _window(I18n.t("online.create"))
	vb.add_child(UITheme.make_label(I18n.t("online.turn_time"), 30, UITheme.PARCHMENT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	for sec in TURN_LIMITS:
		var b: Button = UITheme.make_button(I18n.t("settings.off") if sec == 0 else I18n.t("settings.seconds") % sec, "view", 32)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_turn_limit.bind(sec))
		row.add_child(b)
		_limit_buttons.append(b)
	vb.add_child(UITheme.make_label(I18n.t("online.turn_time_hint"), 24, UITheme.PARCHMENT_DARK))
	_refresh_limits()
	_button(vb, I18n.t("online.create_go"), "gold", _create, 38, 120.0)
	_button(vb, I18n.t("ui.back"), "stone", func(): _show_choice(), 30)

func _set_turn_limit(sec: int) -> void:
	turn_limit = sec
	_refresh_limits()

func _refresh_limits() -> void:
	for i in _limit_buttons.size():
		_limit_buttons[i].button_pressed = TURN_LIMITS[i] == turn_limit

func _create() -> void:
	var attempt: int = _show_busy(I18n.t("online.creating"), func(): _show_create())
	var link := NetSession.new()
	add_child(link)
	_link = link
	var ok: bool = await link.create_room(server, build, randi_range(1, 999999999), "", {"turn": turn_limit})
	if attempt != _attempt:
		return
	if not ok:
		error_key = link.error
		_drop_link()
		_show_choice(_error_text(error_key))
		return
	room_code = link.code
	_show_wait()
	var joined: bool = await link.wait_opponent()
	if attempt != _attempt:
		return # создатель нажал «Отмена»
	if joined:
		connected.emit(link)
		return
	error_key = link.error
	_drop_link()
	_show_choice(_error_text(error_key))

# --- ожидание соперника: код и ссылка ---
func _show_wait() -> void:
	state = "wait"
	var vb: VBoxContainer = _window(I18n.t("online.code_label"))
	var code := UITheme.make_label(room_code, 140, UITheme.GOLD_LIGHT, false)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.add_theme_font_override("font", UITheme.bold_font())
	code.add_theme_color_override("font_outline_color", UITheme.OUTLINE)
	code.add_theme_constant_override("outline_size", 12)
	vb.add_child(code)
	vb.add_child(_centered(I18n.t("online.share_hint"), 28, UITheme.PARCHMENT))
	copy_code_button = _button(vb, I18n.t("online.copy_code"), "stone", func(): _copy(copy_code_button, room_code, "online.copy_code"), 32)
	var link: String = _session.invite_link(room_code) if _session != null else ""
	if not link.is_empty():
		copy_link_button = _button(vb, I18n.t("online.copy_link"), "gold", func(): _copy(copy_link_button, link, "online.copy_link"), 32)
	vb.add_child(_centered(I18n.t("online.wait_opponent"), 32, UITheme.GOLD_LIGHT))
	_button(vb, I18n.t("ui.cancel"), "stone", _cancel_wait, 30)

func _copy(button: Button, text: String, label_key: String) -> void:
	DisplayServer.clipboard_set(text)
	button.text = I18n.t("online.copied")
	await get_tree().create_timer(1.6, true, false, true).timeout
	if is_instance_valid(button):
		button.text = I18n.t(label_key)

# Создатель передумал: ждать больше не нужно, код освобождается
func _cancel_wait() -> void:
	var link: NetSession = _link
	_show_busy(I18n.t("online.connecting"))
	_link = null
	if link != null:
		await link.cancel_wait()
		link.queue_free()
	if state == "busy":
		_show_choice()

# --- вход по коду ---
func _show_join(prefill: String = "", error: String = "") -> void:
	state = "join"
	var vb: VBoxContainer = _window(I18n.t("online.join"))
	vb.add_child(_centered(I18n.t("online.enter_code"), 30, UITheme.PARCHMENT))
	code_edit = UITheme.make_line_edit(I18n.t("online.code_hint"))
	code_edit.text = prefill
	code_edit.text_changed.connect(_on_code_changed)
	code_edit.text_submitted.connect(func(_text: String): _on_join_pressed())
	vb.add_child(code_edit)
	var message: Label = _centered(error, 28, ERROR_COLOR)
	message.name = "ErrorLabel"
	message.visible = not error.is_empty()
	vb.add_child(message)
	join_button = _button(vb, I18n.t("online.join_go"), "gold", _on_join_pressed, 38, 120.0)
	join_button.disabled = prefill.length() < CODE_MIN
	_button(vb, I18n.t("ui.back"), "stone", func(): _show_choice(), 30)
	_focus_code.call_deferred()

func _focus_code() -> void:
	if code_edit != null and code_edit.is_inside_tree():
		code_edit.grab_focus()

func _on_code_changed(text: String) -> void:
	var clean: String = clean_code(text)
	if clean != text:
		code_edit.text = clean
		code_edit.caret_column = clean.length()
	join_button.disabled = clean.length() < CODE_MIN
	var message: Node = find_child("ErrorLabel", true, false)
	if message != null:
		message.visible = false

func _on_join_pressed() -> void:
	if code_edit == null or join_button == null or join_button.disabled:
		return
	_join(clean_code(code_edit.text))

func _join(code: String) -> void:
	var attempt: int = _show_busy(I18n.t("online.connecting"), func(): _show_join(code))
	var link := NetSession.new()
	add_child(link)
	_link = link
	var ok: bool = await link.join_room(server, code, build, 0.0)
	if attempt != _attempt:
		return
	if ok:
		connected.emit(link)
		return
	error_key = link.error
	_drop_link()
	_show_join(code, _error_text(error_key))

# Экран ожидания ответа сервера с кнопкой «Отмена». Возвращает номер попытки.
func _show_busy(text: String, back: Callable = Callable()) -> int:
	state = "busy"
	_attempt += 1
	var vb: VBoxContainer = _window(I18n.t("online.title"))
	vb.add_child(_centered(text, 36, UITheme.GOLD_LIGHT))
	_button(vb, I18n.t("ui.cancel"), "stone", _busy_cancel.bind(back), 30)
	return _attempt

# «Отмена» во время запроса: ответ на него больше не нужен
func _busy_cancel(back: Callable) -> void:
	_attempt += 1
	_drop_link()
	if back.is_valid():
		back.call()
	else:
		_show_choice()

func _drop_link() -> void:
	if _link != null:
		_link.queue_free()
		_link = null
