class_name RockFallFX
extends ArtifactFX
# Камень на клетке 9 слева: тень под героем растёт, сверху падает глыба, раскалывается, пыль оседает (комплект друга от 25.12.2026).
# Два листа из tools/pack_left_04_09.gd: ground — под героем, impact — над ним; 50 кадров в секунду, 1,70 с.
# Числа вырезок печатает тот же инструмент. Время здесь — секунды ролика художника, показ медленнее на PACE.

const FPS: float = 50.0
const FRAMES: int = 85
const HIT_AT: float = 0.76 # кадр 038: камень касается героя
const FEET := Vector2(360, 388) # точка у ног героя в кадре художника 720×520
const ROCK_K: float = 0.46 # пиксель художника → мир: его герой ростом ~200 px, наш 93
const LAYERS: Dictionary = {
	"ground": {"file": "obj_rock_fall_ground.png", "first": 0, "count": 85, "box": Rect2(226, 329, 269, 121), "cols": 20, "rows": 5},
	"impact": {"file": "obj_rock_fall_impact.png", "first": 23, "count": 49, "box": Rect2(120, 0, 581, 424), "cols": 9, "rows": 6},
}

var _cell: Vector2
var _tex: Dictionary = {}

# struck — что происходит в миг удара: реакция героя и тряска
static func show_on(host: Node, heroes: Node, cell: Vector2, struck: Callable) -> RockFallFX:
	var fx := RockFallFX.new()
	fx._cell = cell
	for id in LAYERS:
		var file: String = ArtAssets.world_dir + LAYERS[id]["file"]
		fx._tex[id] = load(file) if ResourceLoader.exists(file) else null # не через кэш: листы нужны раз в несколько партий
	fx.duration = FRAMES / FPS
	fx.setup(host, heroes, "rock_fall")
	fx.at(HIT_AT, struck)
	fx.back.draw.connect(func(): fx._paint(fx.back, "ground"))
	return fx

func _tick() -> void:
	set_dim(0.45, 0.05, 0.3, 1.35, 1.7)
	back.queue_redraw()
	queue_redraw()

func _draw() -> void:
	_paint(self, "impact")

func _paint(l: CanvasItem, id: String) -> void:
	var spec: Dictionary = LAYERS[id]
	var tex: Texture2D = _tex[id]
	var n: int = int(time * FPS) - int(spec["first"])
	if tex == null or n < 0 or n >= int(spec["count"]):
		return
	var size: Vector2 = tex.get_size() / Vector2(spec["cols"], spec["rows"])
	var box: Rect2 = spec["box"]
	var feet: Vector2 = _cell + Vector2(0, HeroActor.FEET_Y)
	l.draw_texture_rect_region(tex, Rect2(feet + (box.position - FEET) * ROCK_K, box.size * ROCK_K),
		Rect2(Vector2(n % int(spec["cols"]), n / int(spec["cols"])) * size, size))
