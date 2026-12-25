class_name SwordFX
extends Node2D
# Эффект «Меча чести» (только картинка и звук: героя двигает поле, правила не меняются).
# Поле затемняется, меч летит остриём вперёд по клеткам маршрута, на каждой — вспышка; герой идёт следом.
# Таймлайн и пропорции — из инструкции художника (PvP_Artifacts_Guide_01).

signal finished

var lead: Callable = Callable() # повести камеру: меч и герой в кадре вместе, потом клетка, куда герой придёт
var hero: Node2D

const DIR: String = "res://assets/art/fx/sword_of_honor/"
const CELL_D: float = 47.0 # диаметр кружка клетки в мире
const DEMO_D: float = 136.0 # диаметр клетки в ролике-образце
const HERO_START: float = 0.53
const DIM_COLOR := Color("#060B1E")
const DIM_PEAK: float = 0.52
const GOLD := Color("#FFBC34")
const TRAIL_SECONDS: float = 0.46

var done: bool = false
var time: float = 0.0
var steps: int = 0 # сколько клеток пролетает меч
var sword: AnimatedSprite2D
var dim: Polygon2D
var _path: PackedVector2Array # точки острия: старт чуть впереди героя и центры клеток
var _lift := Vector2(0, -0.28 * CELL_D)
var _trail: Line2D
var _bloom: Sprite2D
var _impact_frames: SpriteFrames
var _events: Array = [] # [{t, call}] по возрастанию времени
var _passed: int = 0
var _host: Node

static func tip_time(step: int) -> float:
	return 0.33 + 0.30 * step

static func hero_arrive(step_count: int) -> float:
	return tip_time(step_count) + 0.43

static func total_time(step_count: int) -> float:
	return tip_time(step_count) + 1.37

func _enter_tree() -> void:
	add_to_group("artifact_show") # крупные фразы ждут конца показа (BoardShows.on_stage)

# parent — SubViewport поля; heroes — узел героев (затемнение кладётся прямо под него);
# cells — центры клеток от стартовой до конечной включительно
func start(host: Node, parent: Node, heroes: Node, cells: Array[Vector2]) -> void:
	_host = host
	steps = cells.size() - 1
	var forward: Vector2 = (cells[1] - cells[0]).normalized()
	_path = PackedVector2Array([cells[0] + forward * 0.42 * CELL_D])
	for i in range(1, cells.size()):
		_path.append(cells[i])

	dim = Polygon2D.new()
	dim.name = "SwordDim"
	dim.polygon = PackedVector2Array([Vector2(-3000, -3000), Vector2(4000, -3000), Vector2(4000, 5000), Vector2(-3000, 5000)])
	dim.color = Color(DIM_COLOR, 0.0)
	parent.add_child(dim)
	parent.move_child(dim, heroes.get_index()) # герои остаются яркими
	parent.add_child(self) # поверх героев

	_trail = Line2D.new()
	_trail.texture = load(DIR + "trail.png")
	_trail.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	_trail.width = CELL_D * 0.55
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(_trail)
	_bloom = Sprite2D.new()
	_bloom.texture = load(DIR + "bloom.png")
	_bloom.self_modulate = GOLD
	_bloom.scale = Vector2.ONE * (CELL_D * 2.4 / _bloom.texture.get_width())
	add_child(_bloom)

	sword = AnimatedSprite2D.new()
	sword.sprite_frames = _frames(DIR + "flight_4x2.png", Vector2i(512, 256), 8, 16.0, true)
	sword.centered = false
	sword.offset = Vector2(-476, -93) # начало координат — у острия
	sword.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sword)
	sword.play("default")
	_impact_frames = _frames(DIR + "impact_4x3.png", Vector2i(512, 512), 12, 12.0 / 0.52, false)

	_events = [{"t": 0.015, "call": _sound.bind("summon")}, {"t": 0.22, "call": _sound.bind("rush")}]
	for i in range(1, steps + 1):
		_events.append({"t": tip_time(i), "call": _touch.bind(i)})
	_events.append({"t": hero_arrive(steps), "call": _land})
	_apply()

func _process(delta: float) -> void:
	if done or _path.is_empty():
		return
	time += delta * ArtifactFX.PACE
	while not _events.is_empty() and time >= _events[0]["t"]:
		_events.pop_front()["call"].call()
	_apply()
	if lead.is_valid() and time > tip_time(0):
		lead.call(_path[steps] + ArtifactFX.BODY if time > tip_time(steps) else sword.position.lerp(hero.global_position + ArtifactFX.BODY, 0.4))
	if time >= total_time(steps):
		stop()

# Убрать все временные узлы. Повторный вызов ничего не делает
func stop() -> void:
	if done:
		return
	done = true
	if is_instance_valid(dim):
		dim.queue_free()
	finished.emit()
	queue_free()

# Положение острия в момент t (без подъёма над клеткой)
func tip_at(t: float) -> Vector2:
	if t <= tip_time(0):
		return _path[0]
	for i in range(1, steps + 1):
		if t < tip_time(i):
			return _path[i - 1].lerp(_path[i], (t - tip_time(i - 1)) / 0.30)
	return _path[steps]

