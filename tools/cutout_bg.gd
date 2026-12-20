extends SceneTree
# Вырезание градиентного фона у нарисованных кадров (сетка кадров на PNG): заливка от краёв области кадра.
# Пиксель фона присоединяется к заливке, если он почти не отличается от соседа (плавный градиент и свечение)
# и не слишком тёмный, чёрный контур героя резким перепадом останавливает заливку.
# Запуск:
#   godot --headless --path . --script res://tools/cutout_bg.gd -- --input=<png> --output=<png> [--grid=3x2]
#       [--step=0.05] [--min-luma=0.10] [--erode=1]
#   --grid     колонки×строки сетки кадров (по умолчанию 1x1)
#   --step     допустимый перепад цвета между соседними пикселями фона (евклид RGB, 0..1)
#   --min-luma пиксели темнее считаются контуром и фоном не бывают
#   --erode    на сколько пикселей «съесть» светлую каёмку фона по краю фигуры
# Код выхода 0: файл записан.

func _initialize() -> void:
	_run.call_deferred()

func _args() -> Dictionary:
	var out: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out

func _luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114

func _dist(a: Color, b: Color) -> float:
	return sqrt((a.r - b.r) * (a.r - b.r) + (a.g - b.g) * (a.g - b.g) + (a.b - b.b) * (a.b - b.b))

func _run() -> void:
	var args: Dictionary = _args()
	if not args.has("input") or not args.has("output"):
		printerr("Нужны --input=<png> и --output=<png>")
		quit(2)
		return
	var img := Image.load_from_file(str(args["input"]))
	if img == null:
		printerr("Не открылся файл: " + str(args["input"]))
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var grid_parts: PackedStringArray = str(args.get("grid", "1x1")).to_lower().split("x")
	var cols: int = int(grid_parts[0])
	var rows: int = int(grid_parts[1])
	var step_tol: float = float(args.get("step", "0.05"))
	var min_luma: float = float(args.get("min-luma", "0.10"))
	var erode: int = int(args.get("erode", "1"))
	var cw: int = img.get_width() / cols
	var ch: int = img.get_height() / rows
	for r in rows:
		for c in cols:
			_cut_cell(img, Rect2i(c * cw, r * ch, cw, ch), step_tol, min_luma, erode)
	img.save_png(str(args["output"]))
	print("Записано: ", args["output"])
	quit(0)

# Рамка непрозрачной части ячейки
func _opaque_bbox(img: Image, cell: Rect2i) -> Rect2i:
	var x0: int = cell.end.x
	var y0: int = cell.end.y
	var x1: int = cell.position.x
	var y1: int = cell.position.y
	for y in range(cell.position.y, cell.end.y):
		for x in range(cell.position.x, cell.end.x):
			if img.get_pixel(x, y).a > 0.5:
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	if x1 < x0:
		return Rect2i()
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)

func _cut_cell(img: Image, cell: Rect2i, step_tol: float, min_luma: float, erode: int) -> void:
	var box: Rect2i = _opaque_bbox(img, cell)
	if box.size == Vector2i.ZERO:
		return
	var bg := {} # пиксель → true
	var queue: Array[Vector2i] = []
	for x in range(box.position.x, box.end.x):
		queue.append(Vector2i(x, box.position.y))
		queue.append(Vector2i(x, box.end.y - 1))
	for y in range(box.position.y, box.end.y):
		queue.append(Vector2i(box.position.x, y))
		queue.append(Vector2i(box.end.x - 1, y))
	for q in queue:
		bg[q] = true
	var head: int = 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var cc: Color = img.get_pixelv(cur)
		for d in dirs:
			var n: Vector2i = cur + d
			if not box.has_point(n) or bg.has(n):
				continue
			var nc: Color = img.get_pixelv(n)
			if _luma(nc) < min_luma or _dist(cc, nc) > step_tol:
				continue
			bg[n] = true
			queue.append(n)
	# вырезаем фон и очищаем всё, что вне рамки
	for y in range(cell.position.y, cell.end.y):
		for x in range(cell.position.x, cell.end.x):
			var v := Vector2i(x, y)
			if bg.has(v) or not box.has_point(v):
				img.set_pixelv(v, Color(0, 0, 0, 0))
	# светлая каёмка фона по краю фигуры: съедаем erode пикселей
	for i in erode:
		var kill: Array[Vector2i] = []
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var v := Vector2i(x, y)
				if img.get_pixelv(v).a < 0.5:
					continue
				for d in dirs:
					var n: Vector2i = v + d
					if not cell.has_point(n) or img.get_pixelv(n).a < 0.5:
						kill.append(v)
						break
		for v in kill:
			img.set_pixelv(v, Color(0, 0, 0, 0))
	_drop_dark_specks(img, cell)
	print("ячейка ", cell, ": фон ", bg.size(), " px из ", box.size.x * box.size.y)

# Тёмные обрывки угла рамки (виньетка) — отдельные кусочки темнее 0.2 и меньше 3000 px
func _drop_dark_specks(img: Image, cell: Rect2i) -> void:
	var seen := {}
	var dirs8: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	for y in range(cell.position.y, cell.end.y):
		for x in range(cell.position.x, cell.end.x):
			var start := Vector2i(x, y)
			if seen.has(start) or img.get_pixelv(start).a < 0.5:
				continue
			var comp: Array[Vector2i] = [start]
			seen[start] = true
			var i: int = 0
			var luma_sum: float = 0.0
			while i < comp.size():
				var cur: Vector2i = comp[i]
				i += 1
				luma_sum += _luma(img.get_pixelv(cur))
				for d in dirs8:
					var n: Vector2i = cur + d
					if cell.has_point(n) and not seen.has(n) and img.get_pixelv(n).a >= 0.5:
						seen[n] = true
						comp.append(n)
			if comp.size() < 3000 and luma_sum / comp.size() < 0.2:
				for v in comp:
					img.set_pixelv(v, Color(0, 0, 0, 0))
