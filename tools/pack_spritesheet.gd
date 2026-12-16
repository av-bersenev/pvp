extends SceneTree
# Упаковщик спрайт-листов: собирает кадры в горизонтальную полоску PNG RGBA (N*W × H).
# Запуск:
#   godot --headless --path . --script res://tools/pack_spritesheet.gd -- --input=<png|папка> --output=<out.png> \
#       [--grid=2x2] [--frames=N] [--range=from..to] [--indices=0,2,5] [--size=256x256] [--align=bottom|center] [--key-bg] [--raw]
#       [--lock --match=<готовая полоска> [--ref=0] [--offset-y=N] [--scale-mul=K]]
#   --input   PNG с сеткой кадров либо папка с пронумерованными PNG (кадры по возрастанию имени)
#   --grid    колонки×строки сетки (по умолчанию 2x2; для папки не нужен)
#   --frames  взять первые N кадров
#   --range   взять кадры from..to включительно (с нуля); масштаб при этом считается по всей сетке
#   --indices взять перечисленные кадры сетки (с нуля) в этом порядке — например, без кадров-дублей
#   --lock    кадры сетки уже совмещены между собой: не обрезать и не центрировать каждый по отдельности,
#             а применить ко всем одно преобразование. Кадр --ref подгоняется под первый кадр полоски --match:
#             та же высота фигуры, та же линия и середина ступней. Масштаб и позиция совпадают у всех нарезок.
#   --offset-y  (с --lock) сдвинуть все кадры вниз на N px: прыжок не упирается в верх кадра, ступни потом выравнивает игра (feet_*)
#   --scale-mul (с --lock) фигура в K раз меньше, чем в --match: высокий замах не вылезает за кадр
#   --size    размер одного кадра на выходе (по умолчанию 256x256)
#   --align   bottom — ступни на 90% высоты кадра по центру X, поля 6% (по умолчанию); center — по центру (вихри, полёт)
#   --uniform-scale  единый масштаб для всех кадров листа (по макс. ширине/высоте содержимого); включён по умолчанию
#             для align=bottom, отключается --no-uniform-scale (присевший кадр не раздувается до размера остальных)
#   --key-bg  вырезать однотонный фон по цвету угловых пикселей (flood-fill)
#   --raw     кадры сетки берутся целиком, без обрезки и выравнивания (уже совмещены художником), и только
#             масштабируются до --size (чудища 384×384, кратер вулкана 512×384 → 256×192)
# Код выхода 0 — файл записан.

const MARGIN: float = 0.06
const FEET: float = 0.9
const KEY_TOL: float = 0.12 # допуск цвета фона (евклид по RGB, 0..1)

func _initialize() -> void:
	_run.call_deferred()

func _args() -> Dictionary:
	var out: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out

func _pair(text: String, fallback: Vector2i) -> Vector2i:
	var parts: PackedStringArray = text.to_lower().split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return fallback
	return Vector2i(int(parts[0]), int(parts[1]))

