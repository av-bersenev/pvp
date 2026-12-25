class_name BoardPicker
extends RefCounted
# Выбор цели прямо на карте: подсветка вариантов, плашка с вопросом, тап по клетке.
# Здесь же подсветка клеток в свой ход, пока выбор не открыт.

var board: Node2D # game_board.gd

const ZONE_ZOOM: float = 1.6 # крупность камеры на зоне (кнопки «Гора» и «Подземелье»)

var modal_picks_cells: bool = false # открыто окно выбора клетки на карте (обзор разрешён)
var last_board_highlights: Array = [] # подсветка последнего выбора на карте (для тестов)
var choice: Array = [] # варианты выбора на карте; пусто — режим выключен
var hint: PanelContainer
var hint_top: bool = false
var last_modal_options: Array = [] # опции последнего окна (проверка, что в выборе все артефакты)

func _init(p_board: Node2D) -> void:
	board = p_board

# Куда может привести ближайший бросок игрока (с модификатором, Мантией, порталом и псом Чарли)
func passive_highlights(player_idx: int) -> Array:
	var p: PlayerState = board.players[player_idx]
	var rolls: Array = [p.fixed_roll] if p.fixed_roll > 0 else range(1, 7)
	var seen: Dictionary = {}
	var out: Array = []
	for r in rolls:
		var dice: int = maxi(0, r + p.dice_modifier)
		var dest: Dictionary = board._resolve_destination(player_idx, p.step + dice)
		var cell: int = dest["step"]
		if dice == 0 or cell == p.step or seen.has(cell):
			continue
		seen[cell] = true
		out.append({"cell": cell, "pos": p.token.route[cell], "kind": _cell_kind(player_idx, cell, dest["via_portal"]), "label": "", "value": null})
	return out

func _cell_kind(player_idx: int, cell: int, via_portal: bool) -> String:
	var effect: Dictionary = BotAI.cell_effects(board.players[player_idx].side, cell)
	var danger: bool = not GameData.monster_at(cell).is_empty() or effect.has("skip")
	for t in board.traps:
		if t["cell"] == cell and t["owner"] != player_idx:
			danger = true
	if danger:
		return "danger"
	return "reward" if (via_portal and not board.players[player_idx].portal_passed) or effect.has("artifact") or effect.has("mini") else "normal"

func refresh_passive_highlights() -> void:
	board.highlight_layer.clear()
	if board.players.size() < 2 or board.game_over or board.is_auto_test or board.is_busy or board.is_modal_open or board._intro_active \
			or board.turn_phase != board.TurnPhase.PRE_ROLL:
		return
	var p: PlayerState = board.players[board.current_turn]
	if p.is_ai or p.skip_turns > 0:
		return
	board.highlight_layer.set_items(passive_highlights(board.current_turn))

# Клетки перемещения героя target_idx. moves: [{value, delta, label}].
# Если несколько вариантов ведут на одну клетку, клетке достаётся наименьший по модулю.
func move_highlights(target_idx: int, moves: Array, kind: String) -> Array:
	var p: PlayerState = board.players[target_idx]
	var by_cell: Dictionary = {}
	for m in moves:
		var cell: int = board._resolve_destination(target_idx, p.step + int(m["delta"]))["step"]
		if not by_cell.has(cell) or absi(m["value"]) < absi(by_cell[cell]["value"]):
			by_cell[cell] = {"cell": cell, "pos": p.token.route[cell], "kind": kind, "label": m["label"], "value": m["value"]}
	return by_cell.values()

