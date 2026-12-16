class_name DioramaStage
extends Node2D
# 2.5D боковая диорама: дальний фон с параллаксом, полка с горизонтальной дорожкой клеток, крупные герои и чудища.
# Стоит в том же SubViewport, что и карта, но далеко внизу (ORIGIN), и смотрит на неё своя Camera2D.
# Правила игры не знает: читает состояние у GameBoard (players, traps) и ничего в нём не меняет.
# Героев рисуют те же HeroActor, что и на карте: сцена только пересчитывает их положение (actor_state).

const ORIGIN := Vector2(0.0, 30000.0)
const CELL_SPACING: float = 220.0
const X0: float = 540.0 # центр клетки 0 в координатах сцены
const FAR_PARALLAX: float = 0.35
const HERO_SCALE_MUL: float = 3.0 # множитель к SPRITE_SCALE 0.42 карты: фигура героя ~230 единиц сцены (высота кадра 0.95 × 256 при его поле вокруг фигуры)
const CELL_RX: float = 84.0
const CELL_RY: float = 48.0
const FAR_PATH := "res://assets/art/diorama/biome_lava_far.png"
const LEDGE_PATH := "res://assets/art/diorama/biome_lava_ledge.png"
const LEDGE_SURFACE: float = 235.0 # высота ровной части полки в файле (из 373 px)
const SHELF_TOP: float = 0.47 # верх полки, доля высоты сцены
const SURFACE_SHARE: float = 0.35 # ровная часть занимает эту долю высоты
const PAIR_SHIFT: float = 46.0
const MONSTER_DEPTH: float = 0.15 # чудища стоят на жёлтой поверхности чуть позади овалов
const HERO_LIFT: float = 20.0 # герой стоит на верхней кромке овала, номер клетки остаётся виден
const SHARED_START: int = 32

var board: Node
var camera: Camera2D
var active: bool = false
var focus_player: int = -1 # чья ветка и кто в центре; -1 — игрок, чей сейчас ход
var view_size: Vector2 = Vector2(1080, 1500) # размер области поля в пикселях
var zoom_f: float = 1.0 # пикселей экрана на единицу сцены
var height: float = 1500.0 # высота видимой сцены в её единицах
var cam_x: float = X0
var _free: bool = false # игрок листает полку вручную; follow() возвращает камеру к герою
var last_idx: int = 90
var _far_tex: Texture2D
var _ledge_tex: Texture2D
var _far_sprites: Array[Sprite2D] = []
var _ledge_sprites: Array[Sprite2D] = []
var _cells_layer: Node2D
var _monster_nodes: Dictionary = {} # id чудища -> AnimatedSprite2D (листы idle/attack) или Sprite2D (статичная картинка)
var _monster_home: Dictionary = {}
var _monster_frame: Dictionary = {} # id -> Vector2 размер кадра в пикселях
var _skeletons: Dictionary = {} # id узла ловушки на карте -> AnimatedSprite2D призванного скелета на полке
var _time: float = 0.0
var _last_x: Array[float] = [0.0, 0.0]
var _moving: Array[bool] = [false, false]
var _facing: Array[bool] = [false, false]
var _frac: Array[float] = [0.0, 0.0]
var _states: Array = []

class CellLayer extends Node2D:
	var stage: DioramaStage
	func _draw() -> void:
		stage._draw_cells(self)

func setup(owner_board: Node, size: Vector2) -> void:
	board = owner_board
	position = ORIGIN
	_far_tex = _load(FAR_PATH)
	_ledge_tex = _load(LEDGE_PATH)
	for i in 3: # сначала весь дальний фон, потом вся полка: она всегда поверх фона на любой клетке
		_far_sprites.append(_make_sprite(_far_tex))
	for i in 3:
		_ledge_sprites.append(_make_sprite(_ledge_tex))
	_cells_layer = CellLayer.new()
	(_cells_layer as CellLayer).stage = self
	add_child(_cells_layer)
	_build_monsters()
	camera = Camera2D.new()
	camera.name = "DioramaCamera"
	camera.enabled = true
	add_child(camera)
	set_process(false)
	relayout(size)

