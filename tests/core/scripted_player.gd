extends AiPlayer
# Ответы на окна партии по порядку (значения вариантов): ставится на место board.ai_player в tests/scenarios.gd.
# «__pass__» — пропустить реакцию, «__cancel__» — отменить. Когда ответы кончились, отвечает обычный бот.

var answers: Array = []

func bot_answer(about: Dictionary, title: String, options: Array, who: int) -> Variant:
	var valid: Array = options.filter(func(o): return not o.get("disabled", false) and not board._is_cancel(o.get("value")))
	if not valid.is_empty() and not answers.is_empty():
		var want: Variant = answers.pop_front()
		if board._is_cancel(want):
			return want
		for o in valid:
			if typeof(o["value"]) == typeof(want) and o["value"] == want:
				return want
		print("ТЕСТ: ответ «%s» не найден среди вариантов окна «%s»" % [str(want), title])
	return super(about, title, options, who)

# «Палец» человека: когда на карте открыт настоящий выбор клетки, нажимает следующий ответ. Звать каждый кадр
func tap() -> void:
	if not answers.is_empty() and board.picker.modal_picks_cells:
		board._modal_selected.emit(answers.pop_front())
