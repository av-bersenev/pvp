class_name BotAI
extends RefCounted
# Искусственный интеллект: решения бота в режиме «Против ИИ» и «умных» ботов автотеста (tests/autorun.gd).
# Класс без состояния: board — сцена партии (game_board.gd), who — индекс игрока-бота.
# Случайность берёт только из board.rng_choices, чтобы партия повторялась по номеру.
# Игровые правила не меняет: бот только выбирает среди вариантов, которые игра ему предлагает.
# Что бот думает о конкретном артефакте или герое — в их файлах (scripts/content/): поля и функции bot_*.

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
			return _pick_on_roll(board, who, values, int(about["raw"]), int(about["bonus"]))
		"own_skip": # «Сломанный щит»: ход дороже, чем щит про запас. Новичок иногда о нём забывает
			return "__pass__" if is_novice(board) and board.rng_choices.chance(0.4) else TurnRules.SHIELD
		"reroll":
			return Heroes.of("fatih").bot_reroll(board, int(about["result"])) if (true in values and false in values) else null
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
		return _top_half(values, func(h): return Heroes.of(h).bot_value, board.rng_choices)
	var best: Variant = null
	var best_s: float = -INF
	for hid in values:
		var s: float = Heroes.of(hid).bot_value
		if s > best_s:
			best_s = s
			best = hid
	return best

static func pick_artifact(board: Node, who: int, values: Array) -> Variant:
	if values.all(GameData.is_mini):
		return pick_mini(board, who, values)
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

# Мини-артефакты близки по силе: бот берёт то один, то другой, а уже лежащий в руке — реже
static func pick_mini(board: Node, who: int, values: Array) -> Variant:
	var held: Array = board.players[who].artifacts
	var fresh: Array = values.filter(func(aid): return not (aid in held))
	return board.rng_choices.pick(fresh if not fresh.is_empty() else values)

static func _artifact_score(aid: String, hero_id: String) -> float:
	return Artifacts.of(aid).bot_value + float(Heroes.of(hero_id).bot_likes.get(aid, 0.0))

# --- РЕАКЦИИ И ОКНА ВО ВРЕМЯ ХОДА ---
static func _pick_reaction(values: Array, board: Node = null, about: Dictionary = {}, who: int = -1) -> Variant:
	if is_novice(board) and "__pass__" in values and board.rng_choices.chance(0.45):
		return "__pass__" # новичок часто даёт сопернику реализовать ход
	if about.has("against") and "__pass__" in values and not Artifacts.of(about["against"]).bot_negate(board, who):
		return "__pass__" # мелкий артефакт: Жезл и Щит пригодятся против крупного
	if about.has("roll"): # бросок соперника уже виден: часть карт бережём на удачный
		var worth: float = roll_value(board, 1 - who, int(about["roll"]))
		var kept: Array = values.filter(func(v): return not GameData.ARTIFACTS.has(v) or Artifacts.of(v).bot_answers_roll(worth))
		if kept.size() < values.size() and kept == ["__pass__"]:
			return "__pass__"
		values = kept
	var best: Variant = null
	for v in values:
		if v is String and GameData.ARTIFACTS.has(v) and Artifacts.of(v).bot_reaction > (Artifacts.of(best).bot_reaction if best != null else 0):
			best = v
	if best != null:
		return best
	for v in values:
		if not (v is String and v in ["__pass__", "__keep__"]):
			return v
	return null

# Остановка после своего броска: идти или сыграть артефакт. Сначала мини-артефакты (их не жалко), дальше порядок
# как в GameData: Книга раньше Дракона
static func _pick_on_roll(board: Node, who: int, values: Array, raw: int, bonus: int) -> Variant:
	var roll := TurnRoll.new()
	roll.raw = raw
	roll.bonus = bonus
	for aid in GameData.mini_ids() + GameData.ARTIFACTS.keys():
		for v in values:
			if v is String and DiceRules.artifact_of(v) == aid:
				roll.pick = DiceRules.variant_of(v)
				if Artifacts.of(aid).bot_on_roll(board, who, roll):
					return v
	return DiceRules.GO