func _load(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null

func _make_sprite(tex: Texture2D) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.visible = tex != null
	add_child(s)
	return s

# Чудища на полке: покадровые листы Волны А2 (idle в покое, attack при выпаде), без них — статичная картинка
func _build_monsters() -> void:
	for mid in GameData.MONSTERS:
		var frames: SpriteFrames = ArtAssets.monster_frames(mid)
		var node: Node2D
		var tex: Texture2D
		if frames != null:
			var a := AnimatedSprite2D.new()
			a.sprite_frames = frames
			a.play("idle")
			a.animation_finished.connect(func(): if a.animation == "attack": a.play("idle"))
			tex = frames.get_frame_texture("idle", 0)
			node = a
		else:
			tex = ArtAssets.monster_icon(mid)
			if tex == null:
				continue
			var s := Sprite2D.new()
			s.texture = tex
			node = s
		node.name = "Monster_" + mid
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var size := Vector2(tex.get_width(), tex.get_height())
		_monster_frame[mid] = size
		# низ фигуры (самая нижняя плотная строка кадра) ставится на линию полки — без парения
		var bottom: float = _content_bottom(tex)
		node.set("offset", Vector2(0.0, size.y / 2.0 - (bottom if bottom > 0.0 else size.y)))
		add_child(node)
		_monster_nodes[mid] = node

func monster_uses_sprites(mid: String) -> bool:
	return _monster_nodes.get(mid) is AnimatedSprite2D

# Нижняя непрозрачная строка картинки (для AtlasTexture — внутри её региона); 0 — не удалось прочитать
func _content_bottom(tex: Texture2D) -> float:
	var img: Image = tex.get_image()
	if img == null:
		return 0.0
	if img.is_compressed():
		img.decompress()
	for y in range(img.get_height() - 1, -1, -1):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).a > 0.5:
				return float(y + 1)
	return 0.0

# Размеры сцены под область поля: 1080 единиц по ширине, высота — по пропорциям области
func relayout(size: Vector2) -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	view_size = size
	zoom_f = size.x / 1080.0
	height = size.y / zoom_f
	camera.zoom = Vector2(zoom_f, zoom_f)
	_layout_static()
	_apply_camera()
	_update_layers()

# Игрок, на которого смотрит диорама (по умолчанию тот, чей ход)
func active_player() -> int:
	return focus_player if focus_player >= 0 else board.current_turn

func shelf_y() -> float:
	return height * SHELF_TOP

# Линия, на которой стоят ступни героев: середина ровной части полки
func cell_y() -> float:
	return height * (SHELF_TOP + SURFACE_SHARE * 0.5)

func _layout_static() -> void:
	if _far_tex != null:
		var sf: float = height * 1.06 / _far_tex.get_height()
		for s in _far_sprites:
			s.scale = Vector2(sf, sf)
			s.position.y = -height * 0.03
	if _ledge_tex != null:
		var sl: float = height * SURFACE_SHARE / LEDGE_SURFACE
		for s in _ledge_sprites:
			s.scale = Vector2(sl, sl)
			s.position.y = shelf_y()
	for mid in _monster_nodes:
		var spr: Node2D = _monster_nodes[mid]
		var m: Dictionary = GameData.MONSTERS[mid]
		var k: float = _monster_k(mid)
		spr.scale = Vector2(k, k)
		var mid_idx: float = (float(m["min"]) + float(m["max"])) / 2.0
		_monster_home[mid] = Vector2(stage_x(mid_idx), shelf_y() + height * MONSTER_DEPTH)
		spr.position = _monster_home[mid]

# Масштаб чудища: кадр (лист 384 или картинка 512) занимает 0.30 высоты сцены
func _monster_k(mid: String) -> float:
	return height * 0.30 / maxf(1.0, _monster_frame[mid].y)

# --- координаты ---
func stage_x(idx: float) -> float:
	return X0 + idx * CELL_SPACING

func min_cam_x() -> float:
	return X0

func max_cam_x() -> float:
	return stage_x(float(last_idx))

