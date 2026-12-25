class_name WorldAnimator
extends Node2D
# Живая карта. Монтируется между WorldMap и WorldCellsLayer и никогда не перекрывает кружки клеток, подсветку и фишки:
#   • MapAmbientFX (под DungeonMonsters) — процедурная атмосфера: вихрь портала 33 и свечение 34,
#     падающие камешки, блики на наградах, пыль подземелья, паутина/угли/туман логов;
#   • MapProps (над DungeonMonsters) — спрайты объектов и миньонов Волны А3 из assets/art/world/ (подхватываются сами);
#   • дыхание и атака трёх чудищ (покадровые листы Волны А2 или статичная картинка с «дыханием»);
#   • DungeonObjects (внутри MapProps) — десять оживших предметов подземелья Партии 21.12: паучок, маг, глаза, мышь, меч,
#     книга, катапульты на 53 и 16 справа, баллисты на 75 и 13 слева, финишный кубок; события on_hero_landed / play_victory.
# В fast_mode (headless, автотест) ничего не рисуется и не тикает. Игра НЕ читает assets/incoming/:
# координаты слотов запечены в WORLD_SLOTS (мир 1080 × 1570.96).

const GOLD := Color("#F9D87E")
const ISLAND_PROP_SIZE: float = 72.0 # предметы на парящих островах над клетками 23–25 (раньше 44 — мелкие)
const NPC_FPS_MUL: float = 0.65 # миньоны (слоты с emote) движутся медленнее, чем нарисованы: спокойный фон, не мельтешит
const MONSTER_NODES: Dictionary = {"spider": "Spider", "ash_born": "AshBorn", "abyss_king": "AbyssKing"}

