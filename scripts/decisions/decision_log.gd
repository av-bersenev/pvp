class_name DecisionLog
extends RefCounted
# Все решения партии по порядку. Партия — это номер (seed), режим и этот список: по ним она
# проигрывается заново (MatchReplay.replay_record), а в онлайне те же записи уйдут сопернику.
# Записи двух видов:
#   действие игрока:  {"c": "turn" | "end" | "hero" | "artifact", "p": игрок, "id": артефакт}
#   ответ на вопрос:  {"a": вид вопроса, "p": кому задан, "v": выбранное значение}

var entries: Array[Dictionary] = []
var complete: bool = true # false — партия продолжена из старого сохранения: начало не записано
var cursor: int = 0 # следующая запись при повторе

func clear() -> void:
	entries.clear()
	complete = true
	cursor = 0

func add_command(command: Dictionary) -> void:
	entries.append(command.duplicate())

func add_answer(kind: String, player: int, value: Variant) -> void:
	entries.append({"a": kind, "p": player, "v": value})

func has_next() -> bool:
	return cursor < entries.size()

# Следующая запись при повторе; {} — записи кончились
func take() -> Dictionary:
	if not has_next():
		return {}
	cursor += 1
	return entries[cursor - 1]

# Запись из JSON (сохранение, сеть): целые числа приходят как float
static func normalize(source: Dictionary) -> Dictionary:
	var entry: Dictionary = {}
	for key in source:
		var value: Variant = source[key]
		if value is float and value == floorf(value):
			value = int(value)
		entry[key] = value
	return entry

static func from_entries(list: Array) -> DecisionLog:
	var log := DecisionLog.new()
	for source in list:
		log.entries.append(normalize(source))
	return log
