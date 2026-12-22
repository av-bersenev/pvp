class_name EventFeed
extends RefCounted
# Лента событий: последняя строка в плашке над нижней панелью и список прошлых по тапу.

var board: Node2D # game_board.gd

const RECENT_KEEP: int = 20 # записей ленты в памяти
const RECENT_SHOWN: int = 5

var _unread_event: String = ""
var recent_events: Array[Dictionary] = [] # лента событий: {turn: int, text: String}
var panel: PanelContainer
var rows: VBoxContainer
var _indicator: Label
var _tween: Tween
var is_open: bool = false

func _init(p_board: Node2D) -> void:
	board = p_board

# Текст последнего события, ещё не «отдежуренного» паузой (чтобы пауза после события учитывала его длину)
func take_text() -> String:
	var t: String = _unread_event
	_unread_event = ""
	return t

# Значимое событие партии: показать в плашке и добавить в ленту (event_log — отдельный, для баланса)
func push(text: String) -> void:
	board.status_label.text = text
	_unread_event = text
	recent_events.append({"turn": board._turn_number(), "text": text})
	while recent_events.size() > RECENT_KEEP:
		recent_events.pop_front()
	refresh()

func build() -> void:
	_indicator = UITheme.make_label("", 24, UITheme.GOLD_LIGHT, false)
	_indicator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	board.status_label.add_child(_indicator)
	_indicator.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_indicator.offset_left = -90
	_indicator.offset_right = -16

	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.043, 0.145, 0.278, 0.9), Color("#E6B34A"), 2, 10, Vector4(16, 10, 16, 10)))
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	board.hud.get_board_overlay().add_child(panel)
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 10
	panel.offset_right = -10
	panel.offset_top = -92
	panel.offset_bottom = -92
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	rows = VBoxContainer.new()
	panel.add_child(rows)
	refresh()

func refresh() -> void:
	if rows == null:
		return
	var shown: Array = recent_events.slice(maxi(0, recent_events.size() - RECENT_SHOWN))
	_indicator.text = "▼" if is_open else "▲ %d" % shown.size()
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	if shown.is_empty():
		rows.add_child(UITheme.make_label(I18n.t("feed.empty"), 23, UITheme.PARCHMENT))
	for i in shown.size():
		var row := UITheme.make_label(I18n.t("feed.row") % [shown[i]["turn"], shown[i]["text"]], 23, UITheme.PARCHMENT)
		row.modulate.a = 1.0 - 0.13 * (shown.size() - 1 - i) # старые строки бледнее
		rows.add_child(row)

func on_status_input(event: InputEvent) -> void:
	if board._waiting_readable:
		return # во время паузы тап пропускает её, а не открывает ленту
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		toggle()

func toggle() -> void:
	is_open = not is_open
	refresh()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if board._fast_mode():
		panel.visible = is_open
		panel.modulate.a = 1.0
		return
	if is_open:
		panel.modulate.a = 0.0
		panel.visible = true
		_tween = board.create_tween()
		_tween.tween_property(panel, "modulate:a", 1.0, 0.2)
	else:
		_tween = board.create_tween()
		_tween.tween_property(panel, "modulate:a", 0.0, 0.2)
		_tween.tween_callback(panel.hide)
