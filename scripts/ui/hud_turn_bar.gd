@tool
extends Control
# Строка хода: плашка по центру и золотые крылья до краёв экрана. На широком экране тянутся только прямые
# участки крыльев, сама плашка и скругления не искажаются.

const TEX: Texture2D = preload("res://assets/art/ui/hud/turn_bar.png")
const K: float = 1080.0 / 941.0 # рисунок сделан под ширину 941
const CORNER: float = 62.0
const PLATE := Vector2(176.0, 765.0) # края плашки с ромбами на рисунке

func _draw() -> void:
	var h: float = TEX.get_height()
	var w: float = TEX.get_width()
	var plate_w: float = (PLATE.y - PLATE.x) * K
	var x0: float = (size.x - plate_w) / 2.0
	var c: float = CORNER * K
	_part(0.0, CORNER, 0.0, c, h)
	_part(CORNER, PLATE.x, c, x0, h)
	_part(PLATE.x, PLATE.y, x0, x0 + plate_w, h)
	_part(PLATE.y, w - CORNER, x0 + plate_w, size.x - c, h)
	_part(w - CORNER, w, size.x - c, size.x, h)

func _part(from: float, to: float, x0: float, x1: float, h: float) -> void:
	if x1 > x0:
		draw_texture_rect_region(TEX, Rect2(x0, 0, x1 - x0, h * K), Rect2(from, 0, to - from, h))
