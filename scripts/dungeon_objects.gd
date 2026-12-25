class_name DungeonObjects
extends Node2D
# Ожившие предметы: десять в подземелье и две метательные машины на Горе (Партия 21.12.2026, папка друга «PvP_Dungeon_10_Animations_Godot4»).
# Живёт в слое MapProps (создаётся WorldAnimator): над чудищами, под кружками клеток, подсветкой и фишками.
# Игровых последствий нет — только картинка; в fast_mode WorldAnimator не тикает и не вызывает события.
#
#   циклы (общий 6-секундный отсчёт): паучок на нити, синий маг, глаза у стены, летучая мышь, глаза у пола,
#     меч с бликом, летающая книга; огонь кубка — свой круг в 3 с;
#   события: on_hero_landed — катапульты на 53 и 16 справа (1 с), баллисты на 75 и 13 слева (6 кадров), по одному выстрелу
#     за остановку героя, потом возврат в кадр 0; play_victory() — вспышка кубка на 2 с и обратно в огонь.
#
# Координаты и масштабы — из placement.json друга (поле 1407×2048 — это наша карта, сдвига нет, проверено),
# в мир (1080 × 1570.96) переводятся умножением на KX / KY. Рисунки лежат в assets/art/world/
# (tools/pack_dungeon_objects.gd); нет файла — объекта просто нет, как у слотов WorldAnimator.

signal victory_finished

const KX: float = 1080.0 / 1407.0
const KY: float = 1570.96 / 2048.0
const LOOP: float = 6.0 # общий цикл, с: 72 кадра глаз и меча по 12 в секунду, период мага и книги (2 с) укладывается трижды
const LOOP_FPS: float = 12.0
const SHOT_FPS: float = 14.0
const CUP_FPS: float = 16.0
const CUP_IDLE_LOOP: float = 3.0 # 48 кадров огня
const CUP_WIN_TIME: float = 2.0 # 32 кадра вспышки
const CUP_FRAME_SRC: float = 384.0 # кадр у друга; в проекте ленты сжаты до 256, масштаб подгоняется по ширине листа
# Метательные машины: клетка → узел из UNITS и вид. side — чья ветка (на Горе номера клеток у двух дорожек совпадают)
const SHOOTERS: Dictionary = {
	13: {"unit": "Ballista13", "kind": "ballista", "side": "left"},
	16: {"unit": "Catapult16", "kind": "catapult", "side": "right"},
	53: {"unit": "Catapult53", "kind": "catapult"},
	75: {"unit": "Ballista75", "kind": "ballista"},
}

# id друга → место и масштаб в его пикселях поля 1407×2048 (game / game_scale из placement.json)
const MOB_GROW: float = 1.35 # мобы крупнее, чем у друга: на общем виде были мелкими (список 22.12, Г5)
const UNITS: Dictionary = {
	"ThreadSpider": {"pos": Vector2(675, 1237), "scale": 0.4}, # паучок на нити; не чудище «Паук» из логова 44–47
	"BlueMage": {"pos": Vector2(731, 1334), "scale": 0.36 * MOB_GROW, "nudge": Vector2(0, -10)},
	"WallEyes": {"pos": Vector2(780, 1298), "scale": 0.413 * MOB_GROW},
	"Bat": {"pos": Vector2(724, 1506), "scale": 0.406 * MOB_GROW},
	"LowerEyes": {"pos": Vector2(729, 1604), "scale": 0.406 * MOB_GROW},
	"Sword": {"pos": Vector2(800, 1581), "scale": 0.412},
	"Catapult53": {"pos": Vector2(1361, 1542), "scale": 0.8, "nudge": Vector2(-84, 24)},
	"Ballista75": {"pos": Vector2(159, 1841), "scale": 1.18, "nudge": Vector2(12, -6)},
	"Ballista13": {"pos": Vector2(637, 885), "scale": 0.8, "nudge": Vector2(-20, -42)}, # между 13 и 14 слева, приподнята (список 24.12.2026)
	"Catapult16": {"pos": Vector2(988, 668), "scale": 0.6, "nudge": Vector2(-10, 18)}, # стоит на клетках 16–17 справа
	"FlyingBook": {"pos": Vector2(304, 1825), "scale": 0.5, "nudge": Vector2(85, -25)},
	"FinishCup": {"pos": Vector2(1303, 1958), "scale": 0.52, "nudge": Vector2(16, -45)}, # nudge — сдвиг в мире: без него левая ручка кубка заходит на клетку 90
}
# где у друга лежит спрайт внутри узла-обёртки (учтено смещение рисунка в кадре механизма)
const CATAPULT_OFFSET := Vector2(-35, -11)
const BALLISTA_OFFSET := Vector2(43, -27)
const CUP_CENTER := Vector2(0, -171) # опора кубка — низ ножки, картинка и огонь центрируются выше
# глаза и меч: «база» (рисунок) и лист-поверх (моргание, блик) делят одну опорную точку — левый верх кадра в этих пикселях
const PIVOTS: Dictionary = {"WallEyes": Vector2(27, 60), "LowerEyes": Vector2(45, 24), "Sword": Vector2(62, 112)}
const LAYERED: Dictionary = {
	"WallEyes": {"base": "obj_wall_eyes_base.png", "anim": "obj_wall_eyes_anim.png"},
	"LowerEyes": {"base": "obj_floor_eyes_base.png", "anim": "obj_floor_eyes_anim.png"},
	"Sword": {"base": "obj_sword_base.png", "anim": "obj_sword_glint_anim.png"},
}
const CUP_FILE := "obj_finish_cup.png"
const CUP_IDLE_FILE := "obj_finish_cup_idle.png"
const CUP_WIN_FILE := "obj_finish_cup_win.png"

