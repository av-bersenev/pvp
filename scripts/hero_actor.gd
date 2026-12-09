class_name HeroActor
extends Node2D
# Живой герой на поле. Точка (0, 0) — центр клетки. Два режима отрисовки:
#  • покадровый: AnimatedSprite2D из листов assets/art/characters/hero_<id>_{idle,run,action,hit}.png
#    (кадр 256×256, ступни на 90% высоты кадра ставятся в (0, 0));
#  • fallback: круглый медальон с портретом героя (на драфте — старая фишка) в цветном кольце игрока.
# В обоих режимах работают дыхание, бег, действие, удар, ауры статусов и эффекты портала/телепорта.
# fast_mode (headless, автотест) — все await-анимации возвращаются сразу.

const MEDAL_R: float = 23.0 # радиус медальона (диаметр ~46 px)
const MEDAL_Y: float = -12.0 # центр медальона над центром клетки
const SPRITE_SCALE: float = 0.32 # 256 px кадра → ~80 px героя на карте
const GOLD := Color("#F9D87E")
const CIRCLE_SHADER: String = """
shader_type canvas_item;
void fragment() {
	COLOR = texture(TEXTURE, UV);
	COLOR.a *= smoothstep(0.5, 0.485, length(UV - vec2(0.5)));
}
"""

enum State { IDLE, RUN, ACTION, HIT }

var hero_id: String = ""
var player_color: Color = Color.WHITE
var fast_mode: bool = false
var facing_left: bool = false
var is_active: bool = false
var has_shield: bool = false
var is_stunned: bool = false
var has_guard: bool = false
var has_shadow: bool = false
var state: int = State.IDLE

var _body: Node2D # дыхание, прыжки, поворот при портале
var _medal: Sprite2D
var _anim: AnimatedSprite2D
var _over: Node2D # ауры и вспышки поверх героя
var _time: float = 0.0
var _pair_scale: float = 1.0
var _pair_scale_target: float = 1.0
var _pair_shift: Vector2 = Vector2.ZERO
var _pair_shift_target: Vector2 = Vector2.ZERO
var _oneshot: Tween
var _hold_hit: bool = false
var _flash_color: Color = Color.WHITE
var _flash_r: float = 0.0
var _flash_a: float = 0.0
var _flash_t: Tween

class Over extends Node2D:
	var actor: HeroActor
	func _draw() -> void:
		if actor != null:
			actor._draw_over(self)

func _init() -> void:
	_body = Node2D.new()
	_body.name = "Body"
	add_child(_body)
	_medal = Sprite2D.new()
	_medal.name = "Medal"
	_medal.position = Vector2(0, MEDAL_Y)
	_medal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CIRCLE_SHADER
	mat.shader = sh
	_medal.material = mat
	_body.add_child(_medal)
	_anim = AnimatedSprite2D.new()
	_anim.name = "Sprite"
	_anim.centered = false
	_anim.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	_anim.position = Vector2(-ArtAssets.FRAME_SIZE / 2.0, -ArtAssets.FRAME_SIZE * 0.9) * SPRITE_SCALE
	_anim.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_anim.visible = false
	_anim.animation_finished.connect(_on_anim_finished)
	_body.add_child(_anim)
	_over = Over.new()
	(_over as Over).actor = self
	_over.name = "Over"
	add_child(_over)

# hero_id пуст — герой ещё не выбран (драфт): рисуется фишка игрока
func configure(p_hero_id: String, p_color: Color, fallback_token: Texture2D) -> void:
	hero_id = p_hero_id
	player_color = p_color
	var frames: SpriteFrames = ArtAssets.hero_frames(hero_id) if not hero_id.is_empty() else null
	if frames != null:
		_anim.sprite_frames = frames
		_anim.visible = true
		_medal.visible = false
		_anim.play("idle")
		_anim.flip_h = facing_left
	else:
		_anim.visible = false
		_anim.sprite_frames = null
		_medal.visible = true
		var portrait: Texture2D = ArtAssets.hero_portrait(hero_id) if not hero_id.is_empty() else null
		var tex: Texture2D = portrait if portrait != null else fallback_token
		_medal.texture = tex
		if tex != null:
			_medal.scale = Vector2.ONE * (MEDAL_R * 2.0 / maxf(tex.get_width(), tex.get_height()))
		_medal.material.shader.code = CIRCLE_SHADER if portrait != null else "shader_type canvas_item;"
	state = State.IDLE
	queue_redraw()

func uses_sprites() -> bool:
	return _anim.visible

func shows_portrait() -> bool:
	return _medal.visible and _medal.texture != null and ArtAssets.hero_portrait(hero_id) == _medal.texture

func set_facing(left: bool) -> void:
	facing_left = left
	_anim.flip_h = left

func set_statuses(shield: bool, stunned: bool, guard: bool, shadow: bool, active: bool) -> void:
	has_shield = shield
	has_guard = guard
	has_shadow = shadow
	is_active = active
	if stunned != is_stunned:
		is_stunned = stunned
		if not stunned and _hold_hit:
			_hold_hit = false
			play_idle()
	queue_redraw()
	_over.queue_redraw()

