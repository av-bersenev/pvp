extends RulesView
# Пульт без экрана: отвечает на вопросы правил и помнит, что его просили показать.
# Ответы берутся из answers по порядку; когда их нет — случайный допустимый (random = true) или «пас» / отмена.

var state: GameState
var rng: GameRng # для случайных ответов
var random: bool = false
var answers: Array = []
var asked: Array = [] # виды вопросов по порядку: reaction, param, cell…
var shown: Array = [] # что показали: "relic crown_of_power", "shield", "try joker_trap"…
var unknown: Array = [] # ответы, которых не было среди вариантов: ошибка теста
var winner: int = -1

func ask(about: Dictionary, _title: String, _desc: String, options: Array, _who: int, _art: Texture2D = null) -> Variant:
	return _answer(str(about["kind"]), options)

func ask_board(about: Dictionary, _title: String, _desc: String, options: Array, _marks: Array, _who: int) -> Variant:
	return _answer(str(about["kind"]), options)

func pick_trap_cell(idx: int, _title: String, _desc: String, from_cell: int, picked: Array[int], banned: Array = []) -> Variant:
	var options: Array = []
	for c in range(from_cell, GameData.FINISH_STEP):
		if not (c in banned or c in picked or MoveRules.has_trap_at(state, c, idx)):
			options.append({"value": c})
	return _answer("cell", options)

func artifact_option(aid: String) -> Dictionary:
	return {"value": aid}

func _answer(kind: String, options: Array) -> Variant:
	asked.append(kind)
	var values: Array = options.filter(func(o): return not o.get("disabled", false)).map(func(o): return o["value"])
	if not answers.is_empty():
		var want: Variant = answers.pop_front()
		if not values.any(func(v): return typeof(v) == typeof(want) and v == want):
			unknown.append(want)
		return want
	if random:
		return rng.pick(values.filter(func(v): return not RulesContext.is_cancel(v)))
	if DiceRules.GO in values:
		return DiceRules.GO
	return "__pass__" if "__pass__" in values else (false if false in values else "__cancel__")

func relic(id: String, _idx: int, _data: Dictionary = {}) -> void:
	shown.append("relic " + id)

func artifact_try(aid: String, _idx: int, _choice: Dictionary, by: String) -> void:
	shown.append("try %s by %s" % [aid, by])

func shield(_victim_idx: int, _source_idx: int, _with_arrow: bool) -> void:
	shown.append("shield")

func monster_shield(_idx: int, _monster_id: String) -> void:
	shown.append("shield")

func duel_call(_idx: int) -> void:
	shown.append("duel_call")

func walk_or_effect(effect_id: String, _idx: int, _from_step: int, _to_step: int) -> void:
	if not effect_id.is_empty():
		shown.append("move " + effect_id)

func victory(idx: int) -> void:
	winner = idx
