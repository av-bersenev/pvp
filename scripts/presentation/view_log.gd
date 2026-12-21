class_name ViewLog
extends RefCounted
# Журнал обращений правил к экрану (проверка этапа 5 рефакторинга): имя действия «пульта» и его простые
# данные, строго по порядку. На партию собирается цепочка отпечатков (как в tests/autorun.gd --viewlog):
# если перенос правил в другие файлы поменяет порядок или состав эффектов, цепочка разойдётся.
# Включается только в проверках; в игре BoardView.log равен null и ничего не стоит.

var enabled: bool = true # выключают на время повтора партии по записи
var count: int = 0
var chain: String = ""
var full: FileAccess = null # сюда по строке на обращение: так ищут место расхождения двух прогонов

func add(action: String, args: Array = []) -> void:
	if not enabled:
		return
	var line: String = "%s %s" % [action, str(args)]
	chain = (chain + line).md5_text()
	count += 1
	if full != null:
		full.store_line(line)

# Строка итога партии; счётчики начинаются заново
func take(game_seed: int) -> String:
	var text: String = "партия №%d: обращений %d, цепочка %s" % [game_seed, count, chain]
	reset()
	return text

func reset() -> void:
	count = 0
	chain = ""
