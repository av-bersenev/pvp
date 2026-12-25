class_name RollStop
extends RefCounted
# Остановка после своего броска (DiceRules.stop): главная кнопка становится «ИДТИ НА N», над лентой событий — артефакты,
# которые можно сыграть на это число, на карте подсвечены клетки, куда каждый вариант приведёт. Для правил это обычный
# вопрос партии: ответ — DiceRules.GO, id артефакта или «id:вариант» («Перо гарпии»), он попадает в запись и по сети.
# Так же выглядит вопрос перед пропуском хода («Сломанный щит», TurnRules): кнопка «ПРОПУСТИТЬ», на плашке — щит.
# Последний вариант в списке — всегда отказ от артефактов, он на главной кнопке.

var board: Node2D # game_board.gd
var is_open: bool = false
var plate: PanelContainer
var _steps: int = 0
var _refusal: String = DiceRules.GO # ответ главной кнопки

func _init(p_board: Node2D) -> void:
	board = p_board

func ask(title: String, desc: String, options: Array, who: int, about: Dictionary) -> Variant:
	board.picker.last_modal_options = options
	if board.is_auto_test:
		await board.get_tree().create_timer(0.15).timeout
		return board.ai_player.bot_answer(about, title, options, who)
	if board._is_ai_player(who):
		var ai_value: Variant = board.ai_player.bot_answer(about, title, options, who)
		if not (ai_value is String and ai_value == str(options.back()["value"])):
			await board.ai_player.pause()
		return ai_value
	if board.timer.timed_out and who == board.current_turn: # время хода вышло: артефакты не тратятся
		return options.back()["value"]

	board.player_info.close()
	board.cell_hints.close()
	board._modal_who = who
	_refusal = str(options.back()["value"])
	board.timer.answer_on_timeout = func() -> Variant: return _refusal
	board.timer.start_reaction_timer()
	board.is_modal_open = true
	is_open = true
	_steps = int(options.back().get("cells", 0))
	_show(title, desc, options, who)
	_mark_cells(options, who)
	refresh_button()
	var chosen: Variant = await board._modal_selected
	is_open = false
	plate.queue_free()
	plate = null
	board.is_modal_open = false
	board._modal_who = -1
	board.turn_screen.set_buttons_disabled(true)
	board.turn_screen.refresh_texts()
	if _refusal != DiceRules.GO and chosen is String and chosen != _refusal: # пропуск отменяют: сейчас будет бросок
		board.hud.set_roll_text(I18n.t("hud.roll"))
	return chosen

func go() -> void:
	board._modal_selected.emit(_refusal)

# Главная кнопка на время остановки. Зовёт и смена языка
func refresh_button() -> void:
	board.hud.set_roll_mode(true)
	board.hud.set_roll_text(I18n.t("roll.go") % _steps if _refusal == DiceRules.GO else I18n.t("skip.pass"))
	board.roll_button.disabled = false

# Нажали «Инвентарь»: играть сейчас можно только то, что на плашке
func nudge() -> void:
	if plate == null:
		return
	plate.pivot_offset = plate.size / 2.0
	var tw := board.create_tween()
	tw.tween_property(plate, "scale", Vector2.ONE * 1.04, 0.09)
	tw.tween_property(plate, "scale", Vector2.ONE, 0.12)

func _mark_cells(options: Array, who: int) -> void:
	var p: PlayerState = board.players[who]
	var items: Array = []
	for o in options:
		var steps: int = int(o.get("cells", 0))
		if steps <= 0: # новое число заранее не известно; на месте отмечать нечего
			continue
		var cell: int = board._resolve_destination(who, p.step + steps)["step"]
		if not items.any(func(m): return m["cell"] == cell):
			items.append({"cell": cell, "pos": p.token.route[cell], "kind": "self" if o["value"] == DiceRules.GO else "normal", "label": "%d" % steps, "value": null})
	board.highlight_layer.set_items(items)

func _show(title: String, desc: String, options: Array, who: int) -> void:
	plate = PanelContainer.new()
	plate.name = "RollStop"
	plate.theme = UITheme.base_theme()
	plate.add_theme_stylebox_override("panel", UITheme.window_style())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	plate.add_child(vb)
	for spec in [[title, 34, UITheme.GOLD_LIGHT], [desc, 26, UITheme.PARCHMENT]]:
		var lbl := UITheme.make_label(spec[0], spec[1], spec[2])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.custom_minimum_size.x = 940
		vb.add_child(lbl)
	var cards: int = options.size() - 1
	var grid := GridContainer.new()
	grid.columns = cards if cards <= 4 else 3 # больше четырёх в ряд не читаются
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	vb.add_child(grid)
	for o in options:
		if o["value"] != _refusal:
			grid.add_child(_card(str(o["value"]), str(o["label"]), who, cards > 2))
	board.hud_layer.add_child(plate)
	_place.call_deferred()
	plate.resized.connect(_place)

# Кнопка артефакта: картинка, что он сделает с числом, название. Три карточки в ряд узкие: в них картинка сверху
func _card(value: String, label: String, who: int, narrow: bool) -> Button:
	var aid: String = DiceRules.artifact_of(value)
	var btn := UITheme.make_button("", "stone", 28, 224.0 if narrow else 132.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.set_meta("artifact", aid)
	btn.pressed.connect(board.modal.answer.bind(value))
	var box: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	box.add_theme_constant_override("separation", 4 if narrow else 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	var icon := TextureRect.new()
	icon.texture = ArtAssets.artifact_icon(aid)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * (92.0 if narrow else 104.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(texts)
	for spec in [[label, 30, UITheme.GOLD_LIGHT], [ArtifactRules.title(board.state, who, aid), 20 if narrow else 22, UITheme.PARCHMENT]]:
		var lbl := UITheme.make_label(spec[0], spec[1], spec[2])
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if narrow:
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		texts.add_child(lbl)
	return btn

# Внизу поля, над лентой событий и кнопками
func _place() -> void:
	if plate == null:
		return
	var screen: Vector2 = board.get_viewport_rect().size
	var safe: Vector4 = UITheme.safe_insets(board)
	var width: float = minf(1020.0, screen.x - 40.0)
	var height: float = plate.get_combined_minimum_size().y
	plate.size = Vector2(width, height)
	plate.position = Vector2((screen.x - width) / 2.0, screen.y - safe.w - GameHUD.BOTTOM_H - GameHUD.FEED_H - 20.0 - height)