# Выбор клетки для ловушки. Координаты — по маршруту противника: клетки 1–31 лежат на его ветке.
func pick_trap_cell(player_idx: int, title: String, desc: String, from_cell: int, picked: Array[int], banned: Array = []) -> Variant:
	var opp: PlayerState = board.players[1 - player_idx]
	var opts: Array = []
	var marks: Array = []
	for c in range(from_cell, opp.token.route.size() - 1):
		if c in banned:
			continue
		# не более одной ловушки на клетку (общий лимит скелетов и Джокера)
		var taken: bool = c in picked or board._has_trap_at(c, player_idx)
		opts.append({"label": str(c), "value": c, "disabled": taken})
		if not taken:
			marks.append({"cell": c, "pos": opp.token.route[c], "kind": "trap", "label": "", "value": c})
		elif c in picked:
			marks.append({"cell": c, "pos": opp.token.route[c], "kind": "picked", "label": "1", "value": null})
	return await board._decide_board({"kind": "cell"}, title, desc, opts, marks, player_idx)

# Выбор прямо на карте. Контракт тот же, что у _ask_modal: options/value, «__cancel__» — отмена.
# Бот и автотест отвечают без показа подсказки.
func ask(title: String, desc: String, options: Array, highlights: Array, who: int, about: Dictionary = {}) -> Variant:
	last_modal_options = options
	last_board_highlights = highlights
	var grid: bool = highlights.any(func(h): return h["kind"] == "trap")
	if board.is_auto_test:
		await board.get_tree().create_timer(0.15).timeout
		return board.ai_player.bot_answer(about, title, options, who)
	if board._is_ai_player(who):
		var ai_value: Variant = board.ai_player.bot_answer(about, title, options, who)
		await board.ai_player.announce(title, options, ai_value)
		return ai_value
	if board.timer.timed_out and who == board.current_turn:
		return "__cancel__"

	board.player_info.close()
	board.cell_hints.close()
	board._modal_who = who
	board.timer.answer_on_timeout = func() -> Variant: return "__cancel__"
	board.timer.start_reaction_timer()
	board.is_modal_open = true
	board.turn_screen.set_buttons_disabled(true)
	choice = highlights
	board.highlight_layer.set_items(highlights)
	modal_picks_cells = true
	var follow_before: bool = board.cam.turn_follow_on # на время выбора клетки камера не едет за героем
	board.cam.turn_follow_on = false
	board.cam.refresh_view_ui()
	show_hint(title, desc, highlights)
	aim_at_choice(highlights, who)
	var chosen: Variant = await board._modal_selected
	choice = []
	board.highlight_layer.clear()
	hint.queue_free()
	hint = null
	modal_picks_cells = false
	board.is_modal_open = false
	board._modal_who = -1
	board.cam.refresh_view_ui()
	board.cam.turn_follow_on = follow_before and board.cam.turn_zoom_active
	board.cam.rest_soon()

	if chosen is String and chosen == "__list__":
		var list: Array = options.duplicate()
		if not list.any(func(o): return o["value"] is String and o["value"] == "__cancel__"):
			list.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
		chosen = await board.modal.ask(title, desc, list, grid, who, null, "", about)
		last_modal_options = options
	return chosen

# Камера: ловушки — вся зона целиком — та, где соперник; перемещение — так, чтобы были видны герой и все варианты
func aim_at_choice(highlights: Array, who: int) -> void:
	var own: bool = highlights.any(func(h): return h["kind"] == "self")
	var target: PlayerState = board.players[who if own else 1 - who]
	if highlights.any(func(h): return h["kind"] == "trap"):
		var on_track: bool = not highlights.any(func(h): return h["cell"] < GameData.SHARED_START)
		board.cam.view_mode = board.cam.ZONE_DUNGEON if on_track else board.cam.zone_of(target.step)
		board.cam.update_view_buttons()
		var zone: Rect2 = board.cam.zone_rect(board.cam.view_mode)
		var port := Vector2(board.board_viewport.size)
		var whole: float = minf(port.x / zone.size.x, port.y / zone.size.y)
		board.cam.move_to(board.cam.clamped_center(zone.get_center(), board.cam.zone_rect(board.cam.ZONE_ALL), whole), whole, 0.4) # не дальше края карты
		return
	var box := Rect2(target.token.route[target.step], Vector2.ZERO)
	for h in highlights:
		box = box.expand(h["pos"])
	box = box.grow(70.0)
	var vs := Vector2(board.board_viewport.size)
	var zoom: float = clampf(minf(vs.x / box.size.x, vs.y / box.size.y), board.cam.fit_zoom(), board.cam.fit_zoom() * board.cam.HOME_ZOOM)
	var center: Vector2 = board.cam.clamped_center(box.get_center(), board.cam.zone_rect(board.cam.ZONE_ALL), zoom)
	board.cam.view_mode = board.cam.ZONE_FREE
	board.cam.update_view_buttons()
	board.cam.move_to(center, zoom, 0.4)
	# если варианты оказались под панелью внизу, переносим её наверх
	var panel: float = 240.0 if pictured_options().is_empty() else 540.0
	hint_top = highlights.any(func(h): return (h["pos"].y - center.y) * zoom + vs.y / 2.0 > vs.y - panel)
	place_hint.call_deferred()

