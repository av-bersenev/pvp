extends SceneTree
# Упаковщик спрайт-листов: собирает кадры в горизонтальную полоску PNG RGBA (N*W × H).
# Запуск:
#   godot --headless --path . --script res://tools/pack_spritesheet.gd -- --input=<png|папка> --output=<out.png> \
#       [--grid=2x2] [--frames=N] [--size=256x256] [--align=bottom|center] [--key-bg]
#   --input   PNG с сеткой кадров либо папка с пронумерованными PNG (кадры по возрастанию имени)
#   --grid    колонки×строки сетки (по умолчанию 2x2; для папки не нужен)
#   --frames  взять первые N кадров
#   --size    размер одного кадра на выходе (по умолчанию 256x256)
#   --align   bottom — ступни на 90% высоты кадра по центру X, поля 6% (по умолчанию); center — по центру (вихри, полёт)
#   --uniform-scale  единый масштаб для всех кадров листа (по макс. ширине/высоте содержимого); включён по умолчанию
#             для align=bottom, отключается --no-uniform-scale (присевший кадр не раздувается до размера остальных)
#   --key-bg  вырезать однотонный фон по цвету угловых пикселей (flood-fill)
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
	if args.has("frames"):
		frames = frames.slice(0, clampi(int(args["frames"]), 1, frames.size()))
	var uniform: bool = (align == "bottom" and not args.has("no-uniform-scale")) or args.has("uniform-scale")
	var boxes: Array[Rect2i] = []
	for img in frames:
		img.convert(Image.FORMAT_RGBA8)
		if key_bg:
			_key_out(img)
		boxes.append(img.get_used_rect())
	var shared_k: float = _shared_scale(boxes, frame_size, align) if uniform else 0.0
	var strip: Image = Image.create(frame_size.x * frames.size(), frame_size.y, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0, 0, 0, 0))
	for i in frames.size():
		var placed: Image = _place(frames[i], frame_size, align, shared_k)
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
