class_name MenuBackdrop
extends Control
# Фон главного меню: картинка с аркой портала и крутящийся вихрь в проёме (art/ui/menu).
# Картинка растягивается по ширине экрана и прижата к верху; ниже неё — тот же тёмно-синий, что у её нижнего края.

const BACKGROUND_PATH: String = "res://assets/art/ui/menu/background.webp"
const VORTEX_PATH: String = "res://assets/art/ui/menu/vortex.png" # атлас 10×6 кадров 256×336, маска проёма в альфе
const DESIGN := Vector2(941, 1672)
const VORTEX_CENTER := Vector2(469, 701) # центр вихря в координатах картинки
const VORTEX_GRID := Vector2i(10, 6)
const CYCLE_SECONDS: float = 4.8
const BOTTOM_COLOR := Color("#01102a")

var stage: Node2D
var vortex: Sprite2D
var _elapsed: float = 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	var fill := ColorRect.new()
	fill.color = BOTTOM_COLOR
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fill)
	stage = Node2D.new()
	stage.name = "Stage"
	add_child(stage)
	var bg := Sprite2D.new()
	bg.centered = false
	bg.texture = load(BACKGROUND_PATH)
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stage.add_child(bg)
	vortex = Sprite2D.new()
	vortex.name = "Vortex"
	vortex.texture = load(VORTEX_PATH)
	vortex.hframes = VORTEX_GRID.x
	vortex.vframes = VORTEX_GRID.y
	vortex.position = VORTEX_CENTER
	stage.add_child(vortex)
	resized.connect(_fit)

func _fit() -> void:
	stage.scale = Vector2.ONE * (size.x / DESIGN.x)

# Скорость вихря не зависит от скорости игры (Engine.time_scale)
func _process(delta: float) -> void:
	if Engine.time_scale <= 0.0:
		return
	_elapsed = fposmod(_elapsed + delta / Engine.time_scale, CYCLE_SECONDS)
	var count: int = VORTEX_GRID.x * VORTEX_GRID.y
	vortex.frame = mini(count - 1, int(_elapsed / CYCLE_SECONDS * count))