# Слоты Волны А3. kind: anim — покадровый (frame — размер кадра в файле, fps, loop), static — один кадр.
# size — большая сторона спрайта в мире. float — амплитуда парения. emote — тап-пасхалка у миньонов (npc_*).
# Позиции сняты с PvP_Map.png (центры слотов); подгоняются правкой этой таблицы.
const WORLD_SLOTS: Dictionary = {
	"volcano_vent": {"file": "obj_volcano_vent_anim.webp", "kind": "anim", "frame": Vector2i(512, 288), "fps": 12.0, "loop": true, "pos": Vector2(624.1, 149.5), "size": 531.7}, # лист 8×6; лава и дым нарисованы, левый верх кадра — точка (345, 0) карты художника 1040×1513
	"mountain_troll": {"file": "npc_mountain_troll_idle.png", "kind": "anim", "frame": Vector2i(256, 256), "fps": 5.0, "loop": true, "pos": Vector2(690, 372), "size": 124.0, "emote": "!"},
	"bats_pair": {"file": "npc_bats_pair_idle.png", "kind": "anim", "frame": Vector2i(768, 272), "fps": 10.0, "holds": [1.1, 0.7, 1.0, 0.7], "loop": true, "pos": Vector2(258, 737), "size": 190.0, "emote": "?"}, # две мыши у клетки 4 слева; holds — длительность каждого кадра, темп художника
	"gargoyle": {"file": "npc_gargoyle_idle.png", "kind": "anim", "frame": Vector2i(256, 256), "fps": 7.0, "loop": true, "pos": Vector2(800, 175), "size": 110.0, "emote": "!"},
	"white_mage": {"file": "npc_white_mage_idle.png", "kind": "anim", "frame": Vector2i(256, 256), "fps": 7.0, "loop": true, "pos": Vector2(353, 505), "size": 100.0, "emote": "?", "shadow": true},
	"crimson_mystic": {"file": "npc_crimson_mystic_idle.png", "kind": "anim", "frame": Vector2i(256, 256), "fps": 6.0, "loop": true, "pos": Vector2(723, 626), "size": 138.0, "emote": "♥"},
	"pink_drake": {"file": "npc_pink_drake_idle.png", "kind": "anim", "frame": Vector2i(192, 192), "fps": 6.0, "loop": true, "pos": Vector2(95, 845), "size": 86.0, "emote": "♥"},
	"pink_imp": {"file": "npc_pink_imp_idle.png", "kind": "anim", "frame": Vector2i(192, 192), "fps": 8.0, "loop": true, "pos": Vector2(165, 828), "size": 73.0, "emote": "♥"},
	"emerald_serpent": {"file": "npc_emerald_serpent_idle.png", "kind": "anim", "frame": Vector2i(256, 256), "fps": 6.0, "loop": true, "pos": Vector2(883, 782), "size": 108.0, "emote": "?"},
	"smoke_puff": {"file": "obj_smoke_puff_anim.png", "kind": "anim", "frame": Vector2i(256, 256), "fps": 8.0, "loop": false, "pos": Vector2(170, 590), "size": 64.0},
	"abyss_pit_front": {"file": "obj_abyss_pit_front.png", "kind": "static", "pos": Vector2(522.07, 1518.49), "size": 411.33}, # передний край ямы Короля Бездны над чудищем (tools/make_pit_front.gd)
	"watchtower": {"file": "obj_watchtower.png", "kind": "static", "pos": Vector2(393, 392), "size": 64.0},
	"island_sword": {"file": "prop_island_sword.png", "kind": "static", "pos": Vector2(108, 188), "size": ISLAND_PROP_SIZE, "float": 3.0},
	"island_bow": {"file": "prop_island_bow.png", "kind": "static", "pos": Vector2(171, 181), "size": ISLAND_PROP_SIZE, "float": 3.0},
	"island_shield": {"file": "prop_island_shield.png", "kind": "static", "pos": Vector2(232, 188), "size": ISLAND_PROP_SIZE, "float": 3.0},
	"island_crown": {"file": "prop_island_crown.png", "kind": "static", "pos": Vector2(892, 224), "size": ISLAND_PROP_SIZE, "float": 3.0},
	"island_grimoire": {"file": "prop_island_grimoire.png", "kind": "static", "pos": Vector2(944, 215), "size": ISLAND_PROP_SIZE, "float": 3.0}, # корона и книга рядом у клетки 22 справа, зелье убрано (список 24.12.2026)
	"torch_1": {"file": "obj_dungeon_torch.png", "kind": "static", "pos": Vector2(655, 985), "size": 40.0, "torch": true},
	"torch_2": {"file": "obj_dungeon_torch.png", "kind": "static", "pos": Vector2(868, 985), "size": 40.0, "torch": true},
	"torch_3": {"file": "obj_dungeon_torch.png", "kind": "static", "pos": Vector2(228, 1175), "size": 40.0, "torch": true},
	"torch_4": {"file": "obj_dungeon_torch.png", "kind": "static", "pos": Vector2(405, 1175), "size": 40.0, "torch": true},
}
const PORTAL_FILE: String = "obj_portal_vortex_anim.png" # атлас 10×6 кадров 128×168 (tools/pack_map_vortex.gd), маска проёма в альфе
const PORTAL_GRID := Vector2i(10, 6)
const PORTAL_CYCLE: float = 4.8 # секунд на полный круг из 60 кадров
# Проёмы двух арок портала на карте (измерены по PvP_Map.png): центр и ширина тёмного проёма в мире.
# Арка 33 на Горе и арка 34 в Подземелье — один портал, вихрь крутится в обоих.
const PORTAL_ARCHES: Array = [
	{"pos": Vector2(543.2, 438.5), "width": 57.0},
	{"pos": Vector2(65.0, 969.0), "width": 46.0},
]

