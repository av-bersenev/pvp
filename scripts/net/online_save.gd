class_name OnlineSave
extends RefCounted
# Запомненная сетевая партия (user://online_session.json): комната, своё место и ключ, номер партии и версия игры.
# По ней можно вернуться после закрытой вкладки или перезапуска. Саму запись партии хранит сервер.
# В headless-режиме (тесты) файла нет, пока tests не включат его (force_enabled) и не поменяют path.

const MAX_AGE: int = 24 * 3600 # как долго сервер держит комнату без обращений
static var path: String = "user://online_session.json"
static var force_enabled: bool = false

static func enabled() -> bool:
	return force_enabled or DisplayServer.get_name() != "headless"

static func write(data: Dictionary) -> void:
	if not enabled():
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))

static func delete() -> void:
	if enabled() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# Сохранённая партия или {}: файла нет, он повреждён, устарел или от другой версии игры (такие удаляются)
static func read(build: String) -> Dictionary:
	if not enabled() or not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var json := JSON.new()
	var parsed: Variant = json.data if json.parse(f.get_as_text()) == OK else null
	f.close()
	if parsed is Dictionary and valid(parsed, build):
		return parsed
	delete()
	return {}

static func valid(d: Dictionary, build: String) -> bool:
	for key in ["server", "code", "token", "player", "seed", "build", "saved_at"]:
		if not d.has(key):
			return false
	if str(d["build"]) != build or str(d["code"]).is_empty() or str(d["token"]).is_empty():
		return false
	if int(d["player"]) < 0 or int(d["player"]) > 1:
		return false
	return int(Time.get_unix_time_from_system()) - int(d["saved_at"]) <= MAX_AGE
