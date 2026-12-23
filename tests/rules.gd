extends SceneTree
# Правила без сцены: ни карты, ни окон, только состояние партии и функции scripts/core/rules/ и scripts/content/.
# Каждый артефакт, каждая сила, чудища и клетки на расставленной позиции, потом целые случайные партии подряд.
# Запуск: $GODOT --headless --path . --script res://tests/rules.gd [-- --games=300 --seed=1]
# Код выхода 0 — всё прошло. Экран, камеру, таймеры и порядок показа проверяет tests/scenarios.gd.

const Game = preload("res://tests/core/core_game.gd")

var passed: int = 0
var failed: int = 0
var g: Game # позиция текущей проверки
var covered: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL — %s" % what)

# Новая позиция: ходит игрок 0
func _at(step0: int, step1: int, hero0: String = "false_richard", hero1: String = "charlie") -> void:
	g = Game.new()
	g.place(hero0, step0, hero1, step1)

# Игрок 0 играет aid, на вопросы отвечают answers
func _use(aid: String, answers: Array = [], reactive: bool = false, player: int = 0) -> bool:
	covered[aid] = true
	g.give(player, aid)
	g.view.answers = answers
	var done: bool = await ArtifactRules.use(g.ctx, player, aid, reactive)
	_check(g.view.unknown.is_empty() and g.view.answers.is_empty(), "%s: ответы подошли (%s, лишние %s)" % [aid, g.view.unknown, g.view.answers])
	return done

func _run() -> void:
	TranslationServer.set_locale("ru")
	var games: int = 300
	var first: int = 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--games="):
			games = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--seed="):
			first = arg.get_slice("=", 1).to_int()
	await _moves()
	await _modifiers_and_rolls()
	await _punishments()
	await _defense()
	await _heroes()
	await _cells_and_turn()
	for aid in GameData.ARTIFACTS:
		_check(covered.has(aid), "артефакт проверен без сцены: " + aid)
	for hid in GameData.HEROES:
		_check(covered.has(hid), "сила героя проверена без сцены: " + hid)
	await _games(first, games)
	print(">>> ПРАВИЛА БЕЗ СЦЕНЫ: пройдено %d, провалено %d" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _moves() -> void:
	_at(40, 58)
	await _use("diamond_arrow", [3])
	_check(g.p1.step == 55 and g.p0.artifacts.is_empty() and "move diamond_arrow" in g.view.shown, "Алмазная стрела: −3 клетки, карта ушла")
	_at(40, 58)
	_check(not await _use("diamond_arrow", ["__cancel__"]) and g.p1.step == 58 and g.p0.artifacts == ["diamond_arrow"], "Стрела: отмена ничего не тратит")
	_at(54, 80)
	await _use("sword_of_honor", [5])
	_check(g.p0.step == 59, "Меч чести: +5 клеток")
	_at(54, 58)
	await _use("lords_mark", [-3])
	_check(g.p1.step == 55, "Метка владыки: соперник −3")
	_at(58, 80)
	await _use("portal_scroll", [-2])
	_check(g.p0.step == 56, "Свиток портала: −2 своему герою")
	_at(54, 70)
	await _use("poison_arrow", [3])
	_check(g.p0.step == 57 and g.p1.skip_turns == 1, "Отравленная стрела: +3 себе и пропуск сопернику")
	_at(56, 59)
	await _use("clan_harpoon", [1])
	_check(g.p0.step == 59 and g.p1.step == 56, "Гарпун: герои поменялись местами")
	_at(50, 59)
	_check(not await _use("clan_harpoon") and "clan_harpoon" in g.p0.artifacts, "Гарпун: дальше 4 клеток не играется")

func _modifiers_and_rolls() -> void:
	_at(40, 58)
	await _use("pathfinder_boots")
	await _use("sorcery_curse")
	_check(g.p0.dice_modifier == 1 and g.p1.dice_modifier == -1, "Сапоги +1 себе, Чары −1 сопернику")
	_check(DiceRules.total(g.p1, 1) == 0 and DiceRules.total(g.p0, 6) == 7, "итог броска: не меньше нуля")
	_at(54, 80)
	await _use("fortune_mantle", [4])
	_check(g.p0.fixed_roll == 4, "Мантия: число назначено")
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 4 and g.p0.fixed_roll == 0, "Мантия: бросок равен назначенному")
	_at(54, 80)
	covered["spellbook"] = true
	g.give(0, "spellbook")
	g.dice.rolls = [1, 2, 5]
	g.view.answers = [true, true]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 5 and g.p0.artifacts.is_empty(), "Книга: два переброса, потом карта уходит")
	_at(54, 80)
	covered["double_dragon"] = true
	g.give(0, "double_dragon")
	g.dice.rolls = [3]
	g.view.answers = [true]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 6, "Двойной дракон: 3 → 6")
	_at(54, 80)
	g.give(0, "double_dragon")
	g.dice.rolls = [3]
	g.view.answers = [false]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 3 and "double_dragon" in g.p0.artifacts, "Дракон: отказ оставляет карту")

