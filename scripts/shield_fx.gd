class_name ShieldFX
extends ArtifactFX
# «Щит героя»: щит и золотое поле встают со стороны атаки, удар разбивается о поле (PvP_Artifacts_Guide_03).
# С with_arrow перехватывает стрелу; без неё (чудище, способность, другой артефакт) — только вспышка на поле.

const CONTACT: float = 1.067
const LATE: float = 0.6 # со стрелой: щит встаёт, когда выстрел уже сделан

var _center: Vector2 # середина корпуса защищаемого
var _side: float = 1.0 # +1 — атака справа
var _fit: float = 1.0 # на малой дистанции группа уменьшается
var _from: Vector2 # откуда летит стрела
var _shield: Sprite2D
var _arrow: Sprite2D
var _trail: Line2D
var _with_arrow: bool = false
var _late: float = 0.0

# victim, source — центры клеток защищаемого и источника атаки
func start(host: Node, heroes: Node, victim: Vector2, source: Vector2, with_arrow: bool) -> void:
	setup(host, heroes, "hero_shield")
	_with_arrow = with_arrow
	_late = LATE if with_arrow else 0.0
	duration = 3.2 + _late
	_center = victim + BODY
	_side = 1.0 if source.x >= victim.x else -1.0
	var gap: float = victim.distance_to(source)
	_fit = 1.0 if gap < 1.0 else clampf(gap / (277.5 * HERO_K), 0.6, 1.0)

	if _with_arrow:
		_from = _center + Vector2(_side * clampf(gap, 277.5 * HERO_K * _fit + CELL_D, CELL_D * 5.0), 0)
		_trail = Line2D.new()
		_trail.texture = load(path_of("fx/trail.png"))
		_trail.texture_mode = Line2D.LINE_TEXTURE_STRETCH
		_trail.width = CELL_D * 0.4
		add_child(_trail)
		_arrow = sprite(self, "art/arrow.png", 375.0, Vector2(352, 49), 0.627 * K * 1.2)
		_arrow.rotation = Vector2(-_side, 0).angle() + deg_to_rad(45.3)

	_shield = sprite(self, "art/shield.png", 333.0, Vector2(162, 177), HERO_K)

	sound_at(0.03 + _late, "summon")
	sound_at(0.432 + _late, "raise")
	sound_at(0.6 + _late, "field")
	at(0.61 + _late, _field)
	at(0.74 + _late, _glint)
	sound_at(CONTACT + _late, "block")
	at(CONTACT + _late, _impact)
	if _with_arrow:
		sound_at(0.18, "pull")
		sound_at(0.865, "release")
		sound_at(1.098 + _late, "shards")
	at(1.41 + _late, _announce)
	sound_at(1.45 + _late, "success")
	sound_at(2.07 + _late, "fade")
	_tick()

func _contact() -> Vector2:
	return _center + Vector2(_side * 277.5 * HERO_K * _fit, 0)

# Листы поля и удара нарисованы под атаку справа: слева группа отражается
func _mirrored(node: Node2D) -> void:
	node.scale.x *= _side

func _field() -> void:
	_mirrored(burst(self, ["fx/field_1.png", "fx/field_2.png", "fx/field_3.png"], 36,
		Vector2(384, 640), Vector2(280, 320), HERO_K * _fit, 1.75, _contact()))

func _glint() -> void:
	var glint: Sprite2D = sprite(self, "fx/bloom.png", 180.0, Vector2(90, 90), HERO_K)
	glint.self_modulate = Color("#FFBC34")
	glint.position = _shield.position
	var tw := glint.create_tween()
	tw.tween_property(glint, "modulate:a", 0.0, 0.35)
	tw.tween_callback(glint.queue_free)

func _impact() -> void:
	if _with_arrow:
		_mirrored(burst(self, ["fx/impact_1.png", "fx/impact_2.png"], 24,
			Vector2(512, 512), Vector2(174, 211), 1.316 * HERO_K * _fit, 1.1, _contact()))
		return
	var flash: Sprite2D = sprite(self, "fx/bloom.png", 180.0, Vector2(90, 90), HERO_K * 2.0 * _fit)
	flash.self_modulate = Color("#FFBC34")
	flash.position = _contact()
	var tw := flash.create_tween()
	tw.tween_property(flash, "modulate:a", 0.0, 0.5)
	tw.tween_callback(flash.queue_free)

func _announce() -> void:
	var text: Label = label(I18n.t("fx.block"), _center + Vector2(0, -78))
	var tw := text.create_tween()
	tw.tween_interval(1.25)
	tw.tween_property(text, "modulate:a", 0.0, 0.3)

func _tick() -> void:
	set_dim(0.61, 0.0, 0.29, 2.14 + _late, 2.95 + _late)

	var hit: float = CONTACT + _late
	var up: float = ramp(0.43 + _late, 0.74 + _late)
	var recoil: float = window(hit, hit + 0.05, hit + 0.05, hit + 0.3) * 17.0
	var down: float = ramp(2.07 + _late, 2.48 + _late)
	var x: float = (147.5 * _fit - recoil) * HERO_K * _side
	_shield.position = _center + Vector2(x, 119.0 * HERO_K * (1.0 - up + down * 0.5))
	_shield.scale = Vector2.ONE * float(_shield.get_meta("base_scale")) * lerpf(0.24, 0.66, up) * _fit
	_shield.modulate.a = up * (1.0 - down)

	if _with_arrow:
		var tip: Vector2 = _from + Vector2(_side * 112.0 * K * ramp(0.18, 0.67), 0)
		var flight: float = clampf((time - 0.867) / (hit - 0.867), 0.0, 1.0)
		_arrow.position = tip.lerp(_contact(), flight)
		_arrow.modulate.a = window(0.0, 0.22, hit, hit + 0.16)
		if flight > 0.0:
			_trail.points = PackedVector2Array([tip, _arrow.position])
		_trail.modulate.a = 1.0 - ramp(hit, hit + 0.16)
