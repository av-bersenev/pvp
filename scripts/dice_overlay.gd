class_name DiceOverlay
extends Control
# Живой бросок кубика d6 поверх области поля. Неблокирующий Control (mouse_filter = IGNORE).
# Кубик(и) вылетают снизу, бьются о края арены (и друг о друга), замедляются и докатываются на выпавшую
# грань: 32 кадра dice_ink (ArtAssets.dice_frames) привязаны к пройденному пути, последний кадр — грань 1..6.
# Нет листов — процедурный кубик. В fast_mode (headless, автотест) методы сразу возвращают управление
# без создания узлов. Время подчиняется Engine.time_scale (как твины и таймеры игры).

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
# интрига: иногда кубик почти встаёт на другую грань и перекатывается на выпавшую (только показ, число уже известно)
const ROLL_OVER_CHANCE := 0.25
const ROLL_OVER_WAIT := 0.28 # замер на чужой грани
const ROLL_OVER_TIME := 0.6
const ROLL_OVER_PATH := 150.0
const ROLL_OVER_FRAME := 14 # с какого кадра листа выпавшей грани начинается перекат
var roll_over_chance: float = ROLL_OVER_CHANCE # тесты ставят 0 или 1
var _skip: bool = false # тап, Space или Enter во время удержания результата закрывает бросок сразу

# --- физика ---
const PAD := 110.0 # внутренний отступ арены от краёв оверлея
const PAD_TOP_EXTRA := 70.0 # сверху место под плашку заголовка
const PAD_BOTTOM_EXTRA := 90.0 # снизу место под плашку результата
const RADIUS := 94.0 # кубик — окружность для столкновений
const DIE_SCALE := 1.1 # кадр 256×256 на экране ≈ 282 px (кубик на 20% крупнее прежних 235)
const SPEED_MIN := 1400.0
const SPEED_MAX := 1750.0
const RESTITUTION := 0.72
const WALL_FRICTION := 0.9 # касательная скорость после удара о край
const DAMP_FLIGHT := 0.6 # затухание exp(-k·dt) в полёте
const DAMP_SETTLE := 16.0 # к концу докатывания (k растёт линейно за SETTLE_TIME): кубик плавно встаёт
const ROLL_TIME_MIN := 1.35
const ROLL_TIME_MAX := 1.50
const MAX_ROLL_TIME := 1.75 # предохранитель: бросок никогда не затягивается
const SETTLE_TIME := 0.35 # последние секунды: кадры 21..31, грань выходит наверх
const STEP := 1.0 / 120.0 # фиксированный шаг симуляции (одинаковый в плане и на экране)
const IMPACT_MIN_SPEED := 140.0 # слабее — без искр и тряски
# --- кадры dice_ink ---
const FRAMES := 32
const TUMBLE_FROM := 6 # кадры 0..5 исходника — кубик ещё влетает в кадр сверху (бросок «из руки»), их не показываем
const TUMBLE_TO := 20
const SETTLE_FROM := 21
const EXTRA_SPINS := 2 # лишние обороты в полёте: листы других граней, выпавшая — только на последнем обороте
# --- «сок» ---
const SQUASH_NORMAL := 0.84
const SQUASH_TANGENT := 1.14
const SQUASH_TIME := 0.11
const SPARK_TIME := 0.25
const SHAKE_PX := 6.0
const SHAKE_TIME := 0.10
const TILT_PER_SPEED := 0.00018 # лёгкий наклон спрайта по скорости (рад на px/s), к остановке → 0

# Диагностика последнего броска для тестов: старт/финиш, удары, кадры, длительность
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

# Искры ударов: короткие светлые штрихи, живут SPARK_TIME
class SparkLayer extends Node2D:
	var sparks: Array = [] # {pos, vel, t, color}
	func burst(at: Vector2, normal: Vector2, count: int) -> void:
		for i in count:
			var dir: Vector2 = normal.rotated(randf_range(-1.2, 1.2))
			var c: Color = Color("#FFE7A3") if i % 2 == 0 else Color("#FFFFFF")
			sparks.append({"pos": at, "vel": dir * randf_range(260.0, 520.0), "t": 0.0, "color": c})
	func _process(delta: float) -> void:
		for s in sparks:
			s["t"] += delta
			s["pos"] += s["vel"] * delta
			s["vel"] *= exp(-6.0 * delta)
		sparks = sparks.filter(func(s): return s["t"] < DiceOverlay.SPARK_TIME)
		queue_redraw()
	func _draw() -> void:
		for s in sparks:
			var k: float = 1.0 - s["t"] / DiceOverlay.SPARK_TIME
			var tail: Vector2 = s["vel"].normalized() * (6.0 + 16.0 * k)
			var col: Color = s["color"]
			draw_line(s["pos"] - tail, s["pos"], Color(col, k), 4.0 * k + 1.0)
			draw_circle(s["pos"], 2.5 * k + 1.0, Color(col, k))

