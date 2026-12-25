class_name DiceOverlay
extends Control
# Бросок кубика d6 поверх области поля. Неблокирующий Control (mouse_filter = IGNORE).
# Кубик друга «диагональный бросок» (25.12.2026): 56 нарисованных кадров с тенью, 50 в секунду, последний кадр — выпавшая
# грань (ArtAssets.dice_sheet). Рисунок всегда летит сверху слева вниз направо, поэтому для разнообразия он зеркалится,
# а место остановки каждый раз немного другое. Нет листов — процедурный кубик. В fast_mode (headless, автотест) методы
# сразу возвращают управление без создания узлов. Время подчиняется Engine.time_scale (как твины и таймеры игры).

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
var _live: int = 0 # число показанных, ещё не убранных бросков
const HOLD_TURN := 0.8
const HOLD_DUEL := 1.2
var _skip: bool = false # тап, Space или Enter во время удержания результата закрывает бросок сразу

# --- кадры (tools/pack_dice.gd) ---
const GRID := Vector2i(8, 7)
const FRAMES := 56
const FPS := 50.0
const CUT := Vector2(273, 255) # размер вырезки кадра в листе
const CENTER := Vector2(449.0, 278.2) # середина кубика в последнем кадре художника 640×400
# где лежит вырезка каждого кадра в кадре художника: это и есть путь кубика
const AT: Array[Vector2] = [Vector2(49, 17), Vector2(52, 17), Vector2(55, 18), Vector2(59, 20), Vector2(63, 25), Vector2(68, 33), Vector2(72, 40), Vector2(78, 42),
	Vector2(84, 48), Vector2(90, 54), Vector2(96, 48), Vector2(104, 46), Vector2(110, 47), Vector2(118, 53), Vector2(127, 61), Vector2(136, 73),
	Vector2(144, 87), Vector2(155, 94), Vector2(157, 93), Vector2(161, 92), Vector2(165, 91), Vector2(169, 91), Vector2(174, 92), Vector2(179, 93),
	Vector2(185, 95), Vector2(192, 97), Vector2(198, 100), Vector2(205, 104), Vector2(213, 108), Vector2(220, 112), Vector2(226, 116), Vector2(233, 120),
	Vector2(240, 125), Vector2(246, 129), Vector2(248, 131), Vector2(252, 133), Vector2(256, 136), Vector2(260, 139), Vector2(265, 143), Vector2(270, 145),
	Vector2(274, 145), Vector2(280, 145), Vector2(284, 145), Vector2(288, 145), Vector2(293, 145), Vector2(298, 145), Vector2(302, 145), Vector2(308, 145),
	Vector2(313, 145), Vector2(319, 145), Vector2(325, 145), Vector2(331, 145), Vector2(337, 145), Vector2(343, 145), Vector2(348, 145), Vector2(350, 145)]
const DIE_SCALE := 0.935 # кубик на экране ≈153 px, как прежний
const RUN_UP := Vector2(-170, -94) # разбег: экран шире кадра художника, кубик влетает издалека по той же диагонали
# --- место ---
const RADIUS := 94.0 # половина кубика с запасом: от края поля и от бирки
const PAD_TOP := 100.0 # сверху место под плашку заголовка
const PAD_BOTTOM := 90.0 # снизу место под плашку результата
const REST_Y := 0.3 # высота остановки в долях поля: ниже стоит герой, кубик его не закрывает
const PAIR_X := 0.24 # на сколько ширины поля два кубика отстоят от середины

# Диагностика последнего броска для тестов: где остановились, кадры, в какую сторону летели, длительность
var last_roll: Dictionary = {}

# Процедурный кубик, если листов dice_ink нет
class FallbackDie extends Node2D:
	const SIDE := 150.0
	var value: int = 1
	func set_value(v: int) -> void:
		value = clampi(v, 1, 6)
		queue_redraw()
	func _draw() -> void:
		var body := StyleBoxFlat.new()
		body.bg_color = Color("#141821")
		body.set_corner_radius_all(26)
		body.set_border_width_all(5)
		body.border_color = Color("#3A3F4C")
		body.shadow_color = Color(0, 0, 0, 0.45)
		body.shadow_size = 14
		body.shadow_offset = Vector2(8, 10)
		draw_style_box(body, Rect2(-Vector2(SIDE, SIDE) / 2.0, Vector2(SIDE, SIDE)))
		for u in PIP_POS[value]:
			draw_circle(u * 38.0, 13.0, Color("#F2B632"))