var units: Dictionary = {} # id друга → узел-обёртка
var _t: float = 0.0
var _thread: Line2D
var _spider_body: Sprite2D
var _mage: Sprite2D
var _bat: Sprite2D
var _book: Sprite2D
var _layers: Array[Sprite2D] = [] # листы глаз и меча, кадры идут по общему кругу
var _shots: Dictionary = {} # клетка → {"sprite": Sprite2D, "length": с, "t": прошло с начала; -1 — стоит}
var _cup_fx: Sprite2D
var _cup_idle: Texture2D
var _cup_win: Texture2D
var _cup_t: float = 0.0
var _cup_winning: bool = false

# Создаёт объекты заново (повторный вызов — перезагрузка после смены assets/art/world/)
func build() -> void:
	for c in get_children():
		c.queue_free()
	units.clear()
	_layers.clear()
	_shots.clear()
	_thread = null
	_spider_body = null
	_mage = null
	_bat = null
	_book = null
	_cup_fx = null
	_t = 0.0
	_cup_t = 0.0
	_cup_winning = false
	_build_spider()
	_build_mage()
	_build_bat()
	for id in LAYERED:
		_build_layered(id)
	for cell in SHOOTERS:
		_build_shooter(cell)
	_build_book()
	_build_cup()
	tick(0.0)

func _tex(file_name: String) -> Texture2D:
	return ArtAssets.world_texture(file_name)

# Узел-обёртка по таблице UNITS: положение и масштаб друга, пересчитанные в мир
func _unit(id: String) -> Node2D:
	var spec: Dictionary = UNITS[id]
	var u := Node2D.new()
	u.name = id
	var p: Vector2 = spec["pos"]
	u.position = Vector2(p.x * KX, p.y * KY) + spec.get("nudge", Vector2.ZERO)
	u.scale = Vector2.ONE * float(spec["scale"]) * KX
	u.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(u)
	units[id] = u
	return u

func _sprite(parent: Node2D, tex: Texture2D, pos: Vector2, centered: bool = true) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.position = pos
	s.centered = centered
	parent.add_child(s)
	return s

func _build_spider() -> void:
	var tex: Texture2D = _tex("obj_dungeon_spider.png")
	if tex == null:
		return
	var u: Node2D = _unit("ThreadSpider")
	_thread = Line2D.new()
	_thread.width = 4.0
	_thread.default_color = Color("#16120e")
	_thread.points = PackedVector2Array([Vector2(0, -89), Vector2.ZERO])
	u.add_child(_thread)
	_spider_body = _sprite(u, tex, Vector2(0, 18))

func _build_mage() -> void:
	var tex: Texture2D = _tex("npc_blue_mage.png")
	if tex != null:
		_mage = _sprite(_unit("BlueMage"), tex, Vector2.ZERO)

