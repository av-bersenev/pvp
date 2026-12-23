class_name Heroes
extends RefCounted
# Все герои игры: Heroes.of("jane") — объект из scripts/content/heroes/jane.gd. Героя ещё нет ("") — пустая основа HeroDef.

const DIR: String = "res://scripts/content/heroes/"

static var _all: Dictionary = {}

static func of(id: String) -> HeroDef:
	if not _all.has(id):
		var def: HeroDef = HeroDef.new() if id.is_empty() else load(DIR + id + ".gd").new()
		def.id = id
		_all[id] = def
	return _all[id]
