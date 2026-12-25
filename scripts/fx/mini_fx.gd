class_name MiniFX
extends RelicFX
# Простой показ мини-артефактов, пока художник не сделал свои пять роликов: предмет вспыхивает над героем, делает своё
# движение и рассыпается искрами. Время — обычные секунды.
# data для броска: raw / from — число на кубике, bonus — прибавка, to — новое число, total — итог, mod — прочие прибавки.

const SIDE: float = 74.0 # сторона предмета в мире (герой — около 93)
const STRIKE: float = 0.72 # предмет сработал
const END: float = 1.3
const DIE: float = 62.0
const SOUNDS: Dictionary = { # свои звуки художник ещё не прислал: [появление, срабатывание]
	"slingshot": [["diamond_arrow", "pull"], ["diamond_arrow", "hit"]],
	"rusty_dagger": [["pathfinder_boots", "summon"], ["pathfinder_boots", "equip"]],
	"spell_page": [["fortune_mantle", "summon"], ["fortune_mantle", "confirm"]],
	"harpy_feather": [["pathfinder_boots", "summon"], ["pathfinder_boots", "plus_one"]],
	"broken_shield": [["hero_shield", "summon"], ["hero_shield", "shards"]],
}

var _id: String
var _icon: Texture2D
var _at: Vector2 # где висит предмет
var _die: Vector2
var _glow: GradientTexture2D

func _init(id: String) -> void:
	_id = id
	_icon = ArtAssets.artifact_icon(id)
	star_me = id != "slingshot"
	shot = Shot.CLOSE if id in ["slingshot", "rusty_dagger"] else Shot.FLAT # на броске и пропуске карта и так у героя
	if id == "slingshot":
		hit_kind = Hit.LIGHT

func _prepare() -> void:
	pace = [[0.0, 0.0], [END, END]]
	_at = (me_cell if star_me else foe_cell) + HEAD + Vector2(0, -24)
	_die = me_cell + Vector2(118.0 if me_cell.x <= view_center().x else -118.0, -70.0)
	_glow = GradientTexture2D.new()
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.gradient = Gradient.new()
	_glow.gradient.set_color(0, Color(1, 0.82, 0.4, 0.75))
	_glow.gradient.set_color(1, Color(1, 0.7, 0.2, 0.0))
	Sfx.play(_host, SOUNDS[_id][0][0], SOUNDS[_id][0][1])
	at(STRIKE, func():
		if not _skipping:
			Sfx.play(_host, SOUNDS[_id][1][0], SOUNDS[_id][1][1])
		strike()
		if not halted and not _result().is_empty():
			say(_result(), _die + Vector2(0, DIE * 0.95), 0.9))

# Подпись под кубиком: откуда взялась новая дальность
func _result() -> String:
	if not data.has("total"):
		return ""
	var text: String = str(data["to"]) if data.has("to") else "%d %s 1" % [data["raw"], "+" if data["bonus"] > 0 else "−"]
	var mod: int = int(data.get("mod", 0))
	if mod != 0:
		text += " %s %d" % ["+" if mod > 0 else "−", absi(mod)]
	return text if text == str(data["total"]) else "%s = %d" % [text, data["total"]]

func _tick() -> void:
	set_dim(0.4, 0.0, 0.2, END - 0.3, END)

func paint_back(l: CanvasItem) -> void:
	var a: float = window(0.0, 0.2, STRIKE + 0.1, END - 0.1)
	var r: float = SIDE * (1.0 + 0.25 * window(STRIKE - 0.08, STRIKE, STRIKE, STRIKE + 0.3))
	l.draw_texture_rect(_glow, Rect2(_at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, a))
	for i in 8: # лучи за предметом
		var dir := Vector2.from_angle(TAU * i / 8.0 + time * 0.7)
		l.draw_line(_at + dir * SIDE * 0.5, _at + dir * SIDE * (0.78 + 0.1 * sin(time * 7.0 + i * 2.0)), Color(1, 0.86, 0.45, a * 0.6), 2.5, true)