func cell_index_at(local_x: float) -> int:
	return clampi(roundi((local_x - X0) / CELL_SPACING), 0, last_idx)

# Дробный номер клетки на маршруте игрока, соответствующий точке якоря на карте
func route_frac(route: Array, pos: Vector2, hint: float) -> float:
	var best_d: float = INF
	var best_f: float = hint
	for i in route.size() - 1:
		var a: Vector2 = route[i]
		var ab: Vector2 = route[i + 1] - a
		var l2: float = ab.length_squared()
		var t: float = clampf((pos - a).dot(ab) / l2, 0.0, 1.0) if l2 > 0.0 else 0.0
		var d: float = pos.distance_squared_to(a + ab * t)
		var f: float = float(i) + t
		if d < best_d - 0.5 or (d < best_d + 0.5 and absf(f - hint) < absf(best_f - hint)):
			best_d = d
			best_f = f
	return best_f

# --- управление ---
func activate(on: bool) -> void:
	active = on
	set_process(on)
	if on:
		_free = false
		camera.make_current()
		_snap_camera()
		_sync_skeletons(false)
	elif board != null and board.get("camera") != null:
		board.camera.make_current()

func follow() -> void:
	_free = false

func pan_by(screen_delta: Vector2) -> void:
	_free = true
	cam_x = clampf(cam_x - screen_delta.x / zoom_f, min_cam_x(), max_cam_x())
	_apply_camera()
	_update_layers()

func focus_x() -> float:
	var players: Array = board.players
	if players.is_empty():
		return X0
	var idx: int = active_player()
	for i in [idx, 1 - idx]:
		var st: Dictionary = actor_state(i)
		if st["visible"]:
			return st["stage_x"]
	return X0

func _snap_camera() -> void:
	cam_x = clampf(focus_x(), min_cam_x(), max_cam_x())
	_apply_camera()
	_update_layers()

func _apply_camera() -> void:
	camera.position = Vector2(cam_x, height / 2.0)

func _process(delta: float) -> void:
	_time += delta
	refresh()
	if not _free and board != null and not board.players.is_empty():
		var target: float = clampf(focus_x(), min_cam_x(), max_cam_x())
		cam_x = lerpf(cam_x, target, 1.0 - exp(-6.0 * delta)) if not board._fast_mode() else target
		_apply_camera()
	_update_layers()
	for mid in _monster_nodes:
		var spr: Node2D = _monster_nodes[mid]
		var b: float = 0.0 if spr is AnimatedSprite2D else sin(_time * 2.2 + float(mid.length())) * 0.015 # лист дышит сам
		var home: Vector2 = _monster_home.get(mid, spr.position)
		var k: float = _monster_k(mid)
		spr.scale = Vector2(k * (1.0 - b), k * (1.0 + b))
		spr.position.x = home.x + spr.get_meta("lunge", 0.0)
	_sync_skeletons(true)
	_cells_layer.queue_redraw()

func _update_layers() -> void:
	var half: float = 540.0 + 40.0
	if _far_tex != null:
		var wf: float = _far_tex.get_width() * _far_sprites[0].scale.x
		var ox: float = cam_x * (1.0 - FAR_PARALLAX)
		var k0: int = floori((cam_x - half - ox) / wf)
		for j in _far_sprites.size():
			_place_tile(_far_sprites[j], k0 + j, wf, ox)
	if _ledge_tex != null:
		var wl: float = _ledge_tex.get_width() * _ledge_sprites[0].scale.x
		var k1: int = floori((cam_x - half) / wl)
		for j in _ledge_sprites.size():
			_place_tile(_ledge_sprites[j], k1 + j, wl, 0.0)

func _place_tile(s: Sprite2D, k: int, w: float, ox: float) -> void:
	s.position.x = ox + float(k) * w
	s.flip_h = posmod(k, 2) == 1 # чередование зеркал: швы незаметны

# --- герои ---
# Где и как рисовать героя игрока i: {visible, pos (глобально), stage_x, facing_left}. Состояние считает refresh() раз в кадр.
func actor_state(i: int) -> Dictionary:
	if _states.is_empty():
		refresh()
	return _states[i]