func _build_bat() -> void:
	var tex: Texture2D = _tex("npc_bat_cave.png")
	if tex != null:
		_bat = _sprite(_unit("Bat"), tex, Vector2.ZERO)

# Глаза у стены, глаза у пола, меч: рисунок + лист 12×6 поверх в одной опорной точке
func _build_layered(id: String) -> void:
	var base: Texture2D = _tex(LAYERED[id]["base"])
	var anim: Texture2D = _tex(LAYERED[id]["anim"])
	if base == null and anim == null:
		return
	var u: Node2D = _unit(id)
	var offset: Vector2 = -(PIVOTS[id] as Vector2)
	if base != null:
		_sprite(u, base, offset, false)
	if anim != null:
		var s: Sprite2D = _sprite(u, anim, offset, false)
		s.hframes = 12
		s.vframes = 6
		_layers.append(s)

# Катапульта и баллиста: стоят на кадре 0, один выстрел за on_hero_landed своей клетки
func _build_shooter(cell: int) -> void:
	var bolt: bool = is_ballista(cell)
	var tex: Texture2D = _tex("obj_ballista_anim.png" if bolt else "obj_catapult_left_anim.png")
	if tex == null:
		return
	var s: Sprite2D = _sprite(_unit(SHOOTERS[cell]["unit"]), tex, BALLISTA_OFFSET if bolt else CATAPULT_OFFSET)
	s.hframes = maxi(1, tex.get_width() / 256)
	s.vframes = maxi(1, tex.get_height() / 256)
	_shots[cell] = {"sprite": s, "length": 6.0 / SHOT_FPS if bolt else 1.0, "t": -1.0}

static func is_ballista(cell: int) -> bool:
	return SHOOTERS[cell]["kind"] == "ballista"

# Стоит ли у клетки машина. side — ветка героя, пусто — не важно
func has_shooter(cell: int, side: String = "") -> bool:
	return _shots.has(cell) and (side.is_empty() or SHOOTERS[cell].get("side", side) == side)

func _build_book() -> void:
	var tex: Texture2D = _tex("obj_flying_book_idle.png")
	if tex == null:
		return
	_book = _sprite(_unit("FlyingBook"), tex, Vector2.ZERO)
	_book.hframes = 4
	_book.vframes = 3

# Кубок: неподвижная картинка + прозрачный слой огня (8×6, цикл 3 с), на победу — слой вспышки (8×4, 2 с)
func _build_cup() -> void:
	var tex: Texture2D = _tex(CUP_FILE)
	if tex == null:
		return
	var u: Node2D = _unit("FinishCup")
	_sprite(u, tex, CUP_CENTER)
	_cup_idle = _tex(CUP_IDLE_FILE)
	_cup_win = _tex(CUP_WIN_FILE)
	if _cup_idle != null:
		_cup_fx = _sprite(u, _cup_idle, CUP_CENTER)
		_set_cup_layer(false)

func _set_cup_layer(winning: bool) -> void:
	if _cup_fx == null:
		return
	var tex: Texture2D = _cup_win if (winning and _cup_win != null) else _cup_idle
	_cup_fx.texture = tex
	_cup_fx.hframes = 8
	_cup_fx.vframes = 4 if tex == _cup_win else 6
	_cup_fx.scale = Vector2.ONE * (CUP_FRAME_SRC / (float(tex.get_width()) / 8.0)) # лента сжата до 256 — растягиваем до исходных 384

# --- события ---
# Герой остановился на клетке машины (SHOOTERS) — один выстрел; пока выстрел идёт, повтор игнорируется
func on_hero_landed(cell: int, side: String = "") -> void:
	if not has_shooter(cell, side):
		return
	var shot: Dictionary = _shots[cell]
	if float(shot["t"]) >= 0.0:
		return
	shot["t"] = 0.0
	(shot["sprite"] as Sprite2D).frame = 0

# Середина механизма в мире; null — на этой клетке его нет
func shooter_position(cell: int, side: String = "") -> Variant:
	if not has_shooter(cell, side):
		return null
	var s: Sprite2D = _shots[cell]["sprite"]
	return s.get_parent().position + s.position * s.get_parent().scale

