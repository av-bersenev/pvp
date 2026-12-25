extends Node
# Менеджер сессии (autoload «GameSession»): режим запуска партии и пользовательские настройки.
# Главное меню выставляет mode и меняет сцену на game_board.tscn; сама сцена партии при прямом
# запуске (тесты, F6) работает с режимом по умолчанию — «2 игрока», сразу драфт.

const MODE_HOTSEAT: String = "hotseat"
const MODE_CONTINUE: String = "continue"
const MODE_AI: String = "ai" # «Против ИИ»: игрок 1 — человек, игрок 2 — бот (scripts/bot_ai.gd)
const MODE_ONLINE: String = "online" # партия по сети, данные комнаты — в online

const AI_NOVICE: String = "novice" # мягкий ИИ
const AI_EXPERIENCED: String = "experienced" # тактический ИИ (по умолчанию)

const SETTINGS_PATH: String = "user://settings.json"
const TURN_LIMITS: Array[int] = [0, 30, 45, 60] # секунды на ход, 0 — без лимита
const MAIN_MENU_SCENE: String = "res://scenes/main_menu.tscn"
const GAME_SCENE: String = "res://scenes/game_board.tscn"

signal language_changed(lang: String)

const BASE_ANIM_SCALE: float = 0.8 # темп «1x»: на 20% спокойнее, «2x» ровно вдвое быстрее

const LANGUAGES: Array[String] = ["auto", "ru", "en"]

var mode: String = MODE_HOTSEAT
var online: Dictionary = {} # NetSession.config() для партии по сети
var language: String = "auto" # «auto» — по языку системы
var ai_difficulty: String = AI_EXPERIENCED
var anim_speed: float = 1.0 # скорость анимаций: 1x или 2x
var camera_follow: bool = true # камера следует за активным героем
var sound_volume: float = 1.0 # громкость звуков 0..1, 0 — выключены
var onboarding_done: bool = false # подсказки первой партии пройдены или пропущены
var turn_time_limit: int = 0 # лимит времени на ход человека, см. TURN_LIMITS; пока без лимита, см. docs/RULES.md

const DEFAULT_SERVER: String = "http://127.0.0.1:8765" # без ключа --server и вне браузера; боевой адрес появится на шаге 4

func _ready() -> void:
	load_settings()
	apply_language()
	if OS.has_feature("web"): # окно браузера широкое, а игра вертикальная: поля по бокам вместо растягивания
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_start_online_from_args()

# Ключи после `--` в командной строке: {"имя": "значение"}
func _user_args() -> Dictionary:
	var args: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.trim_prefix("--").split("=", true, 1)
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	return args

# Адрес сервера комнат: ключ --server, в браузере — тот же адрес, откуда открыта игра
# (сервер отдаёт и игру, и комнаты), иначе DEFAULT_SERVER
func online_server() -> String:
	var arg: String = str(_user_args().get("server", ""))
	if not arg.is_empty():
		return arg
	if OS.has_feature("web"):
		var origin: Variant = JavaScriptBridge.eval("window.location.origin")
		if origin is String and not (origin as String).is_empty() and origin != "null":
			return origin
	return DEFAULT_SERVER

