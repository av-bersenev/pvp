class_name ArtAssets
extends RefCounted
# Единая загрузка иллюстраций из assets/art/ с кэшем. Нет файла — null: интерфейс рисует заглушку.

const ARTIFACT_PATH := "res://assets/art/artifacts/art_%s.png"
const HERO_PATH := "res://assets/art/heroes/hero_%s.png"
const MONSTER_PATH := "res://assets/art/monsters/monster_%s.png"
const MONSTER_ALIASES: Dictionary = {"ash_born": ["ashborn"]}
# Другие имена файлов портретов, под которыми они могут прийти
const HERO_ALIASES: Dictionary = {"skairon": ["skyron"], "false_richard": ["richard"]}

static var _cache: Dictionary = {} # путь -> Texture2D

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
