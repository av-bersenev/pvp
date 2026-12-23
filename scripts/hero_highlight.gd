class_name HeroHighlight
extends Node2D
# Подсветка героя, чей сейчас ход, цветом игрока: столб света с искрами, кольцо на земле и контур по силуэту текущего кадра
# (модуль художника BeamKit v3, папка 23.12.2026). У второго игрока подсветки нет; при смене хода свет перетекает за FADE.
# Узел стоит на земле под ногами: кольцо не поднимается в прыжке и полёте, а контур — ребёнок спрайта и повторяет
# его позу, поворот и масштаб. Только рисунок: правила и записи партий от подсветки не зависят.

const RING := preload("res://assets/shaders/hero_ring.gdshader")
const OUTLINE := preload("res://assets/shaders/hero_outline.gdshader")
const BEAM := preload("res://assets/shaders/hero_beam.gdshader")
const FADE: float = 0.7 # с, переход свечения при смене хода
const LOOP: float = 8.0 # с, общий круг искр и пульса
const BEAM_HEIGHT: float = 6.46 # высота столба в радиусах кольца
const BEAM_OPACITY: float = 0.33
const SPARKS: int = 24
const RADIUS: float = 41.5 # горизонтальный радиус кольца в единицах мира
const PAD: float = 0.08 # поле вокруг кадра под контур, доля кадра

var team: Color = Color.WHITE
var active: bool = false
var instant: bool = false # без плавного перехода (быстрый режим)
var ring_on: bool = true
var outline_on: bool = true
var strength: float = 0.0 # 0 — ждёт, 1 — его ход

var _sprite: AnimatedSprite2D
var _ring: ColorRect
var _line: ColorRect
var _beam: ColorRect
var _clock: float = 0.0
var _beam_amount: float = 1.0 # столб и кольцо гаснут, пока героя нет на клетке
var _outline_amount: float = 1.0

func _init(sprite: AnimatedSprite2D) -> void:
	_sprite = sprite
	process_priority = 10 # после смены кадра: контур не отстаёт от героя
	_beam = _layer(BEAM)
	_beam.name = "Beam"
	_beam.show_behind_parent = true
	_beam.size = Vector2(284.0 / 96.0, BEAM_HEIGHT) * RADIUS
	_beam.position = -_beam.size * Vector2(0.5, 1.0)
	_beam.material.set_shader_parameter("opacity", BEAM_OPACITY)
	add_child(_beam)
	_ring = _layer(RING)
	_ring.name = "Ring"
	_ring.size = Vector2(280.0, 84.0) * RADIUS / 96.0
	_ring.position = -_ring.size * 0.5
	add_child(_ring)
	_line = _layer(OUTLINE)
	_line.name = "Outline"
	_line.show_behind_parent = true
	sprite.add_child(_line)

func _layer(shader: Shader) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	rect.material = mat
	return rect

func _process(delta: float) -> void:
	var goal: float = 1.0 if active else 0.0
	strength = goal if instant else move_toward(strength, goal, delta / FADE)
	_clock = fmod(_clock + delta, LOOP)
	# гаснет сразу (чтобы не торчать из портала и дыма), возвращается плавно
	_outline_amount = 0.0 if not outline_on else (1.0 if instant else move_toward(_outline_amount, 1.0, delta / FADE))
	_beam_amount = 0.0 if not ring_on else (1.0 if instant else move_toward(_beam_amount, 1.0, delta / FADE))
	var power: float = smoothstep(0.0, 1.0, strength)
	for layer in [_beam, _ring]:
		layer.visible = power * _beam_amount > 0.0
		layer.material.set_shader_parameter("strength", power * _beam_amount)
		layer.material.set_shader_parameter("phase", _clock * PI * 0.75)
	_line.material.set_shader_parameter("strength", power * _outline_amount)
	for layer in [_beam, _ring, _line]:
		layer.material.set_shader_parameter("team", team)
	queue_redraw()
	_sync_frame()

# Искры поднимаются внутри столба
func _draw() -> void:
	var power: float = smoothstep(0.0, 1.0, strength) * _beam_amount
	if power <= 0.0 or instant:
		return
	var k: float = RADIUS / 96.0
	var ice := Color("#fff1c1") if team.r > team.b else Color("#deffff")
	for j in SPARKS:
		var u: float = fmod(j * 0.618 + _clock * (1.0 if j % 2 else 2.0) / LOOP, 1.0)
		var x: float = sin(j * 23.0) * (91.0 - 46.0 * u) + 5.0 * sin(_clock * TAU / 4.0 + j)
		var at := Vector2(x, -u * 444.0) * k
		var a: float = power * sin(u * PI) * 0.82
		draw_circle(at, 5.0 * k, Color(team, a * 0.26))
		draw_circle(at, 1.85 * k, Color(ice, a))

# Контур берёт тот же кадр того же листа, что и спрайт
func _sync_frame() -> void:
	var sf: SpriteFrames = _sprite.sprite_frames
	var at: AtlasTexture = null
	if _outline_amount > 0.0 and strength > 0.0 and sf != null and sf.has_animation(_sprite.animation) and _sprite.frame < sf.get_frame_count(_sprite.animation):
		at = sf.get_frame_texture(_sprite.animation, _sprite.frame) as AtlasTexture
	_line.visible = at != null and at.atlas != null
	if not _line.visible:
		return
	var sheet: Vector2 = at.atlas.get_size()
	var border: Vector2 = at.region.size * PAD
	_line.position = _sprite.offset - border # спрайт героя не центрирован
	_line.size = at.region.size + border * 2.0
	var mat := _line.material as ShaderMaterial
	mat.set_shader_parameter("hero_tex", at.atlas)
	mat.set_shader_parameter("crop", Vector4(at.region.position.x / sheet.x, at.region.position.y / sheet.y, at.region.size.x / sheet.x, at.region.size.y / sheet.y))
	mat.set_shader_parameter("flip_axes", Vector2(float(_sprite.flip_h), float(_sprite.flip_v)))
	mat.set_shader_parameter("pad", Vector2(PAD, PAD))
