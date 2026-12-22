extends SceneTree
# Готовит графику интерфейса и слоёв карты из файлов дизайнера (партия 22.12.2026):
# убирает впечатанные русские надписи и портреты (подписи и героев рисует игра) и режет панели на детали.
# Запуск: godot --headless --path . --script res://tools/cut_hud_art.gd -- --hud=<папка hud> --cells=<PvP_Cells_Layer.png> --arrows=<PvP_Arrows.png>
# Любой из трёх параметров можно не давать. Координаты ниже — пиксели исходных картинок (шапка 941×270, низ 941×246, клетки 1407×2048).

const OUT: String = "res://assets/art/ui/hud/"
const LAYER_SIZE := Vector2i(2048, 2979) # размер слоёв карты в игре

func _initialize() -> void:
	var args: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("hud"):
		_header(_load(args["hud"].path_join("header.png")))
		_footer(_load(args["hud"].path_join("footer.png")))
		_save(_load(args["hud"].path_join("fullscreen.png")), "btn_fullscreen")
		_blank_button(_load(args["hud"].path_join("fullscreen.png")))
	if args.has("cells"):
		_cells(_load(args["cells"]))
	if args.has("arrows"):
		_layer(_load(args["arrows"]), "res://assets/PvP_Symbols.png")
	quit()

func _load(path: String) -> Image:
	var img := Image.load_from_file(path)
	img.convert(Image.FORMAT_RGBA8)
	return img

func _save(img: Image, id: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	img.save_png(OUT + id + ".png")
	print(id, " ", img.get_size())

static func _top(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b))

# Тёмно-синий фон вокруг детали становится прозрачным: заливка от краёв картинки, пока пиксели тёмные
func _matte(img: Image, from: float = 0.13, to: float = 0.45) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var seen: Dictionary = {}
	var stack: Array[Vector2i] = []
	for x in w:
		stack.append_array([Vector2i(x, 0), Vector2i(x, h - 1)])
	for y in h:
		stack.append_array([Vector2i(0, y), Vector2i(w - 1, y)])
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or seen.has(p):
			continue
		var c: Color = img.get_pixelv(p)
		if _top(c) > to:
			continue
		seen[p] = true
		c.a *= smoothstep(from, to, _top(c))
		img.set_pixelv(p, c)
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			stack.append(p + d)
	return img

# Симметричная заготовка: левый край src и его отражение, между ними одна колонка для растягивания
func _mirrored(img: Image, left: Rect2i) -> Image:
	var half: Image = img.get_region(left)
	var out := Image.create_empty(left.size.x * 2, left.size.y, false, Image.FORMAT_RGBA8)
	out.blit_rect(half, Rect2i(Vector2i.ZERO, left.size), Vector2i.ZERO)
	half.flip_x()
	out.blit_rect(half, Rect2i(Vector2i.ZERO, left.size), Vector2i(left.size.x, 0))
	return out

# Строка от x0 до x1 — плавный переход между соседними чистыми пикселями
func _fill_row(img: Image, y: int, x0: int, x1: int) -> void:
	var a := Color(0, 0, 0, 0)
	var b := Color(0, 0, 0, 0)
	for i in 3:
		a += img.get_pixel(x0 - 1 - i, y) / 3.0
		b += img.get_pixel(x1 + 1 + i, y) / 3.0
	for x in range(x0, x1 + 1):
		img.set_pixel(x, y, a.lerp(b, float(x - x0) / float(x1 - x0)))

func _header(src: Image) -> void:
	# плашка верхних кнопок: чистый правый край плашки таймера
	var right: Image = src.get_region(Rect2i(540, 84, 64, 104))
	right.flip_x()
	_save(_matte(_mirrored(right, Rect2i(0, 0, 64, 104))), "plate")
	_save(_matte(src.get_region(Rect2i(44, 103, 64, 63))), "icon_gear")
	_save(_matte(src.get_region(Rect2i(379, 99, 58, 74))), "icon_hourglass")
	_save(_matte(src.get_region(Rect2i(649, 97, 62, 79))), "icon_crystal")
	_save(_matte(src.get_region(Rect2i(872, 27, 58, 54))), "btn_pause")

	# строка хода: плашка с крыльями во всю ширину, под крыльями прозрачно (там карта)
	const Y0: int = 196
	var bar: Image = src.get_region(Rect2i(0, Y0, 941, 270 - Y0))
	for y in range(212 - Y0, 260 - Y0):
		var l: Color = bar.get_pixel(228, y)
		var r: Color = bar.get_pixel(712, y)
		for x in range(229, 712):
			var t: float = float(x - 228) / 484.0
			bar.set_pixel(x, y, l.lerp(r, t).lerp(Color(0.063, 0.255, 0.51), sin(t * PI) * 0.9))
	for y in bar.get_height():
		for x in 941:
			var mx: float = float(maxi(x, 940 - x)) # рисунок симметричен
			var yy: float = float(y + Y0)
			var out: float = yy - 241.0
			if mx > 884.0:
				out = Vector2(mx - 884.0, maxf(0.0, yy - 183.0)).length() - 59.0
			if mx < 764.0 - maxf(0.0, yy - 240.0) * 1.15:
				out = -1.0 # сама плашка
			var c: Color = bar.get_pixel(x, y)
			c.a *= clampf(0.5 - out, 0.0, 1.0)
			bar.set_pixel(x, y, c)
	_save(bar, "turn_bar")