func _punishments() -> void:
	_at(58, 59)
	await _use("dream_scepter")
	_check(g.p1.skip_turns == 3, "Скипетр: 3 пропуска вплотную")
	_at(56, 59)
	_check(not await _use("dream_scepter"), "Скипетр: дальше 1 клетки нельзя")
	_at(56, 80)
	await _use("crown_of_power")
	_check(g.p1.skip_turns == 2, "Корона: 2 пропуска")
	_at(56, 80)
	g.state.current_turn = 1
	await _use("silence_sphere", [], true)
	_check(g.state.turn_cancelled, "Сфера: ход соперника отменён")
	_at(56, 70)
	await _use("joker_trap", [72, 73])
	_check(g.state.traps.size() == 2 and MoveRules.has_trap_at(g.state, 72), "Ловушка Джокера: две на карте")
	await MoveRules.move_player_to(g.ctx, 1, 72)
	_check(g.p1.step == 72 and g.p1.skip_turns == 2 and g.state.traps.size() == 1, "Ловушка Джокера: сработала и исчезла")
	_at(56, 70)
	await _use("voodoo_doll")
	g.give(1, "crown_of_power")
	g.state.current_turn = 1
	_check(g.p1.voodoo and not ArtifactRules.block_reason(g.state, 1, "crown_of_power").is_empty(), "Кукла: в свой ход артефакты под запретом")
	_at(56, 65)
	await _use("chief_talisman")
	_check(g.p1.skip_turns == GameData.MONSTERS["ash_born"]["skip"], "Талисман: чудище рядом бьёт соперника")

func _defense() -> void:
	# заранее включённый Щит отражает любой направленный артефакт
	for aid in ["diamond_arrow", "lords_mark", "poison_arrow", "sorcery_curse", "crown_of_power", "voodoo_doll", "dream_scepter", "clan_harpoon"]:
		_at(58, 59)
		g.p1.shield_active = true
		await _use(aid, {"diamond_arrow": [2], "lords_mark": [2], "poison_arrow": [3], "clan_harpoon": [1]}.get(aid, []))
		_check(g.p1.step == 59 and g.p1.skip_turns == 0 and g.p1.dice_modifier == 0 and not g.p1.voodoo and not g.p1.shield_active, "Щит отражает: " + aid)
		_check(g.view.shown == ["try %s by hero_shield" % aid, "shield"], "сначала артефакт, потом щит: %s %s" % [aid, g.view.shown])
	_at(58, 80)
	await _use("hero_shield")
	_check(g.p0.shield_active and not await _use("hero_shield"), "Щит: включается заранее, второй раз нельзя")
	covered["black_king_rod"] = true
	_at(58, 80)
	g.give(1, "black_king_rod")
	await _use("sword_of_honor", [5, "black_king_rod"])
	_check(g.p0.step == 58 and g.p0.artifacts.is_empty() and g.p1.artifacts.is_empty(), "Жезл: меч отменён, обе карты потрачены")
	covered["void_lasso"] = true
	_at(45, 80)
	g.give(0, "void_lasso")
	g.view.answers = ["void_lasso"]
	await MonsterRules.attack(g.ctx, 0, "spider")
	_check(g.p0.skip_turns == 0 and g.p1.skip_turns == GameData.HELM_SKIP, "Шлем: удар достался сопернику")
	_at(45, 80)
	await MonsterRules.attack(g.ctx, 0, "spider")
	_check(g.p0.skip_turns == GameData.MONSTERS["spider"]["skip"], "чудище без защиты: пропуски")

func _power(hero0: String, step0: int, step1: int, answers: Array = [], rolls: Array = []) -> void:
	covered[hero0] = true
	_at(step0, step1, hero0, "charlie" if hero0 != "charlie" else "jane")
	g.view.answers = answers
	g.dice.rolls = rolls
	await HeroRules.activate(g.ctx, 0)

