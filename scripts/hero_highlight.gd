class_name HeroHighlight
extends Node2D
# Подсветка героя цветом игрока: кольцо на земле и контур по силуэту текущего кадра (по модулю художника, папка 22.12.2026).
# У ходящего яркая и пульсирует, у второго приглушена; при смене хода сила плавно перетекает за FADE.
# Узел стоит на земле под ногами: кольцо не поднимается в прыжке и полёте, а контур — ребёнок спрайта и повторяет
# его позу, поворот и масштаб. Только рисунок: правила и записи партий от подсветки не зависят.

const RING := preload("res://assets/shaders/hero_ring.gdshader")
const OUTLINE := preload("res://assets/shaders/hero_outline.gdshader")
const FADE: float = 0.25 # с, переход свечения при смене хода
const PULSE_SPEED: float = 4.15
const RADIUS: float = 34.0 # горизонтальный радиус кольца в единицах мира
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
var _phase: float = 0.0
var _outline_amount: float = 1.0

func _init(sprite: AnimatedSprite2D) -> void:
	_sprite = sprite
	process_priority = 10 # после смены кадра: контур не отстаёт от героя
	_ring = _layer(RING)
	_ring.name = "Ring"
	_ring.size = Vector2(2.9, 0.87) * RADIUS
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
	_phase = fmod(_phase + delta * PULSE_SPEED, TAU)
	# гаснет сразу (чтобы не торчать из портала и дыма), возвращается плавно
	_outline_amount = 0.0 if not outline_on else (1.0 if instant else move_toward(_outline_amount, 1.0, delta / FADE))
	_ring.visible = ring_on
	for layer in [_ring, _line]:
		layer.material.set_shader_parameter("strength", strength)
		layer.material.set_shader_parameter("team", team)
	_ring.material.set_shader_parameter("phase", _phase)
	_line.material.set_shader_parameter("enabled_amount", _outline_amount)
	_sync_frame()

# Контур берёт тот же кадр того же листа, что и спрайт
func _sync_frame() -> void:
	var sf: SpriteFrames = _sprite.sprite_frames
	var at: AtlasTexture = null
	if _outline_amount > 0.0 and sf != null and sf.has_animation(_sprite.animation) and _sprite.frame < sf.get_frame_count(_sprite.animation):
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
