class_name ArtifactSelect
extends Control
# Экран выбора артефакта (только для людей): стартового в драфте и награды на клетке. Предмет крупно на пьедестале, стрелки и свайп,
# ряд из 6 миниатюр, название, когда играется, описание и кнопки «Выбрать артефакт» / «Рекомендуемый для новичка».
# Тексты берутся из игры (русский и английский). Окно живёт внутри modal_overlay и отвечает тем же значением,
# что и обычная карточка выбора (id артефакта). Макет придумал друг (assets/incoming/21.12.2026/PvP/ArtifactSelect),
# здесь он собран под тему игры; сцена с пьедесталом — та же, что у выбора героя.
# Награда на клетке (on_map, макет «PvP 4» от 23.12.2026) показывается поверх затемнённой карты: пьедестал нарисован кодом,
# тексты в тёмной панели, «Вернуться на карту» прячет окно на время — от награды отказаться нельзя.

signal chosen(value: Variant)
signal back_pressed

const STAGE_PATH: String = "res://assets/art/ui/hero_select/stage.png"
const DESIGN := Vector2(1080, 1920)
const BOTTOM_COLOR := Color("#020F21")
const TOP_COLOR := Color("#02102B") # верхний край сцены: им закрашено небо над картинкой на высоких экранах
const ITEM_CENTER := Vector2(530, 735) # центр предмета в координатах сцены; пьедестал (его верхний эллипс) около (525, 1040)
const ITEM_EXTENT: float = 560.0 # большая сторона предмета
const PEDESTAL := Vector2(530, 1040) # середина верхнего круга пьедестала на карте
const FLOAT_AMPLITUDE: float = 10.0 # парение предмета
const SHADOW_RECT := Rect2(290, 1000, 480, 78) # тень предмета на пьедестале
const THUMB: float = 150.0
const THUMBS_SHOWN: int = 6
const SWIPE: float = 90.0
const DESC_HEIGHT: float = 132.0
# Порядок в ряду: сначала атакующие и ходовые, потом защитные и ответные (как задумал друг); неизвестные id идут в конце
const ORDER: Array[String] = ["diamond_arrow", "sword_of_honor", "lords_mark", "poison_arrow", "hero_shield", "portal_scroll",
	"pathfinder_boots", "sorcery_curse", "dream_scepter", "spellbook", "fortune_mantle", "chief_talisman", "void_lasso",
	"black_king_rod", "silence_sphere", "joker_trap", "double_dragon", "crown_of_power", "voodoo_doll", "clan_harpoon",
	"slingshot", "spell_page", "rusty_dagger", "harpy_feather", "broken_shield"]

var ids: Array = []
var idx: int = 0
var recommended: String = ""
var on_map: bool = false # выбор награды на клетке: за окном видна карта
var _fill: ColorRect
var _stage: Sprite2D
var _pedestal: Pedestal
var choose_button: Button
var recommend_button: Button
var thumbs: Dictionary = {} # id -> Button (только видимые в ряду)
var _backdrop: Node2D
var _item: Sprite2D
var _glow: Sprite2D
var _sky: ColorRect
var _content: UITheme.SafeMargin
var _name: Label
var _timing: Label
var _desc: Label
var _counter: Label
var _thumb_row: HBoxContainer
var _timer: SelectTimer
var _press_x: float = -1.0
var _t: float = 0.0
var _radial: GradientTexture2D

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	set_process(false)
	var fill := ColorRect.new()
	fill.color = BOTTOM_COLOR
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fill)
	_fill = fill
	_sky = ColorRect.new()
	_sky.color = TOP_COLOR
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sky)
	_backdrop = Node2D.new()
	add_child(_backdrop)
	var stage := Sprite2D.new()
	stage.centered = false
	stage.texture = load(STAGE_PATH)
	_backdrop.add_child(stage)
	_stage = stage
	_pedestal = Pedestal.new()
	_pedestal.position = PEDESTAL
	_backdrop.add_child(_pedestal)
	_radial = GradientTexture2D.new()
	_radial.width = 256
	_radial.height = 256
	_radial.fill = GradientTexture2D.FILL_RADIAL
	_radial.fill_from = Vector2(0.5, 0.5)
	_radial.fill_to = Vector2(1.0, 0.5)
	_radial.gradient = Gradient.new()
	_radial.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var shadow := Sprite2D.new()
	shadow.texture = _radial
	shadow.modulate = Color(0, 0, 0, 0.9)
	shadow.position = SHADOW_RECT.get_center()
	shadow.scale = SHADOW_RECT.size / 256.0
	_backdrop.add_child(shadow)
	_glow = Sprite2D.new()
	_glow.texture = _radial
	_glow.modulate = Color(0.16, 0.73, 1.0, 0.55)
	_glow.scale = Vector2.ONE * (ITEM_EXTENT * 1.3 / 256.0)
	_backdrop.add_child(_glow)
	_item = Sprite2D.new()
	_item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_backdrop.add_child(_item)
	_place_item(0.0)
	resized.connect(_fit)

