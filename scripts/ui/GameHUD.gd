class_name GameHUD
extends CanvasLayer
# Игровой HUD матча: верхняя панель, статус хода, окно поля и панель действий.
# Правил игры не знает: наружу отдаёт сигналы, внутрь принимает состояние.

signal menu_pressed
signal settings_pressed
signal left_hero_pressed # герой левой ветки
signal roll_pressed
signal right_hero_pressed # герой правой ветки
signal zoom_in_pressed
signal zoom_out_pressed
signal hero_pressed # тап по медальону в плашке хода

const SIDE_BOTTOM := 24

## Текстура пергаментной рамки (NinePatch, прозрачный центр). Пусто — процедурный край.
@export var parchment_texture: Texture2D:
	set(value):
		parchment_texture = value
		if is_node_ready():
			_apply_parchment()

@onready var _safe_area: MarginContainer = %SafeArea
@onready var _turn_label: Label = %TurnLabel
@onready var _turn_number: Label = %TurnNumber
@onready var _avatar: TextureRect = %Avatar
@onready var _roll_button: Button = %RollButton
var _hero_button: Button
var _timer_label: Label
var _timer_bar: ColorRect
var _glow_tween: Tween
var _slots: Dictionary = {} # is_left -> {portrait, fill, initial, ring, badge}
var _avatar_fill: Panel
var _avatar_initial: Label
@onready var _parchment: NinePatchRect = %Parchment
@onready var _parchment_fallback: Control = %ParchmentFallback
@onready var _board_viewport: SubViewport = %BoardSubViewport

func _ready() -> void:
	%MenuButton.pressed.connect(menu_pressed.emit)
	%SettingsButton.pressed.connect(settings_pressed.emit)
	%LeftHeroButton.pressed.connect(left_hero_pressed.emit)
	_roll_button.pressed.connect(roll_pressed.emit)
	%RightHeroButton.pressed.connect(right_hero_pressed.emit)
	%ZoomInButton.pressed.connect(zoom_in_pressed.emit)
	%ZoomOutButton.pressed.connect(zoom_out_pressed.emit)
	_hero_button = Button.new()
	_hero_button.flat = true
	_hero_button.focus_mode = Control.FOCUS_NONE
	_hero_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_hero_button.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hero_button.pressed.connect(hero_pressed.emit)
	%Avatar.get_parent().add_child(_hero_button)
	var medallion: Control = %Avatar.get_parent()
	_avatar_fill = _make_circle(medallion, 9.0)
	_avatar_initial = _make_initial(_avatar_fill, 54)
	medallion.move_child(_avatar_fill, %Avatar.get_index())
	_avatar_fill.visible = false
	_slots = {true: _build_hero_slot(%LeftHeroButton), false: _build_hero_slot(%RightHeroButton)}
	_build_turn_timer()
	add_to_group("safe_area")
	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	_apply_parchment()
	apply_language()

# Статичные подписи сцены; остальные тексты задаёт game_board.gd
func apply_language() -> void:
	%Title.text = I18n.t("hud.title")
	set_turn_status(I18n.t("hud.your_turn"), 1)
	set_roll_text(I18n.t("hud.roll"))

func set_turn_status(text: String, turn_number: int) -> void:
	_turn_label.text = text
	_turn_number.text = I18n.t("hud.turn_n") % turn_number

## Медальон хода: портрет героя, а пока его нет — круг цвета фишки с инициалом
func set_avatar(texture: Texture2D, initial: String = "", accent_color: Color = Color.WHITE) -> void:
	_avatar.texture = texture
	_avatar_fill.visible = texture == null and not initial.is_empty()
	_avatar_fill.add_theme_stylebox_override("panel", _circle_style(accent_color.darkened(0.35)))
	_avatar_initial.text = initial
	%AvatarPlaceholder.visible = texture == null and initial.is_empty()

## Нижняя кнопка героя: портрет или заглушка, число артефактов (0 — без бейджа), рамка ходящего
func set_hero_slot(is_left: bool, texture: Texture2D, initial: String, accent_color: Color, artifact_count: int, is_active: bool) -> void:
	var slot: Dictionary = _slots[is_left]
	slot["portrait"].texture = texture
	slot["fill"].visible = texture == null
	slot["fill"].add_theme_stylebox_override("panel", _circle_style(accent_color.darkened(0.35)))
	slot["initial"].text = initial
	var ring := _circle_style(Color.TRANSPARENT)
	ring.draw_center = false
	ring.border_color = Color("#F9D87E") if is_active else accent_color.darkened(0.2)
	ring.set_border_width_all(7 if is_active else 3)
	if is_active:
		ring.shadow_color = Color(1.0, 0.82, 0.3, 0.55)
		ring.shadow_size = 10
	slot["ring"].add_theme_stylebox_override("panel", ring)
	slot["badge"].text = str(artifact_count)
	slot["badge"].visible = artifact_count > 0

func _build_hero_slot(button: Button) -> Dictionary:
	var fill := _make_circle(button, 9.0)
	var initial := _make_initial(fill, 52)
	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	portrait.material = UITheme.art_material(0.5)
	_fill_parent(button, portrait, 9.0)
	var ring := _make_circle(button, 6.0)
	# бейдж — в правом верхнем углу, за пределами лица
	var badge := _make_badge(button)
	badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge.offset_left = -36
	badge.offset_right = 8
	badge.offset_top = -8
	badge.visible = false
	return {"portrait": portrait, "fill": fill, "initial": initial, "ring": ring, "badge": badge}

