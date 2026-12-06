class_name GameData
extends RefCounted

const ARTIFACTS: Dictionary = {
	"diamond_arrow": {
		"name": "Алмазная стрела",
		"desc": "Отодвинь противника на 1–5 клеток назад.",
	},
	"sword_of_honor": {
		"name": "Меч чести",
		"desc": "Передвинь своего героя на 1–5 клеток вперёд.",
	},
	"lords_mark": {
		"name": "Метка владыки",
		"desc": "Передвинь противника на 1–3 клетки вперёд или назад.",
	},
	"poison_arrow": {
		"name": "Отравленная стрела",
		"desc": "Передвинь героя на 3 клетки вперёд. Противник пропускает ход.",
	},
	"pathfinder_boots": {
		"name": "Сапоги следопыта",
		"desc": "До конца игры +1 к результату каждого броска кубика.",
	},
	"sorcery_curse": {
		"name": "Колдовские чары",
		"desc": "До конца игры противник получает −1 к каждому броску кубика.",
	},
}

const HEROES: Dictionary = {
	"charlie": {
		"name": "Чарли, Рассекающий Ветер (пёс)",
		"short_name": "Чарли",
		"ability": "Сторожевой пёс",
		"uses": 1,
		"desc": "1 раз за игру: в течение 1 хода противники не могут пройти мимо твоего героя.",
	},
	"jane": {
		"name": "Джейн из Клана Ветвей (дрофка)",
		"short_name": "Джейн",
		"ability": "Шаг в тени",
		"uses": 1,
		"desc": "1 раз за игру: выбери противника на расстоянии <= 2 клеток. После его следующего перемещения встань сразу позади него.",
	},
	"fatih": {
		"name": "Фатих (маг)",
		"short_name": "Фатих",
		"ability": "Невидимые страницы",
		"uses": 2,
		"desc": "2 раза за игру: заставь противника перебросить кубик (срабатывает автоматически при его броске).",
	},
	"chuck": {
		"name": "Чак Кроули (демон)",
		"short_name": "Чак Кроули",
		"ability": "Яростный рёв",
		"uses": 1,
		"desc": "1 раз за игру: оттолкни противников на расстоянии 1–2 клеток на расстояние 3 клеток от себя.",
	},
	"skairon": {
		"name": "Скайрон Подземный (скелет)",
		"short_name": "Скайрон",
		"ability": "Бросить кости",
		"uses": 1,
		"desc": "Призови 2 скелетов на выбранные клетки. Противник, попавший на скелета, отступает на 2 клетки назад.",
	},
	"false_richard": {
		"name": "Лжеричард VII (рыцарь)",
		"short_name": "Лжеричард VII",
		"ability": "Поединок веры",
		"uses": 1,
		"desc": "1 раз за игру: поединок на кубиках. Победитель +3 клетки, проигравший −3 клетки.",
	},
}

const LEFT_CELLS: Dictionary = {
	4:  {"skip": 1},
	5:  {"teleport": 10},
	9:  {"skip": 1},
	13: {"push_enemy": 4},
	16: {"duel": true},
	18: {"teleport": 10},
	22: {"teleport": 19},
	23: {"artifact": true},
	24: {"artifact": true},
	25: {"artifact": true},
	30: {"artifact": true, "duel": true},
}

const RIGHT_CELLS: Dictionary = {
	4:  {"skip": 1},
	5:  {"teleport": 10},
	7:  {"skip": 1},
	12: {"duel": true},
	16: {"push_enemy": 4},
	18: {"teleport": 10},
	22: {"teleport": 19},
	23: {"artifact": true},
	24: {"artifact": true},
	25: {"artifact": true},
	30: {"artifact": true, "duel": true},
}

const SHARED_CELLS: Dictionary = {
	32: {"teleport": 29},
	39: {"skip": 1},
	40: {"skip": 1},
	42: {"duel": true},
	53: {"push_enemy": 4},
	60: {"teleport": 56},
	62: {"artifact": true},
	63: {"artifact": true},
	75: {"push_enemy": 4},
	80: {"artifact": true},
}

# Портал: проход мимо клетки PORTAL_FROM или остановка на ней переносит на PORTAL_TO
# и даёт выбор артефакта (логика — в _move_player_to)
const PORTAL_FROM: int = 33
const PORTAL_TO: int = 34

# Логова чудищ: атака при каждой остановке на любой клетке min..max, пропуск skip ходов
const MONSTERS: Dictionary = {
	"spider": {"name": "Паук-Сапиенс", "min": 44, "max": 47, "skip": 2},
	"ash_born": {"name": "Рождённый в пепле", "min": 66, "max": 69, "skip": 2},
	"abyss_king": {"name": "Король Бездны", "min": 81, "max": 86, "skip": 3},
}

# id чудища, в логове которого стоит клетка step ("" — клетка не логово)
static func monster_at(step: int) -> String:
	for mid in MONSTERS:
		var m: Dictionary = MONSTERS[mid]
		if step >= m["min"] and step <= m["max"]:
			return mid
	return ""
