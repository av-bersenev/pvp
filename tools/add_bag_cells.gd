extends SceneTree
# Клетки с мешком (мини-артефакты, 25.12.2026): левые 11 и 17, правые 9 и 15 в assets/PvP_Cells.png.
# Мешок берётся из слоя друга (1040×1513), а кружок — наш зелёный от клетки «?»: он чётче и с такой же боковиной, как у соседей.
# Остальные клетки не меняются. Повторный запуск ничего не портит. После запуска — --import.
# Запуск: godot --headless --path . --script res://tools/add_bag_cells.gd -- --cells=<PvP_Cells_Mini_Artifacts.png>

const LAYER: String = "res://assets/PvP_Cells.png"
const SOURCE := Vector2i(757, 1075) # левая клетка 16, «?»: пиксели нашего слоя 2048×2979
const TARGETS: Array[Vector2i] = [Vector2i(586, 1079), Vector2i(531, 1283), Vector2i(1164, 1077), Vector2i(1725, 1284)]
const BAG := Rect2i(284, 535, 30, 29) # мешок на левой клетке 17 в слое друга
const FIELD := Vector2(299, 548.8) # середина зелёного поля этой клетки, за его краем — ободок, он не нужен
const FIELD_R := Vector2(18.0, 13.6)
const BAG_HEIGHT: float = 47.0 # в нашем слое

func _initialize() -> void:
	var from: String = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cells="):
			from = a.trim_prefix("--cells=")
	var path: String = ProjectSettings.globalize_path(LAYER)
	var layer := Image.load_from_file(path)
	var art := Image.load_from_file(from)
	if layer == null or art == null:
		push_error("нет слоя клеток или файла друга: " + from)
		quit(1)
		return
	layer.convert(Image.FORMAT_RGBA8)
	art.convert(Image.FORMAT_RGBA8)
	var spot: Rect2i = _oval(layer, SOURCE)
	var cell: Image = _blank(layer.get_region(spot))
	var bag: Image = _bag(art)
	cell.blend_rect(bag, Rect2i(Vector2i.ZERO, bag.get_size()), Vector2i((cell.get_width() - bag.get_width()) / 2, roundi((cell.get_height() - 5 - bag.get_height()) / 2.0)))
	for at in TARGETS:
		var old: Rect2i = _oval(layer, at)
		layer.fill_rect(old, Color(0, 0, 0, 0))
		layer.blit_rect(cell, Rect2i(Vector2i.ZERO, cell.get_size()), old.position + (old.size - cell.get_size()) / 2)
		print("мешок: ", old)
	layer.save_png(path)
	quit()

# Границы кружка вокруг точки: всё непрозрачное, что с ней связано
func _oval(img: Image, at: Vector2i) -> Rect2i:
	var box := Rect2i(at, Vector2i.ONE)
	var seen: Dictionary = {at: true}
	var queue: Array[Vector2i] = [at]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		box = box.expand(p).expand(p + Vector2i.ONE)
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q: Vector2i = p + d
			if not seen.has(q) and img.get_pixelv(q).a > 0.02:
				seen[q] = true
				queue.append(q)
	return box

# Стереть «?»: каждая строка середины закрашивается цветом соседних чистых пикселей
func _blank(img: Image) -> Image:
	var c: int = img.get_width() / 2
	for y in range(9, 50):
		var left: Color = img.get_pixel(c - 17, y)
		var right: Color = img.get_pixel(c + 17, y)
		for x in range(c - 15, c + 16):
			img.set_pixel(x, y, left.lerp(right, (x - c + 15) / 30.0))
	return img

# Мешок без зелёного поля: зелень убирается заливкой от краёв, тёмный контур на границе остаётся полупрозрачным
func _bag(art: Image) -> Image:
	var img: Image = art.get_region(BAG)
	var green: Color = img.get_pixel(1, BAG.size.y / 2)
	var size: Vector2i = img.get_size()
	var seen: Dictionary = {}
	var queue: Array[Vector2i] = []
	for y in size.y:
		for x in [0, size.x - 1]:
			queue.append(Vector2i(x, y))
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		if seen.has(p) or not Rect2i(Vector2i.ZERO, size).has_point(p):
			continue
		var c: Color = img.get_pixelv(p)
		var ink: float = clampf((green.g - c.g) / (green.g - 0.2), 0.0, 1.0) if c.g > c.r else 1.0 # зелёный → тёмный контур
		seen[p] = ink
		if ink < 0.5:
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				queue.append(p + d)
	for y in size.y:
		for x in size.x:
			var p := Vector2i(x, y)
			var ink: float = seen.get(p, 1.0) # до середины мешка заливка не дошла
			if ((Vector2(BAG.position + p) + Vector2(0.5, 0.5) - FIELD) / FIELD_R).length() > 1.0:
				ink = 0.0
			img.set_pixelv(p, Color(img.get_pixelv(p), 1.0) if ink >= 1.0 else Color(0.13, 0.08, 0.1, smoothstep(0.12, 0.8, ink)))
	var k: float = BAG_HEIGHT / size.y
	img.resize(roundi(size.x * k), roundi(BAG_HEIGHT), Image.INTERPOLATE_LANCZOS)
	return img
