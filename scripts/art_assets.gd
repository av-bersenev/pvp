class_name ArtAssets
extends RefCounted
# Единая загрузка иллюстраций из assets/art/ с кэшем. Нет файла — null: интерфейс рисует заглушку.

const ARTIFACT_PATH := "res://assets/art/artifacts/art_%s.png"
const HERO_PATH := "res://assets/art/heroes/hero_%s.png"
const MONSTER_PATH := "res://assets/art/monsters/monster_%s.png"
const MONSTER_ALIASES: Dictionary = {"ash_born": ["ashborn"]}
# Другие имена файлов портретов, под которыми они могут прийти
const HERO_ALIASES: Dictionary = {"skairon": ["skyron"], "false_richard": ["richard"]}

# Покадровые спрайт-листы героев: горизонтальные полосы, кадр FRAME_SIZE×FRAME_SIZE (tools/pack_spritesheet.gd)
static var characters_dir: String = "res://assets/art/characters/" # тесты подменяют папку
const FRAME_SIZE: int = 256
const SHEET_ANIMS: Dictionary = { # анимация -> [FPS, цикл]
	"idle": [5.5, true], "run": [11.0, true], "action": [9.5, false], "hit": [8.0, false],
	"blink_out": [22.0, false], "blink_in": [20.0, false],
	"cast": [16.0, false], "run_start": [16.0, false], "run_end": [18.0, false],
	"leap": [12.0, false]} # leap — прыжок Лжеричарда VII с ударом меча в землю
const LONG_IDLE_FRAMES: int = 10 # длинный покой (Фатих с перелистыванием страниц) играется бодрее
const LONG_IDLE_FPS: float = 8.0
const FLIGHT_ANIMS: Array = ["run_start", "run", "run_end"]
const LONG_ACTION_FRAMES: int = 12 # длинное действие (печать Джейн) играется быстрее
const LONG_ACTION_FPS: float = 20.0

static var _cache: Dictionary = {} # путь -> Texture2D
static var _frames_cache: Dictionary = {} # hero_id -> SpriteFrames или null
# Чудища (Волна А2): monster_<id>_{idle,attack}.png, кадр 384×384; тесты подменяют папку
static var monsters_dir: String = "res://assets/art/monsters/"
const MONSTER_FRAME: int = 384
const MONSTER_ANIMS: Dictionary = {"idle": [5.5, true], "attack": [10.0, false]}
const MONSTER_FPS: Dictionary = { # своя скорость листов у каждого чудища (иначе MONSTER_ANIMS); замедлено ~на треть против исходных 7.5 / 7.5 / 5.5
	"spider": {"idle": 5.0, "attack": 6.5}, "ash_born": {"idle": 5.0, "attack": 9.0}, "abyss_king": {"idle": 3.8, "attack": 6.0}}
static var _monster_frames_cache: Dictionary = {}
# Объекты и миньоны карты (Волна А3): assets/art/world/<файл>.png; тесты подменяют папку
static var world_dir: String = "res://assets/art/world/"
static var _world_cache: Dictionary = {}

static func artifact_icon(artifact_id: String) -> Texture2D:
	return _load(ARTIFACT_PATH % artifact_id)

static func hero_portrait(hero_id: String) -> Texture2D:
	return _load_first(HERO_PATH, hero_id, HERO_ALIASES)

static func monster_icon(monster_id: String) -> Texture2D:
	return _load_first(MONSTER_PATH, monster_id, MONSTER_ALIASES)

static func _load_first(pattern: String, id: String, aliases: Dictionary) -> Texture2D:
	for file_name in [id] + aliases.get(id, []):
		var texture: Texture2D = _load(pattern % file_name)
		if texture != null:
			return texture
	return null