func refresh() -> void:
	_states = [{"visible": false, "pos": Vector2.ZERO, "stage_x": X0, "facing_left": false},
		{"visible": false, "pos": Vector2.ZERO, "stage_x": X0, "facing_left": true}]
	if board == null or board.players.size() < 2:
		return
	last_idx = board.players[0].route.size() - 1
	for i in 2:
		var p = board.players[i]
		_frac[i] = route_frac(p.route, p.sprite.global_position - p.offset, _frac[i])
	var together: bool = absf(_frac[0] - _frac[1]) < 0.5 and _on_shelf(0) and _on_shelf(1)
	for i in 2:
		var x: float = stage_x(_frac[i])
		if together:
			x += -PAIR_SHIFT if i == 0 else PAIR_SHIFT
		var dx: float = x - _last_x[i]
		_moving[i] = absf(dx) > 0.3
		if _moving[i]:
			_facing[i] = dx < 0.0
		elif together:
			_facing[i] = i == 1 # стоят вместе: лицом друг к другу
		_last_x[i] = x
		_states[i] = {"visible": _on_shelf(i), "stage_x": x, "pos": ORIGIN + Vector2(x, cell_y() - HERO_LIFT), "facing_left": _facing[i]}

# На полке видны оба героя общего трека и активный герой на своей ветке Горы
func _on_shelf(i: int) -> bool:
	return _frac[i] >= float(SHARED_START) - 0.5 or i == active_player()

# --- клетки ---
func lane_for(idx: int) -> String:
	if idx >= SHARED_START:
		return "shared"
	return board.players[active_player()].side

func cell_kind(idx: int) -> Dictionary:
	# {fill: Color, icon: String, icon_color: Color, label: String}
	var plain := Color("#58C6DB")
	var danger := Color("#E4586F")
	var good := Color("#5FBF64")
	var gold_v := Color("#B58BE0")
	var out: Dictionary = {"fill": plain, "icon": "", "icon_color": Color.WHITE, "label": str(idx)}
	if idx == 0:
		out["label"] = I18n.t("cell.start_short")
	if idx == last_idx:
		out["fill"] = Color("#F2C94C")
		out["icon"] = "★"
		return out
	if idx == GameData.PORTAL_FROM:
		out["fill"] = gold_v
		out["icon"] = "🌀"
		return out
	var cells: Dictionary = GameData.SHARED_CELLS
	var lane: String = lane_for(idx)
	if lane == "left":
		cells = GameData.LEFT_CELLS
	elif lane == "right":
		cells = GameData.RIGHT_CELLS
	var fx: Dictionary = cells.get(idx, {})
	if not GameData.monster_at(idx).is_empty():
		out["fill"] = danger
		out["icon"] = "☠"
	elif fx.has("skip"):
		out["fill"] = danger
		out["icon"] = "✕"
	elif fx.has("duel"):
		out["fill"] = gold_v
		out["icon"] = "⚔"
	elif fx.has("push_enemy"):
		out["fill"] = gold_v
		out["icon"] = "⚡"
	elif fx.has("teleport"):
		var to: int = int(fx["teleport"])
		out["fill"] = good if to > idx else danger
		out["icon"] = ("→%d" if to > idx else "←%d") % to
	elif fx.has("artifact"):
		out["fill"] = good
		out["icon"] = "?"
	return out

