class_name BoardView
extends RulesView
# Рабочий «пульт» для игры: переводит действия правил (rules_view.gd) в вызовы экрана доски.
# Пока вся показная часть лежит в game_board.gd, этот класс просто зовёт её; этап 6 разнесёт её по
# своим файлам, а здесь останутся только вызовы к ним. Быстрый режим (автотест, повтор, headless)
# проверяется здесь, а не в правилах.

var board: Node2D # game_board.gd
var log: ViewLog = null # не null только в проверках (tests/autorun.gd --viewlog)

func _init(p_board: Node2D) -> void:
	board = p_board

func _log(action: String, data: Array) -> void:
	if log != null:
		log.add(action, data)

# Только значения из списка вариантов (подписи и карточки в журнал не идут)
static func _values(options: Array) -> Array:
	var out: Array = []
	for o in options:
		out.append(o.get("value") if o is Dictionary else o)
	return out

# --- лента событий и паузы ---
func event(text: String) -> void:
	_log("event", [text])
	board._push_event(text)

func pause(seconds: float) -> void:
	_log("pause", [seconds])
	await board._wait_readable(seconds * board.PAUSE_K, board._take_event_text())

func wait(seconds: float) -> void:
	_log("wait", [seconds])
	await board._wait_readable(seconds)

func delay(seconds: float) -> void:
	_log("delay", [seconds])
	await board.get_tree().create_timer(seconds * board.PAUSE_K).timeout

func forget_event() -> void:
	_log("forget_event", [])
	board._take_event_text()

func draft_pause(player_idx: int) -> void:
	_log("draft_pause", [player_idx])
	await board._wait_readable(board.DRAFT_AI_PAUSE if board._is_ai_player(player_idx) or board._is_remote(player_idx) else board.DRAFT_PICK_PAUSE)

# --- герой на поле ---
func hero_cast(idx: int) -> void:
	_log("hero_cast", [idx])
	board.players[idx].actor.play_cast()

func hero_action(idx: int) -> void:
	_log("hero_action", [idx])
	board.players[idx].actor.play_action()

func duel_call(idx: int) -> void:
	_log("duel_call", [idx])
	await board._play_duel_call(idx)

func hero_hit(idx: int, strong: bool = false) -> void:
	_log("hero_hit", [idx, strong])
	board.players[idx].actor.play_hit(strong)

func hero_flash(idx: int, color: Color, size: float, duration: float) -> void:
	_log("hero_flash", [idx, color.to_html(), size, duration])
	board.players[idx].actor.flash(color, size, duration)

func arrow_hit(idx: int) -> void:
	_log("arrow_hit", [idx])
	if board._fast_mode():
		board.players[idx].actor.play_hit()

# --- эффекты на карте ---
func fx_flash(idx: int, step: int, color: Color, size: float, duration: float) -> void:
	_log("fx_flash", [idx, step, color.to_html(), size, duration])
	if not board._fast_mode():
		board.fx.flash(board.players[idx].route[step], color, size, duration)

func fx_ring(idx: int, step: int, color: Color, size: float, duration: float) -> void:
	_log("fx_ring", [idx, step, color.to_html(), size, duration])
	if not board._fast_mode():
		board.fx.ring(board.players[idx].route[step], color, size, duration)

func fx_bolt(from_idx: int, to_idx: int, color: Color) -> void:
	_log("fx_bolt", [from_idx, to_idx, color.to_html()])
	if not board._fast_mode():
		var a = board.players[from_idx]
		var b = board.players[to_idx]
		board.fx.bolt(a.route[a.step], b.route[b.step], color)

func fx_projectile(from_idx: int, to_idx: int, color: Color) -> void:
	_log("fx_projectile", [from_idx, to_idx, color.to_html()])
	board._fx_projectile(from_idx, to_idx, color)

func cell_shot(idx: int, opp_idx: int) -> void:
	_log("cell_shot", [idx, opp_idx])
	if board.world_animator != null:
		var opp = board.players[opp_idx]
		board.world_animator.trigger_nearby(opp.route[opp.step])
		await board._play_cell_shot(idx, opp_idx) # клетки 53 и 75: стреляет катапульта / баллиста (на остальных клетках ничего)

func mantle(value: int) -> void:
	_log("mantle", [value])
	await board._play_mantle(value)

func shield(victim_idx: int, source_idx: int, with_arrow: bool) -> void:
	_log("shield", [victim_idx, source_idx, with_arrow])
	await board._play_shield(victim_idx, board._hero_cell(source_idx), with_arrow)

