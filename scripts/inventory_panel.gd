class_name InventoryPanel
extends Control
# Инвентарь в партии (макет художника «PvP 5», 23.12.2026): панель снизу, карта над ней видна.
# Портрет и подписи, до четырёх плиток на странице (первая — сила героя, дальше артефакты), название, когда играется,
# описание и кнопки. Свой ход — «Применить» / «Выбрать клетку» и ответ сигналом chosen; соперник или чужой ход — просмотр.
# Что можно применить, решает игра: сюда приходит готовый список (HeroPanel.items_of).

signal chosen(value: Variant)
signal closed

const PER_PAGE: int = 4
const MAX_WIDTH: float = 1080.0
const TILE_GAP: float = 18.0
const DESC_HEIGHT: float = 156.0
const NAVY := Color("#061730")
const TILE := Color("#0A2142")
const TILE_ON := Color("#1B4272")
const CYAN := Color("#6DE7FF")
const SWIPE: float = 90.0

var items: Array = [] # {value, icon, round, title, timing, desc, note (почему нельзя), hint, action (подпись кнопки), badge}
var idx: int = 0
var view_only: bool = false
var act_button: Button
var back_button: Button
var tiles: Array[Button] = []
var window: PanelContainer
var _title: Label
var _name: Label
var _info: Label
var _tile_row: HBoxContainer
var _counter: Label
var _arrows: Array[Button] = []
var _item_name: Label
var _timing: Label
var _desc: Label
var _note: Label
var _timer: SelectTimer
var _press_x: float = -1.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)

# head: title, name, info (строка состояния), portrait, color
func open(head: Dictionary, list: Array, only_view: bool, start: int = 0) -> void:
	close()
	items = list
	view_only = only_view
	_build(head)
	visible = true
	show_item(clampi(start, 0, maxi(items.size() - 1, 0)))

func close() -> void:
	visible = false
	tiles.clear()
	_arrows.clear()
	_timer = null
	act_button = null
	for child in get_children():
		remove_child(child)
		child.queue_free()

func set_timer(text: String, fraction: float, alarm: bool) -> void:
	if _timer == null:
		return
	if text.is_empty():
		_timer.hide_time()
	else:
		_timer.show_time(text, fraction, alarm)

func current() -> Dictionary:
	return items[idx] if idx < items.size() else {}

func step(direction: int) -> void:
	if not items.is_empty():
		show_item(wrapi(idx + direction, 0, items.size()))

func apply() -> void:
	var it: Dictionary = current()
	if not view_only and not it.is_empty() and str(it["note"]).is_empty():
		chosen.emit(it["value"])

func show_item(n: int) -> void:
	idx = n
	_build_tiles()
	var it: Dictionary = current()
	_counter.text = I18n.t("draft.counter") % [idx + 1, items.size()] if not it.is_empty() else ""
	for arrow in _arrows:
		arrow.visible = items.size() > 1
	_item_name.text = it.get("title", I18n.t("hero.no_artifacts"))
	_timing.text = it.get("timing", "")
	_desc.text = it.get("desc", "")
	_fit_desc()
	var note: String = str(it.get("note", ""))
	_note.text = "" if view_only else (note if not note.is_empty() else str(it.get("hint", "")))
	_note.visible = not view_only
	_note.add_theme_color_override("font_color", Color("#FF9A7A") if not note.is_empty() else Color("#BFD6EE"))
	if act_button != null:
		act_button.disabled = it.is_empty() or not note.is_empty()
		act_button.text = I18n.t("inv.blocked") if act_button.disabled else str(it.get("action", I18n.t("inv.apply")))
		act_button.modulate = Color(0.62, 0.66, 0.74) if act_button.disabled else Color.WHITE

# Самый крупный шрифт, при котором описание помещается в отведённую высоту
func _fit_desc() -> void:
	var width: float = minf(size.x if size.x >= 300.0 else MAX_WIDTH, MAX_WIDTH) - 100.0
	var px: int = 36
	while px > 24 and UITheme.font().get_multiline_string_size(_desc.text, HORIZONTAL_ALIGNMENT_CENTER, width, px).y > DESC_HEIGHT:
		px -= 1
	_desc.add_theme_font_size_override("font_size", px)

