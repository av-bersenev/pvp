extends SceneTree
# Картинки артефактов от друга (прозрачные, разного размера) → квадраты SIDE×SIDE в assets/art/artifacts/art_<id>.png.
# Предмет масштабируется по большей стороне (и вверх, и вниз) и ставится по центру: все иконки одного размера.
# Запуск: godot --headless --path . --script res://tools/pack_artifact_art.gd -- <папка с art/*.png>
# Шлем сомнений (helm_of_doubt) — картинка артефакта void_lasso; Куклы Вуду и Гарпуна клана в игре пока нет.
const SIDE: int = 512
const DST := "res://assets/art/artifacts/art_%s.png"
const RENAMED := {"helm_of_doubt": "void_lasso"}
const SKIP := ["voodoo_doll", "clan_harpoon"]

func _initialize() -> void:
	var dir_path: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("нет папки: " + dir_path)
		quit(1)
		return
	var count: int = 0
	for file in dir.get_files():
		if not file.ends_with(".png"):
			continue
		var id: String = file.get_basename()
		if id in SKIP:
			continue
		id = RENAMED.get(id, id)
		var img := Image.load_from_file(dir_path.path_join(file))
		img.convert(Image.FORMAT_RGBA8)
		var k: float = float(SIDE) / maxf(img.get_width(), img.get_height())
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		var out := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
		out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i((SIDE - img.get_width()) / 2, (SIDE - img.get_height()) / 2))
		out.save_png(ProjectSettings.globalize_path(DST % id))
		count += 1
	print("картинок артефактов: ", count)
	quit()
