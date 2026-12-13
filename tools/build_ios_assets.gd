extends SceneTree
# Нарезает iOS-иконки и картинку Launch Screen из assets/art/ui/app_icon.png в assets/art/ui/ios/.
# Запуск: godot --headless --path . --script res://tools/build_ios_assets.gd
# Иконки строго RGB8 без альфа-канала (Apple отклоняет прозрачные); launch_logo.png — RGBA со скруглёнными углами.

const SRC := "res://assets/art/ui/app_icon.png"
const OUT := "res://assets/art/ui/ios/"
const ICONS: Dictionary = {
	"icon_1024.png": 1024, "icon_180.png": 180, "icon_167.png": 167, "icon_152.png": 152,
	"icon_120.png": 120, "icon_120_spotlight.png": 120, "icon_114.png": 114, "icon_87.png": 87,
	"icon_80.png": 80, "icon_76.png": 76, "icon_60.png": 60, "icon_58.png": 58, "icon_40.png": 40}
const LOGO_SIZE := 512
const LOGO_RADIUS := 0.2 # доля стороны

func _initialize() -> void:
	var src: Image = Image.load_from_file(ProjectSettings.globalize_path(SRC))
	if src == null:
		push_error("нет %s" % SRC)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for file_name in ICONS:
		var img: Image = src.duplicate()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(ICONS[file_name], ICONS[file_name], Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		img.save_png(ProjectSettings.globalize_path(OUT + file_name))
	var logo: Image = src.duplicate()
	logo.convert(Image.FORMAT_RGBA8)
	logo.resize(LOGO_SIZE, LOGO_SIZE, Image.INTERPOLATE_LANCZOS)
	var r: float = LOGO_SIZE * LOGO_RADIUS
	for y in LOGO_SIZE:
		for x in LOGO_SIZE:
			var dx: float = maxf(r - x - 0.5, maxf(x + 0.5 - (LOGO_SIZE - r), 0.0))
			var dy: float = maxf(r - y - 0.5, maxf(y + 0.5 - (LOGO_SIZE - r), 0.0))
			var edge: float = clampf(r - sqrt(dx * dx + dy * dy) + 0.5, 0.0, 1.0) # сглаженный край
			var c: Color = logo.get_pixel(x, y)
			c.a = edge
			logo.set_pixel(x, y, c)
	logo.save_png(ProjectSettings.globalize_path(OUT + "launch_logo.png"))
	print("iOS-ассеты записаны в ", OUT)
	quit(0)
