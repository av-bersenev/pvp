class_name MatchSave
extends RefCounted
# Сохранение и восстановление партии на устройстве. Файл пишет SaveManager (user://autosave.json).
# В headless, в автотесте, при повторе и по сети запись отключена.

var board: Node2D # game_board.gd

const RECENT_SAVED: int = 10

func _init(p_board: Node2D) -> void:
	board = p_board

# Перед выходом в меню: законченную партию не оставляем в «Продолжить», идущую сохраняем
func before_menu() -> void:
	if board.net != null: # сетевая партия не сохраняется и чужое сохранение не трогает
		return
	if board.game_over:
		SaveManager.delete()
	elif enabled():
		write()

# Файл user://autosave.json: см. scripts/save_manager.gd. В headless и в автотесте запись отключена.
func enabled() -> bool:
	return SaveManager.enabled() and not board.is_auto_test and board.replay == null and board.net == null

func write() -> void:
	if not enabled() or not board._game_started or board.game_over or board.players.size() < 2:
		return
	SaveManager.write(to_dict())

func to_dict() -> Dictionary:
	var d: Dictionary = board.state.to_dict()
	d["save_version"] = SaveManager.SAVE_VERSION
	d["mode"] = board.game_mode
	d["ai_difficulty"] = board.ai_difficulty
	d["seed"] = board.game_seed
	d["rng_rules"] = board.rng_rules.state_text()
	d["rng_choices"] = board.rng_choices.state_text()
	d["auto_draft"] = board._auto_draft
	d["decisions"] = board.decision_log.entries.duplicate(true) if board.decision_log.complete else null
	if board.clock.total() >= 1.0: # ключ только когда есть что писать: вид старых сохранений не меняется
		d["play_time"] = board.clock.to_list()
	d["recent_events"] = board.feed.recent_events.slice(maxi(0, board.feed.recent_events.size() - RECENT_SAVED)).duplicate(true)
	return d

# Восстановить состояние из словаря (уже проверенного SaveManager.validate). Числа из JSON — float, приводим к int.
func restore(d: Dictionary) -> void:
	board.game_over = false
	board.victory.overlay.visible = false
	board.game_mode = str(d.get("mode", "hotseat"))
	# номер партии и положение в потоках случайности; в старых сохранениях их нет — берём новый номер
	var saved_seed: int = int(d.get("seed", 0))
	board._seed_game(saved_seed if saved_seed != 0 else board._random_seed())
	if d.has("rng_rules") and d.has("rng_choices"):
		board.rng_rules.restore(str(d["rng_rules"]))
		board.rng_choices.restore(str(d["rng_choices"]))
	board._auto_draft = bool(d.get("auto_draft", false))
	var saved_decisions: Variant = d.get("decisions")
	board.decision_log = DecisionLog.from_entries(saved_decisions if saved_decisions is Array else [])
	board.decision_log.complete = saved_decisions is Array
	board.ai_difficulty = "novice" if str(d.get("ai_difficulty", "")) == "novice" else "experienced"
	board.onboarding.reset()
	board._clear_traps()
	var left_route: Array[Vector2] = board._build_route(board.path_p1_node)
	var right_route: Array[Vector2] = board._build_route(board.path_p2_node)
	var restored: Array[PlayerState] = []
	board.players = restored
	for pd in d["players"]:
		var base: String = str(pd.get("base_name", "Синий Л"))
		var sprite: Sprite2D = board.map_layers.sprite_for_color(base)
		var left: bool = str(pd["side"]) == "left"
		var p := PlayerState.new(base, str(pd["side"]), PlayerToken.new(sprite, left_route if left else right_route, Vector2(-board.TOKEN_SPREAD, 0) if left else Vector2(board.TOKEN_SPREAD, 0)))
		p.apply_dict(pd)
		p.token.sprite.global_position = p.token.route[p.step] + p.token.offset
		board.map_layers.make_actor(p)
		board.players.append(p)
	for t in d["traps"]:
		board._spawn_trap(int(t["step"]), int(t["owner_idx"]), str(t["type"]))
	board._reset_turn_state()
	board.state.apply_dict(d) # остальное состояние: пул, ход и его фаза, счётчики, журнал баланса
	var play_time: Variant = d.get("play_time", [])
	board.clock.from_list(play_time if play_time is Array else [], board.turn_count)
	board.feed.recent_events.clear()
	for e in d.get("recent_events", []):
		board.feed.recent_events.append({"turn": int(e.get("turn", 0)), "text": str(e.get("text", ""))})
	board.feed.refresh()
	board.status_label.text = ""
	board.cards.forget()

# Продолжить партию из сохранения: без драфта и вступления
func resume(d: Dictionary) -> void:
	board.is_busy = true
	restore(d)
	for i in board.players.size(): # сохранение до 25.12.2026: «Огненный шар» и «Подкова» тем, кто ещё на Горе
		ArtifactRules.give_kit(board.state, i)
	print("=== ПАРТИЯ ВОССТАНОВЛЕНА (ход %d) ===" % board.turn_count)
	board.cam.go_home(0.0)
	board._game_started = true
	board.is_busy = false
	board.turn_screen.prepare()
