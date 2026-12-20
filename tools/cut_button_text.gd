extends SceneTree
# Вырезает надпись из картинки кнопки: всё между боковыми украшениями заливается копией одной колонки пикселей
# без текста (рамка и градиент плашки по горизонтали однородны). Дальше плашка растягивается как nine-patch,
# а подпись рисует игра из translations.csv.
# Запуск:
#   godot --headless --path . --script res://tools/cut_button_text.gd -- --input=<png> --output=<png> [--margin=75]
#   --margin  ширина нетронутых краёв слева и справа, px (углы и ромбики)

func _initialize() -> void:
	var args: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	var img := Image.load_from_file(str(args.get("input", "")))
	if img == null or not args.has("output"):
		printerr("Нужны --input=<png> и --output=<png>")
		quit(2)
		return
	img.convert(Image.FORMAT_RGBA8)
	var margin: int = int(args.get("margin", "75"))
	for x in range(margin + 1, img.get_width() - margin):
		img.blit_rect(img, Rect2i(margin, 0, 1, img.get_height()), Vector2i(x, 0))
	img.save_png(str(args["output"]))
	print("Плашка без текста: ", args["output"], " ", img.get_size())
	quit()