static func _load(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	if not ResourceLoader.exists(path):
		return null
	_cache[path] = load(path)
	return _cache[path]

# Строка кадра, на которой стоит фигура: самый нижний непрозрачный пиксель всей полосы
# (по всем кадрам сразу, чтобы прыжки внутри анимации сохранялись). -1 — не удалось прочитать.
# first_frame_only — только по первому кадру (прыжок leap: ледяные брызги удара ниже ступней не в счёт).
static func _feet_row(tex: Texture2D, first_frame_only: bool = false) -> int:
	var img: Image = tex.get_image()
	if img == null:
		return -1
	if img.is_compressed():
		img.decompress()
	var w: int = mini(img.get_width(), FRAME_SIZE) if first_frame_only else img.get_width()
	for y in range(mini(img.get_height(), FRAME_SIZE) - 1, -1, -1):
		for x in w:
			if img.get_pixel(x, y).a > 0.5:
				return y + 1
	return -1

# SpriteFrames героя из листов hero_<id>_{idle,run,action,hit,blink_out,blink_in}.png. Нет листа idle — null (рисуется медальон).
# Остальные анимации необязательны: без них герой остаётся в idle.
static func hero_frames(hero_id: String) -> SpriteFrames:
	var key: String = characters_dir + hero_id
	if _frames_cache.has(key):
		return _frames_cache[key]
	var frames: SpriteFrames = null
	for file_name in [hero_id] + HERO_ALIASES.get(hero_id, []):
		var sf := SpriteFrames.new()
		sf.remove_animation("default")
		var ok: bool = false
		for anim in SHEET_ANIMS:
			var tex: Texture2D = _load_sheet("%shero_%s_%s.png" % [characters_dir, file_name, anim])
			if tex == null or tex.get_width() < FRAME_SIZE:
				continue
			sf.add_animation(anim)
			sf.set_animation_speed(anim, SHEET_ANIMS[anim][0])
			sf.set_animation_loop(anim, SHEET_ANIMS[anim][1])
			for i in tex.get_width() / FRAME_SIZE:
				var at := AtlasTexture.new()
				at.atlas = tex
				at.region = Rect2(i * FRAME_SIZE, 0, FRAME_SIZE, mini(FRAME_SIZE, tex.get_height()))
				sf.add_frame(anim, at)
			if anim == "action" and sf.get_frame_count(anim) >= LONG_ACTION_FRAMES:
				sf.set_animation_speed(anim, LONG_ACTION_FPS)
			if anim == "idle" and sf.get_frame_count(anim) >= LONG_IDLE_FRAMES:
				sf.set_animation_speed(anim, LONG_IDLE_FPS)
			sf.set_meta("feet_" + anim, _feet_row(tex, anim == "leap"))
			ok = ok or anim == "idle"
		# Полётный герой: взлёт, полёт и посадка не притягиваются к земле по парящим ботинкам, берём линию покоя
		if sf.has_animation("run_start") and sf.has_animation("run_end") and sf.has_animation("run") and sf.has_meta("feet_idle"):
			for fa in FLIGHT_ANIMS:
				sf.set_meta("feet_" + fa, sf.get_meta("feet_idle"))
		if ok:
			frames = sf
			break
	_frames_cache[key] = frames
	return frames

static func clear_hero_frames() -> void:
	_frames_cache.clear()

static func _load_sheet(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	if path.begins_with("res://") or not FileAccess.file_exists(path):
		return null
	var img: Image = Image.load_from_file(path)
	return ImageTexture.create_from_image(img) if img != null else null

# SpriteFrames чудища из листов monster_<id>_{idle,attack}.png. Нет листа idle — null (рисуется статичная картинка).
static func monster_frames(monster_id: String) -> SpriteFrames:
	var key: String = monsters_dir + monster_id
	if _monster_frames_cache.has(key):
		return _monster_frames_cache[key]
	var frames: SpriteFrames = null
	for file_name in [monster_id] + MONSTER_ALIASES.get(monster_id, []):
		var sf := SpriteFrames.new()
		sf.remove_animation("default")
		var ok: bool = false
		for anim in MONSTER_ANIMS:
			var tex: Texture2D = _load_sheet("%smonster_%s_%s.png" % [monsters_dir, file_name, anim])
			if tex == null or tex.get_width() < MONSTER_FRAME:
				continue
			sf.add_animation(anim)
			sf.set_animation_speed(anim, MONSTER_FPS.get(monster_id, {}).get(anim, MONSTER_ANIMS[anim][0]))
			sf.set_animation_loop(anim, MONSTER_ANIMS[anim][1])
			for i in tex.get_width() / MONSTER_FRAME:
				var at := AtlasTexture.new()
				at.atlas = tex
				at.region = Rect2(i * MONSTER_FRAME, 0, MONSTER_FRAME, mini(MONSTER_FRAME, tex.get_height()))
				sf.add_frame(anim, at)
			ok = ok or anim == "idle"
		if ok:
			frames = sf
			break
	_monster_frames_cache[key] = frames
	return frames

static func clear_monster_frames() -> void:
	_monster_frames_cache.clear()

# Текстура из assets/art/world/ по имени файла; нет файла — null
static func world_texture(file_name: String) -> Texture2D:
	var key: String = world_dir + file_name
	if _world_cache.has(key):
		return _world_cache[key]
	var tex: Texture2D = _load_sheet(key)
	_world_cache[key] = tex
	return tex

static func clear_world_cache() -> void:
	_world_cache.clear()

# Призванный скелет Скайрона (assets/art/world/npc_skeleton_shadow_{spawn,idle,despawn}.png, кадр 256×256).
# Нет листа idle — null (ловушка рисуется значком).
const SKELETON_ANIMS: Dictionary = {"spawn": [14.0, false], "idle": [6.0, true], "despawn": [14.0, false]}
static func skeleton_frames() -> SpriteFrames:
	var key: String = world_dir + "#skeleton"
	if _world_cache.has(key):
		return _world_cache[key]
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for anim in SKELETON_ANIMS:
		var tex: Texture2D = world_texture("npc_skeleton_shadow_%s.png" % anim)
		if tex == null or tex.get_width() < FRAME_SIZE:
			continue
		sf.add_animation(anim)
		sf.set_animation_speed(anim, SKELETON_ANIMS[anim][0])
		sf.set_animation_loop(anim, SKELETON_ANIMS[anim][1])
		for i in tex.get_width() / FRAME_SIZE:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(i * FRAME_SIZE, 0, FRAME_SIZE, mini(FRAME_SIZE, tex.get_height()))
			sf.add_frame(anim, at)
	var out: SpriteFrames = sf if sf.has_animation("idle") else null
	_world_cache[key] = out
	return out

# Рисованный кубик dice_ink (tools/pack_dice.gd): assets/art/ui/dice/ink_roll_<грань>.png, сетка 8×4 кадров 256×256.
# Анимация "roll" — 32 кадра кувыркания, последний кадр лежит выпавшей гранью вверх. Нет листа — null
# (DiceOverlay рисует процедурный кубик). Кадр выбирает DiceOverlay по физике полёта, FPS — только для справки.
const DICE_PATH := "res://assets/art/ui/dice/ink_roll_%d.png"
const DICE_FRAME: int = 256
const DICE_COLS: int = 8
const DICE_ROWS: int = 4
static var _dice_cache: Dictionary = {} # грань -> SpriteFrames или null
static func dice_frames(face: int) -> SpriteFrames:
	face = clampi(face, 1, 6)
	if _dice_cache.has(face):
		return _dice_cache[face]
	var out: SpriteFrames = null
	var tex: Texture2D = _load(DICE_PATH % face)
	if tex != null and tex.get_width() >= DICE_COLS * DICE_FRAME and tex.get_height() >= DICE_ROWS * DICE_FRAME:
		out = SpriteFrames.new()
		out.remove_animation("default")
		out.add_animation("roll")
		out.set_animation_speed("roll", 20.0)
		out.set_animation_loop("roll", false)
		for i in DICE_COLS * DICE_ROWS:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2((i % DICE_COLS) * DICE_FRAME, (i / DICE_COLS) * DICE_FRAME, DICE_FRAME, DICE_FRAME)
			out.add_frame("roll", at)
	_dice_cache[face] = out
	return out

static func clear_dice_cache() -> void:
	_dice_cache.clear()
