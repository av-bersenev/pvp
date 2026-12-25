class_name HeroActor
extends Node2D
# Живой герой на поле. Точка (0, 0) — центр клетки. Два режима отрисовки:
#  • покадровый: AnimatedSprite2D из листов assets/art/characters/hero_<id>_{idle,run,action,hit,blink_out,blink_in}.png
#    (кадр 256×256, ступни на 90% высоты кадра ставятся на FEET_Y — внутрь наземной тени);
#  • fallback: круглый медальон с портретом героя (на драфте — старая фишка) в цветном кольце игрока.
# В обоих режимах работают дыхание, бег, действие, удар, ауры статусов и эффекты портала/телепорта.
# fast_mode (headless, автотест) — все await-анимации возвращаются сразу.

const MEDAL_R: float = 23.0 # радиус медальона (диаметр ~46 px)
const MEDAL_Y: float = -12.0 # центр медальона над центром клетки
const SPRITE_SCALE: float = 0.42 # 256 px кадра → ~108 px, видимая фигура ~92–96 px
const GROUND_Y: float = 8.0 # центр наземной тени и цветного кольца
const FEET_Y: float = GROUND_Y + 2.0 # ступни внутри тени и кольца, без «парения»
const GOLD := Color("#F9D87E")
const CIRCLE_SHADER: String = """
shader_type canvas_item;
void fragment() {
	COLOR = texture(TEXTURE, UV);
	COLOR.a *= smoothstep(0.5, 0.485, length(UV - vec2(0.5)));
}
"""

const SMOKE_ANIMS: Array[StringName] = [&"blink_out", &"blink_in"] # герой растворяется в дыму: контур скрыт

enum State { IDLE, RUN, ACTION, HIT, BLINK, LEAP, VICTORY }
const LEAP_IMPACT_FRAME: int = 5 # кадр листа leap, на котором меч входит в землю (герой приземлился)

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
var fx_ground: bool = true: # тень и кольцо на клетке (эффект артефакта убирает их, пока герой в портале)
	set(v):
		if v != fx_ground:
			fx_ground = v
			queue_redraw()

var _body: Node2D # дыхание, прыжки, поворот при портале
var _fx_material: ShaderMaterial # иней, тон заклятия и маска портала; есть только во время эффекта
var _fx_masked: bool = false # героя частично закрывает портал: контур скрыт
var _medal: Sprite2D
var _anim: AnimatedSprite2D
var _highlight: HeroHighlight # кольцо и контур цвета игрока
var _transfer: HeroTransfer # частицы телепортации
var _away: bool = false # героя сейчас нет на клетке: он телепортируется
var _over: Node2D # ауры и вспышки поверх героя
var _marks_back: RelicStatus # долгие следы артефактов: кольцо, дымка, звёзды, запрет
var _marks_front: RelicStatus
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

var show_ground_ring: bool = true : set = set_show_ground_ring

func set_show_ground_ring(v: bool) -> void:
	if v != show_ground_ring:
		show_ground_ring = v
		queue_redraw()

func _init() -> void:
	_body = Node2D.new()
	_body.name = "Body"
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
	_anim.position = sprite_home()
	_anim.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_anim.visible = false
	_anim.animation_finished.connect(_on_anim_finished)
	_anim.animation_changed.connect(_align_feet)
	_body.add_child(_anim)
	_transfer = HeroTransfer.new(_anim)
	_transfer.name = "Transfer"
	_anim.add_child(_transfer)
	_highlight = HeroHighlight.new(_anim)
	_highlight.name = "Highlight"
	_highlight.position = Vector2(0, GROUND_Y)
	add_child(_highlight) # под телом героя
	_marks_back = RelicStatus.new()
	_marks_back.behind = true
	add_child(_marks_back)
	add_child(_body)
	_over = Over.new()
	(_over as Over).actor = self
	_over.name = "Over"
	add_child(_over)
	_marks_front = RelicStatus.new()
	add_child(_marks_front)

# hero_id пуст — герой ещё не выбран (драфт): рисуется фишка игрока
func configure(p_hero_id: String, p_color: Color, fallback_token: Texture2D) -> void:
	hero_id = p_hero_id
	player_color = p_color
	_highlight.team = UITheme.glow_color(p_color)
	var frames: SpriteFrames = ArtAssets.hero_frames(hero_id) if not hero_id.is_empty() else null
	if frames != null:
		_anim.sprite_frames = frames
		_anim.visible = true
		_medal.visible = false
		_anim.play("idle")
		_anim.flip_h = facing_left
		_align_feet()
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
	return _anim.sprite_frames != null # во время дымового телепорта спрайт скрыт, но режим тот же