# Мягкое золотое свечение под кубиком-победителем
class GlowDisc extends Node2D:
	var strength: float = 0.0
	var _t: float = 0.0
	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()
	func _draw() -> void:
		if strength <= 0.0:
			return
		var pulse: float = 0.85 + 0.15 * sin(_t * 4.0)
		for i in 8:
			var r: float = 118.0 - i * 9.0
			draw_circle(Vector2.ZERO, r, Color(1.0, 0.84, 0.36, 0.11 * strength * pulse))

# Один кубик на сцене: узел в точке остановки, внутри — рисунок
class DieView extends RefCounted:
	var root: Node2D
	var glow: GlowDisc
	var sprite: Node2D # Sprite2D (лист грани) или FallbackDie
	var value: int = 1
	var side: float = 1.0 # 1 — летит слева направо, −1 — зеркально
	var rest: Vector2
	var tag: Control = null

var free_field: Callable = Callable() # даёт игра: видимая часть поля между плашками HUD

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventKey and event.pressed and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]):
		_skip = true

# Удержание результата; тап или клавиша досрочно прерывают его (с защитой 0.2 с от случайного двойного тапа)
func _hold(seconds: float) -> void:
	_skip = false
	var t: float = 0.0
	while t < seconds and is_inside_tree():
		await get_tree().process_frame
		t += get_process_delta_time()
		if _skip and t >= 0.2:
			break
		_skip = _skip and t >= 0.2

func is_idle() -> bool:
	return _live == 0

# Основной бросок хода. rolls — выпавшие кубики (1 или 2, если Книга заклинаний), raw — выбранное число,
# doubled — сработал Двойной дракон, modifier — +1/−1, final_val — итог после модификаторов.
func show_turn_roll(player_name: String, accent_color: Color, rolls: Array, raw: int, doubled: bool, modifier: int, final_val: int) -> void:
	if fast_mode or not is_inside_tree():
		return
	_live += 1
	var stage: Control = _make_stage(player_name, accent_color)
	var dice: Array = []
	for r in rolls:
		dice.append(_make_die(stage, int(r)))
	await _roll(stage, dice)
	if not is_instance_valid(stage):
		_live = maxi(0, _live - 1)
		return
	if rolls.size() == 2:
		var best: int = 0 if rolls[0] >= rolls[1] else 1
		_mark(dice[best], dice[1 - best])
	var parts: Array[String] = []
	if doubled:
		parts.append("×2")
	if modifier != 0:
		parts.append("(%+d)" % modifier)
	var text: String = "%s  = %d" % ["  ".join(parts), final_val] if not parts.is_empty() else "= %d" % final_val
	var color: Color = GOLD if doubled else (Color("#7BD389") if modifier > 0 else (Color("#F28B82") if modifier < 0 else GOLD))
	_show_result(stage, text, color)
	await _hold(HOLD_TURN)
	await _fade_out(stage)

# Поединок: два кубика катятся навстречу, у каждого — бирка игрока
func show_duel_roll(name_a: String, color_a: Color, roll_a: int, name_b: String, color_b: Color, roll_b: int, is_tie: bool, title: String = "") -> void:
	if title.is_empty():
		title = I18n.t("duel.clash")
	if fast_mode or not is_inside_tree():
		return
	_live += 1
	var stage: Control = _make_stage(title, GOLD)
	var da: DieView = _make_die(stage, roll_a)
	var db: DieView = _make_die(stage, roll_b)
	await _roll(stage, [da, db])
	if not is_instance_valid(stage):
		_live = maxi(0, _live - 1)
		return
	_add_tag(stage, da, name_a, color_a)
	_add_tag(stage, db, name_b, color_b)
	if is_tie:
		_show_result(stage, I18n.t("dice.tie"), Color("#F2C879"))
	else:
		var a_wins: bool = roll_a > roll_b
		_mark(da if a_wins else db, db if a_wins else da)
		_show_result(stage, I18n.t("dice.wins") % (name_a if a_wins else name_b), GOLD)
	await _hold(HOLD_DUEL)
	await _fade_out(stage)

