class_name MatchDraft
extends RefCounted
# Начало партии: выбор героев и стартовых артефактов.

var board: Node2D # game_board.gd

func _init(p_board: Node2D) -> void:
	board = p_board

# «В главное меню» в драфте и на экране итогов (в драфте партия ещё не начата и не пишется)
func leave_to_menu() -> void:
	if board.net != null and not board.game_over and board.net_error.is_empty():
		if not await board.online.confirm_leave():
			return
		OnlineSave.delete()
		await board.net.leave() # выход — это сдача: соперник получает победу сразу
	board.saves.before_menu()
	var sess: Node = board._session()
	if sess != null:
		sess.go_to_menu()
	else:
		board.get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func run(force_random: bool = false) -> void:
	var free_heroes: Array[String] = []
	for hid in GameData.HEROES.keys():
		free_heroes.append(hid)
	
	var quick_random: bool = force_random or board.is_auto_test
	
	# 1. Выбор героев
	for i in board.players.size():
		if quick_random and not board.players[i].is_ai:
			var hid: String = board.rng_rules.pick(free_heroes)
			assign_hero(board.players[i], hid)
			free_heroes.erase(hid)
			continue
		
		var opts: Array = []
		if i == 0 and board.net == null: # в сети каждый выбирает только за себя
			opts.append({"label": I18n.t("draft.random"), "value": "__random_all__"})
		for hid in free_heroes:
			opts.append({
				"label": "%s — «%s»\n%s" % [GameData.hero_name(hid), GameData.hero_ability(hid), GameData.hero_desc(hid)],
				"value": hid,
				"card": board.modal.hero_card(hid)
			})
		
		var chosen = await board._decide({"kind": "hero"}, I18n.t("draft.hero_title") % I18n.player_name(board.players[i].base_name), I18n.t("draft.hero_desc"), opts, i,
			null, I18n.t("draft.player_line") % [i + 1, I18n.player_name(board.players[i].base_name)])
		if chosen == "__random_all__":
			quick_random = true
			var hid: String = board.rng_rules.pick(free_heroes)
			assign_hero(board.players[i], hid)
			free_heroes.erase(hid)
		else:
			assign_hero(board.players[i], chosen)
			free_heroes.erase(chosen)
	
	# 2. Выбор 1 стартового артефакта каждому игроку
	for i in board.players.size():
		if quick_random and not board.players[i].is_ai:
			var aid: String = board.rng_rules.pick(board._artifact_pool(false))
			board.available_artifacts.erase(aid)
			board._give_artifact(i, aid)
			print("Старт: %s получил «%s»" % [board.players[i].display_name(), GameData.ARTIFACTS[aid]["name"]])
		else:
			await board._grant_artifact_choice(i, I18n.t("draft.artifact_title") % board.players[i].display_name(), true)

func assign_hero(p: PlayerState, hid: String) -> void:
	p.hero_id = hid
	p.hero_uses = GameData.HEROES[hid]["uses"]
	print("Герой: %s -> %s" % [p.base_name, GameData.HEROES[hid]["name"]])
	if p.token.actor != null:
		p.token.actor.configure(hid, board._token_color(p), p.token.sprite.texture)
