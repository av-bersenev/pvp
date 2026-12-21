extends SceneTree
# Упаковка папки друга «PvP_Dungeon_10_Animations_Godot4» (Партия 21.12.2026) в assets/art/world/.
# Запуск: godot --headless --path . --script res://tools/pack_dungeon_objects.gd
#   • простые листы и спрайты копируются под именами проекта;
#   • «базовые» рисунки глаз и меча друг строит при каждом запуске из куска старого рисунка (fragment.png) —
#     здесь это делается один раз по его же формулам (base_art в его dungeon.gd) и кладётся в PNG;
#   • ленты эффектов кубка уменьшаются с кадра 384 до 256 пикселей (≈47 → ≈21 МБ видеопамяти телефона);
#   • лист катапульты в проекте уже есть (та же картинка), проверяется только его совпадение с листом друга.
# Папка assets/incoming/ в игре не читается: туда смотрит только этот инструмент.
const SRC := "res://assets/incoming/21.12.2026/PvP_Dungeon_10_Animations_Godot4/Godot4/"
const DST := "res://assets/art/world/"
const CUP_FRAME_SRC := 384
const CUP_FRAME_DST := 256

# Куски старого рисунка (fragment.png 709×1024; его верх — строка 400 полной карты 1087×1536): id → [прямоугольник, опорная точка]
const REGIONS := {
	"WallEyes": [Rect2i(441, 154, 100, 140), Vector2(27, 60)],
	"LowerEyes": [Rect2i(298, 890, 92, 88), Vector2(45, 24)],
	"Sword": [Rect2i(446, 700, 140, 290), Vector2(62, 112)],
}

# простые копии: файл друга → файл проекта
const COPIES := {
	"MapDetails/art/spider_sprite.png": "obj_dungeon_spider.png",
	"BlueMage/npc_blue_mage.png": "npc_blue_mage.png",
	"MapDetails/art/bat_sprite.png": "npc_bat_cave.png",
	"MapDetails/art/eyes_wall.png": "obj_wall_eyes_anim.png",
	"MapDetails/art/eyes_lower.png": "obj_floor_eyes_anim.png",
	"MapDetails/art/sword.png": "obj_sword_glint_anim.png",
	"Ballista_75/obj_catapult_right_anim_grid.png": "obj_ballista_anim.png",
	"FlyingBook/obj_flying_book_idle_grid.png": "obj_flying_book_idle.png",
	"FinishCup/obj_finish_cup.png": "obj_finish_cup.png",
}

func _initialize() -> void:
	var failed: bool = false
	for from in COPIES:
		var img := Image.load_from_file(SRC + from)
		if img == null:
			push_error("нет файла " + SRC + from)
			failed = true
			continue
		img.convert(Image.FORMAT_RGBA8)
		_save(img, COPIES[from])
	var fragment := Image.load_from_file(SRC + "MapDetails/fragment.png")
	if fragment == null:
		push_error("нет fragment.png")
		failed = true
	else:
		fragment.convert(Image.FORMAT_RGBA8)
		_save(_base_art(fragment, "WallEyes"), "obj_wall_eyes_base.png")
		_save(_base_art(fragment, "LowerEyes"), "obj_floor_eyes_base.png")
		_save(_base_art(fragment, "Sword"), "obj_sword_base.png")
	_shrink_cup("FinishCup/cup_idle.png", "obj_finish_cup_idle.png", Vector2i(8, 6))
	_shrink_cup("FinishCup/cup_win.png", "obj_finish_cup_win.png", Vector2i(8, 4))
	_check_catapult()
	print("упаковка подземных объектов: ", "ОШИБКА" if failed else "готово")
	quit(1 if failed else 0)

func _save(img: Image, file_name: String) -> void:
	img.save_png(ProjectSettings.globalize_path(DST + file_name))
	print("  ", file_name, " ", img.get_size())

# Формулы друга из dungeon.gd (base_art) без изменений: тёмные пиксели старого рисунка → непрозрачные
func _base_art(fragment: Image, id: String) -> Image:
	var rect: Rect2i = REGIONS[id][0]
	var im: Image = fragment.get_region(rect)
	im.convert(Image.FORMAT_RGBA8)
	for y in im.get_height():
		for x in im.get_width():
			var c: Color = im.get_pixel(x, y)
			var gx: int = x + rect.position.x
			var gy: int = y + rect.position.y + 400
			var alpha: float = clampf((0.82 - c.r) * 5.0, 0.0, 1.0)
			if id == "WallEyes":
				if gx < 488 and (Vector2(gx - 466, gy - 585).length() < 13.0 or Vector2(gx - 470, gy - 643).length() < 10.0):
					alpha = 1.0
				if gx > 530 or (gx > 510 and gy > 645) or (gx > 510 and gy < 563):
					alpha = 0.0
			elif id == "LowerEyes":
				if Vector2(gx - 320, gy - 1315).length() < 11.0 or Vector2(gx - 366, gy - 1315).length() < 11.0:
					alpha = 1.0
			elif id == "Sword":
				if gy < 1340 and absf(gx - 489 - (gy - 1125) * 0.145) > 25.0:
					alpha = 0.0
				if gy > 1389 - (gx - 474) * 0.265:
					alpha = 0.0
			c.a = alpha
			im.set_pixel(x, y, c)
	return im

# Лента эффектов кубка: каждый кадр 384×384 → 256×256 (та же сетка)
func _shrink_cup(from: String, to: String, grid: Vector2i) -> void:
	var src := Image.load_from_file(SRC + from)
	if src == null:
		push_error("нет файла " + SRC + from)
		return
	src.convert(Image.FORMAT_RGBA8)
	var out := Image.create(grid.x * CUP_FRAME_DST, grid.y * CUP_FRAME_DST, false, Image.FORMAT_RGBA8)
	for i in grid.x * grid.y:
		var cell := Vector2i(i % grid.x, i / grid.x)
		var frame: Image = src.get_region(Rect2i(cell * CUP_FRAME_SRC, Vector2i(CUP_FRAME_SRC, CUP_FRAME_SRC)))
		frame.resize(CUP_FRAME_DST, CUP_FRAME_DST, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(frame, Rect2i(Vector2i.ZERO, Vector2i(CUP_FRAME_DST, CUP_FRAME_DST)), cell * CUP_FRAME_DST)
	_save(out, to)

# Лист катапульты друга — сетка 7×2 по 256, в проекте та же картинка лентой 14×1: кадры должны совпасть
func _check_catapult() -> void:
	var grid := Image.load_from_file(SRC + "Catapult53/obj_catapult_left_anim_grid.png")
	var strip := Image.load_from_file(DST + "obj_catapult_left_anim.png")
	if grid == null or strip == null:
		push_error("нет листа катапульты")
		return
	grid.convert(Image.FORMAT_RGBA8)
	strip.convert(Image.FORMAT_RGBA8)
	var same: bool = strip.get_size() == Vector2i(14 * 256, 256)
	var bad: int = 0
	if same:
		for i in 14:
			var a: Image = grid.get_region(Rect2i(Vector2i(i % 7, i / 7) * 256, Vector2i(256, 256)))
			var b: Image = strip.get_region(Rect2i(Vector2i(i * 256, 0), Vector2i(256, 256)))
			if a.get_data() != b.get_data():
				bad += 1
	print("  катапульта: лист проекта ", strip.get_size(), ", кадров с отличием от листа друга: ", bad if same else "размер не тот")
