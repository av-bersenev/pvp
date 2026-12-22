extends SceneTree
# Находит центры цветных кружков на assets/PvP_Cells.png (2048×2979) и расставляет 91 маркер клеток
# в scenes/game_board.tscn (Patch_* стоят в (0, 0), координаты абсолютные, мир шириной 1080).
# Запуск:  godot --headless --path . --script res://tools/place_cells.gd           — обновить сцену
#          godot --headless --path . --script res://tools/place_cells.gd -- --check — только проверить (код 0 — всё совпало)
# Клетки 0–31 каждой ветки и 32–90 общего трека сопоставляются с кружками по примерным центрам
# (SEEDS_*, в координатах превью 1596 px шириной) — берётся ближайший ещё не занятый кружок.

const CELLS_PATH: String = "res://assets/PvP_Cells.png"
const SCENE_PATH: String = "res://scenes/game_board.tscn"
const WORLD_W: float = 1080.0
const PREVIEW_K: float = 1.28 # превью 1596 px → оригинал 2048 px
const MAX_SNAP: float = 60.0 # допуск привязки кружка к подсказке, px оригинала
const CHECK_TOL: float = 0.1 # допуск проверки маркера, px мира

const SEEDS_LEFT: Array = [
	[798, 1287], [660, 1174], [549, 1174], [444, 1177], [330, 1171], [193, 1177], [91, 1177], [85, 1090],
	[119, 1005], [224, 998], [320, 996], [414, 998], [517, 1000], [638, 1001], [755, 911], [670, 838],
	[588, 837], [456, 838], [355, 837], [267, 761], [212, 660], [127, 575], [104, 472], [160, 359],
	[253, 358], [344, 364], [408, 465], [389, 543], [402, 664], [495, 662], [585, 679], [676, 693]]
# правая ветка: клетка 0 — общий старт; 19–22 — вертикальный столбик в правом верхнем углу
const SEEDS_RIGHT: Array = [
	[798, 1287], [905, 1182], [1018, 1150], [1127, 1173], [1207, 1177], [1402, 1178], [1485, 1157], [1546, 1109],
	[1467, 1006], [1343, 999], [1236, 998], [1127, 1000], [1010, 999], [907, 998], [849, 909], [906, 838],
	[1049, 831], [1149, 830], [1258, 831], [1460, 68], [1460, 139], [1458, 220], [1460, 318], [1543, 408],
	[1462, 405], [1378, 408], [1319, 546], [1266, 626], [1159, 667], [1087, 664], [1009, 673], [938, 694]]
