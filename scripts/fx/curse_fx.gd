class_name CurseFX
extends RelicFX
# «Колдовские чары»: флакон опрокидывается на голову соперника, за спиной печать. Дымку у ног потом держит RelicStatus.

const S: float = 93.0 / 170.0 * 0.85

func _prepare() -> void:
	pace = [[0.0, 0.17], [0.5, 0.95], [0.85, 1.5], [1.9, 2.9], [2.2, 3.4]]
	for s in [[0.2, "summon"], [0.7, "cork"], [1.39, "pour"], [1.74, "splash"], [1.9, "curse"], [2.4, "minus_one"]]:
		sound_at(s[0], s[1])
	at(1.78, strike)
	at(2.4, func(): say(signed(-1), foe_cell + HEAD + Vector2(0, -14), 0.6, Color("#9FF06A")))

func _tick() -> void:
	set_dim(0.61, 0.17, 0.5, 2.8, 3.4)

func paint_back(l: CanvasItem) -> void:
	seq(l, "sigil", 1.62, 18.0, foe_cell + BODY, S)

func paint_front(l: CanvasItem) -> void:
	var head: Vector2 = foe_cell + Vector2(0, -76)
	seq(l, "burst", 1.74, 20.0, foe_cell + BODY, S)
	seq(l, "flask", 0.17, 20.0, head, S * 0.72)
	seq(l, "stream", 1.39, 20.0, head, S * 0.72)
	seq(l, "splash", 1.73, 20.0, head, S * 0.72)