func _build(head: Dictionary) -> void:
	var safe := UITheme.SafeMargin.new(Vector4(8, 24, 8, 12))
	add_child(safe)
	var dock := Dock.new()
	safe.add_child(dock)
	window = PanelContainer.new()
	window.name = "Window"
	window.mouse_filter = Control.MOUSE_FILTER_STOP
	window.add_theme_stylebox_override("panel", panel_style(28))
	dock.add_child(window)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	window.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	col.add_child(top)
	top.add_child(UITheme.make_art(head["portrait"], 148.0, true, UITheme.SLATE_DARK))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 0)
	top.add_child(names)
	_title = HeroSelect.make_text(head["title"], 48, UITheme.CREAM, true)
	names.add_child(_title)
	_name = HeroSelect.make_text(head["name"], 34, head.get("color", CYAN), true)
	names.add_child(_name)
	_info = HeroSelect.make_text(head["info"], 27, Color("#BFD6EE"), false)
	names.add_child(_info)
	var cross := HeroSelect.make_round_button("×", 104.0, 52)
	cross.add_theme_font_size_override("font_size", 60)
	cross.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cross.pressed.connect(func(): closed.emit())
	top.add_child(cross)
	_timer = SelectTimer.new()
	col.add_child(_timer)
	col.add_child(_line())

	_tile_row = HBoxContainer.new()
	_tile_row.add_theme_constant_override("separation", int(TILE_GAP))
	_tile_row.gui_input.connect(_on_swipe)
	col.add_child(_tile_row)

	var pager := HBoxContainer.new()
	col.add_child(pager)
	for side in [-1, 1]:
		if side == 1:
			_counter = HeroSelect.make_text("", 32, UITheme.CREAM, true)
			_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pager.add_child(_counter)
		var arrow := HeroSelect.make_round_button("‹" if side < 0 else "›", 92.0, 46)
		arrow.add_theme_font_size_override("font_size", 54)
		arrow.pressed.connect(step.bind(side))
		pager.add_child(arrow)
		_arrows.append(arrow)

	_item_name = HeroSelect.make_text("", 46, UITheme.GOLD_LIGHT, true)
	col.add_child(_item_name)
	_timing = HeroSelect.make_text("", 32, CYAN, true)
	col.add_child(_timing)
	_desc = HeroSelect.make_text("", 36, UITheme.CREAM, false)
	_desc.custom_minimum_size = Vector2(0, DESC_HEIGHT) # окно не прыгает при листании
	_desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	col.add_child(_desc)
	_note = HeroSelect.make_text("", 27, UITheme.CREAM, false)
	_note.custom_minimum_size = Vector2(0, 72)
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	col.add_child(_note)
	if not view_only:
		act_button = UITheme.make_plate_button("", true, 44, 116.0)
		act_button.pressed.connect(apply)
		col.add_child(act_button)
	back_button = UITheme.make_plate_button(I18n.t("inv.back"), false, 36, 104.0)
	back_button.pressed.connect(func(): closed.emit())
	col.add_child(back_button)

# Тёмная панель с золотой рамкой: у окна выбора артефакта на клетке такая же
static func panel_style(margin: float) -> StyleBoxFlat:
	var sb := UITheme.box(Color(NAVY, 0.97), UITheme.GOLD_LIGHT, 5, 26, Vector4(margin, 22, margin, 20))
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 18
	return sb

func _line() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(UITheme.GOLD, 0.7)
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line

func _build_tiles() -> void:
	for child in _tile_row.get_children():
		_tile_row.remove_child(child)
		child.queue_free()
	tiles.clear()
	var first: int = idx / PER_PAGE * PER_PAGE
	for j in PER_PAGE: # пустые места держат размер плиток, когда предметов меньше четырёх
		var box := AspectRatioContainer.new()
		box.ratio = 1.0
		box.stretch_mode = AspectRatioContainer.STRETCH_WIDTH_CONTROLS_HEIGHT
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.custom_minimum_size = Vector2(0, _tile_side())
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tile_row.add_child(box)
		if first + j < items.size():
			var b: Button = _tile(items[first + j], first + j == idx)
			b.pressed.connect(show_item.bind(first + j))
			box.add_child(b)
			tiles.append(b)

func _tile_side() -> float:
	var inner: float = minf(size.x if size.x >= 300.0 else MAX_WIDTH, MAX_WIDTH) - 16.0 - 66.0
	return (inner - TILE_GAP * (PER_PAGE - 1)) / PER_PAGE

func _tile(it: Dictionary, active: bool) -> Button:
	var b := Button.new()
	b.name = "Tile_" + str(it["value"])
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = it["title"]
	b.mouse_filter = Control.MOUSE_FILTER_PASS # свайп по плиткам листает
	var sb := UITheme.box(TILE_ON if active else TILE, UITheme.GOLD_LIGHT if active else Color("#5E7FA6"), 6 if active else 3, 20)
	if active:
		sb.shadow_color = Color("#FF9A1F", 0.6)
		sb.shadow_size = 12
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	var art := TextureRect.new()
	if it.get("round", false):
		art.material = UITheme.art_material(0.5)
	art.texture = it["icon"]
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not str(it["note"]).is_empty() and not view_only:
		art.modulate = Color(0.55, 0.58, 0.66) # сейчас сыграть нельзя
	b.add_child(art)
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top"]:
		art.set("offset_" + side, 20.0)
	for side in ["right", "bottom"]:
		art.set("offset_" + side, -20.0)
	if not str(it.get("badge", "")).is_empty():
		var badge := UITheme.make_chip(it["badge"], Color("#8A5A12"), 26)
		b.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
		badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _on_swipe(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press_x = event.position.x
	elif _press_x >= 0.0:
		var dx: float = event.position.x - _press_x
		_press_x = -1.0
		if absf(dx) >= SWIPE:
			step(-1 if dx > 0.0 else 1)

# Нажатие на затемнённую карту над панелью закрывает окно
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		closed.emit()

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_LEFT:
			step(-1)
		KEY_RIGHT:
			step(1)
		KEY_ENTER, KEY_KP_ENTER:
			apply()
		_:
			return
	get_viewport().set_input_as_handled()

# Прижимает единственное окно к низу, на широком экране держит его посередине
class Dock extends Container:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:
			for c in get_children():
				var h: float = minf(c.get_combined_minimum_size().y, size.y)
				var w: float = minf(size.x, MAX_WIDTH)
				fit_child_in_rect(c, Rect2((size.x - w) * 0.5, size.y - h, w, h))