const SEEDS_SHARED: Array = [ # клетки 32, 33, затем 34..89
	[798, 772], [801, 657], [89, 1454],
	[113, 1557], [217, 1557], [314, 1557], [412, 1557], [488, 1557], [596, 1557], [678, 1557], [776, 1557], [874, 1557],
	[1038, 1557], [1112, 1557], [1181, 1557], [1257, 1557], [1382, 1557], [1463, 1557],
	[1560, 1644], [1503, 1694], [1437, 1741], [1504, 1783], [1560, 1836],
	[1487, 1850], [1399, 1850], [1324, 1850], [1246, 1850], [1165, 1850], [1075, 1850], [998, 1850], [921, 1850],
	[846, 1850], [769, 1850], [687, 1850], [592, 1850], [518, 1850], [444, 1850], [367, 1850], [274, 1850],
	[197, 1850], [110, 1850], [80, 1914], [30, 1975], [104, 2010], [70, 2063], [96, 2127],
	[203, 2135], [290, 2137], [390, 2137], [521, 2137], [596, 2137], [668, 2137],
	[907, 2137], [973, 2137], [1041, 2137], [1164, 2137], [1237, 2137], [1312, 2137]]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var check: bool = "--check" in OS.get_cmdline_user_args()
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(CELLS_PATH))
	if img == null:
		push_error("Не удалось прочитать " + CELLS_PATH)
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var circles: Array = _find_circles(img)
	print("Найдено кружков: %d (ожидалось 121: старт + 2×31 + 2 + 56)" % circles.size())
	var scale: float = WORLD_W / float(img.get_width())

	# привязка подсказок к кружкам; общий старт — один кружок на обе ветки
	var used: Dictionary = {}
	var left: Array = []
	var right: Array = []
	var shared: Array = []
	var ok: bool = true
	var start: Vector2 = _snap(SEEDS_LEFT[0], circles, used)
	for i in SEEDS_LEFT.size():
		left.append(start if i == 0 else _snap(SEEDS_LEFT[i], circles, used))
	for i in SEEDS_RIGHT.size():
		right.append(start if i == 0 else _snap(SEEDS_RIGHT[i], circles, used))
	for s in SEEDS_SHARED:
		shared.append(_snap(s, circles, used))
	for arr in [left, right, shared]:
		for v in arr:
			if v.x < 0.0:
				ok = false
	print("Привязано кружков: %d (без дублей)" % used.size())
	if circles.size() != 121 or used.size() != 121:
		ok = false
	# финиш 90: правее 89 на том же Y, шаг как между 88 и 89
	var x89: Vector2 = shared[shared.size() - 1]
	var x88: Vector2 = shared[shared.size() - 2]
	shared.append(Vector2(x89.x + (x89.x - x88.x), x89.y))

	var text: String = FileAccess.get_file_as_string(SCENE_PATH)
	var changed: int = 0
	var bad: int = 0
	var groups: Array = [["Cells/Patch_P1", left, 0], ["Cells/Patch_P2", right, 0], ["Cells/Patch_Shared", shared, 32]]
	for g in groups:
		for i in g[1].size():
			var want: Vector2 = g[1][i] * scale
			var res: Array = _set_marker(text, g[0], "Cell_%d" % (i + g[2]), want, check)
			text = res[0]
			changed += res[1]
			bad += res[2]
	for patch in ["P1", "P2", "Shared"]:
		var re := RegEx.create_from_string('(\\[node name="Patch_%s" type="Node2D"[^\\n]*\\]\\nposition = Vector2\\()[^)]*(\\))' % patch)
		text = re.sub(text, "${1}0, 0${2}")
	if check:
		print("Проверка: маркеров с расхождением > %.2f px: %d" % [CHECK_TOL, bad])
		quit(0 if ok and bad == 0 else 1)
		return
	var f := FileAccess.open(SCENE_PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("Сцена обновлена: изменено маркеров %d, всего %d" % [changed, left.size() + right.size() + shared.size()])
	quit(0 if ok else 1)

# Меняет position маркера; [текст, изменён ли, расхождение больше допуска (для --check)]
func _set_marker(text: String, parent: String, name: String, want: Vector2, check: bool) -> Array:
	var re := RegEx.create_from_string('(\\[node name="%s" type="Marker2D" parent="%s"[^\\n]*\\]\\nposition = Vector2\\()([^)]*)(\\))' % [name, parent])
	var m: RegExMatch = re.search(text)
	if m == null:
		push_error("Маркер не найден: %s/%s" % [parent, name])
		return [text, 0, 1]
	var parts: PackedStringArray = m.get_string(2).split(",")
	var cur := Vector2(float(parts[0]), float(parts[1]))
	var diff: float = cur.distance_to(want)
	var bad: int = 1 if diff > CHECK_TOL + 0.05 else 0 # запись с одним знаком после запятой
	if check:
		if bad:
			print("  расхождение %s/%s: сцена %s, кружок %s" % [parent, name, str(cur), str(want)])
		return [text, 0, bad]
	var repl: String = m.get_string(1) + "%.1f, %.1f" % [want.x, want.y] + m.get_string(3)
	return [text.substr(0, m.get_start()) + repl + text.substr(m.get_end()), 1 if diff > 0.0 else 0, 0]

# Ближайший к подсказке свободный кружок (центр в px оригинала); (-1, -1), если дальше MAX_SNAP
func _snap(seed: Array, circles: Array, used: Dictionary) -> Vector2:
	var sp := Vector2(seed[0], seed[1]) * PREVIEW_K
	var best: int = -1
	var best_d: float = INF
	for i in circles.size():
		var d: float = circles[i].distance_to(sp)
		if d < best_d and not used.has(i):
			best_d = d
			best = i
	if best < 0 or best_d > MAX_SNAP:
		print("!! подсказка %s: ближайший кружок в %.0f px" % [str(seed), best_d])
		return Vector2(-1, -1)
	used[best] = true
	return circles[best]

# Центры кружков (с 22.12.2026 — овалов; старт вытянут сильнее остальных): заливка яркая, насыщенная и непрозрачная (контур и цифры тёмные). Кружок, рассечённый
# цифрой, распадается на куски — склеиваем пересекающиеся рамки.
func _find_circles(img: Image) -> Array:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var data: PackedByteArray = img.get_data()
	var mask := PackedByteArray()
	mask.resize(w * h)
	for i in w * h:
		var o: int = i * 4
		var r: int = data[o]
		var g: int = data[o + 1]
		var b: int = data[o + 2]
		var mx: int = maxi(r, maxi(g, b))
		var mn: int = mini(r, mini(g, b))
		if data[o + 3] > 130 and mx > 120 and mx - mn > 50:
			mask[i] = 1
	var boxes: Array = []
	var stack: Array = []
	for start in w * h:
		if mask[start] != 1:
			continue
		mask[start] = 2
		stack.append(start)
		var x0: int = w
		var y0: int = h
		var x1: int = 0
		var y1: int = 0
		var cnt: int = 0
		while not stack.is_empty():
			var p: int = stack.pop_back()
			var px: int = p % w
			var py: int = p / w
			cnt += 1
			x0 = mini(x0, px)
			x1 = maxi(x1, px)
			y0 = mini(y0, py)
			y1 = maxi(y1, py)
			for n in [p - 1, p + 1, p - w, p + w]:
				if n >= 0 and n < w * h and mask[n] == 1 and (absi(n % w - px) <= 1):
					mask[n] = 2
					stack.append(n)
		if cnt >= 30:
			boxes.append([x0, y0, x1 + 1, y1 + 1])
	var merged: bool = true
	while merged:
		merged = false
		for i in boxes.size():
			for j in range(i + 1, boxes.size()):
				var a: Array = boxes[i]
				var b: Array = boxes[j]
				var iw: int = mini(a[2], b[2]) - maxi(a[0], b[0])
				var ih: int = mini(a[3], b[3]) - maxi(a[1], b[1])
				var small: int = mini((a[2] - a[0]) * (a[3] - a[1]), (b[2] - b[0]) * (b[3] - b[1]))
				if iw > 0 and ih > 0 and iw * ih > 0.3 * small:
					boxes[i] = [mini(a[0], b[0]), mini(a[1], b[1]), maxi(a[2], b[2]), maxi(a[3], b[3])]
					boxes.remove_at(j)
					merged = true
					break
			if merged:
				break
	var out: Array = []
	for bx in boxes:
		var bw: int = bx[2] - bx[0]
		var bh: int = bx[3] - bx[1]
		if bw * bh < 600 or bh > 1.6 * bw or bw > 4.2 * bh:
			continue
		out.append(Vector2((bx[0] + bx[2]) / 2.0, (bx[1] + bx[3]) / 2.0))
	return out