var fast_mode: bool = false
var ambient: Node2D # MapAmbientFX
var props: Node2D # MapProps
var monsters_root: Node2D # DungeonMonsters (создан сценой)
var left_route: Array[Vector2] = []
const ATTACK_LIFT: float = 26.0 # на сколько чудище привстаёт в атаке
const ATTACK_GROW: float = 1.22 # во сколько раз вырастает в атаке
const KING_ATTACK_GROW: float = 1.1 # Король Бездны и так во весь пролёт: растёт меньше
const KING_FEET: float = 147.0 # от центра кадра до низа его фигуры, px листа
var shared_route: Array[Vector2] = []
var _time: float = 0.0
# Король Бездны в покое: кадры листа idle — 0 глаза закрыты, 1 и 2 взгляд в стороны, 3 хохот
const KING_GLANCE: float = 1.0 # раз в секунду переводит взгляд
const KING_BLINK: float = 0.12
const KING_BLINK_CHANCE: float = 0.3 # иногда моргает, когда переводит взгляд
const KING_LAUGH_MIN: float = 10.0 # пауза между приступами смеха, секунд
const KING_LAUGH_MAX: float = 20.0
const KING_LAUGH: Array = [[3, 0.32], [0, 0.12], [3, 0.32], [0, 0.12], [3, 0.4]] # «ха-ха-ха»: кадр и сколько держится
var _king_look: int = 1
var _king_glance_in: float = KING_GLANCE
var _king_blink: float = 0.0
var _king_laugh_in: float = randf_range(KING_LAUGH_MIN, KING_LAUGH_MAX)
var _king_laugh_t: float = -1.0 # сколько уже смеётся; меньше нуля — не смеётся
var _monsters: Dictionary = {} # id -> {node, base_pos, base_scale, anim: AnimatedSprite2D, phase, attacking}
var _slot_nodes: Dictionary = {} # id -> Node2D (спрайт слота)
var _slot_base: Dictionary = {} # id -> Vector2
var _vortexes: Array[Sprite2D] = [] # живые вихри в проёмах арок 33 и 34
var dungeon: DungeonObjects # подземные объекты Партии 21.12 (null до mount)
var _emote_busy: Dictionary = {}

class Ambient extends Node2D:
	var owner_anim: WorldAnimator
	func _draw() -> void:
		if owner_anim != null:
			owner_anim._draw_ambient(self)

# Строит два слоя рядом с картой: MapAmbientFX под чудищами, MapProps над ними (оба под WorldCellsLayer)
func mount(parent: Node, monsters: Node2D) -> void:
	monsters_root = monsters
	name = "WorldAnimator"
	parent.add_child(self)
	parent.move_child(self, monsters.get_index()) # сам WorldAnimator — перед чудищами
	ambient = Ambient.new()
	(ambient as Ambient).owner_anim = self
	ambient.name = "MapAmbientFX"
	add_child(ambient) # дети рисуются вместе с WorldAnimator, то есть под чудищами
	props = Node2D.new()
	props.name = "MapProps"
	parent.add_child(props)
	parent.move_child(props, monsters.get_index() + 1) # над чудищами, под клетками
	_setup_monsters()
	reload_world()

func set_routes(left: Array[Vector2], shared: Array[Vector2]) -> void:
	left_route = left
	shared_route = shared
	_place_portal()

# --- чудища ---
func _setup_monsters() -> void:
	_monsters.clear()
	var phase: float = 0.0
	for mid in MONSTER_NODES:
		var node: Sprite2D = monsters_root.get_node_or_null(MONSTER_NODES[mid])
		if node == null:
			continue
		var entry := {"node": node, "base_pos": node.position, "base_scale": node.scale, "anim": null, "phase": phase, "attacking": false}
		phase += 2.1
		_monsters[mid] = entry
	reload_monsters()

# Подхват покадровых листов Волны А2: AnimatedSprite2D с теми же позицией, масштабом и фильтром
func reload_monsters() -> void:
	for mid in _monsters:
		var e: Dictionary = _monsters[mid]
		var old: AnimatedSprite2D = e["anim"]
		if old != null and is_instance_valid(old):
			old.queue_free()
		e["anim"] = null
		var node: Sprite2D = e["node"]
		node.visible = true
		var frames: SpriteFrames = ArtAssets.monster_frames(mid)
		if frames == null:
			continue
		var a := AnimatedSprite2D.new()
		a.sprite_frames = frames
		a.position = node.position
		a.scale = node.scale * (float(node.texture.get_width()) / ArtAssets.MONSTER_FRAME if node.texture != null else 1.0)
		a.texture_filter = node.texture_filter
		monsters_root.add_child(a)
		a.play("idle")
		a.animation_finished.connect(_on_monster_anim_finished.bind(mid))
		node.visible = false
		e["anim"] = a
		e["base_scale"] = a.scale