func _make_circle(parent: Control, inset: float) -> Panel:
	var panel := Panel.new()
	_fill_parent(parent, panel, inset)
	return panel

func _fill_parent(parent: Control, child: Control, inset: float) -> void:
	child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(child)
	child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	child.offset_left = inset
	child.offset_top = inset
	child.offset_right = -inset
	child.offset_bottom = -inset

func _make_initial(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UITheme.bold_font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#F7E5BC"))
	_fill_parent(parent, label, 0.0)
	return label

func _circle_style(color: Color) -> StyleBoxFlat:
	return UITheme.box(color, Color.TRANSPARENT, 0, 60, Vector4.ZERO)

func set_roll_enabled(enabled: bool) -> void:
	_roll_button.disabled = not enabled

func set_roll_text(text: String) -> void:
	%RollContent.get_node("Text").text = text

## Режим главной кнопки: «завершить ход» прячет кубик и уменьшает подпись
func set_roll_mode(is_end_turn: bool) -> void:
	%RollContent.get_node("DieIcon").visible = not is_end_turn
	var text: Label = %RollContent.get_node("Text")
	if is_end_turn:
		text.add_theme_font_size_override("font_size", 40)
	else:
		text.remove_theme_font_size_override("font_size")

## Яркое выделение главной кнопки; animate = false — ровное свечение без пульсации
func set_end_turn_highlight(on: bool, animate: bool = true) -> void:
	if _glow_tween != null and _glow_tween.is_valid():
		_glow_tween.kill()
	_glow_tween = null
	_roll_button.set("glow", 1.0 if on else 0.0)
	if on and animate:
		_glow_tween = create_tween().set_loops()
		_glow_tween.tween_property(_roll_button, "glow", 0.35, 0.7).set_trans(Tween.TRANS_SINE)
		_glow_tween.tween_property(_roll_button, "glow", 1.0, 0.7).set_trans(Tween.TRANS_SINE)

## Остаток времени хода в плашке и тонкая полоса по её нижнему краю
func set_turn_timer(seconds_left: float, total: float, visible: bool) -> void:
	_timer_label.visible = visible
	_timer_bar.visible = visible
	if not visible or total <= 0.0:
		return
	var secs := ceili(maxf(seconds_left, 0.0))
	var alarm := secs <= 10
	_timer_label.text = "%d:%02d" % [secs / 60, secs % 60]
	_timer_label.add_theme_color_override("font_color", Color("#FF5040") if alarm else Color("#F9D87E"))
	_timer_bar.color = Color("#E5372A") if alarm else Color("#E6B34A")
	var banner: Control = _timer_bar.get_parent()
	_timer_bar.position = Vector2(24, banner.size.y - 10)
	_timer_bar.size = Vector2((banner.size.x - 48) * clampf(seconds_left / total, 0.0, 1.0), 6)

func _build_turn_timer() -> void:
	var banner: Control = _turn_label.get_parent()
	_timer_label = Label.new()
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_label.visible = false
	banner.add_child(_timer_label)
	_timer_label.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_timer_label.offset_left = -234
	_timer_label.offset_right = -150
	_timer_bar = ColorRect.new()
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_bar.visible = false
	banner.add_child(_timer_bar)

func get_hero_button() -> Button:
	return _hero_button

## Область поверх поля: сюда игра кладёт свои плашки
func get_board_overlay() -> Control:
	return %MapContainer.get_parent()

func get_map_container() -> SubViewportContainer:
	return %MapContainer

## Полосы над и под картой внутри рамки, чтобы плашки не закрывали клетки
func set_board_insets(top: float, bottom: float) -> void:
	%MapContainer.offset_top = top
	%MapContainer.offset_bottom = -bottom

func _make_badge(parent: Control) -> Label:
	var badge := Label.new()
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_size_override("font_size", 24)
	badge.add_theme_stylebox_override("normal", UITheme.box(Color("#0B2547"), Color("#E6B34A"), 2, 20, Vector4(10, 0, 10, 2)))
	parent.add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return badge

## Viewport карты: сюда добавляют сцену поля (вместо картинки-заглушки BoardPreview)
func get_board_viewport() -> SubViewport:
	return _board_viewport

func _apply_parchment() -> void:
	_parchment.texture = parchment_texture
	_parchment.visible = parchment_texture != null
	_parchment_fallback.visible = parchment_texture == null

# Отступы под вырезы и «домашнюю полоску». На десктопе безопасная зона — это рабочий стол, её не учитываем.
func _apply_safe_area() -> void:
	UITheme.apply_safe_margins(_safe_area, self, Vector4(0, 12, 0, SIDE_BOTTOM))

# Для общей группы "safe_area"
func refresh() -> void:
	_apply_safe_area()

## Кнопки «+» / «−» нужны только на карте; на диораме они спрятаны
func set_zoom_visible(on: bool) -> void:
	%ZoomInButton.visible = on
	%ZoomOutButton.visible = on