# Герой перемещается дымовым телепортом, а не бегом
func has_blink_move() -> bool:
	return uses_sprites() and _anim.sprite_frames.has_animation("blink_out") and _anim.sprite_frames.has_animation("blink_in")

# Герой летит по маршруту: взлёт (run_start), полёт (run), посадка (run_end)
func has_flight_move() -> bool:
	return uses_sprites() and _anim.sprite_frames.has_animation("run") \
		and _anim.sprite_frames.has_animation("run_start") and _anim.sprite_frames.has_animation("run_end")

# Герой перемещается героическим прыжком (Лжеричард VII): лист leap
func has_leap_move() -> bool:
	return uses_sprites() and _anim.sprite_frames.has_animation("leap")

# Прыжок с ударом меча. land_time — через сколько секунд герой коснётся земли: скорость листа
# подгоняется так, чтобы кадр удара LEAP_IMPACT_FRAME начался ровно в этот миг. Высоту дуги задаёт set_leap_lift.
func play_leap(land_time: float = 0.6) -> void:
	if not has_leap_move():
		return
	if fast_mode:
		play_idle()
		return
	_kill_oneshot()
	state = State.LEAP
	_hold_hit = false
	var fps: float = _anim.sprite_frames.get_animation_speed("leap")
	_anim.speed_scale = (LEAP_IMPACT_FRAME / fps) / maxf(0.05, land_time)
	_anim.play("leap")

func is_leaping() -> bool:
	return state == State.LEAP and _anim.animation == "leap" and _anim.is_playing()

# Подъём тела над землёй во время прыжка (тень остаётся на клетке)
func set_leap_lift(v: float) -> void:
	if state == State.LEAP:
		_body.position.y = -v

func play_run_start() -> void:
	if fast_mode or not has_flight_move():
		return
	await _play_blink("run_start")

# Посадка; после неё герой снова в покое
func play_run_end() -> void:
	if not fast_mode and has_flight_move():
		await _play_blink("run_end")
	play_idle()

# Исчезновение в дыму; после него спрайт скрыт до play_blink_in
func play_blink_out() -> void:
	if fast_mode or not has_blink_move():
		return
	await _play_blink("blink_out")
	_anim.visible = false

# Сколько секунд герой уходит в дым
func blink_out_time() -> float:
	return _anim.sprite_frames.get_frame_count("blink_out") / _anim.sprite_frames.get_animation_speed("blink_out")

func play_blink_in() -> void:
	if not has_blink_move():
		return
	if not fast_mode:
		_anim.visible = true
		await _play_blink("blink_in")
	_anim.visible = true
	play_idle()

# Ждёт конца листа. Опрос вместо сигнала: прерванная другой анимацией телепортация не должна вешать ход.
func _play_blink(anim: String) -> void:
	_kill_oneshot()
	state = State.BLINK
	_hold_hit = false
	_anim.play(anim)
	while is_inside_tree() and _anim.animation == anim and _anim.is_playing():
		await get_tree().process_frame

func shows_portrait() -> bool:
	return _medal.visible and _medal.texture != null and ArtAssets.hero_portrait(hero_id) == _medal.texture

# Листы художника не всегда выровнены на 90% высоты кадра: опускаем кадр на разницу,
# чтобы ступни любой анимации стояли на FEET_Y. У выровненного листа поправка равна нулю.
func _align_feet() -> void:
	var key: String = "feet_" + _anim.animation
	var row: int = _anim.sprite_frames.get_meta(key, -1) if _anim.sprite_frames != null else -1
	_anim.offset.y = ArtAssets.FRAME_SIZE * 0.9 - row if row > 0 else 0.0

# Есть лист бега; без него герой шагает подскоками
func _has_run_anim() -> bool:
	return uses_sprites() and _anim.sprite_frames.has_animation("run")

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

# Следы артефактов: модификатор броска, пропуск хода, запрет артефактов
func set_marks(die_mod: int, skips: int, banned: bool) -> void:
	if _away: # герой телепортируется: метки вернутся вместе с ним
		die_mod = 0
		skips = 0
		banned = false
	_marks_back.set_marks(die_mod, skips, banned)
	_marks_front.set_marks(die_mod, skips, banned)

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

# Победная стойка: свой лист victory, а пока его нет — cast или действие. Герой застывает на последнем кадре, дважды
# подпрыгивает и повторяет, пока его не займут чем-то другим
const VICTORY_SHEETS: Array[String] = ["victory", "cast", "action"]
const VICTORY_REST: float = 0.9 # сколько держится поза перед повтором