func _on_monster_anim_finished(mid: String) -> void:
	var e: Dictionary = _monsters.get(mid, {})
	var a: AnimatedSprite2D = e.get("anim", null)
	if a != null and is_instance_valid(a) and a.animation == "attack":
		a.play("idle")

# Кадр покоя Короля Бездны через delta секунд настоящего времени
func king_frame(delta: float) -> int:
	if _king_laugh_t >= 0.0:
		_king_laugh_t += delta
		var t: float = _king_laugh_t
		for part in KING_LAUGH:
			if t < part[1]:
				return part[0]
			t -= part[1]
		_king_laugh_t = -1.0
		_king_laugh_in = randf_range(KING_LAUGH_MIN, KING_LAUGH_MAX)
		_king_glance_in = KING_GLANCE
		return _king_look
	_king_laugh_in -= delta
	if _king_laugh_in <= 0.0:
		_king_laugh_t = 0.0
		return KING_LAUGH[0][0]
	_king_blink -= delta
	_king_glance_in -= delta
	if _king_glance_in <= 0.0:
		_king_glance_in += KING_GLANCE
		_king_look = 3 - _king_look
		_king_blink = KING_BLINK if randf() < KING_BLINK_CHANCE else 0.0
	return 0 if _king_blink > 0.0 else _king_look

func monster_uses_sprites(mid: String) -> bool:
	return _monsters.has(mid) and _monsters[mid]["anim"] != null

# Где стоит чудище (в координатах клеток); null — такого нет на карте
func monster_position(mid: String) -> Variant:
	return _monsters[mid]["base_pos"] if _monsters.has(mid) else null

# Фигура чудища на карте: эффект зажигает пламя на ней самой и движется вместе с ней. Размер — ширина кадра в покое
func monster_visual(mid: String) -> Node2D:
	return _monsters[mid]["anim"] if _monsters[mid]["anim"] != null else _monsters[mid]["node"]

func monster_width(mid: String) -> float:
	var e: Dictionary = _monsters[mid]
	return e["base_scale"].x * (ArtAssets.MONSTER_FRAME if e["anim"] != null else e["node"].texture.get_width())

