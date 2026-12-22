extends SceneTree
# Карта от художника меньше рабочего размера: увеличивает её до 2048×2979 (координаты клеток и предметов не меняются).
# Запуск: godot --headless --path . --script res://tools/upscale_map.gd -- --src=<путь к картинке>  → assets/PvP_Map.png
# Когда придёт карта в полном размере, её кладут вместо файла напрямую. После замены: make_map_margin.gd и make_pit_front.gd.
const DST := "res://assets/PvP_Map.png"
const SIZE := Vector2i(2048, 2979)

func _initialize() -> void:
	var path: String = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			path = a.substr(6)
	var img := Image.load_from_file(path) if not path.is_empty() else null
	if img == null:
		push_error("нет картинки: --src=<путь>")
		quit(1)
		return
	img.convert(Image.FORMAT_RGB8)
	var was: Vector2i = img.get_size()
	if absf(float(was.x) / was.y - float(SIZE.x) / SIZE.y) > 0.002:
		push_error("другие пропорции: %s" % was)
		quit(1)
		return
	img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	img.save_png(ProjectSettings.globalize_path(DST))
	print("карта: ", was, " → ", img.get_size())
	quit()