# Снаряды вырезаются из тех же листов: кадр листа, рамка снаряда в нём, кадр, на котором он улетел за край, и точка вылета
const SPEAR_ANGLE: float = 0.65 # стрела баллисты нарисована под углом вверх-вправо
const PROJECTILES: Dictionary = {
	"catapult": {"frame": 8, "rect": Rect2(32, 50, 46, 50), "gone": 10, "exit": Vector2(4, 104)},
	"ballista": {"frame": 2, "rect": Rect2(110, 54, 92, 66), "gone": 5, "exit": Vector2(240, 8)},
}

# Через сколько секунд после начала выстрела снаряд ушёл с листа и дальше летит отдельно
func shot_release(cell: int) -> float:
	return float(PROJECTILES[SHOOTERS[cell]["kind"]]["gone"]) / SHOT_FPS if _shots.has(cell) else 0.0

func shot_exit(cell: int) -> Vector2:
	var k: Vector2 = (_shots[cell]["sprite"] as Sprite2D).get_parent().scale
	return shooter_position(cell) + (PROJECTILES[SHOOTERS[cell]["kind"]]["exit"] - Vector2(128, 128)) * k

func make_projectile(cell: int) -> Sprite2D:
	var sheet: Sprite2D = _shots[cell]["sprite"]
	var spec: Dictionary = PROJECTILES[SHOOTERS[cell]["kind"]]
	var s := Sprite2D.new()
	s.texture = sheet.texture
	s.region_enabled = true
	s.region_rect = Rect2(Vector2(spec["frame"] % sheet.hframes, spec["frame"] / sheet.hframes) * 256.0 + spec["rect"].position, spec["rect"].size)
	s.scale = sheet.get_parent().scale
	s.position = shot_exit(cell)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return s

func shot_active(cell: int) -> bool:
	return _shots.has(cell) and float(_shots[cell]["t"]) >= 0.0

# Победа подтверждена: кубок вспыхивает на 2 с и снова горит ровно
func play_victory() -> void:
	if _cup_fx == null:
		return
	_cup_winning = true
	_cup_t = 0.0
	_set_cup_layer(true)
	_cup_fx.frame = 0

func cup_winning() -> bool:
	return _cup_winning

# --- тик ---
func tick(delta: float) -> void:
	_t = fmod(_t + delta, LOOP)
	var a: float = _t * TAU / LOOP
	if _thread != null: # паучок опускается на нити и поднимается обратно
		var drop: float = 16.0 * (1.0 - cos(2.0 * a))
		_thread.set_point_position(1, Vector2(0, drop))
		_spider_body.position.y = 18.0 + drop
	if _mage != null: # синий маг парит: период 2 с, ±11 по горизонтали, ±3 по вертикали
		var phase: float = TAU * fmod(_t, 2.0) / 2.0
		_mage.position = Vector2(11.0 * sin(phase), -3.0 * sin(2.0 * phase))
	if _bat != null:
		_bat.position = Vector2(5.0 * sin(a), 4.0 - 7.0 * cos(2.0 * a))
	for s in _layers:
		s.frame = mini(71, int(_t * LOOP_FPS))
	if _book != null:
		_book.frame = mini(11, int(fmod(_t, 2.0) * 6.0))
	for cell in _shots:
		var shot: Dictionary = _shots[cell]
		if float(shot["t"]) < 0.0:
			continue
		shot["t"] = float(shot["t"]) + delta
		var spr: Sprite2D = shot["sprite"]
		if float(shot["t"]) >= float(shot["length"]):
			shot["t"] = -1.0
			spr.frame = 0
		else:
			spr.frame = mini(spr.hframes * spr.vframes - 1, int(float(shot["t"]) * SHOT_FPS))
	if _cup_fx != null:
		_cup_t += delta
		if _cup_winning and _cup_t >= CUP_WIN_TIME:
			_cup_winning = false
			_cup_t -= CUP_WIN_TIME
			_set_cup_layer(false)
			victory_finished.emit()
		if not _cup_winning:
			_cup_t = fmod(_cup_t, CUP_IDLE_LOOP) # огонь идёт по кругу, счётчик не растёт
		var count: int = 32 if _cup_winning else 48
		_cup_fx.frame = mini(count - 1, int(_cup_t * CUP_FPS))
