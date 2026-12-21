class_name HeroSelect
extends Control
# Экран выбора героя (драфт, только для людей): герой в полный рост на пьедестале, стрелки и свайп,
# ряд портретов и кнопка «Выбрать». Тексты берутся из игры. Окно живёт внутри modal_overlay и отвечает
# тем же значением, что и обычный вариант выбора (id героя или "__random_all__").

signal chosen(value: Variant)
signal back_pressed

const ART_DIR: String = "res://assets/art/ui/hero_select/" # stage.png и hero_<id>.png, все 1080×1920
const DESIGN := Vector2(1080, 1920)
const BOTTOM_COLOR := Color("#020F21")
const TOP_COLOR := Color("#02102B") # верхний край stage.png: им закрашено небо над картинкой на высоких экранах
const PORTRAIT_SIDE: float = 150.0
const SWIPE: float = 90.0

var hero_id: String = ""
var choose_button: Button
var random_button: Button
var portraits: Dictionary = {} # id -> Button
var _free: Array = []
var _backdrop: Node2D
var _hero: Sprite2D
var _sky: ColorRect
var _content: UITheme.SafeMargin
var _name: Label
var _ability: Label
var _desc: Label
var _press_x: float = -1.0
var _timer: SelectTimer # остаток времени на выбор (онлайн-драфт), его задаёт игра

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	var fill := ColorRect.new()
	fill.color = BOTTOM_COLOR
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fill)
	_sky = ColorRect.new()
	_sky.color = TOP_COLOR
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sky)
	_backdrop = Node2D.new()
	add_child(_backdrop)
	for i in 2:
		var spr := Sprite2D.new()
		spr.centered = false
		_backdrop.add_child(spr)
	(_backdrop.get_child(0) as Sprite2D).texture = load(ART_DIR + "stage.png")
	_hero = _backdrop.get_child(1)
	resized.connect(_fit)

func _fit() -> void:
	var k: float = minf(size.x / DESIGN.x, size.y / DESIGN.y)
	_backdrop.scale = Vector2.ONE * k
	# на экранах выше 16:9 пьедестал опускается вслед за текстом, а не остаётся под самым верхом
	var drop: float = minf(maxf(size.y - DESIGN.y * k, 0.0) * 0.6, 260.0)
	_backdrop.position = Vector2((size.x - DESIGN.x * k) * 0.5, drop)
	_sky.size = Vector2(size.x, drop)

# free — ещё не занятые герои (по порядку), allow_random — предложить «случайный набор»
func open(player_line: String, free: Array, allow_random: bool) -> void:
	_free = free.duplicate()
	_build(player_line, allow_random)
	visible = true
	_fit()
	show_hero(hero_id if _free.has(hero_id) else str(_free[0]))

# Убирает содержимое вместе с экраном: спрятанные подписи не должны переживать смену языка и держать картинки в памяти
func close() -> void:
	visible = false
	_hero.texture = null
	portraits.clear()
	_timer = null
	if _content != null:
		remove_child(_content)
		_content.queue_free()
		_content = null

# Остаток времени на выбор (пустая подпись — скрыть)
func set_timer(text: String, fraction: float, alarm: bool) -> void:
	if _timer == null:
		return
	if text.is_empty():
		_timer.hide_time()
	else:
		_timer.show_time(text, fraction, alarm)

func show_hero(hid: String) -> void:
	if not _free.has(hid):
		return
	hero_id = hid
	var path: String = ART_DIR + "hero_%s.png" % hid
	_hero.texture = load(path) if ResourceLoader.exists(path) else null
	_name.text = GameData.hero_name(hid).get_slice(" (", 0) # без приписки «(пёс)», «(маг)»
	_ability.text = "«%s»" % GameData.hero_ability(hid)
	_desc.text = GameData.hero_desc(hid)
	choose_button.text = I18n.t("hero.%s.pick" % hid)
	for id in portraits:
		(portraits[id].get_node("Ring") as Panel).visible = id == hid

# Соседний свободный герой по кругу
func step(direction: int) -> void:
	var i: int = _free.find(hero_id)
	show_hero(str(_free[wrapi(i + direction, 0, _free.size())]))

