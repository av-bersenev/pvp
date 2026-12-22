class_name BotAI
extends RefCounted
# Искусственный интеллект: решения бота в режиме «Против ИИ» и «умных» ботов автотеста (tests/autorun.gd).
# Класс без состояния: board — сцена партии (game_board.gd), who — индекс игрока-бота.
# Случайность берёт только из board.rng_choices, чтобы партия повторялась по номеру.
# Игровые правила не меняет: бот только выбирает среди вариантов, которые игра ему предлагает.

# Приоритет героев на драфте (по результатам симуляции баланса: чем выше, тем сильнее)
const HERO_PRIORITY: Dictionary = {
	"fatih": 6.0, "skairon": 5.0, "chuck": 4.0, "charlie": 3.0, "false_richard": 2.5, "jane": 1.0,
}

# Приоритет артефактов: чем раньше в списке, тем полезнее (Колдовские чары, Сапоги, Шлем, Щит, Корона — сверху)
const ARTIFACT_PRIORITY: Array = [
	"sorcery_curse", "pathfinder_boots", "void_lasso", "hero_shield", "crown_of_power",
	"black_king_rod", "silence_sphere", "poison_arrow", "lords_mark", "portal_scroll",
	"sword_of_honor", "diamond_arrow", "double_dragon", "spellbook", "voodoo_doll", "dream_scepter",
	"clan_harpoon", "chief_talisman", "joker_trap", "fortune_mantle",
]

# Бонус артефакта для конкретного героя: id героя -> {id артефакта: бонус}
const SYNERGY: Dictionary = {
	"skairon": {"joker_trap": 6.0}, # две ловушки Скайрона и две Джокера перекрывают больше клеток
	"fatih": {"hero_shield": 3.0}, # Щит защищает бросок-переброс Фатиха и его самого
	"charlie": {"pathfinder_boots": 2.0},
	"chuck": {"lords_mark": 2.0},
}

# Реакции по убыванию желательности: Шлем наказывает атакующего, Корона — отнимает ходы, Щит дешевле Жезла
const REACTION_PRIORITY: Array = ["void_lasso", "crown_of_power", "hero_shield", "black_king_rod", "silence_sphere"]

# «Новичок»: кубик остаётся честным, мягче только тактика
static func is_novice(board: Node) -> bool:
	return board != null and "ai_difficulty" in board and board.ai_difficulty == "novice"

# Случайный элемент из верхней половины списка, отсортированного по убыванию оценки
static func _top_half(values: Array, score: Callable, rng: GameRng) -> Variant:
	if values.is_empty():
		return null
	var sorted: Array = values.duplicate()
	sorted.sort_custom(func(a, b): return score.call(a) > score.call(b))
	return sorted[rng.range_i(0, ceili(sorted.size() / 2.0) - 1)]

# Ответ бота на вопрос игры. about — вид вопроса и подробности (см. game_board._decide),
# options — варианты ({label, value, disabled, ...}).
# Возвращает значение варианта или null, если у бота нет мнения (тогда выбор случайный).
static func pick(board: Node, who: int, about: Dictionary, options: Array) -> Variant:
	# недоступные варианты и отмена бота не интересуют
	var valid: Array = options.filter(func(o): return not o.get("disabled", false) and not (o["value"] == null or (o["value"] is String and o["value"] == "__cancel__")))
	if valid.is_empty():
		return null
	if who < 0 or who >= board.players.size():
		who = board.current_turn
	var values: Array = []
	for o in valid:
		values.append(o["value"])
	match str(about.get("kind", "")):
		"cell":
			return pick_trap_cell(board, who, valid)
		"reaction":
			return _pick_reaction(values, board, about, who)
		"own_roll":
			return _pick_own_roll(board, who, str(about["artifact"]), int(about["raw"]))
		"reroll":
			return _pick_reroll(int(about["result"]), values, board)
		"param":
			return _pick_param(board, who, str(about["artifact"]), values)
		"hero":
			return pick_hero(values, board) if _all_in(values, GameData.HEROES) else null
		"artifact":
			return pick_artifact(board, who, values) if _all_in(values, GameData.ARTIFACTS) else null
	return null

static func _all_in(values: Array, dict: Dictionary) -> bool:
	for v in values:
		if not (v is String) or not dict.has(v):
			return false
	return not values.is_empty()

