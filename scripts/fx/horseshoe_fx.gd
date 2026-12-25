class_name HorseshoeFX
extends RelicFX
# «Подкова» (комплект художника от 25.12.2026): подкова над головой, «+2» улетает к кубику, под ним — новая дальность.
# data: raw — число на кубике, bonus — прибавка, mod — постоянный модификатор, total — итог.

const LAND: float = 2.08 # «+2» долетел
const S: float = 93.0 / 280.0
const DIE: float = 66.0 # сторона кубика в мире

var _die: Vector2

func _init() -> void:
	shot = Shot.FLAT

func _prepare() -> void:
	pace = [[0.0, 0.18], [0.5, 1.13], [1.05, LAND], [1.6, 2.76], [1.9, 2.95]]
	var side: float = 1.0 if me_cell.x <= view_center().x else -1.0 # кубик с той стороны, где больше места
	_die = me_cell + Vector2(135.0 * side, -70.0)
	Sfx.play(_host, "pathfinder_boots", "summon") # своих звуков у подковы пока нет
	at(LAND, func():
		if not _skipping:
			Sfx.play(_host, "pathfinder_boots", "plus_one")
		var text: String = "%d + %d" % [data["raw"], data["bonus"]]
		if int(data.get("mod", 0)) != 0:
			text += " %s %d" % ["+" if data["mod"] > 0 else "−", absi(data["mod"])]
		say("%s = %d" % [text, data["total"]], _die + Vector2(0, DIE * 0.95), 0.9))

func _tick() -> void:
	set_dim(0.62, 0.18, 0.6, 2.55, 2.95)

func paint_front(l: CanvasItem) -> void:
	var head: Vector2 = me_cell + Vector2(0, -78.0) + Vector2.UP * 120.0 * S
	var a: float = window(0.18, 0.5, 2.7, 2.95)
	var raw: int = data["raw"]
	if raw >= 1 and raw <= 6: # грань на кубике та же, прибавка — рядом
		l.draw_set_transform(_die, 0.0, Vector2.ONE * _fit(DIE) * (1.0 + 0.14 * window(LAND, 2.2, 2.2, 2.5)))
		paint(l, _tex, "spellbook/dice_faces", raw - 1, Color(1, 1, 1, a))
		l.draw_set_transform(Vector2.ZERO)
	else: # после «Двойного дракона» такой грани нет
		_number(l, str(raw), _die, 150.0 * S, a)
	seq(l, "cast", 0.18, 18.0, head, S / 0.53)
	if time > 1.13 and time < 2.14:
		var from: Vector2 = head + Vector2.DOWN * 58.0 * S
		var k: float = 0.48 * ramp(1.13, 1.42) + 0.52 * ramp(1.78, 2.12)
		var glow: float = ramp(1.13, 1.31) * (1.0 - ramp(2.02, 2.14))
		var trail := PackedVector2Array()
		for i in 15:
			trail.append(_arc(from, k * i / 14.0))
		l.draw_polyline(trail, Color(1, 0.75, 0.18, glow * 0.86), 4.0 * S, true)
		_number(l, "+%d" % data["bonus"], _arc(from, k), 108.0 * S, glow)
	seq(l, "resolve", LAND, 16.0 / 0.68, _die, S / 0.42)

func _arc(from: Vector2, u: float) -> Vector2:
	return from.lerp(_die, u) + Vector2.UP * 60.0 * S * sin(u * PI)

# Во сколько раз уменьшить рисунок грани, чтобы его сторона стала side
func _fit(side: float) -> float:
	return side / (RelicSheets.DATA["spellbook/dice_faces"][0] as Vector2).y

func _number(l: CanvasItem, text: String, pos: Vector2, px: float, a: float) -> void:
	var font: Font = UITheme.bold_font()
	const SIZE: int = 64 # крупный шрифт, ужатый до нужного: на приближённой карте буквы чёткие
	var k: float = px / SIZE
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
	l.draw_set_transform(pos, 0.0, Vector2(k, k))
	l.draw_string_outline(font, Vector2(-width * 0.5, SIZE * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 14, Color(UITheme.OUTLINE, a))
	l.draw_string(font, Vector2(-width * 0.5, SIZE * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(1, 0.85, 0.3, a))
	l.draw_set_transform(Vector2.ZERO)