# Один кубик на сцене: узел (позиция) → сжатие по нормали удара → спрайт (кадры, наклон)
class DieView extends RefCounted:
	var root: Node2D
	var glow: GlowDisc
	var squash: Node2D
	var sprite: Node2D # AnimatedSprite2D (dice_ink) или FallbackDie
	var value: int = 1
	var spins: Array[int] = [] # чью грань крутить на каждом обороте; последняя — выпавшая
	var squash_t: float = 1.0 # 0 — только что ударился, ≥1 — форма восстановлена
	var squash_ang: float = 0.0
	var tilt: float = 0.0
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
	var roll_over: bool = rolls.size() == 1 and randf() < roll_over_chance and ArtAssets.dice_frames(int(rolls[0])) != null
	for r in rolls:
		dice.append(_make_die(stage, posmod(int(r) - 1 + randi_range(1, 5), 6) + 1 if roll_over else int(r)))
	await _roll(stage, dice)
	if roll_over and is_instance_valid(stage):
		await _roll_over(stage, dice[0], int(rolls[0]))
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

# Поединок: два кубика вылетают навстречу, сталкиваются, у каждого — бирка игрока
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

func arena_rect() -> Rect2:
	var r := field_rect().grow(-PAD)
	r.position.y += PAD_TOP_EXTRA
	r.size.y -= PAD_TOP_EXTRA + PAD_BOTTOM_EXTRA
	# маленький оверлей (не бывает на телефоне): арена не меньше двух кубиков
	r.size = r.size.max(Vector2(RADIUS * 4.0, RADIUS * 4.0))
	return r

func _make_stage(title: String, accent: Color) -> Control:
	var stage := Control.new()
	stage.name = "DiceRoll"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dice_layer := Node2D.new()
	dice_layer.name = "Dice"
	stage.add_child(dice_layer)
	var sparks := SparkLayer.new()
	sparks.name = "Sparks"
	stage.add_child(sparks)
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
	stage.set_meta("sparks", sparks)
	stage.modulate.a = 0.0
	create_tween().tween_property(stage, "modulate:a", 1.0, 0.1)
	return stage

func _make_die(stage: Control, value: int) -> DieView:
	var d := DieView.new()
	d.value = clampi(value, 1, 6)
	for i in EXTRA_SPINS:
		d.spins.append(posmod(d.value - 1 + randi_range(1, 5), 6) + 1)
	d.spins.append(d.value)
	d.root = Node2D.new()
	d.root.name = "Die"
	d.glow = GlowDisc.new()
	d.root.add_child(d.glow)
	d.squash = Node2D.new()
	d.root.add_child(d.squash)
	var frames: SpriteFrames = ArtAssets.dice_frames(d.value)
	if frames != null:
		var a := AnimatedSprite2D.new()
		a.sprite_frames = frames
		a.animation = "roll"
		a.frame = TUMBLE_FROM
		a.scale = Vector2.ONE * DIE_SCALE
		a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		d.sprite = a
	else:
		var f := FallbackDie.new()
		f.set_value(randi_range(1, 6))
		d.sprite = f
	d.squash.add_child(d.sprite)
	(stage.get_meta("dice") as Node2D).add_child(d.root)
	d.root.visible = false # до старта симуляции
	return d

