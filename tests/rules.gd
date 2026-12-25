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
	await _kit()
	await _mini()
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
	covered["pathfinder_boots"] = true
	g.view.answers = ["pathfinder_boots"]
	g.give(1, "black_king_rod")
	await ArtifactRules.grant_choice(g.ctx, 0, "тест", false, true)
	_check(g.p0.artifacts.is_empty() and g.p0.dice_modifier == 1 and "relic pathfinder_boots" in g.view.shown and "black_king_rod" in g.p1.artifacts,
		"Сапоги: включаются сразу, в руку не попадают, соперник ответить не может")
	g.p1.artifacts.clear()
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
	g.view.answers = ["spellbook", "spellbook"]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 5 and g.p0.artifacts.is_empty(), "Книга: два переброса, потом карта уходит")
	_at(54, 80)
	covered["double_dragon"] = true
	g.give(0, "double_dragon")
	g.dice.rolls = [3]
	g.view.answers = ["double_dragon"]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 6, "Двойной дракон: 3 → 6")
	_at(54, 80)
	g.give(0, "double_dragon")
	g.dice.rolls = [3]
	g.view.answers = [DiceRules.GO]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 3 and "double_dragon" in g.p0.artifacts, "Дракон: отказ оставляет карту")
	# Дракон удвоил — Книга на этот бросок уже не предлагается, остановки больше нет
	_at(54, 80)
	g.give(0, "double_dragon")
	g.give(0, "spellbook")
	g.dice.rolls = [3]
	g.view.answers = ["double_dragon"]
	g.view.asked.clear()
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 6 and g.view.asked == ["own_roll"] and g.p0.artifacts == ["spellbook"], "после удвоения Книга не предлагается (%s)" % [g.view.asked])
	# играть нечего — вопроса нет
	_at(54, 80)
	g.dice.rolls = [3]
	g.view.asked.clear()
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 3 and g.view.asked.is_empty(), "без артефактов на бросок герой идёт сразу")

func _punishments() -> void:
	_at(58, 59)
	await _use("dream_scepter")
	_check(g.p1.skip_turns == 3, "Скипетр: 3 пропуска вплотную")
	_at(56, 59)
	_check(not await _use("dream_scepter"), "Скипетр: дальше 1 клетки нельзя")
	_at(56, 80)
	await _use("crown_of_power")
	_check(g.p1.skip_turns == 2, "Корона: 2 пропуска")
	# в ответ на бросок: герой стоит, этот ход — первый из двух
	_at(56, 80)
	g.state.current_turn = 1
	g.give(0, "crown_of_power")
	g.dice.rolls = [3, 2]
	g.view.answers = ["crown_of_power"]
	_check(await TurnRules.play(g.ctx, 1, false) == TurnRules.Outcome.CANCELLED and g.p1.step == 80 and g.p1.skip_turns == 1, "Корона в ответ: герой стоит, впереди ещё один пропуск")
	await TurnRules.finish(g.ctx)
	_check(g.state.current_turn == 0 and not g.state.turn_cancelled and not g.state.turn_lost, "Корона в ответ: ход у владельца Короны")
	g.state.current_turn = 1
	_check(await TurnRules.play(g.ctx, 1, false) == TurnRules.Outcome.SKIPPED and g.p1.skip_turns == 0, "Корона в ответ: второй пропуск — следующий ход")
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

