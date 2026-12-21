class_name MatchStats
extends RefCounted
# Счётчики партии для экрана итогов. По каждому показателю — массив [игрок 0, игрок 1].
# Сами счётчики — обычный словарь: его сохраняют, сравнивают и кладут в отпечаток как есть.
# Здесь только правила работы с ним, чтобы они не лежали в game_board.gd.

const KEYS: Array[String] = ["artifacts_used", "hero_powers", "traps_triggered", "duels_won", "monster_hits"]

static func empty() -> Dictionary:
	var stats: Dictionary = {}
	for key in KEYS:
		stats[key] = [0, 0]
	return stats

static func count(stats: Dictionary, key: String, player_idx: int) -> void:
	stats[key][player_idx] += 1

# Из сохранения; в старых файлах счётчиков нет или не все — недостающее берётся нулями
static func from_saved(saved: Dictionary) -> Dictionary:
	var stats: Dictionary = empty()
	for key in KEYS:
		var arr: Array = saved.get(key, [0, 0])
		for i in mini(2, arr.size()):
			stats[key][i] = int(arr[i])
	return stats