func _fit() -> void:
	var k: float = minf(size.x / DESIGN.x, size.y / DESIGN.y)
	_backdrop.scale = Vector2.ONE * k
	# на экранах выше 16:9 пьедестал опускается вслед за текстом, а не остаётся под самым верхом
	var drop: float = minf(maxf(size.y - DESIGN.y * k, 0.0) * 0.6, 260.0)
	_backdrop.position = Vector2((size.x - DESIGN.x * k) * 0.5, drop)
	_sky.size = Vector2(size.x, drop)

func _place_item(lift: float) -> void:
	_item.position = ITEM_CENTER + Vector2(0, lift)
	_glow.position = ITEM_CENTER

func _process(delta: float) -> void:
	_t += delta
	_place_item(sin(_t * 2.0) * FLOAT_AMPLITUDE)

# available — id артефактов, из которых можно выбрать; recommended_id — «Рекомендуемый для новичка»
func open(player_line: String, portrait: Texture2D, available: Array, recommended_id: String, over_map: bool = false) -> void:
	on_map = over_map
	for node in [_fill, _sky, _stage]:
		node.visible = not on_map
	_pedestal.visible = on_map
	ids = _ordered(available)
	recommended = recommended_id
	_build(player_line, portrait)
	visible = true
	_fit()
	set_process(true)
	show_item(0)

# Убирает содержимое вместе с экраном: спрятанные подписи не должны переживать смену языка и держать картинки в памяти
func close() -> void:
	visible = false
	set_process(false)
	_item.texture = null
	thumbs.clear()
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

static func _ordered(available: Array) -> Array:
	var out: Array = []
	for aid in ORDER:
		if aid in available:
			out.append(aid)
	for aid in available:
		if not (aid in out):
			out.append(aid)
	return out

func show_item(n: int) -> void:
	if ids.is_empty():
		return
	idx = wrapi(n, 0, ids.size())
	var aid: String = ids[idx]
	var tex: Texture2D = ArtAssets.artifact_icon(aid)
	_item.texture = tex
	if tex != null:
		_item.scale = Vector2.ONE * (ITEM_EXTENT / maxf(tex.get_width(), tex.get_height()))
	_name.text = GameData.artifact_name(aid)
	_timing.text = GameData.artifact_timing(aid)
	_desc.text = GameData.artifact_desc(aid)
	_fit_desc()
	_counter.text = I18n.t("draft.counter") % [idx + 1, ids.size()]
	_build_thumbs()

# Соседний артефакт по кругу
func step(direction: int) -> void:
	show_item(idx + direction)

# «Рекомендуемый для новичка»: переходит к нему, выбор подтверждается отдельной кнопкой
func suggest() -> void:
	var j: int = ids.find(recommended)
	show_item(maxi(j, 0))

func choose() -> void:
	if not ids.is_empty():
		chosen.emit(ids[idx])

