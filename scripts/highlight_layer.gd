class_name BoardHighlights
extends Node2D
# Слой подсветки клеток поля. Правил игры не знает: рисует то, что передала партия.
# items: [{cell: int, pos: Vector2, kind: String, label: String, value: Variant}]

# kind -> [заливка, обводка]
const STYLES: Dictionary = {
	"normal": [Color(1.0, 0.82, 0.2, 0.34), Color(1.0, 0.8, 0.15, 0.95)], # обычная клетка хода
	"danger": [Color(1.0, 0.45, 0.2, 0.22), Color(0.95, 0.18, 0.15, 0.95)], # логово, ловушка, пропуск
	"reward": [Color(0.15, 0.9, 0.72, 0.32), Color(0.2, 1.0, 0.8, 0.95)], # награда или портал
	"self": [Color(0.35, 0.85, 0.3, 0.45), Color(1.0, 0.85, 0.3, 1.0)], # куда пойти своим героем
	"enemy": [Color(0.95, 0.3, 0.12, 0.5), Color(1.0, 0.62, 0.15, 1.0)], # куда сдвинуть противника
	"trap": [Color(0.6, 0.2, 0.85, 0.38), Color(0.95, 0.25, 0.5, 0.95)], # установка ловушки
	"picked": [Color(0.6, 0.2, 0.85, 0.85), Color.WHITE], # уже выбранная клетка
}
const RADIUS: float = 27.0

var items: Array = []

func set_items(list: Array) -> void:
	items = list
	queue_redraw()

func clear() -> void:
	set_items([])

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	for it in items:
		var style: Array = STYLES.get(it["kind"], STYLES["normal"])
		var pos: Vector2 = to_local(it["pos"])
		draw_circle(pos, RADIUS, style[0])
		draw_arc(pos, RADIUS, 0.0, TAU, 32, style[1], 4.0, true)
		var label: String = it.get("label", "")
		if label.is_empty():
			continue
		_text(font, pos + Vector2(0, 3), label, 20)
		_text(font, pos + Vector2(0, 17), str(it["cell"]), 12)

func _text(font: Font, center: Vector2, text: String, size: int) -> void:
	var origin: Vector2 = center - Vector2(30, 0)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 60, size, 6, Color.BLACK)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 60, size, Color.WHITE)