func _run() -> void:
	var args: Dictionary = _args()
	if not args.has("input") or not args.has("output"):
		printerr("Нужны --input=<png|папка> и --output=<путь.png>")
		quit(2)
		return
	var frame_size: Vector2i = _pair(str(args.get("size", "256x256")), Vector2i(256, 256))
	var align: String = str(args.get("align", "bottom"))
	var key_bg: bool = args.has("key-bg")
	var frames: Array[Image] = _load_frames(str(args["input"]), _pair(str(args.get("grid", "2x2")), Vector2i(2, 2)))
	if frames.is_empty():
		printerr("Кадры не найдены: " + str(args["input"]))
		quit(1)
		return
	for img in frames:
		img.convert(Image.FORMAT_RGBA8)
		if key_bg:
			_key_out(img)
	var lock: Dictionary = {}
	if args.has("lock"):
		var model: Image = Image.load_from_file(str(args.get("match", "")))
		var ref: int = int(args.get("ref", "0"))
		if model == null or ref < 0 or ref >= frames.size():
			printerr("--lock требует --match=<полоска> и --ref в пределах сетки")
			quit(2)
			return
		model.convert(Image.FORMAT_RGBA8)
		lock = _lock_transform(frames[ref], model.get_region(Rect2i(Vector2i.ZERO, frame_size)))
		lock["to"] += Vector2(0.0, float(args.get("offset-y", "0")))
		lock["k"] *= float(args.get("scale-mul", "1"))
	var all_frames: Array[Image] = frames
	if args.has("range"):
		var ends: PackedStringArray = str(args["range"]).split("..")
		frames = frames.slice(clampi(int(ends[0]), 0, frames.size() - 1), clampi(int(ends[ends.size() - 1]), 0, frames.size() - 1) + 1)
	if args.has("indices"):
		var picked: Array[Image] = []
		for text in str(args["indices"]).split(","):
			if not text.is_valid_int() or int(text) < 0 or int(text) >= all_frames.size():
				printerr("--indices: нет кадра «%s» (в сетке %d)" % [text, all_frames.size()])
				quit(2)
				return
			picked.append(all_frames[int(text)])
		frames = picked
	if args.has("frames"):
		frames = frames.slice(0, clampi(int(args["frames"]), 1, frames.size()))
	var uniform: bool = (align == "bottom" and not args.has("no-uniform-scale")) or args.has("uniform-scale")
	var boxes: Array[Rect2i] = []
	for img in all_frames:
		boxes.append(img.get_used_rect())
	var shared_k: float = _shared_scale(boxes, frame_size, align) if uniform else 0.0
	var strip: Image = Image.create(frame_size.x * frames.size(), frame_size.y, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0, 0, 0, 0))
	for i in frames.size():
		var placed: Image = _place_raw(frames[i], frame_size) if args.has("raw") else (_place(frames[i], frame_size, align, shared_k) if lock.is_empty() else _place_locked(frames[i], frame_size, lock))
		strip.blit_rect(placed, Rect2i(Vector2i.ZERO, frame_size), Vector2i(i * frame_size.x, 0))
	var out_path: String = str(args["output"])
	var err: int = strip.save_png(out_path)
	if err != OK:
		printerr("Не удалось записать %s (код %d)" % [out_path, err])
		quit(1)
		return
	print("Кадров: %d, полоска %d×%d, файл %s (%.1f КБ)" % [frames.size(), strip.get_width(), strip.get_height(), out_path, FileAccess.get_file_as_bytes(out_path).size() / 1024.0])
	quit(0)

func _load_frames(input: String, grid: Vector2i) -> Array[Image]:
	var out: Array[Image] = []
	if DirAccess.dir_exists_absolute(input):
		var names: Array = []
		for f in DirAccess.get_files_at(input):
			if f.to_lower().ends_with(".png"):
				names.append(f)
		names.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
		for n in names:
			var img: Image = Image.load_from_file(input.path_join(n))
			if img != null:
				out.append(img)
		return out
	var sheet: Image = Image.load_from_file(input)
	if sheet == null:
		return out
	var cw: int = sheet.get_width() / grid.x
	var ch: int = sheet.get_height() / grid.y
	for r in grid.y:
		for c in grid.x:
			out.append(sheet.get_region(Rect2i(c * cw, r * ch, cw, ch)))
	return out

# Однотонный фон по цвету угловых пикселей → прозрачный (flood-fill от углов)
func _key_out(img: Image) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var visited := PackedByteArray()
	visited.resize(w * h)
	var stack: Array[Vector2i] = []
	for corner in [Vector2i(0, 0), Vector2i(w - 1, 0), Vector2i(0, h - 1), Vector2i(w - 1, h - 1)]:
		var key: Color = img.get_pixelv(corner)
		if key.a < 0.5:
			continue
		stack.append(corner)
		while not stack.is_empty():
			var p: Vector2i = stack.pop_back()
			if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or visited[p.y * w + p.x] == 1:
				continue
			var c: Color = img.get_pixelv(p)
			if c.a > 0.0 and Vector3(c.r - key.r, c.g - key.g, c.b - key.b).length() > KEY_TOL:
				continue
			visited[p.y * w + p.x] = 1
			img.set_pixelv(p, Color(c.r, c.g, c.b, 0.0))
			stack.append(p + Vector2i(1, 0))
			stack.append(p + Vector2i(-1, 0))
			stack.append(p + Vector2i(0, 1))
			stack.append(p + Vector2i(0, -1))