# Чего стоит ход на dice клеток: сами шаги и клетка, на которой герой встанет
static func roll_value(board: Node, idx: int, dice: int) -> float:
	return float(dice) + landing_score(board, idx, int(board.players[idx].step) + dice)

# Параметры артефактов: сколько клеток, в какую сторону, какое число назначить
static func _pick_param(board: Node, who: int, aid: String, values: Array) -> Variant:
	var def: ArtifactDef = Artifacts.of(aid)
	var best: Variant = null
	var best_s: float = -INF
	var scored: Array = [] # [оценка, значение] — для «Новичка»
	# из логова в свой ход: если есть варианты, выводящие наружу, выбираем только среди них
	if not def.self_moves.is_empty() and _must_escape(board, who):
		var out: Array = values.filter(func(v): return typeof(v) == TYPE_INT and _escapes(board, who, v))
		if not out.is_empty():
			values = out
	for v in values:
		if typeof(v) != TYPE_INT:
			continue
		var s: Variant = def.bot_param(board, who, v)
		if s == null:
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
	var me = board.players[who]
	var delta: Variant = Artifacts.of(aid).bot_own_step(me, v)
	if delta == null:
		return false
	if me.shield_active or "hero_shield" in me.artifacts or "void_lasso" in me.artifacts:
		return false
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
	if fx.has("mini"):
		s += MINI_WORTH
	return s

const MINI_WORTH: float = 1.5 # клетка с мини-артефактом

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
# Бот после движения стоит в логове или на плохой клетке: в конце хода нападёт чудище или сработает клетка
static func _must_escape(board: Node, idx: int) -> bool:
	return idx == board.current_turn and board.turn_phase == board.TurnPhase.POST_MOVE \
		and (_lair_waits(board, idx) or (board._cell_pending and _late_score(board, idx) < 0.0))

static func _lair_waits(board: Node, idx: int) -> bool:
	return board._monster_pending and not GameData.monster_at(board.players[idx].step).is_empty()

# Что принесёт в конце хода клетка, на которой стоит герой (награда уже выдана; поединок — ни плюс ни минус)
static func _late_score(board: Node, idx: int) -> float:
	var p = board.players[idx]
	var s: float = landing_score(board, idx, p.step)
	var fx: Dictionary = cell_effects(p.side, p.step)
	return s - (3.0 if fx.has("artifact") else 0.0) - (MINI_WORTH if fx.has("mini") else 0.0)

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
# Применять ли силу героя сейчас
static func should_use_hero(board: Node, idx: int) -> bool:
	return board._hero_power_block_reason(idx).is_empty() and Heroes.of(board.players[idx].hero_id).bot_should_use(board, idx)

static func _moves_self(aid: String) -> bool:
	return not Artifacts.of(aid).self_moves.is_empty()

# Артефакты «в свой ход» в порядке полезности. Карты с реакцией (Щит, Корона) бот держит на чужой ход.
static func artifacts_to_play(board: Node, idx: int) -> Array:
	var p = board.players[idx]
	var out: Array = []
	for aid in p.artifacts:
		if not board._artifact_block_reason(idx, aid).is_empty():
			continue
		if "react" in GameData.ARTIFACTS[aid]["use"]:
			continue
		if not Artifacts.of(aid).bot_worth(board, idx):
			continue
		out.append(aid)
	out.sort_custom(func(a, b): return Artifacts.of(a).bot_value > Artifacts.of(b).bot_value)
	var escaping: bool = _must_escape(board, idx)
	if escaping and is_novice(board) and not board.rng_choices.chance(0.65):
		escaping = false # новичок не всегда уходит из логова: передвижения себя в этот раз не играет
		out = out.filter(func(a): return not _moves_self(a))
	elif not escaping and idx == board.current_turn and board._cell_pending and _late_score(board, idx) > 0.0:
		out = out.filter(func(a): return not _moves_self(a)) # клетка полезная: ждём её эффекта, сами не уходим
	if escaping:
		for aid in out:
			if Artifacts.of(aid).self_moves.any(func(d): return _escapes(board, idx, d)):
				# сначала побег; прочие передвижения себя придерживаем, чтобы не вернуться в логово
				var rest: Array = out.filter(func(a): return not _moves_self(a))
				out = [aid] + rest
				break
	return out.slice(0, 1) if is_novice(board) else out