# Атака чудища: покадровый attack (если есть) и рывок к цели; затем возврат в покой
func play_monster_attack(mid: String, target_pos: Vector2) -> void:
	if fast_mode or not _monsters.has(mid):
		return
	var e: Dictionary = _monsters[mid]
	var visual: Node2D = e["anim"] if e["anim"] != null else e["node"]
	var a: AnimatedSprite2D = e["anim"]
	if a != null and a.sprite_frames.has_animation("attack"):
		a.play("attack", ArtifactFX.PACE)
	e["attacking"] = true
	var home: Vector2 = e["base_pos"]
	var home_scale: Vector2 = e["base_scale"]
	var tw := create_tween()
	# привстаёт над клетками и замахивается, держится до конца листа attack, потом садится
	var hold: float = 0.2
	if a != null and a.sprite_frames.has_animation("attack"):
		hold = clampf(a.sprite_frames.get_frame_count("attack") / a.sprite_frames.get_animation_speed("attack") / ArtifactFX.PACE - 0.2, 0.2, 1.0)
	var lunge: Vector2 = home + (target_pos - home).limit_length(24.0) - Vector2(0, ATTACK_LIFT)
	var grow: float = ATTACK_GROW
	if mid == "abyss_king": # низ его фигуры спрятан за краем ямы: растёт от ямы вверх, низ остаётся на месте
		grow = KING_ATTACK_GROW
		var feet: float = KING_FEET * home_scale.y if a != null else 0.0
		lunge = home + Vector2(clampf(target_pos.x - home.x, -14.0, 14.0), 4.0 - feet * (grow - 1.0))
	tw.tween_property(visual, "position", lunge, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(visual, "scale", home_scale * grow, 0.2)
	tw.tween_interval(hold)
	tw.tween_property(visual, "position", home, 0.28)
	tw.parallel().tween_property(visual, "scale", home_scale, 0.28)
	await tw.finished
	e["attacking"] = false

# --- объекты и миньоны Волны А3 ---
# (Пере)загружает слоты из ArtAssets.world_dir: есть файл — появляется спрайт, нет — слот пуст
func reload_world() -> void:
	for id in _slot_nodes:
		if is_instance_valid(_slot_nodes[id]):
			_slot_nodes[id].queue_free()
	_slot_nodes.clear()
	_slot_base.clear()
	for id in WORLD_SLOTS:
		var slot: Dictionary = WORLD_SLOTS[id]
		var tex: Texture2D = ArtAssets.world_texture(slot["file"])
		if tex == null:
			continue
		var node: Node2D
		if slot["kind"] == "anim":
			var fs: Vector2i = slot["frame"]
			var columns: int = maxi(1, tex.get_width() / fs.x)
			var rows: int = maxi(1, tex.get_height() / fs.y)
			var sf := SpriteFrames.new()
			sf.remove_animation("default")
			sf.add_animation("anim")
			sf.set_animation_speed("anim", float(slot["fps"]) * (NPC_FPS_MUL if slot.has("emote") and not slot.has("holds") else 1.0))
			sf.set_animation_loop("anim", slot["loop"])
			for i in columns * rows:
				var at := AtlasTexture.new()
				at.atlas = tex
				at.region = Rect2(i % columns * fs.x, i / columns * fs.y, fs.x, mini(fs.y, tex.get_height()))
				sf.add_frame("anim", at, slot["holds"][i] if slot.has("holds") else 1.0)
			var a := AnimatedSprite2D.new()
			a.sprite_frames = sf
			a.scale = Vector2.ONE * (float(slot["size"]) / maxf(fs.x, fs.y))
			if slot["loop"]:
				a.play("anim")
			else:
				a.animation = "anim" # катапульты и дым стоят на кадре 0, пока не вызван trigger_prop
				a.frame = 0
			node = a
		else:
			var spr := Sprite2D.new()
			spr.texture = tex
			spr.scale = Vector2.ONE * (float(slot["size"]) / maxf(tex.get_width(), tex.get_height()))
			node = spr
		if slot.get("shadow", false):
			node.add_child(_make_shadow(slot, node))
		node.name = "Slot_" + id
		node.position = slot["pos"]
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		props.add_child(node)
		_slot_nodes[id] = node
		_slot_base[id] = slot["pos"]
	_place_portal()
	_place_dungeon()

# Мягкая тень-овал под ступнями миньона (рисуется за спрайтом, в координатах кадра; ступни у ~92% высоты кадра)
func _make_shadow(slot: Dictionary, node: Node2D) -> Polygon2D:
	var fs: Vector2i = slot["frame"]
	var shadow := Polygon2D.new()
	shadow.name = "Shadow"
	shadow.show_behind_parent = true
	var pts := PackedVector2Array()
	var rx: float = fs.x * 0.2
	var ry: float = fs.x * 0.05
	var cy: float = fs.y * (0.92 - 0.5)
	for i in 28:
		var a: float = TAU * float(i) / 28.0
		pts.append(Vector2(cos(a) * rx, cy + sin(a) * ry))
	shadow.polygon = pts
	shadow.color = Color(0.0, 0.0, 0.0, 0.34)
	return shadow

func slot_loaded(id: String) -> bool:
	return _slot_nodes.has(id)

func slot_node(id: String) -> Node2D:
	return _slot_nodes.get(id, null)

# Вихрь в проёмах обеих арок портала (покадровый атлас; нет файла — процедурный вихрь в _draw_ambient)
func _place_portal() -> void:
	for v in _vortexes:
		if is_instance_valid(v):
			v.queue_free()
	_vortexes.clear()
	var tex: Texture2D = ArtAssets.world_texture(PORTAL_FILE)
	if tex == null or props == null:
		return
	var frame_w: float = float(tex.get_width()) / PORTAL_GRID.x
	for arch in PORTAL_ARCHES:
		var v := Sprite2D.new()
		v.name = "PortalVortex"
		v.texture = tex
		v.hframes = PORTAL_GRID.x
		v.vframes = PORTAL_GRID.y
		v.scale = Vector2.ONE * (float(arch["width"]) / frame_w)
		v.position = arch["pos"]
		v.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		props.add_child(v)
		_vortexes.append(v)

# Подземные объекты: паучок, маг, глаза, мышь, меч, книга, катапульта 53, баллиста 75, кубок (assets/art/world/, нет файла — нет объекта)
func _place_dungeon() -> void:
	if props == null:
		return
	if dungeon != null and is_instance_valid(dungeon):
		dungeon.queue_free()
	dungeon = DungeonObjects.new()
	dungeon.name = "DungeonObjects"
	props.add_child(dungeon)
	dungeon.build()

# Герой остановился на клетке (конец хода, в том числе после телепорта): стреляет машина, если она у этой клетки есть (DungeonObjects.SHOOTERS)
func shooter_position(cell: int, side: String = "") -> Variant:
	return dungeon.shooter_position(cell, side) if dungeon != null else null

func shot_release(cell: int) -> float:
	return dungeon.shot_release(cell) if dungeon != null else 0.0

func on_hero_landed(cell: int, side: String = "") -> void:
	if not fast_mode and dungeon != null:
		dungeon.on_hero_landed(cell, side)

# Победа: кубок на финише вспыхивает на 2 секунды
func play_victory() -> void:
	if not fast_mode and dungeon != null:
		dungeon.play_victory()

# Проиграть анимацию дыма рядом с точкой (телепорт, отбрасывание)
func trigger_nearby(world_pos: Vector2, radius: float = 260.0) -> void:
	if fast_mode:
		return
	for id in ["smoke_puff"]:
		if _slot_nodes.has(id) and _slot_nodes[id].position.distance_to(world_pos) <= radius:
			trigger_prop(id)

func trigger_prop(id: String) -> void:
	var n: Node2D = _slot_nodes.get(id, null)
	if n is AnimatedSprite2D:
		n.frame = 0
		n.play("anim")

# Тап по миньону (npc_*): подпрыгивание и значок-эмоция 0.8 с. true — тап поглощён.
func try_tap_minion(world_pos: Vector2) -> bool:
	for id in _slot_nodes:
		var slot: Dictionary = WORLD_SLOTS[id]
		if not slot.has("emote") or _emote_busy.has(id):
			continue
		var n: Node2D = _slot_nodes[id]
		if n.position.distance_to(world_pos) > float(slot["size"]) * 0.6:
			continue
		_emote_busy[id] = true
		var base: Vector2 = _slot_base[id]
		var label := Label.new()
		label.text = slot["emote"]
		label.add_theme_font_size_override("font_size", 30)
		label.add_theme_color_override("font_color", GOLD)
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 8)
		label.position = base + Vector2(-10, -float(slot["size"]) * 0.7 - 24)
		props.add_child(label)
		if not fast_mode:
			var tw := create_tween()
			tw.tween_property(n, "position:y", base.y - 12.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(n, "position:y", base.y, 0.14).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			var tw2 := label.create_tween()
			tw2.tween_property(label, "position:y", label.position.y - 18.0, 0.8)
			tw2.parallel().tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.4)
			tw2.tween_callback(label.queue_free)
			tw2.tween_callback(func(): _emote_busy.erase(id))
		else:
			label.queue_free()
			_emote_busy.erase(id)
		return true
	return false

