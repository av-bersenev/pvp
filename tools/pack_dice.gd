extends SceneTree
# Перепаковка кубика друга «InkRoll_640x400» (партия 25.12.2026, диагональный бросок) в assets/art/ui/dice/.
# У друга 6 папок roll_<грань> по 56 кадров 640×400: кубик с тенью занимает в кадре малую часть и едет по диагонали.
# Здесь из каждого кадра берётся только место, где что-то нарисовано (одно и то же для всех шести граней), и кадры
# складываются в лист 8×7. Где лежала вырезка, печатается таблицей AT: её место — DiceOverlay.AT, размер — DiceOverlay.CUT.
# Запуск:
#   godot --headless --path . --script res://tools/pack_dice.gd -- [--input=…/InkRoll_640x400] [--output=res://assets/art/ui/dice]
# Потом --import; в .import листов — compress/mode=1 (как у эффектов). Код выхода 0 — все 6 файлов записаны.

const FRAME := Vector2i(640, 400)
const GRID := Vector2i(8, 7)

func _initialize() -> void:
	var args: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	var from: String = str(args.get("input", "res://assets/incoming/25.12.2026/InkRoll_640x400"))
	var to: String = str(args.get("output", "res://assets/art/ui/dice"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to))
	var count: int = GRID.x * GRID.y
	var frames: Array[Image] = [] # грань за гранью, по count кадров
	var used: Array[Rect2i] = []
	used.resize(count)
	for face in range(1, 7):
		for k in count:
			var img := Image.load_from_file(ProjectSettings.globalize_path("%s/roll_%d/roll_%d_%03d.png" % [from, face, face, k]))
			if img == null or img.get_size() != FRAME:
				printerr("нет кадра %d грани %d или размер не %s" % [k, face, FRAME])
				quit(1)
				return
			img.convert(Image.FORMAT_RGBA8)
			frames.append(img)
			var r: Rect2i = img.get_used_rect()
			used[k] = r if used[k].size == Vector2i.ZERO else used[k].merge(r)
	var cut := Vector2i.ZERO
	for r in used:
		cut = Vector2i(maxi(cut.x, r.size.x), maxi(cut.y, r.size.y))
	var at: Array[Vector2i] = []
	for r in used: # вырезка не выходит за кадр
		at.append(Vector2i(mini(r.position.x, FRAME.x - cut.x), mini(r.position.y, FRAME.y - cut.y)))
	for face in range(1, 7):
		var sheet := Image.create_empty(cut.x * GRID.x, cut.y * GRID.y, false, Image.FORMAT_RGBA8)
		for k in count:
			var cell := Vector2i(k % GRID.x, k / GRID.x)
			sheet.blit_rect(frames[(face - 1) * count + k], Rect2i(at[k], cut), cell * cut)
		var path: String = "%s/ink_diagonal_%d.webp" % [to, face]
		if sheet.save_webp(path, true, 0.92) != OK:
			printerr("не удалось записать ", path)
			quit(1)
			return
		print("Грань %d: %s %s" % [face, path, sheet.get_size()])
	print("CUT := Vector2(%d, %d)" % [cut.x, cut.y])
	print("AT := [", ", ".join(at.map(func(v): return "Vector2(%d, %d)" % [v.x, v.y])), "]")
	quit(0)