func _heroes() -> void:
	await _power("charlie", 56, 54)
	_check(g.p0.guard_active and MoveRules.resolve_destination(g.state, 1, 60)["step"] == 55, "Чарли: мимо пса не пройти")
	await _power("jane", 56, 58)
	await MoveRules.move_player_to(g.ctx, 1, 72)
	_check(g.p0.step == 71 and not g.p0.shadow_active, "Джейн: встала позади соперника")
	await _power("chuck", 56, 58)
	_check(g.p1.step == 59, "Чак: оттолкнул на 3 клетки от себя")
	await _power("skairon", 56, 58, [72, 73])
	await MoveRules.move_player_to(g.ctx, 1, 73)
	_check(g.p1.step == 71 and g.state.traps.size() == 1, "Скайрон: скелет отбросил на 2 клетки")
	await _power("skairon", 56, 58, [72, "__cancel__"])
	_check(g.p0.hero_uses == 1 and g.state.traps.is_empty(), "Скайрон: отмена на выборе клетки заряд не тратит")
	await _power("false_richard", 54, 58, [], [5, 2])
	_check(g.p0.step == 57 and g.p1.step == 55, "Лжеричард: победитель +3, проигравший −3")
	covered["fatih"] = true
	_at(54, 80, "charlie", "fatih")
	g.dice.rolls = [6, 2]
	g.view.answers = [true, false]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 2 and g.p1.hero_uses == 1, "Фатих: 6 переброшено на 2, заряд потрачен")
	_check(not HeroRules.power_block_reason(g.state, 1).is_empty(), "Фатих: из меню не применяется")
	# Щит против силы
	_at(56, 58, "chuck", "charlie")
	g.p1.shield_active = true
	await HeroRules.activate(g.ctx, 0)
	_check(g.p1.step == 58 and g.p0.hero_uses == 0, "Щит отражает силу, заряд всё равно потрачен")

func _cells_and_turn() -> void:
	# портал: проход даёт артефакт и сдвиг на клетку
	_at(31, 50)
	g.view.answers = ["pathfinder_boots"]
	await MoveRules.move_player_to(g.ctx, 0, 34)
	_check(g.p0.step == 35 and g.p0.artifacts == ["pathfinder_boots"], "портал: клетка 35 и подземный артефакт")
	# эффект клетки ждёт конца хода
	_at(38, 80)
	g.dice.rolls = [1]
	_check(await TurnRules.play(g.ctx, 0, false) == TurnRules.Outcome.MOVED and g.state.cell_pending and g.p0.skip_turns == 0, "клетка 39: пропуск ждёт конца хода")
	await TurnRules.finish(g.ctx)
	_check(g.p0.skip_turns == 1 and g.state.current_turn == 1, "конец хода: пропуск сработал, ход у соперника")
	# чудище ждёт конца хода
	_at(43, 80)
	g.dice.rolls = [2]
	await TurnRules.play(g.ctx, 0, false)
	_check(g.state.monster_pending and g.p0.skip_turns == 0, "логово: удар ждёт конца хода")
	await TurnRules.finish(g.ctx)
	_check(g.p0.skip_turns == 2, "логово: удар в конце хода")
	# пропуск
	_at(56, 80)
	g.p0.skip_turns = 1
	_check(await TurnRules.play(g.ctx, 0, false) == TurnRules.Outcome.SKIPPED and g.p0.skip_turns == 0 and g.p0.step == 56, "пропуск хода: герой стоит")
	# отбрасывание и финиш
	_at(52, 70)
	g.dice.rolls = [1]
	await TurnRules.play(g.ctx, 0, false)
	await TurnRules.finish(g.ctx)
	_check(g.p1.step == 66 and g.p1.skip_turns == 2, "катапульта 53: соперник −4, прямо в логово")
	_at(88, 70)
	g.dice.rolls = [5]
	_check(await TurnRules.play(g.ctx, 0, false) == TurnRules.Outcome.GAME_OVER and g.p0.step == GameData.FINISH_STEP and g.view.winner == 0, "финиш: победа, дальше последней клетки не уйти")

func _games(first: int, count: int) -> void:
	var turns: int = 0
	var played: Dictionary = {}
	for no in range(first, first + count):
		g = Game.new(no)
		var problems: Array = await g.play_random()
		_check(problems.is_empty(), "партия №%d: %s" % [no, problems])
		turns += g.state.turn_count
		played.merge(g.ctx.play_stats)
		if no < first + 20: # та же партия ещё раз: всё решает номер
			var again := Game.new(no)
			await again.play_random()
			_check(GameState.hash_of(again.state.to_dict()) == GameState.hash_of(g.state.to_dict()), "партия №%d повторяется" % no)
	if count >= 100:
		for aid in GameData.ARTIFACTS:
			_check(played.has("artifact:" + aid), "сыгран в случайных партиях: " + aid)
		for hid in GameData.HEROES:
			_check(played.has("hero:" + hid), "применена сила в случайных партиях: " + hid)
	print(">>> ПАРТИИ БЕЗ СЦЕНЫ: %d, в среднем ходов %.1f" % [count, float(turns) / maxi(count, 1)])
