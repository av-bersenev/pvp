extends Node
# Менеджер сессии (autoload «GameSession»): режим запуска партии и пользовательские настройки.
# Главное меню выставляет mode и меняет сцену на game_board.tscn; сама сцена партии при прямом
# запуске (тесты, F6) работает с режимом по умолчанию — «2 игрока», сразу драфт.

const MODE_HOTSEAT: String = "hotseat"
const MODE_CONTINUE: String = "continue"
const MODE_AI: String = "ai" # «Против ИИ»: игрок 1 — человек, игрок 2 — бот (scripts/bot_ai.gd)
const MODE_ONLINE: String = "online" # зарезервировано для этапа 8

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
var language: String = "auto" # «auto» — по языку системы
var ai_difficulty: String = AI_EXPERIENCED
var anim_speed: float = 1.0 # скорость анимаций: 1x или 2x
var camera_follow: bool = true # камера следует за активным героем
var sound_volume: float = 1.0 # громкость звуков 0..1, 0 — выключены
var onboarding_done: bool = false # подсказки первой партии пройдены или пропущены
var turn_time_limit: int = 45 # лимит времени на ход человека, см. TURN_LIMITS

func _ready() -> void:
	load_settings()
	apply_language()

# «ru» или «en»: что реально показывать при текущей настройке
func resolved_language() -> String:
	if language == "ru" or language == "en":
		return language
	if DisplayServer.get_name() == "headless":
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
	if DisplayServer.get_name() == "headless" or not OS.has_feature("editor"):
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
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(SETTINGS_PATH):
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
	var limit: int = int(data.get("turn_time_limit", 45))
	turn_time_limit = limit if limit in TURN_LIMITS else 45
	ai_difficulty = AI_NOVICE if str(data.get("ai_difficulty", "")) == AI_NOVICE else AI_EXPERIENCED

func save_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"anim_speed": anim_speed, "camera_follow": camera_follow, "turn_time_limit": turn_time_limit, "ai_difficulty": ai_difficulty, "onboarding_done": onboarding_done, "language": language, "sound_volume": sound_volume}))

# Скорость анимаций сразу применяется ко всему движку (Tween и таймеры)
func apply_speed() -> void:
	Engine.time_scale = anim_speed * BASE_ANIM_SCALE
