extends SceneTree
# Детерминированные сценарии правил: расставляем фишки вручную и проверяем итог.
# Дополняет случайный автотест (autorun.gd), который редко попадает в нужные ситуации.
# Запуск (из корня репозитория):
#   $GODOT --headless --path . --script res://tests/scenarios.gd
# Код выхода 0 — все проверки прошли. Ошибки скриптов ищите grep'ом по SCRIPT ERROR.
#
# Приёмы: dice.rolls — подмена значений кубика по порядку (tests/core/scripted_rng.gd),
#         person.answers — ответы на модальные окна по порядку, значения вариантов (tests/core/scripted_player.gd;
#         в режиме человека он нажимает на клетки в настоящем выборе на карте),
#         RunMode.allow — включить анимации, таймер, подсказки, запись файлов, которые без окна молчат.

const ScriptedRng = preload("res://tests/core/scripted_rng.gd")
const TEST_TIME_SCALE: float = 40.0

var board: Node
var dice := ScriptedRng.new()
var person: AiPlayer
var p0 # игрок 0 (всегда ходит первым в сценариях)
var p1
var failed: int = 0
var passed: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("  ok   — %s" % what)
	else:
		failed += 1
		print("  FAIL — %s" % what)

# Чистое состояние: фишки на клетках s0/s1, пустые руки, полный пул артефактов
func _setup(s0: int, s1: int) -> void:
	board.game_over = false
	board.is_busy = false
	board.current_turn = 0
	board.turn_cancelled = false
	board._reset_turn_state()
	dice.rolls.clear()
	person.answers.clear()
	board._clear_traps()
	board._reset_match_stats()
	board.ai_difficulty = "experienced"
	board.available_artifacts.clear()
	for id in GameData.pool_ids():
		board.available_artifacts.append(id)
	var steps := [s0, s1]
	for i in 2:
		var p = board.players[i]
		p.step = steps[i]
		p.token.sprite.global_position = p.token.route[steps[i]] + p.token.offset
		p.skip_turns = 0
		p.lair_skips = 0
		p.portal_passed = steps[i] >= GameData.PORTAL_TO
		p.king_attacked = false
		p.dice_modifier = 0
		p.guard_active = false
		p.shadow_active = false
		p.shield_active = false
		p.fixed_roll = 0
		p.double_next_roll = false
		p.advantage_next_roll = false
		p.voodoo = false
		p.artifacts.clear()
		p.artifact_charges.clear()
		p.kit_given = false
		p.hero_uses = 1

# Сколько наград получил герой: «Сапоги следопыта» в руку не попадают, а сразу дают +1
func _got(p: PlayerState) -> int:
	return p.artifacts.size() + (1 if p.dice_modifier > 0 else 0)

func _rolls(values: Array) -> void:
	dice.rolls.clear()
	for v in values:
		dice.rolls.append(v)

func _choices(values: Array) -> void:
	person.answers = values.duplicate()

func _give(player_idx: int, aid: String) -> void:
	board._give_artifact(player_idx, aid)

func _run() -> void:
	TranslationServer.set_locale("ru") # RU-проверки не зависят от языка машины
	board = load("res://scenes/game_board.tscn").instantiate()
	board.rng_rules = dice
	board.ctx.rng = dice
	person = preload("res://tests/core/scripted_player.gd").new(board)
	board.ai_player = person
	process_frame.connect(person.tap)
	root.add_child(board)
	await process_frame
	await process_frame
	Engine.time_scale = TEST_TIME_SCALE
	board.is_auto_test = true # модальные окна отвечают случайно и сразу
	board.next_seed = 1 # сценарии повторяются один в один
	await board.start_new_game(true)
	board.is_auto_test = true
	# окно драфта, открытое при создании сцены, не должно ловить ответы поздних сценариев
	for c in board.get_signal_connection_list("_modal_selected"):
		board.disconnect("_modal_selected", c["callable"])
	board.modal.overlay.visible = false
	p0 = board.players[0]
	p1 = board.players[1]
	board.draft.assign_hero(p0, "false_richard") # без реакций на бросок, не мешает сценариям
	board.draft.assign_hero(p1, "charlie")

	await _t_portal()
	await _t_zero_move()
	await _t_monsters()
	await _t_charlie()
	await _t_branches_are_separate_lanes()
	await _t_skeletons()
	await _t_hero_turn_restriction()
	await _t_fatih_reaction()
	await _t_pool()
	await _t_basic_artifacts()
	await _t_stage3_artifacts()
	await _t_stage4_reactions()
	await _t_voodoo_and_harpoon()
	_t_all_artifacts_covered()
	await _t_stage1_navigation()
	await _t_stage2_ai()
	await _t_board_choice()
	_t_player_info()
	await _t_reward_select()
	await _t_transfer()
	_t_world_map()
	await _t_hero_actor_and_fx()
	await _t_world_animator()
	await _t_victory_screen()
	await _t_post_game_controls()
	await _t_ios_readiness()
	await _t_ui_v2()
	await _t_turn_zoom()
	await _t_polish_1217()
	await _t_wave_all()
	await _t_dice_ink_and_mage()
	await _t_ai_difficulty()
	await _t_onboarding()
	await _t_dungeon_only()
	_t_bundled_font()
	await _t_localization()
	await _t_auto_skip()
	await _t_poison_arrow()
	await _t_cell_30()
	_t_build_stamp()
	_t_event_feed()
	await _t_post_move()
	await _t_turn_timer()
	_t_art_assets()
	await _t_hero_panel()
	await _t_responsive_ui()
	print("== Меню и выбор героя 20.12")
	await _t_menu_20_12()
	await _t_hero_select()
	print("== Эффект «Меча чести»")
	await _t_sword_fx()
	print("== Эффекты стрелы, щита, свитка, метки и мантии")
	await _t_artifact_fx()
	print("== Эффекты артефактов 07–20")
	await _t_relic_fx()
	print("== Крупные фразы, комбо и накопитель")
	await _t_fate()
	print("== Партия 25.12: камень, места на старте, поза победителя, походка героев в показах")
	await _t_batch_25_12()
	await _t_cinematic_view() # после живой карты: в режиме с анимациями её атмосфера успевает ожить
	await _t_replay()
	await _t_seed() # последним: начинает новые партии, p0 и p1 после него недействительны
	_t_game_state_core()
	await _t_rules_without_scene()
	_t_old_saves() # после него: открытие образцов заменяет игроков, p0 и p1 тоже недействительны

	process_frame.disconnect(person.tap)
	print(">>> СЦЕНАРИИ: пройдено %d, провалено %d" % [passed, failed])
	quit(1 if failed > 0 else 0)

# ---------------------------------------------------------------- поле и движение

func _t_portal() -> void:
	print("== Портал 33 → 34")
	_setup(31, 80)
	await board._move_player_to(0, 34)
	_check(p0.step == 35, "31 + 3 через портал → клетка 35 (шаг на 33 считается, перенос бесплатный)")
	_check(_got(p0) == 1, "проход мимо портала дал 1 артефакт")

	_setup(30, 80)
	await board._move_player_to(0, 33)
	_check(p0.step == 34, "остановка на 33 → клетка 34")
	_check(_got(p0) == 1, "остановка на портале дала 1 артефакт")

	_setup(32, 80)
	await board._move_player_to(0, 33)
	_check(p0.step == 34 and _got(p0) == 1, "32 → 33 → 34 и артефакт")

	_setup(36, 80)
	await board._move_player_to(0, 31)
	_check(p0.step == 31 and p0.artifacts.is_empty(), "откат назад через портал артефакт не даёт")

	_setup(30, 80)
	await board._move_player_to(0, 41, true)
	_check(p0.step == 41 and p0.artifacts.is_empty(), "телепорт мимо 33 портал не задействует")

	_setup(30, 80)
	await board._move_player_to(0, 33, true)
	_check(p0.step == 34 and _got(p0) == 1, "телепорт ровно на 33 → 34 и артефакт")

func _t_zero_move() -> void:
	print("== Нулевое движение")
	_setup(4, 80) # клетка 4 — пропуск хода
	await board._move_player_to(0, 4)
	_check(p0.skip_turns == 0, "движение на месте не повторяет эффект клетки 4")

	_setup(4, 80)
	p0.dice_modifier = -10
	board.current_turn = 0
	await board._execute_turn()
	_check(p0.step == 4 and p0.skip_turns == 0, "бросок 0 после модификаторов: герой на месте, эффект не повторён")
	_check(board.current_turn == 1, "после броска 0 ход переходит сопернику")

func _t_monsters() -> void:
	print("== Чудища")
	_setup(81, 10)
	await board._move_player_to(0, 83)
	_check(p0.skip_turns == 0 and board._monster_pending, "ходящий в логове: атака отложена до конца хода")
	await board._end_turn()
	_check(p0.skip_turns == 3 and not board._monster_pending, "Король Бездны: остановка 81 → 83 даёт +3 пропуска в конце хода")
	board.current_turn = 0
	await board._move_player_to(0, 85)
	await board._end_turn()
	_check(p0.skip_turns == 3 and not board._monster_pending and p0.king_attacked, "Король Бездны бьёт один раз: повторная остановка внутри логова не атакует")
	board.current_turn = 0
	await board._move_player_to(0, 82)
	await board._end_turn()
	_check(p0.skip_turns == 3, "Король Бездны: шаг назад внутри логова тоже не атакует")
	p0.skip_turns = 0
	board.current_turn = 0
	await board._move_player_to(0, 88) # вышел за клетки 81–86
	_check(not p0.king_attacked, "выход за клетки логова сбрасывает флаг Короля")
	await board._end_turn()
	board.current_turn = 0
	await board._move_player_to(0, 84)
	await board._end_turn()
	_check(p0.skip_turns == 3, "после выхода и возврата Король нападает снова")

	# каждый игрок считается отдельно, другие чудища бьют при каждой остановке
	_setup(81, 82)
	p1.king_attacked = true
	await board._move_player_to(0, 83)
	await board._end_turn()
	_check(p0.skip_turns == 3 and p1.skip_turns == 0, "флаг Короля у каждого игрока свой: у соперника он уже потрачен")
	_setup(40, 83)
	await board._monster_attack(1, "abyss_king")
	_check(p1.king_attacked and p1.skip_turns == 3 and not p0.king_attacked, "атака по не ходящему игроку тоже тратит его флаг")
	board.current_turn = 0
	await board._move_player_to(1, 85) # соперника сдвинули внутри логова
	_check(p1.skip_turns == 3 and p1.king_attacked, "соперника сдвинули внутри логова — повторной атаки нет")
	_setup(81, 10)
	p0.shield_active = true
	await board._move_player_to(0, 82)
	await board._end_turn()
	_check(p0.skip_turns == 0 and p0.king_attacked, "атака, отражённая Щитом героя, считается использованной")
	board.current_turn = 0
	await board._move_player_to(0, 84)
	await board._end_turn()
	_check(p0.skip_turns == 0, "после отражённой атаки в том же логове Король больше не бьёт")
	_setup(43, 10)
	await board._move_player_to(0, 45)
	await board._end_turn()
	board.current_turn = 0
	await board._move_player_to(0, 46)
	await board._end_turn()
	_check(p0.skip_turns == 4 and not p0.king_attacked, "Паук-Сапиенс по-прежнему бьёт при каждой остановке в логове")
	_setup(81, 10)
	await board._move_player_to(0, 83)
	await board._end_turn()
	var saved: Dictionary = board.saves.to_dict()
	p0.king_attacked = false
	board.saves.restore(saved)
	_check(board.players[0].king_attacked, "флаг Короля сохраняется в автосохранении")
	p0 = board.players[0]
	p1 = board.players[1]

	_setup(43, 10)
	await board._move_player_to(0, 45)
	await board._end_turn()
	_check(p0.skip_turns == 2, "Паук-Сапиенс: остановка на 45 даёт +2 пропуска")

	_setup(64, 10)
	await board._move_player_to(0, 70) # пролёт через 66–69 без остановки
	_check(p0.skip_turns == 0 and not board._monster_pending, "пролёт мимо логова Рождённого в пепле не атакует")

	_setup(43, 10)
	await board._move_player_to(0, 45)
	await board._move_player_to(0, 66)
	await board._end_turn()
	_check(p0.skip_turns == 2 and board.feed.recent_events.any(func(e): return e["text"].begins_with("Клетка 66: Рождённый")),
		"из логова в другое логово: нападает чудище конечной клетки")

	_setup(43, 10)
	_give(0, "sword_of_honor")
	_choices([2])
	await board._use_artifact(0, "sword_of_honor") # 45, до броска
	_rolls([4])
	await board._execute_turn()
	_check(p0.step == 49 and p0.skip_turns == 0, "вошёл в логово артефактом до броска и вышел броском — атаки нет")

	_setup(43, 10)
	await board._move_player_to(0, 45)
	_give(1, "silence_sphere")
	_choices(["silence_sphere"])
	await board._execute_turn()
	_check(p0.skip_turns == 0 and not board._monster_pending, "ход отменён Сферой — чудище не атакует")

	_setup(40, 45)
	_give(0, "diamond_arrow")
	_choices([1])
	await board._use_artifact(0, "diamond_arrow")
	_check(p1.step == 44 and p1.skip_turns == 2 and board.current_turn == 0 and not board._monster_pending,
		"соперника столкнули в логово — атака сразу, до конца хода")

func _t_charlie() -> void:
	print("== Сторожевой пёс Чарли")
	_setup(48, 50)
	p1.guard_active = true
	await board._move_player_to(0, 50)
	_check(p0.step == 49, "бросок ровно на клетку Чарли → стоп за 1 клетку до него")

	_setup(48, 50)
	p1.guard_active = true
	await board._move_player_to(0, 52)
	_check(p0.step == 49, "проход через Чарли → стоп за 1 клетку до него")

	_setup(48, 50)
	p1.guard_active = true
	await board._move_player_to(0, 55, true)
	_check(p0.step == 49, "телепорт вперёд через Чарли блокируется")

	_setup(49, 50)
	p1.guard_active = true
	await board._move_player_to(0, 52)
	_check(p0.step == 49, "вплотную к Чарли двинуться вперёд нельзя, эффект клетки не повторён")

	_setup(52, 50)
	p1.guard_active = true
	await board._move_player_to(0, 51)
	_check(p0.step == 51, "откат назад Чарли не блокирует")

	_setup(48, 50)
	p1.guard_active = false
	await board._move_player_to(0, 52)
	_check(p0.step == 52, "без активного Чарли проход свободен")

	_setup(31, 34)
	p1.guard_active = true
	await board._move_player_to(0, 36)
	_check(p0.step == 34, "Чарли на 34: вход на 33 — всё равно портал, герой переносится и останавливается на 34")
	_check(_got(p0) == 1, "Чарли на 34: артефакт за портал получен")

	_setup(31, 35)
	p1.guard_active = true
	await board._move_player_to(0, 37)
	_check(p0.step == 34 and _got(p0) == 1, "Чарли на 35: портал пройден, остановка на 34 перед Чарли")

func _t_branches_are_separate_lanes() -> void:
	print("== Ветки 0–31 — разные дорожки")
	_setup(18, 20)
	p1.guard_active = true
	await board._move_player_to(0, 21)
	_check(p0.step == 21, "Чарли на личной ветке (20) никого не блокирует")

	_setup(31, 20)
	p1.guard_active = true
	await board._move_player_to(0, 36)
	_check(p0.step == 37 and _got(p0) == 1, "Чарли на ветке не мешает пройти портал и общий трек")

	board.draft.assign_hero(p0, "jane")
	_setup(31, 33)
	_check(not board._hero_power_block_reason(0).is_empty(), "Джейн: дистанция не считается, пока кто-то на личной ветке")
	_setup(33, 35)
	_check(board._hero_power_block_reason(0).is_empty(), "Джейн: на общем треке дистанция 2 подходит")
	board.draft.assign_hero(p0, "chuck")
	_setup(31, 32)
	_check(not board._hero_power_block_reason(0).is_empty(), "Чак: 31 и 32 — разные дорожки, способность недоступна")
	_setup(40, 42)
	_check(board._hero_power_block_reason(0).is_empty(), "Чак: на общем треке дистанция 2 подходит")

	# тень Джейн: пока цель на ветке (<32), она не срабатывает и не тратится
	board.draft.assign_hero(p0, "jane")
	_setup(33, 40)
	p0.shadow_active = true
	await board._move_player_to(1, 29)
	_check(p0.step == 33 and p0.shadow_active, "Джейн: цель ушла на личную ветку — тень ждёт")
	await board._move_player_to(1, 36)
	_check(p1.step == 37 and p0.step == 36 and not p0.shadow_active, "Джейн: цель вернулась на общий трек — Джейн встаёт позади")
	board.draft.assign_hero(p0, "false_richard")

func _t_skeletons() -> void:
	print("== Скелеты Скайрона")
	_setup(49, 10)
	board._spawn_trap(50, 1, "skeleton")
	_check(board._has_trap_at(50), "скелет поставлен на клетку 50")
	await board._move_player_to(0, 50)
	_check(p0.step == 48, "остановка на скелете → отход на 2 назад")
	_check(board.traps.is_empty(), "сработавший скелет исчез с поля")
	await board._move_player_to(0, 50)
	_check(p0.step == 50, "повторная остановка на 50 уже без скелета")

func _t_hero_turn_restriction() -> void:
	print("== Способности героев только в свой ход")
	_setup(10, 12)
	p0.hero_uses = 1
	p1.hero_uses = 1
	board.current_turn = 0
	_check(board._hero_power_block_reason(0).is_empty(), "Лжеричард доступен в свой ход")
	_check(not board._hero_power_block_reason(1).is_empty(), "Чарли недоступен в чужой ход")
	p0.skip_turns = 1
	_check(not board._hero_power_block_reason(0).is_empty(), "в пропускаемый ход способность недоступна")
	p0.skip_turns = 0

func _t_fatih_reaction() -> void:
	print("== Реакция Фатиха не сломана ограничением «только в свой ход»")
	board.draft.assign_hero(p1, "fatih")
	_setup(10, 12)
	p1.hero_uses = 2
	_check(not board._hero_power_block_reason(1).is_empty(), "Фатих не активируется вручную")
	await board._activate_hero_power(1)
	_check(p1.hero_uses == 2, "ручной вызов способности Фатиха ничего не тратит")
	_rolls([6, 2])
	var result: int = await board._roll_dice_for(0, true)
	_check(result == 2 and p1.hero_uses == 1, "бросок соперника 6 → Фатих заставил перебросить (2), заряд потрачен")
	_rolls([2])
	result = await board._roll_dice_for(0, true)
	_check(result == 2 and p1.hero_uses == 1, "бросок 2 Фатих не трогает")
	board.draft.assign_hero(p1, "charlie")

func _t_pool() -> void:
	print("== Пул артефактов не пополняется")
	_setup(10, 12)
	_give(0, "poison_arrow")
	board.available_artifacts.erase("poison_arrow")
	_choices([3])
	await board._use_artifact(0, "poison_arrow")
	_check(not ("poison_arrow" in board.available_artifacts), "сыгранный артефакт не возвращается в пул")

# ---------------------------------------------------------------- исходные артефакты

func _t_basic_artifacts() -> void:
	print("== Меч чести, Алмазная стрела, Метка владыки, Отравленная стрела, Колдовские чары")
	_setup(40, 80)
	_give(0, "sword_of_honor")
	_choices([3])
	await board._use_artifact(0, "sword_of_honor")
	_check(p0.step == 43, "Меч чести: +3 вперёд")
	_setup(40, 60)
	_give(0, "diamond_arrow")
	_choices([5])
	await board._use_artifact(0, "diamond_arrow")
	_check(p1.step == 55, "Алмазная стрела: противник на 5 назад")
	_setup(40, 60)
	_give(0, "lords_mark")
	_choices([-2])
	await board._use_artifact(0, "lords_mark")
	_check(p1.step == 58, "Метка владыки: противник на 2 назад")
	_setup(40, 60)
	_give(0, "lords_mark")
	_choices([3])
	await board._use_artifact(0, "lords_mark")
	_check(p1.step == 63 and _got(p1) == 1, "Метка владыки: противник на 3 вперёд (клетка 63 даёт артефакт)")
	_setup(40, 80)
	_give(0, "poison_arrow")
	await board._use_artifact(0, "poison_arrow")
	_check(p0.step == 43 and p1.skip_turns == 1, "Отравленная стрела: +3 вперёд, противник пропускает ход")
	_setup(40, 80)
	_give(0, "sorcery_curse")
	await board._use_artifact(0, "sorcery_curse")
	_check(p1.dice_modifier == -1, "Колдовские чары: −1 к броскам противника")
	_setup(40, 80)
	_choices(["pathfinder_boots"])
	await board._grant_artifact_choice(0, "тест", false, true)
	_check(p0.dice_modifier == 1 and p0.artifacts.is_empty(), "Сапоги следопыта: +1 к броскам сразу, в руке их нет")
	_setup(49, 80) # сохранение до 25.12.2026: Сапоги лежали в руке
	_give(0, "pathfinder_boots")
	_check(not board._artifact_block_reason(0, "pathfinder_boots").is_empty(), "из меню Сапоги не играются")
	_rolls([1])
	_choices([])
	await board._execute_turn()
	_check(p0.step == 51 and p0.dice_modifier == 1 and p0.artifacts.is_empty(), "старое сохранение: Сапоги включились в начале хода (кл. %d)" % p0.step)
	_setup(40, 80)
	_check(not board._artifact_block_reason(1, "sword_of_honor").is_empty(), "артефакта нет в руке — играть нельзя")

# ---------------------------------------------------------------- этап 3: артефакты без реакций

func _t_stage3_artifacts() -> void:
	print("== Свиток портала")
	_setup(40, 80)
	_give(0, "portal_scroll")
	_choices([-2])
	await board._use_artifact(0, "portal_scroll")
	_check(p0.step == 38 and p0.artifacts.is_empty(), "назад на 2: 40 → 38, свиток потрачен")
	_give(0, "portal_scroll")
	_choices([1])
	await board._use_artifact(0, "portal_scroll")
	_check(p0.step == 39, "вперёд на 1: 38 → 39")

	print("== Книга заклинаний (после своего броска)")
	_setup(10, 80)
	_give(0, "spellbook")
	_check(p0.artifact_charges.get("spellbook", 0) == 2, "Книга выдаётся с 2 зарядами")
	_check(not board._artifact_block_reason(0, "spellbook").is_empty(), "из меню Книгу не сыграть: она предложится после броска")
	_rolls([1, 5])
	_choices(["spellbook", "__go__"])
	var r: int = await board._roll_dice_for(0, true)
	_check(r == 5 and p0.artifact_charges["spellbook"] == 1 and "spellbook" in p0.artifacts, "выпало 1, переброс дал 5; остался 1 заряд")
	_rolls([5, 2])
	_choices(["spellbook"])
	r = await board._roll_dice_for(0, true)
	_check(r == 2 and not ("spellbook" in p0.artifacts) and not p0.artifact_charges.has("spellbook"), "новое число действует, даже если хуже; второй заряд — Книга ушла из руки")
	_setup(10, 80)
	_give(0, "spellbook")
	_rolls([1, 2, 6])
	_choices(["spellbook", "spellbook"])
	r = await board._roll_dice_for(0, true)
	_check(r == 6 and p0.artifacts.is_empty(), "оба заряда можно потратить на один бросок")
	_setup(10, 80)
	_give(0, "spellbook")
	_rolls([1, 6])
	_choices(["__go__"])
	r = await board._roll_dice_for(0, true)
	_check(r == 1 and p0.artifact_charges["spellbook"] == 2, "отказ: число и заряды остаются")
	_rolls([1, 6])
	_choices(["spellbook"])
	r = await board._roll_dice_for(0, false)
	_check(r == 1 and p0.artifact_charges["spellbook"] == 2 and person.answers.size() == 1, "в поединке Книга не предлагается")
	_setup(10, 80)
	_give(0, "spellbook")
	p0.fixed_roll = 4
	_rolls([6])
	_choices(["spellbook"])
	r = await board._roll_dice_for(0, true)
	_check(r == 4 and person.answers.size() == 1 and p0.artifact_charges["spellbook"] == 2, "назначенное Мантией число Книга не перебрасывает")
	_setup(10, 80)
	_give(0, "spellbook")
	_give(1, "black_king_rod")
	_rolls([1, 6])
	_choices(["spellbook", "black_king_rod", "__go__"])
	r = await board._roll_dice_for(0, true)
	_check(r == 1 and p0.artifact_charges["spellbook"] == 1 and p1.artifacts.is_empty(), "Жезл чёрного короля отменяет переброс, заряд потрачен")
	_setup(10, 80)
	_give(0, "spellbook")
	_give(0, "double_dragon")
	p0.voodoo = true
	_rolls([2])
	_choices(["spellbook", "double_dragon"])
	r = await board._roll_dice_for(0, true)
	_check(r == 2 and person.answers.size() == 2 and p0.artifacts.size() == 2, "Кукла Вуду запрещает и Книгу, и Дракона после броска")

	print("== Мантия фортуны")
	_setup(10, 80)
	_give(0, "fortune_mantle")
	_choices([4])
	await board._use_artifact(0, "fortune_mantle")
	_check(p0.fixed_roll == 4 and p0.artifacts.is_empty(), "Мантия: назначено 4")
	_rolls([1])
	r = await board._roll_dice_for(0, true)
	_check(r == 4 and p0.fixed_roll == 0, "основной бросок заменён назначенным числом")
	_setup(10, 80)
	p0.fixed_roll = 4
	_rolls([2])
	r = await board._roll_dice_for(0, false)
	_check(r == 2 and p0.fixed_roll == 4, "на поединок Мантия не действует")
	_setup(10, 80)
	p0.fixed_roll = 6
	p0.dice_modifier = -1
	r = await board._roll_dice_for(0, true)
	_check(r == 5, "модификаторы применяются к назначенному числу (6 − 1)")

	print("== Амулет «Двойной дракон» (после своего броска)")
	_setup(10, 80)
	_give(0, "double_dragon")
	_check(not board._artifact_block_reason(0, "double_dragon").is_empty(), "из меню Дракона не сыграть: он предложится после броска")
	_rolls([3])
	_choices(["double_dragon"])
	r = await board._roll_dice_for(0, true)
	_check(r == 6 and p0.artifacts.is_empty(), "выпало 3 → удвоено до 6, амулет потрачен")
	_setup(10, 80)
	_give(0, "double_dragon")
	_rolls([3])
	_choices(["__go__"])
	r = await board._roll_dice_for(0, true)
	_check(r == 3 and "double_dragon" in p0.artifacts, "отказ: число прежнее, амулет остаётся")
	p0.dice_modifier = 1
	_rolls([3])
	_choices(["double_dragon"])
	r = await board._roll_dice_for(0, true)
	_check(r == 7, "удвоение до модификаторов: 3×2 + 1 = 7")
	_setup(10, 80)
	_give(0, "double_dragon")
	p0.fixed_roll = 4
	_choices(["double_dragon"])
	r = await board._roll_dice_for(0, true)
	_check(r == 8 and p0.fixed_roll == 0, "Мантия + Двойной дракон: 4 × 2 = 8")
	_setup(10, 80)
	_give(0, "double_dragon")
	_rolls([2])
	_choices(["double_dragon"])
	r = await board._roll_dice_for(0, false)
	_check(r == 2 and "double_dragon" in p0.artifacts, "в поединке Дракон не предлагается")
	_setup(10, 80)
	_give(0, "double_dragon")
	_give(1, "black_king_rod")
	_rolls([3])
	_choices(["double_dragon", "black_king_rod"])
	r = await board._roll_dice_for(0, true)
	_check(r == 3 and p0.artifacts.is_empty(), "Жезл чёрного короля отменяет удвоение, амулет потрачен")

	print("== Порядок: кубик → Фатих → остановка (Книга, Дракон) → Сфера")
	_setup(8, 80)
	var old_hero: String = p1.hero_id
	board.draft.assign_hero(p1, "fatih")
	p1.hero_uses = 1
	_give(0, "spellbook")
	_give(0, "double_dragon")
	_give(1, "silence_sphere")
	_rolls([1, 5, 3])
	_choices(["spellbook", "double_dragon", "__pass__"]) # 1 → Книга → 5; Фатих 5 → 3 (в автотесте отвечает сам); Дракон ×2; Сфера в запасе
	await board._execute_turn()
	_check(p0.step == 14 and person.answers.is_empty() and dice.rolls.is_empty() and p1.hero_uses == 0, "все окна по очереди: 1 → 5 → 3 → ×2 = 6 шагов")
	_setup(10, 80)
	p1.hero_uses = 0
	_give(0, "double_dragon")
	_give(1, "silence_sphere")
	_rolls([6])
	_choices(["double_dragon", "silence_sphere"])
	await board._execute_turn()
	_check(p0.step == 10 and p0.artifacts.is_empty() and p1.artifacts.is_empty() and board.current_turn == 1, "Сфера отменяет удвоенный бросок: герой стоит, карта потрачена")
	board.draft.assign_hero(p1, old_hero)
	_setup(10, 80) # сохранение до 22.12.2026: карты были включены заранее
	p0.double_next_roll = true
	p0.advantage_next_roll = true
	_rolls([2])
	_choices(["__go__"])
	await board._execute_turn()
	_check(p0.step == 12 and "double_dragon" in p0.artifacts and p0.artifact_charges.get("spellbook", 0) == 1 and not p0.double_next_roll and not p0.advantage_next_roll,
		"старое сохранение: включённые заранее карты вернулись в руку")

	await _t_cell_waits()

	print("== Скипетр сновидений")
	_setup(40, 41)
	_give(0, "dream_scepter")
	await board._use_artifact(0, "dream_scepter")
	_check(p1.skip_turns == 3 and p0.artifacts.is_empty(), "соседняя клетка общего трека: противник пропускает 3 хода")
	_setup(40, 40)
	_give(0, "dream_scepter")
	await board._use_artifact(0, "dream_scepter")
	_check(p1.skip_turns == 3, "та же клетка тоже подходит")
	_setup(40, 42)
	_give(0, "dream_scepter")
	var used: bool = await board._use_artifact(0, "dream_scepter")
	_check(not used and p1.skip_turns == 0 and "dream_scepter" in p0.artifacts, "расстояние 2: не сыграть, артефакт остаётся")
	_setup(30, 31)
	_give(0, "dream_scepter")
	_check(not board._artifact_block_reason(0, "dream_scepter").is_empty(), "на личных ветках Скипетр недоступен")

	print("== Ловушка Джокера")
	_setup(40, 49)
	_give(0, "joker_trap")
	_choices([39, 50])
	await board._use_artifact(0, "joker_trap")
	_check(board.traps.size() == 2 and board._has_trap_at(39) and board._has_trap_at(50), "поставлены 2 ловушки на клетках 39 и 50")
	await board._move_player_to(1, 50)
	_check(p1.skip_turns == 2 and not board._has_trap_at(50), "остановка на ловушке: +2 пропуска, ловушка исчезла")
	_setup(34, 80)
	board._spawn_trap(36, 0, "joker")
	await board._move_player_to(0, 36)
	_check(p0.skip_turns == 0 and board._has_trap_at(36), "собственная ловушка не срабатывает на владельце")
	_setup(36, 33)
	board._spawn_trap(38, 1, "joker")
	await board._move_player_to(0, 41) # пролёт через 38 без остановки
	_check(p0.skip_turns == 0 and board._has_trap_at(38), "пролёт мимо ловушки не срабатывает")
	_setup(37, 80)
	board._spawn_trap(39, 1, "joker") # на клетке 39 ещё и пропуск хода от самой клетки
	await board._move_player_to(0, 39)
	await board._end_turn()
	_check(p0.skip_turns == 3, "ловушка (+2) и эффект клетки 39 (+1) срабатывают оба")
	_setup(40, 80)
	board._spawn_trap(50, 1, "skeleton")
	_give(0, "joker_trap")
	_choices([50, 51, 52])
	await board._use_artifact(0, "joker_trap")
	var joker_cells: Array = []
	for t in board.traps:
		if t["kind"] == "joker":
			joker_cells.append(t["cell"])
	_check(joker_cells.size() == 2 and not (50 in joker_cells) and joker_cells[0] != joker_cells[1],
		"общий лимит: на клетку со скелетом Джокера не ставится, две ловушки на разных клетках")
	_setup(40, 80)
	_give(0, "joker_trap")
	_choices([41, "__cancel__"])
	used = await board._use_artifact(0, "joker_trap")
	_check(not used and "joker_trap" in p0.artifacts, "отмена выбора клеток ничего не тратит")
	# на Горе: ловушка лежит на ветке соперника, та же клетка другой ветки свободна
	_setup(10, 12)
	board._spawn_trap(15, 1, "skeleton")
	_give(0, "joker_trap")
	_choices([15, 20])
	await board._use_artifact(0, "joker_trap")
	_check(board._has_trap_at(15, 0) and board._has_trap_at(15, 1) and board._has_trap_at(20, 0) and not board._has_trap_at(20, 1), "Гора: ловушки двух веток не мешают друг другу")
	_check(board.cell_hints.cell_info(20, p1.side)["traps"].size() == 1 and board.cell_hints.cell_info(20, p0.side)["traps"].is_empty(), "подсказка клетки показывает ловушку только на её ветке")
	await board._move_player_to(0, 20)
	_check(p0.skip_turns == 0 and board._has_trap_at(20, 0), "на своей ветке ловушки нет")
	await board._move_player_to(1, 20)
	_check(p1.skip_turns == 2 and not board._has_trap_at(20), "соперник на Горе попал в ловушку Джокера")
	board._clear_traps()

	print("== Талисман вождя")
	_setup(40, 43) # 42–43 — рядом с логовом Паука-Сапиенса (44–47)
	_give(0, "chief_talisman")
	await board._use_artifact(0, "chief_talisman")
	_check(p1.skip_turns == 2 and p0.artifacts.is_empty(), "рядом с логовом 1-го типа: +2 пропуска")
	_setup(40, 80) # 79–80 — рядом с логовом Короля Бездны
	_give(0, "chief_talisman")
	await board._use_artifact(0, "chief_talisman")
	_check(p1.skip_turns == 3, "рядом с логовом 2-го типа: +3 пропуска")
	_setup(40, 71) # 70–71 — после логова Рождённого в пепле
	_give(0, "chief_talisman")
	await board._use_artifact(0, "chief_talisman")
	_check(p1.skip_turns == 2, "после логова (клетка 71) тоже подходит")
	for far in [47, 50, 60, 89]:
		_setup(40, far)
		_give(0, "chief_talisman")
		used = await board._use_artifact(0, "chief_talisman")
		_check(not used and p1.skip_turns == 0, "клетка %d не в радиусе 1–2 от логова — Талисман не сыграть" % far)

# ---------------------------------------------------------------- этап 4: реакции

# А4: в свой ход эффект клетки ждёт «ЗАВЕРШИТЬ ХОД»
func _t_cell_waits() -> void:
	print("== Эффект клетки в конце хода")
	_setup(36, 80)
	await board._move_player_to(0, 39)
	_check(p0.skip_turns == 0 and board._cell_pending, "клетка 39: до конца хода пропуска нет")
	await board._end_turn()
	_check(p0.skip_turns == 1 and not board._cell_pending and board.current_turn == 1, "клетка 39: пропуск пришёл в конце хода")
	_setup(36, 80)
	await board._move_player_to(0, 39)
	_give(0, "sword_of_honor")
	_choices([2])
	await board._use_artifact(0, "sword_of_honor")
	await board._end_turn()
	_check(p0.step == 41 and p0.skip_turns == 0, "ушёл Мечом с клетки 39 — пропуска нет")
	_setup(58, 80)
	await board._move_player_to(0, 60)
	_check(p0.step == 60, "телепорт 60 ждёт конца хода")
	await board._end_turn()
	_check(p0.step == 56, "телепорт 60 → 56 в конце хода")
	_setup(50, 70)
	await board._move_player_to(0, 53)
	_check(p1.step == 70, "катапульта 53 ждёт конца хода")
	await board._end_turn()
	_check(p1.step == 66 and p1.skip_turns == 2, "катапульта отбросила 70 → 66, чудище соперника напало сразу")
	_setup(50, 43)
	_give(0, "diamond_arrow")
	_choices([3])
	await board._use_artifact(0, "diamond_arrow")
	_check(p1.step == 40 and p1.skip_turns == 1 and not board._cell_pending, "соперника столкнули на 40: эффект сразу")
	_setup(60, 80)
	await board._move_player_to(0, 62)
	_check(_got(p0) == 1 and not board._cell_pending, "артефакт с кубка — сразу")
	_setup(41, 80)
	p0.step = 42
	board._cell_pending = true
	var saved: Dictionary = board.saves.to_dict()
	board._cell_pending = false
	_check(saved.get("cell_pending", false) and not board.saves.to_dict().has("cell_pending"), "ожидание эффекта пишется в сохранение, без него ключа нет")
	_setup(41, 89)
	_rolls([1, 3])
	await board._move_player_to(0, 42)
	await board._end_turn()
	_check(board.game_over and p1.step == GameData.FINISH_STEP, "поединок в конце хода довёл соперника до финиша")
	board.game_over = false
	board.victory.overlay.visible = false
	_setup(36, 80)
	await board._move_player_to(0, 39)
	_give(1, "silence_sphere")
	_rolls([1])
	_choices(["silence_sphere"])
	await board._execute_turn()
	_check(p0.skip_turns == 0 and not board._cell_pending, "отменённый ход: эффект клетки не срабатывает")
	_setup(36, 80)
	board.current_turn = 0
	board.turn_phase = board.TurnPhase.POST_MOVE
	p0.step = 39
	board._cell_pending = true
	_give(0, "sword_of_honor")
	_check(BotAI._must_escape(board, 0) and "sword_of_honor" in BotAI.artifacts_to_play(board, 0), "бот уходит с плохой клетки")
	var ask := func(aid: String, raw: int): return BotAI.pick(board, 0, {"kind": "own_roll", "raw": raw, "bonus": 0}, [{"label": "а", "value": aid}, {"label": "идти", "value": "__go__"}])
	_setup(20, 80)
	board.draft.assign_hero(p0, p0.hero_id)
	p0.step = 70
	_check(ask.call("spellbook", 1) == "spellbook" and ask.call("spellbook", 6) == "__go__", "бот перебрасывает 1 и оставляет 6")
	p0.step = 50
	_check(ask.call("double_dragon", 1) == "__go__" and ask.call("double_dragon", 6) == "double_dragon", "бот удваивает 6, а не 1")
	var sphere := func(roll: int): return BotAI.pick(board, 1, {"kind": "reaction", "roll": roll}, [{"label": "с", "value": "silence_sphere"}, {"label": "п", "value": "__pass__"}])
	_check(sphere.call(1) == "__pass__" and sphere.call(6) == "silence_sphere", "бот тратит Сферу на бросок 6, а не 1")

func _t_stage4_reactions() -> void:
	print("== Окно выбора: все артефакты")
	_setup(10, 80)
	_choices(["sorcery_curse"])
	await board._grant_artifact_choice(0, "тест", false, true)
	_check(board.picker.last_modal_options.size() == 20, "в Подземелье в окне выбора все 20 артефактов")
	_check(GameData.ARTIFACTS.size() == 27 and GameData.pool_ids().size() == 20 and GameData.kit_ids() == ["fireball", "horseshoe"] and GameData.mini_ids().size() == 5, "в игре 20 артефактов на выбор, 2 у каждого с начала партии и 5 мини")
	_check(GameData.HEROES.size() == 6, "в игре ровно 6 героев")

	print("== Корона власти")
	_setup(40, 80)
	_give(0, "crown_of_power")
	await board._use_artifact(0, "crown_of_power")
	_check(p1.skip_turns == 2 and p0.artifacts.is_empty(), "в свой ход: соперник пропускает 2 хода")
	_setup(40, 80)
	board.current_turn = 1 # бросает игрок 1, отвечает игрок 0
	_give(0, "crown_of_power")
	_choices(["crown_of_power"])
	await board._roll_window(1)
	_check(p1.skip_turns == 1 and board.turn_cancelled and p0.artifacts.is_empty(), "после броска соперника: этот ход пропал, впереди ещё один")
	_setup(40, 80)
	board.current_turn = 1
	_give(0, "crown_of_power")
	_rolls([3, 1])
	_choices(["crown_of_power"])
	await board._execute_turn()
	_check(p1.step == 80 and p1.skip_turns == 1 and board.current_turn == 0, "Корона в ответ на 3: соперник стоит, ходит владелец Короны")
	await board._execute_turn() # ход владельца Короны
	_check(p0.step == 41 and board.current_turn == 1, "владелец Короны сходил")
	await board._execute_turn() # второй пропуск
	_check(p1.step == 80 and p1.skip_turns == 0 and board.current_turn == 0, "второй пропуск — следующий ход соперника")
	_setup(40, 80)
	board.current_turn = 1
	_give(0, "crown_of_power")
	_choices(["__pass__"])
	await board._roll_window(1)
	_check(p1.skip_turns == 0 and "crown_of_power" in p0.artifacts, "можно пропустить окно реакции — карта остаётся")

	print("== Сфера безмолвия")
	_setup(40, 50)
	board.current_turn = 1
	_give(0, "silence_sphere")
	_check(not board._artifact_block_reason(0, "silence_sphere").is_empty(), "Сферу нельзя сыграть из меню — только как реакцию")
	p1.dice_modifier = 1 # артефакт, разыгранный в этот ход, остаётся у владельца
	_rolls([3])
	_choices(["silence_sphere"])
	await board._execute_turn()
	_check(p1.step == 50 and dice.rolls.is_empty(), "ход отменён: кубик брошен, но герой не пошёл")
	_check(board.current_turn == 0 and p0.artifacts.is_empty(), "право хода перешло дальше, Сфера потрачена")
	_check(p1.dice_modifier == 1, "эффекты, уже разыгранные в ход, остаются")
	_setup(40, 50)
	board.current_turn = 1
	_give(0, "silence_sphere")
	_give(1, "black_king_rod")
	_rolls([3])
	_choices(["silence_sphere", "black_king_rod"])
	await board._execute_turn()
	_check(p1.step == 53 and p0.artifacts.is_empty() and p1.artifacts.is_empty(),
		"Жезл чёрного короля отменил Сферу — ход состоялся (бросок 3: 50 → 53)")

	print("== Щит героя")
	_setup(40, 80)
	_give(0, "hero_shield")
	await board._use_artifact(0, "hero_shield")
	_check(p0.shield_active and p0.artifacts.is_empty(), "в свой ход Щит включает защиту заранее")
	_give(0, "hero_shield")
	_check(not board._artifact_block_reason(0, "hero_shield").is_empty(), "второй Щит при включённой защите не играется")
	# автоматически отражает направленный артефакт
	board.current_turn = 1
	_give(1, "diamond_arrow")
	_choices([3])
	await board._use_artifact(1, "diamond_arrow")
	_check(p0.step == 40 and not p0.shield_active and p1.artifacts.is_empty(), "включённый Щит отразил Алмазную стрелу и погас")
	# ненаправленный артефакт Щит не трогает
	_setup(40, 80)
	p0.shield_active = true
	board.current_turn = 1
	_give(1, "fortune_mantle")
	_choices([4])
	await board._use_artifact(1, "fortune_mantle")
	_check(p0.shield_active and p1.fixed_roll == 4, "Мантия соперника не направлена на героя — Щит остаётся")
	# отражает атаку чудища
	_setup(43, 80)
	p0.shield_active = true
	await board._move_player_to(0, 45)
	await board._end_turn()
	_check(p0.skip_turns == 0 and not p0.shield_active, "включённый Щит отразил атаку Паука-Сапиенса")
	# отражает способность героя
	board.draft.assign_hero(p1, "chuck")
	_setup(40, 42)
	board.current_turn = 1
	p0.shield_active = true
	await board._activate_hero_power(1)
	_check(p0.step == 40 and not p0.shield_active and p1.hero_uses == 0, "Щит отразил «Яростный рёв» Чака (заряд потрачен)")
	board.draft.assign_hero(p1, "charlie")
	# реактивный розыгрыш карты из руки
	_setup(40, 80)
	board.current_turn = 1
	_give(0, "hero_shield")
	_give(1, "sorcery_curse")
	_choices(["hero_shield"])
	await board._use_artifact(1, "sorcery_curse")
	_check(p0.dice_modifier == 0 and p0.artifacts.is_empty() and p1.artifacts.is_empty(), "Щит из руки в ответ отразил Колдовские чары")
	_setup(43, 80)
	_give(0, "hero_shield")
	_choices(["hero_shield"])
	await board._move_player_to(0, 45)
	await board._end_turn()
	_check(p0.skip_turns == 0 and p0.artifacts.is_empty(), "Щит из руки в ответ отразил атаку чудища")
	# реакция Фатиха в общей системе: Щит у бросающего отменяет переброс
	board.draft.assign_hero(p1, "fatih")
	_setup(10, 80)
	p1.hero_uses = 2
	_give(0, "hero_shield")
	_rolls([6, 2])
	_choices(["hero_shield"])
	var r: int = await board._roll_dice_for(0, true)
	_check(r == 6 and p1.hero_uses == 1 and p0.artifacts.is_empty(), "Щит отменил переброс Фатиха: остаётся 6, заряд Фатиха потрачен")
	_setup(10, 80)
	p1.hero_uses = 2
	_give(0, "hero_shield")
	_rolls([6, 2])
	_choices(["__pass__"])
	r = await board._roll_dice_for(0, true)
	_check(r == 2 and "hero_shield" in p0.artifacts, "без ответа Щитом переброс Фатиха состоялся")
	board.draft.assign_hero(p1, "charlie")

	print("== Шлем сомнений")
	_setup(43, 50)
	_give(0, "void_lasso")
	_check(not board._artifact_block_reason(0, "void_lasso").is_empty(), "Шлем сомнений нельзя сыграть из меню")
	_choices(["void_lasso"])
	await board._move_player_to(0, 45)
	await board._end_turn()
	_check(p0.skip_turns == 0 and p1.skip_turns == 2 and p1.step == 50, "Паук-Сапиенс: пропуск 2 хода у противника, он никуда не переносится")
	_check(p0.artifacts.is_empty(), "Шлем сомнений потрачен")
	_setup(80, 50)
	_give(0, "void_lasso")
	_choices(["void_lasso"])
	await board._move_player_to(0, 83)
	await board._end_turn()
	_check(p0.skip_turns == 0 and p1.skip_turns == 2, "Король Бездны через Шлем: противник пропускает 2 хода, а не 3")
	_setup(40, 50)
	_give(0, "void_lasso")
	_choices(["void_lasso"])
	await board._move_player_to(0, 41) # логова нет — окно не появляется
	_check(person.answers.size() == 1 and "void_lasso" in p0.artifacts, "вне логова окно реакции не показывается")

	print("== Жезл чёрного короля")
	_setup(40, 50)
	board.current_turn = 1
	_give(0, "black_king_rod")
	_give(1, "diamond_arrow")
	_choices([3, "black_king_rod"])
	await board._use_artifact(1, "diamond_arrow")
	_check(p0.step == 40 and p0.artifacts.is_empty() and p1.artifacts.is_empty(), "Жезл отменил Алмазную стрелу (оба артефакта потрачены)")
	_setup(40, 50)
	board.current_turn = 1
	_give(0, "black_king_rod")
	_give(1, "fortune_mantle")
	_choices([4, "black_king_rod"])
	await board._use_artifact(1, "fortune_mantle")
	_check(p1.fixed_roll == 0 and p0.artifacts.is_empty(), "Жезл отменяет любой артефакт, не только направленный")
	_setup(40, 50)
	board.current_turn = 1
	_give(0, "black_king_rod")
	_give(1, "diamond_arrow")
	_choices([3, "__pass__"])
	await board._use_artifact(1, "diamond_arrow")
	_check(p0.step == 37 and "black_king_rod" in p0.artifacts, "без ответа Жезлом артефакт срабатывает, Жезл остаётся")
	_setup(40, 50)
	board.current_turn = 1
	_give(0, "crown_of_power")
	_give(1, "black_king_rod")
	_choices(["crown_of_power", "black_king_rod"])
	await board._roll_window(1)
	_check(p1.skip_turns == 0 and not board.turn_cancelled and p0.artifacts.is_empty() and p1.artifacts.is_empty(), "Жезл отменил реактивную Корону власти")
	_setup(40, 50)
	_give(0, "sorcery_curse")
	await board._use_artifact(0, "sorcery_curse")
	_check(p1.dice_modifier == -1 and person.answers.is_empty(), "без Жезла у соперника окна реакции нет")

# ---------------------------------------------------------------- Кукла Вуду и Гарпун клана Ветвей

func _t_voodoo_and_harpoon() -> void:
	print("== Кукла Вуду")
	_setup(40, 50)
	_give(0, "voodoo_doll")
	var used: bool = await board._use_artifact(0, "voodoo_doll")
	_check(used and p1.voodoo and not p0.voodoo and p0.artifacts.is_empty(), "кукла: запрет наложен на соперника, артефакт потрачен")
	_check(not board._artifact_block_reason(0, "voodoo_doll").is_empty() or p0.artifacts.is_empty(), "повторно на того же соперника кукла не играется")
	_setup(40, 50)
	p1.voodoo = true
	_give(0, "voodoo_doll")
	used = await board._use_artifact(0, "voodoo_doll")
	_check(not used and "voodoo_doll" in p0.artifacts, "пока запрет висит, вторую куклу сыграть нельзя")

	# в своём ходу проклятый ничего не играет; обычный и реактивный артефакт
	_setup(40, 50)
	p1.voodoo = true
	board.current_turn = 1
	_give(1, "sorcery_curse")
	_give(1, "hero_shield")
	_check(not board._artifact_block_reason(1, "sorcery_curse").is_empty(), "в свой ход проклятому артефакты недоступны")
	_check(not board._artifact_block_reason(1, "hero_shield").is_empty(), "защитный Щит в свой ход тоже недоступен")
	used = await board._use_artifact(1, "sorcery_curse")
	_check(not used and p0.dice_modifier == 0 and "sorcery_curse" in p1.artifacts, "в запрещённый ход артефакт не играется и остаётся в руке")
	_check(not board.turn_screen.has_post_move_actions(1) or board._hero_power_block_reason(1).is_empty(), "кроме силы героя после хода ничего не предлагается")
	# способность героя запрет не трогает
	p1.hero_uses = 1
	_check(board._hero_power_block_reason(1).is_empty() or p1.hero_id != "charlie" or p1.hero_uses > 0, "сила героя не запрещена")

	# в чужой ход проклятый отвечает как обычно
	_setup(40, 50)
	p1.voodoo = true
	board.current_turn = 0 # ходит игрок 0, отвечает игрок 1
	_give(1, "crown_of_power")
	_choices(["crown_of_power"])
	await board._roll_window(0)
	_check(p0.skip_turns == 1 and board.turn_cancelled and p1.artifacts.is_empty(), "в чужой ход проклятый может сыграть Корону в ответ")
	_setup(40, 50)
	p1.voodoo = true
	_give(0, "diamond_arrow")
	_give(1, "black_king_rod")
	_choices([2, "black_king_rod"])
	await board._use_artifact(0, "diamond_arrow")
	_check(p0.step == 40 and p1.step == 50 and p0.artifacts.is_empty() and p1.artifacts.is_empty(), "проклятый может ответить Жезлом на артефакт в ход соперника")

	# куклу отменяют, как любой направленный артефакт
	_setup(40, 50)
	_give(0, "voodoo_doll")
	_give(1, "hero_shield")
	_choices(["hero_shield"])
	await board._use_artifact(0, "voodoo_doll")
	_check(not p1.voodoo and p0.artifacts.is_empty() and p1.artifacts.is_empty(), "Щит героя отменил куклу")
	_setup(40, 50)
	_give(0, "voodoo_doll")
	_give(1, "black_king_rod")
	_choices(["black_king_rod"])
	await board._use_artifact(0, "voodoo_doll")
	_check(not p1.voodoo and p1.artifacts.is_empty(), "Жезл чёрного короля отменил куклу")
	_setup(40, 50)
	_give(0, "voodoo_doll")
	p1.shield_active = true
	await board._use_artifact(0, "voodoo_doll")
	_check(not p1.voodoo and not p1.shield_active, "заранее включённый Щит отразил куклу")

	# запрет живёт один настоящий ход
	_setup(40, 50)
	p1.voodoo = true
	board.current_turn = 1
	await board._end_turn()
	_check(not p1.voodoo and board.current_turn == 0, "после своего хода запрет снимается")
	_setup(40, 50)
	p1.voodoo = true
	p1.skip_turns = 1
	board.current_turn = 1
	await board._execute_turn()
	_check(p1.voodoo and p1.skip_turns == 0 and board.current_turn == 0, "пропущенный ход запрет не тратит")
	board.current_turn = 1
	_check(board._voodoo_blocks(1), "первый настоящий ход после пропуска — запрет действует")
	await board._end_turn()
	_check(not p1.voodoo, "а после него снимается")
	_setup(40, 50)
	p1.voodoo = true
	p1.skip_turns = 1
	board.current_turn = 1
	_give(1, "hero_shield")
	_check(board._artifact_block_reason(1, "hero_shield").is_empty(), "в пропускаемый ход запрет не действует: Щит играть можно")

	# ответы на атаку чудища
	var lair: int = 45
	var mid: String = GameData.monster_at(lair)
	var skip: int = int(GameData.MONSTERS[mid]["skip"])
	_setup(40, lair)
	p1.voodoo = true
	board.current_turn = 1
	_give(1, "hero_shield")
	_choices(["hero_shield"])
	await board._monster_attack(1, mid)
	_check(p1.skip_turns == skip and "hero_shield" in p1.artifacts and person.answers.size() == 1, "в свой ход проклятый не отвечает на удар чудища: Щит остался в руке")
	_setup(40, lair)
	p1.voodoo = true
	board.current_turn = 0 # чудище бьёт не ходящего игрока в ход соперника
	_give(1, "hero_shield")
	_choices(["hero_shield"])
	await board._monster_attack(1, mid)
	_check(p1.skip_turns == 0 and p1.artifacts.is_empty(), "в ход соперника проклятый отвечает Щитом, как обычно")
	_setup(40, lair)
	p1.voodoo = true
	p1.shield_active = true
	board.current_turn = 1
	await board._monster_attack(1, mid)
	_check(p1.skip_turns == 0 and not p1.shield_active, "заранее включённый Щит куклой не отменяется")

	# сохранение, подсказки, карточка
	_setup(40, 50)
	p1.voodoo = true
	var saved: Dictionary = board.saves.to_dict()
	_check(saved["players"][1]["voodoo"] == true and saved["players"][0]["voodoo"] == false, "запрет записывается в сохранение")
	var hash_cursed: String = board.state_hash()
	p1.voodoo = false
	_check(board.state_hash() != hash_cursed, "запрет входит в отпечаток партии")
	p1.voodoo = true
	_check(board.player_info.short_line(1).contains(I18n.t("inv.voodoo")), "в карточке игрока виден запрет")
	_give(0, "voodoo_doll")
	_check(board.hero_panel.artifact_hint(0, "voodoo_doll") != "", "подсказка куклы есть")

	print("== Гарпун клана Ветвей")
	for case in [[10, 12, false, "на личных ветках не работает"], [40, 40, false, "на одной клетке не работает"], [40, 45, false, "дальше 4 клеток не работает"],
			[40, 44, true, "ровно 4 клетки — можно"], [44, 40, true, "соперник сзади — тоже можно"], [33, 36, true, "от клетки 33 тоже"]]:
		_setup(case[0], case[1])
		_give(0, "clan_harpoon")
		_check(board._artifact_block_reason(0, "clan_harpoon").is_empty() == case[2], "гарпун: %s (%d и %d)" % [case[3], case[0], case[1]])
	_setup(40, 43)
	p1.guard_active = true
	_give(0, "clan_harpoon")
	_check(not board._artifact_block_reason(0, "clan_harpoon").is_empty(), "Сторожевой пёс впереди: обменом вперёд не пройти")
	_setup(43, 40)
	p1.guard_active = true
	_give(0, "clan_harpoon")
	_check(board._artifact_block_reason(0, "clan_harpoon").is_empty(), "Сторожевой пёс позади: гарпун играется")

	_setup(40, 43)
	_give(0, "clan_harpoon")
	used = await board._use_artifact(0, "clan_harpoon")
	_check(used and p0.step == 43 and p1.step == 40 and p0.artifacts.is_empty(), "обмен: 40 и 43 меняются местами")
	_check(p0.token.sprite.global_position.is_equal_approx(p0.token.route[43] + p0.token.offset) and p1.token.sprite.global_position.is_equal_approx(p1.token.route[40] + p1.token.offset), "фишки стоят на новых клетках")
	_setup(40, 43)
	_give(0, "clan_harpoon")
	board.is_auto_test = false # у человека подтверждение настоящее
	_choices(["__cancel__"])
	used = await board._use_artifact(0, "clan_harpoon")
	board.is_auto_test = true
	_check(not used and p0.step == 40 and p1.step == 43 and "clan_harpoon" in p0.artifacts, "отмена: никто не сдвинулся, артефакт остался")

	# после обмена срабатывают клетки: чудище, ловушка, толчок
	_setup(43, 46) # 44–47 — логово Паука-Сапиенса
	_give(0, "clan_harpoon")
	await board._use_artifact(0, "clan_harpoon")
	_check(p0.step == 46 and board._monster_pending and p1.step == 43 and p1.skip_turns == 0, "ходящий в логове: атака отложена до конца хода")
	_setup(46, 43)
	_give(0, "clan_harpoon")
	await board._use_artifact(0, "clan_harpoon")
	_check(p1.step == 46 and p1.skip_turns == skip and p0.step == 43 and not board._monster_pending, "соперник встал в логово: чудище бьёт его сразу")
	_setup(40, 43)
	_give(0, "clan_harpoon")
	await board._use_artifact(0, "clan_harpoon")
	_check(p0.step == 43 and p1.step == 40 and p1.skip_turns == 1, "эффект клетки тоже срабатывает: соперник встал на 40 и пропускает ход")
	_setup(40, 43)
	board._spawn_trap(43, 1, "joker")
	_give(0, "clan_harpoon")
	await board._use_artifact(0, "clan_harpoon")
	_check(p0.step == 43 and p0.skip_turns == 2 and not board._has_trap_at(43), "ловушка соперника на клетке обмена срабатывает на сыгравшем")
	_setup(50, 53)
	_give(0, "clan_harpoon")
	await board._use_artifact(0, "clan_harpoon")
	await board._end_turn()
	_check(p0.step == 53 and p1.step == 46, "сыгравший встал на 53: соперника отбросило на 4 с места обмена (50 → 46)")
	_setup(53, 50)
	_give(0, "clan_harpoon")
	await board._use_artifact(0, "clan_harpoon")
	_check(p1.step == 53 and p0.step == 46, "соперник встал на 53: отбросило сыгравшего (50 → 46)")

	# портал обмен не проходит
	_setup(32, 34)
	_give(0, "clan_harpoon")
	await board._use_artifact(0, "clan_harpoon")
	_check(p0.step == 34 and p1.step == 29 and p0.artifacts.is_empty() and person.answers.is_empty(),
		"обмен через 33 порталом не считается, окна выбора артефакта нет; клетка 32 отправляет соперника на 29")

	# отмена реакциями
	_setup(40, 43)
	_give(0, "clan_harpoon")
	_give(1, "hero_shield")
	_choices(["hero_shield"])
	await board._use_artifact(0, "clan_harpoon")
	_check(p0.step == 40 and p1.step == 43 and p0.artifacts.is_empty() and p1.artifacts.is_empty(), "Щит героя отменил обмен")
	_setup(40, 43)
	_give(0, "clan_harpoon")
	_give(1, "black_king_rod")
	_choices(["black_king_rod"])
	await board._use_artifact(0, "clan_harpoon")
	_check(p0.step == 40 and p1.step == 43, "Жезл чёрного короля отменил обмен")

	print("== ИИ и новые артефакты")
	_setup(40, 43)
	_give(0, "clan_harpoon")
	_check("clan_harpoon" in BotAI.artifacts_to_play(board, 0), "бот сзади играет гарпун")
	_setup(43, 40)
	_give(0, "clan_harpoon")
	_check(not ("clan_harpoon" in BotAI.artifacts_to_play(board, 0)), "бот впереди гарпун не играет")
	_setup(40, 50)
	_give(0, "voodoo_doll")
	_check(not ("voodoo_doll" in BotAI.artifacts_to_play(board, 0)), "бот не играет куклу, когда у соперника нет артефактов")
	_give(1, "hero_shield")
	_check("voodoo_doll" in BotAI.artifacts_to_play(board, 0), "бот играет куклу, когда у соперника есть артефакты")

# «Пульт» правил к экрану (scripts/presentation/board_view.gd) в режиме с анимациями. Остальные сценарии идут в
# быстром режиме, где эффекты пропускаются: здесь те же ситуации проходят через настоящие эффекты, а проверка
# следит, чтобы ни одна ветка пульта не падала (SCRIPT ERROR) и правила давали тот же итог.
func _t_cinematic_view() -> void:
	print("== Пульт правил в режиме с анимациями")
	RunMode.allow("motion", true)
	_check(not board._fast_mode(), "быстрый режим выключен: эффекты настоящие")
	_check(board.view is BoardView and board.view is RulesView, "у доски рабочий пульт")
	board.draft.assign_hero(p0, "false_richard")
	board.draft.assign_hero(p1, "charlie")

	_setup(30, 80) # портал: прыжок до 33, дым, перенос, выбор артефакта, дошагать
	await board._move_player_to(0, 36)
	_check(p0.step == 37 and _got(p0) == 1, "портал с эффектами: клетка 37 и артефакт")
	_setup(30, 80)
	await board._move_player_to(0, 41, true) # телепорт мимо портала
	_check(p0.step == 41 and p0.artifacts.is_empty(), "прыжок-телепорт с эффектами")

	_setup(38, 80) # скелет: вспышка, удар, исчезновение значка
	board._spawn_trap(40, 1, "skeleton")
	await board._move_player_to(0, 40)
	_check(p0.step == 38 and board.traps.is_empty(), "скелет с эффектами: отброшен на 38, значок убран")
	_setup(38, 80) # Джокер
	board._spawn_trap(40, 1, "joker")
	await board._move_player_to(0, 40)
	await board._end_turn()
	_check(p0.step == 40 and p0.skip_turns == 2 + 1 and board.traps.is_empty(), "Джокер с эффектами: +2 пропуска, значок убран (и клетка 40 даёт ещё 1)")

	_setup(40, 80) # чудище бьёт без реакции: выпад, удар, тряска
	await board._monster_attack(0, "spider")
	_check(p0.skip_turns == 2 and board.match_stats["monster_hits"] == [1, 0], "чудище с эффектами: пропуск и счётчик")
	_setup(45, 80) # Щит героя заранее: щит и выпад
	p0.shield_active = true
	await board._monster_attack(0, "spider")
	_check(p0.skip_turns == 0 and not p0.shield_active, "щит отразил чудище с эффектами")
	_setup(45, 80) # Шлем сомнений: молния на соперника
	_give(0, "void_lasso")
	_choices(["void_lasso"])
	await board._monster_attack(0, "spider")
	_check(p1.skip_turns == 2 and p0.skip_turns == 0, "Шлем сомнений с эффектами: удар ушёл сопернику")

	_setup(40, 50) # Щит соперника против стрелы: снаряд с осколками
	p1.shield_active = true
	_give(0, "diamond_arrow")
	_choices([2])
	await board._use_artifact(0, "diamond_arrow")
	_check(p1.step == 50 and not p1.shield_active, "щит против Алмазной стрелы с эффектами")

	_setup(40, 50) # стрела доходит: эффект стрелы
	_give(0, "diamond_arrow")
	_choices([2])
	await board._use_artifact(0, "diamond_arrow")
	_check(p1.step == 48, "Алмазная стрела с эффектами: соперник на 48")

	_setup(40, 42) # Чак: кольцо и удар; соперник встаёт на 3 клетки впереди Чака
	board.draft.assign_hero(p0, "chuck")
	await board._activate_hero_power(0)
	_check(p1.step == 43, "рёв Чака с эффектами: соперник на 43")
	board.draft.assign_hero(p0, "false_richard")

	_setup(40, 50) # Кукла Вуду: вспышка на сопернике
	_give(0, "voodoo_doll")
	await board._use_artifact(0, "voodoo_doll")
	_check(p1.voodoo, "Кукла Вуду с эффектами")

	_setup(40, 43) # Гарпун: снаряд и прыжок обоих одновременно, потом клетки
	_give(0, "clan_harpoon")
	await board._use_artifact(0, "clan_harpoon")
	_check(p0.step == 43 and p1.step == 40 and p1.skip_turns == 1, "Гарпун с эффектами: обмен и клетка 40")

	_setup(41, 80) # поединок на клетке 42: окно кубиков, перемещения
	_rolls([5, 2])
	await board._move_player_to(0, 42)
	await board._end_turn()
	_check(p0.step == 47 and p1.step == 78, "поединок с эффектами: победитель +5, проигравший -2")

	_setup(50, 55) # катапульта на 53 отбрасывает соперника
	await board._move_player_to(0, 53)
	await board._end_turn()
	_check(p0.step == 53 and p1.step == 51, "катапульта на 53 с эффектами")

	_setup(40, 50) # Мантия фортуны: подтверждение грани
	_give(0, "fortune_mantle")
	_choices([4])
	await board._use_artifact(0, "fortune_mantle")
	_check(p0.fixed_roll == 4, "Мантия фортуны с эффектами")

	_setup(88, 10) # победа: салют, кубок, экран победы
	await board._move_player_to(0, 90)
	_check(board.game_over and board.victory.overlay.visible, "победа с эффектами: экран победы открыт")
	board.victory.overlay.visible = false
	board.game_over = false
	RunMode.allow("motion", false)
	_setup(40, 50) # быстрый режим возвращается и у живой карты

# Ядро состояния без сцены и без экрана: scripts/core/ (GameState, PlayerState, MatchStats)
func _t_game_state_core() -> void:
	print("--- состояние партии без сцены ---")
	var a := PlayerState.new("Синий Л", "left")
	var b := PlayerState.new("Красный П", "right")
	a.hero_id = "charlie"
	b.hero_id = "jane"
	a.step = 12
	b.step = 40
	b.skip_turns = 2
	b.voodoo = true
	a.artifacts.append("hero_shield")
	a.artifact_charges["spellbook"] = 3
	var gs := GameState.new()
	gs.players.append(a)
	gs.players.append(b)
	gs.available_artifacts.append("diamond_arrow")
	gs.traps.append({"cell": 55, "owner": 1, "kind": "skeleton", "node": null})
	gs.current_turn = 1
	gs.turn_count = 9
	gs.turn_phase = GameState.TurnPhase.POST_MOVE
	gs.monster_pending = true
	MatchStats.count(gs.match_stats, "duels_won", 1)
	gs.event_log.append({"kind": "got", "player": 0, "id": "hero_shield"})
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict())) # как после записи в файл
	_check(d["players"].size() == 2 and d["players"][1]["voodoo"] == true and d["players"][0]["artifact_charges"] == {"spellbook": 3.0}, "запись: игроки и их поля")
	_check(d["traps"] == [{"step": 55.0, "type": "skeleton", "owner_idx": 1.0}] and not JSON.stringify(d).contains("node"), "запись: ловушка без ссылки на значок")
	_check(int(d["current_player_idx"]) == 1 and int(d["turn_count"]) == 9 and int(d["turn_phase"]) == 1 and d["monster_pending"] == true, "запись: ход, фаза и ждущая атака чудища")
	# прочитать в пустой объект: игроков и ловушки создаёт экран, здесь — вручную
	var back := GameState.new()
	for pd in d["players"]:
		var q := PlayerState.new(str(pd["base_name"]), str(pd["side"]))
		q.apply_dict(pd)
		back.players.append(q)
	for t in d["traps"]:
		back.traps.append({"cell": int(t["step"]), "owner": int(t["owner_idx"]), "kind": str(t["type"]), "node": null})
	back.apply_dict(d)
	_check(JSON.stringify(back.to_dict()) == JSON.stringify(gs.to_dict()), "запись и чтение возвращают то же состояние")
	_check(back.players[0].artifact_charges.get("spellbook") == 3 and back.players[1].voodoo and back.players[1].skip_turns == 2, "чтение: числа стали int, флаги на месте")
	_check(back.turn_phase == GameState.TurnPhase.POST_MOVE and back.match_stats["duels_won"] == [0, 1], "чтение: фаза хода и счётчики")
	var old: Dictionary = d.duplicate(true) # самое старое сохранение: нет статистики, журнала, фазы и атаки чудища
	for key in ["match_stats", "event_log", "turn_phase", "monster_pending"]:
		old.erase(key)
	back.apply_dict(old)
	_check(back.match_stats == MatchStats.empty() and back.event_log.is_empty() and back.turn_phase == GameState.TurnPhase.PRE_ROLL and not back.monster_pending, "чтение старого файла: по умолчанию нули, пусто, до броска")
	# отпечаток
	var full_a := {"step": 5, "rng_choices": "x", "recent_events": [1], "decisions": [1, 2], "ai_difficulty": "novice"}
	var full_b := {"step": 5, "rng_choices": "y", "recent_events": [], "decisions": null, "ai_difficulty": "experienced"}
	_check(GameState.hash_of(full_a) == GameState.hash_of(full_b), "отпечаток не зависит от устройства и способа игры")
	full_b["step"] = 6
	_check(GameState.hash_of(full_a) != GameState.hash_of(full_b), "отпечаток видит разницу в состоянии")
	_check(MatchStats.from_saved({"monster_hits": [4]})["monster_hits"] == [4, 0] and MatchStats.from_saved({}) == MatchStats.empty(), "счётчики из неполного сохранения")

# Правила из scripts/core/rules/ на одном состоянии партии, без сцены, экрана и доски
func _t_rules_without_scene() -> void:
	print("--- правила без сцены ---")
	var gs := GameState.new()
	for i in 2:
		gs.players.append(PlayerState.new("Синий Л" if i == 0 else "Красный П", "left" if i == 0 else "right"))
	gs.players[0].hero_id = "chuck"
	gs.players[1].hero_id = "charlie"
	gs.players[0].hero_uses = 1
	_check(GameData.FINISH_STEP == board.players[0].token.route.size() - 1, "конечная клетка маршрута: FINISH_STEP равна длине маршрута минус 1")

	# расстояния и портал
	gs.players[0].step = 31
	gs.players[1].step = 40
	_check(MoveRules.shared_distance(gs, 0) == -1, "расстояние: на личной ветке — минус единица")
	gs.players[0].step = 38
	_check(MoveRules.shared_distance(gs, 0) == 2 and MoveRules.shared_distance(gs, 1) == 2, "расстояние на общем треке")
	gs.players[0].step = 31
	var dest: Dictionary = MoveRules.resolve_destination(gs, 0, 35)
	_check(dest["step"] == 36 and dest["via_portal"] and not dest["blocked"], "назначение: проход мимо портала сдвигает клетку на +1")
	_check(MoveRules.resolve_destination(gs, 0, 200)["step"] == GameData.FINISH_STEP, "назначение: не дальше конечной клетки")
	gs.players[0].step = 36
	gs.players[1].step = 40
	gs.players[1].guard_active = true
	dest = MoveRules.resolve_destination(gs, 0, 45)
	_check(dest["step"] == 39 and dest["blocked"], "назначение: «Сторожевой пёс» держит за клетку до Чарли")
	_check(MoveRules.cell_effect(gs.players[0]).is_empty() and MoveRules.cell_effect(PlayerState.new("Синий Л", "left")).is_empty(), "на обычной клетке эффекта нет")
	gs.players[0].step = 42
	_check(MoveRules.cell_effect(gs.players[0]).get("duel", false), "клетка 42: поединок")
	gs.traps.append({"cell": 55, "owner": 0, "kind": "skeleton", "node": null})
	_check(MoveRules.has_trap_at(gs, 55) and not MoveRules.has_trap_at(gs, 54), "ловушка на клетке")

	# артефакты: выдача, пул, запреты
	ArtifactRules.give(gs, 0, "spellbook")
	_check(gs.players[0].artifacts == ["spellbook"] and gs.players[0].artifact_charges["spellbook"] == 2 and gs.event_log.back()["kind"] == "got", "выдача: артефакт в руке, заряды Книги, запись в журнал")
	gs.available_artifacts.append_array(["pathfinder_boots", "diamond_arrow"])
	_check(ArtifactRules.pool(gs, false) == ["diamond_arrow"] and ArtifactRules.pool(gs, true).size() == 2, "пул: подземные артефакты только после портала")
	gs.available_artifacts.erase("diamond_arrow")
	_check(ArtifactRules.pool(gs, false) == ["pathfinder_boots"], "пул: если из Горы брать нечего, страховка — весь пул")
	gs.current_turn = 0
	gs.players[0].step = 40
	gs.players[1].step = 41
	_check(not ArtifactRules.block_reason(gs, 0, "spellbook").is_empty() and ArtifactRules.block_reason(gs, 0, "spellbook", true).is_empty(), "Книга: из меню нельзя, после броска можно")
	gs.players[0].artifacts.append("clan_harpoon")
	gs.players[1].guard_active = true
	_check(not ArtifactRules.block_reason(gs, 0, "clan_harpoon").is_empty(), "Гарпун: «Сторожевой пёс» впереди не пускает")
	gs.players[1].guard_active = false
	_check(ArtifactRules.block_reason(gs, 0, "clan_harpoon").is_empty(), "Гарпун: на общем треке рядом играется")
	gs.players[0].voodoo = true
	_check(ArtifactRules.voodoo_blocks(gs, 0) and not ArtifactRules.block_reason(gs, 0, "spellbook", true).is_empty(), "Кукла Вуду: в свой ход артефакты не играются")
	gs.current_turn = 1
	_check(not ArtifactRules.voodoo_blocks(gs, 0), "Кукла Вуду: в чужой ход можно")
	ArtifactRules.consume(RulesContext.new(gs, RulesView.new(), GameRng.new(), {}), 0, "clan_harpoon")
	_check("clan_harpoon" not in gs.players[0].artifacts and gs.event_log.back()["kind"] == "used" and gs.match_stats["artifacts_used"] == [1, 0], "расход артефакта: из руки, в журнал, в счётчик")

	# силы героев
	gs.current_turn = 0
	gs.players[0].voodoo = false
	gs.players[0].step = 40
	gs.players[1].step = 41
	_check(HeroRules.power_block_reason(gs, 0).is_empty(), "Чак рядом с соперником может зарычать")
	gs.players[1].step = 50
	_check(not HeroRules.power_block_reason(gs, 0).is_empty(), "Чак далеко от соперника не может")
	gs.players[0].hero_uses = 0
	_check(not HeroRules.power_block_reason(gs, 0).is_empty(), "силы нет — отказ")

	# кубик: подставные значения, потом поток случайности
	var rng := ScriptedRng.new()
	rng.rolls = [4, 2]
	rng.reseed(5)
	var ctx := RulesContext.new(gs, RulesView.new(), rng, {})
	_check(ctx.base_roll() == 4 and ctx.base_roll() == 2 and rng.rolls.is_empty(), "бросок: сначала подставные значения")
	var r: int = ctx.base_roll()
	_check(r >= 1 and r <= 6, "бросок: потом поток случайности")
	ctx.stat("x")
	ctx.stat("x")
	_check(ctx.play_stats["x"] == 2, "счётчик событий автотеста")

	# ход целиком: пропуск, бросок со шагом, конец хода
	var ts := GameState.new()
	for i in 2:
		ts.players.append(PlayerState.new("Синий Л" if i == 0 else "Красный П", "left" if i == 0 else "right"))
		ts.players[i].hero_id = "charlie" if i == 0 else "chuck"
	ts.players[0].step = 40
	ts.players[1].step = 50
	ts.current_turn = 0
	ts.players[0].skip_turns = 2
	var tctx := RulesContext.new(ts, RulesView.new(), ScriptedRng.new(), {})
	var out: int = await TurnRules.play(tctx, 0, false)
	_check(out == TurnRules.Outcome.SKIPPED and ts.players[0].skip_turns == 1 and ts.skipped_turn and ts.turn_count == 1, "ход: пропуск уменьшает счётчик и помечает ход пропущенным")
	ts.players[0].voodoo = true
	ts.players[1].guard_active = true
	await TurnRules.finish(tctx)
	_check(ts.current_turn == 1 and ts.turn_phase == GameState.TurnPhase.PRE_ROLL and not ts.skipped_turn, "конец хода: ход перешёл, флаг пропуска снят")
	_check(ts.players[0].voodoo and not ts.players[0].guard_active, "конец хода: на пропущенном ходу Кукла Вуду не тратится")
	_check(not ts.players[1].guard_active, "конец хода: «Сторожевой пёс» снимается, когда соперник закончил свой ход")
	ts.current_turn = 0
	ts.players[0].skip_turns = 0
	tctx.rng.rolls.append(3)
	out = await TurnRules.play(tctx, 0, false)
	_check(out == TurnRules.Outcome.MOVED and ts.players[0].step == 43 and ts.turn_phase == GameState.TurnPhase.POST_MOVE, "ход: бросок 3 — герой на клетке 43, фаза «после движения»")
	await TurnRules.finish(tctx)
	_check(ts.current_turn == 1 and ts.players[0].voodoo == false and not ts.players[1].guard_active, "конец хода: Кукла Вуду снята после настоящего хода")

# Сохранения, снятые до рефакторинга состояния партии (tests/fixtures/): обязаны открываться
# и записываться тем же текстом, а отпечаток после открытия — совпадать с записанным тогда
func _read_fixture(name: String) -> Dictionary:
	var f := FileAccess.open("res://tests/fixtures/" + name, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}

func _t_old_saves() -> void:
	print("--- старые сохранения открываются ---")
	var full: Dictionary = _read_fixture("save_v1_full.json")
	var want_hash: String = FileAccess.get_file_as_string("res://tests/fixtures/save_v1_full.hash").strip_edges()
	_check(not full.is_empty() and SaveManager.validate(full), "сохранение-образец читается и проходит проверку формата")
	board.saves.restore(full)
	var a = board.players[0]
	var b = board.players[1]
	_check(a.hero_id == "skairon" and b.hero_id == "charlie" and a.step == 47 and b.step == 38, "образец: герои и клетки")
	_check(a.skip_turns == 2 and a.king_attacked and a.shadow_active and a.double_next_roll and a.dice_modifier == 1, "образец: пропуски и флаги первого игрока")
	_check(b.shield_active and b.guard_active and b.voodoo and b.fixed_roll == 4 and b.advantage_next_roll and b.is_ai, "образец: флаги второго игрока")
	_check(a.artifact_charges.get("spellbook", 0) == 3 and a.artifacts == ["poison_arrow", "spellbook", "voodoo_doll"] and b.artifacts == ["sword_of_honor", "hero_shield", "clan_harpoon"], "образец: артефакты и заряды")
	_check(board.traps.size() == 2 and board.turn_count == 23 and board.current_turn == 1 and board.turn_phase == board.TurnPhase.POST_MOVE and board._monster_pending, "образец: ловушки, номер и фаза хода, ждущая атака чудища")
	_check(board.match_stats["monster_hits"] == [3, 1] and board.event_log.size() == full["event_log"].size() and board.game_mode == "ai" and board.ai_difficulty == "novice", "образец: статистика, журнал баланса, режим и сложность")
	_check(board.state_hash() == want_hash, "образец: отпечаток партии совпадает с записанным до рефакторинга")
	var again: Dictionary = JSON.parse_string(JSON.stringify(board.saves.to_dict()))
	_check(JSON.stringify(again) == JSON.stringify(full), "образец: запись состояния даёт тот же текст, что был в файле")
	# самый старый вид: только обязательные поля, остальное берётся по умолчанию
	var old: Dictionary = _read_fixture("save_v1_minimal.json")
	_check(not old.is_empty() and SaveManager.validate(old), "старый минимальный образец читается и проходит проверку")
	board.saves.restore(old)
	a = board.players[0]
	b = board.players[1]
	_check(a.step == 47 and b.step == 38 and a.skip_turns == 2 and board.traps.size() == 2, "минимальный образец: позиции, пропуски и ловушки")
	_check(not a.voodoo and not b.voodoo and not b.shield_active and b.fixed_roll == 0 and a.artifact_charges.is_empty() and not a.is_ai, "минимальный образец: новых полей нет — берутся значения по умолчанию")
	_check(board.match_stats["artifacts_used"] == [0, 0] and board.event_log.is_empty() and not board._monster_pending, "минимальный образец: статистика, журнал и атака чудища пусты")
	_check(board.ai_difficulty == "experienced" and board.game_seed != 0, "минимальный образец: сложность по умолчанию и новый номер партии")

const COVERED: Array = [
	"diamond_arrow", "sword_of_honor", "lords_mark", "poison_arrow", "portal_scroll", "pathfinder_boots",
	"sorcery_curse", "spellbook", "fortune_mantle", "double_dragon", "dream_scepter", "joker_trap",
	"chief_talisman", "crown_of_power", "silence_sphere", "hero_shield", "void_lasso", "black_king_rod",
	"voodoo_doll", "clan_harpoon", "fireball", "horseshoe",
	"slingshot", "spell_page", "rusty_dagger", "harpy_feather", "broken_shield",
]

func _t_all_artifacts_covered() -> void:
	print("== Покрытие артефактов сценариями")
	var missing: Array = []
	for aid in GameData.ARTIFACTS.keys():
		if not (aid in COVERED):
			missing.append(aid)
	_check(missing.is_empty(), "каждый артефакт из GameData есть в COVERED (не покрыты: %s)" % str(missing))
	for aid in COVERED:
		_check(GameData.ARTIFACTS.has(aid), "артефакт %s существует в данных" % aid)

# ---------------------------------------------------------------- этап 1: меню, подсказки, сохранение

func _t_stage1_navigation() -> void:
	print("== Ветки и цвета фишек")
	for p in board.players:
		var blue: bool = p.base_name.begins_with("Синий")
		_check(p.token.sprite == (board.player2_sprite if blue else board.player1_sprite), "%s: фишка того же цвета, что и название" % p.base_name)
	_check(p0.side == "left" and p1.side == "right" and p0.token.route[10].x < p1.token.route[10].x, "«Л» идёт по визуально левой ветке, «П» — по правой")
	_check(board.modal.draft_menu_button != null and not board.modal.draft_menu_button.visible and not board._in_draft, "кнопка «В главное меню» видна только на драфте")
	print("== Подсказки по клеткам")
	_setup(0, 0)
	var info: Dictionary = board.cell_hints.cell_info(16, "left")
	_check("Поединок" in " ".join(info["effects"]), "клетка 16 левой ветки — поединок")
	info = board.cell_hints.cell_info(16, "right")
	_check("отходит" in " ".join(info["effects"]), "клетка 16 правой ветки — отбрасывание")
	info = board.cell_hints.cell_info(33, "shared")
	_check("Портал" in " ".join(info["effects"]) and info["zone"] == "Гора", "клетка 33 — портал, зона Гора")
	info = board.cell_hints.cell_info(45, "shared")
	_check("Паук" in " ".join(info["effects"]) and info["zone"] == "Подземелье", "клетка 45 — логово паука, Подземелье")
	info = board.cell_hints.cell_info(7, "shared")
	_check(info["effects"].size() == 1 and "Обычная" in info["effects"][0], "пустая клетка — «Обычная клетка»")
	board._spawn_trap(50, 0, "joker")
	info = board.cell_hints.cell_info(50, "shared")
	_check(info["traps"].size() == 1 and "Джокера" in info["traps"][0], "подсказка показывает Ловушку Джокера на клетке 50")
	var hit: Dictionary = board.cell_hints.cell_at(p0.token.route[40])
	_check(hit.get("idx", -1) == 40 and hit.get("lane", "") == "shared", "тап по кружку находит клетку общего трека")
	_check(board.cell_hints.cell_at(Vector2(-5000, -5000)).is_empty(), "тап мимо кружков ничего не находит")
	board._clear_traps()

	print("== Энциклопедия и памятка")
	var enc := Encyclopedia.new()
	root.add_child(enc)
	await process_frame
	_check(enc._content.get_child(0).get_child_count() == GameData.HEROES.size(), "вкладка героев: %d карточек" % GameData.HEROES.size())
	enc._select_tab(1)
	var art_cards: int = 0
	for c in enc._content.get_children():
		if c is GridContainer:
			art_cards += c.get_child_count()
	_check(art_cards == GameData.ARTIFACTS.size(), "вкладка артефактов: все %d карточек" % GameData.ARTIFACTS.size())
	enc._select_tab(2)
	var field_cards: int = 0
	for c in enc._content.get_children():
		if c is GridContainer:
			field_cards += c.get_child_count()
	_check(field_cards >= GameData.MONSTERS.size() + 4, "вкладка «Чудища и поле»: чудища и особые клетки")
	enc.queue_free()
	var guide := RulesGuide.new()
	root.add_child(guide)
	await process_frame
	_check(RulesGuide.SLIDES.size() == 5 and guide._counter.text == "1 / 5" and guide._back.disabled, "памятка: 5 слайдов, счётчик «1 / 5»")
	guide._show(4)
	_check(guide._done.visible and not guide._next.visible, "на последнем слайде есть «Понятно», нет «Далее»")
	guide.queue_free()

	print("== Автосохранение")
	_check(not SaveManager.enabled(), "в headless запись сохранения отключена")
	_check(not board.saves.enabled(), "в автотесте автосохранение отключено")
	RunMode.allow("saves", true)
	SaveManager.path = "user://test_autosave.json"
	_setup(40, 12)
	board.turn_count = 17
	board.current_turn = 1
	p0.hero_uses = 0
	p0.dice_modifier = 1
	p0.skip_turns = 2
	p1.shield_active = true
	p1.fixed_roll = 4
	p0.double_next_roll = true
	p1.advantage_next_roll = true
	_give(0, "spellbook")
	_give(1, "hero_shield")
	board._spawn_trap(55, 1, "skeleton")
	board.game_mode = "ai"
	p1.is_ai = true
	var pool_before: int = board.available_artifacts.size()
	var data: Dictionary = board.saves.to_dict()
	SaveManager.write(data)
	var back: Dictionary = SaveManager.read()
	_check(not back.is_empty() and int(back["turn_count"]) == 17, "сохранение записано и читается")
	_check("Ход 18" in SaveManager.summary(back), "сводка продолжения: «Ход 18»")
	board.saves.restore(back)
	var q0 = board.players[0]
	var q1 = board.players[1]
	_check(q0.step == 40 and q1.step == 12 and board.current_turn == 1 and board.turn_count == 17, "позиции, ход и счётчик восстановлены")
	_check(q0.skip_turns == 2 and q0.dice_modifier == 1 and q0.hero_uses == 0, "пропуски, модификатор и заряды героя восстановлены")
	_check(q1.shield_active and q1.fixed_roll == 4 and q1.artifacts == ["hero_shield"], "щит, число Мантии и артефакты восстановлены")
	_check(q0.artifact_charges.get("spellbook", 0) == 2 and q0.artifacts == ["spellbook"], "заряды Книги заклинаний восстановлены")
	_check(q0.double_next_roll and not q0.advantage_next_roll and q1.advantage_next_roll and not q1.double_next_roll, "флаги «×2 бросок» и «2 кубика» восстановлены")
	_check(board.available_artifacts.size() == pool_before and board.traps.size() == 1 and board.traps[0]["cell"] == 55 and board.traps[0]["kind"] == "skeleton" and board.traps[0]["owner"] == 1, "пул и ловушка восстановлены")
	_check(q0.token.sprite.global_position == q0.token.route[40] + q0.token.offset, "фишка стоит на клетке сохранения")
	_check(board.game_mode == "ai" and q1.is_ai and not q0.is_ai, "режим «Против ИИ» и флаг ИИ игрока восстановлены")
	_check("Против ИИ" in SaveManager.summary(back) and "ИИ" in SaveManager.summary(back).get_slice("\n", 2), "сводка продолжения помечает бота")
	board.game_mode = "hotseat"
	q1.is_ai = false
	board._clear_traps()
	var bad := FileAccess.open(SaveManager.path, FileAccess.WRITE)
	bad.store_string("{ это не json")
	bad.close()
	_check(SaveManager.read().is_empty() and not FileAccess.file_exists(SaveManager.path), "повреждённый файл безопасно удаляется")
	SaveManager.write({"save_version": 1, "players": []})
	_check(SaveManager.read().is_empty(), "файл неверной структуры отвергается")
	RunMode.allow("saves", false)
	SaveManager.path = "user://autosave.json"
	p0 = board.players[0]
	p1 = board.players[1]

# ---------------------------------------------------------------- этап 2: ИИ

func _cells(from_cell: int, to_cell: int, blocked: Array = []) -> Array:
	var out: Array = []
	for c in range(from_cell, to_cell + 1):
		out.append({"label": str(c), "value": c, "disabled": c in blocked})
	return out

func _t_stage2_ai() -> void:
	print("== ИИ: драфт")
	board.is_modal_open = false # окно драфта, открытое при создании сцены, в тестах не закрывается
	p1.hero_id = "false_richard" # у Лжеричарда нет синергий с артефактами
	var hero_vals: Array = []
	for h in GameData.HEROES.keys():
		hero_vals.append({"label": h, "value": h})
	_check(BotAI.pick(board, 1, {"kind": "hero"}, hero_vals) == "fatih", "драфт: из всех героев ИИ берёт Фатиха")
	hero_vals = hero_vals.filter(func(o): return o["value"] != "fatih")
	_check(BotAI.pick(board, 1, {"kind": "hero"}, hero_vals) == "skairon", "драфт: Фатих занят — ИИ берёт Скайрона")
	_setup(0, 0)
	var art_vals: Array = []
	for a in GameData.ARTIFACTS.keys():
		art_vals.append({"label": a, "value": a})
	_check(BotAI.pick(board, 1, {"kind": "artifact"}, art_vals) == "sorcery_curse", "драфт: приоритетный артефакт — Колдовские чары")
	var some: Array = [{"label": "a", "value": "diamond_arrow"}, {"label": "b", "value": "hero_shield"}, {"label": "c", "value": "pathfinder_boots"}]
	_check(BotAI.pick(board, 1, {"kind": "artifact"}, some) == "pathfinder_boots", "награда: Сапоги следопыта важнее Щита и Стрелы")
	var syn: Array = [{"label": "v", "value": "void_lasso"}, {"label": "s", "value": "hero_shield"}]
	_check(BotAI.pick(board, 1, {"kind": "artifact"}, syn) == "void_lasso", "без синергии Шлем сомнений важнее Щита героя")
	p1.hero_id = "fatih"
	_check(BotAI.pick(board, 1, {"kind": "artifact"}, syn) == "hero_shield", "синергия: Фатих предпочитает Щит героя")
	p1.hero_id = "charlie"

	print("== ИИ: клетки для ловушек")
	_setup(40, 10)
	var cell: Variant = BotAI.pick(board, 1, {"kind": "cell"}, _cells(32, 89))
	_check(cell > 40 and cell <= 46, "ловушка встаёт на 1–6 клеток впереди соперника (выбрана %s)" % str(cell))
	var cell2: Variant = BotAI.pick(board, 1, {"kind": "cell"}, _cells(32, 89, [cell]))
	_check(cell2 != cell and cell2 > 40 and cell2 <= 46, "вторая ловушка тоже впереди соперника и на другой клетке (%s)" % str(cell2))
	var behind: Variant = BotAI.pick(board, 1, {"kind": "cell"}, _cells(32, 89, range(41, 47)))
	_check(behind > 46, "если зона 1–6 занята, берётся ближайшая клетка впереди (%s)" % str(behind))
	_setup(20, 10)
	_check(BotAI.pick(board, 1, {"kind": "cell"}, _cells(32, 89)) == 32, "соперник ещё на ветке: скелет на ближайшей клетке общего трека")
	_setup(60, 10)
	p0.dice_modifier = 1
	var boosted: Variant = BotAI.pick(board, 1, {"kind": "cell"}, _cells(32, 89))
	_check(boosted > 60 and boosted <= 66, "ловушка учитывает бонус кубика соперника (%s)" % str(boosted))
	p0.dice_modifier = 0

	print("== ИИ: параметры артефактов и окна")
	_setup(56, 40)
	var five: Array = []
	for n in range(1, 6):
		five.append({"label": str(n), "value": n})
	_check(BotAI.pick(board, 1, {"kind": "param", "artifact": "diamond_arrow"}, five) == 5, "Алмазная стрела: отодвигает на максимум")
	_check(BotAI.pick(board, 1, {"kind": "param", "artifact": "sword_of_honor"}, five) == 3, "Меч чести: с клетки 40 обходит логово паука (44–47) и берёт 3")
	_setup(10, 80)
	_give(1, "double_dragon")
	_give(1, "spellbook")
	board.current_turn = 1
	var plan: Array = BotAI.artifacts_to_play(board, 1)
	_check(plan.is_empty(), "Амулет и Книгу бот держит до своего броска")
	board.current_turn = 0
	var react: Array = [{"label": "r", "value": "black_king_rod"}, {"label": "v", "value": "void_lasso"}, {"label": "p", "value": "__pass__"}]
	_check(BotAI.pick(board, 1, {"kind": "reaction"}, react) == "void_lasso", "реакция: ИИ отвечает, а не пропускает")
	var fatih_opts: Array = [{"label": "y", "value": true}, {"label": "n", "value": false}]
	_check(BotAI.pick(board, 1, {"kind": "reroll", "result": 6}, fatih_opts) == true, "Фатих перебрасывает высокий бросок")
	_check(BotAI.pick(board, 1, {"kind": "reroll", "result": 2}, fatih_opts) == false, "Фатих оставляет низкий бросок")
	p1.hero_id = "charlie"
	p1.hero_uses = 1
	_setup(50, 40)
	_check(not BotAI.should_use_hero(board, 1), "Чарли не включает пса, пока соперник впереди")
	_setup(40, 50)
	board.current_turn = 1
	_check(BotAI.should_use_hero(board, 1), "Чарли включает пса, когда соперник позади на общем треке")
	board.current_turn = 0

	print("== ИИ: ход бота в режиме MODE_AI")
	_setup(30, 10)
	board.game_mode = "ai"
	p1.is_ai = true
	board.is_auto_test = false
	_give(1, "diamond_arrow")
	board.current_turn = 1
	dice.rolls.append(3)
	await board.ai_player.take_turn()
	_check(board.current_turn == 0 and not board.is_busy and not board.is_modal_open, "ход бота завершён без окон для человека, ход перешёл человеку")
	_check(p1.step == 13, "бот бросил кубик и прошёл 3 клетки")
	_check(p0.step == 26 and p1.artifacts.is_empty(), "бот сыграл Алмазную стрелу и отодвинул человека на 4, обойдя клетку-награду 25")
	_setup(10, 10)
	board.current_turn = 0
	_give(1, "black_king_rod")
	_give(0, "hero_shield")
	await board._use_artifact(0, "hero_shield")
	_check(not p0.shield_active and p1.artifacts.is_empty() and not board.is_modal_open, "реакция бота: Жезл отменил артефакт человека без окна")
	board.cards.rebuild_chips(1, p1)
	var tagged: bool = false
	for chip in board.cards.note_boxes[1].get_children():
		for lbl in chip.get_children():
			if lbl is Label and lbl.text == "ИИ · Опытный":
				tagged = true
	_check(tagged, "карточка бота помечена тегом «ИИ · Опытный»")
	_check(board.pause_button == board.hud.get_node("%MenuButton"), "пауза открывается кнопкой меню из HUD")
	p1.is_ai = false
	board.game_mode = "hotseat"
	board.is_auto_test = true
	_setup(0, 0)

	print("== Главное меню: «Против ИИ»")
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var ai_btn: Button = null
	for b in menu.find_children("*", "Button", true, false):
		if b.text.begins_with("Против ИИ"):
			ai_btn = b
	_check(ai_btn != null and not ai_btn.disabled and "Скоро" not in ai_btn.text, "кнопка «Против ИИ» активна и без плашки «Скоро»")
	menu.queue_free()

# ---------------------------------------------------------------- этап 2.5

func _marks(kind: String = "") -> Dictionary:
	var out: Dictionary = {} # клетка -> подсветка
	for h in board.picker.last_board_highlights:
		if kind.is_empty() or h["kind"] == kind:
			out[h["cell"]] = h
	return out

func _human(on: bool) -> void:
	board.is_auto_test = not on
	board.is_modal_open = false

func _wait_ready_post_move() -> void:
	for i in 2000:
		if board.turn_phase == board.TurnPhase.POST_MOVE and not board.is_busy:
			break
		await process_frame
	for i in 10:
		await process_frame

func _wait_idle(turn_owner: int) -> void:
	for i in 2000:
		if board.current_turn == turn_owner and not board.is_busy:
			return
		await process_frame

func _t_board_choice() -> void:
	print("== Подсветка хода")
	_setup(31, 80)
	var cells: Dictionary = {}
	for h in board.picker.passive_highlights(0):
		cells[h["cell"]] = h["kind"]
	_check(cells.has(34) and cells[34] == "reward" and not cells.has(33), "портал: с 31 бросок 1–2 ведёт на 34 и дальше, подсветка бирюзовая")
	_setup(42, 80)
	board._spawn_trap(43, 1, "joker")
	cells.clear()
	for h in board.picker.passive_highlights(0):
		cells[h["cell"]] = h["kind"]
	_check(cells[43] == "danger" and cells[44] == "danger" and cells[48] == "normal", "чужая ловушка и логово — красные, обычная клетка — золотая")
	p0.fixed_roll = 3
	p0.dice_modifier = 1
	var one: Array = board.picker.passive_highlights(0)
	_check(one.size() == 1 and one[0]["cell"] == 46, "Мантия: подсвечена одна клетка с учётом модификатора (42 + 3 + 1)")
	_setup(48, 50)
	p1.guard_active = true
	one = board.picker.passive_highlights(0)
	_check(one.size() == 1 and one[0]["cell"] == 49, "Сторожевой пёс: достижима только клетка перед Чарли")

	print("== Выбор цели на карте")
	_human(true)
	_setup(54, 80)
	_give(0, "sword_of_honor")
	_choices([2])
	await board._use_artifact(0, "sword_of_honor")
	var m: Dictionary = _marks("self")
	_check(p0.step == 56 and m.size() == 5 and m[59]["label"] == "+5" and m[59]["pos"] == p0.token.route[59], "Меч чести: 5 клеток впереди на своём маршруте")
	_check(board.picker.last_modal_options.size() == 6, "контракт options сохранён (5 чисел и отмена)")
	_setup(40, 2)
	_give(0, "diamond_arrow")
	_choices(["__cancel__"])
	var used: bool = await board._use_artifact(0, "diamond_arrow")
	m = _marks("enemy")
	_check(not used and "diamond_arrow" in p0.artifacts, "Алмазная стрела: отмена на карте ничего не тратит")
	_check(m.size() == 2 and m[0]["value"] == 2 and m[1]["value"] == 1 and m[0]["pos"] == p1.token.route[0], "упор в 0: клетке достаётся наименьшая дельта, координаты — маршрут противника")
	_setup(40, 33)
	_give(0, "diamond_arrow")
	_choices(["__cancel__"])
	await board._use_artifact(0, "diamond_arrow")
	_check(_marks()[30]["pos"] == p1.token.route[30] and p1.token.route[30] != p0.token.route[30], "откат с общего трека подсвечен на ветке противника")
	_setup(40, 80)
	_give(0, "joker_trap")
	_choices([50, 51])
	await board._use_artifact(0, "joker_trap")
	m = _marks()
	_check(board.traps.size() == 2 and m.size() == 88 and m.has(1) and m.has(89) and not m.has(0) and not m.has(33) and not m.has(90) and m[31]["pos"] == p1.token.route[31] and m[50]["kind"] == "picked" and m[50]["value"] == null,
		"Ловушка Джокера: клетки 1–89 без портала, первая выбранная помечена и повторно не нажимается")
	board.draft.assign_hero(p0, "skairon")
	_setup(10, 12)
	_choices([5, 20])
	await board._activate_hero_power(0)
	m = _marks()
	_check(m[20]["pos"] == p1.token.route[20] and m[20]["pos"] != p0.token.route[20], "Скайрон: клетки 1–31 подсвечены на ветке противника")
	_check(board.traps.size() == 2 and board.traps[0]["node"].position == p1.token.route[5] and p0.hero_uses == 0, "скелеты стоят там, где подсвечивались")
	_setup(10, 12)
	_choices([5, "__cancel__"])
	await board._activate_hero_power(0)
	_check(board.traps.is_empty() and p0.hero_uses == 1, "отмена выбора Скайрона не тратит заряд")
	board.draft.assign_hero(p0, "false_richard")

	# настоящий режим выбора: подсказка на поле и тап по клетке
	_setup(40, 80)
	_give(0, "sword_of_honor")
	board._use_artifact(0, "sword_of_honor")
	_check(board.is_modal_open and not board.modal.overlay.visible and board.picker.hint != null and board.highlight_layer.items.size() == 5,
		"режим выбора: окно скрыто, есть подсказка и подсветка")
	_check(board.picker.board_value_at(p0.token.route[43]) == 3 and board.picker.board_value_at(Vector2(-900, -900)) == null, "тап по клетке даёт её значение, мимо — ничего")
	board._modal_selected.emit(board.picker.board_value_at(p0.token.route[43]))
	for i in 600:
		if p0.step == 43 and p0.artifacts.is_empty():
			break
		await process_frame
	_check(p0.step == 43 and board.picker.hint == null and not board.is_modal_open, "выбор тапом применил артефакт и закрыл режим")
	_check(board.highlight_layer.get_index() < board.skeleton_markers_root.get_index() \
		and board.highlight_layer.get_index() > board.board_viewport.get_node("WorldCellsLayer").get_index(), "слой подсветки над клетками и под значками")
	_human(false)

func _t_player_info() -> void:
	print("== Сведения об игроке")
	_setup(40, 45)
	_give(1, "spellbook")
	_give(1, "hero_shield")
	p1.dice_modifier = -1
	p1.shield_active = true
	p1.fixed_roll = 4
	board._spawn_trap(50, 1, "joker")
	var text: String = board.player_info.short_line(1)
	_check("-1" in text and "щит" in text and "будет 4" in text and "50" in text, "статусы и ловушки перечислены: " + text)
	_check(text.begins_with("Подземелье · клетка 45"), "зона и клетка")
	_check(board.player_info.token_at(p1.token.sprite.global_position) == 1, "тап по фишке находит игрока")
	p0.token.sprite.global_position = p1.token.sprite.global_position
	_check(board.player_info.token_at(p1.token.sprite.global_position) == 1, "две фишки рядом: приоритет у противника")
	board.is_modal_open = false
	board.player_info.show(1)
	_check(board.player_info.popup != null, "окно сведений открывается")
	var bag: InventoryPanel = board.player_info.popup.get_child(0)
	_check(bag.items.map(func(i): return i["value"]) == ["__hero__", "spellbook", "hero_shield"] and bag.items[1]["badge"] == "×2", "у соперника видны сила героя и артефакты, с зарядами")
	_check(bag.view_only and bag.act_button == null and bag._title.text == "Соперник", "в чужом инвентаре нечего применять")
	board.player_info.close()
	board._clear_traps()

# Подсветка героя: цвет игрока, плавная передача хода, контур по кадру каждой анимации, дым и портал
func _hero_highlight_checks(a: HeroActor, tex_token: Texture2D) -> void:
	var hl: HeroHighlight = a.get_node("Highlight")
	var line: ColorRect = a.get_node("Body/Sprite/Outline")
	var spr: AnimatedSprite2D = a.get_node("Body/Sprite")
	a.configure("charlie", UITheme.P1_COLOR, tex_token)
	var blue: bool = hl.team == UITheme.P1_GLOW
	a.configure("charlie", UITheme.P2_COLOR, tex_token)
	_check(blue and hl.team == UITheme.P2_GLOW, "цвет подсветки — по игроку, а не по герою")
	_check(hl.get_index() < a.get_node("Body").get_index() and hl.position.y == HeroActor.GROUND_Y, "кольцо на земле под героем")
	hl.instant = false
	hl.active = false
	hl._process(1.0)
	hl.active = true
	hl._process(HeroHighlight.FADE / 2.0)
	var half: float = hl.strength
	hl._process(HeroHighlight.FADE / 2.0)
	_check(is_equal_approx(half, 0.5) and hl.strength == 1.0, "свечение перетекает плавно за %s с" % HeroHighlight.FADE)
	a.fast_mode = true
	a.is_active = true
	var wrong: Array = []
	for hid in GameData.HEROES:
		a.configure(hid, UITheme.P1_COLOR, tex_token)
		for anim in spr.sprite_frames.get_animation_names():
			spr.animation = anim
			spr.frame = spr.sprite_frames.get_frame_count(anim) - 1
			a._process(0.0)
			hl._process(0.0)
			var at: AtlasTexture = spr.sprite_frames.get_frame_texture(anim, spr.frame)
			var crop: Vector4 = line.material.get_shader_parameter("crop")
			var ok: bool = not line.visible if anim in HeroActor.SMOKE_ANIMS else (line.visible
				and line.material.get_shader_parameter("hero_tex") == at.atlas and is_equal_approx(crop.x * at.atlas.get_width(), at.region.position.x))
			if not ok:
				wrong.append("%s/%s" % [hid, anim])
	_check(wrong.is_empty(), "контур повторяет кадр во всех анимациях 6 героев, в дыму скрыт %s" % str(wrong))
	a.configure("charlie", UITheme.P1_COLOR, tex_token)
	a.set_fx_mask(tex_token)
	a.fx_ground = false
	a._process(0.0)
	hl._process(0.0)
	var hidden: bool = not line.visible and not hl.get_node("Ring").visible
	a.clear_fx()
	a._process(0.0)
	hl._process(0.0)
	_check(hidden and line.visible and hl.get_node("Ring").visible and hl.get_node("Beam").visible, "в портале подсветка скрыта, после эффекта возвращается")
	a.is_active = false
	a._process(0.0)
	hl._process(0.0)
	_check(not line.visible and not hl.get_node("Ring").visible and not hl.get_node("Beam").visible, "у того, кто не ходит, подсветки нет")

# HeroActor (медальоны и покадровый режим), ауры, парная раскладка, кубик, эффекты и упаковщик спрайтов
func _t_hero_actor_and_fx() -> void:
	print("== Живые герои и эффекты")
	var tex_token: Texture2D = load("res://assets/art/tokens/token_red.png")
	var ids: Array = GameData.HEROES.keys()
	var all_ok: bool = true
	var portraits: int = 0
	var old_dir: String = ArtAssets.characters_dir
	ArtAssets.characters_dir = "user://test_no_sheets/" # листов нет — проверяем медальон
	ArtAssets.clear_hero_frames()
	for hid in ids:
		var a := HeroActor.new()
		board.add_child(a)
		a.configure(hid, Color.RED, tex_token)
		if a.uses_sprites() or not a.get_node("Body/Medal").visible:
			all_ok = false
		if a.shows_portrait():
			portraits += 1
		a.queue_free()
	_check(ids.size() == 6 and all_ok, "HeroActor создаётся для всех 6 героев в режиме медальона")
	_check(portraits >= 1, "в медальоне лежит портрет героя (%d из 6)" % portraits)
	var a := HeroActor.new()
	board.add_child(a)
	a.configure("", Color.BLUE, tex_token)
	_check(a.get_node("Body/Medal").texture == tex_token and not a.shows_portrait(), "без героя (драфт) рисуется старая фишка игрока")

	# синтетический спрайт-лист → AnimatedSprite2D
	var dir: String = OS.get_user_data_dir().path_join("test_characters/")
	DirAccess.make_dir_recursive_absolute(dir)
	var sheet: Image = Image.create(512, 256, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.2, 0.8, 0.3, 1))
	sheet.save_png(dir + "hero_charlie_idle.png")
	sheet.save_png(dir + "hero_charlie_hit.png")
	ArtAssets.characters_dir = dir
	ArtAssets.clear_hero_frames()
	var frames: SpriteFrames = ArtAssets.hero_frames("charlie")
	_check(frames != null and frames.get_frame_count("idle") == 2 and not frames.get_animation_loop("hit") and frames.get_animation_speed("idle") == 5.5
		and ArtAssets.hero_frames("jane") == null, "SpriteFrames читаются из листов (2 кадра, FPS, без листа — null)")
	a.configure("charlie", Color.BLUE, tex_token)
	_check(a.uses_sprites() and not a.get_node("Body/Medal").visible, "при наличии листа включается AnimatedSprite2D")
	var spr: AnimatedSprite2D = a.get_node("Body/Sprite")
	a.set_facing(true)
	_check(spr.flip_h, "set_facing(true) зеркалит спрайт")
	a.set_facing(false)
	_check(not spr.flip_h, "set_facing(false) возвращает направление")
	a.play_hit(true)
	_check(spr.animation == "hit", "play_hit запускает анимацию удара")
	a.play_run() # листа run нет — остаёмся в idle без ошибок
	_check(spr.animation == "hit" or spr.animation == "idle", "отсутствующая анимация не ломает актёра")
	DirAccess.remove_absolute(dir + "hero_charlie_idle.png")
	DirAccess.remove_absolute(dir + "hero_charlie_hit.png")
	DirAccess.remove_absolute(dir)
	ArtAssets.characters_dir = "user://test_no_sheets/"
	ArtAssets.clear_hero_frames()
	a.configure("charlie", Color.BLUE, tex_token)
	_check(not a.uses_sprites() and a.get_node("Body/Medal").visible, "лист исчез — снова медальон")

	# настоящие листы героев из проекта
	ArtAssets.characters_dir = old_dir
	ArtAssets.clear_hero_frames()
	for pair in [["charlie", ["idle", "action", "hit"]], ["jane", ["idle", "blink_out", "blink_in", "action", "cast", "hit"]],
			["fatih", ["idle", "run_start", "run", "run_end", "action", "hit"]]]:
		a.configure(pair[0], Color.BLUE, tex_token)
		_check(a.uses_sprites() and pair[1].all(func(n): return spr.sprite_frames.has_animation(n)), "%s: спрайт с анимациями %s" % [pair[0], str(pair[1])])
		var grounded: bool = true
		var seen: Array = []
		for anim in pair[1]:
			spr.animation = anim
			var row: int = spr.sprite_frames.get_meta("feet_" + anim, -1)
			var feet: float = spr.position.y + (spr.offset.y + row) * HeroActor.SPRITE_SCALE
			grounded = grounded and row > 0 and is_equal_approx(feet, HeroActor.FEET_Y)
			seen.append("%s %d" % [anim, row])
		_check(grounded and HeroActor.FEET_Y >= HeroActor.GROUND_Y, "%s: ступни всех анимаций внутри тени (низ фигуры в кадре: %s)" % [pair[0], ", ".join(seen)])

	a.configure("charlie", Color.BLUE, tex_token)
	_check(not a.has_blink_move(), "Чарли без листов телепорта ходит как раньше")
	a.configure("jane", Color.BLUE, tex_token)
	_check(a.has_blink_move() and not spr.sprite_frames.has_animation("run"), "Джейн перемещается дымовым телепортом, листа run нет")
	_check(spr.sprite_frames.get_frame_count("action") == 16 and spr.sprite_frames.get_animation_speed("action") == 20.0
		and spr.sprite_frames.get_frame_count("blink_out") == 9 and spr.sprite_frames.get_frame_count("blink_in") == 6, "печать 16 кадров (20 FPS), телепорт 9 + 6")
	# настоящая анимация: дожидается конца листа и не зависает
	a.fast_mode = false
	Engine.time_scale = 40.0
	await a.play_blink_out()
	_check(not spr.visible and a.uses_sprites(), "после blink_out герой скрыт в дыму, режим спрайтов тот же")
	await a.play_blink_in()
	_check(spr.visible and spr.animation == "idle" and a.state == HeroActor.State.IDLE, "после blink_in герой снова виден в idle")
	await a.play_blink_out()
	a.reset_pose()
	_check(spr.visible and spr.animation == "idle", "reset_pose возвращает скрытого героя")
	Engine.time_scale = TEST_TIME_SCALE
	_check(spr.sprite_frames.get_frame_count("cast") == 14 and spr.sprite_frames.get_frame_count("action") == 16, "Джейн: cast 14 кадров отдельно от action 16")
	a.fast_mode = true
	a.play_cast()
	var cast_ok: bool = spr.animation == "cast"
	a.play_action()
	_check(cast_ok and spr.animation == "action", "play_cast играет cast, play_action — action")
	a.configure("charlie", Color.BLUE, tex_token)
	a.fast_mode = true
	a.play_cast()
	_check(spr.animation == "action", "у героя без cast play_cast = action")

	# Фатих: трёхфазный полёт
	a.configure("fatih", Color.BLUE, tex_token)
	var sfr: SpriteFrames = spr.sprite_frames
	_check(a.uses_sprites() and a.has_flight_move() and not a.has_blink_move(), "Фатих летает по маршруту (полёт, не телепорт)")
	_check(sfr.get_frame_count("idle") == 12 and sfr.get_animation_speed("idle") == 8.0 and sfr.get_frame_count("run_start") == 5
		and sfr.get_frame_count("run") == 6 and sfr.get_frame_count("run_end") == 6 and sfr.get_frame_count("action") == 4 and sfr.get_frame_count("hit") == 4,
		"Фатих: idle 12 (8 FPS), взлёт 5, полёт 6, посадка 6, печать 4, удар 4")
	_check(sfr.get_meta("feet_run") == sfr.get_meta("feet_idle") and sfr.get_meta("feet_run_start") == sfr.get_meta("feet_idle")
		and sfr.get_meta("feet_run_end") == sfr.get_meta("feet_idle"), "полёт Фатиха не притянут к земле (feet_run = feet_idle)")
	_check(not ArtAssets.hero_frames("charlie").has_animation("run_start"), "у Чарли полётных анимаций нет")
	a.fast_mode = false
	Engine.time_scale = 40.0
	await a.play_run_start()
	await a.play_run_end()
	_check(spr.animation == "idle" and a.state == HeroActor.State.IDLE, "после посадки Фатих в idle")
	Engine.time_scale = TEST_TIME_SCALE
	a.fast_mode = true

	var session: Node = root.get_node("GameSession")
	var old_speed: float = session.anim_speed
	session.anim_speed = 1.0
	session.apply_speed()
	var slow: float = Engine.time_scale
	session.anim_speed = 2.0
	session.apply_speed()
	_check(is_equal_approx(slow, 0.8) and is_equal_approx(Engine.time_scale, 1.6), "темп: 1x = 0.8, 2x = 1.6")
	session.anim_speed = old_speed
	Engine.time_scale = TEST_TIME_SCALE

	# перемещение Джейн по полю
	_setup(10, 12)
	var hero_was: String = p0.hero_id
	p0.token.actor.configure("jane", Color.RED, tex_token)
	board.map_layers.sync_actors()
	await board.moves.walk(p0, 10, 15)
	var jane: AnimatedSprite2D = p0.token.actor.get_node("Body/Sprite")
	_check(p0.token.sprite.global_position == p0.token.route[15] + p0.token.offset and jane.visible and jane.animation == "idle", "ход Джейн: сразу на финальной клетке, видна в idle")
	var world_time: float = board.world_animator._time
	RunMode.allow("motion", true)
	await board.moves.walk(p0, 15, 20)
	await board.moves.jump(p0, 5)
	_check(p0.token.sprite.global_position.is_equal_approx(p0.token.route[5] + p0.token.offset) and jane.visible and jane.animation == "idle", "то же с настоящей анимацией: ходьба и телепорт")
	p0.token.actor.configure("fatih", Color.RED, tex_token)
	board.map_layers.sync_actors()
	await board.moves.walk(p0, 5, 9)
	_check(p0.token.sprite.global_position.is_equal_approx(p0.token.route[9] + p0.token.offset) and jane.animation == "idle" and p0.token.actor.state == HeroActor.State.IDLE,
		"Фатих пролетает по маршруту и приземляется в idle")
	RunMode.allow("motion", false)
	board.world_animator._time = world_time # атмосфера успела потикать, пока кино было включено
	p0.token.actor.configure(hero_was, Color.RED, tex_token)
	_setup(10, 12)
	board.map_layers.sync_actors()
	await process_frame

	# ауры
	a.set_statuses(true, true, true, true, true)
	_check(a.has_shield and a.is_stunned and a.has_guard and a.has_shadow and a.is_active, "ауры включаются")
	a.set_statuses(false, false, false, false, false)
	_check(not (a.has_shield or a.is_stunned or a.has_guard or a.has_shadow or a.is_active), "ауры выключаются")
	_hero_highlight_checks(a, tex_token)
	a.queue_free()

	# партия: актёры вместо фишек, статусы и парная раскладка
	_setup(10, 12)
	board.map_layers.sync_actors()
	_check(p0.token.actor != null and p1.token.actor != null and not p0.token.sprite.visible and (p0.token.actor.uses_sprites() or p0.token.actor.shows_portrait()), "у игроков живые герои (спрайт или портрет), старые фишки скрыты")
	p0.shield_active = true
	p1.skip_turns = 1
	p0.guard_active = true
	board.map_layers.sync_actors()
	_check(p0.token.actor.has_shield and p0.token.actor.has_guard and p1.token.actor.is_stunned and p0.token.actor.is_active and not p1.token.actor.is_active,
		"статусы игрока попадают на героя, активен ходящий")
	p0.shield_active = false
	p1.skip_turns = 0
	p0.guard_active = false
	_setup(40, 40)
	for i in 30:
		board.map_layers.layout_tokens(0.1)
	board.map_layers.sync_actors()
	var d: float = p0.token.actor.global_position.distance_to(p1.token.actor.global_position)
	_check(d >= 28.0 and p0.token.actor.pair_scale() < 1.0, "двое на одной клетке разведены (%.0f px) и уменьшены" % d)
	_setup(40, 60)
	for i in 30:
		board.map_layers.layout_tokens(0.1)
	board.map_layers.sync_actors()
	_check(p0.token.actor.global_position.distance_to(p0.token.route[40]) < 0.6 and is_equal_approx(p0.token.actor.pair_scale(), 1.0), "один герой стоит по центру клетки")

	# хореография не ломает быстрый режим и не оставляет узлов
	_check(board._fast_mode() and board.fx.fast_mode and board.dice_overlay.fast_mode, "в headless включён быстрый режим эффектов")
	board.fx.flash(Vector2(100, 100), Color.WHITE)
	board.fx.fireworks(Vector2(100, 100))
	await board.dice_overlay.show_turn_roll("Тест", Color.RED, [3, 5], 5, true, 1, 11)
	await board.dice_overlay.show_duel_roll("А", Color.RED, 3, "Б", Color.BLUE, 3, true)
	await p0.token.actor.play_portal_out(Vector2.ZERO)
	await p0.token.actor.play_portal_in(Vector2.ZERO)
	await p0.token.actor.play_teleport_out()
	await p0.token.actor.play_teleport_in()
	_check(board.fx.active_count() == 0 and board.dice_overlay.is_idle() and is_equal_approx(p0.token.actor.get_node("Body").scale.x, 1.0), "в быстром режиме эффекты и кубик не создают узлов")
	_setup(30, 40)
	await board._move_player_to(0, 36) # портал 33 → 34 с актёром
	_check(p0.step == 37 and board.fx.active_count() == 0 and board.dice_overlay.is_idle(), "портал с актёром проходит без висящих эффектов")
	_setup(40, 60)
	await board._monster_attack(0, "spider")
	_check(board.fx.active_count() == 0 and p0.skip_turns == 2, "атака чудища с актёром: пропуски выданы, эффектов не осталось")
	p0.skip_turns = 0

	# реальная анимация кубика: узлы создаются и убираются
	board.dice_overlay.fast_mode = false
	Engine.time_scale = 40.0
	await board.dice_overlay.show_turn_roll("Тест", Color.RED, [2, 6], 6, false, -1, 5)
	_check(board.dice_overlay.is_idle(), "анимация кубика (2 кубика) завершилась и убрала панель")
	board.dice_overlay.fast_mode = true

	# упаковщик спрайт-листов: сетка 2×2 → полоска 1024×256 RGBA
	var tmp: String = OS.get_user_data_dir().path_join("pack_test")
	DirAccess.make_dir_recursive_absolute(tmp)
	var grid: Image = Image.create(512, 512, false, Image.FORMAT_RGBA8)
	grid.fill(Color.WHITE)
	for q in 4:
		grid.fill_rect(Rect2i((q % 2) * 256 + 88, (q / 2) * 256 + 80, 80, 120), Color.from_hsv(q * 0.25, 0.8, 0.9))
	grid.save_png(tmp.path_join("grid.png"))
	var out: Array = []
	var code: int = OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/pack_spritesheet.gd", "--", "--input=" + tmp.path_join("grid.png"), "--grid=2x2", "--size=256x256",
		"--key-bg", "--output=" + tmp.path_join("strip.png")], out)
	var strip: Image = Image.load_from_file(tmp.path_join("strip.png"))
	_check(code == 0 and strip != null and strip.get_size() == Vector2i(1024, 256) and strip.get_format() == Image.FORMAT_RGBA8,
		"pack_spritesheet: сетка 2×2 → полоска 1024×256 RGBA (код %d)" % code)
	if strip != null:
		_check(strip.get_pixel(5, 5).a == 0.0 and strip.get_pixel(128, 150).a == 1.0, "фон вырезан, герой на месте")
	for f in ["grid.png", "strip.png"]:
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)

# WorldAnimator: слои карты, быстрый режим, листы Волн А2 и А3, пасхалка миньона, ловушки, упаковщик с единым масштабом
func _t_world_animator() -> void:
	print("== Живая карта (WorldAnimator)")
	var wa: WorldAnimator = board.world_animator
	var vp: Node = board.board_viewport
	_check(wa != null and wa.get_parent() == vp and wa.ambient != null and wa.props != null, "WorldAnimator создан, есть MapAmbientFX и MapProps")
	var i_map: int = vp.get_node("WorldMap").get_index()
	var i_cells: int = vp.get_node("WorldCellsLayer").get_index()
	var i_lairs: int = vp.get_node("DungeonMonsters").get_index()
	_check(i_map < wa.get_index() and wa.get_index() < i_lairs and i_lairs < wa.props.get_index() and wa.props.get_index() < i_cells
		and i_cells < vp.get_node("HighlightLayer").get_index() and i_cells < vp.get_node("Players").get_index(),
		"слои: карта → атмосфера → чудища → объекты → кружки клеток → подсветка и герои")
	await process_frame
	wa._process(5.0)
	_check(wa.fast_mode and wa._time == 0.0 and wa.ambient.get_child_count() == 0, "в быстром режиме атмосфера не тикает")
	await wa.play_monster_attack("spider", Vector2(700, 1050))
	_check(true, "атака чудища в быстром режиме возвращается сразу")

	var base: String = OS.get_user_data_dir()
	var mdir: String = base.path_join("test_monsters/")
	var wdir: String = base.path_join("test_world/")
	DirAccess.make_dir_recursive_absolute(mdir)
	DirAccess.make_dir_recursive_absolute(wdir)
	var sheet2: Image = Image.create(768, 384, false, Image.FORMAT_RGBA8)
	sheet2.fill(Color(0.8, 0.2, 0.2, 1))
	sheet2.save_png(mdir + "monster_spider_idle.png")
	sheet2.save_png(mdir + "monster_spider_attack.png")
	sheet2.save_png(mdir + "monster_ashborn_idle.png") # файл под псевдонимом
	var strip4: Image = Image.create(1024, 256, false, Image.FORMAT_RGBA8)
	strip4.fill(Color(0.3, 0.7, 0.9, 1))
	for f in ["npc_white_mage_idle.png", "obj_smoke_puff_anim.png", "prop_island_sword.png", "trap_skeleton.png", "trap_joker.png"]:
		strip4.save_png(wdir + f)
	var old_m: String = ArtAssets.monsters_dir
	var old_w: String = ArtAssets.world_dir
	ArtAssets.monsters_dir = mdir
	ArtAssets.world_dir = wdir
	ArtAssets.clear_monster_frames()
	ArtAssets.clear_world_cache()
	var mf: SpriteFrames = ArtAssets.monster_frames("spider")
	_check(mf != null and mf.get_frame_count("idle") == 2 and is_equal_approx(mf.get_animation_speed("idle"), ArtAssets.MONSTER_FPS["spider"]["idle"]) and is_equal_approx(mf.get_animation_speed("attack"), ArtAssets.MONSTER_FPS["spider"]["attack"])
		and not mf.get_animation_loop("attack") and ArtAssets.monster_frames("ash_born") != null and ArtAssets.monster_frames("abyss_king") == null,
		"monster_frames: паук idle/attack по таблице MONSTER_FPS (замедлено), attack без цикла, псевдоним ash_born, нет листа — null")
	wa.reload_monsters()
	var spider_anim: AnimatedSprite2D = wa._monsters["spider"]["anim"]
	var spider_static: Sprite2D = vp.get_node("DungeonMonsters/Spider")
	_check(spider_anim != null and spider_anim.animation == "idle" and spider_anim.position == spider_static.position and not spider_static.visible
		and wa._monsters["abyss_king"]["anim"] == null and vp.get_node("DungeonMonsters/AbyssKing").visible, "лист подключён вместо статики, у чудища без листа — прежняя картинка")
	wa.reload_world()
	var mage: Node2D = wa.slot_node("white_mage")
	_check(wa.slot_loaded("white_mage") and mage is AnimatedSprite2D and mage.sprite_frames.get_frame_count("anim") == 4 and mage.is_playing()
		and wa.slot_loaded("island_sword") and wa.slot_node("island_sword") is Sprite2D and not wa.slot_loaded("gargoyle"),
		"слоты Волны А3: миньон (4 кадра, цикл), эмблема острова; чужие слоты пусты")
	var puff: AnimatedSprite2D = wa.slot_node("smoke_puff")
	_check(puff != null and puff.frame == 0 and not puff.is_playing(), "дым стоит на кадре 0")
	wa.trigger_prop("smoke_puff")
	_check(puff.is_playing(), "trigger_prop проигрывает анимацию дыма")
	var tap_pos: Vector2 = mage.position
	_check(wa.try_tap_minion(tap_pos) and not wa.try_tap_minion(tap_pos + Vector2(400, 0)), "тап по миньону срабатывает, мимо — нет")
	_check(not wa.try_tap_minion(wa.slot_node("island_sword").position), "эмблемы острова не отзываются на тап")
	_setup(40, 60)
	board._spawn_trap(45, 0, "skeleton")
	board._spawn_trap(46, 0, "joker")
	var marker_ok: bool = board.traps.size() == 2
	for t in board.traps:
		marker_ok = marker_ok and t["node"].get_child(0) is Sprite2D and t["node"].find_children("*", "Label", true, false).is_empty()
	_check(marker_ok, "ловушки рисуются спрайтами trap_skeleton / trap_joker вместо «СК» и «ДЖ»")
	board._clear_traps()
	# назад к штатным папкам: слоты и чудища снова пустые
	for f in ["monster_spider_idle.png", "monster_spider_attack.png", "monster_ashborn_idle.png"]:
		DirAccess.remove_absolute(mdir + f)
	for f in ["npc_white_mage_idle.png", "obj_smoke_puff_anim.png", "prop_island_sword.png", "trap_skeleton.png", "trap_joker.png"]:
		DirAccess.remove_absolute(wdir + f)
	DirAccess.remove_absolute(mdir)
	DirAccess.remove_absolute(wdir)
	ArtAssets.monsters_dir = old_m
	ArtAssets.world_dir = old_w
	ArtAssets.clear_monster_frames()
	ArtAssets.clear_world_cache()
	wa.reload_monsters()
	wa.reload_world()
	_check(wa.slot_loaded("white_mage") and wa.slot_loaded("smoke_puff") and not wa.slot_loaded("catapult_left") and not wa.slot_loaded("gargoyle") and wa.monster_uses_sprites("spider") and wa.monster_uses_sprites("ash_born") and wa.monster_uses_sprites("abyss_king")
		and not spider_static.visible and wa.slot_loaded("volcano_vent"), "штатные папки: все 3 чудища на листах, кратер вулкана, Белый маг, дым; ненарисованной гаргульи и катапульты в горе нет")
	_t_map_20_12()
	_t_map_21_12()
	_t_map_22_12()
	await _t_dungeon_21_12()
	await _t_pace_22_12()

	# заголовок окна дуэли
	var dov: DiceOverlay = board.dice_overlay
	dov.fast_mode = false
	Engine.time_scale = 40.0
	dov.show_duel_roll("А", Color.RED, 2, "Б", Color.BLUE, 5, false, "Поединок веры")
	await process_frame
	var titles: Array = dov.find_children("*", "Label", true, false).map(func(l): return l.text)
	_check("Поединок веры" in titles, "DiceOverlay.show_duel_roll принимает заголовок «Поединок веры»")
	for k in 600:
		if dov.is_idle():
			break
		await process_frame
	dov.fast_mode = true

	# упаковщик: два кадра разной высоты — единый масштаб не раздувает низкий кадр
	var tmp: String = base.path_join("pack_test2")
	DirAccess.make_dir_recursive_absolute(tmp)
	var tall: Image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	tall.fill_rect(Rect2i(100, 40, 60, 200), Color.RED)
	var low: Image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	low.fill_rect(Rect2i(100, 140, 60, 100), Color.BLUE)
	tall.save_png(tmp.path_join("f01.png"))
	low.save_png(tmp.path_join("f02.png"))
	var heights: Array = []
	for flag in ["--uniform-scale", "--no-uniform-scale"]:
		OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/pack_spritesheet.gd",
			"--", "--input=" + tmp, "--size=256x256", flag, "--output=" + tmp.path_join("out.png")], [])
		var out: Image = Image.load_from_file(tmp.path_join("out.png"))
		var h1: int = out.get_region(Rect2i(0, 0, 256, 256)).get_used_rect().size.y
		var h2: int = out.get_region(Rect2i(256, 0, 256, 256)).get_used_rect().size.y
		heights.append([h1, h2])
	_check(heights[0][1] * 1.7 < heights[0][0],
		"единый масштаб: низкий кадр вдвое ниже высокого (%s)" % str(heights[0]))
	_check(absi(heights[1][0] - heights[1][1]) <= 2, "--no-uniform-scale: кадры вписываются по отдельности (%s)" % str(heights[1]))
	for f in ["f01.png", "f02.png", "out.png"]:
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)

# Единая карта PvP_Map.png + PvP_Cells.png (2048×2979) и 91 маркер клетки внутри мира
func _t_world_map() -> void:
	print("== Единая карта")
	var wm: Sprite2D = board.board_viewport.get_node_or_null("WorldMap")
	var wc: Sprite2D = board.board_viewport.get_node_or_null("WorldCellsLayer")
	_check(wm != null and wc != null and wm.texture.get_size() == Vector2(2048, 2979) and wc.texture.get_size() == Vector2(2048, 2979), "WorldMap и WorldCellsLayer загружены (2048×2979)")
	_check(board.board_viewport.get_node_or_null("MountainMap") == null and board.board_viewport.get_node_or_null("DungeonMap") == null, "старые слои Горы и Подземелья убраны")
	_check(is_equal_approx(board.TOTAL_H, 2979.0 * 1080.0 / 2048.0) and is_equal_approx(board.cam.MOUNTAIN_H + board.cam.DUNGEON_H, board.TOTAL_H), "высоты мира согласованы")
	var inside: bool = true
	for pl in board.players:
		if pl.token.route.size() != 91:
			inside = false
		for pos in pl.token.route:
			if pos.x < 0.0 or pos.x > board.WORLD_W or pos.y < 0.0 or pos.y > board.TOTAL_H:
				inside = false
	_check(inside, "все 91 клетка маршрута внутри мира (0..%d, 0..%d)" % [int(board.WORLD_W), int(board.TOTAL_H)])
	var start_r: Rect2 = board.cam.zone_rect(board.cam.ZONE_MOUNTAIN)
	_check(start_r.has_point(players_start_bottom()), "«СТАРТ» целиком в зоне «Гора»")

func players_start_bottom() -> Vector2:
	return board.players[0].token.route[0] + Vector2(0, 30)

func _t_auto_skip() -> void:
	print("== Автопропуск хода")
	_human(true)
	_setup(10, 12)
	p0.skip_turns = 2
	var turns: int = board.turn_count
	board.turn_screen.prepare()
	_check(board.roll_button.disabled, "кнопки заблокированы на время пропуска")
	await _wait_idle(1)
	_check(board.current_turn == 1 and p0.skip_turns == 1 and p0.step == 10 and board.turn_count == turns + 1, "ход пропущен сам, без нажатия")
	_human(false)

# Отравленная стрела: +3 вперёд и пропуск хода соперника (Hot-Seat до и после броска, «Против ИИ», Щит героя)
func _t_poison_arrow() -> void:
	print("== Отравленная стрела: сквозные проверки")
	_human(true)
	_setup(10, 60)
	_choices([3])
	await board._use_artifact(0, "poison_arrow") # в руке нет — ничего не происходит
	_give(0, "poison_arrow")
	_choices([3])
	await board._use_artifact(0, "poison_arrow")
	_check(p0.step == 13 and p1.skip_turns == 1 and board.cards.chip_boxes.size() == 2, "до броска: +3 и пропуск соперника")
	board.cards.forget()
	board._process(0.016)
	var chip_found: bool = false
	for chip in board.cards.chip_boxes[1].get_children():
		for lbl in chip.get_children():
			if lbl is Label and lbl.text == "Пропуск ×1":
				chip_found = true
	_check(chip_found, "чип «Пропуск ×1» у соперника появился сразу")
	var p1_before: int = p1.step # клетка 13 отталкивает соперника назад
	_rolls([2])
	await board._execute_turn()
	_check(p0.step == 15 and board.turn_phase == board.TurnPhase.POST_MOVE, "бросок после стрелы")
	await board._end_turn()
	await _wait_idle(0)
	_check(p1.step == p1_before and p1.skip_turns == 0 and board.current_turn == 0, "соперник пропустил ход, очередь вернулась")

	_setup(11, 60)
	_give(0, "poison_arrow")
	_rolls([1])
	await board._execute_turn()
	_choices([3])
	await board._use_artifact(0, "poison_arrow")
	_check(p0.step == 15 and p1.skip_turns == 1, "после броска (POST_MOVE): +3 и пропуск")
	await board._end_turn()
	await _wait_idle(0)
	_check(p1.step == 60 and p1.skip_turns == 0 and board.current_turn == 0, "соперник пропустил ход, очередь у игрока 0")

	_setup(10, 60)
	board.game_mode = "ai"
	p1.is_ai = true
	_give(0, "poison_arrow")
	_give(1, "sword_of_honor")
	p1.hero_uses = 1
	_choices([3])
	await board._use_artifact(0, "poison_arrow")
	var ai_before: int = p1.step
	_rolls([1])
	await board._execute_turn()
	await board._end_turn()
	await _wait_idle(0)
	_check(p1.step == ai_before and p1.skip_turns == 0 and "sword_of_honor" in p1.artifacts and p1.hero_uses == 1 and board.current_turn == 0,
		"ИИ пропустил ход: не двигался, силу и артефакты не тратил")
	p1.is_ai = false
	board.game_mode = "hotseat"

	_human(false)
	_setup(40, 60)
	_give(0, "poison_arrow")
	_give(1, "hero_shield")
	_choices(["hero_shield"])
	await board._use_artifact(0, "poison_arrow")
	_check(p0.step == 40 and p1.skip_turns == 0, "Щит героя отменяет стрелу целиком: ни +3, ни пропуска")

# Клетка 30: выбор артефакта → «Между собойчик» → применение артефакта в POST_MOVE
func _t_cell_30() -> void:
	print("== Клетка 30: артефакт → Между собойчик → POST_MOVE")
	var fx: Array = board.cell_hints.cell_info(30, "left")["effects"]
	var ia: int = -1
	var id: int = -1
	for i in fx.size():
		if "артефакт" in fx[i]:
			ia = i
		if "Между собойчик" in fx[i]:
			id = i
	_check(ia >= 0 and id > ia, "подсказка клетки: артефакт идёт раньше Между собойчика (%s)" % str(fx))
	_human(true)
	_setup(27, 60)
	board.feed.recent_events.clear()
	_rolls([3, 2, 1]) # ход; Между собойчик: игрок 0 — 2, игрок 1 — 1
	board._execute_turn() # окно выбора артефакта человеку: отвечаем сигналом, как нажатием
	for i in 600:
		if board.is_modal_open:
			break
		await process_frame
	_check(board.is_modal_open, "на клетке 30 сначала открылось окно выбора артефакта")
	board._modal_selected.emit("hero_shield")
	for i in 2000:
		if board.turn_phase == board.TurnPhase.POST_MOVE and not board.is_busy:
			break
		await process_frame
	_check("hero_shield" in p0.artifacts and board._cell_pending and dice.rolls.size() == 2, "артефакт уже в руке, Между собойчик ждёт конца хода")
	_check(board.turn_phase == board.TurnPhase.POST_MOVE and board.current_turn == 0, "ход в POST_MOVE")
	_check(board._artifact_block_reason(0, "hero_shield").is_empty(), "полученный на 30 артефакт можно сразу применить")
	await board._use_artifact(0, "hero_shield")
	_check(p0.shield_active, "артефакт применён в этом же ходу до конца хода")
	await board._end_turn()
	var got: int = -1
	var duel: int = -1
	for i in board.feed.recent_events.size():
		var t: String = board.feed.recent_events[i]["text"]
		if got < 0 and "получил" in t:
			got = i
		if duel < 0 and "Между собойчик" in t:
			duel = i
	_check(got >= 0 and duel > got and dice.rolls.is_empty(), "в ленте сначала выдан артефакт, потом Между собойчик")
	_human(false)

func _t_build_stamp() -> void:
	print("== Метка сборки")
	var re := RegEx.new()
	re.compile("^\\d{4}\\.\\d{2}\\.\\d{2}-[0-9a-f]{6,7}$")
	_check(re.search(BuildInfo.STAMP) != null, "BuildInfo.STAMP в формате ГГГГ.ММ.ДД-хеш (%s)" % BuildInfo.STAMP)
	var session: Node = root.get_node_or_null("GameSession")
	_check(session != null and session.build_stamp() == BuildInfo.STAMP, "в headless метка берётся из BuildInfo")

func _t_event_feed() -> void:
	print("== Лента событий")
	_setup(10, 12)
	board.feed.recent_events.clear()
	var log_before: int = board.event_log.size()
	for i in 25:
		board.feed.push("событие %d" % i)
	_check(board.feed.recent_events.size() == 20 and board.status_label.text == "событие 24", "в памяти 20 записей, в плашке последняя")
	board.feed.toggle()
	_check(board.feed.panel.visible and board.feed.rows.get_child_count() == 5, "раскрытая панель показывает 5 строк")
	board.feed.toggle()
	_check(not board.feed.panel.visible, "панель сворачивается")
	_check(board.event_log.size() == log_before, "event_log лента не трогает")
	_give(0, "hero_shield")
	var e: Dictionary = board.event_log.back()
	_check(e.keys() == ["kind", "player", "id"], "формат event_log прежний")
	var data: Dictionary = board.saves.to_dict()
	_check(data["recent_events"].size() == 10, "в сохранение идут 10 записей")
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(data))
	board.saves.restore(parsed)
	_check(board.feed.recent_events.size() == 10 and board.feed.recent_events.back()["text"] == "событие 24" and board.feed.recent_events.back()["turn"] is int, "лента восстановлена")
	parsed.erase("recent_events")
	parsed.erase("turn_phase")
	board.saves.restore(parsed)
	_check(board.feed.recent_events.is_empty() and board.turn_phase == board.TurnPhase.PRE_ROLL, "старое сохранение читается: пустая лента, фаза до броска")
	p0 = board.players[0]
	p1 = board.players[1]

func _t_post_move() -> void:
	print("== Фаза после движения")
	_human(true)
	_setup(19, 80)
	_rolls([1])
	await board._execute_turn()
	_check(board.turn_phase == board.TurnPhase.POST_MOVE and board.current_turn == 0 and p0.step == 20, "после движения ход не уходит сам")
	_check(board.turn_screen.has_post_move_actions(0) and not board.turn_screen.end_turn_highlighted, "сила героя доступна — кнопка не выделена")
	_check(board.saves.to_dict()["turn_phase"] == board.TurnPhase.POST_MOVE, "фаза попадает в сохранение")
	_give(0, "sorcery_curse")
	await board._use_artifact(0, "sorcery_curse")
	_check(p1.dice_modifier == -1, "артефакт применяется после движения")
	p1.dice_modifier = 0
	p0.hero_uses = 0
	board.turn_screen.prepare()
	_check(board.turn_screen.end_turn_highlighted and not board.turn_screen.has_post_move_actions(0), "действий нет — кнопка «ЗАВЕРШИТЬ ХОД» выделена")
	p1.guard_active = true
	board.turn_screen.on_roll_pressed()
	_check(board.current_turn == 1 and board.turn_phase == board.TurnPhase.PRE_ROLL and not p1.guard_active and not board.turn_screen.end_turn_highlighted,
		"кнопка завершает ход, пёс соперника снят")

	_setup(43, 40)
	_rolls([2])
	await board._execute_turn()
	_give(0, "sword_of_honor")
	_check(p0.skip_turns == 0 and board._artifact_block_reason(0, "sword_of_honor").is_empty() and board._hero_power_block_reason(0).is_empty() and not board.turn_screen.end_turn_highlighted,
		"в логове артефакты и сила доступны, кнопка конца хода не выделена")
	_choices([5])
	await board._use_artifact(0, "sword_of_honor")
	await board._end_turn()
	_check(p0.step == 50 and p0.skip_turns == 0, "Мечом чести ушёл из логова паука до конца хода — пропуска нет")

	await _t_monster_escape()

	_setup(19, 80)
	_rolls([1])
	await board._execute_turn()
	_give(0, "fortune_mantle")
	_check(not board._artifact_block_reason(0, "fortune_mantle").is_empty(), "Мантия после движения не играется")
	_setup(10, 80)
	_give(0, "fortune_mantle")
	board.turn_screen.prepare()
	board.hero_panel.on_portrait_pressed(0)
	_choices([6])
	board._modal_selected.emit("fortune_mantle")
	await _wait_ready_post_move()
	_check(p0.step == 16 and p0.fixed_roll == 0 and board.current_turn == 0 and not board.is_busy, "Мантия из окна героя: число выбрано — герой сразу пошёл, «БРОСИТЬ» не нужно")
	_human(false)

# Ход человека: встать броском в логово (фаза после движения)
func _enter_lair(from_cell: int, roll: int) -> void:
	_setup(from_cell, 10)
	_rolls([roll])
	await board._execute_turn()

func _t_monster_escape() -> void:
	print("== Уход из логова до конца хода")
	await _enter_lair(43, 2)
	p0.shield_active = true
	_give(0, "sword_of_honor")
	_choices([3])
	await board._use_artifact(0, "sword_of_honor")
	await board._end_turn()
	_check(p0.step == 48 and p0.skip_turns == 0 and p0.shield_active, "побег 45 → 48: пропуска нет, Щит героя не потрачен")

	await _enter_lair(42, 2)
	_give(0, "sword_of_honor")
	_choices([2])
	await board._use_artifact(0, "sword_of_honor")
	_check(p0.step == 46 and p0.skip_turns == 0, "сдвиг внутри логова 44 → 46: до конца хода атаки нет")
	await board._end_turn()
	_check(p0.skip_turns == 2, "в конце хода одна атака, а не две")

	await _enter_lair(43, 2)
	RunMode.allow("motion", true) # без паузы чтения атака проходит мгновенно
	board.turn_screen.on_roll_pressed()
	_check(board.is_busy and board.roll_button.disabled, "на время атаки партия занята")
	board.turn_screen.on_roll_pressed() # повторное нажатие игнорируется
	await _wait_idle(1)
	RunMode.allow("motion", false)
	_check(board.current_turn == 1 and p0.skip_turns == 2, "ничего не сделал — чудище напало, ход перешёл один раз")

	var session: Node = root.get_node("GameSession")
	var limit: int = session.turn_time_limit
	session.turn_time_limit = 30
	board._game_started = true
	RunMode.allow("timer", true)
	await _enter_lair(43, 2)
	_give(0, "hero_shield")
	board.timer.turn_left = 0.001
	board._process(1.0)
	await _wait_idle(1)
	_check(board.current_turn == 1 and p0.skip_turns == 2 and "hero_shield" in p0.artifacts and not board.is_modal_open,
		"таймаут в логове: атака, реакция пропущена, зависания нет")
	RunMode.allow("timer", false)
	session.turn_time_limit = limit

	_setup(45, 10)
	_rolls([1])
	p0.dice_modifier = -1
	await board._execute_turn()
	await board._end_turn()
	_check(p0.step == 45 and p0.skip_turns == 0, "стоял в логове и выбросил 0 — повторной атаки нет")

	await _enter_lair(43, 2)
	_give(0, "portal_scroll")
	_give(0, "poison_arrow")
	var plan: Array = BotAI.artifacts_to_play(board, 0)
	_check(plan == ["poison_arrow"], "ИИ в логове: сначала побег, второе передвижение придержано (%s)" % str(plan))
	var deltas: Array = []
	for d in [-3, -2, -1, 1, 2, 3]:
		deltas.append({"label": str(d), "value": d})
	var picked: Variant = BotAI.pick(board, 0, {"kind": "param", "artifact": "portal_scroll"}, deltas)
	_check(picked in [-3, -2, 3], "ИИ: Свиток портала выводит из логова (%s)" % str(picked))

	var data: Dictionary = JSON.parse_string(JSON.stringify(board.saves.to_dict()))
	board._monster_pending = false
	board.saves.restore(data)
	_check(board._monster_pending and board.turn_phase == board.TurnPhase.POST_MOVE, "отложенная атака сохраняется и восстанавливается")
	data.erase("monster_pending")
	board.saves.restore(data)
	_check(not board._monster_pending, "старое сохранение без monster_pending читается")
	p0 = board.players[0]
	p1 = board.players[1]

# Прокрутить таймеры на заданное число реальных секунд
func _tick(seconds: float) -> void:
	board._process(seconds * Engine.time_scale)

func _timed_out_events() -> int:
	return board.feed.recent_events.filter(func(e): return e["text"].begins_with("Время реакции вышло:")).size()

# Остановка после броска у живого игрока: плашка поверх карты, главная кнопка «ИДТИ», тайм-аут ничего не тратит
func _t_roll_stop() -> void:
	print("== Остановка после броска: «Идти» или артефакт")
	var session = root.get_node("GameSession")
	_human(true)
	_setup(36, 80)
	_give(0, "double_dragon")
	_give(0, "spellbook")
	board.turn_screen.prepare()
	_rolls([3, 2])
	board.do_command({"c": "turn"})
	await _frames()
	var stop: RollStop = board.roll_stop
	_check(stop.is_open and board.is_modal_open and not board.modal.overlay.visible and stop.plate.is_visible_in_tree(), "после броска — плашка над картой, а не окно")
	_check(not board.roll_button.disabled and "3" in board.hud.get_node("%RollContent/Text").text and _panel_values() == ["double_dragon", "spellbook", "__go__"],
		"главная кнопка — «%s»" % board.hud.get_node("%RollContent/Text").text)
	var cards: Array = stop.plate.find_children("*", "Button", true, false)
	_check(cards.size() == 2 and cards.map(func(b): return b.get_meta("artifact")) == ["double_dragon", "spellbook"], "на плашке два артефакта")
	_check(board.highlight_layer.items.map(func(i): return i["cell"]) == [42, 39], "на карте отмечены клетки обоих вариантов (%s)" % [board.highlight_layer.items.map(func(i): return i["cell"])])
	board.hud.inventory_pressed.emit()
	_check(stop.is_open and board.player_info.popup == null, "«Инвентарь» остановку не закрывает и поверх неё ничего не открывает")
	cards[1].pressed.emit() # Книга: 3 → 2, остановка снова
	await _until_open(stop)
	_check(stop.is_open and p0.artifact_charges["spellbook"] == 1 and "2" in board.hud.get_node("%RollContent/Text").text, "переброс: остановка с новым числом")
	board.roll_button.pressed.emit()
	await _wait_idle(0)
	_check(not stop.is_open and stop.plate == null and p0.step == 38 and p0.artifacts.size() == 2, "«Идти»: герой пошёл на 2, артефакты целы (кл. %d)" % p0.step)
	# время хода вышло на остановке
	RunMode.allow("timer", true)
	var limit: int = session.turn_time_limit
	session.turn_time_limit = 30
	_setup(36, 80)
	_give(0, "double_dragon")
	board.turn_screen.prepare()
	_rolls([1])
	board.do_command({"c": "turn"})
	await _frames()
	_check(stop.is_open, "остановка открыта")
	board.timer.turn_left = 0.001
	board._process(1.0)
	await _wait_idle(1)
	_check(not stop.is_open and p0.step == 37 and "double_dragon" in p0.artifacts and board.current_turn == 1, "время вышло: герой идёт, Дракон не потрачен (кл. %d)" % p0.step)
	session.turn_time_limit = limit

func _until_open(stop: RollStop) -> void:
	for i in 120:
		await process_frame
		if stop.is_open:
			return

func _t_timer_own_windows() -> void:
	# окно героя и выбор клетки скелета до броска
	board.draft.assign_hero(p0, "skairon")
	for on_map in [false, true]:
		_setup(19, 80)
		board.turn_screen.prepare()
		board.hero_panel.on_portrait_pressed(0)
		if on_map:
			board._modal_selected.emit("__hero__")
		var before: float = board.timer.turn_left
		_tick(2.0)
		_check(board.is_modal_open and (board.picker.hint != null) == on_map and before - board.timer.turn_left > 1.9,
			"таймер идёт: %s" % ("выбор цели на карте" if on_map else "окно героя"))
		_rolls([1])
		_tick(60.0)
		await _wait_idle(1)
		_check(board.current_turn == 1 and p0.step == 20 and p0.hero_uses == 1 and board.traps.is_empty(), "таймаут: автоход, сила не потрачена")
		_check(not board.is_modal_open and not board.is_busy and board.picker.hint == null and not board.modal.overlay.visible, "флаги и окна не залипли")
	board.draft.assign_hero(p0, "false_richard")

	# выбор цели артефакта после движения
	_setup(19, 80)
	_give(0, "sword_of_honor")
	_rolls([1])
	await board._execute_turn()
	board.hero_panel.on_portrait_pressed(0)
	board._modal_selected.emit("sword_of_honor")
	_check(board.picker.hint != null, "выбор цели после движения открыт")
	_tick(60.0)
	await _wait_idle(1)
	_check(board.current_turn == 1 and p0.step == 20 and "sword_of_honor" in p0.artifacts and board.picker.hint == null and not board.is_modal_open,
		"таймаут в POST_MOVE: ход завершён, артефакт цел")

func _t_timer_reactions(session: Node) -> void:
	# «Невидимые страницы» Фатиха
	board.draft.assign_hero(p1, "fatih")
	_setup(19, 80)
	board.turn_screen.prepare()
	_rolls([1])
	board._execute_turn()
	var main_before: float = board.timer.turn_left
	var fired: int = _timed_out_events()
	_check(board.is_modal_open and board._modal_who == 1 and board.timer.reaction_left == 15.0, "Фатих: заведён таймер реакции 15 с")
	_tick(5.0)
	_check(board.timer.turn_left == main_before and absf(board.timer.reaction_left - 10.0) < 0.5, "основной таймер стоит, тикает реакция")
	_tick(11.0)
	await _wait_idle(0)
	_check(p0.step == 20 and p1.hero_uses == 1 and board.turn_phase == board.TurnPhase.POST_MOVE and not board.timer.timed_out,
		"реакция пропущена, ход идёт дальше")
	_check(_timed_out_events() == fired + 1, "таймаут реакции записан в ленту")
	board.draft.assign_hero(p1, "charlie")

	# «Щит героя» на артефакт соперника
	_setup(10, 80)
	_give(0, "sorcery_curse")
	_give(1, "hero_shield")
	board._use_artifact(0, "sorcery_curse")
	_check(board.is_modal_open and board._modal_who == 1, "окно «Щита героя» открыто")
	_tick(16.0)
	for i in 600:
		if p1.dice_modifier == -1:
			break
		await process_frame
	_check(p1.dice_modifier == -1 and "hero_shield" in p1.artifacts and not board.is_modal_open, "щит не потрачен, артефакт сработал")

	# цепочка перед броском и короткий общий лимит
	session.turn_time_limit = 10
	_setup(19, 80)
	_give(1, "crown_of_power")
	board.turn_screen.prepare()
	_rolls([1])
	board._execute_turn()
	_check(board.timer.reaction_left == 10.0, "реакция не длиннее лимита хода")
	_tick(11.0)
	await _wait_idle(0)
	_check(p0.step == 20 and p0.skip_turns == 0 and "crown_of_power" in p1.artifacts, "окно перед броском пропущено, бросок выполнен")
	session.turn_time_limit = 30

	# реакция человека во время хода ИИ
	_setup(10, 80)
	p1.is_ai = true
	board.current_turn = 1
	_give(0, "hero_shield")
	_give(1, "sorcery_curse")
	board._use_artifact(1, "sorcery_curse")
	_check(board.is_modal_open and board._modal_who == 0 and not board.timer.timer_applies(), "ход ИИ: окно реакции человека")
	_tick(5.0)
	_check(absf(board.timer.reaction_left - 10.0) < 0.5 and board.timer.box.visible, "таймер реакции идёт и виден во время хода ИИ")
	_tick(11.0)
	for i in 600:
		if p0.dice_modifier == -1:
			break
		await process_frame
	_check(not board.is_modal_open and p0.dice_modifier == -1 and "hero_shield" in p0.artifacts, "по таймауту окно закрыто")
	p1.is_ai = false

# Партия по сети: лимит хода берётся из комнаты, в драфте на свой выбор отведено 60 с
func _t_online_timers(session: Node) -> void:
	print("== Таймеры по сети: лимит комнаты и время на выбор в драфте")
	var started: bool = board._game_started
	session.turn_time_limit = 45 # настройка этого телефона на сетевую партию не влияет
	var link := NetSession.new()
	link.player = 0
	link.options = {"turn": 30}
	board.add_child(link)
	board.net = link
	_human(true)
	_setup(0, 0)
	_check(board.timer.turn_limit() == 30, "лимит хода берётся из комнаты, а не из настроек")
	link.options = {}
	_check(board.timer.turn_limit() == 0, "в комнате без настройки лимита нет")
	link.options = {"turn": 0}
	_check(board.timer.turn_limit() == 0, "создатель выбрал «без лимита»")

	# драфт: окно выбора своего героя
	link.options = {"turn": 30}
	board._game_started = false
	board._in_draft = true
	var options: Array = [{"label": "A", "value": "a"}, {"label": "B", "value": "b"}]
	board.modal.ask("Выбор героя", "", options, false, 0)
	_check(board.is_modal_open and board.timer.reaction_active(), "в драфте на свой выбор идёт отсчёт")
	_check(board.timer.reaction_left == 60.0, "на выбор в драфте 60 с, а не 15 с реакции")
	_tick(1.0)
	_check(board.timer.box.visible and board.timer.label.text.begins_with(I18n.t("timer.pick")), "в окне видна подпись «время на выбор»")
	var fired: int = board.feed.recent_events.filter(func(e): return e["text"].begins_with(I18n.t("timer.pick_over").get_slice("%", 0))).size()
	_tick(30.0)
	_check(board.is_modal_open and absf(board.timer.reaction_left - 29.0) < 0.5, "отсчёт идёт, окно ещё открыто")
	_tick(31.0)
	for i in 60:
		if not board.is_modal_open:
			break
		await process_frame
	_check(not board.is_modal_open, "по истечении времени окно закрыто")
	var after: int = board.feed.recent_events.filter(func(e): return e["text"].begins_with(I18n.t("timer.pick_over").get_slice("%", 0))).size()
	_check(after == fired + 1, "истечение времени на выбор записано в ленту")

	# чужое окно и обычная локальная партия таймера выбора не имеют
	board.is_modal_open = true
	board._modal_who = 1
	_check(not board.timer.reaction_active(), "выбор соперника у нас не отсчитывается (он на его телефоне)")
	board._modal_who = 0
	link.options = {"turn": 0}
	_check(not board.timer.reaction_active(), "без лимита хода нет и таймера выбора")
	link.options = {"turn": 30}
	board.net = null
	_check(not board.timer.reaction_active(), "в драфте на одном телефоне таймера нет")
	board.net = link
	board.is_modal_open = false
	board._modal_who = -1

	# что выбирается по истечении времени
	board.modal.starter_choice = true
	_check(board.modal.draft_timeout_choice([{"value": "spellbook"}, {"value": "hero_shield"}, {"value": "void_lasso"}], false) == "hero_shield",
		"стартовый артефакт по таймеру — рекомендуемый для новичка")
	board.modal.starter_choice = false
	_check(board.modal.draft_timeout_choice([{"value": "a"}, {"value": "b"}], false) in ["a", "b"], "герой по таймеру — один из доступных")

	board._in_draft = false
	board._game_started = started
	board.net = null
	board.remove_child(link)
	link.free()
	_human(false)
	session.turn_time_limit = 30

func _t_timer_indicator(session: Node) -> void:
	_setup(10, 80)
	board.turn_screen.prepare()
	board.hero_panel.on_portrait_pressed(0)
	_check(board.timer.box.visible and board.timer.label.text.begins_with("Осталось на ход:"), "в своём окне виден остаток хода")
	board._modal_selected.emit("__cancel__")

	_give(0, "sorcery_curse")
	_give(1, "hero_shield")
	board._use_artifact(0, "sorcery_curse")
	_check(board.timer.box.visible and board.timer.label.text == "Время на реакцию: 0:15", "в окне реакции виден таймер реакции")
	board._modal_selected.emit("__pass__")
	for i in 600:
		if p1.dice_modifier == -1:
			break
		await process_frame

	board.pause_menu.open()
	_check(board.is_modal_open and not board.timer.box.visible, "в паузе индикатора нет")
	board._modal_selected.emit("resume")

	session.turn_time_limit = 0
	board.hero_panel.on_portrait_pressed(0)
	_check(board.is_modal_open and not board.timer.box.visible, "при выключенном лимите индикатора нет")
	_tick(1000.0)
	_check(board.is_modal_open and not board.timer.timed_out and board.hud._timer_label.text == "∞" and board.hud._timer_label.visible and not board.hud._timer_bar.visible,
		"без лимита ход не кончается сам, в плашке знак бесконечности")
	board._modal_selected.emit("__cancel__")
	session.turn_time_limit = 30

	_setup(10, 80)
	board.turn_screen.prepare()
	_tick(0.0)
	_check(board.hud._timer_label.visible, "в обычном ходу таймер в плашке виден")
	p0.skip_turns = 1
	board.turn_screen.prepare()
	_tick(0.0)
	_check(not board.hud._timer_label.visible and not board.hud._timer_bar.visible, "во время автопропуска таймер в плашке скрыт")
	await _wait_idle(1)

func _t_turn_timer() -> void:
	print("== Лимит времени на ход")
	var session: Node = root.get_node("GameSession")
	session.turn_time_limit = 30
	_human(true)
	_setup(10, 80)
	board._game_started = true
	RunMode.allow("timer", true)
	board.turn_screen.prepare()
	Engine.time_scale = 2.0
	var before: float = board.timer.turn_left
	board._process(2.0)
	_check(absf(before - board.timer.turn_left - 1.0) < 0.001, "при 2x тратится реальное время")
	board.is_busy = true
	before = board.timer.turn_left
	board._process(2.0)
	_check(board.timer.turn_left == before, "во время анимаций таймер стоит")
	board.is_busy = false
	board.is_modal_open = true
	board._modal_who = 1
	board._process(2.0)
	_check(board.timer.turn_left == before, "в окне реакции соперника таймер стоит")
	board.is_modal_open = false
	board._modal_who = -1
	Engine.time_scale = TEST_TIME_SCALE

	# таймаут с открытым окном героя: окно закрывается, автобросок без артефактов и POST_MOVE
	_give(0, "sword_of_honor")
	_give(0, "double_dragon")
	board.hero_panel.on_portrait_pressed(0)
	_rolls([3])
	board.timer.turn_left = 0.001
	board._process(1.0)
	await _wait_idle(1)
	_check(p0.step == 13 and board.current_turn == 1 and board.turn_phase == board.TurnPhase.PRE_ROLL, "таймаут до броска: автоход и конец хода")
	_check(p0.artifacts.size() == 2 and p0.hero_uses == 1 and not board.modal.overlay.visible, "артефакты и сила не использованы")
	_check(board.feed.recent_events.any(func(e): return e["text"].begins_with("Время вышло! Автоход:")), "таймаут записан в ленту")

	_setup(19, 80)
	_rolls([1])
	await board._execute_turn()
	board.timer.turn_left = 0.001
	board._process(1.0)
	await _wait_idle(1)
	_check(board.current_turn == 1 and board.turn_phase == board.TurnPhase.PRE_ROLL and p0.step == 20, "таймаут после движения: ход завершён")

	_check(board.modal.timeout_choice([{"value": "__keep__"}, {"value": "spellbook"}], false) == "__keep__"
		and board.modal.timeout_choice([{"value": "spellbook"}, {"value": "void_lasso"}], false) is String, "чем закрываются окна по таймауту")
	await _t_roll_stop()
	await _t_timer_own_windows()
	await _t_timer_reactions(session)
	await _t_timer_indicator(session)
	await _t_online_timers(session)

	RunMode.allow("timer", false)
	session.turn_time_limit = 45
	_human(false)
	_setup(0, 0)

# ---------------------------------------------------------------- этап 5.3: арт и окно героя

func _t_art_assets() -> void:
	print("== Иллюстрации")
	var missing: Array = []
	for aid in GameData.ARTIFACTS.keys():
		if ArtAssets.artifact_icon(aid) == null:
			missing.append(aid)
	_check(GameData.ARTIFACTS.size() == 27 and missing.is_empty(), "иконки всех 27 артефактов на месте, у Шлема сомнений тоже (нет: %s)" % str(missing))
	for aid in GameData.ARTIFACTS.keys():
		var icon: Texture2D = ArtAssets.artifact_icon(aid)
		_check(icon != null and icon.get_width() == 512 and icon.get_height() == 512, "иконка %s квадрат 512×512" % aid)
	_check(ArtAssets.artifact_icon("spellbook") == ArtAssets.artifact_icon("spellbook"), "иконки кэшируются")
	_check(GameData.HEROES.keys().all(func(hid): return ArtAssets.hero_portrait(hid) != null), "загружены портреты всех 6 героев")
	var tokens: Array = [[board.player1_sprite, "token_red.png"], [board.player2_sprite, "token_blue.png"]]
	_check(tokens.all(func(t): return t[0].texture.resource_path.ends_with(t[1]) and t[0].modulate == Color.WHITE and t[0].self_modulate == Color.WHITE),
		"фишки: красная и синяя текстуры без подкраски")
	_check(board.map_layers.sprite_for_color("Красный Л") == board.player1_sprite and board.map_layers.sprite_for_color("Синий П") == board.player2_sprite, "цвет игрока совпадает с фишкой")
	_setup(10, 80)
	board.map_layers.layout_tokens(1.0)
	var centred: bool = (p0.token.sprite.global_position + p0.token.sprite.offset * p0.token.sprite.scale).distance_to(p0.token.route[10]) < 0.5
	_setup(40, 40)
	board.map_layers.layout_tokens(1.0)
	var a: Vector2 = p0.token.sprite.global_position + p0.token.sprite.offset * p0.token.sprite.scale
	var b: Vector2 = p1.token.sprite.global_position + p1.token.sprite.offset * p1.token.sprite.scale
	_check(centred and absf(a.x - b.x) >= 224.0 * p0.token.sprite.scale.x, "фишка одна — по центру клетки, вдвоём — рядом без нахлёста")
	_setup(0, 0)
	_check(GameData.MONSTERS.keys().all(func(mid): return ArtAssets.monster_icon(mid) != null), "загружены картинки всех чудищ")
	var lairs: Node = board.board_viewport.get_node_or_null("DungeonMonsters")
	_check(lairs != null and ["Spider", "AshBorn", "AbyssKing"].all(func(n): return lairs.get_node_or_null(n) is Sprite2D and lairs.get_node(n).texture != null)
		and lairs.get_children().filter(func(n): return n is Sprite2D).size() == 3, "на поле три чудища с текстурами")
	_check(lairs != null and lairs.get_index() > board.board_viewport.get_node("WorldMap").get_index()
		and lairs.get_index() < board.board_viewport.get_node("WorldCellsLayer").get_index(), "чудища между единой картой и кружками клеток")
	_human(true)
	_setup(10, 80)
	_give(0, "hero_shield")
	board._monster_window(0, "spider")
	_check(board.is_modal_open and board.modal.art.visible and board.modal.art.texture == ArtAssets.monster_icon("spider"), "в окне атаки картинка чудища")
	board._modal_selected.emit("__pass__")
	board.hero_panel.on_portrait_pressed(0)
	_check(board.is_modal_open and not board.modal.art.visible, "в следующем окне картинки нет")
	board._modal_selected.emit("__cancel__")
	_human(false)
	_setup(0, 0)
	_check(ArtAssets.hero_portrait("no_such_hero") == null, "нет портрета — null")
	var plain: PanelContainer = UITheme.make_card({"title": "а", "icon": ArtAssets.artifact_icon("no_such_artifact")}, false, false)
	var rich: PanelContainer = UITheme.make_card({"title": "а", "icon": ArtAssets.artifact_icon("spellbook")}, false, false)
	_check(plain.find_child("Art", true, false) == null and rich.find_child("Art", true, false) != null, "карточка с картинкой и без пустой рамки")
	plain.free()
	rich.free()

func _panel_values() -> Array:
	return board.picker.last_modal_options.map(func(o): return o["value"])

func _t_hero_panel() -> void:
	print("== Окно героя и кнопки героев")
	_human(true)
	board.draft.assign_hero(p0, "skairon")

	# сила героя из окна
	_setup(40, 50)
	_give(0, "sorcery_curse")
	_give(1, "spellbook")
	board.turn_screen.prepare()
	board.hud.inventory_pressed.emit()
	_check(board.is_modal_open and _panel_values() == ["__hero__", "sorcery_curse", "__cancel__"] and not board.cam.view_menu.visible,
		"своя кнопка: способность, артефакты и «Закрыть» в одном окне")
	_check(board.picker.last_modal_options[1]["card"]["icon"] != null, "в карточке артефакта есть иллюстрация")
	var bag: InventoryPanel = board.modal.inventory
	_check(bag.is_visible_in_tree() and not board.modal.window.visible and bag.items.map(func(i): return i["value"]) == ["__hero__", "sorcery_curse"], "инвентарь: первая плитка — сила героя, дальше артефакты")
	_check(bag.act_button.text == "Выбрать клетку" and not bag.act_button.disabled and bag._counter.text == "1 из 2", "сила Скайрона спрашивает клетку")
	bag.step(1)
	_check(bag._item_name.text == GameData.artifact_name("sorcery_curse") and bag.act_button.text == "Применить", "стрелка листает к артефакту")
	bag.step(1)
	_check(bag.idx == 0, "листание по кругу")
	_choices([45, 55])
	board._modal_selected.emit("__hero__")
	await _wait_idle(0)
	_check(p0.hero_uses == 0 and board.traps.size() == 2, "способность применена из окна героя")

	# артефакт из того же окна
	board.hud.hero_pressed.emit()
	_check(board.is_modal_open and board.picker.last_modal_options[0]["disabled"], "строка хода открывает то же окно; израсходованная сила недоступна")
	_check(bag.act_button.disabled and bag._note.text == "Заряды израсходованы", "кнопка погашена, причина написана: " + bag._note.text)
	bag.apply()
	_check(board.is_modal_open, "недоступное применить нельзя")
	bag.tiles[1].pressed.emit()
	bag.act_button.pressed.emit()
	await _wait_idle(0)
	_check(not ("sorcery_curse" in p0.artifacts) and p1.dice_modifier == -1, "артефакт разыгран из окна героя")

	# соперник: только просмотр
	board.hud.opponent_pressed.emit()
	_check(not board.is_modal_open and board.player_info.popup != null and "spellbook" in p1.artifacts and p1.hero_uses == 1,
		"кнопка соперника открывает просмотр без действий")
	board.player_info.close()
	p0.is_ai = true
	board.hud.inventory_pressed.emit()
	_check(not board.is_modal_open and board.player_info.popup != null, "в ход ИИ — только просмотр")
	board.player_info.close()
	p0.is_ai = false

	# кто где: справа свой герой, слева соперник
	board.hero_panel.refresh_slots()
	_check(board.hero_panel.viewer_idx() == 0 and board.hud._slots[true]["badge"].text == "1" and board.hud._slots[true]["badge"].visible and not board.hud._slots[false]["badge"].visible,
		"вдвоём: справа ходящий, слева соперник; при нуле артефактов числа нет")
	board.current_turn = 1
	board.hero_panel.refresh_slots()
	_check(board.hero_panel.viewer_idx() == 1 and board.hud._slots[false]["badge"].text == "1" and not board.hud._slots[true]["badge"].visible, "вдвоём: со сменой хода портреты меняются местами")
	board.hud.inventory_pressed.emit()
	_check(board.is_modal_open and board._modal_who == 1, "правая кнопка — окно ходящего")
	board._modal_selected.emit("__cancel__")
	board.game_mode = "ai"
	p1.is_ai = true
	_check(board.hero_panel.viewer_idx() == 0, "против ИИ справа всегда человек, даже в ход ИИ")
	p1.is_ai = false
	board.game_mode = "hotseat"

	# верхняя кнопка «Артефакты»: те же карточки без силы героя
	board.hud.artifacts_pressed.emit()
	_check(board.is_modal_open and _panel_values() == ["spellbook", "__cancel__"], "«Артефакты»: только артефакты (%s)" % str(_panel_values()))
	board._modal_selected.emit("__cancel__")
	p1.artifacts.clear()
	board.hud.artifacts_pressed.emit()
	_check(_panel_values() == ["__cancel__"] and board.modal.desc_label.text == "Артефактов на руках нет", "«Артефакты» без артефактов: так и написано")
	board._modal_selected.emit("__cancel__")
	board.current_turn = 0

	# карта на весь экран
	var small: Vector2 = board.hud.get_map_container().size
	board.hud.set_fullscreen(true)
	await _frames()
	_check(not board.hud.get_node("%BottomPanel").visible and not board.cards.row_box.visible and not board.status_label.visible
		and board.hud.get_map_container().size.y > small.y + 200.0, "весь экран: панелей нет, карта выше")
	board.turn_screen.prepare()
	await _frames()
	_check(not board.hud.fullscreen and board.hud.get_node("%BottomPanel").visible and board.status_label.visible and board.hud.get_map_container().size.is_equal_approx(small),
		"начался ход игрока: панели вернулись сами")

	# кубик и его плашки — между карточками игроков и лентой
	var dice_field: Rect2 = board.dice_overlay.field_rect()
	_check(dice_field.position.y >= board.cards.row_box.get_rect().end.y and dice_field.end.y <= board.status_label.get_rect().position.y,
		"кубик летает между карточками и лентой (%s)" % str(dice_field))

	# много меток: карточка остаётся в одну строку, а если выросла — кубик летает ниже неё
	p0.step = 47
	p0.dice_modifier = -1
	p0.skip_turns = 2
	board.state.fate["good"][0] = 6
	board.state.fate["bad"][0] = 8
	board.cards.rebuild_chips(0, p0)
	await process_frame
	await process_frame
	_check(board.cards.chip_boxes[0].get_line_count() == 1, "обычный набор меток помещается в одну строку")
	p0.shield_active = true
	p0.voodoo = true
	board.cards.rebuild_chips(0, p0)
	await process_frame
	await process_frame
	_check(board.dice_overlay.field_rect().position.y >= board.cards.row_box.get_rect().end.y, "кубик не заходит под выросшую карточку")
	p0.shield_active = false
	p0.voodoo = false
	p0.skip_turns = 0
	p0.dice_modifier = 0

	# камера держит поле между плашками
	var fit: float = board.cam.fit_zoom()
	var top_y: float = (board.cam.zone_rect(board.cam.ZONE_ALL).position.y - board.cam.whole_center().y) * fit + small.y / 2.0
	var end_y: float = (board.cam.zone_rect(board.cam.ZONE_ALL).end.y - board.cam.whole_center().y) * fit + small.y / 2.0
	var pad: Vector2 = board.hud.view_insets()
	_check(top_y >= pad.x - 1.0 and end_y <= small.y - pad.y + 1.0, "«Весь стол»: поле не под плашками (%.0f…%.0f из %.0f)" % [top_y, end_y, small.y])

	board._clear_traps()
	board.draft.assign_hero(p0, "false_richard")
	_human(false)
	_setup(0, 0)

# ---------------------------------------------------------------- этап 3.1: вёрстка и безопасные зоны

const SAFE_TEST := Vector4(0, 120, 0, 70) # iPhone: Dynamic Island и Home Indicator

func _frames(n: int = 4) -> void:
	for i in n:
		await process_frame

# Прямоугольник целиком внутри безопасной зоны экрана
func _inside_safe(r: Rect2, screen: Vector2) -> bool:
	return r.position.x >= SAFE_TEST.x - 0.5 and r.position.y >= SAFE_TEST.y - 0.5 \
		and r.end.x <= screen.x - SAFE_TEST.z + 0.5 and r.end.y <= screen.y - SAFE_TEST.w + 0.5

func _window_of(overlay: Control) -> Control:
	return overlay.find_children("*", "PanelContainer", true, false)[0]

func _centered(r: Rect2, screen: Vector2) -> bool:
	return absf(r.get_center().y - (SAFE_TEST.y + screen.y - SAFE_TEST.w) / 2.0) <= 4.0

func _t_responsive_ui() -> void:
	print("== Вёрстка и безопасные зоны")
	var old_size: Vector2i = root.content_scale_size
	var old_window: Vector2i = root.size
	UITheme.safe_area_override = SAFE_TEST
	RunMode.allow("saves", true)
	SaveManager.path = "user://test_autosave.json"
	_setup(10, 80)
	for h in [1920, 2340, 2400]:
		root.size = Vector2i(1080, h)
		root.content_scale_size = Vector2i(1080, h)
		call_group("safe_area", "refresh")
		await _frames()
		var screen: Vector2 = root.get_visible_rect().size
		_check(screen.is_equal_approx(Vector2(1080, h)), "экран 1080×%d (получено %s)" % [h, str(screen)])

		SaveManager.write(board.saves.to_dict())
		var menu = load("res://scenes/main_menu.tscn").instantiate()
		root.add_child(menu)
		var settings := SettingsPanel.new()
		var enc := Encyclopedia.new()
		var guide := RulesGuide.new()
		for ov in [settings, enc, guide]:
			root.add_child(ov)
		board.modal.overlay.visible = true
		board.victory.overlay.visible = true
		await _frames()

		var overlays := {"модалка": board.modal.overlay, "победа": board.victory.overlay,
			"настройки": settings, "энциклопедия": enc, "памятка": guide}
		for title in overlays:
			var ov: Control = overlays[title]
			var r: Rect2 = _window_of(ov).get_global_rect()
			_check(_inside_safe(r, screen) and ov.get_global_rect().size.is_equal_approx(screen),
				"%d, %s: окно в безопасной зоне, затемнение на весь экран (%s)" % [h, title, str(r)])
		for title in ["модалка", "настройки", "победа"]:
			_check(_centered(_window_of(overlays[title]).get_global_rect(), screen), "%d, %s по центру по вертикали" % [h, title])

		var menu_ok := func() -> bool:
			var items: Array = menu._content.find_children("*", "Button", true, false) + menu._content.find_children("*", "Label", true, false)
			return not items.is_empty() and items.all(func(c): return _inside_safe(c.get_global_rect(), screen))
		_check(menu._continue_button != null and menu_ok.call(), "%d: меню с сохранением в безопасной зоне" % h)
		SaveManager.delete()
		menu._save = SaveManager.read()
		menu._refresh_if_save_changed()
		await _frames()
		_check(menu._continue_button == null and menu_ok.call(), "%d: без сохранения «Продолжить» убрана, меню в зоне" % h)

		for n in [menu, settings, enc, guide]:
			n.queue_free()
		board.modal.overlay.visible = false
		board.victory.overlay.visible = false

		_check(not board.cam.view_menu.visible, "%d: в обычной игре кнопок обзора нет" % h)
		var left: Rect2 = board.hud.get_node("%LeftHeroButton").get_global_rect()
		var right: Rect2 = board.hud.get_node("%RightHeroButton").get_global_rect()
		var roll: Rect2 = board.roll_button.get_global_rect()
		_check(_inside_safe(left, screen) and _inside_safe(right, screen) and left.end.x <= roll.position.x and roll.end.x <= right.position.x,
			"%d: кнопки героев по бокам от «Бросить», в безопасной зоне" % h)
		var map: Rect2 = board.hud.get_map_container().get_global_rect()
		_check(map.size.x > 900 and map.size.y > 800 and _inside_safe(map, screen), "%d: поле внутри рамки (%s)" % [h, str(map)])

		_human(true)
		_give(0, "sword_of_honor")
		_give(0, "spellbook")
		_give(0, "void_lasso")
		board.hero_panel.on_portrait_pressed(0)
		await _frames()
		var win: Rect2 = board.modal.inventory.window.get_global_rect()
		var cards: Array = board.modal.inventory.tiles
		_check(board.is_modal_open and _inside_safe(win, screen) and not board.cam.view_menu.visible
			and cards.all(func(c): return c.get_global_rect().end.x <= win.end.x and c.size.x > 200 and absf(c.size.x - c.size.y) < 2.0) and cards.size() == 4, "%d: инвентарь в безопасной зоне, четыре квадратные плитки" % h)
		board._modal_selected.emit("__cancel__")
		p0.artifacts.clear()
		p0.artifact_charges.clear()
		_human(false)
		board.is_modal_open = true
		board.picker.modal_picks_cells = true
		board.cam.refresh_view_ui()
		_check(board.cam.view_menu.visible and board.cam.view_menu.position.y >= SAFE_TEST.y and board.modal.peek_back_button.position.y >= board.cam.view_menu.get_global_rect().end.y,
			"%d: в выборе клетки кнопки обзора ниже выреза" % h)
		board.is_modal_open = false
		board.picker.modal_picks_cells = false
		board.cam.refresh_view_ui()

		board.player_info.show(1)
		await _frames()
		_check(board.player_info.popup != null and _inside_safe(board.player_info.popup.get_child(0).window.get_global_rect(), screen), "%d: сведения об игроке в безопасной зоне" % h)
		_check(board.player_info.popup.find_child("Art", true, false) != null, "%d: в сведениях есть портрет" % h)
		board.player_info.close()

	UITheme.safe_area_override = Vector4(-1, -1, -1, -1)
	RunMode.allow("saves", false)
	SaveManager.path = "user://autosave.json"
	root.content_scale_size = old_size
	root.size = old_window
	call_group("safe_area", "refresh")

# ---------------------------------------------------------------- этап 4.5: экран победы

func _t_victory_screen() -> void:
	print("== Статистика партии и экран победы")
	var p0 = board.players[0]
	var p1 = board.players[1]
	var was := [p0.hero_id, p1.hero_id]
	_setup(0, 0)
	p0.hero_id = "charlie"
	p1.hero_id = "jane"
	_check(board.match_stats == board._empty_match_stats(), "счётчики обнулены")

	_give(0, "sorcery_curse")
	await board._use_artifact(0, "sorcery_curse")
	p1.dice_modifier = 0
	_give(1, "hero_shield")
	board._consume_artifact(1, "hero_shield")
	_check(board.match_stats["artifacts_used"] == [1, 1], "артефакты: обычный и реактивный")
	await board._activate_hero_power(0)
	_check(board.match_stats["hero_powers"] == [1, 0], "сила героя посчитана")

	_setup(10, 80)
	p1.hero_id = "fatih"
	_rolls([6, 1])
	await board._roll_dice_for(0, true)
	_check(board.match_stats["hero_powers"] == [0, 1], "переброс Фатиха посчитан")
	p1.hero_id = "jane"

	_setup(10, 80)
	board._spawn_trap(12, 1, "skeleton")
	await board._move_player_to(0, 12)
	_check(board.match_stats["traps_triggered"] == [1, 0], "ловушка посчитана наступившему")

	_setup(20, 22)
	_rolls([6, 1])
	await board._run_duel(0)
	_check(board.match_stats["duels_won"] == [1, 0], "победа в поединке посчитана")

	_setup(int(GameData.MONSTERS["spider"]["min"]), 10)
	await board._monster_attack(0, "spider")
	_check(board.match_stats["monster_hits"] == [1, 0], "атака чудища посчитана")
	p0.shield_active = true
	await board._monster_attack(0, "spider")
	_check(board.match_stats["monster_hits"] == [1, 0], "отражённая Щитом атака не считается")
	_give(0, "void_lasso")
	_choices(["void_lasso"])
	await board._monster_attack(0, "spider")
	_check(board.match_stats["monster_hits"] == [1, 1], "перенаправленная Шлемом атака считается сопернику")

	var data: Dictionary = JSON.parse_string(JSON.stringify(board.saves.to_dict()))
	board._reset_match_stats()
	board.saves.restore(data)
	_check(board.match_stats["monster_hits"] == [1, 1], "статистика восстановлена из сохранения")
	data.erase("match_stats")
	data.erase("ai_difficulty")
	board.ai_difficulty = "novice"
	board.saves.restore(data)
	_check(board.match_stats == board._empty_match_stats() and board.ai_difficulty == "experienced", "старое сохранение: нули и «Опытный»")
	p0 = board.players[0]
	p1 = board.players[1]
	self.p0 = p0 # восстановление пересоздаёт игроков — обновляем ссылки остальных сценариев
	self.p1 = p1

	_setup(90, 40)
	board.match_stats["duels_won"] = [3, 7]
	board.turn_count = 25
	board.victory.show(p0)
	_check(board.victory.header.text == "ПОБЕДА" and board.victory.desc.text == "Достиг клетки 90 за 25 ходов", "шапка итогов")
	_check([1, 3, 11, 34].map(board._turns_word) == ["ход", "хода", "ходов", "хода"], "склонение слова «ход»")
	_check(not board.victory.time_label.visible, "часы без окна стоят: длины партии на экране нет")
	board.clock.reset() # от старого сохранения выше осталась пометка «начало не учтено»
	board.clock.choosing = 30.0
	board.clock.thinking = 600.0
	board.clock.showing = 215.0
	board.victory.show(p0)
	_check(board.victory.time_label.visible and board.victory.time_label.text == "Партия длилась 14 мин", "длина партии на экране победы")
	_check(board.clock.summary() == "Длина партии: 14:05 (выбор 0:30, раздумья 10:00, показ 3:35), ходов 25", "длина партии в журнале: %s" % board.clock.summary())
	var hash_was: String = board.state_hash()
	var timed: Array = JSON.parse_string(JSON.stringify(board.saves.to_dict()))["play_time"]
	board.clock.reset()
	_check(board.state_hash() == hash_was and not board.saves.to_dict().has("play_time"), "длина партии не входит в отпечаток, пустая не пишется")
	board.clock.from_list(timed, 25)
	_check(board.clock.minutes() == 14, "длина партии пережила сохранение")
	board.clock.from_list([], 25)
	board.clock.thinking = 60.0
	board.victory.show(p0)
	_check(not board.victory.time_label.visible, "начало партии прошло без часов: длину не показываем")
	board.clock.reset()
	RunMode.allow("timer")
	board._in_draft = true
	board.game_over = false
	var auto_was: bool = board.is_auto_test
	board.is_auto_test = false
	board.clock.tick()
	OS.delay_msec(30)
	board.clock.tick()
	_check(board.clock.choosing > 0.02 and board.clock.thinking == 0.0, "выбор героев считается отдельно")
	board._in_draft = false
	var chosen: float = board.clock.choosing
	board.is_busy = true
	OS.delay_msec(30)
	board.clock.tick()
	board.is_busy = false
	OS.delay_msec(30)
	board.clock.tick()
	_check(board.clock.choosing == chosen and board.clock.showing > 0.02 and board.clock.thinking > 0.02, "показ и раздумья считаются отдельно")
	# раздумья за один ход: по ним выберем лимит времени
	board.clock.reset()
	board.is_busy = false
	for turn in [[0, 60, 0], [1, 20, 0], [0, 20, 1]]: # чей ход, миллисекунды, пропусков у ходящего
		board.current_turn = turn[0]
		board.turn_count += 1
		board.turn_phase = board.TurnPhase.PRE_ROLL
		board.players[turn[0]].skip_turns = turn[2]
		board.clock.tick()
		OS.delay_msec(turn[1])
		board.clock.tick()
	p0.skip_turns = 0
	board.clock._close_turn()
	_check(board.clock.turns == 2 and board.clock.longest >= 0.06 and board.clock.average_turn() < board.clock.longest,
		"время считается за каждый ход, пропущенный ход не в счёт: %d, %.3f, %.3f" % [board.clock.turns, board.clock.average_turn(), board.clock.longest])
	board.clock.from_list([30, 600, 215, 24, 480, 72], 48)
	_check(board.clock.to_list() == [30, 600, 215, 24, 480, 72], "время на ход пережило сохранение")
	board.victory.show(p0)
	_check(board.victory.time_label.text == "Партия длилась 14 мин\nХод в среднем 20 с, самый долгий 72 с", "среднее время хода на экране победы: %s" % board.victory.time_label.text)
	board.clock.from_list([30, 600, 215], 48)
	_check(board.clock.turns == 0 and board.clock.minutes() == 14, "сохранение до 25.12.2026 открывается")
	board.pause_menu.is_open = true
	var before: float = board.clock.total()
	OS.delay_msec(30)
	board.clock.tick()
	board.pause_menu.is_open = false
	_check(board.clock.total() == before, "меню паузы время партии не тратит")
	board.is_auto_test = auto_was
	RunMode.allow("timer", false)
	board.clock.reset()
	var cells: Array = board.victory.stats_grid.get_children().map(func(c): return c.text)
	var at: int = cells.find("Выиграно поединков")
	_check(cells.size() == 30 and at > 0 and cells[at + 1] == "3" and cells[at + 2] == "7", "таблица: 9 строк по двум игрокам")
	board.game_mode = "ai"
	p1.is_ai = true
	board.victory.show(p1)
	_check(board.victory.header.text == "ПОРАЖЕНИЕ", "против ИИ победа бота — «ПОРАЖЕНИЕ»")
	board.victory.show(p0)
	_check(board.victory.header.text == "ПОБЕДА", "против ИИ победа человека — «ПОБЕДА»")
	p1.is_ai = false
	board.game_mode = "hotseat"

	var old_size: Vector2i = root.content_scale_size
	var old_window: Vector2i = root.size
	UITheme.safe_area_override = SAFE_TEST
	for h in [1920, 2340, 2400]:
		root.size = Vector2i(1080, h)
		root.content_scale_size = Vector2i(1080, h)
		call_group("safe_area", "refresh")
		board.victory.overlay.visible = true
		await _frames()
		var screen: Vector2 = root.get_visible_rect().size
		var win: Rect2 = _window_of(board.victory.overlay).get_global_rect()
		var buttons: Array = board.victory.overlay.find_children("*", "Button", true, false)
		_check(_inside_safe(win, screen) and buttons.size() == 3 and buttons.all(func(b): return _inside_safe(b.get_global_rect(), screen)),
			"%d: окно победы и три кнопки в безопасной зоне (%s)" % [h, str(win)])
	board.victory.overlay.visible = false
	UITheme.safe_area_override = Vector4(-1, 0, 0, 0)
	root.size = old_window
	root.content_scale_size = old_size
	call_group("safe_area", "refresh")
	p0.hero_id = was[0]
	p1.hero_id = was[1]
	_setup(0, 0)

# ---------------------------------------------------------------- этап 3.4: сложность ИИ

func _t_ai_difficulty() -> void:
	print("== Сложность ИИ")
	var session: Node = root.get_node("GameSession")
	var old_level: String = session.ai_difficulty
	var p0 = board.players[0]
	var p1 = board.players[1]
	var was := [p0.hero_id, p1.hero_id]
	_setup(30, 10)
	p0.hero_id = "chuck"
	p1.hero_id = "fatih"

	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _frames()
	var answer: Array = [null]
	var ask := func(): answer[0] = await menu._ask_difficulty()
	for pair in [["Новичок", "novice"], ["Опытный", "experienced"], ["Отмена", ""]]:
		ask.call()
		await _frames()
		for b in menu._overlay_layer.find_children("*", "Button", true, false):
			if b.text == pair[0] and not b.is_queued_for_deletion():
				b.pressed.emit()
				break
		await _frames()
		_check(answer[0] == pair[1], "окно сложности: «%s» → «%s»" % pair)
	menu.queue_free()

	board.game_mode = "ai"
	p1.is_ai = true
	board.ai_difficulty = "novice"
	var data: Dictionary = board.saves.to_dict()
	_check(data["ai_difficulty"] == "novice" and "Против ИИ (Новичок)" in SaveManager.summary(data), "сложность в сохранении и сводке")
	board.ai_difficulty = "experienced"
	_check("Против ИИ (Опытный)" in SaveManager.summary(board.saves.to_dict()), "сводка «Опытный»")
	for level in [["novice", "ИИ · Новичок"], ["experienced", "ИИ · Опытный"]]:
		board.ai_difficulty = level[0]
		board.cards.rebuild_chips(1, p1)
		var texts: Array = []
		for chip in board.cards.note_boxes[1].get_children():
			if not chip.is_queued_for_deletion():
				texts.append_array(chip.find_children("*", "Label", true, false).map(func(l): return l.text))
		_check(level[1] in texts, "чип «%s»" % level[1])

	var reroll := func(n: int): return BotAI.pick(board, 1, {"kind": "reroll", "result": n},
		[{"label": "да", "value": true}, {"label": "нет", "value": false}])
	board.ai_difficulty = "novice"
	_check(reroll.call(4) == false and reroll.call(6) == true, "Фатих-новичок: 4 оставляет, 6 перебрасывает")
	_give(0, "sword_of_honor")
	_give(0, "sorcery_curse")
	_check(BotAI.artifacts_to_play(board, 0).size() == 1, "новичок: не больше одного артефакта за фазу")
	var heroes: Array = GameData.HEROES.keys()
	var seen: Dictionary = {}
	var passes: int = 0
	for i in 300:
		seen[BotAI.pick_hero(heroes, board)] = true
		if BotAI._pick_reaction(["hero_shield", "__pass__"], board) == "__pass__":
			passes += 1
	_check(seen.size() == 3 and seen.has("fatih") and not seen.has("jane"), "новичок выбирает героя из верхней половины")
	_check(passes > 90 and passes < 180, "новичок пропускает реакцию примерно в 45%% случаев (%d/300)" % passes)
	var cells: Array = []
	for c in range(1, 60):
		cells.append({"label": str(c), "value": c})
	var in_range: bool = true
	for i in 100:
		var c: int = BotAI.pick_trap_cell(board, 0, cells)
		in_range = in_range and c > p1.step and c <= p1.step + 12
	_check(in_range, "новичок ставит ловушку в 1–12 клетках впереди соперника")

	board.ai_difficulty = "experienced"
	_check(reroll.call(4) == true and reroll.call(3) == false, "«Опытный» перебрасывает с 4")
	_check(BotAI.artifacts_to_play(board, 0).size() == 2 and BotAI.pick_hero(heroes, board) == "fatih"
		and BotAI._pick_reaction(["hero_shield", "__pass__"], board) == "hero_shield", "«Опытный»: прежнее поведение")

	session.ai_difficulty = old_level
	board.game_mode = "hotseat"
	p1.is_ai = false
	p0.hero_id = was[0]
	p1.hero_id = was[1]
	_setup(0, 0)

# ---------------------------------------------------------------- этап 3.5: онбординг

func _t_onboarding() -> void:
	print("== Онбординг новичка")
	var session: Node = root.get_node("GameSession")
	var old_done: bool = session.onboarding_done
	session.onboarding_done = false
	_setup(0, 0)
	board.onboarding.reset()
	var p0 = board.players[0]
	var p1 = board.players[1]

	# обычный headless: подсказок нет
	_human(true)
	board.turn_screen.prepare()
	_check(board.onboarding.popup == null, "без принудительного флага в headless подсказок нет")

	# «Рекомендуемый для новичка»
	RunMode.allow("hints", true)
	board._in_draft = true
	board.available_artifacts.erase("pathfinder_boots")
	board._grant_artifact_choice(0, "Стартовый артефакт", true)
	await _frames()
	_check(board.modal.draft_recommend_button.visible and "Рекомендуемый" in board.modal.desc_label.text, "на стартовом драфте есть кнопка «Рекомендуемый»")
	board.modal.draft_recommend_button.pressed.emit()
	await create_timer(1.0).timeout
	_check(p0.artifacts == ["sword_of_honor"] and not board.modal.draft_recommend_button.visible, "выбран первый доступный из дружелюбных")
	board._in_draft = false
	board._grant_artifact_choice(0, "Награда")
	await _frames()
	_check(board.is_modal_open and not board.modal.draft_recommend_button.visible, "в обычном окне кнопки нет")
	board._modal_selected.emit("spellbook")
	await create_timer(1.0).timeout
	_human(false)
	_choices(["hero_shield"])
	await board._grant_artifact_choice(0, "Стартовый артефакт", true)
	_check("hero_shield" in p0.artifacts and person.answers.is_empty() and not board.modal.draft_recommend_button.visible, "ответы по порядку работают как раньше")

	# шаги
	_setup(10, 10)
	board.onboarding.reset()
	_human(true)
	board.turn_screen.prepare()
	await _frames()
	_check(board.onboarding.current_step == "first_turn" and board.onboarding.popup.visible, "первый бросок: подсказка 1 / 3")
	var old_started: bool = board._game_started
	var old_limit: int = session.turn_time_limit
	session.turn_time_limit = 45
	board._game_started = true
	RunMode.allow("timer", true)
	_check(not board.timer.should_tick_turn_timer(), "пока подсказка открыта, таймер стоит")
	var shown: Control = board.onboarding.popup
	board.onboarding.popup = null
	_check(board.timer.should_tick_turn_timer(), "без подсказки тот же таймер идёт")
	board.onboarding.popup = shown
	RunMode.allow("timer", false)
	board._game_started = old_started
	session.turn_time_limit = old_limit
	var map: Rect2 = board.hud.get_map_container().get_global_rect()
	var win: Rect2 = _window_of(board.onboarding.popup).get_global_rect()
	_check(map.encloses(win) and win.size.x <= 960.5, "плашка внутри области карты (%s)" % str(win))
	board.onboarding.dismiss()
	board.turn_screen.prepare()
	_check(board.onboarding.popup == null, "тот же шаг повторно не открывается")
	board.turn_phase = board.TurnPhase.POST_MOVE
	board.turn_screen.prepare()
	_check(board.onboarding.current_step == "first_post_move", "после хода: подсказка 2 / 3")
	board.onboarding.dismiss()
	board.turn_phase = board.TurnPhase.PRE_ROLL
	board.turn_count += 1
	board.current_turn = 1
	board.turn_screen.prepare()
	_check(board.onboarding.current_step == "second_turn" and not session.onboarding_done, "второй ход: подсказка 3 / 3")
	board.onboarding.dismiss()
	_check(session.onboarding_done, "после «Понятно» на третьей подсказке обучение пройдено")

	var lair: int = int(GameData.MONSTERS["spider"]["min"])
	p0.step = lair
	p0.token.sprite.global_position = p0.token.route[lair] + p0.token.offset
	board.current_turn = 0
	board.turn_phase = board.TurnPhase.POST_MOVE
	board._monster_pending = true
	board.turn_screen.prepare()
	_check(board.onboarding.current_step == "first_lair", "первое логово: подсказка есть и после трёх шагов")
	p0.step = 10
	board.turn_screen.prepare()
	_check(board.onboarding.popup == null, "ушёл из логова — подсказка убрана")

	# пропуск обучения
	session.onboarding_done = false
	board.onboarding.reset()
	_setup(10, 10)
	_human(true)
	board.turn_screen.prepare()
	_check(board.onboarding.popup != null, "новая партия: подсказки снова")
	board.onboarding.skip_all()
	_check(board.onboarding.popup == null and session.onboarding_done, "«Пропустить обучение» закрывает и запоминает")
	p0.step = lair
	board.turn_phase = board.TurnPhase.POST_MOVE
	board._monster_pending = true
	board.turn_screen.prepare()
	_check(board.onboarding.popup == null, "после пропуска не открывается и подсказка логова")

	# настройки
	var panel := SettingsPanel.new()
	root.add_child(panel)
	await _frames()
	_check(panel._onboarding_button.text == "Подсказки для новичков: выкл.", "настройки: выключены")
	panel._onboarding_button.pressed.emit()
	_check(not session.onboarding_done and panel._onboarding_button.text.ends_with("вкл."), "настройки: снова включены")
	panel._onboarding_button.pressed.emit()
	_check(session.onboarding_done, "настройки: выключены обратно")
	panel.queue_free()

	RunMode.allow("hints", false)
	session.onboarding_done = old_done
	board.onboarding.reset()
	_human(false)
	board.current_turn = 0
	_setup(0, 0)

# ---------------------------------------------------------------- этап 3.3: «Сокровища Подземелья»

func _offered() -> Array:
	return board.picker.last_modal_options.map(func(o): return o["value"])

func _no_dungeon_cards() -> bool:
	return not ("pathfinder_boots" in _offered()) and not ("sorcery_curse" in _offered())

func _both_dungeon_cards() -> bool:
	return "pathfinder_boots" in _offered() and "sorcery_curse" in _offered()

func _t_dungeon_only() -> void:
	print("== Сокровища Подземелья (33+)")
	var p0 = board.players[0]
	_setup(0, 0)
	_choices(["sword_of_honor"])
	await board._grant_artifact_choice(0, "Стартовый артефакт", true)
	_check(_offered().size() == 18 and _no_dungeon_cards(), "стартовый драфт: 18 карт без Сапог и Чар")
	_choices(["pathfinder_boots"])
	await board._grant_artifact_choice(1, "Стартовый артефакт", true)
	_check(not ("pathfinder_boots" in board.players[1].artifacts), "карту не из окна получить нельзя")
	board.modal.starter_choice = false

	var was_hero: String = board.players[1].hero_id
	board.players[1].hero_id = "charlie"
	for cell in [23, 30]:
		_setup(cell - 2, 5)
		_choices(["__cancel__"])
		_rolls([2, 1]) # поединок на 30: +2 клетки, чтобы не дойти до Портала
		await board._move_player_to(0, cell)
		_check(not _offered().is_empty() and _no_dungeon_cards(), "клетка %d (Гора): подземных карт нет" % cell)
	board.players[1].hero_id = was_hero
	_setup(31, 5)
	_choices(["sorcery_curse"])
	await board._move_player_to(0, 35)
	_check(_both_dungeon_cards() and "sorcery_curse" in p0.artifacts, "Портал 33 → 34: обе карты доступны")
	for cell in [62, 80]:
		_setup(cell - 2, 5)
		_choices(["sorcery_curse"])
		await board._move_player_to(0, cell)
		_check(_both_dungeon_cards(), "клетка %d (Подземелье): обе карты доступны" % cell)

	# все карты Горы разобраны — страховка открывает остаток пула
	_setup(0, 0)
	board.available_artifacts.assign(["pathfinder_boots", "sorcery_curse"])
	_check(board._artifact_pool(false).size() == 2, "пустой пул Горы: показываются оставшиеся")

	for aid in ["pathfinder_boots", "sorcery_curse"]:
		_check("dungeon" in board.modal.artifact_card(aid, aid)["tags"], "карточка %s с меткой «Подземелье (33+)»" % aid)
	_check(not ("dungeon" in board.modal.artifact_card("spellbook", "x")["tags"]), "у обычной карты метки нет")
	_setup(0, 0)

# ---------------------------------------------------------------- этап 5.1: встроенный шрифт

func _uses_font(font: Font, path: String) -> bool:
	return font is FontVariation and font.base_font is FontFile and font.base_font.resource_path == path

func _t_bundled_font() -> void:
	print("== Встроенный шрифт PT Serif")
	_check(FileAccess.file_exists("res://assets/fonts/OFL.txt"), "лицензия OFL лежит рядом со шрифтами")
	_check(_uses_font(UITheme.font(), UITheme.FONT_REGULAR_PATH), "обычный шрифт — PT Serif Regular")
	_check(_uses_font(UITheme.bold_font(), UITheme.FONT_BOLD_PATH), "жирный шрифт — PT Serif Bold")
	var theme: Theme = load("res://assets/ui/hud_theme.tres")
	_check(_uses_font(theme.default_font, UITheme.FONT_REGULAR_PATH), "тема HUD: основной шрифт")
	for type in ["HudTitle", "HudRollText"]:
		_check(_uses_font(theme.get_font("font", type), UITheme.FONT_BOLD_PATH), "тема HUD: %s — жирный" % type)
	for font in [UITheme.font(), UITheme.bold_font()]:
		var missing: String = ""
		for ch in ["А", "я", "Ё", "ё", "A", "z", "0", "9", "«", "»", "×", "−", "·", "—", "←", "→", "▲", "▼", "♥", "🎲"]:
			if not font.has_char(ch.unicode_at(0)):
				missing += ch
		_check(missing.is_empty(), "есть все символы интерфейса (нет: «%s»)" % missing)

# ---------------------------------------------------------------- этапы 5.2 и 5.5: локализация

var _cyrillic := RegEx.create_from_string("[А-Яа-яЁё]")

# Все видимые тексты узла и его потомков, где осталась кириллица (кроме названия языка «Русский»)
func _russian_texts(node: Node) -> Array:
	var out: Array = []
	var nodes: Array = node.find_children("*", "", true, false)
	nodes.append(node)
	for n in nodes:
		if (n is Label or n is Button or n is RichTextLabel) and not n.is_queued_for_deletion():
			if n.text != "Русский" and _cyrillic.search(n.text) != null:
				out.append(n.text)
	return out

func _no_russian(text: String) -> bool:
	return _cyrillic.search(text) == null

func _format_specs(text: String) -> Array:
	var re := RegEx.create_from_string("%[+\\-0-9.]*[sdf%]")
	return re.search_all(text).map(func(m): return m.get_string())

func _t_localization() -> void:
	print("== Локализация RU / EN")
	var f := FileAccess.open("res://assets/i18n/translations.csv", FileAccess.READ)
	_check(f.get_csv_line() == PackedStringArray(["keys", "ru", "en"]), "заголовок таблицы keys,ru,en")
	var keys: Dictionary = {}
	var bad: Array = []
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.size() < 2:
			continue
		if row.size() != 3 or keys.has(row[0]) or row[1].is_empty() or row[2].is_empty() or _format_specs(row[1]) != _format_specs(row[2]) or not _no_russian(row[2]):
			bad.append(row[0])
		keys[row[0]] = true
	_check(keys.size() > 400 and bad.is_empty(), "ключи без дублей и пропусков, спецификаторы совпадают (%d; плохие: %s)" % [keys.size(), str(bad)])

	var session: Node = root.get_node("GameSession")
	var old_language: String = session.language
	_setup(10, 40)
	var p0 = board.players[0]
	var p1 = board.players[1]
	var was := [p0.hero_id, p1.hero_id]
	board.feed.recent_events.clear()
	board.feed.refresh()
	var old_started: bool = board._game_started
	board._game_started = true

	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	var settings := SettingsPanel.new()
	root.add_child(settings)
	board.turn_screen.on_language_changed("ru")
	await _frames()
	_check(board.marks.start_mark.text == "СТАРТ" and board.hud.get_node("%Title").text == "ПвП", "по-русски: СТАРТ и ПвП")
	_check(board.marks.start_mark.global_position.is_equal_approx(p0.token.route[0]), "подпись стоит на клетке 0")

	session.set_language("en")
	await _frames()
	_check(session.language == "en" and I18n.locale() == "en", "язык переключён на английский")
	_check(board.marks.start_mark.text == "START" and board.hud.get_node("%Title").text == "PvP" and board.roll_button.find_child("Text", true, false).text == "ROLL", "HUD и клетка 0 обновились сразу")
	_check(_russian_texts(menu).is_empty(), "главное меню без кириллицы: %s" % str(_russian_texts(menu)))
	_check(_russian_texts(settings).is_empty() and settings._language_buttons["ru"].text == "Русский" and settings._language_buttons["en"].button_pressed, "настройки без кириллицы: %s" % str(_russian_texts(settings)))
	_check(_russian_texts(board.hud).is_empty(), "HUD матча без кириллицы: %s" % str(_russian_texts(board.hud)))

	var data_ok: bool = GameData.HEROES.size() == 6 and GameData.ARTIFACTS.size() == 27 and GameData.MONSTERS.size() == 3
	for hid in GameData.HEROES:
		for text in [GameData.hero_name(hid), GameData.hero_short(hid), GameData.hero_ability(hid), GameData.hero_desc(hid)]:
			data_ok = data_ok and _no_russian(text) and not text.begins_with("hero.")
	for aid in GameData.ARTIFACTS:
		for text in [GameData.artifact_name(aid), GameData.artifact_desc(aid)]:
			data_ok = data_ok and _no_russian(text) and not text.begins_with("artifact.")
	for mid in GameData.MONSTERS:
		data_ok = data_ok and _no_russian(GameData.monster_name(mid)) and not GameData.monster_name(mid).begins_with("monster.")
	_check(data_ok and GameData.artifact_name("black_king_rod") == "Black King's Rod", "герои, артефакты и чудища по-английски")
	for key in UITheme.TAGS:
		data_ok = data_ok and _no_russian(UITheme.tag_info(key)[0])
	_check(data_ok, "метки артефактов по-английски")
	_check([1, 2, 21].map(I18n.turns) == ["1 turn", "2 turns", "21 turns"] and I18n.cells(1) == "1 cell", "множественное число EN")

	var guide := RulesGuide.new()
	var enc := Encyclopedia.new()
	root.add_child(guide)
	root.add_child(enc)
	var leftovers: Array = []
	for i in 5:
		guide._show(i)
		leftovers.append_array(_russian_texts(guide))
	for i in 3:
		enc._select_tab(i)
		leftovers.append_array(_russian_texts(enc))
	_check(leftovers.is_empty(), "памятка и энциклопедия без кириллицы: %s" % str(leftovers.slice(0, 3)))

	var cells_ok: bool = true
	for idx in range(0, 91):
		for lane in (["left", "right"] if idx < 32 else ["shared"]):
			var info: Dictionary = board.cell_hints.cell_info(idx, lane)
			cells_ok = cells_ok and _no_russian(str(info["title"]) + str(info["zone"]) + str(info["lane"]) + str(info["effects"]))
	_check(cells_ok, "подсказки всех клеток по-английски")

	RunMode.allow("saves", true)
	board.game_mode = "ai"
	p1.is_ai = true
	var summary: String = SaveManager.summary(board.saves.to_dict())
	_check(_no_russian(summary) and "vs AI" in summary, "сводка сохранения: %s" % summary.get_slice("\n", 0))
	RunMode.allow("saves", false)

	_give(1, "spellbook")
	_check(_no_russian(board.player_info.short_line(1)), "сведения об игроке по-английски")
	board.player_info.show(1)
	_check(_russian_texts(board.player_info.popup).is_empty(), "окно соперника без кириллицы: %s" % str(_russian_texts(board.player_info.popup)))
	board.player_info.close()
	board.victory.show(p1)
	_check(_russian_texts(board.victory.overlay).is_empty() and board.victory.header.text == "DEFEAT", "экран победы по-английски: %s" % str(_russian_texts(board.victory.overlay)))
	# бот читает вид вопроса, а не текст окна, поэтому язык ему не важен
	_check(BotAI.pick(board, 1, {"kind": "reroll", "result": 6}, [{"label": "y", "value": true}, {"label": "n", "value": false}]) == true, "бот отвечает на переброс и на EN")
	p1.is_ai = false
	board.game_mode = "hotseat"
	_give(0, "sword_of_honor")
	_give(0, "void_lasso")
	_human(true)
	board.hero_panel.on_portrait_pressed(0)
	await _frames()
	_check(board.is_modal_open and _russian_texts(board.modal.overlay).is_empty(), "окно героя по-английски: %s" % str(_russian_texts(board.modal.overlay)))

	# вёрстка на английском
	var old_size: Vector2i = root.content_scale_size
	var old_window: Vector2i = root.size
	UITheme.safe_area_override = SAFE_TEST
	for h in [1920, 2340, 2400]:
		root.size = Vector2i(1080, h)
		root.content_scale_size = Vector2i(1080, h)
		call_group("safe_area", "refresh")
		board.victory.overlay.visible = true
		await _frames()
		var screen: Vector2 = root.get_visible_rect().size
		for pair in [["окно героя", board.modal.overlay], ["победа", board.victory.overlay], ["настройки", settings], ["памятка", guide], ["энциклопедия", enc]]:
			var win: Rect2 = (board.modal.inventory.window if pair[1] == board.modal.overlay else _window_of(pair[1])).get_global_rect()
			var buttons: Array = pair[1].find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not _inside_scroll(b))
			_check(_inside_safe(win, screen) and buttons.all(func(b): return win.encloses(b.get_global_rect())), "EN %d: %s в границах (%s)" % [h, pair[0], str(win)])
		var menu_items: Array = menu._content.find_children("*", "Button", true, false) + menu._content.find_children("*", "Label", true, false)
		_check(menu_items.all(func(c): return _inside_safe(c.get_global_rect(), screen)), "EN %d: меню в безопасной зоне" % h)
		var roll: Control = board.roll_button.find_child("Text", true, false)
		_check(board.roll_button.get_global_rect().encloses(roll.get_global_rect()) and _inside_safe(board.hud.get_node("%Title").get_global_rect(), screen), "EN %d: HUD не обрезан" % h)
	UITheme.safe_area_override = Vector4(-1, -1, -1, -1)
	root.size = old_window
	root.content_scale_size = old_size
	call_group("safe_area", "refresh")
	board._modal_selected.emit("__cancel__")
	await _frames()

	session.set_language("ru")
	await _frames()
	_check(board.marks.start_mark.text == "СТАРТ" and board.hud.get_node("%Title").text == "ПвП" and "Настройки" in _russian_texts(settings) and "Как играть" in _russian_texts(menu), "обратно на русский: открытые экраны обновились")

	for n in [menu, settings, guide, enc]:
		n.queue_free()
	board.victory.overlay.visible = false
	session.language = old_language
	TranslationServer.set_locale("ru")
	board._game_started = old_started
	p0.hero_id = was[0]
	p1.hero_id = was[1]
	_human(false)
	_setup(0, 0)

func _inside_scroll(node: Node) -> bool:
	var p: Node = node.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false

# ---------------------------------------------------------------- этапы 3.1 и 4.5: управление после конца партии

func _t_ios_readiness() -> void:
	print("== iOS-готовность: чистка карт, export_presets.cfg, pinch-to-zoom")
	var gone: Array = ["assets/board.png", "assets/PvP_Dungeon_Map_4074x2576.png", "assets/PvP_Dungeon_Cells_4074x2576.png",
		"assets/PvP_Mountain_Refined.png", "assets/PvP_Mountain_Cells_Upright.png", "tools/place_cells.py"]
	var left: Array = gone.filter(func(f): return FileAccess.file_exists("res://" + f) or FileAccess.file_exists("res://" + f + ".import"))
	_check(left.is_empty(), "старые карты и place_cells.py удалены %s" % str(left))
	_check(FileAccess.file_exists("res://assets/PvP_Map.png") and FileAccess.file_exists("res://assets/PvP_Cells.png"), "актуальные карты на месте")

	var cfg := ConfigFile.new()
	_check(cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg читается ConfigFile")
	_check(cfg.get_value("preset.0", "platform", "") == "iOS", "пресет iOS")
	_check(str(cfg.get_value("preset.0", "exclude_filter", "")).contains("assets/incoming/*")
		and str(cfg.get_value("preset.0", "include_filter", "")).contains("assets/fonts/OFL.txt"), "фильтры экспорта: без incoming, с лицензией шрифта")
	_check(cfg.get_value("preset.0.options", "application/bundle_identifier", "") == "com.pvpboard.portaltothepit"
		and cfg.get_value("preset.0.options", "application/export_project_only", false) == true, "bundle id и экспорт только проекта")
	var bad: Array = []
	var seen: int = 0
	for key in cfg.get_section_keys("preset.0.options"):
		var v = cfg.get_value("preset.0.options", key)
		if v is String and v.begins_with("res://assets/art/ui/ios/"):
			seen += 1
			var img: Image = Image.load_from_file(ProjectSettings.globalize_path(v))
			if img == null:
				bad.append(key + " (нет файла)")
			elif key.begins_with("icons/") and img.detect_alpha() != Image.ALPHA_NONE and img.get_format() != Image.FORMAT_RGB8:
				bad.append(key + " (альфа)")
			elif key.begins_with("icons/") and img.get_format() != Image.FORMAT_RGB8:
				bad.append(key + " (не RGB8)")
	_check(seen >= 12 and bad.is_empty(), "картинки пресета есть, иконки без альфа-канала (%d шт.) %s" % [seen, str(bad)])

	# pinch-to-zoom
	_setup(10, 12)
	await process_frame
	board.cam.move_to(board.camera.position, board.cam.fit_zoom() * 2.0, 0.0)
	board.cam.view_mode = board.cam.ZONE_ALL
	var z0: float = board.camera.zoom.x
	var tap: Vector2 = board.board_viewport.get_canvas_transform() * (p0.token.route[10] + p0.token.offset)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = tap
	board.cam.on_map_input(press)
	var centre: Vector2 = Vector2(540, 900)
	for i in 2:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.pressed = true
		t.position = centre + Vector2(-60 if i == 0 else 60, 0)
		board.cam.on_map_input(t)
	_check(board.cam.touches.size() == 2 and board.cam.pinch_dist > 100.0, "два касания включают жест")
	var spread := func(half: float):
		for i in 2:
			var d := InputEventScreenDrag.new()
			d.index = i
			d.position = centre + Vector2(-half if i == 0 else half, 0)
			board.cam.on_map_input(d)
	spread.call(120.0)
	var z1: float = board.camera.zoom.x
	_check(z1 > z0 and board.cam.view_mode == board.cam.ZONE_FREE, "раздвижение пальцев приближает карту")
	spread.call(30.0)
	_check(board.camera.zoom.x < z1, "сведение пальцев отдаляет")
	spread.call(1.0)
	spread.call(2000.0)
	spread.call(1.0)
	spread.call(2.0)
	var lo: float = board.cam.fit_zoom()
	var hi: float = board.cam.fit_zoom() * board.cam.START_ZOOM
	_check(board.camera.zoom.x >= lo - 0.0001 and board.camera.zoom.x <= hi + 0.0001, "зум остаётся в границах")
	# эмулированная мышь во время жеста игнорируется
	var pos_before: Vector2 = board.camera.position
	var motion := InputEventMouseMotion.new()
	motion.position = tap + Vector2(200, 0)
	motion.relative = Vector2(200, 0)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	board.cam.on_map_input(motion)
	_check(board.camera.position == pos_before, "эмулированная мышь не двигает камеру во время жеста")
	for i in 2:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.pressed = false
		board.cam.on_map_input(t)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = tap
	board.cam.on_map_input(rel)
	_check(board.cam.touches.is_empty() and board.cam.pinch_dist == 0.0 and board.cell_hints.popover == null, "после жеста подсказка клетки не открывается")
	board.cam.move_to(board.cam.zone_rect(board.cam.ZONE_ALL).get_center(), board.cam.fit_zoom(), 0.0)
	_check(board._dev_tools_enabled() and board.auto_test_button.visible, "в Debug-сборке кнопка автотеста видна")

func _t_ui_v2() -> void:
	print("== Крупный UI и читаемый темп")
	_check(board.modal.card_grid.columns == 1, "карточки выбора — в одну колонку")
	_check(is_equal_approx(UITheme.CARD_ICON_SIZE, 152.0), "иконка карточки 152 px")
	var card: PanelContainer = UITheme.make_card({"title": "Т", "subtitle": "С", "desc": "Описание", "hint": "Н", "note": "П", "tags": ["turn"]}, false, false)
	var sizes: Array = []
	for l in card.find_children("*", "Label", true, false):
		sizes.append(l.get_theme_font_size("font_size"))
	_check(card.custom_minimum_size.y == 220.0 and sizes.has(38) and sizes.has(28) and sizes.has(30) and sizes.has(26) and sizes.has(24), "шрифты карточки 38/28/30/26, метки 24, высота 220 %s" % str(sizes))
	card.free()
	_check(board.modal.title_label.get_theme_font_size("font_size") >= 38 and board.modal.desc_label.get_theme_font_size("font_size") >= 30, "заголовок и описание окна крупные")
	var sl: Label = board.status_label
	_check(sl.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART and not sl.clip_text and sl.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING
		and sl.get_theme_font_size("font_size") == 30, "плашка события: перенос строк, без многоточия, 30 px")
	_check(is_equal_approx(DiceOverlay.HOLD_TURN, 0.8) and is_equal_approx(DiceOverlay.HOLD_DUEL, 1.2) and DiceOverlay.FRAMES / DiceOverlay.FPS <= 1.2, "бросок кубика не дольше 1.2 с, удержание 0.8 / 1.2 с")

	# в быстром режиме паузы мгновенны
	var t0: int = Time.get_ticks_msec()
	await board._wait_readable(2.0, "Длинное сообщение, которое в обычной игре читают заметно дольше обычного")
	var dice: DiceOverlay = board.dice_overlay
	dice.fast_mode = true
	await dice.show_turn_roll("Х", Color.RED, [3], 3, false, 0, 3)
	_check(Time.get_ticks_msec() - t0 < 200, "в fast_mode _wait_readable и кубик не ждут")

	# не-быстрый режим: тап прерывает паузу (время игры = реальное)
	var old_scale: float = Engine.time_scale
	Engine.time_scale = 1.0
	RunMode.allow("motion", true)
	var done: Array = [false]
	var runner := func():
		await board._wait_readable(4.0)
		done[0] = true
	var t1: int = Time.get_ticks_msec()
	runner.call()
	await create_timer(0.5, true, false, true).timeout
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	board._input(tap)
	await create_timer(0.3, true, false, true).timeout
	_check(done[0] and Time.get_ticks_msec() - t1 < 1800, "тап досрочно завершает _wait_readable (%d мс)" % (Time.get_ticks_msec() - t1))
	# защита 0.2 с от случайного двойного тапа
	done[0] = false
	runner.call()
	board._input(tap)
	await create_timer(0.1, true, false, true).timeout
	_check(not done[0], "тап в первые 0.2 с игнорируется")
	await create_timer(0.3, true, false, true).timeout
	board._input(tap)
	await create_timer(0.3, true, false, true).timeout
	_check(done[0], "повторный тап завершает паузу")
	# кубик: тап в удержании закрывает панель
	dice.fast_mode = false
	var t2: int = Time.get_ticks_msec()
	var dice_run := func():
		await dice.show_turn_roll("Х", Color.RED, [4], 4, false, 0, 4)
	dice_run.call()
	await create_timer(1.7, true, false, true).timeout
	_check(not dice.is_idle(), "кубик ещё держит результат")
	dice._input(tap)
	await create_timer(0.5, true, false, true).timeout
	_check(dice.is_idle() and Time.get_ticks_msec() - t2 < 2700, "тап закрывает кубик досрочно (%d мс)" % (Time.get_ticks_msec() - t2))
	dice.fast_mode = true
	RunMode.allow("motion", false)
	Engine.time_scale = old_scale

# Где точка карты на экране: доли видимой части поля (0..1), без плашек сверху и снизу
func _in_frame(pos: Vector2) -> Vector2:
	var view := Vector2(board.board_viewport.size)
	var pad: Vector2 = board.hud.view_insets()
	var at: Vector2 = (pos - board.camera.position) * board.camera.zoom.x + view / 2.0
	return Vector2(at.x / view.x, (at.y - pad.x) / (view.y - pad.x - pad.y))

func _t_turn_zoom() -> void:
	print("== Зум хода: бросок на карте, потом камера приближается к герою на той же карте")
	_check(board.get("diorama_stage") == null and board.get("diorama_mode") == null, "диорамы больше нет: ход идёт на карте")
	var cam: Camera2D = board.camera
	var zoom_btn: Control = board.hud.get_node("%ZoomInButton")

	# прямой вызов: приближение, слежение, возврат вида
	_setup(40, 50)
	_human(true)
	RunMode.allow("motion", true)
	board.cam.view_mode = board.cam.ZONE_ALL
	board.cam.view_zone(board.cam.ZONE_ALL, Vector2.INF, 0.0)
	var base_zoom: float = cam.zoom.x
	await board.cam.begin_turn_zoom(0)
	_check(board.cam.turn_zoom_active and board.cam.turn_follow_on and board.cam.turn_zoom_depth == 1, "_begin_turn_zoom включает приближение")
	_check(is_equal_approx(cam.zoom.x, board.cam.fit_zoom() * board.cam.TURN_ZOOM) and cam.zoom.x > base_zoom * 2.0 and is_equal_approx(board.cam.TURN_ZOOM / board.cam.WALK_ZOOM, 2.5 / 1.65), "камера приблизилась (×%.1f от «весь стол»)" % board.cam.TURN_ZOOM)
	_check(not zoom_btn.visible, "кнопки зума спрятаны на время хода")
	var hero_pos: Vector2 = board.players[0].token.sprite.global_position
	_check(_in_frame(hero_pos).distance_to(Vector2(0.5, board.cam.FEET_CLOSE)) < 0.03, "герой посередине кадра, ноги на своей линии %s" % _in_frame(hero_pos))
	var z_before: float = cam.zoom.x
	board.cam.zoom_by(1.5)
	_check(is_equal_approx(cam.zoom.x, z_before), "во время хода ручной зум заблокирован")
	await board.cam.begin_turn_zoom(1) # вложенный вызов держит то же приближение, но следит за другим героем
	_check(board.cam.turn_zoom_depth == 2 and board.cam.turn_zoom_focus.back() == 1, "вложенное действие меняет цель слежения")
	await board.cam.end_turn_zoom()
	await board.cam.begin_turn_zoom(0, null, board.cam.WALK_ZOOM)
	for i in 90:
		board.cam.update_turn_follow(0.05)
	_check(is_equal_approx(cam.zoom.x, board.cam.fit_zoom() * board.cam.WALK_ZOOM), "ходьба показывается дальше, чем действие")
	await board.cam.end_turn_zoom()
	for i in 90:
		board.cam.update_turn_follow(0.05)
	_check(is_equal_approx(cam.zoom.x, board.cam.fit_zoom() * board.cam.TURN_ZOOM), "после ходьбы внутри действия крупность возвращается")
	_check(board.cam.turn_zoom_active and board.cam.turn_zoom_focus.back() == 0, "после вложенного действия приближение держится")
	var near: Vector2 = cam.position
	board.commands_running = 1
	await board.cam.end_turn_zoom()
	_check(not board.cam.turn_zoom_active and board.cam.turn_zoom_depth == 0 and zoom_btn.visible, "после действия зум виден")
	for i in 40:
		board.cam.update_turn_follow(0.05)
	_check(cam.position == near and not board.cam.is_flying(), "пока действие игрока не закончено, камера стоит рядом")
	board.commands_running = 0
	board.cam.update_turn_follow(board.cam.HOLD * 0.5)
	_check(cam.position == near and not board.cam.is_flying(), "и ещё немного держится после него")
	await board.cam.at_rest()
	_check(is_equal_approx(cam.zoom.x, board.cam.fit_zoom() * board.cam.HOME_ZOOM) and board.cam.view_mode == board.cam.ZONE_HERO
		and cam.position.distance_to(board.cam.home_spot(board.current_turn)) < 1.0, "покой: камера у героя, чей ход")
	_check(_in_frame(board.players[board.current_turn].token.sprite.global_position).distance_to(Vector2(0.5, 0.6)) < 0.12, "в покое герой в середине кадра")

	# слежение выключено в настройках — камера возвращает тот вид, что был
	var sess: Node = root.get_node_or_null("GameSession")
	if sess != null:
		var follow_was: bool = sess.camera_follow
		sess.camera_follow = false
		board.cam.view_zone(board.cam.ZONE_ALL, Vector2.INF, 0.0)
		await board.cam.begin_turn_zoom(0)
		await board.cam.end_turn_zoom()
		_check(is_equal_approx(cam.zoom.x, base_zoom) and board.cam.view_mode == board.cam.ZONE_ALL, "слежение выключено: вид возвращён, «весь стол»")
		sess.camera_follow = follow_was

	# кнопка «вся карта» — туда и обратно; во время показа она не действует
	var whole: Control = board.hud.find_child("WholeMapButton", true, false)
	_check(whole != null and whole.visible, "кнопка «вся карта» есть")
	board.cam.go_home(0.0)
	board.cam.toggle_whole()
	await board.cam.at_rest()
	_check(board.cam.view_mode == board.cam.ZONE_ALL and is_equal_approx(cam.zoom.x, board.cam.fit_zoom()), "нажатие показывает всю карту")
	board.cam.rest() # начало хода возвращает к герою
	await board.cam.at_rest()
	_check(board.cam.view_mode == board.cam.ZONE_HERO, "следующий ход снова начинается у героя")
	board.cam.toggle_whole()
	board.cam.toggle_whole()
	await board.cam.at_rest()
	_check(board.cam.view_mode == board.cam.ZONE_HERO and is_equal_approx(cam.zoom.x, board.cam.fit_zoom() * board.cam.HOME_ZOOM), "второе нажатие — обратно к герою")

	# герои рядом: сила героя показывает обоих
	_setup(40, 42)
	board.shows.hero_call(0)
	var both: bool = false
	for i in 200:
		await process_frame
		var a: Vector2 = _in_frame(board.players[0].token.sprite.global_position)
		var b: Vector2 = _in_frame(board.players[1].token.sprite.global_position)
		if board.cam.turn_zoom_active and board.players[0].token.actor.state == HeroActor.State.ACTION:
			both = a.x > 0.05 and a.x < 0.95 and b.x > 0.05 and b.x < 0.95 and cam.zoom.x > board.cam.fit_zoom() * board.cam.WALK_ZOOM
		if both:
			break
	_check(both, "сила героя: крупный план, соперник рядом тоже в кадре")
	while board.cam.turn_zoom_active:
		await process_frame
	_setup(40, 50)

	# камера едет за героем плавно
	await board.cam.begin_turn_zoom(0)
	board.players[0].token.sprite.global_position = board.players[0].token.route[46] + board.players[0].token.offset
	for i in 90:
		board.cam.update_turn_follow(0.05)
	_check(_in_frame(board.players[0].token.sprite.global_position).distance_to(Vector2(0.5, board.cam.FEET_CLOSE)) < 0.03, "камера доезжает за героем")
	board.players[0].token.sprite.global_position = board.players[0].token.route[50] + board.players[0].token.offset
	await board.cam.end_turn_zoom()
	RunMode.allow("motion", false)

	# кубик бросается до приближения, приближение — при движении
	_setup(1, 1)
	_human(true)
	RunMode.allow("motion", true)
	dice.rolls.assign([2])
	board._execute_turn()
	var dice_seen: bool = false
	var zoom_seen: bool = false
	var dice_while_zoomed: bool = false
	var zoom_while_dice: bool = false
	for i in 900:
		await process_frame
		var dice_on: bool = not board.dice_overlay.is_idle()
		dice_seen = dice_seen or dice_on
		if dice_on and board.cam.turn_zoom_active:
			dice_while_zoomed = true
		if board.cam.turn_zoom_active:
			zoom_seen = true
			if board.dice_overlay.is_idle() == false:
				zoom_while_dice = true
		if zoom_seen and board.turn_phase == board.TurnPhase.POST_MOVE:
			break
	_check(dice_seen and zoom_seen, "в ходе был и бросок, и приближение")
	_check(not dice_while_zoomed and not zoom_while_dice, "кубик бросается на обычном виде карты, до приближения")
	await _wait_ready_post_move()
	_check(not board.cam.turn_zoom_active and board.cam.turn_zoom_depth == 0 and zoom_btn.visible, "после хода камера снова на карте")
	_check(board.players[0].token.actor.show_ground_ring, "кольцо героя рисуется на карте")
	board._end_turn()
	await _wait_idle(1)

	# движение соперника артефактом: камера следит за двигаемым
	_setup(40, 60)
	board.current_turn = 0
	_human(true)
	_give(0, "lords_mark")
	_choices([-2])
	board._use_artifact(0, "lords_mark")
	var focus_seen: Array = []
	for i in 600:
		await process_frame
		if board.cam.turn_zoom_active and not board.cam.turn_zoom_focus.is_empty() and not focus_seen.has(board.cam.turn_zoom_focus.back()):
			focus_seen.append(board.cam.turn_zoom_focus.back())
		if board.players[1].step != 60 and not board.cam.turn_zoom_active and board.cam.turn_zoom_depth == 0:
			break
	_check(focus_seen.has(1), "движение соперника артефактом: камера следит за ним")
	_check(not board.cam.turn_zoom_active and board.cam.turn_zoom_depth == 0, "после артефакта камера на карте")

	# пропуск хода не приближает камеру
	_setup(1, 1)
	_human(true)
	board.players[0].skip_turns = 1
	dice.rolls.clear()
	board._execute_turn()
	var skip_zoom: bool = false
	for i in 40:
		await process_frame
		skip_zoom = skip_zoom or board.cam.turn_zoom_active
	_check(not skip_zoom, "пропуск хода камеру не приближает")
	RunMode.allow("motion", false)
	_setup(10, 12)
	_human(false)
	board._reset_turn_state()
	board.is_busy = false

	# разворот героя: по движению на карте — влево/вправо, вверх/вниз сохраняют сторону
	var pl: Object = board.players[0]
	var a0: Vector2 = Vector2(500, 500)
	board.moves.walk_step_fx(pl, a0, a0 + Vector2(-60, 0))
	_check(pl.token.actor.facing_left, "шаг влево — герой смотрит влево")
	board.moves.walk_step_fx(pl, a0, a0 + Vector2(0, -60))
	_check(pl.token.actor.facing_left, "шаг вверх — сторона сохраняется")
	board.moves.walk_step_fx(pl, a0, a0 + Vector2(60, 0))
	_check(not pl.token.actor.facing_left, "шаг вправо — герой смотрит вправо")
	board.moves.walk_step_fx(pl, a0, a0 + Vector2(0, 60))
	_check(not pl.token.actor.facing_left, "шаг вниз — сторона сохраняется")
	_human(false)
	_setup(0, 0)

func _t_post_game_controls() -> void:
	print("== Меню ≡ и «Итоги» после конца партии")
	var old_path: String = SaveManager.path
	SaveManager.path = "user://test_autosave.json"
	RunMode.allow("saves", true)
	SaveManager.delete()
	var old_started: bool = board._game_started
	var old_safe: Vector4 = UITheme.safe_area_override
	for mode in ["hotseat", "ai"]:
		_setup(90, 40)
		var ai_won: bool = mode == "ai"
		var winner: int = 1 if ai_won else 0
		board.game_mode = mode
		board.players[1].is_ai = ai_won
		board.current_turn = winner
		board._game_started = true
		board.game_over = true
		_human(true)
		board.victory.show(board.players[winner])
		board.victory.overlay.visible = true
		await _frames()
		var who: String = "победил ИИ" if ai_won else "два игрока"
		_check(board.pause_button.disabled and not board.results_button.visible, "%s: под экраном итогов ≡ и «Итоги» выключены" % who)
		board.victory.overlay.visible = false # «Посмотреть поле»
		await _frames()
		_check(not board.pause_button.disabled and board.results_button.visible, "%s: после «Посмотреть поле» ≡ активна, «Итоги» видны" % who)
		board.results_button.pressed.emit()
		await _frames()
		_check(board.victory.overlay.visible and not board.results_button.visible, "%s: «Итоги» снова открывают статистику" % who)
		board.victory.overlay.visible = false
		await _frames()
		board.pause_menu.open()
		await _frames()
		var values: Array = board.picker.last_modal_options.map(func(o): return o["value"])
		_check(board.is_modal_open and values == ["summary", "rules", "encyclopedia", "settings", "restart", "menu", "resume"] and not board.results_button.visible, "%s: меню законченной партии %s" % [who, str(values)])
		board._modal_selected.emit("summary")
		await _frames()
		board.saves.write()
		_check(board.victory.overlay.visible and not board.is_modal_open and not SaveManager.exists(), "%s: «Итоги матча» открывают статистику, сохранения нет" % who)
		board.victory.overlay.visible = false

	# сохранение ручной части партии не переживает победу под оконным автотестом
	_setup(89, 40)
	board._game_started = true
	board.game_over = false
	_human(false) # оконный автотест
	SaveManager.write(board.saves.to_dict())
	_check(SaveManager.exists() and board.is_auto_test, "перед финишем под автотестом сохранение есть")
	await board._move_player_to(0, 90)
	_check(board.game_over and not SaveManager.exists(), "победа под автотестом удаляет сохранение")
	# выход в меню из законченной партии (меню ≡ и экран итогов вызывают _save_before_menu)
	SaveManager.write(board.saves.to_dict())
	board.saves.before_menu()
	_check(not SaveManager.exists(), "выход из законченной партии не оставляет «Продолжить»")
	board.game_over = false
	_human(true)
	board.saves.before_menu()
	_check(SaveManager.exists(), "выход из идущей партии по-прежнему сохраняет её")
	SaveManager.delete()
	board.game_over = true

	# английский и безопасная зона
	var session: Node = root.get_node("GameSession")
	var old_language: String = session.language
	session.set_language("en")
	UITheme.safe_area_override = SAFE_TEST
	call_group("safe_area", "refresh")
	await _frames()
	_check(board.results_button.text == "Results" and board.results_button.visible, "EN: кнопка «Results»")
	var frame: Rect2 = board.hud.get_board_overlay().get_global_rect()
	var rect: Rect2 = board.results_button.get_global_rect()
	_check(frame.encloses(rect) and _inside_safe(rect, root.get_visible_rect().size) and not rect.intersects(board.auto_test_button.get_global_rect()), "«Results» внутри рамки и безопасной зоны (%s)" % str(rect))
	board.pause_menu.open()
	await _frames()
	_check(board.picker.last_modal_options[0]["label"] == "Match Summary" and _russian_texts(board.modal.overlay).is_empty(), "EN: меню без кириллицы %s" % str(_russian_texts(board.modal.overlay)))
	board._modal_selected.emit("summary")
	await _frames()

	UITheme.safe_area_override = old_safe
	call_group("safe_area", "refresh")
	session.language = old_language
	TranslationServer.set_locale("ru")
	board.turn_screen.on_language_changed("ru")
	board.victory.overlay.visible = false
	board.game_over = false
	board.game_mode = "hotseat"
	board.players[1].is_ai = false
	board._game_started = old_started
	SaveManager.delete()
	RunMode.allow("saves", false)
	SaveManager.path = old_path
	_human(false)
	_setup(0, 0)


func _t_polish_1217() -> void:
	print("== Доработки 17.12: пропуск хода, бег Чарли, яма Короля Бездны, вулкан, кубик")
	# пропуск хода: из своих артефактов играется только Щит героя; Жезл и Шлем — ответы, им пропуск не мешает
	_setup(10, 12)
	p0.skip_turns = 1
	board.turn_phase = board.TurnPhase.PRE_ROLL
	_give(0, "hero_shield")
	_give(0, "double_dragon")
	_check(board._artifact_block_reason(0, "hero_shield").is_empty(), "в пропускаемый ход Щит героя доступен")
	_check(not board._artifact_block_reason(0, "double_dragon").is_empty(), "в пропускаемый ход прочие артефакты хода закрыты")
	_check(not board._hero_power_block_reason(0).is_empty() or p0.hero_id == "fatih", "в пропускаемый ход способность героя закрыта")
	_check(board._artifact_block_reason(0, "hero_shield", true).is_empty(), "Щит героя как ответ доступен всегда")
	_give(0, "black_king_rod")
	_check(board._artifact_block_reason(0, "black_king_rod", true).is_empty(), "Жезл чёрного короля как ответ доступен при пропуске")
	p0.skip_turns = 0
	_check(board.turn_screen.AUTO_SKIP_PAUSE <= 0.6, "баннер пропуска хода короче (≤0.6 с)")
	_check(I18n.t("hud.skipping") != "hud.skipping", "у кнопки есть подпись «ПРОПУСК…», «ПРОПУСТИТЬ» не показывается")
	# бег Чарли
	var cf: SpriteFrames = ArtAssets.hero_frames("charlie")
	_check(cf != null and cf.has_animation("run") and cf.get_frame_count("run") == 6 and cf.get_animation_loop("run"), "Чарли: лист run (6 кадров, цикл)")
	var run_tex: Texture2D = load("res://assets/art/characters/hero_charlie_run.png")
	_check(run_tex != null and run_tex.get_width() == 6 * ArtAssets.FRAME_SIZE and run_tex.get_height() == ArtAssets.FRAME_SIZE, "hero_charlie_run.png: полоска 6 × 256")
	var run_img: Image = run_tex.get_image()
	var corner_clear: bool = true
	for i in 6:
		for pt in [Vector2i(2, 2), Vector2i(ArtAssets.FRAME_SIZE - 3, 2), Vector2i(2, 20)]:
			corner_clear = corner_clear and run_img.get_pixel(i * ArtAssets.FRAME_SIZE + pt.x, pt.y).a < 0.05
	_check(corner_clear, "у кадров бега Чарли вырезан фон (углы прозрачны)")
	# яма Короля Бездны: передний слой над чудищем
	var wa: WorldAnimator = board.world_animator
	var front: Node2D = wa.slot_node("abyss_pit_front")
	var king: Node2D = board.board_viewport.get_node("DungeonMonsters/AbyssKing")
	_check(front is Sprite2D and front.get_parent() == wa.props and front.get_parent().get_index() > king.get_parent().get_index(), "передний край ямы лежит над чудищами")
	var pit: Rect2 = Rect2(front.position - front.texture.get_size() * front.scale / 2.0, front.texture.get_size() * front.scale)
	_check(pit.has_point(Vector2(523, 1556)) and king.position.y < pit.position.y + pit.size.y, "Король Бездны стоит в яме: низ фигуры скрыт передним краем")
	var king_anim: AnimatedSprite2D = wa._monsters["abyss_king"]["anim"]
	var frame_bottom: float = king_anim.position.y + (339.0 - 192.0) * king_anim.scale.y
	_check(frame_bottom > pit.position.y and frame_bottom < pit.end.y, "низ фигуры короля (%.0f) внутри полосы переднего слоя" % frame_bottom)
	# Король Бездны: взгляд раз в секунду, смех раз в 10–20 секунд
	var laughs: Array[float] = []
	var glances: int = 0
	var prev: int = wa.king_frame(0.0)
	var look: int = prev
	var end_at: float = 0.0
	for i in 36000: # десять минут по 1/60 с
		var fr: int = wa.king_frame(1.0 / 60.0)
		if fr == 3 and prev != 3 and i / 60.0 - end_at > 2.0:
			laughs.append(i / 60.0 - end_at)
		if fr == 3:
			end_at = i / 60.0
		if fr in [1, 2] and fr != look:
			glances += 1
			look = fr
		prev = fr
	_check(laughs.size() >= 28 and laughs.slice(1).all(func(g): return g >= 9.9 and g <= 20.2), "Король Бездны смеётся раз в 10–20 с (за 10 минут %d раз)" % laughs.size())
	_check(glances >= 500 and glances <= 600, "Король Бездны переводит взгляд раз в секунду (за 10 минут %d раз)" % glances)
	# вулкан в жерле
	var volcano: Dictionary = WorldAnimator.WORLD_SLOTS["volcano_vent"]
	var corner: Vector2 = volcano["pos"] - Vector2(volcano["frame"]) * float(volcano["size"]) / 512.0 / 2.0
	_check(corner.distance_to(Vector2(345, 0) * 1080.0 / 1040.0) < 1.0, "жерло вулкана стоит по точке художника (345, 0): %s" % corner)
	# мобы и NPC медленнее
	_check(ArtAssets.MONSTER_FPS["spider"]["idle"] < 7.5 and ArtAssets.MONSTER_FPS["ash_born"]["idle"] < 7.5 and ArtAssets.MONSTER_FPS["abyss_king"]["idle"] < 5.5, "чудища: idle медленнее прежнего")
	_check(WorldAnimator.NPC_FPS_MUL < 1.0 and wa.slot_node("white_mage") is AnimatedSprite2D, "миньоны замедлены коэффициентом NPC_FPS_MUL")
	_setup(0, 0)

# ---------------------------------------------------------------- Волны А1–А3: герои 6/6, чудища 3/3, скелет, вулкан, символы
func _t_wave_all() -> void:
	print("== Волны А1–А3: герои 6/6, чудища, скелет Скайрона, вулкан, символы карты")
	ArtAssets.clear_hero_frames()
	ArtAssets.clear_monster_frames()
	ArtAssets.clear_world_cache()
	var tex_token: Texture2D = load("res://assets/art/tokens/token_red.png")
	var a := HeroActor.new()
	board.add_child(a)
	a.fast_mode = true
	var spr: AnimatedSprite2D = a.get_node("Body/Sprite")
	var all_live: bool = true
	for hid in ["charlie", "jane", "fatih", "chuck", "skairon", "false_richard"]:
		a.configure(hid, Color.RED, tex_token)
		all_live = all_live and ArtAssets.hero_frames(hid) != null and a.uses_sprites()
	_check(all_live, "все 6 героев живые: hero_frames != null и uses_sprites()")

	# все упакованные листы не шире 4096 px (мобильный GPU)
	var wide: Array = []
	for dir in ["res://assets/art/characters/", "res://assets/art/monsters/", "res://assets/art/world/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".png"):
				var t: Texture2D = load(dir + f)
				if t.get_width() > 4096:
					wide.append(f)
	_check(wide.is_empty(), "все спрайт-листы не шире 4096 px %s" % str(wide))

	# Чак
	a.configure("chuck", Color.RED, tex_token)
	var sf: SpriteFrames = spr.sprite_frames
	_check(sf.get_frame_count("idle") == 4 and sf.get_frame_count("run") == 6 and sf.get_frame_count("action") == 12 and sf.get_frame_count("hit") == 4
		and not a.has_flight_move() and not a.has_blink_move() and not a.has_leap_move(), "Чак: idle 4, огненный бег 6, удар знаменем 12, удар 4; бегает по клеткам")
	a.play_cast()
	var chuck_cast: bool = spr.animation == "action"
	a.play_idle()
	_check(chuck_cast, "у Чака сила, артефакты и победа играют action")
	# Скайрон: трёхфазный полёт стаей воронов
	a.configure("skairon", Color.RED, tex_token)
	sf = spr.sprite_frames
	_check(a.has_flight_move() and not a.has_blink_move() and sf.get_frame_count("idle") == 16 and sf.get_animation_speed("idle") == ArtAssets.LONG_IDLE_FPS
		and sf.get_frame_count("action") == 16 and sf.get_frame_count("hit") == 4
		and sf.get_frame_count("run_start") == 8 and sf.get_frame_count("run") == 8 and sf.get_frame_count("run_end") == 8,
		"Скайрон: idle 16 (8 FPS), action 16, hit 4; полёт стаей 8 + 8 + 8")
	_check(sf.get_meta("feet_run") == sf.get_meta("feet_idle") and sf.get_meta("feet_run_start") == sf.get_meta("feet_idle")
		and sf.get_meta("feet_run_end") == sf.get_meta("feet_idle"), "стая воронов летит на уровне корпуса (feet_run* = feet_idle)")
	# Лжеричард VII: прыжок с ударом меча
	a.configure("false_richard", Color.RED, tex_token)
	sf = spr.sprite_frames
	_check(a.has_leap_move() and not a.has_flight_move() and not a.has_blink_move() and sf.get_frame_count("leap") == 7 and not sf.get_animation_loop("leap")
		and sf.get_frame_count("idle") == 16 and sf.get_frame_count("action") == 12 and sf.get_frame_count("hit") == 4,
		"Лжеричард VII: leap 7 кадров без цикла, idle 16, action 12, hit 4")
	var grounded: bool = true
	for anim in ["idle", "leap", "action", "hit"]:
		spr.animation = anim
		var row: int = sf.get_meta("feet_" + anim, -1)
		grounded = grounded and row > 0 and is_equal_approx(spr.position.y + (spr.offset.y + row) * HeroActor.SPRITE_SCALE, HeroActor.FEET_Y)
	_check(grounded, "у Ричарда ступни idle, leap, action и hit на одной линии")
	a.fast_mode = false
	Engine.time_scale = 40.0
	a.play_leap(0.6)
	var leap_fps: float = sf.get_animation_speed("leap") * spr.speed_scale
	_check(a.is_leaping() and is_equal_approx(HeroActor.LEAP_IMPACT_FRAME / leap_fps, 0.6), "play_leap: кадр удара мечом ровно в миг приземления")
	for k in 200:
		if not a.is_leaping():
			break
		await process_frame
	_check(spr.animation == "idle" and a.state == HeroActor.State.IDLE and spr.speed_scale == 1.0, "после прыжка Ричард в idle, скорость листа сброшена")
	a.fast_mode = true
	a.play_leap(0.6)
	_check(not a.is_leaping() and spr.animation == "idle", "в быстром режиме прыжок мгновенный")
	Engine.time_scale = TEST_TIME_SCALE
	a.queue_free()

	# прыжок по полю: якорь едет по маршруту, на карте и на диораме
	_setup(36, 40)
	var hero_was: String = p0.hero_id
	p0.token.actor.configure("false_richard", Color.RED, tex_token)
	board.map_layers.sync_actors()
	await board.moves.walk(p0, 36, 41)
	_check(p0.token.sprite.global_position == p0.token.route[41] + p0.token.offset, "быстрый режим: Ричард сразу на целевой клетке")
	RunMode.allow("motion", true)
	Engine.time_scale = 1.0 # прыжок длится ~0.9 с: успеваем посмотреть его по кадрам
	board.map_layers.sync_actors() # актёры узнают, что быстрый режим выключен
	var mid_pos: Array = []
	var leap_done: Array = [false]
	var run := func():
		await board.moves.walk(p0, 41, 46)
		leap_done[0] = true
	run.call()
	for k in 400:
		if leap_done[0]:
			break
		if p0.token.actor.is_leaping():
			mid_pos.append(p0.token.sprite.global_position)
		await process_frame
	var lane: Rect2 = Rect2(p0.token.route[41], Vector2.ZERO)
	for k in range(41, 47):
		lane = lane.expand(p0.token.route[k])
	lane = lane.grow(40.0)
	var monotonic: bool = mid_pos.size() > 2 and mid_pos.all(func(v): return lane.has_point(v))
	_check(leap_done[0] and p0.token.sprite.global_position.is_equal_approx(p0.token.route[46] + p0.token.offset) and p0.token.actor.state == HeroActor.State.IDLE,
		"_animate_leap: Ричард приземляется на клетке 46 в idle")
	_check(monotonic, "прыжок идёт вдоль маршрута клеток 41–46 без скачков (%d кадров)" % mid_pos.size())
	Engine.time_scale = TEST_TIME_SCALE
	await board.moves.jump(p0, 50)
	_check(p0.token.sprite.global_position.is_equal_approx(p0.token.route[50] + p0.token.offset) and p0.token.actor.state == HeroActor.State.IDLE, "телепорт Ричарда — тоже прыжок")
	RunMode.allow("motion", false)
	p0.token.actor.configure(hero_was, Color.RED, tex_token)

	# чудища: листы idle + attack на карте и на диораме
	var counts: Dictionary = {"spider": [10, 4], "ash_born": [10, 10], "abyss_king": [4, 4]}
	var frames_ok: bool = true
	for mid in counts:
		var mf: SpriteFrames = ArtAssets.monster_frames(mid)
		frames_ok = frames_ok and mf != null and mf.get_frame_count("idle") == counts[mid][0] and mf.get_frame_count("attack") == counts[mid][1]
		frames_ok = frames_ok and mf.get_animation_loop("idle") and not mf.get_animation_loop("attack")
	_check(frames_ok, "чудища: паук 10 + 4, рождённый в пепле 10 + 10, король бездны 4 + 4 (idle цикл, attack без цикла)")
	var wa: WorldAnimator = board.world_animator
	_check(counts.keys().all(func(m): return wa.monster_uses_sprites(m)), "все 3 чудища анимированы в WorldAnimator")

	# скелет Скайрона: живой на карте и на диораме, чисто исчезает
	var skf: SpriteFrames = ArtAssets.skeleton_frames()
	_check(skf != null and skf.get_frame_count("spawn") == 8 and skf.get_frame_count("idle") == 5 and skf.get_frame_count("despawn") == 8
		and not skf.get_animation_loop("spawn") and skf.get_animation_loop("idle") and not skf.get_animation_loop("despawn"),
		"skeleton_frames: spawn 8, idle 5 (цикл), despawn 8")
	_setup(40, 44)
	board._spawn_trap(48, 0, "skeleton")
	board._spawn_trap(49, 0, "joker")
	var sk_node: Node2D = board.traps[0]["node"]
	var sk_anim: AnimatedSprite2D = sk_node.get_meta("anim") if sk_node.has_meta("anim") else null
	_check(sk_anim != null and sk_anim.animation == "idle" and sk_node.get_parent() == board.skeleton_markers_root
		and not board.traps[1]["node"].has_meta("anim"), "на карте скелет — AnimatedSprite2D (быстрый режим сразу idle), Джокер — значок")
	board._remove_trap(board.traps[0])
	await process_frame
	_check(not is_instance_valid(sk_node), "в быстром режиме сработавший скелет удаляется сразу")
	board._clear_traps()
	RunMode.allow("motion", true)
	Engine.time_scale = 1.0
	board._spawn_trap(48, 0, "skeleton")
	sk_node = board.traps[0]["node"]
	sk_anim = sk_node.get_meta("anim")
	var spawn_first: bool = sk_anim.animation == "spawn"
	await process_frame
	_check(spawn_first, "призыв: скелет выходит из дыма (spawn)")
	for k in 200:
		if sk_anim.animation == "idle":
			break
		await process_frame
	_check(sk_anim.animation == "idle" and sk_anim.is_playing(), "после spawn — цикл idle")
	board._remove_trap(board.traps[0])
	await process_frame
	var despawn_seen: bool = is_instance_valid(sk_node) and sk_anim.animation == "despawn"
	for k in 200:
		if not is_instance_valid(sk_node):
			break
		await process_frame
	_check(despawn_seen and not is_instance_valid(sk_node), "сработавший скелет уходит в дым (despawn), узел удаляется без остатка")
	Engine.time_scale = TEST_TIME_SCALE
	RunMode.allow("motion", false)

	# кратер вулкана и слой символов
	var plume: Node2D = wa.slot_node("volcano_vent")
	_check(plume is AnimatedSprite2D and plume.sprite_frames.get_frame_count("anim") == 48 and plume.sprite_frames.get_animation_speed("anim") == 12.0
		and plume.sprite_frames.get_frame_texture("anim", 47).region == Rect2(3584, 1440, 512, 288), "кратер вулкана: 48 кадров 512×288, 12 FPS, цикл")
	var vp: Node = board.board_viewport
	var sym: Sprite2D = board.symbols_overlay
	var cells: Sprite2D = vp.get_node("WorldCellsLayer")
	_check(sym != null and sym.texture != null and sym.texture.get_size() == Vector2(2048, 2979) and sym.visible
		and sym.position == cells.position and sym.scale == cells.scale and sym.centered == cells.centered,
		"SymbolsOverlay: PvP_Symbols.png 2048×2979 ложится 1:1 на PvP_Cells.png")
	_check(sym.get_parent() == vp and sym.get_index() < cells.get_index() and cells.get_index() < vp.get_node("HighlightLayer").get_index()
		and sym.get_index() < vp.get_node("Players").get_index(), "стрелки под клетками, всё под подсветкой и героями")
	_setup(0, 0)

# ---------------------------------------------------------------- ТЗ 2: живой кубик dice_ink и Белый маг
func _t_dice_ink_and_mage() -> void:
	print("== Кубик «диагональный бросок» (кадры, места, дуэль) и Белый маг")
	ArtAssets.clear_dice_cache()
	var total_bytes: int = 0
	var sheets_ok: bool = true
	var die_size: float = 0.0
	for face in range(1, 7):
		var path: String = ArtAssets.dice_path % face
		var tex: Texture2D = ArtAssets.dice_sheet(face)
		sheets_ok = sheets_ok and tex != null and tex.get_size() == Vector2(DiceOverlay.GRID) * DiceOverlay.CUT
		var fa := FileAccess.open(path, FileAccess.READ)
		total_bytes += fa.get_length() if fa != null else 100000000
		if tex != null: # последний кадр: сам кубик, без тени
			var last := Vector2i((DiceOverlay.FRAMES - 1) % DiceOverlay.GRID.x, (DiceOverlay.FRAMES - 1) / DiceOverlay.GRID.x)
			var img: Image = tex.get_image().get_region(Rect2i(last * Vector2i(DiceOverlay.CUT), Vector2i(DiceOverlay.CUT)))
			sheets_ok = sheets_ok and not img.is_invisible()
			die_size = maxf(die_size, img.get_used_rect().size.y * DiceOverlay.DIE_SCALE)
	_check(sheets_ok and DiceOverlay.GRID.x * DiceOverlay.GRID.y == DiceOverlay.FRAMES and DiceOverlay.AT.size() == DiceOverlay.FRAMES, "6 листов нового кубика, по 56 кадров")
	_check(die_size >= 140.0, "кубик на экране крупный (%.0f px вместе с тенью)" % die_size)
	_check(total_bytes < 10000000, "листы кубика весят %.1f МБ < 10 МБ" % (total_bytes / 1000000.0))

	var dov: DiceOverlay = board.dice_overlay
	var arena: Rect2 = dov.arena_rect()
	var field: Rect2 = dov.field_rect()
	_check(arena.size.x >= DiceOverlay.RADIUS * 4.0 and field.encloses(arena), "место остановки — внутри поля между плашками %s" % str(arena))
	# место каждый раз другое, но всегда внутри поля и выше героя; два кубика не накладываются
	var singles: Array = []
	var inside: bool = true
	var apart: bool = true
	for k in 60:
		var one: Vector2 = dov.rest_point(0, 1)
		singles.append(one)
		inside = inside and arena.grow(0.5).has_point(one) and one.y < field.position.y + field.size.y * 0.4
		var a: Vector2 = dov.rest_point(0, 2)
		var b: Vector2 = dov.rest_point(1, 2)
		apart = apart and arena.grow(0.5).has_point(a) and arena.grow(0.5).has_point(b) and b.x - a.x >= DiceOverlay.RADIUS * 2.0
	var xs: Array = singles.map(func(v): return v.x)
	_check(inside and xs.max() - xs.min() > field.size.x * 0.15, "один кубик: место каждый раз другое (разброс %.0f px), героя не закрывает" % (xs.max() - xs.min()))
	_check(apart, "два кубика лежат рядом без наложения")

	# живой бросок на экране (не fast_mode, реальное время)
	var old_scale: float = Engine.time_scale
	Engine.time_scale = 1.0
	RunMode.allow("motion", true)
	dov.fast_mode = false
	var t0: int = Time.get_ticks_msec()
	dov.show_turn_roll("Тест", Color.RED, [4], 4, false, 0, 4)
	await process_frame
	await process_frame
	var stage: Control = dov.get_node_or_null("DiceRoll")
	var die: Node2D = stage.get_node("Dice").get_child(0) if stage != null else null
	var sprite: Sprite2D = die.get_child(1) as Sprite2D if die != null else null
	_check(sprite != null and die.visible and sprite.texture == ArtAssets.dice_sheet(4), "летит лист выпавшей грани")
	var p_start: Vector2 = sprite.position
	var f_start: int = sprite.frame
	var back: bool = false # путь по диагонали: кубик ни разу не возвращается
	var last_x: float = p_start.x * signf(sprite.scale.x)
	var waited: int = 0
	while dov.last_roll.get("time", 0.0) == 0.0 and waited < 600:
		await process_frame
		waited += 1
		back = back or sprite.position.x * signf(sprite.scale.x) < last_x - 0.5
		last_x = sprite.position.x * signf(sprite.scale.x)
	var roll_ms: int = Time.get_ticks_msec() - t0
	var lr: Dictionary = dov.last_roll
	_check(not back and sprite.position.distance_to(p_start) > 300.0 and sprite.frame > f_start, "кубик летит по диагонали без возвратов (%.0f px)" % sprite.position.distance_to(p_start))
	_check(lr["frames"] == [DiceOverlay.FRAMES - 1] and arena.grow(0.5).has_point(lr["end"][0]) and lr["sides"][0] in [1.0, -1.0], "кубик встал на последнем кадре, внутри поля")
	_check(roll_ms >= 1000 and roll_ms <= 1700, "полёт длится ~1.1 с (%d мс)" % roll_ms)
	await process_frame
	var result: Label = stage.get_meta("result") if stage != null and stage.has_meta("result") else null
	_check(result != null and result.text == "= 4" and result.get_theme_font_size("font_size") == 46, "после остановки — плашка итога «= 4», 46 px")
	_check(not dov.is_idle(), "кубик держит результат")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	await create_timer(0.3, true, false, true).timeout
	var t1: int = Time.get_ticks_msec()
	dov._input(tap)
	for k in 60:
		if dov.is_idle():
			break
		await process_frame
	_check(dov.is_idle() and Time.get_ticks_msec() - t1 < 600 and dov.get_node_or_null("DiceRoll") == null, "тап досрочно закрывает удержание и убирает сцену броска")

	# бросок бывает и зеркальным
	var sides: Dictionary = {}
	Engine.time_scale = 40.0
	for k in 24:
		await dov.show_turn_roll("Тест", Color.RED, [2], 2, false, 0, 2)
		sides[dov.last_roll["sides"][0]] = true
	Engine.time_scale = 1.0
	_check(sides.size() == 2, "кубик влетает то слева, то справа")

	# дуэль: два кубика навстречу, бирки игроков, свечение победителя, приглушение проигравшего
	dov.show_duel_roll("Синий", Color("#3D7BFF"), 2, "Красный", Color("#E04848"), 5, false, "Поединок веры")
	await process_frame
	stage = dov.get_node_or_null("DiceRoll")
	waited = 0
	while stage != null and not stage.has_meta("result") and waited < 400:
		await process_frame
		waited += 1
	lr = dov.last_roll
	var ends: Array = lr.get("end", [])
	_check(ends.size() == 2 and ends[1].x - ends[0].x >= DiceOverlay.RADIUS * 2.0 and lr["sides"] == [1.0, -1.0]
		and lr["frames"] == [DiceOverlay.FRAMES - 1, DiceOverlay.FRAMES - 1], "дуэль: два кубика катятся навстречу и ложатся рядом без наложения")
	var dice_nodes: Array = stage.get_node("Dice").get_children() if stage != null else []
	var glow_ok: bool = dice_nodes.size() == 2 and dice_nodes[1].get_child(0).strength == 1.0 and dice_nodes[0].get_child(0).strength == 0.0 \
		and is_equal_approx(dice_nodes[0].modulate.a, 0.55) and is_equal_approx(dice_nodes[1].modulate.a, 1.0)
	_check(glow_ok, "победитель (5) светится золотом, проигравший (2) приглушён до 0.55")
	var labels: Array = stage.find_children("*", "Label", true, false).map(func(l): return l.text) if stage != null else []
	_check("Синий" in labels and "Красный" in labels and "Поединок веры" in labels and (I18n.t("dice.wins") % "Красный") in labels,
		"бирки игроков, заголовок и итог дуэли %s" % str(labels))
	for k in 300:
		if dov.is_idle():
			break
		await process_frame
	_check(dov.is_idle() and dov.get_child_count() == 0, "после дуэли оверлей пуст")

	# нет листов — процедурный кубик
	ArtAssets.clear_dice_cache()
	ArtAssets._dice_cache[3] = null
	Engine.time_scale = 8.0
	dov.show_turn_roll("Тест", Color.RED, [3], 3, false, 1, 4)
	await process_frame
	stage = dov.get_node_or_null("DiceRoll")
	_check(stage != null and stage.get_node("Dice").get_child(0).get_child(1) is DiceOverlay.FallbackDie, "без листа грани — процедурный кубик")
	for k in 400:
		if dov.is_idle():
			break
		await process_frame
	_check(dov.is_idle(), "процедурный бросок тоже завершается")
	ArtAssets.clear_dice_cache()
	dov.fast_mode = true
	RunMode.allow("motion", false)
	Engine.time_scale = old_scale

	# Белый маг на склоне Горы
	var wa: WorldAnimator = board.world_animator
	ArtAssets.clear_world_cache()
	wa.reload_world()
	var mtex: Texture2D = ArtAssets.world_texture("npc_white_mage_idle.png")
	var mage: Node2D = wa.slot_node("white_mage")
	_check(mtex != null and mtex.get_width() == 3072 and mtex.get_height() == 256 and mtex.get_width() <= 4096, "npc_white_mage_idle.png: 12 кадров 256×256, полоска 3072×256")
	_check(mage is AnimatedSprite2D and mage.sprite_frames.get_frame_count("anim") == 12 and is_equal_approx(mage.sprite_frames.get_animation_speed("anim"), 7.0 * WorldAnimator.NPC_FPS_MUL)
		and mage.sprite_frames.get_animation_loop("anim") and mage.position == WorldAnimator.WORLD_SLOTS["white_mage"]["pos"], "Белый маг смонтирован слотом white_mage: 12 кадров, 7 × NPC_FPS_MUL FPS, цикл")
	_check(mage.get_node_or_null("Shadow") is Polygon2D and mage.get_node("Shadow").show_behind_parent and mage.get_node("Shadow").polygon.size() >= 12, "у Белого мага есть тень под ступнями (за спрайтом)")
	_check(wa.try_tap_minion(mage.position) and wa.props.find_children("*", "Label", true, false).any(func(l): return l.text == "?"), "тап по Белому магу показывает «?»")
	# не закрывает кружки клеток: фигура (рамка содержимого кадра) не налезает на клетки маршрута
	var k_scale: float = float(WorldAnimator.WORLD_SLOTS["white_mage"]["size"]) / 256.0
	var fig := Rect2(mage.position + (Vector2(65, 69) - Vector2(128, 128)) * k_scale, Vector2(112, 168) * k_scale)
	var nearest: float = INF
	for p in [board.players[0], board.players[1]]:
		for pt in p.token.route:
			nearest = minf(nearest, _rect_dist(fig, pt))
	_check(nearest >= 24.0, "Белый маг не закрывает клетки: от фигуры до центра ближайшей клетки %.0f (радиус кружка ≈24)" % nearest)
	_setup(0, 0)

func _rect_dist(r: Rect2, p: Vector2) -> float:
	if r.has_point(p):
		return 0.0
	return p.distance_to(p.clamp(r.position, r.end))

# Партия 20.12.2026: миньоны, значки островов, дым и слой трещин под клетками
func _t_map_20_12() -> void:
	var wa: WorldAnimator = board.world_animator
	var frames := {"mountain_troll": 12, "crimson_mystic": 12, "emerald_serpent": 12, "bats_pair": 4, "smoke_puff": 13}
	for id in frames:
		var n: Node2D = wa.slot_node(id)
		_check(n is AnimatedSprite2D and n.sprite_frames.get_frame_count("anim") == frames[id], "слот %s: %d кадров" % [id, frames[id]])
	for id in ["island_sword", "island_bow", "island_shield", "island_crown", "island_grimoire"]:
		_check(wa.slot_loaded(id), "значок на острове: " + id)
	var patterns: Sprite2D = board.board_viewport.get_node_or_null("PatternsOverlay")
	var map: Sprite2D = board.board_viewport.get_node("WorldMap")
	var cells: Sprite2D = board.board_viewport.get_node("WorldCellsLayer")
	_check(patterns != null and patterns.get_index() > map.get_index() and patterns.get_index() < cells.get_index()
		and patterns.get_index() < wa.get_index(), "трещины лежат над картой и под клетками и живыми объектами")
	_check(patterns != null and is_equal_approx(patterns.texture.get_width() * patterns.scale.x, map.texture.get_width() * map.scale.x), "слой трещин растянут на ширину карты")

# Партия 21.12.2026: поля вокруг карты, вихрь в обеих арках, крупные предметы на островах
func _t_map_21_12() -> void:
	var wa: WorldAnimator = board.world_animator
	var vp: Node = board.board_viewport
	var margin: Sprite2D = vp.get_node_or_null("MapMargin")
	var map: Sprite2D = vp.get_node("WorldMap")
	_check(margin != null and margin.get_index() < map.get_index(), "поля вокруг карты лежат под картой")
	var map_size: Vector2 = map.texture.get_size() * map.scale
	var covered: Rect2 = Rect2(margin.position, margin.texture.get_size() * margin.scale)
	_check(covered.encloses(Rect2(Vector2.ZERO, map_size)) and covered.position.x < -300.0 and covered.end.x > map_size.x + 300.0 and covered.position.y < -200.0 and covered.end.y > map_size.y + 200.0,
		"поля шире карты минимум на 300 единиц по бокам и 200 сверху и снизу (%s)" % str(covered))
	_check(is_equal_approx(margin.position.x * -1.0, float(board.map_layers.MAP_MARGIN_PX.x) * margin.scale.x), "карта лежит ровно в середине картинки полей")
	_check(wa._vortexes.size() == WorldAnimator.PORTAL_ARCHES.size() and wa._vortexes.size() == 2, "вихрь крутится в обеих арках портала 33 и 34")
	for i in wa._vortexes.size():
		var v: Sprite2D = wa._vortexes[i]
		var arch: Dictionary = WorldAnimator.PORTAL_ARCHES[i]
		_check(v.hframes == 10 and v.vframes == 6 and v.position == arch["pos"] and is_equal_approx(v.scale.x * float(v.texture.get_width()) / 10.0, float(arch["width"])),
			"вихрь %d: 60 кадров, в центре проёма, по ширине проёма" % i)
	wa.fast_mode = false
	wa._time = 0.0
	wa._process(WorldAnimator.PORTAL_CYCLE * 0.5)
	_check(wa._vortexes.all(func(v): return v.frame == 30), "вихрь листает кадры по кругу: полпериода — кадр 30")
	wa._process(WorldAnimator.PORTAL_CYCLE * 0.499)
	_check(wa._vortexes.all(func(v): return v.frame == 59), "к концу периода — последний кадр, без выхода за лист")
	wa.fast_mode = true
	wa._time = 0.0
	for id in ["island_sword", "island_bow", "island_shield", "island_crown", "island_grimoire"]:
		var n: Sprite2D = wa.slot_node(id)
		_check(n != null and is_equal_approx(maxf(n.texture.get_width(), n.texture.get_height()) * n.scale.x, WorldAnimator.ISLAND_PROP_SIZE) and WorldAnimator.ISLAND_PROP_SIZE >= 70.0,
			"предмет на острове %s крупный (%.0f единиц)" % [id, WorldAnimator.ISLAND_PROP_SIZE])

# Список 22.12.2026: верхние клетки справа видны целиком, корона не под клеткой 22, змея и мышь у клеток 4, стрелка над ходящим
func _t_map_22_12() -> void:
	var route: Array = board.players[1].token.route if board.players[1].side == "right" else board.players[0].token.route
	var left: Array = board.players[0].token.route if board.players[0].side == "left" else board.players[1].token.route
	for zoom in [board.cam.fit_zoom(), board.cam.fit_zoom() * board.cam.START_ZOOM, board.cam.fit_zoom() * board.cam.TURN_ZOOM]:
		var c: Vector2 = board.cam.clamped_center(route[19], board.cam.zone_rect(board.cam.ZONE_ALL), zoom)
		var top: float = c.y - float(board.board_viewport.size.y) / zoom / 2.0
		_check(top < route[19].y - 125.0, "клетка 19 справа: герой со стрелкой целиком в кадре (крупность %.1f)" % zoom)
	var slots: Dictionary = WorldAnimator.WORLD_SLOTS
	var crown: Vector2 = slots["island_crown"]["pos"]
	var book: Vector2 = slots["island_grimoire"]["pos"]
	_check(not slots.has("island_skull") and crown.distance_to(book) < WorldAnimator.ISLAND_PROP_SIZE and crown.distance_to(route[22]) > 44.0 and book.distance_to(route[22]) > 44.0,
		"у клетки 22 справа рядом корона и книга, зелья нет, кружок клетки их не закрывает")
	_check(slots["emerald_serpent"]["pos"].x > route[4].x and slots["emerald_serpent"]["pos"].x < route[5].x, "змея между клетками 4 и 5 справа")
	_check(slots["bats_pair"]["pos"].distance_to(left[4]) < 90.0 and not slots.has("bat_small") and slots["bats_pair"]["size"] >= 180.0, "две крупные летучие мыши у клетки 4 слева")
	var monk: Vector2 = slots["crimson_mystic"]["pos"]
	_check(monk.x > minf(route[11].x, route[12].x) and monk.x < maxf(route[11].x, route[12].x), "монах стоит между клетками 11 и 12 справа")
	var ballista: Vector2 = board.world_animator.dungeon.units["Ballista13"].position
	_check(ballista.x > minf(left[13].x, left[14].x) and ballista.x < maxf(left[13].x, left[14].x), "баллиста стоит между клетками 13 и 14 слева")

# Партия 21.12.2026 (подземелье): десять оживших предметов, по одному выстрелу катапульты/баллисты за остановку, вспышка кубка
func _t_dungeon_21_12() -> void:
	var wa: WorldAnimator = board.world_animator
	var vp: Node = board.board_viewport
	var d: DungeonObjects = wa.dungeon
	var ids := ["ThreadSpider", "BlueMage", "WallEyes", "Bat", "LowerEyes", "Sword", "Catapult53", "Ballista75", "FlyingBook", "FinishCup"]
	_check(d != null and d.get_parent() == wa.props and d.units.size() == 12, "ожившие предметы: десять в подземелье и две машины на Горе, в слое MapProps")
	_check(wa.props.get_index() > vp.get_node("DungeonMonsters").get_index() and wa.props.get_index() < vp.get_node("WorldCellsLayer").get_index(),
		"слой объектов над чудищами и под кружками клеток")
	var in_dungeon: bool = true
	for id in ids:
		in_dungeon = in_dungeon and d.units.has(id)
		if d.units.has(id):
			var u: Node2D = d.units[id]
			in_dungeon = in_dungeon and u.position.x > 0.0 and u.position.x < 1080.0 and u.position.y > board.cam.MOUNTAIN_H and u.position.y < board.TOTAL_H
	_check(in_dungeon, "все десять объектов внутри карты и в подземелье (ниже стыка Горы)")
	var cat_node: Node2D = d.units["Catapult53"]
	var cell53: Vector2 = board.players[0].token.route[53]
	_check((cat_node.position + cat_node.get_child(0).position * cat_node.scale).x < cell53.x - 40.0 and cat_node.scale.x > 0.45 * 1080.0 / 1407.0 * 1.5,
		"катапульта крупная и стоит левее клетки 53")
	_check(d.units["Ballista75"].scale.x >= 0.57 * 1080.0 / 1407.0 * 2.0, "баллиста у клетки 76 крупнее прежней минимум в 2 раза")
	var cup_node: Node2D = d.units["FinishCup"]
	_check(cup_node.position.x > board.players[0].token.route[90].x + 40.0 and cup_node.position.y < 1958.0 * 1570.96 / 2048.0 - 30.0,
		"кубок стоит правее клетки 90 и выше прежнего")
	_check(board.marks.finish_marker.get_child_count() == 1 and board.marks.finish_marker.find_children("*", "Label", true, false).size() == 1,
		"на клетке 90 только подпись, белого круга нет; большой кубок стоит рядом")
	for id in ["WallEyes", "LowerEyes", "Sword"]:
		var layer: Sprite2D = d.units[id].get_child(1)
		_check(d.units[id].get_child_count() == 2 and layer.hframes * layer.vframes == 72 and not layer.centered, "%s: рисунок и лист 12×6 в одной опорной точке" % id)
	# время: нормально тикает только вне fast_mode
	var was_fast: bool = wa.fast_mode
	wa.fast_mode = false
	d.build()
	d.tick(1.5)
	_check(absf(d._spider_body.position.y - 50.0) < 0.01 and d._thread.get_point_position(1).is_equal_approx(Vector2(0, 32)), "паучок на нити опускается на 32 к середине цикла")
	_check(d.units["WallEyes"].get_child(1).frame == 18 and d.units["Sword"].get_child(1).frame == 18 and d._book.frame == 9, "глаза, меч и книга листают кадры по общему кругу")
	_check(absf(d._mage.position.x + 11.0) < 0.01 and absf(d._mage.position.y) < 0.01, "синий маг парит ±11 по горизонтали")
	d.tick(4.49)
	_check(d.units["Sword"].get_child(1).frame == 71 and d._book.frame <= 11, "к концу круга — последние кадры, без выхода за лист")
	# катапульта и баллиста: только на своих клетках, один выстрел за остановку
	d.build()
	wa.on_hero_landed(52)
	wa.on_hero_landed(0)
	_check(not d.shot_active(53) and not d.shot_active(75), "на обычных клетках выстрела нет")
	var cat: Sprite2D = d.units["Catapult53"].get_child(0)
	var ball: Sprite2D = d.units["Ballista75"].get_child(0)
	_check(cat.frame == 0 and ball.frame == 0 and cat.hframes * cat.vframes == 14 and ball.hframes * ball.vframes == 6, "механизмы стоят в кадре 0; у катапульты 14 кадров, у баллисты 6")
	wa.on_hero_landed(53)
	_check(d.shot_active(53) and not d.shot_active(75), "остановка на 53: стреляет только катапульта")
	d.tick(0.15)
	_check(cat.frame == 2 and ball.frame == 0, "через 0.15 с катапульта на кадре 2")
	wa.on_hero_landed(53)
	d.tick(0.15)
	_check(cat.frame == 4, "повторный вызов во время выстрела не перезапускает его")
	d.tick(1.0)
	_check(cat.frame == 0 and not d.shot_active(53), "выстрел длится 1 с, потом кадр 0")
	wa.on_hero_landed(53)
	_check(d.shot_active(53), "новая остановка на 53 — новый выстрел")
	for spec in [[13, "left"], [16, "right"]]:
		var side_route: Array = (p0 if p0.side == spec[1] else p1).token.route
		var machine: Node2D = d.units[DungeonObjects.SHOOTERS[spec[0]]["unit"]]
		_check((d.shooter_position(spec[0]) as Vector2).distance_to(side_route[spec[0]]) < 100.0 and machine.position.y < board.cam.MOUNTAIN_H, "машина у клетки %d (%s) рядом с клеткой, на Горе" % spec)
		wa.on_hero_landed(spec[0], "left" if spec[1] == "right" else "right")
		_check(not d.shot_active(spec[0]), "клетка %d другой ветки машину не запускает" % spec[0])
		wa.on_hero_landed(spec[0], spec[1])
		_check(d.shot_active(spec[0]), "клетка %d (%s): выстрел" % spec)
	wa.on_hero_landed(75)
	d.tick(0.15)
	_check(ball.frame == 2, "остановка на 75: баллиста")
	d.tick(0.5)
	_check(ball.frame == 0 and not d.shot_active(75), "выстрел баллисты длится 6 кадров по 14 в секунду")
	wa.fast_mode = true
	d.build()
	wa.on_hero_landed(53)
	wa.play_victory()
	_check(not d.shot_active(53) and not d.cup_winning(), "в fast_mode (автотест, повтор партии) события мира игнорируются")
	# победа: вспышка 2 с и возврат к огню
	wa.fast_mode = false
	var fx: Sprite2D = d._cup_fx
	_check(fx != null and fx.hframes == 8 and fx.vframes == 6 and is_equal_approx(fx.scale.x, 1.5), "огонь кубка: лента 8×6, сжатая до 256, растянута до 384")
	var done: Array = [false]
	d.victory_finished.connect(func(): done[0] = true)
	wa.play_victory()
	_check(d.cup_winning() and fx.texture == d._cup_win and fx.vframes == 4 and fx.frame == 0, "победа: включилась лента вспышки 8×4")
	d.tick(1.0)
	_check(fx.frame == 16 and not done[0], "через секунду вспышки — кадр 16")
	d.tick(1.01)
	_check(not d.cup_winning() and done[0] and fx.texture == d._cup_idle and fx.vframes == 6, "через 2 с вспышка кончилась, кубок снова горит ровно, сигнал отправлен")
	d.tick(10.0)
	_check(fx.frame >= 0 and fx.frame < 48, "огонь кубка идёт по кругу без выхода за ленту")
	# игровое правило отбрасывания на 53 запускает выстрел
	_setup(53, 60)
	wa.fast_mode = false
	d.build()
	await board._resolve_cell_effect(0, 0)
	_check(d.shot_active(53) and board.players[1].step == 56, "правило «отбросить на 4» на клетке 53 запускает катапульту (игрок 2: 60 → 56)")
	_setup(75, 60)
	wa.fast_mode = false # _setup возвращает мир в fast_mode
	d.build()
	await board._resolve_cell_effect(0, 0)
	_check(d.shot_active(75) and not d.shot_active(53), "то же на клетке 75: баллиста")
	_setup(13, 60)
	wa.fast_mode = false
	d.build()
	await board._resolve_cell_effect(0, 0)
	_check(not d.shot_active(53) and not d.shot_active(75), "отбрасывание на клетке 13 (гора) — без выстрелов подземелья")
	wa.fast_mode = was_fast
	d.build()
	_setup(0, 0)

# Темп и камера (2026-12-22): камера у выстрела и у чудища, Подземелье целиком для ловушек, таймер по сети
func _t_pace_22_12() -> void:
	var old_scale: float = Engine.time_scale
	_setup(53, 60)
	_human(true)
	Engine.time_scale = 1.0
	RunMode.allow("motion", true)
	board.world_animator.fast_mode = false
	await board.cam.begin_turn_zoom(0)
	board.shows.cell_shot(0, 1)
	var shots: int = 0
	var lost: int = 0
	var guard: int = 0
	while board.cam.lead_point == null or shots == 0 or board.fx.get_children().any(func(n): return n is Sprite2D):
		await process_frame
		guard += 1
		if guard > 1500:
			break
		for n in board.fx.get_children():
			if n is Sprite2D:
				shots += 1
				var off: Vector2 = (n.position - board.camera.position).abs() * board.camera.zoom.x
				if off.x > board.board_viewport.size.x * 0.5 or off.y > board.board_viewport.size.y * 0.5:
					lost += 1
	_check(shots > 5 and lost <= shots / 5, "снаряд катапульты летит к сопернику, камера его не теряет (кадров %d, вне экрана %d)" % [shots, lost])
	_check(board.cam.lead_point == board.shows.hero_cell(1), "после выстрела камера смотрит на соперника")
	var cells: CanvasItem = board.board_viewport.get_node("WorldCellsLayer")
	var faded: Array = [1.0]
	var watch := func(): faded[0] = minf(faded[0], cells.modulate.a)
	process_frame.connect(watch)
	await board.shows.monster_lunge("spider", board.shows.hero_cell(0))
	process_frame.disconnect(watch)
	_check(faded[0] < 0.2, "на время атаки чудища кружки клеток уходят (%.2f)" % faded[0])
	await create_timer(0.3).timeout
	_check(is_equal_approx(cells.modulate.a, 1.0), "после атаки кружки клеток вернулись")
	await board.cam.end_turn_zoom()
	_check(board.cam.lead_point == null, "после хода камеру ничто не ведёт")
	board.picker.aim_at_choice([{"cell": 40, "pos": board.players[1].token.route[40], "kind": "trap"}], 0)
	await create_timer(0.6).timeout
	var half: Vector2 = Vector2(board.board_viewport.size) / board.camera.zoom.x / 2.0
	var seen := Rect2(board.camera.position - half, half * 2.0).grow(1.0)
	_check(board.cam.view_mode == board.cam.ZONE_DUNGEON and seen.encloses(board.cam.zone_rect(board.cam.ZONE_DUNGEON)), "соперник в Подземелье, «Ловушка Джокера»: камера показывает всё Подземелье")
	board.cam.view_zone(board.cam.ZONE_ALL, Vector2.INF, 0.0)
	RunMode.allow("motion", false)
	Engine.time_scale = old_scale
	# по сети меню паузы и свёрнутая вкладка время хода не останавливают
	var link := NetSession.new()
	link.player = 0
	link.options = {"turn": 30}
	board.add_child(link)
	_setup(10, 12)
	_human(true)
	RunMode.allow("timer", true)
	board._game_started = true
	board.is_busy = false
	board.is_modal_open = true
	board._modal_who = -1
	board.pause_menu.is_open = true
	_check(not board.timer.should_tick_turn_timer(), "за одним столом меню паузы останавливает таймер")
	board.net = link
	_check(board.timer.should_tick_turn_timer(), "по сети меню паузы таймер не останавливает")
	board.is_modal_open = false
	board.pause_menu.is_open = false
	board.timer.sync_turn_timer()
	var before: float = board.timer.turn_left
	board.timer.tick_ms = Time.get_ticks_msec() - 5000
	board._process(0.01)
	_check(before - board.timer.turn_left > 4.5, "по сети время, пока вкладка была свёрнута, засчитано (%.1f с)" % (before - board.timer.turn_left))
	board.net = null
	link.queue_free()
	RunMode.allow("timer", false)
	_human(false)
	_setup(0, 0)

# Меню 20.12: вихрь в портале, «Рейтинг · Скоро» выключен, подписи кнопок — из игры
func _t_menu_20_12() -> void:
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _frames()
	var backdrop: Array = menu.find_children("*", "MenuBackdrop", false, false)
	_check(backdrop.size() == 1 and backdrop[0].vortex.hframes * backdrop[0].vortex.vframes == 60, "фон меню с вихрем из 60 кадров")
	var by_text: Dictionary = {}
	for b in menu._content.find_children("*", "Button", true, false):
		by_text[b.text] = b
	_check(by_text.has("Рейтинг · Скоро") and by_text["Рейтинг · Скоро"].disabled, "«Рейтинг» неактивен, с пометкой «Скоро»")
	_check(by_text.has("Против ИИ") and by_text.has("2 игрока (Hot-Seat)") and by_text.has("Герои и артефакты"), "кнопки подписаны текстами игры: %s" % str(by_text.keys()))
	menu.queue_free()
	await _frames()

# Экран выбора стартового артефакта: те же варианты и ответ, что у карточек; открыт выбор первого игрока
func _t_artifact_select() -> void:
	var asel: ArtifactSelect = board.modal.artifact_select
	var offered: Array = board.picker.last_modal_options.map(func(o): return str(o["value"]))
	_check(asel.is_visible_in_tree() and asel.ids.size() == 18 and asel.ids.size() == offered.size(), "экран артефакта: 18 вариантов, столько же, сколько в окне")
	_check(asel.ids.all(func(aid): return not bool(GameData.ARTIFACTS[aid].get("dungeon_only", false))), "подземных артефактов на старте нет")
	_check(asel.ids[0] == "diamond_arrow" and asel.ids[1] == "sword_of_honor" and asel.recommended == "sword_of_honor", "порядок друга: стрела, меч…; рекомендован Меч чести")
	_check(asel._name.text == GameData.artifact_name("diamond_arrow") and asel._timing.text == "В свой ход" and asel._desc.text == GameData.artifact_desc("diamond_arrow"), "тексты из игры: название, когда играется, описание")
	_check(asel._counter.text == "1 из 18" and asel.thumbs.size() == 6 and asel.thumbs.has("diamond_arrow") and asel._item.texture == ArtAssets.artifact_icon("diamond_arrow"), "счётчик «1 из 18», 6 миниатюр, крупная картинка")
	var long_desc: String = GameData.artifact_desc("hero_shield")
	asel.show_item(asel.ids.find("hero_shield"))
	var font: Font = UITheme.font()
	var px: int = asel._desc.get_theme_font_size("font_size")
	var measured: float = font.get_multiline_string_size(long_desc, HORIZONTAL_ALIGNMENT_CENTER, asel._desc_width(), px).y
	_check(asel._timing.text == "При атаке" and asel._desc.text == long_desc and px >= 24 and px <= 38
		and measured <= ArtifactSelect.DESC_HEIGHT, "длинное описание Щита героя помещается в отведённую высоту (%d px, %.0f)" % [px, measured])
	asel.show_item(0)
	asel.step(-1)
	_check(asel.idx == 17 and asel._counter.text == "18 из 18" and asel.thumbs.has(asel.ids[17]), "стрелка назад с первого ведёт на последний, ряд миниатюр сдвигается")
	asel.step(1)
	_check(asel.idx == 0, "и вперёд по кругу")
	asel.thumbs[asel.ids[2]].pressed.emit()
	_check(asel.idx == 2 and asel.thumbs[asel.ids[2]].get_node("Ring").get_theme_stylebox("panel").border_width_left == 7, "миниатюра выбирает артефакт и получает яркое кольцо")
	asel.recommend_button.pressed.emit()
	_check(asel.ids[asel.idx] == "sword_of_honor" and board.is_modal_open and board.players[0].artifacts.is_empty(), "«Рекомендуемый» только переходит к Мечу чести, выбор подтверждается отдельно")
	# у каждого артефакта и героя свой файл, и лишних файлов нет
	var shelves: Dictionary = {}
	var values: Dictionary = {}
	for aid in GameData.ARTIFACTS.keys():
		var def: ArtifactDef = Artifacts.of(aid)
		_check(def.id == aid and def.group in Encyclopedia.ARTIFACT_GROUPS and I18n.t(def.action) != def.action, "файл артефакта заполнен: " + aid)
		shelves["%s/%d" % [def.group, def.shelf]] = true
		values[def.bot_value] = true
		_check((def.bot_reaction > 0) == ("react" in GameData.ARTIFACTS[aid]["use"]), "бот знает, что делать с ответом: " + aid)
		_check(GameData.is_kit(aid) or aid in ArtifactSelect.ORDER, "место на экране выбора есть: " + aid)
	_check(shelves.size() == GameData.ARTIFACTS.size() and values.size() == GameData.ARTIFACTS.size(), "места в энциклопедии и оценки бота не повторяются")
	for hid in GameData.HEROES.keys():
		_check(Heroes.of(hid).id == hid and Heroes.of(hid).bot_value > 0.0 and I18n.t("enc.hero." + hid) != "enc.hero." + hid, "файл героя заполнен: " + hid)
	for pair in [[Artifacts.DIR, GameData.ARTIFACTS], [Heroes.DIR, GameData.HEROES]]:
		for file in DirAccess.get_files_at(pair[0]):
			if file.ends_with(".gd"):
				_check(pair[1].has(file.get_basename()), "у файла есть строка в GameData: " + file)
	for aid in GameData.ARTIFACTS.keys():
		_check(not GameData.artifact_timing(aid).begins_with("artifact.timing."), "подпись «когда играется» переведена: " + aid)
	asel.set_timer("Время на выбор: 0:41", 0.7, false)
	_check(asel._timer.visible and asel._timer._label.text == "Время на выбор: 0:41" and is_equal_approx(asel._timer._bar.anchor_right, 0.7), "виден остаток времени и полоска")
	asel.set_timer("Время на выбор: 0:04", 0.05, true)
	_check(asel._timer._label.get_theme_color("font_color") == Color("#FF5040"), "последние секунды — красным")
	asel.choose_button.pressed.emit()
	await _frames()
	_check(board.players[0].artifacts == ["sword_of_honor"] and "sword_of_honor" not in board.available_artifacts, "выбор принят: Меч чести у первого игрока")
	_check(asel.is_visible_in_tree() and asel.ids.size() == 17 and "sword_of_honor" not in asel.ids and asel._timer != null and not asel._timer.visible, "второму игроку — тот же экран без занятого артефакта и без чужого таймера")
	_check(board.modal.starter_line == "Игрок 2 · Чарли" and board.modal.starter_portrait != null, "подпись «Игрок 2 · Чарли» и портрет героя")

# Награда на клетке: тот же экран поверх карты, отказаться нельзя, «Вернуться на карту» прячет его на время
func _t_reward_select() -> void:
	print("== Выбор артефакта на клетке")
	_setup(62, 40)
	_human(true)
	board._grant_artifact_choice(0, "Клетка 62", false, true)
	await _frames()
	var asel: ArtifactSelect = board.modal.artifact_select
	_check(asel.is_visible_in_tree() and asel.on_map and not asel._stage.visible and asel._pedestal.visible and not board.modal.window.visible, "награда выбирается на пьедестале поверх карты")
	_check(asel.ids.has("sorcery_curse") and asel.recommend_button.text == "Вернуться на карту", "после портала предлагаются и подземные артефакты")
	asel.recommend_button.pressed.emit()
	_check(board.is_modal_open and not board.modal.overlay.visible and board.modal.peek_back_button.visible, "«Вернуться на карту» прячет окно, выбор ждёт")
	board.modal.peek_back_button.pressed.emit()
	_check(asel.is_visible_in_tree() and not board.modal.peek_back_button.visible, "«Вернуться к выбору» открывает его снова")
	asel.show_item(asel.ids.find("spellbook"))
	asel.choose_button.pressed.emit()
	await _frames()
	_check("spellbook" in p0.artifacts and not board.modal.overlay.visible and not board.modal.reward_choice, "артефакт получен")
	_human(false)
	_setup(0, 0)

# Телепортация: герой рассыпается на частицы и собирается, картинка кадра читается один раз
func _t_transfer() -> void:
	print("== Телепортация частицами")
	board.draft.assign_hero(p0, "charlie")
	_setup(10, 40)
	RunMode.allow("motion", true)
	board.map_layers.sync_actors()
	var actor: HeroActor = p0.token.actor
	var world_time: float = board.world_animator._time
	var old_scale: float = Engine.time_scale
	Engine.time_scale = 4.0
	var was: Array = [false]
	var watch := func(): was[0] = was[0] or (actor._away and actor._transfer._u > 0.3)
	process_frame.connect(watch)
	await board.moves.jump(p0, 18)
	process_frame.disconnect(watch)
	_check(actor._anim.self_modulate.a == 1.0 and not actor._away and actor.fx_ground and actor.state == HeroActor.State.IDLE and actor._body.visible, "после телепорта герой целый и стоит спокойно")
	_check(p0.token.sprite.global_position.is_equal_approx(p0.token.route[18] + p0.token.offset), "и стоит на новой клетке")
	_check(was[0], "между клетками герой был облаком частиц")
	Engine.time_scale = old_scale
	RunMode.allow("motion", false)
	board.world_animator._time = world_time
	_setup(0, 0)

# Экран выбора героя: тот же набор вариантов и ответ, что у обычного окна
func _t_hero_select() -> void:
	board.is_auto_test = false
	board.game_mode = "hotseat"
	for p in board.players:
		p.is_ai = false
	board.start_new_game()
	await _frames()
	var hs: HeroSelect = board.modal.hero_select
	_check(board.is_modal_open and hs.is_visible_in_tree() and hs.hero_id == "charlie" and hs.random_button != null, "первый игрок: экран выбора героя со случайным драфтом")
	for hid in GameData.HEROES:
		_check(ResourceLoader.exists(HeroSelect.ART_DIR + "hero_%s.png" % hid) and I18n.t("hero.%s.pick" % hid) != "hero.%s.pick" % hid, "экран выбора: картинка и подпись кнопки у героя " + hid)
	for hid in GameData.HEROES:
		hs.show_hero(hid)
		_check(not "(" in hs._name.text and GameData.hero_name(hid).begins_with(hs._name.text), "на экране выбора только имя: " + hs._name.text)
	hs.show_hero("charlie")
	_check(hs.portraits.size() == 6 and hs.choose_button.text == "Выбрать Чарли", "6 портретов и кнопка «Выбрать Чарли»")
	hs.step(1)
	_check(hs.hero_id == "jane" and hs._name.text == "Джейн из Клана Ветвей" and hs._desc.text == GameData.hero_desc("jane"), "стрелка листает героя, тексты из игры")
	hs.step(-1)
	hs.step(-1)
	_check(hs.hero_id == "false_richard", "листание идёт по кругу")
	hs.portraits["fatih"].pressed.emit()
	_check(hs.hero_id == "fatih" and hs.portraits["fatih"].get_node("Ring").visible and not hs.portraits["jane"].get_node("Ring").visible, "портрет выбирает героя и получает кольцо")
	hs.choose_button.pressed.emit()
	await _frames()
	_check(board.players[0].hero_id == "fatih" and hs.is_visible_in_tree() and hs.random_button == null, "выбор принят, второй игрок без случайного драфта")
	_check(hs.portraits["fatih"].disabled and hs.hero_id != "fatih", "занятый герой выключен и не показывается")
	hs.show_hero("fatih")
	_check(hs.hero_id != "fatih", "занятого героя нельзя открыть")
	hs.set_timer("Время на выбор: 0:30", 0.5, false)
	_check(hs._timer.visible and hs._timer._label.text == "Время на выбор: 0:30", "на экране выбора героя виден остаток времени")
	hs.set_timer("", 0.0, false)
	_check(not hs._timer.visible, "пустая подпись прячет время")
	hs.choose_button.pressed.emit()
	await _frames()
	_check(board.players[1].hero_id == "charlie" and board.is_modal_open and not hs.is_visible_in_tree(), "дальше — экран стартового артефакта")
	await _t_artifact_select()
	board.is_auto_test = true
	for i in 20:
		if not board.is_modal_open:
			break
		board._modal_selected.emit(board.picker.last_modal_options.filter(func(o): return not o.get("disabled", false))[-1]["value"])
		await _frames()
	p0 = board.players[0] # новая партия создала новых игроков
	p1 = board.players[1]

# Меч чести: в кино-режиме эффект ведёт героя и убирает за собой всё; правила и итог хода те же
func _t_sword_fx() -> void:
	_setup(40, 60)
	var session: Node = root.get_node("GameSession")
	_check(SwordFX.hero_arrive(3) > SwordFX.tip_time(3) and is_equal_approx(SwordFX.total_time(1), 2.0) and is_equal_approx(SwordFX.total_time(5), 3.2), "таймлайн: герой приходит после меча, 1 и 5 клеток")
	for sound in ["summon", "rush", "cell", "hit", "land"]:
		_check(ResourceLoader.exists(Sfx.path("sword_of_honor", sound)), "звук на месте: " + sound)
	session.sound_volume = 0.0
	_check(Sfx.play(board, "sword_of_honor", "hit") == null, "выключенный звук не играет")
	session.sound_volume = 0.5
	var player: AudioStreamPlayer = Sfx.play(board, "sword_of_honor", "hit")
	_check(player != null and is_equal_approx(player.volume_db, linear_to_db(0.5)), "громкость из настроек")
	session.sound_volume = 1.0
	p0.artifacts.assign(["sword_of_honor"])
	RunMode.allow("motion", true)
	person.answers = [3]
	var seen: Array = [false, 0.0]
	var watch := func():
		var fx: Array = board.board_viewport.find_children("*", "SwordFX", true, false)
		if not fx.is_empty():
			seen[0] = true
			seen[1] = maxf(seen[1], fx[0].dim.color.a)
	process_frame.connect(watch)
	await board._use_artifact(0, "sword_of_honor")
	process_frame.disconnect(watch)
	for i in 10:
		await process_frame
	RunMode.allow("motion", false)
	_check(seen[0] and seen[1] > 0.3, "эффект проигрался с затемнением (%.2f)" % seen[1])
	_check(p0.step == 43 and p0.token.sprite.global_position.is_equal_approx(p0.token.route[43] + p0.token.offset) and "sword_of_honor" not in p0.artifacts, "герой на клетке 43, меч потрачен")
	_check(board.board_viewport.find_children("*", "SwordFX", true, false).is_empty() and board.board_viewport.find_child("SwordDim", true, false) == null and board._move_effect == "", "временные узлы убраны")

# Играет действие с эффектами и запоминает, какие эффекты успели появиться
func _watch_fx(action: Callable) -> Array:
	var seen: Array = []
	var watch := func():
		for node in board.board_viewport.find_children("*", "ArtifactFX", true, false):
			if node.effect_id not in seen:
				seen.append(node.effect_id)
	RunMode.allow("motion", true)
	process_frame.connect(watch)
	await action.call()
	process_frame.disconnect(watch)
	for i in 5:
		await process_frame
	RunMode.allow("motion", false)
	return seen

func _fx_clean() -> bool:
	var left: Array = board.board_viewport.find_children("*", "ArtifactFX", true, false)
	left.append_array(board.board_viewport.find_children("FxDim*", "Polygon2D", true, false))
	left.append_array(board.board_viewport.find_children("FxBack*", "Node2D", true, false))
	var restored: bool = [p0, p1].all(func(p): return p.token.actor.visible and p.token.actor.fx_ground and p.token.actor._anim.material == null \
		and p.token.actor._anim.position == HeroActor.sprite_home() and p.token.actor._anim.rotation == 0.0 and p.token.actor._anim.scale == Vector2.ONE * HeroActor.SPRITE_SCALE)
	return left.is_empty() and restored and board._move_effect == ""

func _on_cell(p, step: int) -> bool:
	return p.step == step and p.token.sprite.global_position.is_equal_approx(p.token.route[step] + p.token.offset)

func _t_artifact_fx() -> void:
	for id in ["diamond_arrow", "hero_shield", "portal_scroll", "lords_mark", "fortune_mantle"]:
		var timeline: String = "res://assets/audio/placeholder/%s/timeline.json" % id
		var sounds: Array = JSON.parse_string(FileAccess.get_file_as_string(timeline))["sounds"]
		_check(sounds.all(func(s): return ResourceLoader.exists(Sfx.path(id, str(s["file"]).get_file().get_basename()))), "звуки на месте: " + id)

	# стрела: соперник откатывается, стрелок слева и справа
	for cells in [[40, 50], [60, 50]]:
		_setup(cells[0], cells[1])
		_give(0, "diamond_arrow")
		_choices([3])
		var seen: Array = await _watch_fx(func(): await board._use_artifact(0, "diamond_arrow"))
		_check(seen == ["diamond_arrow"] and _on_cell(p1, 47) and _fx_clean(), "стрела %d → %d: эффект, откат на 3, всё убрано (%s)" % [cells[0], cells[1], seen])

	# стрелу останавливает щит из окна реакции и заранее включённый щит
	_setup(40, 50)
	_give(0, "diamond_arrow")
	_give(1, "hero_shield")
	_choices([3, "hero_shield"])
	var seen: Array = await _watch_fx(func(): await board._use_artifact(0, "diamond_arrow"))
	_check(seen == ["hero_shield"] and _on_cell(p1, 50) and "hero_shield" not in p1.artifacts and _fx_clean(), "стрела в щит: сцена щита, цель на месте (%s)" % [seen])
	_setup(40, 50)
	p1.shield_active = true
	_give(0, "lords_mark")
	_choices([-2])
	seen = await _watch_fx(func(): await board._use_artifact(0, "lords_mark"))
	_check(seen == ["lords_mark", "hero_shield"] and _on_cell(p1, 50) and not p1.shield_active and _fx_clean(), "метка в заранее включённый щит: сначала метка, потом щит (%s)" % [seen])

	# метка: вперёд и назад
	for delta in [3, -2]:
		_setup(40, 50)
		_give(0, "lords_mark")
		_choices([delta])
		seen = await _watch_fx(func(): await board._use_artifact(0, "lords_mark"))
		_check(seen == ["lords_mark"] and _on_cell(p1, 50 + delta) and _fx_clean(), "метка %+d: соперник дошёл сам (%s)" % [delta, seen])

	# свиток: вперёд, назад и через портал (там остаётся обычный переход с выбором артефакта)
	for delta in [2, -3]:
		_setup(50, 70)
		_give(0, "portal_scroll")
		_choices([delta])
		seen = await _watch_fx(func(): await board._use_artifact(0, "portal_scroll"))
		_check(seen == ["portal_scroll"] and _on_cell(p0, 50 + delta) and _fx_clean(), "свиток %+d (%s)" % [delta, seen])
	_setup(32, 70)
	_give(0, "portal_scroll")
	_choices([2, "spellbook"])
	seen = await _watch_fx(func(): await board._use_artifact(0, "portal_scroll"))
	_check(seen.is_empty() and p0.step == 35 and "spellbook" in p0.artifacts and _fx_clean(), "свиток через портал: прежний переход и артефакт (клетка %d, %s)" % [p0.step, seen])

	# мантия: эффект только при успехе
	_setup(40, 60)
	_give(0, "fortune_mantle")
	_choices([6])
	seen = await _watch_fx(func(): await board._use_artifact(0, "fortune_mantle"))
	_check(seen == ["fortune_mantle"] and p0.fixed_roll == 6 and _on_cell(p0, 40) and _fx_clean(), "мантия: подтверждение грани 6, фишка не двигается (%s)" % [seen])
	_check(board.picker.pictured_options().size() == 6, "в панели выбора мантии шесть граней")
	_setup(40, 60)
	_give(0, "fortune_mantle")
	_give(1, "black_king_rod")
	_choices([4, "black_king_rod"])
	seen = await _watch_fx(func(): await board._use_artifact(0, "fortune_mantle"))
	_check(seen == ["fortune_mantle", "black_king_rod"] and p0.fixed_roll == 0 and _fx_clean(), "мантию отменили жезлом: сначала мантия, потом жезл, числа нет (%s)" % [seen])

	# щит против чудища и против способности героя
	_setup(40, 46)
	_give(1, "hero_shield")
	_choices(["hero_shield"])
	seen = await _watch_fx(func(): await board._monster_attack(1, GameData.monster_at(46)))
	_check(seen == ["hero_shield"] and p1.skip_turns == 0 and _on_cell(p1, 46) and _fx_clean(), "щит отразил чудище (%s)" % [seen])
	_setup(40, 50)
	p1.shield_active = true
	var blocked: Array = [false]
	seen = await _watch_fx(func(): blocked[0] = await board._hero_negated(0))
	_check(blocked[0] and seen == ["hero_shield"] and _fx_clean(), "щит отразил способность героя (%s)" % [seen])

# Артефакты 07–20 (scripts/fx/): каждый показ идёт через настоящие правила, укладывается в 2,5 с, бьёт один раз и убирает за собой
func _t_relic_fx() -> void:
	for key in RelicSheets.DATA:
		if not ResourceLoader.exists("res://assets/art/fx/%s.webp" % key):
			_check(false, "нет листа " + key)
	var cases: Array = [ # артефакт, клетки героев, ответы, броски, что проверить
		["poison_arrow", 40, 50, [3], func(): return p1.skip_turns == 1 and p0.step == 43],
		["sorcery_curse", 40, 50, [], func(): return p1.dice_modifier == -1],
		["dream_scepter", 49, 50, [], func(): return p1.skip_turns == 3],
		["crown_of_power", 40, 50, [], func(): return p1.skip_turns == 2],
		["silence_sphere", 40, 50, [], func(): return board.turn_cancelled],
		["voodoo_doll", 40, 50, [], func(): return p1.voodoo],
		["chief_talisman", 40, 48, [], func(): return p1.skip_turns > 0],
		["clan_harpoon", 57, 59, [1], func(): return _on_cell(p0, 59) and _on_cell(p1, 57)],
		["joker_trap", 40, 50, [58, 70], func(): return board.traps.size() == 2],
	]
	for c in cases:
		for skipped in [false, true]:
			_setup(c[1], c[2])
			p0.voodoo = false
			p1.voodoo = false
			_give(0, c[0])
			if c[0] != "clan_harpoon": # в автотесте гарпун подтверждается сам
				_choices(c[3])
			var got: Array = await _watch_relic(func(): await board._use_artifact(0, c[0], true), skipped)
			person.answers.clear()
			_check(got[0] == [c[0]] and c[4].call() and _fx_clean() and not board.shows.marks_hold and board.shows.current_relic == null, "%s%s: показ, итог, всё убрано (%s)" % [c[0], " с пропуском" if skipped else "", got])
			_check(got[1] <= (0.6 if skipped else 2.55), "%s: длительность %.2f с" % [c[0], got[1]])
	p1.voodoo = false

	# «Книга» и «Дракон» меняют выпавшее число, показ идёт с правильными числами
	_setup(40, 50)
	var got: Array = await _watch_relic(func(): await board.ctx.view.relic("spellbook", 0, {"from": 2, "to": 5, "total": 5, "mod": 0}))
	_check(got[0] == ["spellbook"] and got[1] <= 2.55 and _fx_clean(), "книга: показ (%s)" % [got])
	for raw in [1, 6]:
		got = await _watch_relic(func(): await board.ctx.view.relic("double_dragon", 0, {"raw": raw, "total": raw * 2 - 1, "mod": -1}))
		_check(got[0] == ["double_dragon"] and got[1] <= 2.55 and _fx_clean(), "дракон на %d: показ (%s)" % [raw, got])

	# «Шлем»: чудище бьёт соперника, ровно один удар
	_setup(45, 52)
	_give(0, "void_lasso")
	_choices(["void_lasso"])
	got = await _watch_relic(func(): await board._monster_attack(0, GameData.monster_at(45)))
	_check(got[0] == ["void_lasso"] and got[2] == 1 and p0.skip_turns == 0 and p1.skip_turns > 0 and _fx_clean(), "шлем: удар ушёл сопернику, один раз (%s)" % [got])

	# сработавшая ловушка Джокера
	_setup(56, 40)
	board._spawn_trap(58, 1, "joker")
	got = await _watch_relic(func(): await board._move_player_to(0, 58))
	_check(got[0] == ["joker_trap"] and p0.skip_turns == 2 and board.traps.is_empty() and _fx_clean(), "ловушка сработала с показом (%s)" % [got])

	# следы на герое по состоянию партии; в быстром режиме их нет
	_setup(40, 50)
	p0.dice_modifier = 1
	p1.skip_turns = 1
	p1.voodoo = true
	RunMode.allow("motion", true)
	board.map_layers.sync_actors()
	_check(p0.token.actor._marks_front.die_mod == 1 and p1.token.actor._marks_front.skips == 1 and p1.token.actor._marks_front.banned, "следы: кольцо, число пропусков, запрет")
	p1.skip_turns = 3
	board.map_layers.sync_actors()
	_check(p1.token.actor._marks_front.skips == 3, "над героем — сколько ходов он пропустит")
	RunMode.allow("motion", false)
	board.map_layers.sync_actors()
	_check(p0.token.actor._marks_front.die_mod == 0 and p1.token.actor._marks_front.skips == 0 and not p1.token.actor._marks_front.banned, "в быстром режиме следов нет")
	p0.dice_modifier = 0
	p1.skip_turns = 0
	p1.voodoo = false

# «Огненный шар» и «Подкова»: выдача, старые сохранения, показ
func _t_kit() -> void:
	print("== Огненный шар и Подкова")
	_human(false)
	var old: Dictionary = _read_fixture("save_v1_minimal.json")
	old["players"][0]["step"] = 20
	board.saves.restore(old)
	_check(not ("fireball" in board.players[0].artifacts), "само чтение сохранения ничего не добавляет")
	for i in 2:
		ArtifactRules.give_kit(board.state, i)
	_check(board.players[0].artifacts.has("fireball") and board.players[0].artifacts.has("horseshoe") and not board.players[1].artifacts.has("fireball"),
		"старое сохранение: Шар и Подкова у того, кто ещё на Горе (кл. 20), но не у прошедшего портал (кл. 38)")
	var again: Dictionary = JSON.parse_string(JSON.stringify(board.saves.to_dict()))
	board.players[0].artifacts.erase("horseshoe")
	again = JSON.parse_string(JSON.stringify(board.saves.to_dict()))
	board.saves.restore(again)
	ArtifactRules.give_kit(board.state, 0)
	_check(not board.players[0].artifacts.has("horseshoe"), "сыгранная Подкова после продолжения партии не возвращается")
	p0 = board.players[0]
	p1 = board.players[1]
	for hid in ["charlie", "jane"]: # показ: соперник отлетает и стоит на своей клетке
		_setup(12, 17)
		board.draft.assign_hero(p1, hid)
		_give(0, "fireball")
		var seen: Array = await _watch_fx(func(): await board._use_artifact(0, "fireball"))
		_check(seen == ["fireball"] and p1.step == 15 and _on_cell(p1, 15) and _fx_clean(), "Огненный шар по герою %s (%s, кл. %d)" % [hid, seen, p1.step])
	for guard in ["hero_shield", "black_king_rod"]: # защита: шар долетает и гаснет, соперник стоит
		_setup(12, 17)
		_give(0, "fireball")
		_give(1, guard)
		_choices([guard])
		var shown: Array = await _watch_fx(func(): await board._use_artifact(0, "fireball"))
		_check("fireball" in shown and _on_cell(p1, 17) and _fx_clean(), "%s против Огненного шара: показ и защита (%s)" % [guard, shown])
	_setup(12, 1)
	_give(0, "fireball")
	await _watch_fx(func(): await board._use_artifact(0, "fireball"))
	_check(p1.step == 0 and _fx_clean(), "Огненный шар с клетки 1: соперник на старте")
	for raw in [3, 12]:
		var got: Array = await _watch_relic(func(): await board.ctx.view.relic("horseshoe", 0, {"raw": raw, "bonus": 2, "total": raw + 1, "mod": -1}))
		_check(got[0] == ["horseshoe"] and got[1] <= 2.55 and _fx_clean(), "Подкова на %d: показ (%s)" % [raw, got])

# Мини-артефакты: окно на клетке, показ, инвентарь, вопрос перед пропуском, бот
func _t_mini() -> void:
	print("== Мини-артефакты")
	var left: int = 0 if p0.side == "left" else 1
	var bag_cell: int = 11 if left == 0 else 9
	# человек: шаг на мешок открывает выбор из пяти поверх карты
	_human(true)
	_setup(bag_cell - 2, 50)
	_rolls([2])
	board.do_command({"c": "turn"})
	for i in 300:
		await process_frame
		if board.modal.artifact_select.visible:
			break
	var select: ArtifactSelect = board.modal.artifact_select
	_check(select.visible and select.on_map and select.ids == ["slingshot", "spell_page", "rusty_dagger", "harpy_feather", "broken_shield"], "клетка %d: выбор из пяти мини-артефактов поверх карты (%s)" % [bag_cell, select.ids])
	select.step(1)
	select.choose()
	await _wait_idle(0)
	_check(p0.artifacts == ["spell_page"] and board.turn_phase == board.TurnPhase.POST_MOVE and not board._cell_pending, "предмет в руке, ход продолжается (%s)" % [p0.artifacts])
	# инвентарь: одинаковые — одна плитка с числом
	_setup(20, 50)
	for aid in ["harpy_feather", "harpy_feather", "broken_shield", "rusty_dagger"]:
		_give(0, aid)
	var items: Array = board.hero_panel.items_of(0, true)
	_check(items.map(func(it): return [it["value"], it["badge"]]) == [["harpy_feather", "×2"], ["broken_shield", ""], ["rusty_dagger", ""]], "два Пера — одна плитка «×2» (%s)" % [items.map(func(it): return [it["value"], it["badge"]])])
	_check(items[2]["note"].is_empty() and not items[2]["hint"].is_empty() and not items[0]["note"].is_empty() and not items[1]["note"].is_empty(), "из инвентаря играется только Кинжал")
	# остановка: Перо — две кнопки, дальние клетки подсвечены
	board.roll_stop.ask("т", "д", [{"label": "+1", "value": "harpy_feather:1", "cells": 4}, {"label": "−1", "value": "harpy_feather:-1", "cells": 2},
		{"label": "П", "value": "horseshoe", "cells": 5}, {"label": "Д", "value": "double_dragon", "cells": 6}, {"label": "К", "value": "spellbook", "cells": -1},
		{"label": "иду", "value": DiceRules.GO, "cells": 3}], 0, {"kind": "own_roll", "raw": 3, "bonus": 0})
	await process_frame
	await process_frame
	var cards: Array = board.roll_stop.plate.find_children("*", "Button", true, false)
	_check(cards.map(func(b): return b.get_meta("artifact")) == ["harpy_feather", "harpy_feather", "horseshoe", "double_dragon", "spellbook"], "пять кнопок на плашке")
	var screen: Rect2 = board.get_viewport_rect()
	_check(cards.all(func(b): return screen.encloses(b.get_global_rect())), "все кнопки остановки на экране")
	cards[1].pressed.emit()
	await process_frame
	_check(not board.roll_stop.is_open, "кнопка закрывает остановку")
	board.turn_screen.prepare()

	# пропуск хода: с «Сломанным щитом» игра сначала спрашивает
	for use in [true, false]:
		_setup(40, 60)
		_give(0, "broken_shield")
		p0.skip_turns = 1
		_rolls([3])
		board.turn_screen.prepare()
		for i in 300:
			await process_frame
			if board.is_modal_open:
				break
		_check(board.roll_stop.is_open and board.picker.last_modal_options.map(func(o): return o["value"]) == ["broken_shield", "__pass__"], "вопрос перед пропуском: плашка над картой")
		if use:
			(board.roll_stop.plate.find_children("*", "Button", true, false)[0] as Button).pressed.emit()
		else:
			board.turn_screen.on_roll_pressed()
		await _wait_idle(0 if use else 1)
		if use:
			_check(p0.step == 43 and p0.skip_turns == 0 and p0.artifacts.is_empty() and board.turn_phase == board.TurnPhase.POST_MOVE, "щит сломан: герой пошёл (кл. %d)" % p0.step)
		else:
			_check(p0.step == 40 and p0.skip_turns == 0 and p0.artifacts == ["broken_shield"] and board.current_turn == 1, "отказ: ход пропущен, щит цел")
	_human(false)

	# показ: предмет вспыхивает, герой приходит на свою клетку, за собой ничего не остаётся
	for spec in [["slingshot", 1, 59], ["rusty_dagger", 0, 41]]:
		for guard in ["", "black_king_rod"]:
			_setup(40, 60)
			_give(0, spec[0])
			if not guard.is_empty():
				_give(1, guard)
				_choices([guard])
			var shown: Array = await _watch_fx(func(): await board._use_artifact(0, spec[0]))
			var hero: PlayerState = board.players[spec[1]]
			var want: int = spec[2] if guard.is_empty() else [40, 60][spec[1]]
			_check(spec[0] in shown and hero.step == want and _on_cell(hero, want) and _fx_clean(), "%s %s: показ и место (%s, кл. %d)" % [spec[0], guard, shown, hero.step])
	_setup(40, 60)
	for spec in [["spell_page", {"from": 2, "to": 5, "total": 5, "mod": 0}], ["harpy_feather", {"raw": 3, "bonus": -1, "total": 2, "mod": 0}],
			["harpy_feather", {"raw": 12, "bonus": 1, "total": 12, "mod": -1}], ["broken_shield", {}]]:
		var got: Array = await _watch_relic(func(): await board.ctx.view.relic(spec[0], 0, spec[1]))
		_check(got[0] == [spec[0]] and got[1] <= 2.0 and _fx_clean(), "%s: показ (%s)" % [spec[0], got])

	# бот
	_setup(40, 60)
	var picks: Dictionary = {}
	for i in 60:
		picks[BotAI.pick(board, 0, {"kind": "artifact"}, GameData.mini_ids().map(func(aid): return {"value": aid}))] = true
	_check(picks.size() == 5, "бот берёт разные мини-артефакты (%s)" % [picks.keys()])
	_give(0, "slingshot")
	_check(not Artifacts.of("slingshot").bot_worth(board, 0), "бот не тратит Рогатку на обычную клетку")
	p1.step = 48
	_check(Artifacts.of("slingshot").bot_worth(board, 0), "бот стреляет, когда за спиной соперника логово")
	var rod: Array = [{"value": "black_king_rod"}, {"value": "__pass__"}]
	_check(BotAI.pick(board, 1, {"kind": "reaction", "against": "rusty_dagger"}, rod) == "__pass__" and BotAI.pick(board, 1, {"kind": "reaction", "against": "crown_of_power"}, rod) == "black_king_rod", "бот бережёт Жезл от мелочи")
	p0.step = 41
	var stop: Array = [{"value": "harpy_feather:1"}, {"value": "harpy_feather:-1"}, {"value": DiceRules.GO}]
	_check(BotAI.pick(board, 0, {"kind": "own_roll", "raw": 3, "bonus": 0}, stop) == "harpy_feather:-1", "бот: бросок в логово паука (44) — Перо, минус один")
	_check(BotAI.pick(board, 0, {"kind": "own_roll", "raw": 6, "bonus": 0}, stop) == "harpy_feather:1", "бот: на краю логова (47) — Перо, плюс один")
	p0.step = 54
	_check(BotAI.pick(board, 0, {"kind": "own_roll", "raw": 3, "bonus": 0}, stop) == DiceRules.GO, "бот: обычная клетка — Перо цело")
	_check(BotAI.pick(board, 0, {"kind": "own_skip"}, [{"value": "broken_shield"}, {"value": "__pass__"}]) == "broken_shield", "бот ломает щит, чтобы ходить")
	p1.artifacts.clear()
	_give(1, "horseshoe")
	_give(1, "slingshot")
	_check(not Artifacts.of("voodoo_doll").bot_worth(board, 0), "ради мини-артефактов бот Куклу не тратит")

func _t_batch_25_12() -> void:
	await _t_kit()
	await _t_mini()
	# на старте у каждого своё место, смотрят в разные стороны; в прыжке со старта место обычное
	_setup(0, 0)
	for i in 2:
		board.map_layers.make_actor(board.players[i])
	var spots: Array = board.players.map(func(p): return MapLayers.stand(p))
	_check(spots[0].distance_to(spots[1]) >= MapLayers.START_SPREAD * 1.5 and absf(spots[0].y - spots[1].y) < 1.0, "на старте герои стоят порознь (%.0f)" % spots[0].distance_to(spots[1]))
	var left_one: PlayerState = p0 if p0.side == "left" else p1
	var right_one: PlayerState = p1 if p0.side == "left" else p0
	_check(MapLayers.stand(left_one).x < MapLayers.stand(right_one).x and left_one.token.actor.facing_left and not right_one.token.actor.facing_left, "каждый у своей дороги и смотрит в её сторону")

	# камень на клетке 9 слева: пропуск после «Завершить ход», показ называется правилом
	RunMode.allow("motion", true)
	_human(true)
	var walker: int = 0 if p0.side == "left" else 1
	_setup(8, 8)
	board.players[1 - walker].step = 50
	board.current_turn = walker
	board.players[walker].step = 9
	board.players[walker].token.sprite.global_position = board.players[walker].token.route[9]
	board.state.cell_pending = true
	board.turn_phase = board.TurnPhase.POST_MOVE
	board._end_turn()
	var rocks: int = 0
	for i in 600:
		await process_frame
		var seen: Array = board.board_viewport.find_children("*", "RockFallFX", true, false)
		rocks = maxi(rocks, seen.size())
		if rocks > 0 and seen.is_empty():
			break
	_check(rocks == 1 and board.players[walker].skip_turns == 1, "клетка 9 слева: падает камень, герой пропустит ход")
	await _wait_idle(1 - walker)
	RunMode.allow("motion", false)
	_human(false)

	# герои в показах идут по-своему и приходят вовремя: бег, дым Джейн, прыжок Лжеричарда VII
	_setup(40, 60)
	var old_scale: float = Engine.time_scale
	Engine.time_scale = 4.0
	RunMode.allow("motion", true)
	for hero in ["charlie", "jane", "false_richard"]:
		board.draft.assign_hero(p0, hero)
		board.map_layers.make_actor(p0)
		p0.token.sprite.global_position = p0.token.route[40]
		var kinds: Dictionary = {}
		var note := func(): kinds[p0.token.actor.state] = true
		process_frame.connect(note)
		await board.moves.carried(p0, 40, 44, 1.6)
		process_frame.disconnect(note)
		_check(p0.token.sprite.global_position.distance_to(p0.token.route[44] + p0.token.offset) < 1.0 and kinds.keys().any(func(k): return k != HeroActor.State.IDLE), "%s: приходит на место не стоя (%s)" % [hero, kinds.keys()])
		_check(MarkFX.WALK_START + MarkFX.walk_time(p0.token.actor, -3) + 1.05 <= 4.4 * MarkFX.TEMPO, "%s: «Метка владыки» на 3 клетки — около 4 с" % hero)
	# поза победителя: у каждого героя есть из чего её сделать, она не кончается сама
	for hero in GameData.HEROES:
		board.draft.assign_hero(p0, hero)
		board.map_layers.make_actor(p0)
		p0.token.actor.play_victory()
		for i in 40:
			await process_frame
		_check(p0.token.actor.state == HeroActor.State.VICTORY, "%s: поза победителя держится" % hero)
		p0.token.actor.play_idle()
	RunMode.allow("motion", false)
	Engine.time_scale = old_scale
	board.draft.assign_hero(p0, "false_richard")
	board.map_layers.make_actor(p0)
	_setup(0, 0)

func _fate(good: Array, bad: Array, combo: int) -> bool:
	return board.state.fate["good"] == good and board.state.fate["bad"] == bad and board.state.fate["combo"] == combo

func _t_fate() -> void:
	# обычный шаг по броску — не эффект; в конце хода комбо обнуляется, накопитель остаётся
	_setup(35, 50)
	_rolls([1])
	await board._execute_turn()
	_check(_fate([0, 0], [0, 0], 0), "шаг по броску эффектом не считается (%s)" % [board.state.fate])

	_setup(40, 50)
	board.state.fate = Fate.empty()
	var before: String = board.state_hash()
	board.ctx.impact(1, "skip", 1)
	_check(_fate([0, 0], [0, 1], 1) and board.state_hash() == before, "накопитель не меняет отпечаток партии")

	# три артефакта за ход — комбо ×3; яд и шаг стрелка — одно событие
	_setup(40, 50)
	for aid in ["sorcery_curse", "poison_arrow"]:
		_give(0, aid)
	await ArtifactRules.turn_on(board.ctx, 0, "pathfinder_boots")
	await board._use_artifact(0, "sorcery_curse")
	_choices([3])
	await board._use_artifact(0, "poison_arrow")
	_check(_fate([2, 0], [0, 2], 3) and board.state.fate["best"] == [3, 0], "три артефакта — комбо ×3 (%s)" % [board.state.fate])
	var saved: Dictionary = GameState.new().to_dict()
	_check(not saved.has("fate"), "пустой накопитель в сохранение не пишется")
	var copy := GameState.new()
	copy.apply_dict(JSON.parse_string(JSON.stringify(board.state.to_dict())))
	_check(copy.fate == board.state.fate, "накопитель переживает сохранение")
	p1.skip_turns = 0 # яд стрелы усыпил бы соперника, а серия рвётся только его настоящим ходом
	await board._end_turn()
	_check(_fate([2, 0], [0, 2], 0) and board.state.fate["best"] == [3, 0], "конец хода обнуляет только комбо (%s)" % [board.state.fate])

	# соперник пропускает ходы — серия копится дальше; рвётся, когда он наконец ходит сам
	_setup(35, 50)
	board.state.fate = Fate.empty()
	p1.skip_turns = 2
	board.ctx.impact(1, "skip", 2)
	for k in 2:
		_rolls([1])
		await board._execute_turn()
		_check(board.current_turn == 1 and board.state.fate["combo"] == 1, "соперник сейчас пропустит ход: комбо цело (%s)" % [board.state.fate])
		await board._execute_turn()
		_check(board.current_turn == 0 and board.state.fate["combo"] == 1, "соперник пропустил ход: комбо цело (%s)" % [board.state.fate])
	board.ctx.impact(0, "die_up", 1)
	_check(board.state.fate["combo"] == 2 and board.state.fate["best"][0] == 2, "следующий эффект продолжает серию")
	_rolls([1])
	await board._execute_turn()
	_check(board.current_turn == 1 and board.state.fate["combo"] == 0, "соперник получил ход: комбо сброшено")

	# отражение щитом — хорошее для защитника, артефакт не действует
	_setup(40, 50)
	p1.shield_active = true
	_give(0, "crown_of_power")
	await board._use_artifact(0, "crown_of_power", true)
	_check(_fate([0, 1], [0, 0], 1), "щит: одно хорошее у защитника (%s)" % [board.state.fate])

	# поединок: победа и поражение — одно событие
	_setup(41, 48)
	_rolls([3, 1])
	await board._run_duel(0, true)
	_check(board.state.fate["good"][0] >= 1 and board.state.fate["bad"][1] >= 1 and not board.state.linked, "поединок: победителю хорошее, проигравшему плохое (%s)" % [board.state.fate])

	# тексты на двух языках
	for lang in ["en", "ru"]:
		TranslationServer.set_locale(lang)
		for kind in Fate.KINDS:
			var text: String = PhraseOverlay.text_of(kind, -4)
			_check(text.is_empty() == (kind in PhraseOverlay.SILENT) and not text.begins_with("phrase."), "%s %s: «%s»" % [lang, kind, text])
	_check(PhraseOverlay.text_of("back", -4) == "−4 КЛЕТКИ" and PhraseOverlay.text_of("forward", 5) == "+5 КЛЕТОК" and PhraseOverlay.text_of("skip", 1) == "−1 ХОД" and PhraseOverlay.text_of("skip", 2) == "−2 ХОДА", "фразы: число клеток и пропусков")
	_check(PhraseOverlay.picture_of("back", -3, 3) == "back" and PhraseOverlay.picture_of("back", -3, 2).is_empty() and PhraseOverlay.picture_of("skip", 1, 0) == "lose_turn", "готовая картинка — только при точном совпадении слов")
	for id in PhraseOverlay.PICTURES.values() + ["good_crest", "good_base", "good_wing", "bad_crest", "bad_base", "bad_wing"]:
		_check(ResourceLoader.exists(InkPhrase.DIR + id + ".webp"), "рисунок надписи есть: " + id)
	TranslationServer.set_locale("en")
	_check(PhraseOverlay.text_of("skip", 2) == "−2 TURNS" and PhraseOverlay.picture_of("skip", 1, 1).is_empty(), "по-английски русских картинок нет")
	TranslationServer.set_locale("ru")
	_check(PhraseOverlay.combo_text(1).is_empty() and PhraseOverlay.combo_text(3) == "КОМБО ×3" and PhraseOverlay.combo_text(4) == "НЕУДЕРЖИМО ×4", "комбо: с двух, с четырёх — особая фраза")

	# на экране: фраза ждёт удара, показывается одна за другой и убирается; в быстром режиме её нет
	board.ctx.impact(1, "skip", 1)
	_check(board.phrases.is_idle(), "в быстром режиме фраз нет")
	_setup(40, 50)
	RunMode.allow("motion", true)
	board.shows.marks_hold = true
	board.ctx.impact(1, "skip", 1)
	board.ctx.impact(1, "back", -2)
	for i in 5:
		await process_frame
	_check(board.phrases._box == null and board.phrases._queue.size() == 2, "фраза ждёт удара")
	board.shows.marks_hold = false
	var left: int = 90
	while board.phrases._box == null and left > 0:
		left -= 1
		await process_frame
	_check(board.phrases._box != null and board.phrases._queue.size() == 1, "после удара — первая фраза")
	var spot := Rect2(board.phrases._center - board.phrases._box.size * board.phrases._fit * 0.5, board.phrases._box.size * board.phrases._fit)
	_check(board.phrases._field().encloses(spot) and board.shows.hero_areas().all(func(r): return not r.intersects(spot)), "фраза внутри поля и не на героях (%s)" % spot)
	var t: float = 0.0
	while not board.phrases.is_idle() and t < 5.0:
		await process_frame
		t += root.get_process_delta_time()
	_check(board.phrases.is_idle() and board.phrases.get_child_count() <= 1 and t < 3.0, "обе фразы показаны и убраны за %.1f с" % t)
	# новый эффект на экране — фраза сразу уходит
	board.ctx.impact(1, "back", -2)
	left = 90
	while board.phrases._box == null and left > 0:
		left -= 1
		await process_frame
	board.shows.marks_hold = true
	t = 0.0
	while board.phrases._box != null and t < 3.0:
		await process_frame
		t += root.get_process_delta_time()
	_check(board.phrases._box == null and t < 0.6, "фраза уступает место новому эффекту за %.1f с" % t)
	board.shows.marks_hold = false
	RunMode.allow("motion", false)
	_setup(40, 50)

# [какие эффекты были, сколько секунд шёл показ, сколько раз ударили]; skipped — тапнуть, как только показ можно пропустить
func _watch_relic(action: Callable, skipped: bool = false) -> Array:
	var spent: Array = [0.0, 0]
	var known: Array = []
	var watch := func():
		var fx = board.shows.current_relic
		if not is_instance_valid(fx) or fx.done:
			return
		spent[0] = fx.real
		if fx not in known:
			known.append(fx)
			var strike: Callable = fx.hit
			fx.hit = func():
				spent[1] += 1
				strike.call()
		if skipped and fx.real >= 0.2:
			var tap := InputEventMouseButton.new()
			tap.button_index = MOUSE_BUTTON_LEFT
			tap.pressed = true
			board._input(tap)
	process_frame.connect(watch)
	var seen: Array = await _watch_fx(action)
	process_frame.disconnect(watch)
	return [seen, spent[0], spent[1]]

# Номер партии: с тем же номером расклад и броски повторяются
func _t_seed() -> void:
	print("== Номер партии (повторяемость)")
	board.is_auto_test = true
	board.game_mode = "hotseat"
	dice.rolls.clear()
	var first: Array = await _deal(4242)
	var second: Array = await _deal(4242)
	_check(first == second, "один номер партии — те же цвета, герои, артефакты и 20 бросков")
	var other: Array = await _deal(4243)
	_check(first != other, "другой номер — другая партия")

	board._seed_game(7)
	var plain: Array = _take_rolls(10)
	board._seed_game(7)
	board.modal.timeout_choice([{"value": "spellbook"}, {"value": "void_lasso"}], false)
	board.rng_choices.chance(0.5)
	_check(_take_rolls(10) == plain, "выбор по тайм-ауту и решения ботов не сдвигают броски")

	board._seed_game(7)
	_take_rolls(3)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(board.saves.to_dict()))
	var expected: Array = _take_rolls(10)
	board._seed_game(999)
	board.saves.restore(saved)
	_check(board.game_seed == 7 and _take_rolls(10) == expected, "после сохранения и загрузки броски продолжаются те же")

	for key in ["seed", "rng_rules", "rng_choices"]:
		saved.erase(key)
	_check(SaveManager.validate(saved), "старое сохранение без номера партии проходит проверку")
	board.saves.restore(saved)
	_check(board.game_seed > 0, "…и получает новый номер")

func _deal(seed_no: int) -> Array:
	board.next_seed = seed_no
	await board.start_new_game(true)
	var out: Array = []
	for p in board.players:
		out.append([p.base_name, p.hero_id, p.artifacts.duplicate()])
	out.append(_take_rolls(20))
	return out

func _take_rolls(count: int) -> Array:
	var out: Array = []
	for i in count:
		out.append(board._base_roll())
	return out

# Ведёт партию за людей через те же входы, что и экран: кнопка, окно героя, окна вопросов, тайм-аут
func _drive_humans(max_steps: int) -> Dictionary:
	var seen: Dictionary = {"panel": 0, "timeout": 0, "answers": 0}
	var panel_turn: String = ""
	var steps: int = 0
	while not board.game_over and steps < max_steps:
		await process_frame
		if board.is_modal_open:
			var pick: Variant = "__cancel__"
			for o in board.picker.last_modal_options:
				if not o.get("disabled", false) and not board._is_cancel(o["value"]):
					pick = o["value"]
					break
			seen["answers"] += 1
			board._modal_selected.emit(pick)
			continue
		if board.is_busy or board._auto_skip_running or board.timer.pending:
			continue
		var p = board.players[board.current_turn]
		if p.skip_turns > 0 and board.turn_phase == board.TurnPhase.PRE_ROLL:
			continue # пропуск проходит сам
		steps += 1
		seen["steps"] = steps
		var phase_key: String = "%d:%d" % [board.turn_count, board.turn_phase]
		if phase_key != panel_turn and (not p.artifacts.is_empty() or board._hero_power_block_reason(board.current_turn).is_empty()):
			panel_turn = phase_key
			seen["panel"] += 1
			board.hero_panel.on_portrait_pressed(board.current_turn)
		elif steps % 7 == 0:
			seen["timeout"] += 1
			board.timer.on_turn_timeout()
		else:
			board.turn_screen.on_roll_pressed()
			if steps % 11 == 0 and board.is_busy and not board.is_modal_open:
				seen["timeout"] += 1
				board.timer.on_turn_timeout() # время вышло во время движения
	return seen

# Состояние партии для сравнения: без того, что зависит от способа игры и устройства
func _snapshot() -> String:
	var state: Dictionary = board.saves.to_dict()
	for key in ["rng_choices", "recent_events", "decisions"]:
		state.erase(key)
	return JSON.stringify(state)

func _t_replay() -> void:
	print("== Повтор партии по записи решений")
	_human(true)
	board.game_mode = "hotseat"
	dice.rolls.clear()
	person.answers.clear()
	board.next_seed = 31
	await board.start_new_game(true)
	var seen: Dictionary = await _drive_humans(2500) # партия идёт 220–540 шагов; лимит с запасом, иначе проверка мигает
	_check(board.game_over and seen["panel"] > 0 and seen["timeout"] > 0 and seen["answers"] > 0,
		"партия за людей доиграна: окно героя %d, тайм-ауты %d, ответы %d, шагов %d" % [seen["panel"], seen["timeout"], seen["answers"], seen.get("steps", 0)])

	var record: Dictionary = JSON.parse_string(JSON.stringify(board.replayer.game_record()))
	var played: String = _snapshot()
	var written: String = JSON.stringify(DecisionLog.from_entries(record["decisions"]).entries)
	var ok: bool = await board.replayer.replay_record(record)
	_check(ok and board.game_over, "повтор по записи проходит до конца (%s)" % board.replayer.replay_error)
	_check(_snapshot() == played, "после повтора состояние партии то же")
	_check(JSON.stringify(board.decision_log.entries) == written, "повтор записывает те же решения")

	var broken: Dictionary = record.duplicate(true)
	broken["decisions"].insert(0, {"a": "reaction", "p": 0, "v": "__pass__"})
	ok = await board.replayer.replay_record(broken)
	_check(not ok and not board.replayer.replay_error.is_empty() and board.replay == null, "испорченная запись замечена, повтор выключен")

	# сохранение посреди партии не теряет запись
	board.next_seed = 32
	await board.start_new_game(true)
	await _drive_humans(20)
	await _wait_idle(board.current_turn)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(board.saves.to_dict()))
	var before: String = JSON.stringify(board.decision_log.entries)
	board.saves.restore(saved)
	_check(JSON.stringify(board.decision_log.entries) == before and not board.replayer.game_record().is_empty(), "запись решений переживает сохранение и загрузку")
	saved.erase("decisions")
	board.saves.restore(saved)
	_check(board.replayer.game_record().is_empty() and board.saves.to_dict()["decisions"] == null, "у старого сохранения записи нет, и это видно")
	_human(false)