# --- ДРАФТ ---
static func pick_hero(values: Array, board: Node = null) -> Variant:
	if is_novice(board):
		return _top_half(values, func(h): return float(HERO_PRIORITY.get(h, 0.0)), board.rng_choices)
	var best: Variant = null
	var best_s: float = -INF
	for hid in values:
		var s: float = float(HERO_PRIORITY.get(hid, 0.0))
		if s > best_s:
			best_s = s
			best = hid
	return best

static func pick_artifact(board: Node, who: int, values: Array) -> Variant:
	var hero_id: String = board.players[who].hero_id
	if is_novice(board):
		return _top_half(values, func(aid): return _artifact_score(aid, hero_id), board.rng_choices)
	var best: Variant = null
	var best_s: float = -INF
	for aid in values:
		var s: float = _artifact_score(aid, hero_id)
		if s > best_s:
			best_s = s
			best = aid
	return best

static func _artifact_score(aid: String, hero_id: String) -> float:
	var idx: int = ARTIFACT_PRIORITY.find(aid)
	var s: float = float(ARTIFACT_PRIORITY.size() - (idx if idx >= 0 else ARTIFACT_PRIORITY.size()))
	return s + float(SYNERGY.get(hero_id, {}).get(aid, 0.0))

# --- РЕАКЦИИ И ОКНА ВО ВРЕМЯ ХОДА ---
static func _pick_reaction(values: Array, board: Node = null, about: Dictionary = {}, who: int = -1) -> Variant:
	if is_novice(board) and "__pass__" in values and board.rng_choices.chance(0.45):
		return "__pass__" # новичок часто даёт сопернику реализовать ход
	# бросок соперника уже виден: Сферу бережём на удачный
	if "silence_sphere" in values and about.has("roll") and _roll_value(board, 1 - who, int(about["roll"])) < SPHERE_FROM:
		values = values.filter(func(v): return not (v is String and v == "silence_sphere"))
		if values == ["__pass__"]:
			return "__pass__"
	for aid in REACTION_PRIORITY:
		if aid in values:
			return aid
	for v in values:
		if not (v is String and v in ["__pass__", "__keep__"]):
			return v
	return null

const SPHERE_FROM: float = 5.0 # «Сфера безмолвия»: ход соперника не хуже этой оценки стоит отменить
const DRAGON_GAIN: float = 3.5 # «Двойной дракон»: удвоение должно дать хотя бы столько

# Чего стоит ход на dice клеток: сами шаги и клетка, на которой герой встанет
static func _roll_value(board: Node, idx: int, dice: int) -> float:
	return float(dice) + landing_score(board, idx, int(board.players[idx].step) + dice)

# Играть ли артефакт на своё выпавшее число: Книга — если средний бросок лучше, Дракон — если удвоение того стоит
static func _pick_own_roll(board: Node, who: int, aid: String, raw: int) -> Variant:
	var mod: int = board.players[who].dice_modifier
	var now: float = _roll_value(board, who, maxi(raw + mod, 0))
	if aid == "double_dragon":
		if is_novice(board):
			return raw >= 3
		return _roll_value(board, who, maxi(raw * 2 + mod, 0)) - now >= DRAGON_GAIN
	if is_novice(board):
		return raw <= 2
	var average: float = 0.0
	for n in range(1, 7):
		average += _roll_value(board, who, maxi(n + mod, 0)) / 6.0
	return now < average - 0.5

# Фатих: перебросить, если у соперника выпало 4 и больше
static func _pick_reroll(result: int, values: Array, board: Node = null) -> Variant:
	return result >= (6 if is_novice(board) else 4) if (true in values and false in values) else null

# Параметры артефактов: сколько клеток, в какую сторону, какое число назначить
static func _pick_param(board: Node, who: int, aid: String, values: Array) -> Variant:
	var me = board.players[who]
	var opp = board.players[1 - who]
	var best: Variant = null
	var best_s: float = -INF
	var scored: Array = [] # [оценка, значение] — для «Новичка»
	# из логова в свой ход: если есть варианты, выводящие наружу, выбираем только среди них
	if aid in ["sword_of_honor", "portal_scroll"] and _must_escape(board, who):
		var out: Array = values.filter(func(v): return typeof(v) == TYPE_INT and _escapes(board, who, v))
		if not out.is_empty():
			values = out
	for v in values:
		if typeof(v) != TYPE_INT:
			continue
		var s: float
		match aid:
			"diamond_arrow": # назад: чем дальше, тем лучше, особенно если он встанет на опасную клетку
				s = float(v) - landing_score(board, 1 - who, maxi(opp.step - v, 0))
			"sword_of_honor", "portal_scroll":
				s = float(v) + landing_score(board, who, me.step + v)
			"lords_mark":
				s = -float(v) - landing_score(board, 1 - who, opp.step + v)
			"fortune_mantle":
				var eff: int = maxi(v + me.dice_modifier, 0)
				s = float(eff) + landing_score(board, who, me.step + eff)
			_:
				return null
		scored.append([s, v])
		if s > best_s:
			best_s = s
			best = v
	# новичок в 40% случаев берёт 2-й или 3-й по силе вариант, но не шагает в логово без защиты
	if is_novice(board) and scored.size() > 1 and board.rng_choices.chance(0.4):
		scored.sort_custom(func(a, b): return a[0] > b[0])
		var alt: Array = scored.slice(1, 3).filter(func(e): return not _leads_into_lair(board, who, aid, e[1]))
		if not alt.is_empty():
			return board.rng_choices.pick(alt)[1]
	return best

