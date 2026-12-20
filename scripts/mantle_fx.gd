class_name MantleFX
extends ArtifactFX
# «Мантия фортуны»: мантия над полем подтверждает выбранную грань (PvP_Artifacts_Guide_06).
# Сам выбор делается раньше, в обычной панели выбора; эффект играет только если артефакт не отменили.

const PICK: float = 0.5 # «нажатие»: от него отсчитываются подъём грани и искры
const MANTLE_SIZE := Vector2(365, 440)
const GEM := Vector2(234, 233)

var value: int = 1
var _center: Vector2
var _u: float = 1.0 # мир на пиксель образца
var _mantle: Sprite2D
var _face: Sprite2D
var _rings: Array = [] # [{node, speed}]
var _pips: Array[Vector2] = []

# center — середина видимого поля, width — его ширина в мире
func start(host: Node, heroes: Node, center: Vector2, width: float, chosen: int) -> void:
	setup(host, heroes, "fortune_mantle")
	value = chosen
	_center = center
	_u = width / 720.0
	duration = PICK + 2.74
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path_of("timeline.json")))
	for pip in data["choices"][value - 1]["pips_from_center_px"]:
		_pips.append(Vector2(pip[0], pip[1]))

	for spec in [["fx/base.png", 600.0, 0.0], ["fx/points.png", 448.0, 0.28], ["fx/arcs.png", 448.0, 0.60], ["fx/sigil.png", 448.0, -0.38]]:
		var half: float = spec[1] / 2.0
		var ring: Sprite2D = sprite(self, spec[0], spec[1], Vector2(half, half), _u * 0.75)
		_rings.append({"node": ring, "speed": spec[2]})
	_mantle = sprite(self, "art/mantle.png", MANTLE_SIZE.x, MANTLE_SIZE / 2.0, _u)
	_face = sprite(self, "art/face_%d.png" % value, 256.0, Vector2(128, 128), _u)

	sound_at(0.02, "summon")
	sound_at(0.28, "aura")
	sound_at(PICK, "select")
	sound_at(PICK + 0.06, "chime")
	sound_at(PICK + 0.14, "focus")
	for i in _pips.size():
		var t: float = PICK + 0.36 + 0.083 * i
		at(t, _spark.bind(i))
		sound_at(t + 0.41, "pip_%d" % (i + 1))
	sound_at(PICK + 1.215, "confirm")
	at(PICK + 1.215, func(): burst(self, ["fx/confirm_4x3.png"], 12, Vector2(512, 512), Vector2(256, 256), _u * 0.75, 0.59, _face.position))
	sound_at(PICK + 1.71, "fade")
	_tick()

func _face_center() -> Vector2:
	return _center + Vector2(140, -10) * _u

func _spark(i: int) -> void:
	var spark: Sprite2D = sprite(self, "fx/star.png", 64.0, Vector2(32, 32), _u * 0.8)
	spark.self_modulate = Color("#FFDA65")
	var gem: Vector2 = _mantle.position + (GEM - MANTLE_SIZE / 2.0) * _u * (332.0 / MANTLE_SIZE.y)
	spark.position = gem
	var goal: Vector2 = _face_center() + _pips[i] * _u * (196.0 / 200.0)
	var tw := spark.create_tween()
	tw.tween_property(spark, "position", goal, 0.41).set_trans(Tween.TRANS_SINE)
	tw.tween_property(spark, "modulate:a", 0.0, 0.25)
	tw.tween_callback(spark.queue_free)

func _tick() -> void:
	set_dim(0.61, 0.0, 0.43, PICK + 1.76, PICK + 2.48)

	var appear: float = ramp(0.0, 0.43)
	var aside: float = ramp(PICK, PICK + 0.79)
	var out: float = 1.0 - ramp(PICK + 1.44, PICK + 1.9)
	_mantle.position = _center + Vector2(-140.0 * aside, -10.0 + sin(time * 2.6) * 6.0) * _u
	_mantle.scale = Vector2.ONE * float(_mantle.get_meta("base_scale")) * lerpf(96.0, 332.0, appear) / MANTLE_SIZE.y
	_mantle.modulate.a = appear * out
	for ring in _rings:
		var node: Sprite2D = ring["node"]
		node.position = _mantle.position
		node.rotation = time * ring["speed"]
		node.modulate.a = appear * out * 0.9

	var rise: float = ramp(PICK, PICK + 0.79)
	var from: Vector2 = _center + Vector2(0, 230) * _u
	_face.position = from.lerp(_face_center(), rise) + Vector2(60.0 * sin(rise * PI), 0) * _u
	_face.scale = Vector2.ONE * float(_face.get_meta("base_scale")) * lerpf(93.0, 196.0, rise) / 200.0
	_face.modulate.a = ramp(PICK, PICK + 0.1) * (1.0 - ramp(PICK + 1.9, PICK + 2.74))
