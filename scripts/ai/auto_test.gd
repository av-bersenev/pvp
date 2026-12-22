class_name AutoTest
extends RefCounted
# Автотест: игра сама играет партии подряд, выбирая случайно (или умно, если board.ai_player.bot_smart).

var board: Node2D # game_board.gd

const AUTO_TEST_SPEED: float = 3.0
const AUTO_TEST_HERO_CHANCE: float = 0.2 # шанс применить силу героя перед ходом в автотесте
const AUTO_TEST_DEFER_CHANCE: float = 0.5 # шанс придержать силу или артефакт на ход после движения

var running: bool = false # идёт цикл _run_auto_test (сценарии ставят is_auto_test и без него)
var defer_chance: float = AUTO_TEST_DEFER_CHANCE # 0 — боты играют всё сразу (прогоны баланса)

func _init(p_board: Node2D) -> void:
	board = p_board

func toggle() -> void:
	if not board._dev_tools_enabled() or board.is_modal_open:
		return
	if board.is_auto_test:
		stop()
		return
	if board.is_busy:
		return
	
	board.is_auto_test = true
	Engine.time_scale = AUTO_TEST_SPEED
	board.auto_test_button.text = I18n.t("dev.stop")
	board.turn_screen.set_buttons_disabled(true)
	
	if board.game_over:
		await board.start_new_game(true)
	elif board.turn_phase == board.TurnPhase.POST_MOVE:
		await board.do_command({"c": "end"})
	
	run()

func run() -> void:
	running = true
	while board.is_auto_test and not board.game_over:
		# Силу героя можно применить и в чужой ход, поэтому перед каждым ходом
		# каждый герой с доступной силой пробует её применить
		for i in board.players.size():
			if i == board.current_turn and board.players[i].skip_turns == 0 and board.rng_choices.chance(defer_chance):
				continue # ходящий придержит силу до хода после движения
			board.is_busy = true
			await _auto_hero_power(i)
			board.is_busy = false
			if board.game_over or not board.is_auto_test:
				break
		if board.game_over or not board.is_auto_test:
			break

		board.is_busy = true
		await _auto_artifacts(board.current_turn)
		board.is_busy = false
		if board.game_over or not board.is_auto_test:
			break
		
		await board.do_command({"c": "turn"})
		if board.is_auto_test and not board.game_over:
			await board.get_tree().create_timer(0.35).timeout
	
	running = false
	stop()

# Бот автотеста применяет силу героя, если она доступна
func _auto_hero_power(idx: int) -> void:
	var use: bool = BotAI.should_use_hero(board, idx) if board.ai_player.bot_smart else (board._hero_power_block_reason(idx).is_empty() and board.rng_choices.chance(AUTO_TEST_HERO_CHANCE))
	if use:
		print("Автотест: %s применяет силу героя" % board.players[idx].display_name())
		await board.do_command({"c": "hero", "p": idx})

# Бот автотеста играет артефакты: умный — все подходящие, обычный — с шансом 40% один случайный.
# До броска часть придерживается (auto_defer_chance), чтобы прогоны проходили и ход после движения.
func _auto_artifacts(idx: int) -> void:
	var p: PlayerState = board.players[idx]
	var before_roll: bool = board.turn_phase == board.TurnPhase.PRE_ROLL
	if (before_roll and p.skip_turns > 0) or not (board.ai_player.bot_smart or board.rng_choices.chance(0.4)):
		return
	var usable: Array = []
	if board.ai_player.bot_smart:
		usable = BotAI.artifacts_to_play(board, idx)
	else:
		for aid in p.artifacts:
			if board._artifact_block_reason(idx, aid).is_empty():
				usable.append(aid)
		if not usable.is_empty():
			usable = [board.rng_choices.pick(usable)]
	for aid in usable:
		if board.game_over or not board.is_auto_test:
			return
		if not (aid in p.artifacts) or not board._artifact_block_reason(idx, aid).is_empty():
			continue
		if before_roll and board.rng_choices.chance(defer_chance):
			continue
		await board.do_command({"c": "artifact", "p": idx, "id": aid})
		if p.fixed_roll > 0 and board.turn_phase == board.TurnPhase.PRE_ROLL: # «Мантия»: число назначено, сразу идём
			return

# Ход после движения у бота автотеста (у человека это кнопки до «ЗАВЕРШИТЬ ХОД»)
func auto_post_move(idx: int) -> void:
	await _auto_hero_power(idx)
	if not board.game_over and board.is_auto_test:
		await _auto_artifacts(idx)

func stop() -> void:
	board.is_auto_test = false
	board._apply_anim_speed()
	board.auto_test_button.text = I18n.t("dev.start")
	# в окне после финиша автотеста статистика открывается сразу; прогонам без окна она не нужна
	if board.game_over and DisplayServer.get_name() != "headless":
		board.victory.overlay.visible = true
	if not board.is_busy and not board.is_modal_open:
		board.turn_screen.prepare()