# Ведёт ли собственное передвижение в логово чудища без Щита/Шлема (чужие передвижения не в счёт)
static func _leads_into_lair(board: Node, who: int, aid: String, v: int) -> bool:
	if aid not in ["sword_of_honor", "portal_scroll", "fortune_mantle"]:
		return false
	var me = board.players[who]
	if me.shield_active or "hero_shield" in me.artifacts or "void_lasso" in me.artifacts:
		return false
	var delta: int = maxi(v + me.dice_modifier, 0) if aid == "fortune_mantle" else v
	return not GameData.monster_at(clampi(me.step + delta, 0, GameData.FINISH_STEP)).is_empty()

# Насколько клетка dest выгодна игроку idx (отрицательно — опасна): логова, чужие ловушки, пропуски, телепорты
static func landing_score(board: Node, idx: int, dest: int) -> float:
	var p = board.players[idx]
	dest = clampi(dest, 0, GameData.FINISH_STEP)
	if dest >= GameData.FINISH_STEP:
		return 100.0
	var s: float = 0.0
	if not GameData.monster_at(dest).is_empty():
		var armored: bool = "hero_shield" in p.artifacts or "void_lasso" in p.artifacts or p.shield_active
		s -= 2.0 if armored else 6.0
	for t in board.traps:
		if t["cell"] == dest and t["owner"] != idx:
			s -= 5.0
	var fx: Dictionary = cell_effects(p.side, dest)
	if fx.has("skip"):
		s -= 2.0 * float(fx["skip"])
	if fx.has("teleport"):
		s += clampf(float(int(fx["teleport"]) - dest) * 0.5, -6.0, 6.0)
	if fx.has("push_enemy"):
		s += 3.0
	if fx.has("artifact"):
		s += 3.0
	return s

static func cell_effects(side: String, idx: int) -> Dictionary:
	if idx >= GameData.SHARED_START:
		return GameData.SHARED_CELLS.get(idx, {})
	return (GameData.LEFT_CELLS if side == "left" else GameData.RIGHT_CELLS).get(idx, {})

# --- ТАКТИЧЕСКИЙ ВЫБОР КЛЕТОК ---
# Ловушки (Скелеты Скайрона, Ловушка Джокера): свободные клетки на 1–6 шагов впереди соперника,
# ближе к середине его вероятного хода (с учётом модификатора кубика) и перед входом в логово чудища.
static func pick_trap_cell(board: Node, who: int, valid: Array) -> Variant:
	var opp = board.players[1 - who]
	var os: int = opp.step
	var center: float = float(os) + 3.5 + float(opp.dice_modifier)
	if is_novice(board): # просто любая свободная клетка на 1–12 шагов впереди
		var ahead: Array = valid.filter(func(o): return typeof(o["value"]) == TYPE_INT and o["value"] > os and o["value"] <= os + 12)
		if not ahead.is_empty():
			return board.rng_choices.pick(ahead)["value"]
	var best: Variant = null
	var best_s: float = -INF
	for o in valid:
		var c: Variant = o["value"]
		if typeof(c) != TYPE_INT:
			continue
		var s: float
		if c > os and c <= os + 6:
			s = 20.0 - absf(float(c) - center)
		elif c > os:
			s = 10.0 - float(c - os) * 0.5 # дальше зоны 1–6: чем ближе к сопернику, тем лучше
		else:
			s = -float(os - c) # позади соперника ловушка бесполезна
		for mid in GameData.MONSTERS.keys():
			var lair_min: int = int(GameData.MONSTERS[mid]["min"])
			if c >= lair_min - 4 and c < lair_min:
				s += 1.5
		if s > best_s:
			best_s = s
			best = c
	return best