# --- физика: план (подбор броска) и проигрывание тем же фиксированным шагом ---
# Тело — словарь {pos, vel, hits, path, flight_path}; события — удары о край и друг о друга.
static func _sim_step(bodies: Array, arena: Rect2, t: float, total: float, events: Array) -> void:
	var settle_u: float = clampf((t - (total - SETTLE_TIME)) / SETTLE_TIME, 0.0, 1.0)
	var damp: float = lerpf(DAMP_FLIGHT, DAMP_SETTLE, settle_u)
	var lo: Vector2 = arena.position + Vector2(RADIUS, RADIUS)
	var hi: Vector2 = arena.end - Vector2(RADIUS, RADIUS)
	for i in bodies.size():
		var b: Dictionary = bodies[i]
		b["vel"] *= exp(-damp * STEP)
		var step_vec: Vector2 = b["vel"] * STEP
		b["pos"] += step_vec
		b["path"] += step_vec.length()
		if t < total - SETTLE_TIME:
			b["flight_path"] = b["path"]
		var p: Vector2 = b["pos"]
		var v: Vector2 = b["vel"]
		for axis in 2:
			var n := Vector2.ZERO
			if p[axis] < lo[axis] and v[axis] < 0.0:
				p[axis] = lo[axis]
				n[axis] = 1.0
			elif p[axis] > hi[axis] and v[axis] > 0.0:
				p[axis] = hi[axis]
				n[axis] = -1.0
			else:
				continue
			var impact: float = absf(v[axis])
			v[axis] = -v[axis] * RESTITUTION
			v[1 - axis] *= WALL_FRICTION
			b["hits"] += 1
			events.append({"type": "wall", "i": i, "point": p - n * RADIUS, "normal": n, "speed": impact})
		b["pos"] = p
		b["vel"] = v
	# два кубика: упругое столкновение окружностей равной массы
	for i in bodies.size():
		for j in range(i + 1, bodies.size()):
			var a: Dictionary = bodies[i]
			var b2: Dictionary = bodies[j]
			var d: Vector2 = b2["pos"] - a["pos"]
			var dist: float = d.length()
			if dist >= RADIUS * 2.0 or dist < 0.001:
				continue
			var n: Vector2 = d / dist
			var overlap: float = RADIUS * 2.0 - dist
			a["pos"] -= n * overlap * 0.5
			b2["pos"] += n * overlap * 0.5
			var rel: float = (b2["vel"] - a["vel"]).dot(n)
			if rel < 0.0: # сближаются — обмен импульсом
				var jimp: float = -(1.0 + RESTITUTION) * rel * 0.5
				a["vel"] -= n * jimp
				b2["vel"] += n * jimp
				a["die_hits"] += 1
				b2["die_hits"] += 1
				events.append({"type": "die", "i": i, "j": j, "point": a["pos"] + n * RADIUS, "normal": n, "speed": -rel})
	# стенки после расталкивания
	for b3 in bodies:
		b3["pos"] = b3["pos"].clamp(lo, hi)

static func _start_bodies(count: int, arena: Rect2) -> Array:
	var bodies: Array = []
	var bottom: float = arena.end.y - RADIUS
	for k in count:
		var x: float
		var ang: float # от вертикали: + вправо, − влево
		if count == 1:
			x = arena.get_center().x + randf_range(-90.0, 90.0)
			ang = deg_to_rad(randf_range(20.0, 60.0)) * (1.0 if randf() < 0.5 else -1.0)
		else: # снизу-слева и снизу-справа навстречу и вверх
			var side: float = -1.0 if k == 0 else 1.0
			x = arena.get_center().x + side * arena.size.x * randf_range(0.22, 0.30)
			ang = -side * deg_to_rad(randf_range(10.0, 45.0))
		x = clampf(x, arena.position.x + RADIUS, arena.end.x - RADIUS)
		var speed: float = randf_range(SPEED_MIN, SPEED_MAX)
		bodies.append({"pos": Vector2(x, bottom), "vel": Vector2(sin(ang), -cos(ang)) * speed,
			"hits": 0, "die_hits": 0, "path": 0.0, "flight_path": 0.0})
	return bodies

static func _copy_bodies(bodies: Array) -> Array:
	return bodies.map(func(b): return b.duplicate())

static func _steps_for(total: float) -> int:
	return ceili(minf(total, MAX_ROLL_TIME) / STEP)

# Прогон без экрана: итоговые тела после всего броска
static func simulate(bodies: Array, arena: Rect2, total: float) -> Array:
	var out: Array = _copy_bodies(bodies)
	var events: Array = []
	for s in _steps_for(total):
		_sim_step(out, arena, s * STEP, total, events)
	return out