# «Огненный шар» и «Подкова»: есть у каждого, один раз, до портала
func _kit() -> void:
	_at(10, 15)
	for i in 2:
		ArtifactRules.give_kit(g.state, i)
		ArtifactRules.give_kit(g.state, i) # второй раз ничего не даёт
	_check(g.p0.artifacts == ["fireball", "horseshoe"] and g.p1.artifacts == ["fireball", "horseshoe"], "оба артефакта у обоих игроков (%s)" % [g.p0.artifacts])
	covered["fireball"] = true
	_check(await ArtifactRules.use(g.ctx, 0, "fireball") and g.p1.step == 13 and g.p0.artifacts == ["horseshoe"] and "move fireball" in g.view.shown, "Огненный шар: соперник −2, шар потрачен (кл. %d)" % g.p1.step)
	_check(ArtifactRules.block_reason(g.state, 1, "fireball") != "", "в чужой ход шар не бросить")
	covered["horseshoe"] = true
	_check(not ArtifactRules.block_reason(g.state, 0, "horseshoe").is_empty(), "Подкова: из меню нельзя, только после броска")
	g.dice.rolls = [6]
	g.view.answers = ["horseshoe"]
	g.view.asked.clear()
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 8 and g.p0.artifacts.is_empty() and g.view.asked == ["own_roll"], "Подкова: 6 + 2 = 8")
	g.dice.rolls = [6]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 6, "Подкова: следующий бросок без прибавки")
	# порядок с Драконом и Книгой на итог не влияет
	for order in [["horseshoe", "double_dragon"], ["double_dragon", "horseshoe"]]:
		_at(10, 15)
		g.give(0, "horseshoe")
		g.give(0, "double_dragon")
		g.dice.rolls = [3]
		g.view.answers = order
		_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 8, "Дракон и Подкова: 3 × 2 + 2 = 8 (%s)" % [order])
	_at(10, 15)
	g.give(0, "horseshoe")
	g.give(0, "spellbook")
	g.dice.rolls = [1, 4]
	g.view.answers = ["horseshoe", "spellbook", DiceRules.GO]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 6, "Подкова, потом Книга: 4 + 2 = 6")
	# защита: Шар отражают Щит и Жезл, Подкову — только Жезл
	for guard in [["fireball", "hero_shield"], ["fireball", "black_king_rod"], ["horseshoe", "black_king_rod"]]:
		_at(10, 15)
		g.give(0, guard[0])
		g.give(1, guard[1])
		g.dice.rolls = [3]
		if guard[0] == "fireball":
			g.view.answers = [guard[1]]
			await ArtifactRules.use(g.ctx, 0, "fireball")
			_check(g.p1.step == 15 and g.p0.artifacts.is_empty() and g.p1.artifacts.is_empty(), "%s против Огненного шара" % guard[1])
		else:
			g.view.answers = ["horseshoe", guard[1]]
			_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 3 and g.p0.artifacts.is_empty(), "Жезл против Подковы: прибавки нет, подкова потрачена")
	_at(10, 0)
	g.give(0, "fireball")
	_check(not ArtifactRules.block_reason(g.state, 0, "fireball").is_empty(), "соперник на старте: шар не бросить")
	_at(10, 15)
	g.give(0, "fireball")
	g.give(0, "horseshoe")
	g.p0.voodoo = true
	g.dice.rolls = [3]
	g.view.asked.clear()
	_check(not ArtifactRules.block_reason(g.state, 0, "fireball").is_empty() and await DiceRules.roll_dice_for(g.ctx, 0, true) == 3 and g.view.asked.is_empty(), "Кукла Вуду запрещает и Шар, и Подкову")
	# портал: оба пропадают и назад не возвращаются
	_at(31, 20)
	for i in 2:
		ArtifactRules.give_kit(g.state, i)
	g.view.answers = ["sorcery_curse"]
	await MoveRules.move_player_to(g.ctx, 0, 33)
	_check(g.p0.artifacts == ["sorcery_curse"] and g.p1.artifacts.size() == 2, "за порталом Шар и Подкова пропали только у прошедшего (%s)" % [g.p0.artifacts])
	g.p0.step = 31
	ArtifactRules.give_kit(g.state, 0)
	_check(g.p0.artifacts == ["sorcery_curse"], "отброшенному назад в Гору не возвращаются")
	_at(33, 36) # в Подземелье мимо портала: обмен местами
	for i in 2:
		ArtifactRules.give_kit(g.state, i)
	await MoveRules.swap_places(g.ctx, 0)
	_check(g.p0.step == 36 and not ("horseshoe" in g.p0.artifacts), "в Подземелье мимо портала: тоже пропали (%s)" % [g.p0.artifacts])

