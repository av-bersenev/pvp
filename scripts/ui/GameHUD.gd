class_name GameHUD
extends CanvasLayer
# Игровой HUD матча по макету PvP_iPhone_HUD_v2 (22.12.2026): верхние кнопки, строка хода, карта во всю ширину и нижняя панель.
# Правил игры не знает: наружу отдаёт сигналы, внутрь принимает состояние.
# Картинки без надписей и портретов режет tools/cut_hud_art.gd; слова и героев рисует игра.

signal menu_pressed
signal settings_pressed
signal artifacts_pressed
signal opponent_pressed # левый портрет
signal inventory_pressed # правый портрет: свой герой
signal roll_pressed
signal zoom_in_pressed
signal zoom_out_pressed
signal whole_map_pressed
signal hero_pressed # тап по строке хода
signal fullscreen_changed(on: bool)

const ART: String = "res://assets/art/ui/hud/"
const MAX_W: float = 1400.0 # широкое окно на компьютере: экран матча стоит колонкой по центру, кнопки не разъезжаются
const TOP_PAD: float = 10.0
const WING_Y: float = 134.0 # верхняя панель: ниже этой высоты под крыльями строки хода уже видна карта
const TOP_H: float = 193.0
const BOTTOM_H: float = 264.0
const BOTTOM_CURVE: float = 44.0 # скруглённые углы нижней панели: карта заходит под них
const CARDS_H: float = 96.0 # карточки игроков поверх карты
const FEED_H: float = 92.0 # лента событий поверх карты
const SIDE_W: float = 356.0 # «вся карта», масштаб и «весь экран» справа в строке ленты: поле они не закрывают
const ROLL_FONT: int = 64
const TURN_FONT: int = 44

var fullscreen: bool = false
var _hero_button: Button
var _fullscreen_button: TextureButton
var _side_buttons: HBoxContainer
var _map_icon: MapIcon
var _glow_tween: Tween
var _slots: Dictionary = {} # is_left -> {portrait, fill, initial, ring, badge}
@onready var _root: Control = %Root
@onready var _turn_label: Label = %TurnLabel
@onready var _roll_button: Button = %RollButton
@onready var _timer_label: Label = %TimerLabel
@onready var _timer_bar: ColorRect = %TimerBar

func _ready() -> void:
	%MenuButton.pressed.connect(menu_pressed.emit)
	%SettingsButton.pressed.connect(settings_pressed.emit)
	%ArtifactsButton.pressed.connect(artifacts_pressed.emit)
	%LeftHeroButton.pressed.connect(opponent_pressed.emit)
	%RightHeroButton.pressed.connect(inventory_pressed.emit)
	_roll_button.pressed.connect(roll_pressed.emit)
	_hero_button = Button.new()
	_hero_button.flat = true
	_hero_button.focus_mode = Control.FOCUS_NONE
	_hero_button.pressed.connect(hero_pressed.emit)
	_turn_label.add_child(_hero_button)
	_hero_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slots = {true: _build_hero_slot(%LeftHeroButton), false: _build_hero_slot(%RightHeroButton)}
	_build_side_buttons()
	add_to_group("safe_area")
	_root.resized.connect(_layout)
	_layout()
	apply_language()

# Статичные подписи сцены; остальные тексты задаёт game_board.gd
func apply_language() -> void:
	%Title.text = I18n.t("hud.title")
	%SettingsButton.text = I18n.t("menu.settings")
	%ArtifactsButton.text = I18n.t("hud.artifacts")
	_slots[true]["caption"].text = I18n.t("hud.opponent")
	_slots[false]["caption"].text = I18n.t("hud.inventory")
	set_turn_status(I18n.t("hud.your_turn"), 1)
	set_roll_text(I18n.t("hud.roll"))

func set_turn_status(text: String, turn_number: int) -> void:
	_turn_label.text = text
	_fit_font(_turn_label, TURN_FONT, 560.0)
	%TurnNumber.text = I18n.t("hud.turn_n") % turn_number

# Самый крупный шрифт, при котором строка помещается в ширину
func _fit_font(label: Label, biggest: int, width: float) -> void:
	var font_size: int = biggest
	while font_size > 22 and UITheme.bold_font().get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	label.add_theme_font_size_override("font_size", font_size)

# --- РАСКЛАДКА ---
# Отступы под вырезы и «домашнюю полоску» и место карты между панелями. На весь экран карта занимает всё, панелей нет.
func _layout() -> void:
	var safe: Vector4 = UITheme.safe_insets(self)
	var full: Vector2 = _root.size
	var wide: float = minf(full.x - safe.x - safe.z, MAX_W)
	var left: float = safe.x + (full.x - safe.x - safe.z - wide) / 2.0
	%TopPanel.position = Vector2(left, safe.y + TOP_PAD)
	%TopPanel.size = Vector2(wide, TOP_H)
	var bottom_y: float = full.y - safe.w - BOTTOM_H
	%BottomPanel.position = Vector2(left, bottom_y)
	%BottomPanel.size = Vector2(wide, BOTTOM_H + safe.w)
	%TopPanel.visible = not fullscreen
	%BottomPanel.visible = not fullscreen
	var board: Control = %BoardViewport
	var map: Control = %MapContainer
	if fullscreen:
		board.position = Vector2(safe.x, safe.y)
		board.size = Vector2(full.x - safe.x - safe.z, full.y - safe.y - safe.w)
		map.offset_top = 0.0
		map.offset_bottom = 0.0
	else: # плашки игры лежат между панелями, а сама карта заходит под крылья и под скругления
		var top: float = %TopPanel.position.y + TOP_H
		board.position = Vector2(left, top)
		board.size = Vector2(wide, bottom_y - top)
		map.offset_top = WING_Y - TOP_H
		map.offset_bottom = BOTTOM_CURVE