# --- сцена броска ---
# Видимая область поля: соседний SubViewportContainer карты (HUD отодвигает его от карточек игроков сверху
# и ленты событий снизу); без него — весь оверлей. Оверлей растянут на весь родитель, координаты совпадают.
func field_rect() -> Rect2:
	if free_field.is_valid():
		return free_field.call()
	var parent: Node = get_parent()
	if parent != null:
		for c in parent.get_children():
			if c is SubViewportContainer and c.visible and c.size.x > RADIUS * 4.0:
				return Rect2(c.position, c.size)
	return Rect2(Vector2.ZERO, size)

# Где кубику можно лежать: поле без краёв и без плашек заголовка и результата
func arena_rect() -> Rect2:
	var r := field_rect().grow_individual(-RADIUS, -PAD_TOP - RADIUS, -RADIUS, -PAD_BOTTOM - RADIUS)
	r.size = r.size.max(Vector2.ONE) # маленький оверлей (не бывает на телефоне)
	return r

# Точка остановки кубика k из count
func rest_point(k: int, count: int) -> Vector2:
	var field: Rect2 = field_rect()
	var x: float = randf_range(-0.16, 0.16) if count == 1 else (PAIR_X * (2 * k - 1) + randf_range(-0.03, 0.03))
	var at := field.position + field.size * Vector2(0.5 + x, REST_Y + randf_range(-0.03, 0.03))
	var arena: Rect2 = arena_rect()
	return at.clamp(arena.position, arena.end)

func _make_stage(title: String, accent: Color) -> Control:
	var stage := Control.new()
	stage.name = "DiceRoll"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dice_layer := Node2D.new()
	dice_layer.name = "Dice"
	stage.add_child(dice_layer)
	# лёгкая полупрозрачная плашка заголовка сверху, центр поля открыт
	var plate := PanelContainer.new()
	plate.name = "TitlePlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", UITheme.box(Color(NAVY, 0.55), Color(accent, 0.55), 2, 18, Vector4(26, 8, 26, 10)))
	var label := UITheme.make_label(title, 34, accent.lerp(Color.WHITE, 0.4), false)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.add_child(label)
	stage.add_child(plate)
	var field: Rect2 = field_rect()
	var psz: Vector2 = plate.get_combined_minimum_size()
	plate.position = Vector2(field.get_center().x - psz.x / 2.0, field.position.y + 14.0)
	stage.set_meta("dice", dice_layer)
	stage.modulate.a = 0.0
	create_tween().tween_property(stage, "modulate:a", 1.0, 0.1)
	return stage

func _make_die(stage: Control, value: int) -> DieView:
	var d := DieView.new()
	d.value = clampi(value, 1, 6)
	d.root = Node2D.new()
	d.root.name = "Die"
	d.glow = GlowDisc.new()
	d.root.add_child(d.glow)
	var sheet: Texture2D = ArtAssets.dice_sheet(d.value)
	if sheet != null:
		var s := Sprite2D.new()
		s.texture = sheet
		s.hframes = GRID.x
		s.vframes = GRID.y
		s.centered = false
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		d.sprite = s
	else:
		var f := FallbackDie.new()
		f.set_value(randi_range(1, 6))
		d.sprite = f
	d.root.add_child(d.sprite)
	(stage.get_meta("dice") as Node2D).add_child(d.root)
	d.root.visible = false # до старта броска
	return d