func play_victory() -> void:
	_kill_oneshot()
	if fast_mode or not uses_sprites():
		play_cast()
		return
	state = State.VICTORY
	for sheet in VICTORY_SHEETS:
		if _anim.sprite_frames.has_animation(sheet):
			_anim.stop()
			_anim.play(sheet, ArtifactFX.PACE)
			break

func _cheer() -> void:
	_oneshot = create_tween()
	for i in 2:
		_oneshot.tween_property(_body, "position:y", -13.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_oneshot.tween_property(_body, "position:y", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_oneshot.tween_interval(VICTORY_REST)
	_oneshot.tween_callback(func(): if state == State.VICTORY: play_victory())

# Применение артефакта: лист cast, если он есть, иначе обычное действие
# --- эффекты артефактов (scripts/artifact_fx.gd) ---
const FX_SHADER: String = """
shader_type canvas_item;
uniform float frost = 0.0;
uniform float spell = 0.0;
uniform bool use_mask = false;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);
uniform vec2 mask_size = vec2(1.0);
varying vec2 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	float light = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	COLOR.rgb = mix(COLOR.rgb, mix(vec3(0.05, 0.16, 0.40), vec3(0.93, 0.98, 1.0), light), frost);
	COLOR.rgb = mix(COLOR.rgb, COLOR.rgb * vec3(0.80, 0.48, 0.50) + vec3(0.14, 0.0, 0.02), spell);
	if (use_mask) {
		vec2 at = (world - mask_origin) / mask_size;
		float inside = step(0.0, at.x) * step(at.x, 1.0) * step(0.0, at.y) * step(at.y, 1.0);
		COLOR.a *= texture(mask, at).a * inside;
	}
}
"""

func _fx_shader() -> ShaderMaterial:
	if _fx_material == null:
		var shader := Shader.new()
		shader.code = FX_SHADER
		_fx_material = ShaderMaterial.new()
		_fx_material.shader = shader
		_anim.material = _fx_material
	return _fx_material

func set_fx_tint(frost: float, spell: float) -> void:
	var m: ShaderMaterial = _fx_shader()
	m.set_shader_parameter("frost", frost)
	m.set_shader_parameter("spell", spell)

# mask = null — без маски; origin и size — прямоугольник маски в мире
func set_fx_mask(mask: Texture2D, origin: Vector2 = Vector2.ZERO, size: Vector2 = Vector2.ONE) -> void:
	var m: ShaderMaterial = _fx_shader()
	m.set_shader_parameter("use_mask", mask != null)
	_fx_masked = mask != null
	if mask != null:
		m.set_shader_parameter("mask", mask)
		m.set_shader_parameter("mask_origin", origin)
		m.set_shader_parameter("mask_size", size)

# Сдвиг, наклон вокруг центра клетки и приседание (1.0 — обычный рост)
func set_fx_pose(shift: Vector2, lean: float, height: float) -> void:
	_anim.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE * height)
	_anim.position = (sprite_home() * Vector2(1.0, height)).rotated(lean) + shift
	_anim.rotation = lean

# Обычное положение кадра относительно центра клетки
static func sprite_home() -> Vector2:
	return Vector2(-ArtAssets.FRAME_SIZE / 2.0 * SPRITE_SCALE, FEET_Y - ArtAssets.FRAME_SIZE * 0.9 * SPRITE_SCALE)

# Замедленный бег под «Меткой Владыки»; любая следующая анимация возвращает обычную скорость
func set_run_speed(speed: float) -> void:
	_anim.speed_scale = speed

# Вернуть обычный вид после эффекта
func clear_fx() -> void:
	set_fx_pose(Vector2.ZERO, 0.0, 1.0)
	_anim.material = null
	_anim.speed_scale = 1.0
	_fx_material = null
	_fx_masked = false
	fx_ground = true
	visible = true

func play_cast() -> void:
	if not (uses_sprites() and _anim.sprite_frames.has_animation("cast")):
		play_action()
		return
	_kill_oneshot()
	state = State.ACTION
	_anim.play("cast", ArtifactFX.PACE)

func play_action() -> void:
	_kill_oneshot()
	state = State.ACTION
	if uses_sprites() and _anim.sprite_frames.has_animation("action"):
		_anim.play("action", ArtifactFX.PACE)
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
	if fast_mode or _has_run_anim():
		return # покадровый бег прыжок не нужен
	var tw := create_tween()
	tw.tween_property(_body, "position:y", -6.0 if uses_sprites() else -9.0, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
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
	if uses_sprites() and _transfer.ready_for(): # портал — тоже телепортация: частицы или дым Джейн
		await play_teleport_out()
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_body, "rotation", TAU * 2.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_body, "scale", Vector2(0.05, 0.05), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	_body.rotation = 0.0

func play_portal_in(portal_pos: Vector2 = Vector2.ZERO) -> void:
	if fast_mode:
		_body.scale = Vector2.ONE
		return
	if _away or state == State.BLINK:
		flash(Color("#5FE8D6"), 50.0, 0.5)
		await play_teleport_in()
		return
	_body.scale = Vector2(0.05, 0.05)
	flash(Color("#5FE8D6"), 50.0, 0.5)
	var tw := create_tween()
	tw.tween_property(_body, "scale", Vector2(1.2, 1.2), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_body, "position:y", -22.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body, "scale", Vector2.ONE, 0.18)
	tw.parallel().tween_property(_body, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await tw.finished

# Телепортация: герой рассыпается на частицы (out) и собирается на новом месте (in). У Джейн свой дым.
# Свет хода и тень на это время гаснут.
func play_teleport_out() -> void:
	if fast_mode:
		return
	if has_blink_move():
		await play_blink_out()
		return
	if not uses_sprites() or not _transfer.ready_for():
		_body.visible = false
		return
	_kill_oneshot()
	state = State.BLINK
	_anim.play("idle") # частицы сняты с этой позы
	_anim.pause()
	_away = true
	fx_ground = false
	await _transfer.leave()

func play_teleport_in() -> void:
	if has_blink_move():
		await play_blink_in()
		return
	_body.visible = true
	if fast_mode or not _away:
		_end_transfer()
		return
	fx_ground = true
	await _transfer.arrive()
	_end_transfer()

func _end_transfer() -> void:
	_transfer.reset()
	if _away:
		_away = false
		fx_ground = true
		play_idle()

func reset_pose() -> void:
	_kill_oneshot()
	_body.position = Vector2.ZERO
	_body.rotation = 0.0
	_body.scale = Vector2.ONE
	_body.visible = true
	_end_transfer()
	if uses_sprites():
		_anim.visible = true
		play_idle()

func _kill_oneshot() -> void:
	if _oneshot != null and _oneshot.is_valid():
		_oneshot.kill()
	_anim.speed_scale = 1.0
	_body.position = Vector2.ZERO
	_body.scale = Vector2.ONE

func _on_anim_finished() -> void:
	if state == State.HIT and _hold_hit and is_stunned:
		return # поза оглушения: остаёмся на последнем кадре hit
	if state == State.VICTORY:
		_cheer()
	if state in [State.ACTION, State.HIT, State.LEAP]:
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
	elif state == State.RUN and not _has_run_anim() and not fast_mode:
		var b: float = absf(sin(_time * 14.0))
		_body.scale = Vector2(1.0 + 0.06 * (1.0 - b), 1.0 - 0.06 * (1.0 - b))
	_highlight.active = is_active
	_highlight.instant = fast_mode
	_highlight.ring_on = show_ground_ring and fx_ground
	_highlight.outline_on = not _fx_masked and not _away and not (_anim.animation in SMOKE_ANIMS)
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
	# тень на земле; кольцо и контур цвета игрока рисует HeroHighlight
	if not fx_ground:
		return
	var ground := Vector2(0, GROUND_Y)
	_draw_ellipse(ground, Vector2(28, 10.5), Color(0, 0, 0, 0.42), true)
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
	var tall: bool = uses_sprites()
	var c := Vector2(0, -42.0 if tall else MEDAL_Y)
	var shield_r: float = 40.0 if tall else 34.0
	var guard_r: float = 44.0 if tall else 38.0
	if has_shadow:
		for i in 4:
			var a: float = _time * 1.3 + i * 1.6
			o.draw_circle(c + Vector2(cos(a), sin(a * 0.8)) * 14.0, 14.0, Color(0.25, 0.12, 0.4, 0.28))
	if has_shield:
		o.draw_circle(c, shield_r, Color(0.3, 0.6, 1.0, 0.2))
		o.draw_arc(c, shield_r, 0.0, TAU, 48, Color(0.55, 0.8, 1.0, 0.85), 2.5, true)
	if has_guard:
		o.draw_arc(c, guard_r, deg_to_rad(-160), deg_to_rad(-20), 24, Color(GOLD, 0.95), 4.0, true)
		for k in 3:
			var ang: float = deg_to_rad(-140 + k * 50)
			o.draw_line(c + Vector2(cos(ang), sin(ang)) * (guard_r - 4.0), c + Vector2(cos(ang), sin(ang)) * (guard_r + 5.0), Color(GOLD, 0.95), 3.0)
	if _flash_a > 0.0:
		o.draw_circle(c, _flash_r, Color(_flash_color, _flash_a * 0.5))
		o.draw_arc(c, _flash_r, 0.0, TAU, 40, Color(_flash_color, _flash_a), 3.0, true)