# Подбор броска: одиночный кубик бьётся о края 1–2 раза, два кубика — о края и друг о друга, и не лежат внахлёст
static func plan_roll(count: int, arena: Rect2) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -INF
	for attempt in 60:
		var total: float = randf_range(ROLL_TIME_MIN, ROLL_TIME_MAX)
		var start: Array = _start_bodies(count, arena)
		var end: Array = simulate(start, arena, total)
		var score: float = 0.0
		for b in end:
			var h: int = b["hits"]
			score += 2.0 if h >= 1 and h <= 2 else (0.5 if h == 3 else -2.0)
			var inner: Rect2 = arena.grow(-RADIUS - 24.0)
			score += 0.5 if inner.has_point(b["pos"]) else 0.0
		if count == 2:
			score += 3.0 if end[0]["die_hits"] >= 1 else 0.0
			score += 0.0 if end[0]["pos"].distance_to(end[1]["pos"]) >= RADIUS * 2.0 - 0.5 else -10.0
		if score > best_score:
			best_score = score
			best = {"start": start, "end": end, "total": total}
		var ideal: float = 2.5 * count + (3.0 if count == 2 else 0.0)
		if score >= ideal:
			break
	return best

# Проигрывание плана в реальном времени: фиксированный шаг через накопитель, удары — сок, кадры по пути
func _roll(stage: Control, dice: Array) -> void:
	var arena: Rect2 = arena_rect()
	var plan: Dictionary = plan_roll(dice.size(), arena)
	var total: float = plan["total"]
	var bodies: Array = _copy_bodies(plan["start"])
	var flight_len: Array = plan["end"].map(func(b): return maxf(1.0, b["flight_path"]))
	var sparks: SparkLayer = stage.get_meta("sparks")
	last_roll = {"arena": arena, "start": bodies.map(func(b): return b["pos"]), "total": total,
		"wall_hits": [], "die_hits": 0, "end": [], "frames": [], "moved": 0.0}
	for k in dice.size():
		var d: DieView = dice[k]
		d.root.position = bodies[k]["pos"]
		d.root.visible = true
	var steps: int = _steps_for(total)
	var done: int = 0
	var acc: float = 0.0
	var shake: float = 0.0
	var t: float = 0.0
	while done < steps:
		await get_tree().process_frame
		if not is_instance_valid(stage) or not is_inside_tree():
			return
		var dt: float = get_process_delta_time()
		acc += dt
		var events: Array = []
		while acc >= STEP and done < steps:
			_sim_step(bodies, arena, done * STEP, total, events)
			done += 1
			acc -= STEP
		t = done * STEP
		for e in events:
			if e["speed"] < IMPACT_MIN_SPEED:
				continue
			var hit_dice: Array = [dice[e["i"]]] + ([dice[e["j"]]] if e["type"] == "die" else [])
			for d in hit_dice:
				d.squash_t = 0.0
				d.squash_ang = (e["normal"] as Vector2).angle()
			sparks.burst(e["point"], e["normal"], randi_range(4, 6))
			shake = SHAKE_TIME
		shake = maxf(0.0, shake - dt)
		stage.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized() * SHAKE_PX * (shake / SHAKE_TIME) if shake > 0.0 else Vector2.ZERO
		for k in dice.size():
			_update_die(dice[k], bodies[k], flight_len[k], t, total, dt)
	# точная остановка: грань читается ровно
	stage.position = Vector2.ZERO
	for k in dice.size():
		var d: DieView = dice[k]
		bodies[k]["vel"] = Vector2.ZERO
		d.root.position = bodies[k]["pos"]
		d.tilt = 0.0
		d.sprite.rotation = 0.0
		d.squash.scale = Vector2.ONE
		if d.sprite is AnimatedSprite2D:
			_show_face(d.sprite, d.value)
			(d.sprite as AnimatedSprite2D).frame = FRAMES - 1
		else:
			(d.sprite as FallbackDie).set_value(d.value)
		last_roll["frames"].append((d.sprite as AnimatedSprite2D).frame if d.sprite is AnimatedSprite2D else -1)
		last_roll["end"].append(bodies[k]["pos"])
		last_roll["wall_hits"].append(bodies[k]["hits"])
		last_roll["moved"] = maxf(last_roll["moved"], bodies[k]["path"])
	last_roll["die_hits"] = bodies[0]["die_hits"]
	last_roll["time"] = t

