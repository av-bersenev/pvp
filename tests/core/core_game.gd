extends RefCounted
# Партия без сцены: только состояние, правила и пульт с ответами. Быстро, повторяется по номеру.

const Rng = preload("res://tests/core/scripted_rng.gd")
const View = preload("res://tests/core/scripted_view.gd")
const MAX_TURNS: int = 1500

var state := GameState.new()
var view := View.new()
var dice := Rng.new()
var choices := GameRng.new()
var ctx: RulesContext
var p0: PlayerState
var p1: PlayerState

func _init(game_no: int = 1) -> void:
	dice.reseed(game_no)
	choices.reseed(hash("choices %d" % game_no))
	view.state = state
	view.rng = choices
	ctx = RulesContext.new(state, view, dice, {})
	state.available_artifacts.assign(GameData.pool_ids())
	for i in 2:
		state.players.append(PlayerState.new("Синий Л" if i == 0 else "Красный П", "left" if i == 0 else "right"))
	p0 = state.players[0]
	p1 = state.players[1]

# Позиция для проверки: герои и клетки
func place(hero0: String, step0: int, hero1: String, step1: int) -> void:
	for spec in [[p0, hero0, step0], [p1, hero1, step1]]:
		spec[0].hero_id = spec[1]
		spec[0].hero_uses = GameData.HEROES[spec[1]]["uses"]
		spec[0].step = spec[2]
		spec[0].portal_passed = spec[2] >= GameData.PORTAL_TO

func give(idx: int, aid: String) -> void:
	state.available_artifacts.erase(aid)
	ArtifactRules.give(state, idx, aid)

# Целая партия случайных решений. Возвращает найденные нарушения
func play_random() -> Array:
	view.random = true
	var heroes: Array = GameData.HEROES.keys()
	dice.shuffle(heroes)
	place(heroes[0], 0, heroes[1], 0)
	for i in 2:
		give(i, dice.pick(ArtifactRules.pool(state, false)))
		ArtifactRules.give_kit(state, i)
	var problems: Array = []
	while not state.game_over and state.turn_count < MAX_TURNS:
		var idx: int = state.current_turn
		await _act(idx)
		if not state.game_over and await TurnRules.play(ctx, idx, false) == TurnRules.Outcome.MOVED:
			await _act(idx)
		if not state.game_over:
			await TurnRules.finish(ctx)
		problems = check()
		if not problems.is_empty():
			break
	if not state.game_over:
		problems.append("партия не закончилась: ходов %d" % state.turn_count)
	return problems

func _act(idx: int) -> void:
	if HeroRules.power_block_reason(state, idx).is_empty() and choices.chance(0.35):
		await HeroRules.activate(ctx, idx)
	if state.game_over or not choices.chance(0.5):
		return
	var usable: Array = state.players[idx].artifacts.filter(func(aid): return ArtifactRules.block_reason(state, idx, aid).is_empty())
	if not usable.is_empty():
		await ArtifactRules.use(ctx, idx, choices.pick(usable))

# То, что верно в любой момент партии
func check() -> Array:
	var bad: Array = []
	var seen: Dictionary = {}
	for aid in state.available_artifacts + p0.artifacts + p1.artifacts:
		if not GameData.in_pool(aid): # «Шар» и «Подкова» есть у обоих, мини-артефакты повторяются
			continue
		if seen.has(aid):
			bad.append("артефакт в двух местах: " + aid)
		seen[aid] = true
	for i in 2:
		var p: PlayerState = state.players[i]
		if p.step < 0 or p.step > GameData.FINISH_STEP:
			bad.append("клетка вне маршрута: %d" % p.step)
		if p.skip_turns < 0 or p.hero_uses < 0:
			bad.append("отрицательный счётчик у игрока %d" % i)
		for aid in GameData.mini_ids():
			if aid in state.available_artifacts:
				bad.append("мини-артефакт в пуле: " + aid)
		for aid in GameData.kit_ids():
			if p.artifacts.count(aid) > 1 or aid in state.available_artifacts or (aid in p.artifacts and p.step >= GameData.PORTAL_TO):
				bad.append("лишний артефакт Горы у игрока %d: %s" % [i, aid])
		for aid in p.artifact_charges:
			if int(p.artifact_charges[aid]) <= 0 or not (aid in p.artifacts):
				bad.append("лишние заряды: " + aid)
	var cells: Dictionary = {}
	for t in state.traps:
		var key: String = str(t["cell"]) if t["cell"] >= GameData.SHARED_START else "%d/%d" % [t["cell"], t["owner"]]
		if cells.has(key):
			bad.append("две ловушки на клетке " + key)
		cells[key] = true
	if state.game_over != (p0.step == GameData.FINISH_STEP or p1.step == GameData.FINISH_STEP) or (state.game_over and view.winner < 0):
		bad.append("конец партии и финиш не совпадают")
	if state.linked or not state.move_effect.is_empty() or state.roll_walk or state.skip_lifted or state.turn_ending and not state.game_over:
		bad.append("после хода остался временный флаг")
	return bad
