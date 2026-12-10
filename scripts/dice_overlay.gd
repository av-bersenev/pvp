class_name DiceOverlay
extends Control
# Анимация кубика d6 поверх области карты. Неблокирующий Control (mouse_filter = IGNORE).
# В fast_mode (headless, автотест) методы сразу возвращают управление без создания узлов.
# Длительность ~1 с, подчиняется Engine.time_scale (твины и таймеры игры идут в том же масштабе).

const NAVY := Color("#0B253F")
const GOLD := Color("#F9D87E")
const PIP_POS: Dictionary = {
	1: [Vector2(0, 0)],
	2: [Vector2(-1, -1), Vector2(1, 1)],
	3: [Vector2(-1, -1), Vector2(0, 0), Vector2(1, 1)],
	4: [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)],
	5: [Vector2(-1, -1), Vector2(1, -1), Vector2(0, 0), Vector2(-1, 1), Vector2(1, 1)],
	6: [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)],
}

var fast_mode: bool = false
var _live: int = 0 # число показанных, ещё не убранных панелей

class Die extends Control:
	var value: int = 1
	var accent: Color = Color.WHITE
	var glow: float = 0.0 # золотое свечение победителя
	var dim: float = 0.0 # затухание проигравшего
	func _init() -> void:
		custom_minimum_size = Vector2(120, 120)
		size = Vector2(120, 120)
		pivot_offset = Vector2(60, 60)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_value(v: int) -> void:
		value = clampi(v, 1, 6)
		queue_redraw()
	func set_glow(v: float) -> void:
		glow = v
		queue_redraw()
	func set_dim(v: float) -> void:
		dim = v
		modulate.a = 1.0 - 0.55 * v
		queue_redraw()
	func _draw() -> void:
		var body := StyleBoxFlat.new()
		body.bg_color = Color("#0B253F").lerp(Color("#1A3E66"), 0.4)
		body.set_corner_radius_all(22)
		body.set_border_width_all(5)
		body.border_color = GOLD if glow > 0.0 else accent
		body.shadow_color = Color(GOLD, 0.8 * glow) if glow > 0.0 else Color(0, 0, 0, 0.5)
		body.shadow_size = int(18 * glow) + 8
		draw_style_box(body, Rect2(Vector2.ZERO, Vector2(120, 120)))
		var pip_color := Color("#F9D87E") if glow > 0.0 else Color("#E8F0FF")
		for u in PIP_POS[value]:
			draw_circle(Vector2(60, 60) + u * 30.0, 10.0, pip_color)
	const GOLD := Color("#F9D87E")

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func is_idle() -> bool:
	return _live == 0

# Основной бросок хода. rolls — выпавшие кубики (1 или 2, если Книга заклинаний), raw — выбранное число,
# doubled — сработал Двойной дракон, modifier — +1/−1, final_val — итог после модификаторов.
func show_turn_roll(player_name: String, accent_color: Color, rolls: Array, raw: int, doubled: bool, modifier: int, final_val: int) -> void:
	if fast_mode or not is_inside_tree():
		return
	_live += 1
	var panel: Control = _make_panel(player_name, accent_color)
	var row: HBoxContainer = panel.get_meta("row")
	var dice: Array[Die] = []
	for r in rolls:
		var d := Die.new()
		d.accent = accent_color
		row.add_child(d)
		dice.append(d)
	var tw_in := create_tween()
	panel.modulate.a = 0.0
	tw_in.tween_property(panel, "modulate:a", 1.0, 0.12)
	await _spin(dice, rolls, 0.45)
	if rolls.size() == 2:
		var best: int = 0 if rolls[0] >= rolls[1] else 1
		dice[best].set_glow(1.0)
		dice[1 - best].set_dim(1.0)
	var parts: Array[String] = []
	var badge: Label = panel.get_meta("badge")
	if doubled:
		parts.append("×2")
	if modifier != 0:
		parts.append("(%+d)" % modifier)
	badge.text = "%s  = %d" % ["  ".join(parts), final_val] if not parts.is_empty() else ("= %d" % final_val if final_val != raw else "")
	badge.add_theme_color_override("font_color", GOLD if doubled else (Color("#7BD389") if modifier > 0 else (Color("#F28B82") if modifier < 0 else GOLD)))
	await get_tree().create_timer(0.5).timeout
	await _fade_out(panel)

# Поединок: два кубика друг напротив друга
func show_duel_roll(name_a: String, color_a: Color, roll_a: int, name_b: String, color_b: Color, roll_b: int, is_tie: bool, title: String = "") -> void:
	if title.is_empty():
		title = I18n.t("duel.clash")
	if fast_mode or not is_inside_tree():
		return
	_live += 1
	var panel: Control = _make_panel(title, GOLD)
	var row: HBoxContainer = panel.get_meta("row")
	var da := Die.new()
	da.accent = color_a
	var db := Die.new()
	db.accent = color_b
	var vs := Label.new()
	vs.text = "VS"
	vs.add_theme_font_size_override("font_size", 32)
	vs.add_theme_color_override("font_color", GOLD)
	row.add_child(da)
	row.add_child(vs)
	row.add_child(db)
	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.12)
	await _spin([da, db], [roll_a, roll_b], 0.45)
	var badge: Label = panel.get_meta("badge")
	if is_tie:
		badge.text = I18n.t("dice.tie")
		badge.add_theme_color_override("font_color", Color("#F2C879"))
	else:
		var a_wins: bool = roll_a > roll_b
		(da if a_wins else db).set_glow(1.0)
		(db if a_wins else da).set_dim(1.0)
		badge.text = I18n.t("dice.wins") % (name_a if a_wins else name_b)
		badge.add_theme_color_override("font_color", GOLD)
	await get_tree().create_timer(0.55).timeout
	await _fade_out(panel)

func _make_panel(title: String, accent: Color) -> Control:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(NAVY, 0.88)
	st.set_corner_radius_all(20)
	st.set_border_width_all(3)
	st.border_color = accent
	st.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", st)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var name_label := UITheme.make_label(title, 26, accent.lerp(Color.WHITE, 0.4), false)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var badge := UITheme.make_label("", 34, GOLD, false)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.custom_minimum_size.y = 44
	box.add_child(badge)
	panel.set_meta("row", row)
	panel.set_meta("badge", badge)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	return panel

# Прокрутка граней и отскок на выпавшем числе
func _spin(dice: Array, values: Array, duration: float) -> void:
	var steps: int = 8
	for i in steps:
		for k in dice.size():
			dice[k].set_value(randi_range(1, 6))
			dice[k].rotation = deg_to_rad(randf_range(-14.0, 14.0))
		await get_tree().create_timer(duration / steps).timeout
	for k in dice.size():
		dice[k].set_value(int(values[k]))
		dice[k].rotation = 0.0
		dice[k].scale = Vector2(1.25, 1.25)
		create_tween().tween_property(dice[k], "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fade_out(panel: Control) -> void:
	var tw := create_tween()
	tw.tween_property(panel, "modulate:a", 0.0, 0.15)
	await tw.finished
	panel.queue_free()
	_live = maxi(0, _live - 1)