# Вписывает непрозрачную часть кадра в целевой размер с полями
func _avail(size: Vector2i, align: String) -> Vector2:
	return Vector2(size.x * (1.0 - 2.0 * MARGIN), size.y * ((FEET - MARGIN) if align == "bottom" else (1.0 - 2.0 * MARGIN)))

# Единый коэффициент: по максимальным ширине и высоте содержимого среди всех кадров
func _shared_scale(boxes: Array[Rect2i], size: Vector2i, align: String) -> float:
	var max_w: int = 1
	var max_h: int = 1
	for b in boxes:
		max_w = maxi(max_w, b.size.x)
		max_h = maxi(max_h, b.size.y)
	var av: Vector2 = _avail(size, align)
	return minf(av.x / max_w, av.y / max_h)

func _place(img: Image, size: Vector2i, align: String, shared_k: float = 0.0) -> Image:
	var out: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var box: Rect2i = img.get_used_rect()
	if box.size.x <= 0 or box.size.y <= 0:
		return out
	var content: Image = img.get_region(box)
	var av: Vector2 = _avail(size, align)
	var k: float = shared_k if shared_k > 0.0 else minf(av.x / box.size.x, av.y / box.size.y)
	var nw: int = maxi(1, roundi(box.size.x * k))
	var nh: int = maxi(1, roundi(box.size.y * k))
	content.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
	var x: int = (size.x - nw) / 2
	var y: int = roundi(size.y * FEET) - nh if align == "bottom" else (size.y - nh) / 2
	out.blend_rect(content, Rect2i(Vector2i.ZERO, Vector2i(nw, nh)), Vector2i(x, y))
	return out

# --raw: весь кадр сетки целиком, масштаб до размера кадра (цвет умножается на альфу, как в --lock)
func _place_raw(img: Image, size: Vector2i) -> Image:
	var out: Image = img.duplicate()
	if out.get_size() == size:
		return out
	out.premultiply_alpha()
	out.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	for y in out.get_height():
		for x in out.get_width():
			var c: Color = out.get_pixel(x, y)
			out.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a) if c.a > 0.004 else Color(0, 0, 0, 0))
	return out

# --- режим --lock ---
# Рамка по плотным пикселям (прозрачная дымка не в счёт)
func _solid_box(img: Image, from_y: int = 0) -> Rect2i:
	var lo := Vector2i(img.get_width(), img.get_height())
	var hi := Vector2i(-1, -1)
	for y in range(from_y, img.get_height()):
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	return Rect2i(lo, hi - lo + Vector2i.ONE) if hi.x >= 0 else Rect2i()

# Опорная точка фигуры: середина обуви по X (нижние 8% роста) и нижний край по Y
func _feet_point(img: Image, box: Rect2i) -> Vector2:
	var boots: Rect2i = _solid_box(img, box.end.y - maxi(1, roundi(box.size.y * 0.08)))
	return Vector2(boots.position.x + boots.size.x / 2.0, box.end.y)

func _lock_transform(ref: Image, model: Image) -> Dictionary:
	var ref_box: Rect2i = _solid_box(ref)
	var model_box: Rect2i = _solid_box(model)
	return {"k": float(model_box.size.y) / ref_box.size.y, "from": _feet_point(ref, ref_box), "to": _feet_point(model, model_box)}

# Уменьшает весь кадр сетки и ставит опорную точку на место. Цвет умножается на альфу до сжатия,
# иначе цвет почти прозрачных пикселей даёт кайму вокруг дыма.
func _place_locked(img: Image, size: Vector2i, lock: Dictionary) -> Image:
	var k: float = lock["k"]
	var scaled: Image = img.duplicate()
	scaled.premultiply_alpha()
	scaled.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	for y in scaled.get_height():
		for x in scaled.get_width():
			var c: Color = scaled.get_pixel(x, y)
			if c.a > 0.004:
				scaled.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))
			else:
				scaled.set_pixel(x, y, Color(0, 0, 0, 0))
	var out: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var at: Vector2i = Vector2i((lock["to"] - lock["from"] * k).round())
	out.blit_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), at)
	var used: Rect2i = _solid_box(scaled)
	if used.size.x > 0 and not Rect2i(Vector2i.ZERO, size).encloses(Rect2i(used.position + at, used.size)):
		printerr("Внимание: содержимое кадра не помещается в %s: %s" % [str(size), str(Rect2i(used.position + at, used.size))])
	return out