func _build(player_line: String, allow_random: bool) -> void:
	if _content != null:
		remove_child(_content)
		_content.queue_free()
	_content = UITheme.SafeMargin.new(Vector4(30, 24, 30, 20))
	add_child(_content)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	_content.add_child(col)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	var back := make_round_button("‹", 96.0, 20)
	back.pressed.connect(func(): back_pressed.emit())
	top.add_child(back)
	var title := make_text(I18n.t("draft.screen_title"), 56, UITheme.GOLD_LIGHT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var balance := Control.new()
	balance.custom_minimum_size = Vector2(96, 0)
	top.add_child(balance)
	col.add_child(make_text(player_line, 34, Color("#A9E8FF"), true))
	_timer = SelectTimer.new()
	col.add_child(_timer)

	# свободное место над пьедесталом: стрелки по краям, свайп по всей области
	var stage_area := Control.new()
	stage_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_area.mouse_filter = Control.MOUSE_FILTER_STOP
	stage_area.gui_input.connect(_on_area_input)
	col.add_child(stage_area)
	for side in [-1, 1]:
		var arrow := make_round_button("‹" if side < 0 else "›", 104.0, 52)
		arrow.name = "ArrowLeft" if side < 0 else "ArrowRight"
		arrow.pressed.connect(step.bind(side))
		stage_area.add_child(arrow)
		var ax: float = 0.0 if side < 0 else 1.0
		arrow.anchor_left = ax
		arrow.anchor_right = ax
		arrow.anchor_top = 0.5
		arrow.anchor_bottom = 0.5
		arrow.offset_left = 0.0 if side < 0 else -104.0
		arrow.offset_right = arrow.offset_left + 104.0
		arrow.offset_top = -52.0
		arrow.offset_bottom = 52.0

	_name = make_text("", 46, UITheme.GOLD_LIGHT, true)
	col.add_child(_name)
	_ability = make_text("", 36, Color("#6DE7FF"), true)
	col.add_child(_ability)
	_desc = make_text("", 31, UITheme.CREAM, false)
	_desc.custom_minimum_size = Vector2(0, 132) # три строки: ряд портретов не прыгает при листании
	col.add_child(_desc)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	col.add_child(row)
	portraits.clear()
	for hid in GameData.HEROES.keys():
		var p := _portrait(hid)
		p.disabled = not _free.has(hid)
		if p.disabled:
			p.modulate = Color(0.42, 0.42, 0.48)
		p.pressed.connect(show_hero.bind(hid))
		row.add_child(p)
		portraits[hid] = p
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	col.add_child(gap)

	choose_button = UITheme.make_plate_button("", true, 44, 124.0)
	choose_button.pressed.connect(func(): chosen.emit(hero_id))
	col.add_child(choose_button)
	random_button = null
	if allow_random:
		random_button = UITheme.make_plate_button(I18n.t("draft.random"), false, 28, 84.0)
		random_button.pressed.connect(func(): chosen.emit("__random_all__"))
		col.add_child(random_button)
	else:
		var keep := Control.new()
		keep.custom_minimum_size = Vector2(0, 84)
		col.add_child(keep)

func _on_area_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press_x = event.position.x
	elif _press_x >= 0.0:
		var dx: float = event.position.x - _press_x
		_press_x = -1.0
		if absf(dx) >= SWIPE:
			step(-1 if dx > 0.0 else 1)

static func make_text(value: String, size_px: int, color: Color, bold: bool) -> Label:
	var l := Label.new()
	l.text = value
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", UITheme.bold_font() if bold else UITheme.font())
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", UITheme.OUTLINE)
	l.add_theme_constant_override("outline_size", 8)
	return l

static func make_round_button(glyph: String, side: float, radius: int) -> Button:
	var b := Button.new()
	b.text = glyph
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(side, side)
	b.add_theme_font_override("font", UITheme.bold_font())
	b.add_theme_font_size_override("font_size", 70)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, UITheme.GOLD_LIGHT)
	for state in [["normal", 0.82], ["hover", 0.9], ["pressed", 1.0]]:
		var sb := UITheme.box(Color(BOTTOM_COLOR, state[1]), UITheme.GOLD_DARK, 4, radius)
		sb.set_content_margin_all(0)
		sb.content_margin_bottom = 12 # глиф «‹» сидит ниже середины строки
		b.add_theme_stylebox_override(state[0], sb)
	return b

func _portrait(hid: String) -> Button:
	var b := Button.new()
	b.name = "Portrait_" + hid
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(PORTRAIT_SIDE, PORTRAIT_SIDE)
	b.tooltip_text = GameData.hero_short(hid)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var art := UITheme.make_art(ArtAssets.hero_portrait(hid), PORTRAIT_SIDE, true, UITheme.SLATE_DARK)
	b.add_child(art)
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	var ring := Panel.new()
	ring.name = "Ring"
	ring.visible = false
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UITheme.box(Color.TRANSPARENT, Color("#FFF1A7"), 7, int(PORTRAIT_SIDE * 0.5) + 6)
	sb.draw_center = false
	sb.shadow_color = Color("#FFB630", 0.7)
	sb.shadow_size = 12
	ring.add_theme_stylebox_override("panel", sb)
	b.add_child(ring)
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.offset_left = -6
	ring.offset_top = -6
	ring.offset_right = 6
	ring.offset_bottom = 6
	return b