func _draw_cells(layer: Node2D) -> void:
	if board == null or board.players.size() < 2:
		return
	var font: Font = UITheme.bold_font()
	var y: float = cell_y()
	for mid in _monster_nodes:
		var home: Vector2 = _monster_home.get(mid, Vector2.ZERO)
		var w: float = _monster_frame[mid].x * _monster_k(mid) * 0.42
		_ellipse(layer, home + Vector2(0.0, 6.0), w, 26.0, Color(0, 0, 0, 0.30), false)
	var first: int = maxi(0, cell_index_at(cam_x - 700.0))
	var last: int = mini(last_idx, cell_index_at(cam_x + 700.0))
	for idx in range(first, last + 1):
		var kind: Dictionary = cell_kind(idx)
		var c := Vector2(stage_x(idx), y)
		_ellipse(layer, c + Vector2(0, 12), CELL_RX + 6.0, CELL_RY + 4.0, Color(0, 0, 0, 0.28), false) # тень
		_ellipse(layer, c, CELL_RX, CELL_RY, kind["fill"], false)
		_ellipse(layer, c, CELL_RX, CELL_RY, Color.BLACK, true)
		var label: String = kind["label"]
		var icon: String = kind["icon"]
		var size_n: int = 44 if label.length() <= 2 else 28
		var shift: float = -26.0 if not icon.is_empty() else 0.0
		_text(layer, font, label, c + Vector2(shift, size_n * 0.34), size_n, Color.WHITE, 84.0 if icon.is_empty() else 64.0)
		if not icon.is_empty():
			_text(layer, font, icon, c + Vector2(40.0, 15.0), 38 if icon.length() <= 2 else 28, Color("#FFF3C4"), 56.0)
		_draw_traps(layer, font, idx, c)

func _draw_traps(layer: Node2D, font: Font, idx: int, c: Vector2) -> void:
	if idx < SHARED_START:
		return
	for t in board.traps:
		if t["cell"] == idx and not (t["kind"] == "skeleton" and ArtAssets.skeleton_frames() != null):
			var col := Color("#D13A3A") if t["kind"] == "skeleton" else Color("#8F4BD8")
			var pos: Vector2 = c + Vector2(-58.0, -CELL_RY - 6.0)
			layer.draw_circle(pos, 24.0, col)
			layer.draw_arc(pos, 24.0, 0.0, TAU, 24, Color.BLACK, 3.0)
			_text(layer, font, "☠" if t["kind"] == "skeleton" else "J", pos + Vector2(0, 11), 30, Color.WHITE, 40.0)

func _ellipse(layer: Node2D, c: Vector2, rx: float, ry: float, color: Color, outline: bool) -> void:
	var pts := PackedVector2Array()
	for k in 33:
		var a: float = TAU * float(k) / 32.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	if outline:
		layer.draw_polyline(pts, color, 5.0, true)
	else:
		layer.draw_colored_polygon(pts, color)

func _text(layer: Node2D, font: Font, s: String, pos: Vector2, size: int, color: Color, width: float) -> void:
	layer.draw_string_outline(font, pos - Vector2(width / 2.0, 0), s, HORIZONTAL_ALIGNMENT_CENTER, width, size, 6, Color.BLACK)
	layer.draw_string(font, pos - Vector2(width / 2.0, 0), s, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)

# --- призванные скелеты Скайрона ---
const SKELETON_SCALE: float = 1.0 # кадр 256 → 256 единиц сцены, фигура чуть ниже героя

func skeleton_count() -> int:
	return _skeletons.size()

# Скелеты на полке повторяют ловушки board.traps (kind == "skeleton", общий трек). animate — новые выходят
# из дыма (если на карте ещё идёт spawn), исчезнувшие уходят в дым; иначе узлы просто создаются/удаляются.
func _sync_skeletons(animate: bool) -> void:
	var frames: SpriteFrames = ArtAssets.skeleton_frames()
	if frames == null or board == null:
		return
	var alive: Dictionary = {}
	for t in board.traps:
		if t["kind"] != "skeleton" or int(t["cell"]) < SHARED_START or not is_instance_valid(t["node"]):
			continue
		var key: int = t["node"].get_instance_id()
		alive[key] = true
		if _skeletons.has(key):
			continue
		var a := AnimatedSprite2D.new()
		a.name = "Skeleton_%d" % int(t["cell"])
		a.sprite_frames = frames
		a.centered = false
		a.scale = Vector2.ONE * SKELETON_SCALE
		a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		a.position = Vector2(stage_x(float(t["cell"])) - 62.0 - ArtAssets.FRAME_SIZE * 0.5 * SKELETON_SCALE,
			cell_y() - CELL_RY * 0.55 - ArtAssets.FRAME_SIZE * 0.9 * SKELETON_SCALE)
		var map_anim: AnimatedSprite2D = t["node"].get_meta("anim") if t["node"].has_meta("anim") else null
		var spawning: bool = animate and not board._fast_mode() and frames.has_animation("spawn") \
			and map_anim != null and map_anim.animation == "spawn"
		a.play("spawn" if spawning else "idle")
		a.animation_finished.connect(func(): if a.animation == "spawn": a.play("idle"))
		add_child(a)
		_skeletons[key] = a
	for key in _skeletons.keys():
		if alive.has(key):
			continue
		var node: AnimatedSprite2D = _skeletons[key]
		_skeletons.erase(key)
		if animate and not board._fast_mode() and frames.has_animation("despawn"):
			node.play("despawn")
			node.animation_finished.connect(node.queue_free)
		else:
			node.queue_free()

