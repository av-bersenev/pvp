class_name ScrollFX
extends ArtifactFX
# «Свиток портала»: герой уходит ногами вниз в воронку и выпадает из портала над целью (PvP_Artifacts_Guide_04).
# Слои и движение героя по кадрам берутся из timeline.json; позы из ролика (Джейн) не нужны — провалиться,
# упасть и присесть может любой герой: сдвиг, приседание и маски портала накладываются на его спрайт.

const FPS: float = 30.0
const SWAP: float = 2.15 # герой полностью скрыт: поле переносит фишку на цель
const LAND: float = 3.0
const MIRROR_FROM_X: float = 540.0 # середина поля по ширине

var hero: HeroActor
var _from: Vector2
var _to: Vector2
var _track: Array = []
var _layers: Array = [] # [{meta, node, textures}]
var _scale: float = HERO_K # мир на пиксель образца
var _shrink: float = 1.0
var _mask_pivot: Vector2

# from, to — центры клеток
func start(host: Node, heroes: Node, actor: HeroActor, from: Vector2, to: Vector2, steps: int) -> void:
	setup(host, heroes, "portal_scroll")
	hero = actor
	_from = from
	_to = to
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path_of("timeline.json")))
	duration = data["frames"] / FPS
	_track = data["hero_track"]
	_shrink = data["texture_scale"]
	_mask_pivot = Vector2(data["mask_pivot"][0], data["mask_pivot"][1])
	for meta in data["layers"]:
		var node := Sprite2D.new()
		node.centered = false
		node.region_enabled = true
		node.offset = -Vector2(meta["pivot"][0], meta["pivot"][1])
		node.scale = Vector2.ONE * (_scale / _shrink)
		node.position = _anchor_of(meta["id"])
		if meta["id"] == "scroll" and _from.x > MIRROR_FROM_X: # у правого края свиток ушёл бы за поле
			node.scale.x = -node.scale.x
		node.visible = false
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		(back if int(meta["z"]) < 0 else self).add_child(node)
		var textures: Array = meta["files"].map(func(f): return load(path_of(f))) # заранее, без рывка посреди сцены
		_layers.append({"meta": meta, "node": node, "textures": textures})
	for s in data["sounds"]:
		sound_at(s["start_seconds"], str(s["file"]).get_file().get_basename())
	hero.play_idle() # не cast и не action: на их листах фигура ниже ростом, герой заметно уменьшался
	at(3.6, func(): label(signed(steps), _to + HEAD, Color("#D9B8FF")))
	_tick()

func _feet(cell: Vector2) -> Vector2:
	return cell + Vector2(0, HeroActor.FEET_Y)

func _entrance() -> Vector2:
	return _feet(_from) + Vector2(0, 22) * _scale

func _exit_point() -> Vector2:
	return _feet(_to) - Vector2(0, 296) * _scale

func _anchor_of(layer: String) -> Vector2:
	match layer:
		"scroll":
			return _feet(_from)
		"in_back", "in_front":
			return _entrance()
		"out_back", "out_front":
			return _exit_point()
		_:
			return _feet(_to)

func _tick() -> void:
	set_dim(0.61, 0.0, 0.29, 3.2, 3.84)
	var frame: int = int(time * FPS)
	for layer in _layers:
		var meta: Dictionary = layer["meta"]
		var node: Sprite2D = layer["node"]
		var i: int = frame - int(meta["start_frame"])
		node.visible = i >= 0 and frame <= int(meta["end_frame_inclusive"])
		if not node.visible:
			continue
		var size := Vector2(meta["frame_size"][0], meta["frame_size"][1])
		node.texture = layer["textures"][i / 12]
		node.region_rect = Rect2(Vector2(i % 12 % 4, i % 12 / 4) * size, size)
	_move_hero(_track[clampi(frame, 0, _track.size() - 1)])

func _move_hero(step: Variant) -> void:
	hero.visible = step != null
	if step == null:
		return
	# фишка переезжает на цель, пока герой скрыт (SWAP): сдвиг считается от клетки, на которой она стоит
	var shift := Vector2(float(step["dx"]), float(step["bottom_y_offset"])) * _scale
	var mask: Variant = step["mask"]
	var crouch: float = clampf(float(step["height"]) / 217.0, 0.93, 1.0) # лёгкое приседание; глубже читается как «герой стал меньше»
	hero.set_fx_pose(shift, 0.0, crouch)
	hero.fx_ground = absf(float(step["bottom_y_offset"])) < 1.0
	if mask == null:
		hero.set_fx_mask(null)
		return
	var texture: Texture2D = load(path_of("fx/%s_mask.png" % mask))
	var centre: Vector2 = _entrance() if mask == "in" else _exit_point()
	var k: float = _scale / _shrink
	hero.set_fx_mask(texture, centre - _mask_pivot * k, texture.get_size() * k)

func _cleanup() -> void:
	if is_instance_valid(hero):
		hero.clear_fx()

# --- показ на поле (HeroMoves.EFFECTS): фишку двигает сам показ, правила уже всё решили ---

static func _open(board: Node, p: PlayerState, from_step: int, to_step: int) -> ScrollFX:
	var scroll := ScrollFX.new()
	scroll.start(board, p.token.sprite.get_parent(), p.token.actor, p.token.route[from_step], p.token.route[to_step], to_step - from_step)
	return scroll

static func carry(board: Node, p: PlayerState, from_step: int, to_step: int) -> void:
	var scroll: ScrollFX = _open(board, p, from_step, to_step)
	await scroll.until(SWAP)
	p.token.sprite.global_position = p.token.route[to_step] + p.token.offset
	if is_instance_valid(scroll):
		await scroll.until(LAND)
	board.cam.shake(5.0)
	if is_instance_valid(scroll):
		await scroll.wait_end()
	p.token.actor.play_idle()

static func tease(board: Node, p: PlayerState, from_step: int, to_step: int) -> Node:
	var scroll: ScrollFX = _open(board, p, from_step, to_step)
	await scroll.until(SWAP * 0.5)
	return scroll