func monster_lunge(idx: int, monster_id: String) -> void:
	_log("monster_lunge", [idx, monster_id])
	var p = board.players[idx]
	await board._fx_monster_lunge(monster_id, p.route[p.step])

func monster_shield(idx: int, monster_id: String) -> void:
	_log("monster_shield", [idx, monster_id])
	var p = board.players[idx]
	var lair: Variant = board.world_animator.monster_position(monster_id) if board.world_animator != null else null
	await board._play_shield(idx, lair if lair != null else p.route[p.step] + Vector2(1, 0), false,
		board._fx_monster_lunge.bind(monster_id, p.route[p.step]))

func shake() -> void:
	_log("shake", [])
	board._shake_camera()

# --- камера ---
func zoom_begin(idx: int) -> void:
	_log("zoom_begin", [idx])
	var arrow: bool = board.state.move_effect == "diamond_arrow" # выстрел показываем от стрелка
	await board._begin_turn_zoom(idx, board._hero_cell(1 - idx) if arrow else null)

func zoom_end() -> void:
	_log("zoom_end", [])
	await board._end_turn_zoom()

func follow(idx: int, step: int) -> void:
	_log("follow", [idx, step])
	board._follow_move(board.players[idx], step)

func camera_to_dungeon(idx: int) -> void:
	_log("camera_to_dungeon", [idx])
	if not board._turn_zoom_active: # при приближении камеру ведёт слежение за героем
		board._view_zone(board.ZONE_DUNGEON, board.players[idx].route[GameData.PORTAL_TO], 1.0) # камера переезжает в Подземелье

# --- движение героя ---
func walk(idx: int, from_step: int, to_step: int) -> void:
	_log("walk", [idx, from_step, to_step])
	await board._animate_walk(board.players[idx], from_step, to_step)

func jump(idx: int, to_step: int) -> void:
	_log("jump", [idx, to_step])
	await board._animate_jump(board.players[idx], to_step)

func walk_or_effect(effect_id: String, idx: int, from_step: int, to_step: int) -> void:
	_log("walk_or_effect", [effect_id, idx, from_step, to_step])
	if effect_id.is_empty() or board._fast_mode():
		await board._animate_walk(board.players[idx], from_step, to_step)
	else:
		await board._animate_artifact(effect_id, idx, from_step, to_step)

func portal_out(idx: int) -> void:
	_log("portal_out", [idx])
	var p = board.players[idx]
	if not board._fast_mode():
		board.fx.spiral(p.route[GameData.PORTAL_FROM], Color("#5FE8D6"))
	await p.actor.play_portal_out(p.route[GameData.PORTAL_FROM])

func portal_in(idx: int) -> void:
	_log("portal_in", [idx])
	var p = board.players[idx]
	if board._fast_mode():
		await board._animate_jump(p, GameData.PORTAL_TO)
	else:
		p.sprite.global_position = p.route[GameData.PORTAL_TO] + p.offset
		await p.actor.play_portal_in(p.route[GameData.PORTAL_TO])

func swap_jumps(idx: int, step_a: int, step_b: int) -> void:
	_log("swap_jumps", [idx, step_a, step_b])
	var p = board.players[idx]
	var opp = board.players[1 - idx]
	board._fx_projectile(idx, 1 - idx, Color("#7FC36B"))
	# оба переходят одновременно: сначала свои движения, потом общее ожидание
	var pending: Array = [2]
	var done := func(): pending[0] -= 1
	var go_a := func():
		await board._animate_jump(p, step_b)
		done.call()
	var go_b := func():
		await board._animate_jump(opp, step_a)
		done.call()
	go_a.call()
	go_b.call()
	while pending[0] > 0:
		await board.get_tree().process_frame

# --- кубики и итоги ---
func show_turn_roll(idx: int, shown_rolls: Array, chosen_raw: int, doubled: bool, result: int) -> void:
	_log("show_turn_roll", [idx, shown_rolls, chosen_raw, doubled, result])
	if board.dice_overlay != null:
		var p = board.players[idx]
		await board.dice_overlay.show_turn_roll(p.display_name(), board._token_color(p), shown_rolls, chosen_raw, doubled, p.dice_modifier, result)

func show_double(idx: int, raw: int, result: int) -> void:
	_log("show_double", [idx, raw, result])
	if board.dice_overlay != null:
		var p = board.players[idx]
		await board.dice_overlay.show_double(p.display_name(), board._token_color(p), raw, p.dice_modifier, result)