## Сколько пикселей карты сверху и снизу закрыто панелями и плашками: камера держит поле между ними
func view_insets() -> Vector2:
	if fullscreen:
		return Vector2.ZERO
	return Vector2(TOP_H - WING_Y + CARDS_H, BOTTOM_CURVE + FEED_H)

func set_fullscreen(on: bool) -> void:
	if on == fullscreen:
		return
	fullscreen = on
	_layout()
	fullscreen_changed.emit(on)

# Для общей группы "safe_area"
func refresh() -> void:
	_layout()

func _build_side_buttons() -> void:
	_side_buttons = HBoxContainer.new()
	_side_buttons.add_theme_constant_override("separation", 4)
	_side_buttons.alignment = BoxContainer.ALIGNMENT_END
	_side_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%BoardViewport.add_child(_side_buttons)
	_side_buttons.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_side_buttons.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_side_buttons.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_side_buttons.offset_left = -SIDE_W
	_side_buttons.offset_right = -8.0
	_side_buttons.offset_top = -86.0
	_side_buttons.offset_bottom = -6.0
	var map_button := _side_button("WholeMapButton", "btn_blank", "")
	map_button.pressed.connect(whole_map_pressed.emit)
	_map_icon = MapIcon.new()
	_map_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_button.add_child(_map_icon)
	_map_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_side_button("ZoomInButton", "btn_blank", "+").pressed.connect(zoom_in_pressed.emit)
	_side_button("ZoomOutButton", "btn_blank", "−").pressed.connect(zoom_out_pressed.emit)
	_fullscreen_button = _side_button("FullscreenButton", "btn_fullscreen", "")
	_fullscreen_button.pressed.connect(func(): set_fullscreen(not fullscreen))

func _side_button(id: String, art: String, sign_text: String) -> TextureButton:
	var b := TextureButton.new()
	b.name = id
	b.texture_normal = load(ART + art + ".png")
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.custom_minimum_size = Vector2(84, 80)
	b.focus_mode = Control.FOCUS_NONE
	_side_buttons.add_child(b)
	b.owner = self
	b.unique_name_in_owner = true
	if not sign_text.is_empty():
		var l := _make_text(b, 60)
		l.text = sign_text
		l.offset_bottom = -6.0
	b.button_down.connect(func(): b.self_modulate = Color(0.75, 0.75, 0.75))
	b.button_up.connect(func(): b.self_modulate = Color.WHITE)
	return b

# --- ПОРТРЕТЫ ---
## Портрет героя: картинка или инициал, кольцо цвета игрока, число артефактов на сумке (0 — без числа), яркий — кто ходит
func set_hero_slot(is_left: bool, texture: Texture2D, initial: String, accent_color: Color, artifact_count: int, is_active: bool) -> void:
	var slot: Dictionary = _slots[is_left]
	slot["portrait"].texture = texture
	slot["fill"].add_theme_stylebox_override("panel", UITheme.box(accent_color.darkened(0.55), Color.TRANSPARENT, 0, 90, Vector4.ZERO))
	slot["initial"].text = initial if texture == null else ""
	slot["ring"].texture = load(ART + ("ring_blue" if accent_color.b > accent_color.r else "ring_red") + ".png")
	slot["face"].modulate = Color.WHITE if is_active else Color(0.62, 0.62, 0.68)
	slot["badge"].text = str(artifact_count)
	slot["badge"].visible = artifact_count > 0

func _build_hero_slot(button: Button) -> Dictionary:
	# размеры сняты с макета: кольцо 192×192 с центром (94, 94) и внутренним радиусом 71,5
	const K: float = 1.12
	var plate := NinePatchRect.new()
	plate.texture = load(ART + "plate_name.png")
	plate.patch_margin_left = 25
	plate.patch_margin_right = 25
	plate.patch_margin_top = 25
	plate.patch_margin_bottom = 25
	_put(button, plate, Rect2(2, 186, 242, 66))
	var caption := _make_text(plate, 32)
	var face := Control.new()
	_put(button, face, Rect2(18, 0, 192 * K, 192 * K))
	var disc := Rect2(Vector2.ONE * 21.0 * K, Vector2.ONE * 146.0 * K)
	var fill := Panel.new()
	_put(face, fill, disc)
	var initial := _make_text(fill, 72)
	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	portrait.material = UITheme.art_material(0.5)
	_put(face, portrait, disc)
	var ring := TextureRect.new()
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_put(face, ring, Rect2(0, 0, 192 * K, 192 * K))
	var badge := Label.new()
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_override("font", UITheme.bold_font())
	badge.add_theme_font_size_override("font_size", 26)
	badge.add_theme_stylebox_override("normal", UITheme.box(Color("#0B2547"), Color("#F9D87E"), 2, 20, Vector4(11, 0, 11, 2)))
	badge.visible = false
	_put(button, badge, Rect2(204, 112, 38, 36))
	return {"portrait": portrait, "fill": fill, "initial": initial, "ring": ring, "badge": badge, "caption": caption, "face": face}

