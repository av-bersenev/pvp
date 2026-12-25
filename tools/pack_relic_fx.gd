extends SceneTree
# Собирает листы эффектов артефактов 07–20 из комплектов художника в один ужатый лист на слой (webp) и пишет
# таблицу раскладки scripts/fx/relic_sheets.gd. Что брать — tools/relic_fx_manifest.json:
#   {"id", "name", "files": [...], "grid": [столбцы, строки], "cell": [w, h], "pivot": [x, y], "frames": n, "step": m, "k": масштаб}
# step — брать каждый m-й кадр (ролики в игре идут вдвое быстрее, лишние кадры не нужны). Рисует слои RelicFX
# в исходных пикселях художника, поэтому точки привязки пересчитывать не надо.
# src — папка комплекта, если не SRC. Запуск: godot --headless --path . --script res://tools/pack_relic_fx.gd [-- --only=id,id]
# затем --import. С --only пересобираются только эти артефакты, строки остальных остаются в таблице как есть.

const SRC := "res://assets/incoming/22.12.2026/"
const DST := "res://assets/art/fx/"
const MAX_W := 4096

func _initialize() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/relic_fx_manifest.json"))
	var table: Dictionary = {}
	var total: int = 0
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = Array(arg.get_slice("=", 1).split(","))
	for e in rows:
		if not only.is_empty() and not (e["id"] in only):
			var key: String = "%s/%s" % [e["id"], e["name"]]
			table[key] = RelicSheets.DATA[key]
			continue
		var cell := Vector2i(int(e["cell"][0]), int(e["cell"][1]))
		var small := Vector2i(maxi(1, roundi(cell.x * float(e["k"]))), maxi(1, roundi(cell.y * float(e["k"]))))
		var grid := Vector2i(int(e["grid"][0]), int(e["grid"][1]))
		var picks: Array = range(0, int(e["frames"]), int(e["step"]))
		var cols: int = clampi(ceili(sqrt(float(picks.size()) * small.y / small.x)), 1, mini(picks.size(), MAX_W / small.x))
		var out := Image.create(cols * small.x, ceili(float(picks.size()) / cols) * small.y, false, Image.FORMAT_RGBA8)
		var sheets: Array = []
		for f in e["files"]:
			var img := Image.load_from_file(ProjectSettings.globalize_path(str(e.get("src", SRC)) + f))
			if img == null:
				printerr("Нет файла ", f)
				quit(1)
				return
			img.convert(Image.FORMAT_RGBA8)
			sheets.append(img)
		var per: int = grid.x * grid.y
		for i in picks.size():
			var n: int = picks[i]
			var cut: Image = sheets[n / per].get_region(Rect2i(Vector2i(n % per % grid.x, n % per / grid.x) * cell, cell))
			cut.premultiply_alpha()
			cut.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
			for y in small.y: # обратно из умноженного на альфу цвета
				for x in small.x:
					var c: Color = cut.get_pixel(x, y)
					if c.a > 0.004:
						cut.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))
					else:
						cut.set_pixel(x, y, Color(0, 0, 0, 0))
			out.blit_rect(cut, Rect2i(Vector2i.ZERO, small), Vector2i(i % cols, i / cols) * small)
		var dir: String = DST + str(e["id"])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var path: String = "%s/%s.webp" % [dir, e["name"]]
		out.save_webp(path, true, 0.9)
		total += out.get_width() * out.get_height() * 4
		table["%s/%s" % [e["id"], e["name"]]] = [Vector2(cell), Vector2(float(e["pivot"][0]), float(e["pivot"][1])), cols, picks.size(), int(e["step"])]
	var text: String = "class_name RelicSheets\n# Создан tools/pack_relic_fx.gd, руками не править.\n# лист → [кадр в пикселях художника, опорная точка, столбцов, кадров, шаг по кадрам художника]\nconst DATA: Dictionary = {\n"
	for key in table:
		var v: Array = table[key]
		text += "\t\"%s\": [Vector2%s, Vector2%s, %d, %d, %d],\n" % [key, v[0], v[1], v[2], v[3], v[4]]
	var file := FileAccess.open("res://scripts/fx/relic_sheets.gd", FileAccess.WRITE)
	file.store_string(text + "}\n")
	print("Листов: %d, в памяти %.1f МБ" % [table.size(), total / 1048576.0])
	quit()