func _footer(src: Image) -> void:
	# верхний край нижней панели: золотая линия со скруглением, карта в углах вырезана
	var edge: Image = _mirrored(src, Rect2i(0, 0, 64, 48))
	for y in 48:
		var c: Color = src.get_pixel(62, y) if y < 9 else Color(0.008, 0.055, 0.125)
		for x in range(47 if y > 8 else 62, 81 if y > 8 else 66):
			edge.set_pixel(x, y, c)
		for x in 128:
			if y > 6 and _top(edge.get_pixel(x, y)) < 0.4: # отсвет красного кольца: ниже панель тянется ровным цветом
				edge.set_pixel(x, y, Color(0.008, 0.055, 0.125))
			var mx: float = float(mini(x, 127 - x))
			if mx < 46.0 and y < 48:
				var p: Color = edge.get_pixel(x, y)
				p.a *= clampf(48.0 - Vector2(46.0 - mx, 48.0 - y).length(), 0.0, 1.0)
				edge.set_pixel(x, y, p)
	_save(edge, "bottom_edge")
	_save(_matte(_mirrored(src, Rect2i(12, 165, 27, 60))), "plate_name")
	_ring(src, Vector2(110.5, 98.5), Vector2(177, 152.4), "ring_red")
	_ring(src, Vector2(822.5, 98.5), Vector2(882, 153), "ring_blue")
	_roll(src)

# Кольцо портрета с сумкой: внутри пусто (портрет подставит игра), снаружи остаётся только свечение
func _ring(src: Image, center: Vector2, bag: Vector2, id: String) -> void:
	var origin := Vector2i(roundi(center.x) - 94, roundi(center.y) - 94)
	var out := Image.create_empty(192, 192, false, Image.FORMAT_RGBA8)
	for y in 192:
		for x in 192:
			var at := Vector2(origin) + Vector2(x, y)
			var c: Color = src.get_pixelv(Vector2i(at))
			var r: float = at.distance_to(center)
			var in_bag: float = clampf(28.5 - at.distance_to(bag), 0.0, 1.0)
			var glow: float = smoothstep(0.17, 0.75, _top(c)) * (1.0 - smoothstep(88.0, 94.0, r)) * (1.0 - smoothstep(48.0, 60.0, at.y - center.y))
			var ring: float = clampf(r - 71.5, 0.0, 1.0) * (1.0 if r < 80.5 else glow)
			c.a = maxf(in_bag, ring)
			out.set_pixel(x, y, c)
	_save(out, id)

# Главная кнопка: слово и кубик убраны (заливка по строкам от чистых пикселей), кубик — отдельной картинкой
func _roll(src: Image) -> void:
	var hexagon := PackedVector2Array([Vector2(331.7, 59.3), Vector2(377.7, 81.7), Vector2(376.7, 134), Vector2(332.7, 161.3), Vector2(288, 132.7), Vector2(287.3, 83.3)])
	var die := Image.create_empty(98, 110, false, Image.FORMAT_RGBA8)
	for y in 110:
		for x in 98:
			var hits: int = 0
			for i in 16:
				hits += 1 if Geometry2D.is_point_in_polygon(Vector2(284 + x + (i % 4) / 4.0, 56 + y + (i / 4) / 4.0), hexagon) else 0
			var c: Color = src.get_pixel(284 + x, 56 + y)
			c.a = hits / 16.0
			die.set_pixel(x, y, c)
	_save(die, "die")
	var plate: Image = src.duplicate()
	for y in range(56, 166):
		var from: int = 298 if y < 72 else (285 if y < 82 or y > 150 else 259)
		_fill_row(plate, y, from, 390)
		if y > 84 and y < 138:
			_fill_row(plate, y, 396, 667)
	_save(_matte(plate.get_region(Rect2i(214, 18, 502, 202)), 0.16, 0.6), "roll")

# Пустая рамка квадратной кнопки: знаки «+» и «−» поверх рисует игра
func _blank_button(img: Image) -> void:
	for y in range(20, 79):
		_fill_row(img, y, 24, 84)
	_save(img, "btn_blank")

# Слой клеток: слово на старте рисует игра (СТАРТ / START)
func _cells(img: Image) -> void:
	for y in range(1121, 1152):
		var sum := Color(0, 0, 0, 0)
		var n: int = 0
		for x in range(660, 748):
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.5 and c.b > 0.86:
				sum += c
				n += 1
		if n > 0:
			for x in range(648, 760):
				if img.get_pixel(x, y).a > 0.5 and Vector2((x - 703.0) / 64.0, (y - 1136.0) / 19.0).length() < 1.0:
					img.set_pixel(x, y, sum / n)
	_layer(img, "res://assets/PvP_Cells.png")

func _layer(img: Image, path: String) -> void:
	img.resize(LAYER_SIZE.x, LAYER_SIZE.y, Image.INTERPOLATE_LANCZOS)
	img.save_png(path)
	print(path, " ", img.get_size())