func _put(parent: Control, child: Control, rect: Rect2) -> void:
	child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(child)
	child.position = rect.position
	child.size = rect.size

func _make_text(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UITheme.bold_font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#F7E5BC"))
	parent.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return label

# --- ГЛАВНАЯ КНОПКА ---
func set_roll_enabled(enabled: bool) -> void:
	_roll_button.disabled = not enabled

func set_roll_text(text: String) -> void:
	var label: Label = %RollContent.get_node("Text")
	label.text = text
	_fit_font(label, ROLL_FONT, 336.0 if %RollContent.get_node("DieIcon").visible else 450.0)

## Режим главной кнопки: «завершить ход» прячет кубик
func set_roll_mode(is_end_turn: bool) -> void:
	%RollContent.get_node("DieIcon").visible = not is_end_turn
	set_roll_text(%RollContent.get_node("Text").text)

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

# --- ТАЙМЕР ---
## Остаток времени хода и тонкая полоса под ним; когда отсчёта нет, часы бледные
func set_turn_timer(seconds_left: float, total: float, visible: bool) -> void:
	var endless: bool = total <= 0.0 # лимита нет: «∞» вместо отсчёта
	_timer_label.visible = visible or endless
	_timer_bar.visible = visible and not endless
	%Hourglass.modulate.a = 1.0 if visible or endless else 0.4
	if endless:
		_timer_label.text = "∞"
		_timer_label.add_theme_color_override("font_color", Color("#FFF1CE"))
	if not visible or endless:
		return
	var secs := ceili(maxf(seconds_left, 0.0))
	var alarm := secs <= 10
	_timer_label.text = "%d:%02d" % [secs / 60, secs % 60]
	_timer_label.add_theme_color_override("font_color", Color("#FF5040") if alarm else Color("#FFF1CE"))
	_timer_bar.color = Color("#E5372A") if alarm else Color("#E6B34A")
	var plate: Control = _timer_bar.get_parent()
	_timer_bar.position = Vector2(46, plate.size.y - 18)
	_timer_bar.size = Vector2((plate.size.x - 92) * clampf(seconds_left / total, 0.0, 1.0), 4)

# --- ДОСТУП ДЛЯ ИГРЫ ---
## Область между панелями: сюда игра кладёт свои плашки
func get_board_overlay() -> Control:
	return %BoardViewport

func get_map_container() -> SubViewportContainer:
	return %MapContainer

## Часть поля, не закрытая карточками и лентой (в координатах get_board_overlay()): здесь летает кубик
func free_field() -> Rect2:
	var size: Vector2 = %BoardViewport.size
	return Rect2(Vector2.ZERO, size) if fullscreen else Rect2(0.0, CARDS_H, size.x, size.y - CARDS_H - FEED_H)

## Viewport карты: сюда добавляют сцену поля (вместо картинки-заглушки BoardPreview)
func get_board_viewport() -> SubViewport:
	return %BoardSubViewport

## Кнопки «+» / «−» спрятаны, пока камерой управляет ход
func set_zoom_visible(on: bool) -> void:
	%ZoomInButton.visible = on
	%ZoomOutButton.visible = on
	%WholeMapButton.visible = on

## Значок кнопки «вся карта»: при виде целиком она возвращает к герою
func set_whole_map(on: bool) -> void:
	if _map_icon != null:
		_map_icon.back_to_hero = on

# Сложенная карта; когда карта уже видна целиком — фигурка героя
class MapIcon extends Control:
	const INK := Color("#F7E5BC")
	var back_to_hero: bool = false:
		set(v):
			back_to_hero = v
			queue_redraw()
	func _draw() -> void:
		var c: Vector2 = size / 2.0 + Vector2(0, -2)
		if back_to_hero:
			draw_circle(c + Vector2(0, -12), 9.0, INK)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-17, 20), c + Vector2(-13, 3), c + Vector2(-6, -1), c + Vector2(6, -1), c + Vector2(13, 3), c + Vector2(17, 20)]), INK)
			return
		var top := [Vector2(-22, -12), Vector2(-7, -18), Vector2(7, -12), Vector2(22, -18)]
		var low := [Vector2(22, 12), Vector2(7, 18), Vector2(-7, 12), Vector2(-22, 18)]
		var edge := PackedVector2Array((top + low + [top[0]]).map(func(v): return c + v))
		draw_polyline(edge, INK, 4.0, true)
		draw_line(c + top[1], c + low[2], INK, 3.0, true)
		draw_line(c + top[2], c + low[1], INK, 3.0, true)
