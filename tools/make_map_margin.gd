extends SceneTree
# Поля вокруг карты: продолжение рисунка за её краями, чтобы при «Весь стол» на любом экране не было пустых тёмных полос.
# Край карты отражается наружу, дальше от края размывается и темнеет. Картинка в 4 раза мельче карты (размытию мелочи не нужны).
# Запуск: godot --headless --path . --script res://tools/make_map_margin.gd  → assets/art/world/map_margin.png
# Геометрию (QUARTER, MARGIN_PX) держите равной константам MAP_MARGIN_* в scripts/game_board.gd.
const SRC := "res://assets/PvP_Map.png"
const DST := "res://assets/art/world/map_margin.png"
const QUARTER: int = 4 # во сколько раз картинка мельче карты
const MARGIN_PX := Vector2i(190, 142) # поля слева-справа и сверху-снизу в пикселях этой картинки (≈ 401 и 300 единиц мира)
const BLUR_DIV: int = 10 # размытие: уменьшить в 10 раз и растянуть назад
const BLUR_FROM: float = 6.0 # от какой глубины поля (px) начинается размытие
const BLUR_FULL: float = 60.0 # с какой глубины размыто полностью
const DARK_FULL: float = 170.0 # на этой глубине поле темнее на DARK_MAX
const DARK_MAX: float = 0.5

func _initialize() -> void:
	var src := Image.load_from_file(SRC)
	if src == null:
		push_error("нет файла " + SRC)
		quit(1)
		return
	src.convert(Image.FORMAT_RGB8)
	var w: int = src.get_width() / QUARTER
	var h: int = src.get_height() / QUARTER
	src.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var cw: int = w + MARGIN_PX.x * 2
	var ch: int = h + MARGIN_PX.y * 2
	var sharp := Image.create(cw, ch, false, Image.FORMAT_RGB8)
	for y in ch:
		var sy: int = _reflect(y - MARGIN_PX.y, h)
		for x in cw:
			sharp.set_pixel(x, y, src.get_pixel(_reflect(x - MARGIN_PX.x, w), sy))
	var blur := sharp.duplicate() as Image
	blur.resize(cw / BLUR_DIV, ch / BLUR_DIV, Image.INTERPOLATE_LANCZOS)
	blur.resize(cw, ch, Image.INTERPOLATE_CUBIC)
	var out := Image.create(cw, ch, false, Image.FORMAT_RGB8)
	for y in ch:
		var dy: int = maxi(0, maxi(MARGIN_PX.y - y, y - (MARGIN_PX.y + h - 1)))
		for x in cw:
			var dx: int = maxi(0, maxi(MARGIN_PX.x - x, x - (MARGIN_PX.x + w - 1)))
			var d: float = Vector2(dx, dy).length()
			var c: Color = sharp.get_pixel(x, y)
			if d > 0.0:
				c = c.lerp(blur.get_pixel(x, y), smoothstep(BLUR_FROM, BLUR_FULL, d))
				c = c.darkened(DARK_MAX * smoothstep(0.0, DARK_FULL, d))
			out.set_pixel(x, y, c)
	out.save_png(ProjectSettings.globalize_path(DST))
	print("поля карты: ", out.get_size())
	quit()

# Отражение координаты от краёв [0, n): −3 → 3, n+2 → n−3
static func _reflect(v: int, n: int) -> int:
	if v < 0:
		v = -v
	if v >= n:
		v = 2 * n - 2 - v
	return clampi(v, 0, n - 1)