# Описание: самый крупный шрифт, при котором текст помещается в отведённую высоту
func _fit_desc() -> void:
	var font: Font = UITheme.font()
	var width: float = _desc_width()
	var px: int = 38
	while px > 24 and font.get_multiline_string_size(_desc.text, HORIZONTAL_ALIGNMENT_CENTER, width, px).y > DESC_HEIGHT:
		px -= 1
	_desc.add_theme_font_size_override("font_size", px)

# Ширина строки описания; пока экран не разложен (размер ещё не известен) — по полному макету
func _desc_width() -> float:
	return maxf(_desc.size.x, (size.x if size.x >= 300.0 else DESIGN.x) - (110.0 if on_map else 60.0))

func _build(player_line: String, portrait: Texture2D) -> void:
	if _content != null:
		remove_child(_content)
		_content.queue_free()
	_content = UITheme.SafeMargin.new(Vector4(30, 24, 30, 20))
	add_child(_content)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	_content.add_child(col)

	var head := VBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 10)
	if on_map: # поверх карты шапке нужна подложка: под ней видны панели партии
		var bar := PanelContainer.new()
		bar.add_theme_stylebox_override("panel", InventoryPanel.panel_style(14))
		col.add_child(bar)
		bar.add_child(head)
	else:
		col.add_child(head)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(top)
	var back := HeroSelect.make_round_button("‹", 96.0, 20)
	back.pressed.connect(func(): back_pressed.emit())
	top.add_child(back)
	var title := HeroSelect.make_text(I18n.t("draft.artifact_screen_title"), 56, UITheme.GOLD_LIGHT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var balance := Control.new()
	balance.custom_minimum_size = Vector2(96, 0)
	top.add_child(balance)

	var who := HBoxContainer.new()
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_theme_constant_override("separation", 14)
	head.add_child(who)
	if portrait != null:
		who.add_child(UITheme.make_art(portrait, 72.0, true, UITheme.SLATE_DARK))
	var line_label := HeroSelect.make_text(player_line, 34, Color("#A9E8FF"), true)
	line_label.autowrap_mode = TextServer.AUTOWRAP_OFF # в строке из портрета и подписи у метки нет заданной ширины
	who.add_child(line_label)
	_timer = SelectTimer.new()
	head.add_child(_timer)

	# свободное место над пьедесталом: стрелки по краям, свайп по всей области
	var stage_area := Control.new()
	stage_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_area.mouse_filter = Control.MOUSE_FILTER_STOP
	stage_area.gui_input.connect(_on_area_input)
	col.add_child(stage_area)
	for side in [-1, 1]:
		var arrow := HeroSelect.make_round_button("‹" if side < 0 else "›", 104.0, 52)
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

	if on_map: # ниже всё лежит в панели: на карте текст без подложки не читается
		var plate := PanelContainer.new()
		plate.name = "Panel"
		plate.add_theme_stylebox_override("panel", InventoryPanel.panel_style(20))
		col.add_child(plate)
		col = VBoxContainer.new()
		col.add_theme_constant_override("separation", 10)
		plate.add_child(col)
	_name = HeroSelect.make_text("", 51, UITheme.GOLD_LIGHT, true)
	col.add_child(_name)
	_timing = HeroSelect.make_text("", 36, Color("#6DE7FF"), true)
	col.add_child(_timing)
	_desc = HeroSelect.make_text("", 38, UITheme.CREAM, false)
	_desc.custom_minimum_size = Vector2(0, DESC_HEIGHT) # до трёх-четырёх строк: ряд миниатюр не прыгает при листании
	_desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	col.add_child(_desc)

	_thumb_row = HBoxContainer.new()
	_thumb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_thumb_row.add_theme_constant_override("separation", 12)
	col.add_child(_thumb_row)

	var count_row := HBoxContainer.new()
	count_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count_row.add_theme_constant_override("separation", 18)
	col.add_child(count_row)
	for pos in [0, 1]:
		if pos == 1:
			_counter = HeroSelect.make_text("", 34, UITheme.GOLD, true)
			_counter.autowrap_mode = TextServer.AUTOWRAP_OFF
			count_row.add_child(_counter)
		var line := ColorRect.new()
		line.color = UITheme.GOLD
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.custom_minimum_size = Vector2(0, 2)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		count_row.add_child(line)

	choose_button = UITheme.make_plate_button(I18n.t("draft.choose_artifact"), true, 44, 110.0)
	choose_button.pressed.connect(choose)
	col.add_child(choose_button)
	recommend_button = UITheme.make_plate_button(I18n.t("inv.back" if on_map else "draft.recommended"), false, 34 if on_map else 28, 92.0 if on_map else 76.0)
	if on_map:
		recommend_button.pressed.connect(func(): back_pressed.emit())
	else:
		recommend_button.pressed.connect(suggest)
	col.add_child(recommend_button)

func _build_thumbs() -> void:
	for child in _thumb_row.get_children():
		_thumb_row.remove_child(child)
		child.queue_free()
	thumbs.clear()
	var first: int = clampi(idx - 2, 0, maxi(0, ids.size() - THUMBS_SHOWN))
	for j in mini(THUMBS_SHOWN, ids.size()):
		var n: int = first + j
		var b: Button = _thumb(ids[n], n == idx)
		b.pressed.connect(show_item.bind(n))
		_thumb_row.add_child(b)
		thumbs[ids[n]] = b

func _thumb(aid: String, active: bool) -> Button:
	var b := Button.new()
	b.name = "Thumb_" + aid
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(THUMB, THUMB)
	b.tooltip_text = GameData.artifact_name(aid)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var ring := Panel.new()
	ring.name = "Ring"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UITheme.box(BOTTOM_COLOR, UITheme.GOLD_LIGHT if active else Color("#DC9F37"), 7 if active else 3, int(THUMB * 0.5))
	if active:
		sb.shadow_color = Color("#FF9A1F", 0.75)
		sb.shadow_size = 14
	ring.add_theme_stylebox_override("panel", sb)
	b.add_child(ring)
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	var art := TextureRect.new()
	art.texture = ArtAssets.artifact_icon(aid)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.add_child(art)
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.offset_left = 16
	art.offset_top = 16
	art.offset_right = -16
	art.offset_bottom = -16
	return b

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

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_LEFT:
			step(-1)
		KEY_RIGHT:
			step(1)
		KEY_ENTER, KEY_KP_ENTER:
			choose()
		_:
			return
	get_viewport().set_input_as_handled()

# Круглый пьедестал на карте: синий верх с голубым кольцом, золотой кант и боковина
class Pedestal extends Node2D:
	const R := Vector2(400, 76)
	const DEPTH: float = 62.0

	func _ring(shift: float, k: float = 1.0) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 64: # без повтора первой точки: замкнутый дважды круг не заливается
			out.append(Vector2.from_angle(TAU * i / 64.0) * R * k + Vector2(0, shift))
		return out

	func _draw() -> void:
		draw_colored_polygon(_ring(DEPTH), Color("#061227"))
		draw_rect(Rect2(-R.x, 0, R.x * 2.0, DEPTH), Color("#061227"))
		for i in 5:
			var side := PackedVector2Array()
			for j in 33:
				side.append(Vector2.from_angle(PI * j / 32.0) * R + Vector2(0, DEPTH * (i + 1) / 5.0))
			draw_polyline(side, Color("#2B5C94") if i < 4 else Color("#E6B34A"), 2.0 if i < 4 else 5.0, true)
		draw_colored_polygon(_ring(0.0), Color("#0B2C55"))
		draw_colored_polygon(_ring(0.0, 0.72), Color("#10457A"))
		draw_colored_polygon(_ring(0.0, 0.42), Color("#1A66A6"))
		for edge in [[1.0, Color("#E6B34A"), 6.0], [0.955, Color("#7FE8FF"), 3.0]]:
			var line: PackedVector2Array = _ring(0.0, edge[0])
			line.append(line[0])
			draw_polyline(line, edge[1], edge[2], true)
