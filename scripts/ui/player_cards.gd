class_name PlayerCards
extends RefCounted
# Карточки игроков поверх карты: имя, зона и клетка, сила, модификатор кубика, пропуски, накопитель.

var board: Node2D # game_board.gd

var chip_boxes: Array[HFlowContainer] = []
var note_boxes: Array[HBoxContainer] = [] # справа от имени: метка ИИ и накопитель
var _sig: Array[String] = ["", ""]
var _active: Array[int] = [-1, -1]
var names: Array[Label] = []
var panels: Array[PanelContainer] = []
var row_box: HBoxContainer

func _init(p_board: Node2D) -> void:
	board = p_board

# Карточки игроков вверху поля
func build() -> void:
	var cards_row := HBoxContainer.new()
	cards_row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	cards_row.offset_left = 8
	cards_row.offset_top = 6
	cards_row.offset_right = -8
	cards_row.add_theme_constant_override("separation", 10)
	cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.hud.get_board_overlay().add_child(cards_row)
	row_box = cards_row
	for i in 2:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(0, 84)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.gui_input.connect(_on_input.bind(i))
		panel.add_theme_stylebox_override("panel", _style(i, false))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		panel.add_child(vb)
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 26)
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(lbl)
		var notes := HBoxContainer.new()
		notes.add_theme_constant_override("separation", 6)
		notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(notes)
		vb.add_child(head)
		note_boxes.append(notes)
		var chips := HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", 6)
		chips.add_theme_constant_override("v_separation", 4)
		vb.add_child(chips)
		cards_row.add_child(panel)
		panels.append(panel)
		names.append(lbl)
		chip_boxes.append(chips)

# Карточка игрока вверху: цветная полоса слева, золотая рамка у активного
func _style(i: int, active: bool) -> StyleBoxFlat:
	var col: Color = UITheme.P1_COLOR if i == 0 else UITheme.P2_COLOR
	if board.players.size() == 2:
		col = board._token_color(board.players[i])
	var st := UITheme.box(Color(UITheme.SLATE, 0.95), UITheme.GOLD if active else col.darkened(0.2), 3 if active else 2, 12, Vector4(18, 6, 12, 6))
	st.border_width_left = 12
	if active:
		st.shadow_color = Color(UITheme.GOLD, 0.45)
		st.shadow_size = 10
	return st

# Новая или восстановленная партия: перерисовать всё
func forget() -> void:
	_sig = ["", ""]
	_active = [-1, -1]

# Обновляет карточки, только если что-то изменилось
func update() -> void:
	for i in 2:
		var p: PlayerState = board.players[i]
		var txt: String = p.display_name()
		if names[i].text != txt:
			names[i].text = txt
		names[i].add_theme_color_override("font_color", board._token_color(p).lerp(Color.WHITE, 0.35))
		var active: bool = i == board.current_turn and not board.game_over
		var sig: String = "%d|%d|%d|%d|%d|%d|%d|%s|%s" % [p.step, p.hero_uses, p.dice_modifier, p.skip_turns, 1 if p.shield_active else 0, 1 if p.is_ai else 0, 1 if p.voodoo else 0, p.hero_id, p.base_name] + "%d/%d" % [board.state.fate["good"][i], board.state.fate["bad"][i]] + board.ai_difficulty + I18n.locale()
		if sig != _sig[i]:
			_sig[i] = sig
			rebuild_chips(i, p)
		var st_key: int = (1 if active else 0) + (2 if p.base_name.begins_with("Синий") else 0)
		if _active[i] != st_key:
			_active[i] = st_key
			panels[i].add_theme_stylebox_override("panel", _style(i, active))
		panels[i].modulate = Color.WHITE if active else Color(0.78, 0.78, 0.82)

# Где летает кубик: поле между плашками; карточка с кучей меток или событие в две строки его сужают
func dice_field() -> Rect2:
	var field: Rect2 = board.hud.free_field()
	if row_box != null and row_box.visible:
		var extra: float = row_box.get_rect().end.y - field.position.y
		if extra > 0.0:
			field.position.y += extra
			field.size.y -= extra
	if board.status_label.is_visible_in_tree():
		field.size.y = minf(field.size.y, board.status_label.get_rect().position.y - field.position.y)
	return field

func ai_label() -> String:
	return I18n.t("chip.ai_novice") if board.ai_difficulty == "novice" else I18n.t("chip.ai_experienced")

# Плашки статуса: зона и клетка, заряды силы, модификатор кубика, пропуски хода, щит
func rebuild_chips(i: int, p: PlayerState) -> void:
	var box: HFlowContainer = chip_boxes[i]
	var notes: HBoxContainer = note_boxes[i] # метка ИИ и накопитель стоят у имени, чтобы метки не уходили на вторую строку
	for row in [box, notes]:
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()
	if p.is_ai:
		notes.add_child(UITheme.make_chip(ai_label(), UITheme.TAGS["passive"][1], 20))
	box.add_child(UITheme.make_chip(I18n.t("chip.zone") % [board.cam.zone_title(p.step), p.step], UITheme.SLATE_LIGHT, 20, UITheme.PARCHMENT))
	if not p.hero_id.is_empty():
		box.add_child(UITheme.make_chip(I18n.t("chip.power") % p.hero_uses, UITheme.GOLD_DARK if p.hero_uses > 0 else Color("#4A4636"), 20))
	if p.dice_modifier != 0:
		box.add_child(UITheme.make_chip(I18n.t("chip.die") % p.dice_modifier, Color("#3F7D4E") if p.dice_modifier > 0 else Color("#8A3B3B"), 20))
	if p.skip_turns > 0:
		box.add_child(UITheme.make_chip(I18n.t("chip.skip") % p.skip_turns, Color("#8A3B3B"), 20))
	if p.shield_active:
		box.add_child(UITheme.make_chip(I18n.t("chip.shield"), Color("#3C6EA5"), 20))
	if p.voodoo:
		box.add_child(UITheme.make_chip(I18n.t("chip.voodoo"), Color("#7A3E8E"), 20))
	var good: int = board.state.fate["good"][i]
	var bad: int = board.state.fate["bad"][i]
	if good + bad > 0: # накопитель партии: хорошее и плохое
		notes.add_child(UITheme.make_chip("▲ %d  ▼ %d" % [good, bad], UITheme.NAVY_LIGHT, 20, UITheme.GOLD_LIGHT))

func _on_input(event: InputEvent, player_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		board.player_info.show(player_idx)
