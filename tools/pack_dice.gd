extends SceneTree
# Перепаковка рисованного кубика dice_ink: 6 листов 4096×4096 (8×8 кадров 512×512, кадр 0 пустой)
# → 6 листов 2048×1024 (8×4 кадра 256×256). Берётся каждый 2-й кадр начиная с 1 (1, 3, …, 63):
# полное кувыркание и финальная грань сохраняются. Кадр уменьшается целиком (Lanczos, цвет умножен на альфу,
# чтобы встроенная полупрозрачная тень не дала тёмной каймы), без обрезки и сдвига — кубик остаётся по центру.
# Запуск:
#   godot --headless --path . --script res://tools/pack_dice.gd -- [--input=res://assets/incoming/до 20.12.2026/dice_ink] [--output=res://assets/art/ui/dice]
# Код выхода 0 — все 6 файлов записаны.

const SRC_FRAME: int = 512
const SRC_COLS: int = 8
const OUT_FRAME: int = 256
const OUT_COLS: int = 8
const OUT_ROWS: int = 4
const FIRST: int = 1
const STEP: int = 2

func _initialize() -> void:
	_run.call_deferred()

func _args() -> Dictionary:
	var out: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out

func _run() -> void:
	var args: Dictionary = _args()
	var in_dir: String = str(args.get("input", "res://assets/incoming/до 20.12.2026/dice_ink"))
	var out_dir: String = str(args.get("output", "res://assets/art/ui/dice"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	for face in range(1, 7):
		var src_path: String = ProjectSettings.globalize_path("%s/ink_roll_%d.png" % [in_dir, face])
		var src: Image = Image.load_from_file(src_path)
		if src == null or src.is_empty():
			printerr("Не найден исходник: " + src_path)
			quit(1)
			return
		src.convert(Image.FORMAT_RGBA8)
		var sheet := Image.create_empty(OUT_COLS * OUT_FRAME, OUT_ROWS * OUT_FRAME, false, Image.FORMAT_RGBA8)
		for k in OUT_COLS * OUT_ROWS:
			var idx: int = FIRST + k * STEP
			var cell := Rect2i((idx % SRC_COLS) * SRC_FRAME, (idx / SRC_COLS) * SRC_FRAME, SRC_FRAME, SRC_FRAME)
			var fr: Image = src.get_region(cell)
			fr.premultiply_alpha()
			fr.resize(OUT_FRAME, OUT_FRAME, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(fr, Rect2i(0, 0, OUT_FRAME, OUT_FRAME), Vector2i((k % OUT_COLS) * OUT_FRAME, (k / OUT_COLS) * OUT_FRAME))
		_unpremultiply(sheet)
		var out_path: String = ProjectSettings.globalize_path("%s/ink_roll_%d.png" % [out_dir, face])
		var err: int = sheet.save_png(out_path)
		if err != OK:
			printerr("Не удалось записать %s (%d)" % [out_path, err])
			quit(1)
			return
		print("Грань %d: %s (%d×%d)" % [face, out_path, sheet.get_width(), sheet.get_height()])
	quit(0)

# Обратно из «умноженной на альфу» формы; выбросы Lanczos обрезаются
func _unpremultiply(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			var a: float = clampf(c.a, 0.0, 1.0)
			if a <= 0.004:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				img.set_pixel(x, y, Color(clampf(c.r / a, 0.0, 1.0), clampf(c.g / a, 0.0, 1.0), clampf(c.b / a, 0.0, 1.0), a))
