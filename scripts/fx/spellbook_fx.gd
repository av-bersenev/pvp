class_name SpellbookFX
extends RelicFX
# «Книга заклинаний»: страницы перелистываются от старого числа к новому, луч переносит его на кубик.
# data: from — было, to — стало, total — итог с модификатором, mod — модификатор.

const FLIPS: Array = [[90, 105], [100, 114], [108, 121], [115, 128], [122, 135], [129, 142], [136, 149], [143, 156], [150, 164], [158, 174]]
var _slots: Array = []

func _init() -> void:
	shot = Shot.FLAT

func _prepare() -> void:
	pace = [[0.0, 0.45], [0.2, 0.93], [0.45, 1.5], [1.45, 2.9], [1.7, 3.22], [2.15, 3.84], [2.45, 4.5]]
	_slots = [int(data["from"]), 4, 1, 6, 3, 5, 2, 6, 1, 4, int(data["to"])]
	at(3.24, func():
		var mod: int = data.get("mod", 0)
		var text: String = "= %d" % data["total"] if mod == 0 else "(%+d) = %d" % [mod, data["total"]]
		var u: float = _u()
		say(text, view_center() + Vector2(0, 365) * u, u * 2.0))

func _u() -> float:
	return view_size().x / 860.0

func _tick() -> void:
	set_dim(0.7, 0.45, 0.8, 3.84, 4.5)

func paint_front(l: CanvasItem) -> void:
	var u: float = _u()
	var origin: Vector2 = view_center() - Vector2(720, 405) * u
	var f: float = time * 60.0
	var a: float = window(0.45, 0.8, 3.84, 4.45)
	var book: Vector2 = origin + Vector2(lerpf(564.0, 720.0, ramp(0.93, 1.4)), 121.0 + 60.0 * (1.0 - ramp(0.45, 0.9))) * u
	one(l, "fx_glow", book + Vector2(0, 182) * u, 2.6 * u, a * 0.8, 0.0, Color("#A751FF"))
	var open: float = ramp(0.93, 1.5)
	var flipped: int = 0
	for flip in FLIPS:
		if f >= flip[0]:
			flipped += 1
	if open > 0.0:
		one(l, "art_right_base", book, u, a)
		one(l, "art_page_%d" % _slots[flipped], book, u, a)
		if open >= 0.5:
			var wide: Vector2 = Vector2(clampf((open - 0.5) * 2.0, 0.02, 1.0), 1) * u
			fr(l, "art_left_base", 0, book, wide, a)
			fr(l, "art_left_page", 0, book, wide, a)
		if open < 0.5:
			fr(l, "flip_cover", mini(7, floori(open * 16.0)), book, Vector2(u, u), a)
		for i in range(FLIPS.size() - 1, -1, -1):
			var p: float = (f - FLIPS[i][0]) / float(FLIPS[i][1] - FLIPS[i][0])
			if p >= 0.0 and p < 1.0:
				if p < 0.5:
					fr(l, "flip_front_%d" % _slots[i], floori(p * 16.0), book, Vector2(u, u), a)
				else:
					fr(l, "flip_back", floori((p - 0.5) * 16.0), book, Vector2(u, u), a)
		one(l, "art_gutter", book, u, a * open)
		one(l, "fx_result_ring", book + Vector2(156, 184) * u, u, a * ramp(2.83, 3.0), time * 2.3)
	one(l, "art_book", book + Vector2(156, 193) * u, 1.74 * u, a * (1.0 - ramp(0.85, 1.05)))
	# кубик под книгой: старое число, вращение, новое
	var die: Vector2 = origin + Vector2(720, 655.0 - 26.0 * sin(PI * clampf((time - 3.2) / 0.35, 0.0, 1.0))) * u
	fr(l, "fx_beam", floori((time - 2.93) * 34.0), origin + Vector2(876, 307) * u, Vector2(u, u), a)
	fr(l, "fx_landing", floori((time - 3.22) * 20.0), origin + Vector2(720, 651) * u, Vector2(u, u))
	var spin: float = clampf((time - 1.5) / 1.7, 0.0, 1.0)
	var face: int = int(data["from"]) if spin <= 0.0 else (int(data["to"]) if spin >= 1.0 else 1 + floori(spin * 23.0) % 6)
	fr(l, "dice_faces", face - 1, die, Vector2.ONE * 0.72 * u, a, spin * TAU * 2.0)
