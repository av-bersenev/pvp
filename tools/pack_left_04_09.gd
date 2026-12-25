extends SceneTree
# Упаковка папки друга «PvP_Left_04_09» (Партия 25.12.2026) в assets/art/world/.
# Запуск: godot --headless --path . --script res://tools/pack_left_04_09.gd
#   • две летучие мыши у клетки 4 слева: четыре кадра 1152×408 → лист 2×2 по 768×272;
#   • камень на клетке 9 слева: слои ground (под героем) и impact (над ним) по 85 кадров 720×520. В листы идёт только
#     прямоугольник, где в слое вообще что-то нарисовано, уменьшенный в SCALE раз, и только непустые кадры подряд.
#     Числа для RockFX (первый кадр, сколько, где лежит вырезка) печатаются в конце.
# Папка assets/incoming/ в игре не читается: туда смотрит только этот инструмент.
const SRC := "res://assets/incoming/25.12.2026/PvP_Left_04_09/"
const DST := "res://assets/art/world/"
const BAT := Vector2i(768, 272)
const SCALE: float = 0.75
const MAX_W: int = 4096

func _initialize() -> void:
	var bats := Image.create_empty(BAT.x * 2, BAT.y * 2, false, Image.FORMAT_RGBA8)
	for i in 4:
		bats.blit_rect(_small(_open("04/bat_%d.png" % i), BAT), Rect2i(Vector2i.ZERO, BAT), Vector2i(i % 2, i / 2) * BAT)
	_save(bats, "npc_bats_pair_idle.png")
	_layer("ground", "obj_rock_fall_ground.png")
	_layer("impact", "obj_rock_fall_impact.png")
	quit(0)

func _open(file: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC + file))
	if img == null:
		printerr("нет файла ", SRC + file)
		quit(1)
	img.convert(Image.FORMAT_RGBA8)
	return img

func _layer(sub: String, file: String) -> void:
	var frames: Array[Image] = []
	var first: int = -1
	var last: int = -1
	var box := Rect2i()
	for i in 85:
		var img: Image = _open("09/%s/%03d.png" % [sub, i])
		frames.append(img)
		var seen := BitMap.new()
		seen.create_from_image_alpha(img, 0.03) # еле заметная пыль в пустых кадрах не считается
		if seen.get_true_bit_count() == 0:
			continue
		var used: Rect2i = img.get_used_rect()
		first = i if first < 0 else first
		last = i
		box = used if box.size == Vector2i.ZERO else box.merge(used)
	box = box.grow(2).intersection(Rect2i(0, 0, 720, 520))
	var cell := Vector2i((Vector2(box.size) * SCALE).ceil())
	var count: int = last - first + 1
	var cols: int = mini(count, MAX_W / cell.x)
	var rows: int = ceili(float(count) / cols)
	var sheet := Image.create_empty(cols * cell.x, rows * cell.y, false, Image.FORMAT_RGBA8)
	for k in count:
		sheet.blit_rect(_small(frames[first + k].get_region(box), cell), Rect2i(Vector2i.ZERO, cell), Vector2i(k % cols, k / cols) * cell)
	_save(sheet, file)
	print("  %s: первый кадр %d, кадров %d, вырезка %s, сетка %d×%d" % [sub, first, count, box, cols, rows])

# Уменьшить кадр: цвет умножен на альфу, чтобы у краёв не было тёмной каймы
func _small(img: Image, to: Vector2i) -> Image:
	img.premultiply_alpha()
	img.resize(to.x, to.y, Image.INTERPOLATE_LANCZOS)
	for y in to.y:
		for x in to.x:
			var c: Color = img.get_pixel(x, y)
			if c.a <= 0.004:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				img.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), minf(c.a, 1.0)))
	return img

func _save(img: Image, file: String) -> void:
	img.save_png(ProjectSettings.globalize_path(DST + file))
	print("  ", file, " ", img.get_size())