# Двое на одной клетке: сдвиг, множитель размера; instant — без плавного перехода
func set_pair_offset(shift: Vector2, scale_mul: float, instant: bool) -> void:
	_pair_shift_target = shift
	_pair_scale_target = scale_mul
	if instant:
		_pair_shift = shift
		_pair_scale = scale_mul
		_apply_body()

func pair_scale() -> float:
	return _pair_scale

func play_idle() -> void:
	_kill_oneshot()
	state = State.IDLE
	_hold_hit = false
	if uses_sprites() and _anim.sprite_frames.has_animation("idle"):
		_anim.play("idle")

func play_run() -> void:
	_kill_oneshot()
	state = State.RUN
	if uses_sprites() and _anim.sprite_frames.has_animation("run"):
		_anim.play("run")

func play_action() -> void:
	_kill_oneshot()
	state = State.ACTION
	if uses_sprites() and _anim.sprite_frames.has_animation("action"):
		_anim.play("action")
	elif not fast_mode:
		_oneshot = create_tween()
		_oneshot.tween_property(_body, "scale", Vector2(1.25, 0.8), 0.08)
		_oneshot.tween_property(_body, "position:y", -16.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_oneshot.parallel().tween_property(_body, "scale", Vector2(0.88, 1.2), 0.12)
		_oneshot.tween_property(_body, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_oneshot.parallel().tween_property(_body, "scale", Vector2.ONE, 0.14)
		_oneshot.finished.connect(func(): if state == State.ACTION: state = State.IDLE)
		return
	if fast_mode:
		state = State.IDLE

func play_hit(keep_stunned: bool = false) -> void:
	_kill_oneshot()
	state = State.HIT
	_hold_hit = keep_stunned
	if uses_sprites() and _anim.sprite_frames.has_animation("hit"):
		_anim.play("hit")
		return
	if fast_mode:
		state = State.IDLE
		return
	_oneshot = create_tween()
	for i in 3:
		_oneshot.tween_property(_body, "position:x", 5.0 * (-1 if i % 2 else 1), 0.04)
	_oneshot.tween_property(_body, "position:x", 0.0, 0.05)
	_oneshot.finished.connect(func(): if state == State.HIT: state = State.IDLE)

# Короткий прыжок на очередной клетке (вызывается на каждом шаге бега)
func step_hop(duration: float = 0.16) -> void:
	if fast_mode or uses_sprites():
		return
	var tw := create_tween()
	tw.tween_property(_body, "position:y", -9.0, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body, "position:y", 0.0, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

# Вспышка-круг на герое (поглощение, портал, дымок)
func flash(color: Color, radius: float = 34.0, duration: float = 0.35) -> void:
	if fast_mode:
		return
	if _flash_t != null and _flash_t.is_valid():
		_flash_t.kill()
	_flash_color = color
	_flash_r = radius * 0.4
	_flash_a = 0.9
	_flash_t = create_tween()
	_flash_t.tween_method(func(v: float):
		_flash_r = lerpf(radius * 0.4, radius * 1.3, v)
		_flash_a = 0.9 * (1.0 - v)
		_over.queue_redraw(), 0.0, 1.0, duration)

func play_portal_out(portal_pos: Vector2 = Vector2.ZERO) -> void:
	if fast_mode:
		return
	flash(Color("#5FE8D6"), 46.0, 0.55)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_body, "rotation", TAU * 2.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_body, "scale", Vector2(0.05, 0.05), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	_body.rotation = 0.0

func play_portal_in(portal_pos: Vector2 = Vector2.ZERO) -> void:
	if fast_mode:
		_body.scale = Vector2.ONE
		return
	_body.scale = Vector2(0.05, 0.05)
	flash(Color("#5FE8D6"), 50.0, 0.5)
	var tw := create_tween()
	tw.tween_property(_body, "scale", Vector2(1.2, 1.2), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_body, "position:y", -22.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body, "scale", Vector2.ONE, 0.18)
	tw.parallel().tween_property(_body, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await tw.finished

func play_teleport_out() -> void:
	if fast_mode:
		return
	flash(Color("#E9DFFF"), 34.0, 0.25)
	var tw := create_tween()
	tw.tween_property(_body, "scale", Vector2(0.1, 1.4), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished

func play_teleport_in() -> void:
	if fast_mode:
		_body.scale = Vector2.ONE
		return
	_body.scale = Vector2(0.1, 1.4)
	flash(Color("#E9DFFF"), 34.0, 0.3)
	var tw := create_tween()
	tw.tween_property(_body, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished

func reset_pose() -> void:
	_kill_oneshot()
	_body.position = Vector2.ZERO
	_body.rotation = 0.0
	_body.scale = Vector2.ONE

func _kill_oneshot() -> void:
	if _oneshot != null and _oneshot.is_valid():
		_oneshot.kill()
	_body.position = Vector2.ZERO
	_body.scale = Vector2.ONE

func _on_anim_finished() -> void:
	if state == State.HIT and _hold_hit and is_stunned:
		return # поза оглушения: остаёмся на последнем кадре hit
	if state in [State.ACTION, State.HIT]:
		play_idle()

func _process(delta: float) -> void:
	_time += delta
	var w: float = 1.0 if fast_mode else minf(delta * 12.0, 1.0)
	_pair_scale = lerpf(_pair_scale, _pair_scale_target, w)
	_pair_shift = _pair_shift.lerp(_pair_shift_target, w)
	_apply_body()
	if state == State.IDLE and not fast_mode and (_oneshot == null or not _oneshot.is_running()):
		var k: float = sin(_time * 2.4) * 0.02 # дыхание
		_body.scale = Vector2(1.0 - k, 1.0 + k)
		_body.position.y = 0.0
	elif state == State.RUN and not uses_sprites() and not fast_mode:
		var b: float = absf(sin(_time * 14.0))
		_body.scale = Vector2(1.0 + 0.06 * (1.0 - b), 1.0 - 0.06 * (1.0 - b))
	if is_active or is_stunned or has_shield or has_guard or has_shadow or _flash_a > 0.0:
		queue_redraw()
		_over.queue_redraw()

func _apply_body() -> void:
	# масштаб пары накладывается на сам узел; сдвиг пары учитывает center()
	scale = Vector2(_pair_scale, _pair_scale)

func center() -> Vector2:
	return global_position + _pair_shift * _pair_scale

# --- отрисовка ---
func _draw() -> void:
	# тень и кольцо принадлежности игроку на земле
	_draw_ellipse(Vector2(0, 8), Vector2(26, 10), Color(0, 0, 0, 0.35), true)
	_draw_ellipse(Vector2(0, 8), Vector2(23, 8), Color(0.02, 0.03, 0.08, 0.75), false, 5.0)
	_draw_ellipse(Vector2(0, 8), Vector2(23, 8), player_color, false, 3.0)
	if is_active:
		var pulse: float = 0.5 + 0.5 * sin(_time * 4.0)
		_draw_ellipse(Vector2(0, 8), Vector2(30 + 3 * pulse, 12 + 1.5 * pulse), Color(GOLD, 0.55 + 0.4 * pulse), false, 2.5)
	if not uses_sprites() and _medal.visible:
		# окантовка медальона цветом игрока
		draw_arc(Vector2(0, MEDAL_Y), MEDAL_R + 1.5, 0.0, TAU, 40, Color(0.02, 0.03, 0.08), 5.0, true)
		draw_arc(Vector2(0, MEDAL_Y), MEDAL_R + 1.5, 0.0, TAU, 40, player_color, 3.0, true)

func _draw_ellipse(c: Vector2, r: Vector2, color: Color, filled: bool, width: float = 2.0) -> void:
	var pts := PackedVector2Array()
	for i in 33:
		var a: float = TAU * i / 32.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	if filled:
		draw_colored_polygon(pts, color)
	else:
		draw_polyline(pts, color, width, true)

func _draw_over(o: Node2D) -> void:
	var c := Vector2(0, MEDAL_Y if not uses_sprites() else -36.0)
	if has_shadow:
		for i in 4:
			var a: float = _time * 1.3 + i * 1.6
			o.draw_circle(c + Vector2(cos(a), sin(a * 0.8)) * 14.0, 14.0, Color(0.25, 0.12, 0.4, 0.28))
	if has_shield:
		o.draw_circle(c, 34.0, Color(0.3, 0.6, 1.0, 0.2))
		o.draw_arc(c, 34.0, 0.0, TAU, 48, Color(0.55, 0.8, 1.0, 0.85), 2.5, true)
	if has_guard:
		o.draw_arc(c, 38.0, deg_to_rad(-160), deg_to_rad(-20), 24, Color(GOLD, 0.95), 4.0, true)
		for k in 3:
			var ang: float = deg_to_rad(-140 + k * 50)
			o.draw_line(c + Vector2(cos(ang), sin(ang)) * 34.0, c + Vector2(cos(ang), sin(ang)) * 43.0, Color(GOLD, 0.95), 3.0)
	if is_stunned:
		var top := Vector2(0, c.y - 36.0)
		for i in 3:
			var a: float = _time * 3.0 + i * TAU / 3.0
			_draw_star(o, top + Vector2(cos(a) * 18.0, sin(a) * 5.0), 8.0, GOLD)
	if _flash_a > 0.0:
		o.draw_circle(c, _flash_r, Color(_flash_color, _flash_a * 0.5))
		o.draw_arc(c, _flash_r, 0.0, TAU, 40, Color(_flash_color, _flash_a), 3.0, true)

func _draw_star(o: Node2D, at: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var rr: float = r if i % 2 == 0 else r * 0.4
		var a: float = -PI / 2.0 + i * PI / 4.0
		pts.append(at + Vector2(cos(a), sin(a)) * rr)
	o.draw_colored_polygon(pts, color)
