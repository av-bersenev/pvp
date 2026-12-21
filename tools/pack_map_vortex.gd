extends SceneTree
# Уменьшает атлас вихря меню (10×6 кадров 256×336) вдвое для карты: 10×6 кадров 128×168 → assets/art/world/obj_portal_vortex_anim.png.
# Запуск: godot --headless --path . --script res://tools/pack_map_vortex.gd
const SRC := "res://assets/art/ui/menu/vortex.png"
const DST := "res://assets/art/world/obj_portal_vortex_anim.png"
const GRID := Vector2i(10, 6)
const SRC_FRAME := Vector2i(256, 336)
const DST_FRAME := Vector2i(128, 168)

func _initialize() -> void:
	var src := Image.load_from_file(SRC)
	if src == null:
		push_error("нет файла " + SRC)
		quit(1)
		return
	src.convert(Image.FORMAT_RGBA8)
	var out := Image.create(GRID.x * DST_FRAME.x, GRID.y * DST_FRAME.y, false, Image.FORMAT_RGBA8)
	for i in GRID.x * GRID.y:
		var cell := Vector2i(i % GRID.x, i / GRID.x)
		var frame := src.get_region(Rect2i(cell * SRC_FRAME, SRC_FRAME))
		frame.resize(DST_FRAME.x, DST_FRAME.y, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(frame, Rect2i(Vector2i.ZERO, DST_FRAME), cell * DST_FRAME)
	out.save_png(ProjectSettings.globalize_path(DST))
	print("вихрь для карты: ", out.get_size())
	quit()