# --- тик ---
func _process(delta: float) -> void:
	if fast_mode:
		return
	_time += delta
	for mid in _monsters:
		var e: Dictionary = _monsters[mid]
		if e["attacking"]:
			continue
		var visual: Node2D = e["anim"] if e["anim"] != null else e["node"]
		if mid == "abyss_king" and e["anim"] != null and e["anim"].animation == "idle" and e["anim"].sprite_frames.get_frame_count("idle") >= 4:
			e["anim"].pause()
			e["anim"].frame = king_frame(delta / maxf(Engine.time_scale, 0.01)) # от скорости анимаций не зависит
		if e["anim"] == null: # статичная картинка: дыхание и лёгкое покачивание у каждого чудища в своей фазе
			var k: float = sin(_time * 1.6 + e["phase"])
			visual.scale = e["base_scale"] * Vector2(1.0 - 0.012 * k, 1.0 + 0.03 * k)
			visual.position = e["base_pos"] + Vector2(sin(_time * 0.9 + e["phase"]) * 1.2, -1.5 * k)
	for id in _slot_nodes:
		var slot: Dictionary = WORLD_SLOTS[id]
		if slot.has("float") and not _emote_busy.has(id):
			_slot_nodes[id].position.y = _slot_base[id].y + sin(_time * 1.3 + _slot_base[id].x * 0.05) * float(slot["float"])
	if not _vortexes.is_empty():
		var frame: int = mini(PORTAL_GRID.x * PORTAL_GRID.y - 1, int(fmod(_time, PORTAL_CYCLE) / PORTAL_CYCLE * PORTAL_GRID.x * PORTAL_GRID.y))
		for v in _vortexes:
			v.frame = frame
	if dungeon != null:
		dungeon.tick(delta)
	ambient.queue_redraw()