# Полёт: кадр за кадром, путь нарисован в самих кадрах, разбег добавляется к нему
func _roll(stage: Control, dice: Array) -> void:
	last_roll = {"arena": arena_rect(), "end": [], "frames": [], "sides": [], "time": 0.0}
	var mirrored: float = 1.0 if randf() < 0.5 else -1.0
	for k in dice.size():
		var d: DieView = dice[k]
		d.side = mirrored if dice.size() == 1 else (1.0 if k == 0 else -1.0) # два кубика катятся навстречу
		d.rest = rest_point(k, dice.size())
		d.root.position = d.rest
		_pose(d, 0)
		d.root.visible = true
	await get_tree().process_frame # заминка на загрузку листа не должна съесть начало полёта
	if not is_instance_valid(stage) or not is_inside_tree():
		return
	var t: float = 0.0
	while t < FRAMES / FPS:
		await get_tree().process_frame
		if not is_instance_valid(stage) or not is_inside_tree():
			return
		t += get_process_delta_time()
		for d in dice:
			_pose(d, mini(int(t * FPS), FRAMES - 1))
	for d in dice:
		_pose(d, FRAMES - 1)
		last_roll["end"].append(d.rest)
		last_roll["frames"].append((d.sprite as Sprite2D).frame if d.sprite is Sprite2D else -1)
		last_roll["sides"].append(d.side)
	last_roll["time"] = t

# Кадр n: рисунок стоит так, чтобы в последнем кадре середина кубика пришлась на точку остановки
static func _pose(d: DieView, n: int) -> void:
	var left: float = 1.0 - (AT[n].x - AT[0].x) / (AT[FRAMES - 1].x - AT[0].x) # сколько пути ещё впереди
	var mirror := Vector2(d.side, 1.0)
	if d.sprite is Sprite2D:
		(d.sprite as Sprite2D).frame = n
		d.sprite.scale = mirror * DIE_SCALE
		d.sprite.position = ((AT[n] - CENTER) * DIE_SCALE + RUN_UP * left) * mirror
	else:
		d.sprite.position = (AT[n] - AT[FRAMES - 1]) * DIE_SCALE * mirror + RUN_UP * left * mirror
		d.sprite.rotation = -left * TAU * d.side
		if n == FRAMES - 1:
			(d.sprite as FallbackDie).set_value(d.value)
		elif n % 6 == 0:
			(d.sprite as FallbackDie).set_value(randi_range(1, 6))

# Победитель — золотое свечение, проигравший приглушён
func _mark(winner: DieView, loser: DieView) -> void:
	winner.glow.strength = 1.0
	loser.root.modulate.a = 0.55

# Бирка игрока у кубика дуэли: под кубиком, у нижнего края арены — над ним
func _add_tag(stage: Control, d: DieView, who: String, color: Color) -> void:
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_stylebox_override("panel", UITheme.box(Color(NAVY, 0.82), color, 3, 14, Vector4(14, 4, 14, 6)))
	var label := UITheme.make_label(who, 26, color.lerp(Color.WHITE, 0.45), false)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_child(label)
	stage.add_child(tag)
	var sz: Vector2 = tag.get_combined_minimum_size()
	var p: Vector2 = d.rest
	var field: Rect2 = field_rect()
	var below: bool = p.y + RADIUS + 14.0 + sz.y < field.end.y - PAD_BOTTOM
	var y: float = p.y + RADIUS + 14.0 if below else p.y - RADIUS - 14.0 - sz.y
	tag.position = Vector2(clampf(p.x - sz.x / 2.0, field.position.x + 8.0, field.end.x - sz.x - 8.0), y)
	tag.modulate.a = 0.0
	create_tween().tween_property(tag, "modulate:a", 1.0, 0.15)
	d.tag = tag

# Компактная золотая плашка итога внизу поля, мягко выплывает
func _show_result(stage: Control, text: String, color: Color) -> void:
	var plate := PanelContainer.new()
	plate.name = "ResultPlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", UITheme.box(Color(NAVY, 0.86), GOLD, 3, 20, Vector4(30, 6, 30, 10)))
	var label := UITheme.make_label(text, 46, color, false)
	label.name = "Result"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.add_child(label)
	stage.add_child(plate)
	var sz: Vector2 = plate.get_combined_minimum_size()
	var field: Rect2 = field_rect()
	var y: float = field.end.y - sz.y - 14.0
	plate.position = Vector2(field.get_center().x - sz.x / 2.0, y + 24.0)
	plate.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(plate, "modulate:a", 1.0, 0.18)
	tw.tween_property(plate, "position:y", y, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	stage.set_meta("result", label)

func _fade_out(stage: Control) -> void:
	if is_instance_valid(stage):
		var tw := create_tween()
		tw.tween_property(stage, "modulate:a", 0.0, 0.15)
		await tw.finished
		stage.queue_free()
	_live = maxi(0, _live - 1)
