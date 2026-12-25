class_name GameData
extends RefCounted

# Артефакты. Поля:
#   use     — когда можно играть: "turn" (в свой ход через меню), "react" (реактивно во всплывающем
#             окне события)
#   targets — действие направлено на противника (от него защищает «Щит героя»)
#   charges — число зарядов (по умолчанию артефакт одноразовый)
#   react_on — окно, в котором артефакт играется как реакция ("opp_turn": перед броском соперника)
#   timing  — подпись «когда играется» (artifact.timing.<вид>), по умолчанию "turn"
#   kit     — есть у каждого игрока с начала партии, в пул выбора не входит, за порталом пропадает
#   dungeon_only — артефакт открывается для выбора только с Портала 33 → 34 и в Подземелье (62, 63, 80)
const ARTIFACTS: Dictionary = {
	"diamond_arrow": {
		"name": "Алмазная стрела",
		"desc": "Отодвинь противника на 1–5 клеток назад.",
		"use": ["turn"], "targets": true,
	},
	"sword_of_honor": {
		"name": "Меч чести",
		"desc": "Передвинь своего героя на 1–5 клеток вперёд.",
		"use": ["turn"], "targets": false,
	},
	"lords_mark": {
		"name": "Метка владыки",
		"desc": "Передвинь противника на 1–3 клетки вперёд или назад.",
		"use": ["turn"], "targets": true,
	},
	"poison_arrow": {
		"name": "Отравленная стрела",
		"desc": "Передвинь героя на 3 клетки вперёд. Противник пропускает ход.",
		"use": ["turn"], "targets": true,
	},
	"portal_scroll": {
		"name": "Свиток портала",
		"desc": "Передвинь своего героя на 1–3 клетки вперёд или назад.",
		"use": ["turn"], "targets": false,
	},
	"pathfinder_boots": {
		"name": "Сапоги следопыта",
		"desc": "Включаются сразу и до конца игры: +1 к результату каждого броска кубика. Отменить нельзя. Доступны с Портала (33+) и в Подземелье.",
		"use": ["passive"], "targets": false, "dungeon_only": true, "timing": "on_take",
	},
	"sorcery_curse": {
		"name": "Колдовские чары",
		"desc": "До конца игры противник получает −1 к каждому броску кубика. Доступен с Портала (33+) и в Подземелье.",
		"use": ["turn"], "targets": true, "dungeon_only": true,
	},
	"spellbook": {
		"name": "Книга заклинаний",
		"desc": "После своего броска: перебрось кубик. Не более 2 раз за партию.",
		"use": ["roll"], "targets": false, "charges": 2, "timing": "own_roll",
	},
	"fortune_mantle": {
		"name": "Мантия фортуны",
		"desc": "До броска: назначь любое число от 1 до 6, герой сразу пойдёт.",
		"use": ["turn"], "targets": false,
	},
	"double_dragon": {
		"name": "Амулет «Двойной дракон»",
		"desc": "После своего броска: удвой выпавшее число (до модификаторов).",
		"use": ["roll"], "targets": false, "timing": "own_roll",
	},
	"dream_scepter": {
		"name": "Скипетр сновидений",
		"desc": "Если противник на той же или соседней клетке общего трека, он пропускает 3 хода.",
		"use": ["turn"], "targets": true,
	},
	"joker_trap": {
		"name": "Ловушка Джокера",
		"desc": "Отметь 2 разные клетки на пути противника, на Горе или в Подземелье. Противник, остановившийся на одной из них, пропускает 2 хода, ловушка исчезает.",
		"use": ["turn"], "targets": false,
	},
	"chief_talisman": {
		"name": "Талисман вождя",
		"desc": "Если противник в 1–2 клетках до или после логова чудища, он пропускает ходы от этого чудища (2 или 3).",
		"use": ["turn"], "targets": true,
	},
	"crown_of_power": {
		"name": "Корона власти",
		"desc": "В свой ход: противник пропускает 2 хода. После его броска: он остаётся на месте и пропускает этот ход и следующий.",
		"use": ["turn", "react"], "react_on": "opp_turn", "targets": true, "timing": "opp_turn",
	},
	"silence_sphere": {
		"name": "Сфера безмолвия",
		"desc": "После броска противника: отмени его ход, герой не пойдёт.",
		"use": ["react"], "react_on": "opp_turn", "targets": true, "timing": "opp_turn",
	},
	"hero_shield": {
		"name": "Щит героя",
		"desc": "Отражает атаку чудища, направленное действие артефакта или способность героя противника. В свой ход включает защиту заранее, в чужой — играется в ответ.",
		"use": ["turn", "react"], "targets": false, "timing": "attack",
	},
	"void_lasso": {
		"name": "Шлем сомнений",
		"desc": "В ответ на атаку чудища: атака уходит на противника, он пропускает 2 хода на своей клетке.",
		"use": ["react"], "targets": false, "timing": "attack_monster",
	},
	"voodoo_doll": {
		"name": "Кукла Вуду",
		"desc": "В свой следующий ход противник не может играть артефакты.",
		"use": ["turn"], "targets": true,
	},
	"clan_harpoon": {
		"name": "Гарпун клана Ветвей",
		"desc": "Поменяйся местами с противником в радиусе 4 клеток общего трека.",
		"use": ["turn"], "targets": true,
	},
	"black_king_rod": {
		"name": "Жезл чёрного короля",
		"desc": "В ответ на артефакт противника: отмени его действие.",
		"use": ["react"], "targets": false, "timing": "opp_turn",
	},
	"fireball": {
		"name": "Огненный шар",
		"desc": "Отбрось противника на 2 клетки назад. Есть у каждого героя с начала партии, за порталом пропадает.",
		"use": ["turn"], "targets": true, "kit": true,
	},
	"horseshoe": {
		"name": "Подкова",
		"desc": "После своего броска: +2 клетки к этому ходу. Есть у каждого героя с начала партии, за порталом пропадает.",
		"use": ["roll"], "targets": false, "kit": true, "timing": "own_roll",
	},
	"slingshot": {
		"name": "Рогатка",
		"desc": "Отбрось противника на 1 клетку назад.",
		"use": ["turn"], "targets": true, "mini": true,
	},
	"spell_page": {
		"name": "Страница заклинаний",
		"desc": "После своего броска: перебрось кубик. Новый результат обязателен.",
		"use": ["roll"], "targets": false, "mini": true, "timing": "own_roll",
	},
	"rusty_dagger": {
		"name": "Ржавый кинжал",
		"desc": "Передвинь своего героя на 1 клетку вперёд.",
		"use": ["turn"], "targets": false, "mini": true,
	},
	"harpy_feather": {
		"name": "Перо гарпии",
		"desc": "После своего броска: прибавь 1 к результату или вычти 1.",
		"use": ["roll"], "targets": false, "mini": true, "timing": "own_roll",
	},
	"broken_shield": {
		"name": "Сломанный щит",
		"desc": "В начале пропускаемого хода: отмени один пропуск и сразу ходи.",
		"use": ["skip"], "targets": false, "mini": true, "timing": "own_skip",
	},
}

