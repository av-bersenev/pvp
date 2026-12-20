extends SceneTree
# Ужимает листы эффекта артефакта из комплекта художника (pvp_fx) под память телефона:
#   • каждый кадр fx/*.png уменьшается отдельно (Lanczos с умножением цвета на альфу, чтобы не было ореолов
#     и кадры не «затекали» друг в друга);
#   • ряды сетки, где по catalog.json кадров нет, отрезаются;
#   • одиночные картинки art/*.png и те из fx/, что не делятся на масштаб нацело, копируются как есть;
#   • кадры героев из роликов (art/jane, art/charlie_*) игре не нужны и не копируются;
#   • timeline.json: frame_size, pivot и mask_pivot слоёв пересчитаны, координаты ролика оставлены как были.
# Запуск:
#   godot --headless --path . --script res://tools/shrink_fx.gd -- \
#       --input="res://assets/incoming/20.12.2026/pvp_fx/04_Portal_Scroll" --id=portal_scroll \
#       --output=res://assets/art/fx/portal_scroll [--scale=0.625]

func _initialize() -> void:
	_run.call_deferred()

func _fail(message: String) -> void:
	printerr(message)
	quit(1)

func _run() -> void:
	var args: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	if not (args.has("input") and args.has("output") and args.has("id")):
		_fail("Нужны --input, --output и --id")
		return
	var input: String = str(args["input"])
	var output: String = str(args["output"])
	var k: float = float(args.get("scale", "0.625"))
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(input.get_base_dir().path_join("catalog.json")))
	if not (catalog is Dictionary) or not catalog.get("artifacts", {}).has(args["id"]):
		_fail("В catalog.json нет артефакта " + str(args["id"]))
		return
	var textures: Dictionary = catalog["artifacts"][args["id"]]["textures"]
	for sub in ["art", "fx"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.path_join(sub)))

	var before: int = 0
	var after: int = 0
	for file in textures:
		if file.begins_with("art/jane/") or file.begins_with("art/charlie_"):
			continue
		var meta: Dictionary = textures[file]
		var img := Image.load_from_file(ProjectSettings.globalize_path(input.path_join(file)))
		if img == null:
			_fail("Не найден " + file)
			return
		img.convert(Image.FORMAT_RGBA8)
		before += img.get_width() * img.get_height() * 4
		var out: Image = img
		var single_fraction: bool = int(meta["frames"]) == 1 \
			and not (Vector2(img.get_size()) * k).is_equal_approx((Vector2(img.get_size()) * k).round())
		if file.begins_with("fx/") and not single_fraction:
			var frame := Vector2i(int(meta["frame_px"][0]), int(meta["frame_px"][1]))
			var small := Vector2i(roundi(frame.x * k), roundi(frame.y * k))
			if not Vector2(small).is_equal_approx(Vector2(frame) * k):
				_fail("Масштаб %s даёт дробный кадр у %s" % [str(k), file])
				return
			var columns: int = int(meta["grid"][0])
			var rows: int = ceili(float(meta["frames"]) / columns)
			out = Image.create_empty(columns * small.x, rows * small.y, false, Image.FORMAT_RGBA8)
			for i in int(meta["frames"]):
				var cell := Vector2i(i % columns, i / columns)
				var piece: Image = img.get_region(Rect2i(cell * frame, frame))
				piece.premultiply_alpha()
				piece.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
				out.blit_rect(piece, Rect2i(Vector2i.ZERO, small), cell * small)
			_unpremultiply(out)
		after += out.get_width() * out.get_height() * 4
		if out.save_png(ProjectSettings.globalize_path(output.path_join(file))) != OK:
			_fail("Не записан " + file)
			return

	var timeline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(input.path_join("timeline.json")))
	timeline["texture_scale"] = k
	for layer in timeline.get("layers", []):
		for key in ["frame_size", "pivot"]:
			layer[key] = [layer[key][0] * k, layer[key][1] * k]
	if timeline.has("mask_pivot"):
		timeline["mask_pivot"] = [timeline["mask_pivot"][0] * k, timeline["mask_pivot"][1] * k]
	var f := FileAccess.open(output.path_join("timeline.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(timeline, "\t"))
	f.close()
	print("Память текстур: %.0f МиБ -> %.0f МиБ" % [before / 1048576.0, after / 1048576.0])
	quit(0)

func _unpremultiply(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a <= 0.004:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				img.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))