# --- процедурная атмосфера ---
func _draw_ambient(c: Node2D) -> void:
	if fast_mode:
		return
	var t: float = _time
	# падающие камешки левого парящего острова (слева от 20–22)
	_particles(c, Vector2(120, 330), 5, 0.12, 130.0, 14.0, Color(0.55, 0.5, 0.7), 2.2, 1.0)
	# блики на кристаллах и клетках наград
	for pos in _sparkle_points():
		var ph: float = fmod(t * 0.35 + pos.x * 0.013, 1.0)
		var a: float = maxf(0.0, sin(ph * PI)) if ph < 0.35 else 0.0
		if a > 0.0:
			_star(c, pos, 6.0 * a, Color(1, 1, 0.85, a))
	# портал 33: процедурный вихрь, если нет спрайта; выход 34: мягкое синее свечение
	if shared_route.size() > 2:
		var p33: Vector2 = shared_route[1]
		if _vortexes.is_empty():
			_vortex_draw(c, p33 + Vector2(0, -2), 26.0)
		var p34: Vector2 = shared_route[2]
		c.draw_circle(p34, 30.0 + 3.0 * sin(t * 2.0), Color(0.3, 0.6, 1.0, 0.16))
	# подземелье: плавающие пылинки и тлеющие искры
	for i in 14:
		var ph2: float = fmod(t * 0.03 + i * 0.0719, 1.0)
		var x: float = fmod(i * 173.0 + ph2 * 400.0, 1080.0)
		var y: float = 930.0 + fmod(i * 97.0, 600.0) + sin(t * 0.8 + i) * 6.0
		c.draw_circle(Vector2(x, y), 1.6, Color(1.0, 0.8, 0.45, 0.35 + 0.25 * sin(t * 1.5 + i)))
	for id in _slot_nodes: # живой огонёк факелов поверх спрайта-основы
		if WORLD_SLOTS[id].get("torch", false):
			var fl: float = 0.6 + 0.4 * sin(t * 9.0 + _slot_base[id].x) * sin(t * 4.3)
			c.draw_circle(_slot_base[id] + Vector2(0, -12), 12.0 * fl + 6.0, Color(1.0, 0.55, 0.15, 0.25 * fl))
	_lairs(c, t)

func _sparkle_points() -> Array:
	var out: Array = []
	for i in [23, 24, 25, 30]:
		if left_route.size() > i:
			out.append(left_route[i])
	for i in [62, 63, 80]:
		if shared_route.size() > i - 32:
			out.append(shared_route[i - 32])
	out.append(Vector2(1020, 748)) # кристаллы у клеток 5–6 справа
	return out