# --- ПОБЕГ ИЗ ЛОГОВА ---
# Артефакты, двигающие своего героя, и доступные им сдвиги (Метка владыки двигает только соперника)
const SELF_MOVES: Dictionary = {
	"sword_of_honor": [1, 2, 3, 4, 5], "portal_scroll": [-3, -2, -1, 1, 2, 3], "poison_arrow": [3],
}

# Бот после движения стоит в логове или на плохой клетке: в конце хода нападёт чудище или сработает клетка
static func _must_escape(board: Node, idx: int) -> bool:
	return idx == board.current_turn and board.turn_phase == board.TurnPhase.POST_MOVE \
		and (_lair_waits(board, idx) or (board._cell_pending and _late_score(board, idx) < 0.0))

static func _lair_waits(board: Node, idx: int) -> bool:
	return board._monster_pending and not GameData.monster_at(board.players[idx].step).is_empty()

# Что принесёт в конце хода клетка, на которой стоит герой (артефакт с кубка уже выдан; поединок — ни плюс ни минус)
static func _late_score(board: Node, idx: int) -> float:
	var p = board.players[idx]
	var s: float = landing_score(board, idx, p.step)
	return s - 3.0 if cell_effects(p.side, p.step).has("artifact") else s

# Выводит ли сдвиг на delta из логова (и не в чужую ловушку)
static func _escapes(board: Node, idx: int, delta: int) -> bool:
	var p = board.players[idx]
	var dest: int = board._resolve_destination(idx, p.step + delta)["step"]
	if dest >= GameData.FINISH_STEP:
		return true
	if dest == p.step or not GameData.monster_at(dest).is_empty():
		return false
	if board.traps.any(func(t): return t["cell"] == dest and t["owner"] != idx):
		return false
	return _lair_waits(board, idx) or landing_score(board, idx, dest) > _late_score(board, idx)

# --- ДЕЙСТВИЯ В СВОЙ ХОД ---
# Применять ли силу героя сейчас. Чарли держит пса, пока соперник не окажется позади него на общем треке.
static func should_use_hero(board: Node, idx: int) -> bool:
	if not board._hero_power_block_reason(idx).is_empty():
		return false
	var p = board.players[idx]
	if p.hero_id == "charlie":
		return p.step >= GameData.SHARED_START and board.players[1 - idx].step < p.step
	return true

# Есть ли смысл играть артефакт сейчас (остальные бот играет, как только они доступны)
static func _worth_playing(board: Node, idx: int, aid: String) -> bool:
	var me = board.players[idx]
	var opp = board.players[1 - idx]
	match aid:
		"voodoo_doll": # запрет бьёт только по тому, у кого есть что играть
			return not opp.artifacts.is_empty()
		"clan_harpoon": # обмен выгоден тому, кто сзади, и только если новая клетка не хуже прежней
			return opp.step > me.step and landing_score(board, idx, opp.step) >= landing_score(board, 1 - idx, me.step) - 1.0 \
				and landing_score(board, idx, opp.step) > -5.0
	return true

# Артефакты «в свой ход» в порядке полезности. Карты с реакцией (Щит, Корона) бот держит на чужой ход.
static func artifacts_to_play(board: Node, idx: int) -> Array:
	var p = board.players[idx]
	var out: Array = []
	for aid in p.artifacts:
		if not board._artifact_block_reason(idx, aid).is_empty():
			continue
		if "react" in GameData.ARTIFACTS[aid]["use"]:
			continue
		if not _worth_playing(board, idx, aid):
			continue
		out.append(aid)
	out.sort_custom(func(a, b): return ARTIFACT_PRIORITY.find(a) < ARTIFACT_PRIORITY.find(b))
	var escaping: bool = _must_escape(board, idx)
	if escaping and is_novice(board) and not board.rng_choices.chance(0.65):
		escaping = false # новичок не всегда уходит из логова: передвижения себя в этот раз не играет
		out = out.filter(func(a): return not SELF_MOVES.has(a))
	elif not escaping and idx == board.current_turn and board._cell_pending and _late_score(board, idx) > 0.0:
		out = out.filter(func(a): return not SELF_MOVES.has(a)) # клетка полезная: ждём её эффекта, сами не уходим
	if escaping:
		for aid in out:
			if SELF_MOVES.get(aid, []).any(func(d): return _escapes(board, idx, d)):
				# сначала побег; прочие передвижения себя придерживаем, чтобы не вернуться в логово
				var rest: Array = out.filter(func(a): return not SELF_MOVES.has(a))
				out = [aid] + rest
				break
	return out.slice(0, 1) if is_novice(board) else out
