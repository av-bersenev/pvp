class_name GameHUD
extends CanvasLayer
# Игровой HUD матча: верхняя панель, статус хода, окно поля и панель действий.
# Правил игры не знает: наружу отдаёт сигналы, внутрь принимает состояние.

signal menu_pressed
signal settings_pressed
signal map_pressed
signal roll_pressed
signal bag_pressed
signal zoom_in_pressed
signal zoom_out_pressed
signal hero_pressed # тап по аватару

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
var _hero_badge: Label
var _bag_badge: Label
@onready var _parchment: NinePatchRect = %Parchment
@onready var _parchment_fallback: Control = %ParchmentFallback
@onready var _board_viewport: SubViewport = %BoardSubViewport

func _ready() -> void:
	%MenuButton.pressed.connect(menu_pressed.emit)
	%SettingsButton.pressed.connect(settings_pressed.emit)
	%MapButton.pressed.connect(map_pressed.emit)
	_roll_button.pressed.connect(roll_pressed.emit)
	%BagButton.pressed.connect(bag_pressed.emit)
	%ZoomInButton.pressed.connect(zoom_in_pressed.emit)
	%ZoomOutButton.pressed.connect(zoom_out_pressed.emit)
	_hero_button = Button.new()
	_hero_button.flat = true
	_hero_button.focus_mode = Control.FOCUS_NONE
	_hero_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_hero_button.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hero_button.pressed.connect(hero_pressed.emit)
	%Avatar.get_parent().add_child(_hero_button)
	_hero_badge = _make_badge(%Avatar.get_parent())
	_bag_badge = _make_badge(%BagButton)
	_build_turn_timer()
	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	_apply_parchment()

func set_turn_status(text: String, turn_number: int) -> void:
	_turn_label.text = text
	_turn_number.text = "Ход %d" % turn_number

func set_avatar(texture: Texture2D) -> void:
	_avatar.texture = texture
	%AvatarPlaceholder.visible = texture == null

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
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_label.visible = false
	banner.add_child(_timer_label)
	_timer_label.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_timer_label.offset_left = -224
	_timer_label.offset_right = -140
	_timer_bar = ColorRect.new()
	_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_bar.visible = false
	banner.add_child(_timer_bar)

func get_hero_button() -> Button:
	return _hero_button

## Счётчики на мешке (артефакты) и аватаре (заряды силы героя)
func set_bag_count(count: int) -> void:
	_bag_badge.text = str(count)

func set_hero_uses(count: int) -> void:
	_hero_badge.text = str(count)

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
	var left := 0.0
	var top := 0.0
	var right := 0.0
	var bottom := 0.0
	if OS.has_feature("mobile"):
		var window := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if window.x > 0 and window.y > 0:
			var k := get_viewport().get_visible_rect().size / window
			left = maxf(safe.position.x, 0.0) * k.x
			top = maxf(safe.position.y, 0.0) * k.y
			right = maxf(window.x - safe.end.x, 0.0) * k.x
			bottom = maxf(window.y - safe.end.y, 0.0) * k.y
	_safe_area.add_theme_constant_override("margin_left", int(left))
	_safe_area.add_theme_constant_override("margin_top", int(top) + 12)
	_safe_area.add_theme_constant_override("margin_right", int(right))
	_safe_area.add_theme_constant_override("margin_bottom", int(bottom) + SIDE_BOTTOM)
