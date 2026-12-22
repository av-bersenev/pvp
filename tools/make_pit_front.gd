extends SceneTree
# Передний слой ямы Короля Бездны: из PvP_Map.png вырезается всё НИЖЕ переднего края синей внутренности ямы
# (каменный бортик и красная земля), чтобы чудище стояло внутри ямы, а не поверх неё.
# Запуск: godot --headless --path . --script res://tools/make_pit_front.gd -- [--x0=600 --x1=1380 --y0=2780]
# Новая раскраска той же карты: --keep-mask — форма берётся из готового слоя, меняются только краски
# (в карте 22.12.2026 синее темнее, и поиск края по цвету ошибается).
# Выход: assets/art/world/obj_abyss_pit_front.png; позиция и размер слота печатаются в мировых единицах.

const MAP_PATH := "res://assets/PvP_Map.png"
const OUT_PATH := "res://assets/art/world/obj_abyss_pit_front.png"
const SCALE := 0.52734375

func _initialize() -> void:
	_run.call_deferred()

func _args() -> Dictionary:
	var out: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out

# Синяя внутренность ямы: синий заметно сильнее красного
func _is_pit_blue(c: Color) -> bool:
	return c.b > c.r + 0.12 and c.b > 0.30 and c.a > 0.5

func _run() -> void:
	var args: Dictionary = _args()
	var x0: int = int(args.get("x0", "600"))
	var x1: int = int(args.get("x1", "1380"))
	var y0: int = int(args.get("y0", "2780"))
	var map := Image.load_from_file(ProjectSettings.globalize_path(MAP_PATH))
	map.convert(Image.FORMAT_RGBA8)
	var y1: int = map.get_height()
	var w: int = x1 - x0
	var h: int = y1 - y0
	if args.has("keep-mask"):
		var mask := Image.load_from_file(ProjectSettings.globalize_path(OUT_PATH))
		if mask == null or mask.get_size() != Vector2i(w, h):
			push_error("готовый слой другого размера")
			quit(1)
			return
		for y in h:
			for x in w:
				var c: Color = map.get_pixel(x0 + x, y0 + y)
				c.a = mask.get_pixel(x, y).a
				mask.set_pixel(x, y, c if c.a > 0.0 else Color(0, 0, 0, 0))
		mask.save_png(ProjectSettings.globalize_path(OUT_PATH))
		print("слой перекрашен по готовой маске: ", w, "x", h)
		quit(0)
		return
	# нижний край синего по каждому столбцу
	var edge: Array[int] = []
	edge.resize(w)
	for i in w:
		edge[i] = -1
		for y in range(y1 - 1, y0 - 1, -1):
			if _is_pit_blue(map.get_pixel(x0 + i, y)):
				edge[i] = y
				break
	# столбцы без синего (вне ямы) не закрываем; края сглаживаем скользящей медианой по 15 столбцам
	var smooth: Array[int] = []
	smooth.resize(w)
	for i in w:
		var vals: Array[int] = []
		for k in range(maxi(0, i - 7), mini(w, i + 8)):
			if edge[k] >= 0:
				vals.append(edge[k])
		vals.sort()
		smooth[i] = vals[vals.size() / 2] if vals.size() >= 8 else -1
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var covered: int = 0
	for i in w:
		if smooth[i] < 0:
			continue
		var top: int = smooth[i] + 1
		for y in range(top, y1):
			var c: Color = map.get_pixel(x0 + i, y)
			var feather: float = clampf(float(y - top + 1) / 3.0, 0.0, 1.0)
			c.a = feather
			out.set_pixel(i, y - y0, c)
			covered += 1
	out.save_png(ProjectSettings.globalize_path(OUT_PATH))
	var size_world: float = maxf(w, h) * SCALE
	var center := Vector2(x0 + w / 2.0, y0 + h / 2.0) * SCALE
	print("слой: ", w, "x", h, " px, закрыто ", covered, " px; слот: pos=", center, " size=", size_world)
	var first: int = -1
	var last: int = -1
	for i in w:
		if smooth[i] >= 0:
			if first < 0: first = i
			last = i
	print("яма по x карты: ", x0 + first, "…", x0 + last, "; край на середине: ", smooth[(first + last) / 2])
	quit(0)