func paint_front(l: CanvasItem) -> void:
	if data.has("total"):
		var face: int = int(data.get("raw", data.get("from", 0)))
		if data.has("to") and time >= STRIKE:
			face = int(data["to"])
		die_face(l, face, _die, DIE * (1.0 + 0.14 * window(STRIKE, STRIKE + 0.1, STRIKE + 0.1, STRIKE + 0.35)), window(0.1, 0.3, END - 0.2, END))
	var pop: float = ramp(0.0, 0.16) + 0.16 * window(0.06, 0.16, 0.16, 0.3)
	var used: float = ramp(STRIKE, STRIKE + 0.32) # предмет сработал и исчезает
	var a: float = 1.0 - used
	match _id:
		"slingshot": # натянулась — камень летит в соперника
			_item(l, _at + Vector2(0, 5.0 * ramp(0.35, STRIKE - 0.1)), pop, a)
			if time > STRIKE - 0.18 and time < STRIKE:
				l.draw_circle(_at.lerp(foe_cell + BODY, ramp(STRIKE - 0.18, STRIKE)), 5.0, Color("#B9A58A"), true, -1.0, true)
			_sparks(l, foe_cell + BODY, Color("#FFD27A"))
		"rusty_dagger": # замах назад и выпад вперёд
			var lunge: float = 14.0 * ramp(STRIKE - 0.1, STRIKE + 0.05) - 7.0 * window(0.35, 0.55, STRIKE - 0.1, STRIKE)
			_item(l, _at + Vector2(0, -lunge), pop, a, 0.12 * window(0.35, 0.55, STRIKE - 0.1, STRIKE))
			_sparks(l, _at, Color("#FFB25A"))
		"spell_page": # страница улетает к кубику
			_item(l, _at.lerp(_die, ramp(0.4, STRIKE)), pop * (1.0 - 0.45 * ramp(0.4, STRIKE)), a, 0.5 * sin(time * 9.0) * ramp(0.35, STRIKE))
			_sparks(l, _die, Color("#8FE3FF"))
		"harpy_feather":
			_item(l, _at.lerp(_die, ramp(0.4, STRIKE)) + Vector2(0, -26.0 * window(0.4, 0.55, 0.55, STRIKE)), pop * (1.0 - 0.45 * ramp(0.4, STRIKE)), a,
				0.35 * sin(time * 6.0))
			_sparks(l, _die, Color("#FFE08A"))
		"broken_shield": # дрожит и раскалывается надвое
			var shake := Vector2(sin(time * 80.0) * 2.0 * window(0.45, 0.6, STRIKE - 0.02, STRIKE), 0)
			if used <= 0.0:
				_item(l, _at + shake, pop, 1.0)
			else:
				for half in 2:
					_half(l, half, used)
			_sparks(l, _at, Color("#9CD8FF"))

func _item(l: CanvasItem, pos: Vector2, k: float, a: float, rot: float = 0.0) -> void:
	if _icon == null or a <= 0.003:
		return
	l.draw_set_transform(pos, rot, Vector2(k, k))
	l.draw_texture_rect(_icon, Rect2(-SIDE * 0.5, -SIDE * 0.5, SIDE, SIDE), false, Color(1, 1, 1, a))
	l.draw_set_transform(Vector2.ZERO)

# Половина щита падает в свою сторону
func _half(l: CanvasItem, half: int, used: float) -> void:
	if _icon == null:
		return
	var side: float = -1.0 if half == 0 else 1.0
	var tex: Vector2 = _icon.get_size()
	l.draw_set_transform(_at + Vector2(side * 24.0 * used, 34.0 * used * used), side * 0.6 * used)
	l.draw_texture_rect_region(_icon, Rect2(-SIDE * 0.5 + SIDE * 0.5 * half, -SIDE * 0.5, SIDE * 0.5, SIDE),
		Rect2(tex.x * 0.5 * half, 0, tex.x * 0.5, tex.y), Color(1, 1, 1, 1.0 - used))
	l.draw_set_transform(Vector2.ZERO)

func _sparks(l: CanvasItem, from: Vector2, color: Color) -> void:
	var t: float = clampf((time - STRIKE) / 0.45, 0.0, 1.0)
	if time < STRIKE or t >= 1.0:
		return
	l.draw_arc(from, 14.0 + 40.0 * t, 0.0, TAU, 40, Color(color, 0.8 * (1.0 - t)), 4.0 * (1.0 - t) + 1.0, true)
	for i in 12:
		var dir := Vector2.from_angle(i * 2.39996)
		var far: float = (30.0 + 30.0 * absf(sin(i * 42.78))) * sqrt(t)
		l.draw_circle(from + dir * far + Vector2(0, 16.0 * t * t), 3.4 * (1.0 - t), Color(color, 1.0 - t), true, -1.0, true)
