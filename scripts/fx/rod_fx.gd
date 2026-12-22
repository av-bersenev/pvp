class_name RodFX
extends RelicFX
# «Жезл чёрного короля»: посох бьёт в землю рядом с тем, кто сыграл артефакт, белая вспышка стирает его действие.

const S: float = 93.0 / 216.0
var _at: Vector2

func _prepare() -> void:
	pace = [[0.0, 1.0], [0.6, 1.9], [0.68, 2.0], [1.1, 2.5], [1.8, 3.5]]
	_at = feet(foe_cell) + Vector2(34.0 if foe_cell.x < 540.0 else -34.0, 4.0)
	if data.has("shake"):
		at(2.0, data["shake"])
	at(2.3, func(): say(I18n.t("fx.cancelled"), foe_cell + HEAD + Vector2(0, -4), 0.55))

func _tick() -> void:
	set_dim(0.6, 1.0, 1.3, 3.0, 3.5)

func paint_back(l: CanvasItem) -> void:
	seq(l, "cracks", 2.0, 20.0, _at, 0.91 * S)
	for r in [744.0, 586.0]:
		one(l, "wave", _at, r * ramp(1.98, 2.5) / 500.0 * S, window(1.99, 2.03, 2.4, 2.85))

func paint_front(l: CanvasItem) -> void:
	seq(l, "staff", 1.0, 20.0, _at, 0.93 * S)
	seq(l, "impact", 2.0, 20.0, _at, S)
	one(l, "rays", _at, (1.0 + 3.0 * ramp(2.0, 2.4)) * S, window(2.0, 2.04, 2.15, 2.4))
	var reach: float = view_size().length()
	one(l, "flash", _at, lerpf(0.03, 1.1, ramp(2.03, 2.2)) * reach / 255.0, 0.6 * window(2.03, 2.08, 2.22, 2.5))