func show_duel(a_idx: int, roll_a: int, b_idx: int, roll_b: int, title: String) -> void:
	_log("show_duel", [a_idx, roll_a, b_idx, roll_b, title])
	await board._show_duel_dice(board.players[a_idx], roll_a, board.players[b_idx], roll_b, title)

func victory(idx: int) -> void:
	_log("victory", [idx])
	var p = board.players[idx]
	var max_index: int = p.route.size() - 1
	p.actor.play_cast()
	if not board._fast_mode():
		board.fx.fireworks(p.route[max_index])
		if board.world_animator != null:
			board.world_animator.play_victory() # кубок вспыхивает; экран победы — после короткой паузы (тап пропускает)
			await board._wait_readable(1.8)
	board._push_event(I18n.t("log.won") % p.display_name())
	board.highlight_layer.clear()
	board._close_player_info()
	board._show_victory(p)
	# и под автотестом: сохранение могло остаться от ручной части той же партии
	if board.net == null:
		SaveManager.delete() # партия окончена — «Продолжить» больше не нужно

# --- ловушки на карте ---
func trap_marker(cell: int, owner: int, kind: String) -> Object:
	_log("trap_marker", [cell, owner, kind])
	return board._make_trap_marker(cell, owner, kind)

# Сработавший скелет исчезает с поля: живой скелет уходит в дым (despawn), в fast_mode узел удаляется сразу
func trap_removed(marker: Object) -> void:
	_log("trap_removed", [])
	if not is_instance_valid(marker):
		return
	var node: Node = marker as Node
	var a: AnimatedSprite2D = node.get_meta("anim") if node.has_meta("anim") else null
	if a != null and not board._fast_mode() and a.sprite_frames.has_animation("despawn"):
		a.play("despawn")
		a.animation_finished.connect(node.queue_free)
		return
	node.queue_free()

func trap_discarded(marker: Object) -> void:
	_log("trap_discarded", [])
	if is_instance_valid(marker):
		(marker as Node).queue_free()

# --- вопросы игроку ---
func ask(about: Dictionary, title: String, desc: String, options: Array, who: int, art: Texture2D = null) -> Variant:
	_log("ask", [about.get("kind", ""), who, title, _values(options)])
	return await board._decide(about, title, desc, options, who, art)

func ask_board(about: Dictionary, title: String, desc: String, options: Array, marks: Array, who: int) -> Variant:
	_log("ask_board", [about.get("kind", ""), who, title, _values(options), marks.size()])
	return await board._decide_board(about, title, desc, options, marks, who)

func pick_trap_cell(idx: int, title: String, desc: String, from_cell: int, picked: Array[int]) -> Variant:
	_log("pick_trap_cell", [idx, from_cell, picked])
	return await board._pick_trap_cell(idx, title, desc, from_cell, picked)

func artifact_pick_begin(idx: int, starter: bool) -> String:
	_log("artifact_pick_begin", [idx, starter])
	var desc: String = I18n.t("draft.pick_one")
	board._starter_choice = starter and not board.is_auto_test and not board._is_ai_player(idx) and not board._is_remote(idx)
	if board._starter_choice:
		var hero: String = board.players[idx].hero_id
		board._starter_line = I18n.t("draft.player_line") % [idx + 1, GameData.hero_short(hero).get_slice(" (", 0)]
		board._starter_portrait = ArtAssets.hero_portrait(hero)
	if board._starter_choice and board._onboarding_enabled():
		desc = I18n.t("draft.pick_start")
	return desc

func artifact_pick_end() -> void:
	_log("artifact_pick_end", [])
	board._starter_choice = false
	board.draft_recommend_button.visible = false

func artifact_option(aid: String) -> Dictionary:
	_log("artifact_option", [aid])
	return {"label": "%s\n%s" % [GameData.artifact_name(aid), GameData.artifact_desc(aid)], "value": aid,
		"card": board._artifact_card(aid, GameData.artifact_name(aid))}

func move_marks(idx: int, moves: Array, kind: String) -> Array:
	_log("move_marks", [idx, kind, _values(moves)])
	return board._move_highlights(idx, moves, kind)

func monster_art(monster_id: String) -> Texture2D:
	_log("monster_art", [monster_id])
	return ArtAssets.monster_icon(monster_id)

func dice_face_icon(n: int) -> Texture2D:
	_log("dice_face_icon", [n])
	return load("res://assets/art/fx/fortune_mantle/art/face_%d.png" % n)