# Мини-артефакты: клетки с мешком, пять предметов, защита от них
func _mini() -> void:
	# клетки 11 и 17 слева, 9 и 15 справа: выбор сразу, из пяти, не из пула, одинаковые можно
	for spec in [[0, 11], [0, 17], [1, 9], [1, 15]]:
		_at(5, 5)
		g.state.current_turn = spec[0]
		var hero: PlayerState = g.state.players[spec[0]]
		for n in 2:
			hero.step = spec[1] - 1
			g.view.asked.clear()
			g.view.answers = ["rusty_dagger"]
			await MoveRules.move_player_to(g.ctx, spec[0], spec[1])
			_check(g.view.asked == ["artifact"] and not g.state.cell_pending, "клетка %d: мини-артефакт сразу, конца хода не ждёт (%s)" % [spec[1], g.view.asked])
		_check(hero.artifacts == ["rusty_dagger", "rusty_dagger"] and g.state.available_artifacts.size() == 20, "клетка %d: второй приход — второй такой же, пул цел (%s)" % [spec[1], hero.artifacts])
	for spec in [[0, 9], [0, 15], [1, 11], [1, 17]]:
		_check(not BotAI.cell_effects("left" if spec[0] == 0 else "right", spec[1]).has("mini"), "на чужой ветке клетка %d без мешка" % spec[1])
	_at(5, 10) # столкнули соперника на мешок — выбирает он
	g.give(0, "slingshot")
	g.view.answers = ["broken_shield"]
	await ArtifactRules.use(g.ctx, 0, "slingshot")
	_check(g.p1.step == 9 and g.p1.artifacts == ["broken_shield"] and g.p0.artifacts.is_empty(), "соперник отброшен на мешок: предмет берёт он")

	covered["slingshot"] = true
	_at(40, 58)
	g.give(0, "slingshot")
	await _use("slingshot")
	_check(g.p1.step == 57 and g.p0.artifacts == ["slingshot"], "Рогатка: соперник −1, из двух одинаковых ушла одна")
	_at(40, 0)
	_check(not await _use("slingshot"), "Рогатка: соперник на старте")
	_at(40, 48)
	await _use("slingshot")
	_check(g.p1.step == 47 and g.p1.skip_turns == 2, "Рогатка: соперник отступил в логово, паук бьёт сразу")
	_at(40, 58)
	await _use("rusty_dagger")
	_check(g.p0.step == 41 and g.p0.artifacts.is_empty(), "Кинжал: герой +1")
	_at(89, 58)
	await _use("rusty_dagger")
	_check(g.state.game_over and g.view.winner == 0, "Кинжал: шаг на кубок — победа")
	_at(32, 58)
	g.view.answers = ["sorcery_curse"]
	g.give(0, "rusty_dagger")
	g.give(0, "harpy_feather")
	await ArtifactRules.use(g.ctx, 0, "rusty_dagger")
	_check(g.p0.step == 34 and g.p0.artifacts == ["harpy_feather", "sorcery_curse"], "Кинжал через портал; за порталом мини-артефакты остаются (%s)" % [g.p0.artifacts])

	covered["spell_page"] = true
	_at(54, 80)
	g.give(0, "spell_page")
	g.dice.rolls = [1, 2]
	g.view.answers = ["spell_page"]
	g.view.asked.clear()
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 2 and g.p0.artifacts.is_empty() and g.view.asked == ["own_roll"], "Страница: переброс 1 → 2, новый обязателен")
	_at(54, 80)
	g.give(0, "spell_page")
	g.give(0, "horseshoe")
	g.dice.rolls = [1, 4]
	g.view.answers = ["horseshoe", "spell_page"]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 6, "Страница после Подковы: прибавка остаётся, 4 + 2")

	covered["harpy_feather"] = true
	for spec in [["harpy_feather:1", 0, 4], ["harpy_feather:-1", 0, 2], ["harpy_feather:-1", -2, 0]]:
		_at(54, 80)
		g.p0.dice_modifier = spec[1]
		g.give(0, "harpy_feather")
		g.dice.rolls = [3]
		g.view.answers = [spec[0]]
		_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == spec[2] and g.p0.artifacts.is_empty(), "Перо: 3 с поправкой %d и ответом %s — %d" % [spec[1], spec[0], spec[2]])
	_at(54, 80)
	g.p0.dice_modifier = -1
	g.give(0, "harpy_feather")
	g.dice.rolls = [1]
	g.view.answers = ["harpy_feather:-1"]
	await DiceRules.roll_dice_for(g.ctx, 0, true)
	_check(g.view.unknown == ["harpy_feather:-1"], "Перо: от нуля вычитать нечего, такой кнопки нет")
	for order in [["harpy_feather:1", "double_dragon"], ["double_dragon", "harpy_feather:1"]]:
		_at(54, 80)
		g.give(0, "harpy_feather")
		g.give(0, "double_dragon")
		g.dice.rolls = [3]
		g.view.answers = order
		_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 7, "Перо не удваивается: 3 × 2 + 1 (%s)" % [order])
	_at(54, 80)
	g.give(0, "harpy_feather")
	g.give(0, "harpy_feather")
	g.dice.rolls = [3]
	g.view.answers = ["harpy_feather:1", "harpy_feather:1"]
	_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 5 and g.p0.artifacts.is_empty(), "два Пера на один бросок: +2")

	covered["broken_shield"] = true
	_at(54, 80)
	g.give(0, "broken_shield")
	_check(not ArtifactRules.block_reason(g.state, 0, "broken_shield").is_empty(), "Сломанный щит: из инвентаря не играется")
	g.p0.skip_turns = 2
	_check(not ArtifactRules.block_reason(g.state, 0, "broken_shield").is_empty(), "Сломанный щит: и в пропуск — только ответом на вопрос")
	g.dice.rolls = [3]
	g.view.answers = ["broken_shield"]
	g.view.asked.clear()
	_check(await TurnRules.play(g.ctx, 0, false) == TurnRules.Outcome.MOVED and g.p0.step == 57 and g.p0.skip_turns == 1 and g.p0.artifacts.is_empty()
		and g.view.asked == ["own_skip"], "Сломанный щит: один пропуск снят, герой пошёл, второй остался (кл. %d, %d)" % [g.p0.step, g.p0.skip_turns])
	_check(not g.state.skip_lifted and not g.state.skipped_turn, "Сломанный щит: ход настоящий, отметка снята")
	await TurnRules.finish(g.ctx)
	g.state.current_turn = 0
	_check(await TurnRules.play(g.ctx, 0, false) == TurnRules.Outcome.SKIPPED and g.p0.skip_turns == 0, "оставшийся пропуск — следующий ход")
	_at(54, 80)
	g.give(0, "broken_shield")
	g.p0.skip_turns = 1
	g.view.answers = ["__pass__"]
	_check(await TurnRules.play(g.ctx, 0, false) == TurnRules.Outcome.SKIPPED and g.p0.artifacts == ["broken_shield"] and g.p0.skip_turns == 0, "Сломанный щит: отказ — ход пропущен, щит цел")
	# пропуски от логова: щит снимает один из них, поединок вернёт только оставшиеся
	_at(45, 80)
	await MonsterRules.attack(g.ctx, 0, "spider")
	g.give(0, "broken_shield")
	g.dice.rolls = [1]
	g.view.answers = ["broken_shield"]
	await TurnRules.play(g.ctx, 0, false)
	_check(g.p0.step == 46 and g.p0.skip_turns == 1 and g.p0.lair_skips == 1, "Сломанный щит в логове: из двух пропусков паука остался один (%d, %d)" % [g.p0.skip_turns, g.p0.lair_skips])
	# Кукла Вуду: щит играется, а карты на бросок в этом же ходу — уже нет, и запрет на этом ходу кончается
	_at(54, 80)
	for aid in ["broken_shield", "harpy_feather"]:
		g.give(0, aid)
	g.p0.skip_turns = 2
	g.p0.voodoo = true
	g.dice.rolls = [3]
	g.view.answers = ["broken_shield"]
	g.view.asked.clear()
	await TurnRules.play(g.ctx, 0, false)
	_check(g.view.asked == ["own_skip"] and g.p0.step == 57 and g.p0.artifacts == ["harpy_feather"], "Кукла не мешает щиту, но запрещает Перо (%s)" % [g.view.asked])
	await TurnRules.finish(g.ctx)
	_check(not g.p0.voodoo, "Кукла потрачена на этом ходу")

	# защита: Жезл отменяет любой мини-артефакт, Щит — только Рогатку
	for aid in ["slingshot", "rusty_dagger"]:
		_at(54, 80)
		g.give(1, "black_king_rod")
		await _use(aid, ["black_king_rod"])
		_check(g.p0.step == 54 and g.p1.step == 80 and g.p0.artifacts.is_empty() and g.p1.artifacts.is_empty(), "Жезл против: " + aid)
	for spec in [["spell_page", "spell_page"], ["harpy_feather", "harpy_feather:1"]]:
		_at(54, 80)
		g.give(0, spec[0])
		g.give(1, "black_king_rod")
		g.dice.rolls = [3]
		g.view.answers = [spec[1], "black_king_rod"]
		_check(await DiceRules.roll_dice_for(g.ctx, 0, true) == 3 and g.p0.artifacts.is_empty(), "Жезл против: %s — число прежнее" % spec[0])
	_at(54, 80)
	g.give(0, "broken_shield")
	g.give(1, "black_king_rod")
	g.p0.skip_turns = 1
	g.view.answers = ["broken_shield", "black_king_rod"]
	_check(await TurnRules.play(g.ctx, 0, false) == TurnRules.Outcome.SKIPPED and g.p0.step == 54 and g.p0.skip_turns == 0 and g.p0.artifacts.is_empty(), "Жезл против Сломанного щита: ход пропал")
	_at(54, 80)
	g.give(1, "hero_shield")
	await _use("slingshot", ["hero_shield"])
	_check(g.p1.step == 80 and g.p1.artifacts.is_empty(), "Щит героя отражает Рогатку")
	_at(54, 80)
	g.give(1, "hero_shield")
	await _use("rusty_dagger")
	_check(g.p0.step == 55 and g.p1.artifacts == ["hero_shield"], "Кинжалу Щит героя не помеха")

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
	g.view.answers = ["sorcery_curse"]
	await MoveRules.move_player_to(g.ctx, 0, 34)
	_check(g.p0.step == 35 and g.p0.artifacts == ["sorcery_curse"] and g.p0.portal_passed, "портал: клетка 35 и подземный артефакт")
	g.p0.step = 31 # отбросили назад в Гору
	g.view.asked.clear()
	await MoveRules.move_player_to(g.ctx, 0, 34)
	_check(g.p0.step == 35 and g.p0.artifacts.size() == 1 and g.view.asked.is_empty(), "портал второй раз: переход есть, артефакта нет")
	_at(31, 50)
	var plain: Dictionary = g.p0.to_dict()
	g.p0.portal_passed = true
	var marked: Dictionary = g.p0.to_dict()
	var copy := PlayerState.new("", "left")
	copy.apply_dict(marked)
	_check(not plain.has("portal_passed") and marked.get("portal_passed") == true and copy.portal_passed, "портал: отметка пишется только у отброшенного назад")
	# поединок вывел из логова: снимаются пропуски от чудища и только они
	_at(45, 50)
	g.p0.skip_turns = 1 # от артефакта
	await MonsterRules.attack(g.ctx, 0, "spider")
	_check(g.p0.skip_turns == 3 and g.p0.lair_skips == 2, "логово: два пропуска от паука помечены")
	g.dice.rolls = [5, 1]
	await CellRules.run_duel(g.ctx, 0)
	_check(g.p0.step == 50 and g.p0.skip_turns == 1 and g.p0.lair_skips == 0, "поединок вывел из логова: остался только чужой пропуск (кл. %d, %d)" % [g.p0.step, g.p0.skip_turns])
	_at(45, 58) # проигравшего тоже выводит
	await MonsterRules.attack(g.ctx, 0, "spider")
	g.dice.rolls = [5, 3]
	await CellRules.run_duel(g.ctx, 1)
	_check(g.p0.step < 44 and g.p0.skip_turns == 0, "проигравшего поединок тоже вывел из логова (кл. %d)" % g.p0.step)
	_at(45, 80) # другой способ уйти пропусков не снимает
	await MonsterRules.attack(g.ctx, 0, "spider")
	await MoveRules.move_player_to(g.ctx, 0, 48)
	_check(g.p0.skip_turns == 2 and g.p0.lair_skips == 0, "вывел артефакт: пропуски остаются")
	_at(45, 80) # пропуск потрачен — возвращать меньше
	await MonsterRules.attack(g.ctx, 0, "spider")
	await TurnRules.play(g.ctx, 0, false)
	_check(g.p0.skip_turns == 1 and g.p0.lair_skips == 1, "потраченный пропуск не возвращается")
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
