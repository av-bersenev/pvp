class_name RunMode
extends RefCounted
# Идёт ли игра без окна (тесты, автопрогоны) и что в ней при этом включено. Без окна по умолчанию молчат
# анимации, таймеры, подсказки обучения и запись файлов; тест включает нужное: RunMode.allow("timer").
# Единственное место, где игра узнаёт о тестах; с окном всё включено всегда, а "motion" ещё и показывает анимации в автотесте.

const PARTS: Array[String] = ["motion", "timer", "hints", "saves", "online_save"]

static var headless: bool = DisplayServer.get_name() == "headless"
static var _allowed: Dictionary = {}

static func allow(part: String, on: bool = true) -> void:
	assert(part in PARTS)
	_allowed[part] = on

# Включено ли тестом явно
static func forced(part: String) -> bool:
	return _allowed.get(part, false)

static func has(part: String) -> bool:
	return not headless or forced(part)