# Артефакты, которые разбирают игроки: на старте, на клетках с кубком и за портал; каждый — в одном экземпляре на партию.
# Остальные есть у каждого сразу (kit) или берутся на клетках с мешком, сколько угодно одинаковых (mini)
static func pool_ids() -> Array:
	return ARTIFACTS.keys().filter(in_pool)

static func in_pool(aid: String) -> bool:
	return not is_kit(aid) and not is_mini(aid)

static func kit_ids() -> Array:
	return ARTIFACTS.keys().filter(is_kit)

static func is_kit(aid: String) -> bool:
	return ARTIFACTS[aid].get("kit", false)

static func mini_ids() -> Array:
	return ARTIFACTS.keys().filter(is_mini)

static func is_mini(aid: String) -> bool:
	return ARTIFACTS[aid].get("mini", false)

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
	11: {"mini": true},
	13: {"push_enemy": 4},
	16: {"duel": true},
	17: {"mini": true},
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
	9:  {"mini": true},
	12: {"duel": true},
	15: {"mini": true},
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
# Первая клетка общего трека (0–31 — личные ветки игроков, они не пересекаются)
const SHARED_START: int = 32
const PORTAL_FROM: int = 33
const PORTAL_TO: int = 34
const FINISH_STEP: int = 90 # последняя клетка маршрута (кубок): индексы клеток 0–90

# Логова чудищ: атака при каждой остановке на любой клетке min..max, пропуск skip ходов
const MONSTERS: Dictionary = {
	"spider": {"name": "Паук-Сапиенс", "min": 44, "max": 47, "skip": 2},
	"ash_born": {"name": "Рождённый в пепле", "min": 66, "max": 69, "skip": 2},
	# once: бьёт один раз за пребывание в логове; повторно — только после выхода за клетки min..max и возврата
	"abyss_king": {"name": "Король Бездны", "min": 81, "max": 86, "skip": 3, "once": true},
}

const HELM_SKIP: int = 2 # «Шлем сомнений»: столько ходов пропускает противник от любого чудища, в том числе от Короля Бездны

# id чудища, в логове которого стоит клетка step ("" — клетка не логово)
static func monster_at(step: int) -> String:
	for mid in MONSTERS:
		var m: Dictionary = MONSTERS[mid]
		if step >= m["min"] and step <= m["max"]:
			return mid
	return ""

# id чудища, рядом с логовом которого (1–2 клетки до или после) стоит клетка step ("" — нигде не рядом)
static func monster_near(step: int) -> String:
	for mid in MONSTERS:
		var m: Dictionary = MONSTERS[mid]
		if (step >= m["min"] - 2 and step < m["min"]) or (step > m["max"] and step <= m["max"] + 2):
			return mid
	return ""

# --- ЛОКАЛИЗОВАННЫЕ НАЗВАНИЯ (русские значения в константах — для логов; интерфейс берёт отсюда) ---
static func artifact_name(id: String) -> String:
	return I18n.t("artifact.%s.name" % id)

static func artifact_desc(id: String) -> String:
	return I18n.t("artifact.%s.desc" % id)

# Когда играется: подпись на экране выбора артефакта
static func artifact_timing(id: String) -> String:
	return I18n.t("artifact.timing.%s" % ARTIFACTS[id].get("timing", "turn"))

static func hero_name(id: String) -> String:
	return I18n.t("hero.%s.name" % id)

static func hero_short(id: String) -> String:
	return I18n.t("hero.%s.short" % id)

static func hero_ability(id: String) -> String:
	return I18n.t("hero.%s.ability" % id)

static func hero_desc(id: String) -> String:
	return I18n.t("hero.%s.desc" % id)

static func monster_name(id: String) -> String:
	return I18n.t("monster.%s.name" % id)