func _lairs(c: Node2D, t: float) -> void:
	# паук (44–47): нити паутины в верхних углах проёма и редкий блик глаз
	var web := Color(1, 1, 1, 0.22)
	for corner in [Vector2(660, 905), Vector2(868, 905)]:
		var sx: float = 1.0 if corner.x < 760 else -1.0
		for k in 3:
			c.draw_line(corner, corner + Vector2(sx * (22 + 14 * k), 10 + 18 * k), web, 1.2)
		c.draw_arc(corner, 22.0, deg_to_rad(0 if sx > 0 else 90), deg_to_rad(90 if sx > 0 else 180), 8, web, 1.0)
	if sin(t * 0.55) > 0.96:
		c.draw_circle(Vector2(745, 1012), 2.2, Color(1, 0.9, 0.3, 0.9))
		c.draw_circle(Vector2(779, 1012), 2.2, Color(1, 0.9, 0.3, 0.9))
	# рождённый в пепле (66–69): угли и оранжевое мерцание
	var flick: float = 0.5 + 0.5 * sin(t * 7.0) * sin(t * 3.1)
	c.draw_circle(Vector2(312, 1190), 52.0, Color(1.0, 0.4, 0.1, 0.07 + 0.07 * flick))
	_particles(c, Vector2(312, 1230), 12, 0.3, 70.0, 40.0, Color(1.0, 0.55, 0.15), 3.2, -1.0)
	# король бездны (81–86): фиолетово-синий туман и тени из ямы
	for i in 8:
		var ph: float = fmod(t * 0.12 + i * 0.125, 1.0)
		var x: float = 525.0 + sin(i * 2.3 + t * 0.4) * 110.0
		c.draw_circle(Vector2(x, 1510.0 - ph * 70.0), 22.0 + ph * 18.0, Color(0.45, 0.3, 0.85, 0.26 * (1.0 - ph)))
	_particles(c, Vector2(525, 1500), 10, 0.18, 80.0, 110.0, Color(0.35, 0.25, 0.6), 2.6, -1.0)

# Частицы без состояния: i-я частица — функция времени. dir −1 — вверх, +1 — вниз
func _particles(c: Node2D, origin: Vector2, count: int, speed: float, height: float, spread: float, color: Color, r: float, dir: float) -> void:
	for i in count:
		var ph: float = fmod(_time * speed + i / float(count), 1.0)
		var x: float = origin.x + sin(i * 7.13) * spread + sin(ph * 6.0 + i) * 5.0
		var y: float = origin.y + dir * ph * height
		c.draw_circle(Vector2(x, y), r * (1.0 - ph * 0.5), Color(color, 0.9 * (1.0 - ph)))

func _vortex_draw(c: Node2D, at: Vector2, radius: float) -> void:
	c.draw_circle(at, radius, Color(0.1, 0.5, 0.55, 0.25))
	for arm in 3:
		var pts := PackedVector2Array()
		for i in 22:
			var u: float = i / 21.0
			var a: float = _time * 2.4 + arm * TAU / 3.0 + u * 5.0
			pts.append(at + Vector2(cos(a), sin(a)) * radius * (1.0 - u * 0.85))
		c.draw_polyline(pts, Color(0.37, 0.91, 0.84, 0.75), 2.5, true)
	for i in 6: # втягивающиеся искорки
		var ph: float = fmod(_time * 0.8 + i / 6.0, 1.0)
		var a2: float = i * 1.9 + ph * 3.0
		c.draw_circle(at + Vector2(cos(a2), sin(a2)) * radius * 1.4 * (1.0 - ph), 1.8, Color(0.8, 1, 0.95, 1.0 - ph))

func _star(c: Node2D, at: Vector2, r: float, color: Color) -> void:
	c.draw_line(at - Vector2(r, 0), at + Vector2(r, 0), color, 1.6)
	c.draw_line(at - Vector2(0, r), at + Vector2(0, r), color, 1.6)
