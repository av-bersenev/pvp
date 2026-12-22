class_name SphereFX
extends RelicFX
# «Сфера безмолвия»: метка хода соперника уходит в сферу, поле на миг становится рисунком карандашом,
# метка перелетает к следующему игроку. foe — чей ход отменён.

var _paper: ColorRect
var _banner: Label

func _prepare() -> void:
	pace = [[0.0, 0.36], [0.35, 1.16], [0.75, 1.95], [1.35, 3.12], [1.9, 3.95], [2.4, 4.75]]
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	_paper = ColorRect.new()
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/pencil.gdshader")
	mat.set_shader_parameter("paper_map", load(path_of("paper.webp")))
	_paper.material = mat
	add_child(_paper)
	at(1.79, strike)
	at(1.9, func(): _banner = say(I18n.t("fx.turn_cancelled"), Vector2.ZERO, 1.0))

func _arc(a: Vector2, b: Vector2, u: float, h: float) -> Vector2:
	var p: float = smoothstep(0.0, 1.0, u)
	return a.lerp(b, p) - Vector2(0, sin(PI * p) * h)

func _s() -> float: # время без остановки на середине
	return time - 0.70 * smoothstep(1.92, 3.23, time)

func _tick() -> void:
	set_dim(0.4, 0.36, 0.8, 3.9, 4.6)
	var size: Vector2 = view_size()
	var u: float = size.x / 1000.0
	var s: float = _s()
	var radius: float = size.length() * 0.6 / u
	_paper.size = size * 1.02
	_paper.position = view_center() - _paper.size * 0.5
	_paper.visible = s > 1.16 and s < 3.2
	var mat: ShaderMaterial = _paper.material
	mat.set_shader_parameter("origin", Vector2(0.5, 0.5) + (_mid() - view_center()) / size)
	mat.set_shader_parameter("unit_scale", get_viewport_rect().size.x / 1000.0)
	mat.set_shader_parameter("front", lerpf(53.0, radius + 90.0, pow(clampf((s - 1.16) / 0.79, 0.0, 1.0), 1.36)))
	mat.set_shader_parameter("restore", lerpf(-85.0, radius + 100.0, pow(clampf((s - 2.435) / 0.765, 0.0, 1.0), 1.46)))
	mat.set_shader_parameter("strength", smoothstep(1.16, 1.285, s))
	if _banner != null:
		_banner.position = _mid() + Vector2(0, 330) * u - _banner.size * 0.5
		_banner.scale = Vector2.ONE * u * 2.0

func _mid() -> Vector2:
	return view_center() - Vector2(0, 90) * view_size().x / 1000.0

func paint_front(l: CanvasItem) -> void:
	var u: float = view_size().x / 1000.0
	var s: float = _s()
	var mid: Vector2 = _mid()
	seq(l, "orb", 0.36, 18.5, mid, 1.15 * u)
	one(l, "wave", mid, lerpf(53.0, 1200.0, pow(clampf((s - 1.16) / 0.79, 0.0, 1.0), 1.36)) / 469.0 * u, window(1.16, 1.34, 1.8, 1.96), s * 0.34)
	var out: bool = s >= 2.55
	var a: Vector2 = mid if out else foe_cell + HEAD
	var b: Vector2 = me_cell + HEAD if out else mid
	var t: float = clampf((s - 2.55) / 0.655, 0.0, 1.0) if out else clampf((s - 1.46) / 0.455, 0.0, 1.0)
	var glow: float = smoothstep(1.46, 1.57, s) * (1.0 - smoothstep(1.89, 1.985, s)) + smoothstep(2.56, 2.73, s) * (1.0 - smoothstep(3.195, 3.39, s))
	for j in range(36, 0, -1):
		var v: float = t - j * 0.012
		if v >= 0.0 and glow > 0.0:
			one(l, "trail", _arc(a, b, v, 110.0 * u), u * (1.0 - j / 37.0), glow * (1.0 - j / 37.0))
	var size_k: float = 1.0 - 0.74 * smoothstep(1.43, 1.88, s) + 0.74 * smoothstep(2.62, 3.21, s)
	one(l, "pointer", _arc(a, b, t, 110.0 * u), 0.8 * u * size_k, (1.0 - smoothstep(1.81, 1.93, s) + smoothstep(2.535, 2.69, s)) * (1.0 - ramp(4.3, 4.75)))