func _heading_at(t: float) -> Vector2:
	var i: int = clampi(ceili((t - tip_time(0)) / 0.30), 1, steps)
	return (_path[i] - _path[i - 1]).normalized()

func _apply() -> void:
	var arrive: float = tip_time(steps)
	# затемнение: набор за 0.29 с, возврат с T+0.19 до T+0.93
	var light: float = smoothstep(0.0, 0.29, time) * (1.0 - smoothstep(arrive + 0.19, arrive + 0.93, time))
	dim.color = Color(DIM_COLOR, DIM_PEAK * light)

	var appear: float = smoothstep(0.025, 0.22, time)
	var fade: float = 1.0 - smoothstep(arrive, arrive + 0.18, time)
	var heading: Vector2 = _heading_at(time)
	var k: float = 0.77 * CELL_D / DEMO_D * lerpf(0.8, 1.0, appear)
	sword.position = tip_at(time) + _lift
	sword.rotation = heading.angle()
	sword.scale = Vector2(k, k if heading.x >= 0.0 else -k) # летя влево, меч не переворачивается вверх ногами
	sword.modulate.a = appear * fade
	_bloom.position = sword.position - heading * CELL_D * 0.9
	_bloom.modulate.a = 0.7 * appear * fade

	var points := PackedVector2Array()
	for i in 17:
		var p: Vector2 = tip_at(time - TRAIL_SECONDS * (16 - i) / 16.0) + _lift
		if points.is_empty() or points[points.size() - 1].distance_to(p) > 1.0:
			points.append(p)
	_trail.points = points
	_trail.modulate.a = 1.0 - smoothstep(arrive, arrive + 0.34, time)
	queue_redraw()

# Золотые ободки пройденных клеток гаснут вместе с затемнением
func _draw() -> void:
	var alpha: float = 1.0 - smoothstep(tip_time(steps) + 0.19, tip_time(steps) + 0.93, time)
	for i in range(1, _passed + 1):
		draw_arc(_path[i], CELL_D * 0.52, 0.0, TAU, 40, Color(GOLD, 0.9 * alpha), 3.0, true)

func _touch(step: int) -> void:
	_passed = step
	var last: bool = step == steps
	var burst := AnimatedSprite2D.new()
	burst.sprite_frames = _impact_frames
	burst.position = _path[step]
	burst.scale = Vector2.ONE * ((1.0 if last else 0.55) * CELL_D / DEMO_D)
	add_child(burst)
	burst.animation_finished.connect(burst.queue_free)
	burst.play("default")
	_sound("hit" if last else "cell")

func _land() -> void:
	_sound("land")
	var label := Label.new()
	label.text = "+%d" % steps
	label.add_theme_font_override("font", UITheme.bold_font())
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	label.add_theme_color_override("font_outline_color", UITheme.OUTLINE)
	label.add_theme_constant_override("outline_size", 9)
	label.position = _path[steps] + Vector2(-20, -CELL_D * 2.3)
	add_child(label)

func _sound(sound: String) -> void:
	Sfx.play(_host, "sword_of_honor", sound)

# Нарезка сетки кадров слева направо по строкам
static func _frames(path: String, frame: Vector2i, count: int, fps: float, loop: bool) -> SpriteFrames:
	var sheet: Texture2D = load(path)
	var columns: int = sheet.get_width() / frame.x
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default", fps)
	frames.set_animation_loop("default", loop)
	for i in count:
		var cut := AtlasTexture.new()
		cut.atlas = sheet
		cut.region = Rect2(Vector2(i % columns, i / columns) * Vector2(frame), Vector2(frame))
		cut.filter_clip = true
		frames.add_frame("default", cut)
	return frames

# --- показ на поле (HeroMoves.EFFECTS): фишку двигает сам показ, правила уже всё решили ---

# Меч летит по клеткам впереди, герой идёт следом тем же маршрутом
static func carry(board: Node, p: PlayerState, from_step: int, to_step: int) -> void:
	var effect := SwordFX.new()
	var heroes: Node = p.token.sprite.get_parent()
	effect.hero = p.token.actor
	effect.lead = board.cam.lead_to
	effect.start(board, heroes.get_parent(), heroes, HeroMoves.path(p, from_step, to_step))
	var count: int = to_step - from_step
	await board.get_tree().create_timer(HERO_START / ArtifactFX.PACE).timeout
	await board.moves.carried(p, from_step, to_step, (hero_arrive(count) - HERO_START) / ArtifactFX.PACE)
	if is_instance_valid(effect) and not effect.done:
		await effect.finished

static func tease(board: Node, p: PlayerState, from_step: int, to_step: int) -> Node:
	var effect := SwordFX.new()
	var heroes: Node = p.token.sprite.get_parent()
	effect.start(board, heroes.get_parent(), heroes, HeroMoves.path(p, from_step, to_step))
	await board.get_tree().create_timer(HERO_START / ArtifactFX.PACE + 0.35).timeout
	return effect