# Кубик замер на чужой грани, качнулся и докатился до выпавшей
func _roll_over(stage: Control, d: DieView, value: int) -> void:
	var sprite: AnimatedSprite2D = d.sprite
	var from: Vector2 = d.root.position
	var arena: Rect2 = arena_rect()
	var side: float = 1.0 if from.x < arena.get_center().x else -1.0
	var t: float = 0.0
	while t < ROLL_OVER_WAIT + ROLL_OVER_TIME:
		await get_tree().process_frame
		if not is_instance_valid(stage) or not is_inside_tree():
			return
		t += get_process_delta_time()
		if t < ROLL_OVER_WAIT: # качается на ребре всё сильнее
			sprite.rotation = side * 0.22 * (t / ROLL_OVER_WAIT) * absf(sin(t * 16.0))
			continue
		if d.value != value:
			d.value = value
			sprite.sprite_frames = ArtAssets.dice_frames(value)
			sprite.animation = "roll"
		var u: float = clampf((t - ROLL_OVER_WAIT) / ROLL_OVER_TIME, 0.0, 1.0)
		var k: float = 1.0 - (1.0 - u) * (1.0 - u)
		sprite.frame = ROLL_OVER_FRAME + roundi((FRAMES - 1 - ROLL_OVER_FRAME) * k)
		sprite.rotation = 0.22 * side * (1.0 - k)
		d.root.position = from + Vector2(side * ROLL_OVER_PATH * k, -26.0 * sin(PI * minf(u * 1.6, 1.0)))
	sprite.frame = FRAMES - 1
	sprite.rotation = 0.0
	d.root.position = from + Vector2(side * ROLL_OVER_PATH, 0)

# Лист нужной грани; нет файла — остаётся прежний
func _show_face(sprite: AnimatedSprite2D, face: int) -> void:
	var frames: SpriteFrames = ArtAssets.dice_frames(face)
	if frames != null and sprite.sprite_frames != frames:
		sprite.sprite_frames = frames
		sprite.animation = "roll"

func _update_die(d: DieView, b: Dictionary, flight_len: float, t: float, total: float, dt: float) -> void:
	d.root.position = b["pos"]
	var settle_at: float = total - SETTLE_TIME
	# кадры: кувыркание по пройденному пути, на докатывании — плавный выход на грань
	var frame: int
	var face: int = d.value
	if t < settle_at:
		var turn: float = clampf(b["path"] / flight_len, 0.0, 1.0) * d.spins.size()
		var lap: int = mini(int(turn), d.spins.size() - 1)
		face = d.spins[lap]
		frame = TUMBLE_FROM + roundi((TUMBLE_TO - TUMBLE_FROM) * (turn - lap))
	else:
		var u: float = clampf((t - settle_at) / SETTLE_TIME, 0.0, 1.0)
		frame = SETTLE_FROM + floori((FRAMES - 1 - SETTLE_FROM) * ease(u, 0.6) + 0.0001)
	if d.sprite is AnimatedSprite2D:
		_show_face(d.sprite, face)
		(d.sprite as AnimatedSprite2D).frame = clampi(frame, 0, FRAMES - 1)
	elif t < settle_at and Engine.get_process_frames() % 4 == 0:
		(d.sprite as FallbackDie).set_value(randi_range(1, 6))
	# наклон по скорости, к остановке выравнивается в 0
	var target: float = clampf((b["vel"] as Vector2).x * TILT_PER_SPEED, -0.35, 0.35)
	if t >= settle_at:
		target = 0.0
	d.tilt = lerpf(d.tilt, target, 1.0 - exp(-10.0 * dt))
	# сжатие вдоль нормали удара с упругим возвратом
	d.squash_t = minf(1.0, d.squash_t + dt / SQUASH_TIME)
	var k: float = 1.0 - d.squash_t
	k = k * k * (3.0 - 2.0 * k) # мягкий возврат
	d.squash.rotation = d.squash_ang
	d.squash.scale = Vector2(lerpf(1.0, SQUASH_NORMAL, k), lerpf(1.0, SQUASH_TANGENT, k))
	d.sprite.rotation = d.tilt - d.squash_ang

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
	var p: Vector2 = d.root.position
	var field: Rect2 = field_rect()
	var below: bool = p.y + RADIUS + 14.0 + sz.y < field.end.y - PAD_BOTTOM_EXTRA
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
