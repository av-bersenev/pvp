class_name AiPlayer
extends RefCounted
# Ход ИИ в режиме «Против ИИ» и ответы ботов на вопросы игры. Сами решения принимает BotAI.

var board: Node2D # game_board.gd

var _ai_turn_running: bool = false
var bot_smart: bool = false # осмысленные боты (tests/autorun.gd): силы, артефакты и реакции применяются всегда

func _init(p_board: Node2D) -> void:
	board = p_board

# Ответ бота на окно выбора: сценарные ответы теста (test_choices), решение BotAI или случайный вариант.
# who — индекс игрока, которому адресовано окно (-1 — не определён).
func bot_answer(about: Dictionary, title: String, options: Array, who: int) -> Variant:
	var valid: Array = options.filter(func(o): return not o.get("disabled", false) and not board._is_cancel(o.get("value")))
	if valid.is_empty():
		return null
	if not board.test_choices.is_empty():
		var want: Variant = board.test_choices.pop_front()
		if board._is_cancel(want):
			return want
		for o in valid:
			if typeof(o["value"]) == typeof(want) and o["value"] == want:
				return want
		print("ТЕСТ: ответ «%s» не найден среди вариантов окна «%s»" % [str(want), title])
	var is_ai_player: bool = who >= 0 and who < board.players.size() and board.players[who].is_ai
	if bot_smart or is_ai_player:
		var smart: Variant = BotAI.pick(board, who, about, valid)
		if smart != null:
			return smart
	return board.rng_choices.pick(valid)["value"]

# Плавная пауза в действиях ИИ (0.6–0.9 с). Таймер идёт со скоростью анимаций (1x/2x), в тестах пропускается.
func pause() -> void:
	if board._fast_mode():
		return
	await board._wait_readable(randf_range(0.6, 0.9), board.status_label.text)

# Объявить выбор ИИ в статусе и выдержать паузу, чтобы игрок успел заметить действие
func announce(title: String, options: Array, value: Variant) -> void:
	var label: String = ""
	for o in options:
		if typeof(o["value"]) == typeof(value) and o["value"] == value:
			label = str(o["label"])
	var short_name: String = label.get_slice("\n", 0)
	var text: String = ""
	if title.begins_with(I18n.t("modal.reaction_prefix")):
		text = I18n.t("ai.answers") % short_name.get_slice(":", 0)
	elif title.begins_with(I18n.t("modal.reroll_prefix")):
		if typeof(value) == TYPE_BOOL and value:
			text = I18n.t("ai.reroll")
	elif value is String and GameData.HEROES.has(value):
		text = I18n.t("ai.picks_hero") % GameData.hero_short(value)
	elif value is String and GameData.ARTIFACTS.has(value):
		text = I18n.t("ai.picks_artifact") % GameData.artifact_name(value)
	if text.is_empty():
		return
	# в драфте о выбранном артефакте скажет сообщение о получении, здесь не повторяемся
	if board._in_draft and value is String and GameData.ARTIFACTS.has(value):
		return
	board.status_label.text = text
	if board._in_draft:
		await board._wait_readable(board.DRAFT_AI_PAUSE)
	else:
		await pause()

# Бот ходит как игрок: сила героя, артефакты, бросок. Каждое действие объявляется в статусе и
# предваряется паузой 0.6–0.9 с, чтобы человек успевал следить. Решения принимает BotAI.
func take_turn() -> void:
	if _ai_turn_running or board.game_over or board.is_auto_test or board.replay != null or board.players.size() < 2:
		return
	var idx: int = board.current_turn
	var p: PlayerState = board.players[idx]
	if not p.is_ai or board.is_busy or board.is_modal_open:
		return
	_ai_turn_running = true
	board.is_busy = true
	board.turn_screen.set_buttons_disabled(true)
	if board.turn_phase == board.TurnPhase.POST_MOVE: # партия восстановлена после движения бота
		_ai_turn_running = false
		await finish_turn()
		return
	if p.skip_turns == 0:
		await _ai_actions(idx)
	if board.game_over:
		_ai_turn_running = false
		board.is_busy = false
		board.turn_screen.prepare()
		return
	if p.skip_turns > 0:
		board.status_label.text = I18n.t("ai.skips")
		await board.turn_screen.show_skip_toast(p)
	else:
		board.status_label.text = I18n.t("ai.rolls")
		await pause()
	_ai_turn_running = false
	await board.do_command({"c": "turn"})

# Сила героя и артефакты бота (до броска или после движения)
func _ai_actions(idx: int) -> void:
	var p: PlayerState = board.players[idx]
	if BotAI.should_use_hero(board, idx):
		board.status_label.text = I18n.t("ai.power") % GameData.hero_ability(p.hero_id)
		await pause()
		await board.do_command({"c": "hero", "p": idx})
	for aid in BotAI.artifacts_to_play(board, idx):
		if board.game_over:
			break
		if not (aid in p.artifacts) or not board._artifact_block_reason(idx, aid).is_empty():
			continue
		board.status_label.text = I18n.t("ai.plays") % GameData.artifact_name(aid)
		await pause()
		await board.do_command({"c": "artifact", "p": idx, "id": aid})
		if p.fixed_roll > 0 and board.turn_phase == board.TurnPhase.PRE_ROLL: # «Мантия»: число назначено, сразу идём
			break

# Фаза после движения у бота: доиграть карты и завершить ход
func finish_turn() -> void:
	board.is_busy = true
	await _ai_actions(board.current_turn)
	if board.game_over:
		board.is_busy = false
		board.turn_screen.prepare()
		return
	await board.do_command({"c": "end"})
