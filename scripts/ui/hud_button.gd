@tool
extends Button
# Главная золотая кнопка: картинка дизайнера без надписи. Подпись и кубик — дочерние узлы, при нажатии опускаются.

const TEX: Texture2D = preload("res://assets/art/ui/hud/roll.png")

var _shift := 0.0
## Сила свечения (0 — нет): «действий больше нет, завершайте ход»
var glow := 0.0:
	set(value):
		glow = value
		queue_redraw()

func _draw() -> void:
	var mode := get_draw_mode()
	var down := mode == DRAW_PRESSED or mode == DRAW_HOVER_PRESSED
	var shift := 4.0 if down else 0.0
	if shift != _shift:
		for child in get_children():
			if child is Control:
				child.position.y += shift - _shift
		_shift = shift
	for child in get_children():
		child.modulate.a = 0.55 if disabled else 1.0
	var tint := Color.WHITE
	if disabled:
		tint = Color(0.5, 0.5, 0.56)
	elif down:
		tint = Color(0.86, 0.82, 0.8)
	var rect := Rect2(Vector2(0, shift), size)
	if glow > 0.0 and not disabled:
		for i in range(3, 0, -1):
			draw_texture_rect(TEX, rect.grow_individual(i * 9.0, i * 5.0, i * 9.0, i * 5.0), false, Color(1.0, 0.9, 0.4, glow * 0.22))
	draw_texture_rect(TEX, rect, false, tint)
	if glow > 0.0 and not disabled:
		draw_texture_rect(TEX, rect, false, Color(1.0, 1.0, 0.85, glow * 0.25))
