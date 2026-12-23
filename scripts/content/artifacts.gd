class_name Artifacts
extends RefCounted
# Все артефакты игры: Artifacts.of("diamond_arrow") — объект из scripts/content/artifacts/diamond_arrow.gd.
# Новый артефакт: файл там, строка в GameData.ARTIFACTS, тексты в переводах, показ в scripts/fx/ (см. docs/ARCHITECTURE.md).

const DIR: String = "res://scripts/content/artifacts/"

static var _all: Dictionary = {}

static func of(id: String) -> ArtifactDef:
	if not _all.has(id):
		var def: ArtifactDef = load(DIR + id + ".gd").new()
		def.id = id
		_all[id] = def
	return _all[id]

# id артефактов раздела энциклопедии по порядку
static func in_group(group: String) -> Array:
	var ids: Array = GameData.ARTIFACTS.keys().filter(func(id): return of(id).group == group)
	ids.sort_custom(func(a, b): return of(a).shelf < of(b).shelf)
	return ids
