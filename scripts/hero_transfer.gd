class_name HeroTransfer
extends Node2D
# Телепортация героя: фигура рассыпается на частицы и собирается из них на новом месте (модуль художника Transfer, 23.12.2026).
# Ребёнок спрайта героя, работает в пикселях его кадра. Частицы берутся из первого кадра покоя и запоминаются:
# чтение картинки из видеопамяти на телефоне медленное, поэтому оно бывает один раз на героя.

const SECONDS: float = 0.68 # одна половина: исчезновение или появление
const SAMPLES: int = 33
const FOCUS := Vector2(0, -0.32) # куда слетаются частицы, доля кадра от его середины

static var _cache: Dictionary = {} # картинка кадра -> {points, colors, delay, angle} без отражения

var _actor: AnimatedSprite2D
var _u: float = 0.0 # 0 — герой цел, 1 — полностью исчез
var _set: Dictionary = {}

func _init(actor: AnimatedSprite2D) -> void:
	_actor = actor
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

# Есть ли из чего сделать частицы (без видеокарты картинки не читаются)
func ready_for() -> bool:
	var tex: Texture2D = _actor.sprite_frames.get_frame_texture("idle", 0) if _actor.sprite_frames != null else null
	if tex == null:
		return false
	var key: String = "%s|%s" % [(tex as AtlasTexture).atlas.resource_path, (tex as AtlasTexture).region] if tex is AtlasTexture else tex.resource_path
	if not _cache.has(key):
		_cache[key] = _sample(tex)
	_set = _cache[key]
	return not _set.is_empty()

static func _sample(tex: Texture2D) -> Dictionary:
	var image: Image = tex.get_image()
	if image == null or image.is_empty() or (image.is_compressed() and image.decompress() != OK):
		return {}
	var out: Dictionary = {"points": PackedVector2Array(), "colors": PackedColorArray(), "delay": PackedFloat32Array(), "angle": PackedFloat32Array()}
	var dice := RandomNumberGenerator.new() # только рисунок: правила этими числами не пользуются
	dice.seed = 3334
	for i in SAMPLES:
		for j in SAMPLES:
			var uv: Vector2 = (Vector2(i, j) + Vector2(0.5, 0.5)) / float(SAMPLES)
			var color: Color = image.get_pixelv(Vector2i(Vector2(image.get_size()) * uv))
			if color.a < 0.5:
				continue
			out["points"].append(uv - Vector2(0.5, 0.5))
			out["colors"].append(color)
			out["delay"].append(dice.randf() * 0.22)
			out["angle"].append(dice.randf() * TAU)
	return out if not out["points"].is_empty() else {}

func leave() -> void:
	await _run(0.0, 1.0)

func arrive() -> void:
	await _run(1.0, 0.0)

func _run(from: float, to: float) -> void:
	_apply(from)
	var tw := create_tween()
	tw.tween_method(_apply, from, to, SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished

# Герой снова обычный, частиц нет
func reset() -> void:
	_apply(0.0)

func _apply(u: float) -> void:
	_u = u
	_actor.self_modulate.a = 1.0 - smoothstep(0.04, 0.49, u)
	queue_redraw()

func _draw() -> void:
	if _u <= 0.0 or _u >= 1.0 or _set.is_empty():
		return
	var frame: Vector2 = _actor.sprite_frames.get_frame_texture("idle", 0).get_size()
	var middle: Vector2 = _actor.offset + frame * 0.5 # спрайт героя не центрирован
	var unit: float = maxf(frame.x, frame.y) / 66.0
	var focus: Vector2 = middle + FOCUS * frame
	var flip := Vector2(-1.0 if _actor.flip_h else 1.0, 1.0)
	var side: Vector2 = Vector2.ONE * unit * 66.0 / SAMPLES
	var power: float = smoothstep(0.0, 0.20, _u)
	for k in _set["points"].size():
		var v: float = smoothstep(_set["delay"][k], _set["delay"][k] + 0.78, _u)
		var from: Vector2 = middle + _set["points"][k] * frame * flip
		var at: Vector2 = from.lerp(focus, v) + Vector2.from_angle(_set["angle"][k] + 5.0 * v) * 16.0 * unit * sin(v * PI)
		var color: Color = _set["colors"][k]
		if v >= 0.17:
			color = Color("#ffe090") if k % 6 == 0 else (Color.WHITE if k % 3 == 0 else Color("#79faff"))
		color.a *= power * (1.0 - smoothstep(0.78, 1.0, v))
		draw_rect(Rect2(at - side * 0.5, side), color)