# Ссылка-приглашение в комнату (только в браузере; в других сборках пустая строка)
func invite_link(room_code: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var base: Variant = JavaScriptBridge.eval("window.location.origin + window.location.pathname")
	return "%s?room=%s" % [base, room_code] if base is String else ""

# Код комнаты из адреса страницы (`…/?room=ABCDE`): отдаётся один раз и убирается из адреса,
# чтобы обновление страницы не пыталось войти в ту же комнату снова
func take_invite_code() -> String:
	if not OS.has_feature("web"):
		return ""
	var raw: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('room') || ''")
	if not (raw is String) or (raw as String).is_empty():
		return ""
	JavaScriptBridge.eval("window.history.replaceState(null, '', window.location.pathname)")
	return OnlineLobby.clean_code(raw)

# Оба игрока в комнате: начать партию по сети. again — вернуться в уже начатую (запись партии придёт с сервера).
func begin_online(link: NetSession, again: bool = false) -> void:
	prepare_online(link, again)
	start_game(MODE_ONLINE)

# Данные комнаты для партии (то же, что begin_online, но без смены сцены: так запускают тесты)
func prepare_online(link: NetSession, again: bool = false) -> void:
	online = link.config()
	online["again"] = again
	if again:
		online["entries"] = link.inbox_copy() # партия на этом устройстве доиграет эту запись
	OnlineSave.write(link.saved_config(BuildInfo.STAMP)) # чтобы можно было вернуться после закрытия вкладки
	link.queue_free()

# Партия, в которую можно вернуться, или {}
func saved_online() -> Dictionary:
	return OnlineSave.read(BuildInfo.STAMP)

# Вернуться в сохранённую партию: false (и error в link) — не получилось, причина в link.error
func rejoin_online(link: NetSession) -> bool:
	var saved: Dictionary = saved_online()
	if saved.is_empty():
		link.error = "no_room"
		return false
	var ok: bool = await link.rejoin(saved, BuildInfo.STAMP)
	if not ok:
		if link.error != "no_connection": # без связи можно попробовать ещё раз, остальное — безвозвратно
			OnlineSave.delete()
		return false
	begin_online(link, true)
	return true

# Запуск без экранов, для тестов и tools/online_local.sh:
# `-- --online=host|join --room=КОД [--server=URL]`
func _start_online_from_args() -> void:
	var args: Dictionary = _user_args()
	if not args.has("online"):
		return
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var back := ColorRect.new() # закрывает меню под собой
	back.color = UITheme.SLATE_DARK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var label: Label = UITheme.make_label(I18n.t("online.connecting"), 48, UITheme.PARCHMENT)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back.add_child(label)

	var link := NetSession.new()
	add_child(link)
	var server: String = online_server()
	var room: String = args.get("room", "")
	var ok: bool = false
	if args["online"] == "host":
		ok = await link.create_room(server, BuildInfo.STAMP, randi_range(1, 999999999), room)
		if ok:
			label.text = I18n.t("online.room_wait") % link.code
			ok = await link.wait_opponent()
	else:
		ok = await link.join_room(server, room, BuildInfo.STAMP)
	if not ok:
		label.text = I18n.t("online.failed") % link.error
		return
	layer.queue_free()
	begin_online(link)

# «ru» или «en»: что реально показывать при текущей настройке
func resolved_language() -> String:
	if language == "ru" or language == "en":
		return language
	if RunMode.headless:
		return "ru" # тесты не зависят от локали машины
	return "ru" if OS.get_locale_language().to_lower() == "ru" else "en"

func apply_language() -> void:
	TranslationServer.set_locale(resolved_language())
	language_changed.emit(resolved_language())

func set_language(lang: String) -> void:
	if not (lang in LANGUAGES):
		return
	language = lang
	save_settings()
	apply_language()

func build_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.1.0"))

var _build_stamp_cache: String = ""

# Метка сборки: в редакторе на десктопе — свежие дата и хеш из git (кэшируется), иначе зашитая BuildInfo.STAMP
func build_stamp() -> String:
	if RunMode.headless or not OS.has_feature("editor"):
		return BuildInfo.STAMP
	if _build_stamp_cache.is_empty():
		_build_stamp_cache = BuildInfo.STAMP
		var out: Array = []
		if OS.execute("git", ["rev-parse", "--short=6", "HEAD"], out) == 0 and not out.is_empty():
			var hash: String = str(out[0]).strip_edges()
			if not hash.is_empty():
				var d: Dictionary = Time.get_date_dict_from_system()
				_build_stamp_cache = "%04d.%02d.%02d-%s" % [d["year"], d["month"], d["day"], hash]
	return _build_stamp_cache

func start_game(new_mode: String) -> void:
	mode = new_mode
	get_tree().change_scene_to_file(GAME_SCENE)

func go_to_menu() -> void:
	mode = MODE_HOTSEAT
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)

func load_settings() -> void:
	if RunMode.headless or not FileAccess.file_exists(SETTINGS_PATH):
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		return
	var lang: String = str(data.get("language", "auto"))
	language = lang if lang in LANGUAGES else "auto"
	anim_speed = 2.0 if float(data.get("anim_speed", 1.0)) >= 2.0 else 1.0
	camera_follow = bool(data.get("camera_follow", true))
	sound_volume = clampf(float(data.get("sound_volume", 1.0)), 0.0, 1.0)
	onboarding_done = bool(data.get("onboarding_done", false))
	var limit: int = int(data.get("turn_limit", 0)) # прежний ключ turn_time_limit (45 с по умолчанию) не читаем: с 25.12.2026 все начинают без лимита
	turn_time_limit = limit if limit in TURN_LIMITS else 0
	ai_difficulty = AI_NOVICE if str(data.get("ai_difficulty", "")) == AI_NOVICE else AI_EXPERIENCED

func save_settings() -> void:
	if RunMode.headless:
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"anim_speed": anim_speed, "camera_follow": camera_follow, "turn_limit": turn_time_limit, "ai_difficulty": ai_difficulty, "onboarding_done": onboarding_done, "language": language, "sound_volume": sound_volume}))

# Скорость анимаций сразу применяется ко всему движку (Tween и таймеры)
func apply_speed() -> void:
	Engine.time_scale = anim_speed * BASE_ANIM_SCALE
