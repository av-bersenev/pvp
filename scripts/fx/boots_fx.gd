class_name BootsFX
extends RelicFX
# «Сапоги следопыта»: сапоги опускаются к ногам. Золотое кольцо у ног потом держит RelicStatus.

const S: float = CELL_D / 138.0

func _prepare() -> void:
	pace = [[0.0, 0.06], [1.05, 1.2], [1.7, 1.95]]
	sound_at(0.07, "summon")
	sound_at(0.5, "fly")
	sound_at(1.1, "equip")
	at(1.24, strike) # с этой секунды кольцо у ног
	at(1.24, func(): say(signed(1), me_cell + HEAD + Vector2(0, -14), 0.6))
	sound_at(1.3, "plus_one")

func _tick() -> void:
	set_dim(0.5, 0.06, 0.3, 1.3, 1.9)

func paint_front(l: CanvasItem) -> void:
	seq(l, "equip", 0.06, 20.0, feet(me_cell), S, -1.0 if me_cell.x > 620.0 else 1.0)
	seq(l, "flash", 1.24, 18.0, feet(me_cell), S)