# --- попадание тапом ---
# Точка в координатах SubViewport (канвас) -> {kind: "hero"/"cell", idx} или {}
func hit_test(world: Vector2) -> Dictionary:
	var local: Vector2 = world - ORIGIN
	for i in [1 - active_player(), active_player()]:
		var st: Dictionary = actor_state(i)
		if st["visible"] and absf(local.x - st["stage_x"]) < 110.0 and local.y > cell_y() - 260.0 and local.y < cell_y() + 40.0:
			return {"kind": "hero", "idx": i}
	if absf(local.y - cell_y()) < CELL_RY + 50.0:
		var idx: int = cell_index_at(local.x)
		if absf(local.x - stage_x(idx)) < CELL_RX + 12.0:
			return {"kind": "cell", "idx": idx, "lane": lane_for(idx)}
	return {}

# Выпад чудища навстречу герою (сдвиг по X и возврат)
func lunge(mid: String, target_x_dir: float) -> void:
	var spr: Node2D = _monster_nodes.get(mid)
	if spr == null or board._fast_mode():
		return
	if spr is AnimatedSprite2D and spr.sprite_frames.has_animation("attack"):
		spr.play("attack") # по концу листа сам вернётся в idle
	var tw := create_tween()
	tw.tween_method(func(v: float): spr.set_meta("lunge", v), 0.0, -90.0 * target_x_dir, 0.18)
	tw.tween_method(func(v: float): spr.set_meta("lunge", v), -90.0 * target_x_dir, 0.0, 0.3)
	await tw.finished

# --- полоска маршрута 0 → портал → финиш ---
class RouteStrip extends Control:
	var stage: DioramaStage
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 40)
	func _x(idx: float) -> float:
		return 20.0 + (size.x - 40.0) * idx / float(maxi(1, stage.last_idx))
	func _draw() -> void:
		var b: Node = stage.board
		if b == null or b.players.size() < 2:
			return
		var cy: float = size.y * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.043, 0.145, 0.278, 0.62), true)
		draw_line(Vector2(_x(0), cy), Vector2(_x(stage.last_idx), cy), Color("#E6B34A"), 4.0)
		for mid in GameData.MONSTERS:
			var m: Dictionary = GameData.MONSTERS[mid]
			draw_line(Vector2(_x(m["min"]), cy), Vector2(_x(m["max"]), cy), Color("#E4586F"), 10.0)
		draw_circle(Vector2(_x(GameData.PORTAL_FROM), cy), 9.0, Color("#B58BE0"))
		draw_circle(Vector2(_x(stage.last_idx), cy), 9.0, Color("#F2C94C"))
		var font: Font = UITheme.bold_font()
		for i in 2:
			var p = b.players[i]
			var pos := Vector2(_x(float(p.step)), cy + (-5.0 if i == 0 else 5.0))
			draw_circle(pos, 17.0, b._token_color(p))
			draw_arc(pos, 17.0, 0.0, TAU, 24, Color.WHITE, 2.0)
			var s: String = str(p.step)
			draw_string_outline(font, pos + Vector2(-20, 7), s, HORIZONTAL_ALIGNMENT_CENTER, 40, 20, 5, Color.BLACK)
			draw_string(font, pos + Vector2(-20, 7), s, HORIZONTAL_ALIGNMENT_CENTER, 40, 20, Color.WHITE)
