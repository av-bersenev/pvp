class_name ArtifactFX
extends Node2D
# Общая основа эффектов артефактов (только картинка и звук: фишки двигает поле, правила не меняются).
# Затемнение поля, два слоя (под героями и над ними), расписание событий, звуки и уборка за собой.
# Размеры и времена берутся из инструкций художника (PvP_Artifacts_Guide_0N): «px» — пиксели ролика-образца,
# где диаметр клетки 136, а рост героя 217.

signal finished
signal ticked # каждый кадр и в самом конце: на нём ждёт until()

const CELL_D: float = 47.0 # диаметр кружка клетки в мире
const DEMO_D: float = 136.0
const K: float = CELL_D / DEMO_D # px образца → мир: всё, что привязано к клеткам
const HERO_K: float = 93.0 / 217.0 # px образца → мир: всё, что должно сойтись с фигурой героя
const BODY := Vector2(0, -36) # середина корпуса героя от центра клетки
const HEAD := Vector2(0, -92) # над головой
const DIM_COLOR := Color("#060B1E")
const PACE: float = 0.85 # показы идут медленнее, чем у художника (список 23.12.2026)
const MAX_STEP: float = 0.1 # подлагивание (загрузка листов) не должно проматывать сцену

var done: bool = false
var time: float = 0.0
var duration: float = 1.0
var tempo: float = PACE # скорость именно этого показа; ставится до первых вспышек
var effect_id: String = ""
var back: Node2D # слой под героями
var dim: Polygon2D
var _host: Node
var _events: Array = [] # [{t, call}]

func _enter_tree() -> void:
	add_to_group("artifact_show") # крупные фразы ждут конца показа (BoardShows.on_stage)

# host — поле (переживает эффект и играет звуки); heroes — узел героев: затемнение и задний слой кладутся под него
func setup(host: Node, heroes: Node, id: String) -> void:
	_host = host
	effect_id = id
	var parent: Node = heroes.get_parent()
	dim = Polygon2D.new()
	dim.name = "FxDim"
	dim.polygon = PackedVector2Array([Vector2(-3000, -3000), Vector2(4000, -3000), Vector2(4000, 5000), Vector2(-3000, 5000)])
	dim.color = Color(DIM_COLOR, 0.0)
	parent.add_child(dim)
	parent.move_child(dim, heroes.get_index())
	back = Node2D.new()
	back.name = "FxBack"
	parent.add_child(back)
	parent.move_child(back, heroes.get_index())
	parent.add_child(self)

func at(t: float, what: Callable) -> void:
	var i: int = 0
	while i < _events.size() and _events[i]["t"] <= t:
		i += 1
	_events.insert(i, {"t": t, "call": what})

func sound_at(t: float, sound: String) -> void:
	at(t, _sound.bind(sound))

func _sound(sound: String) -> void:
	Sfx.play(_host, effect_id, sound)

# Дождаться момента эффекта (поле начинает двигать героя по расписанию). Конец эффекта тоже отпускает:
# ждать кадров дерева нельзя — эффект может удалиться в том же кадре, и ожидание не вернулось бы.
# Отработавший эффект уже удалён, поэтому после других await проверяйте is_instance_valid.
func until(t: float) -> void:
	while not done and time < t:
		await ticked

func wait_end() -> void:
	if not done:
		await finished

func _process(delta: float) -> void:
	if done:
		return
	time += minf(delta, MAX_STEP) * tempo
	while not _events.is_empty() and time >= _events[0]["t"]:
		_events.pop_front()["call"].call()
	_tick()
	if time >= duration:
		stop()
	else:
		ticked.emit()

# Переопределяется эффектом: положение всех частей в момент time
func _tick() -> void:
	pass

# Переопределяется эффектом: вернуть героя в обычный вид
func _cleanup() -> void:
	pass

# Убрать все временные узлы. Повторный вызов ничего не делает
func stop() -> void:
	if done:
		return
	done = true
	_cleanup()
	if is_instance_valid(dim):
		dim.queue_free()
	if is_instance_valid(back):
		back.queue_free()
	ticked.emit()
	finished.emit()
	queue_free()

# Эффект может уйти вместе с полем (выход в меню): временные узлы и вид героя не должны остаться
func _exit_tree() -> void:
	if not done:
		done = true
		_cleanup()
		ticked.emit()
		finished.emit()

# 0 → 1 между моментами from и to
func ramp(from: float, to: float) -> float:
	return smoothstep(from, to, time)

# Появиться между a и b, держаться, погаснуть между c и d
func window(a: float, b: float, c: float, d: float) -> float:
	return ramp(a, b) * (1.0 - ramp(c, d))

func set_dim(peak: float, a: float, b: float, c: float, d: float) -> void:
	dim.color = Color(DIM_COLOR, peak * window(a, b, c, d))

func path_of(file: String) -> String:
	return "res://assets/art/fx/%s/%s" % [effect_id, file]

# Картинка с опорной точкой. size — ширина оригинала художника, pivot — в его пикселях, scale_k — мир на пиксель:
# листы в проекте ужаты (tools/shrink_fx.gd), пересчёт делается здесь.
func sprite(parent: Node, file: String, width: float, pivot: Vector2, scale_k: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load(path_of(file))
	var shrink: float = s.texture.get_width() / width
	s.centered = false
	s.offset = -pivot * shrink
	s.scale = Vector2.ONE * (scale_k / shrink)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.set_meta("base_scale", s.scale.x)
	parent.add_child(s)
	return s

# Покадровый лист(ы) 4×3 по count кадров всего, проиграть один раз за seconds и убрать
func burst(parent: Node, files: Array, count: int, frame: Vector2, pivot: Vector2, scale_k: float, seconds: float, at_pos: Vector2) -> AnimatedSprite2D:
	var frames := SpriteFrames.new()
	frames.set_animation_loop("default", false)
	frames.set_animation_speed("default", count / seconds * tempo)
	var shrink: float = 1.0
	var left: int = count
	for file in files:
		var sheet: Texture2D = load(path_of(file))
		shrink = sheet.get_width() / (frame.x * 4.0)
		var size: Vector2 = frame * shrink
		for i in mini(left, 12):
			var cut := AtlasTexture.new()
			cut.atlas = sheet
			cut.region = Rect2(Vector2(i % 4, i / 4) * size, size)
			cut.filter_clip = true
			frames.add_frame("default", cut)
		left -= 12
	var s := AnimatedSprite2D.new()
	s.sprite_frames = frames
	s.centered = false
	s.offset = -pivot * shrink
	s.scale = Vector2.ONE * (scale_k / shrink)
	s.position = at_pos
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(s)
	s.animation_finished.connect(s.queue_free)
	s.play("default")
	return s

# Крупная надпись над полем («+2», «БЛОК»)
func label(text: String, at_pos: Vector2, color: Color = UITheme.GOLD_LIGHT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UITheme.bold_font())
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", UITheme.OUTLINE)
	l.add_theme_constant_override("outline_size", 9)
	l.size = Vector2(240, 44)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = at_pos - Vector2(120, 22)
	add_child(l)
	return l

static func signed(n: int) -> String:
	return "+%d" % n if n > 0 else "−%d" % absi(n)