func show_hint(title: String, desc: String, highlights: Array) -> void:
	hint_top = false
	hint = PanelContainer.new()
	hint.theme = UITheme.base_theme()
	hint.add_theme_stylebox_override("panel", UITheme.window_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	hint.add_child(vb)
	for spec in [[title, 32, UITheme.GOLD_LIGHT], [desc + I18n.t("choice.tap_cell"), 24, UITheme.PARCHMENT]]:
		var lbl := UITheme.make_label(spec[0], spec[1], spec[2])
		lbl.custom_minimum_size.x = 960 # без ширины перенос строк раздувает высоту панели
		vb.add_child(lbl)
	var pictured: Array = pictured_options()
	if not pictured.is_empty(): # грани «Мантии фортуны»: два ряда по три
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 12)
		vb.add_child(grid)
		for o in pictured:
			var face := UITheme.make_button("", "stone", 28, 132.0)
			face.icon = o["icon"]
			face.expand_icon = true
			face.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			face.tooltip_text = o["label"]
			face.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			face.pressed.connect(board.modal.answer.bind(o["value"]))
			grid.add_child(face)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var buttons: Array = [[I18n.t("ui.cancel"), "__cancel__", "stone"], [I18n.t("choice.list"), "__list__", "stone"]]
	if highlights.size() == 1: # предпросмотр с подтверждением
		buttons = [[I18n.t("ui.cancel"), "__cancel__", "stone"], [I18n.t("choice.confirm"), highlights[0]["value"], "gold"]]
	for spec in buttons:
		var btn := UITheme.make_button(spec[0], spec[2], 28, 76.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(board.modal.answer.bind(spec[1]))
		row.add_child(btn)
	board.hud_layer.add_child(hint)
	place_hint.call_deferred()
	hint.resized.connect(place_hint)

# Варианты текущего выбора, у которых есть картинка (тогда их можно нажать прямо в панели)
func pictured_options() -> Array:
	return last_modal_options.filter(func(o): return o.has("icon"))

# Панель-подсказка внизу поля, над нижними кнопками
func place_hint() -> void:
	if hint == null:
		return
	var height: float = hint.get_combined_minimum_size().y
	hint.size = Vector2(1020, height)
	var safe: Vector4 = UITheme.safe_insets(board)
	hint.position = Vector2(30, safe.y + 380.0 if hint_top else board.get_viewport_rect().size.y - safe.w - 210.0 - height)

func try_pick(local_pos: Vector2) -> void:
	var world: Vector2 = board.board_viewport.get_canvas_transform().affine_inverse() * local_pos
	var value: Variant = board_value_at(world)
	if value != null:
		board._modal_selected.emit(value)

# Значение варианта под точкой мира или null — тап мимо подсвеченных клеток
func board_value_at(world: Vector2) -> Variant:
	var best: Variant = null
	var best_d: float = board.cell_hints.CELL_TAP_RADIUS
	for h in choice:
		var d: float = h["pos"].distance_to(world)
		if h["value"] != null and d <= best_d:
			best_d = d
			best = h["value"]
	return best
