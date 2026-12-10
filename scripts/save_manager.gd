class_name SaveManager
extends RefCounted
# Файл автосохранения партии (user://autosave.json). Только ввод-вывод и проверка формата;
# что именно сохранять и как восстанавливать, знает game_board.gd.
# В headless-режиме (тесты, autorun) работа с файлом полностью отключена.

const SAVE_VERSION: int = 1
static var path: String = "user://autosave.json"
static var force_enabled: bool = false # только для tests/scenarios.gd: проверка записи и чтения

static func enabled() -> bool:
	return force_enabled or DisplayServer.get_name() != "headless"

static func exists() -> bool:
	return enabled() and FileAccess.file_exists(path)

static func delete() -> void:
	if enabled() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

static func write(data: Dictionary) -> void:
	if not enabled():
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))

# Возвращает словарь сохранения или {} (файла нет / он повреждён — повреждённый удаляется)
static func read() -> Dictionary:
	if not exists():
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var json := JSON.new() # parse() возвращает код ошибки без шума в консоли
	var parsed: Variant = json.data if json.parse(f.get_as_text()) == OK else null
	f.close()
	if not (parsed is Dictionary) or not validate(parsed):
		delete()
		return {}
	return parsed

# Минимальная проверка структуры: версия, два игрока с известными героями, клетки в пределах маршрута
static func validate(d: Dictionary) -> bool:
	if int(d.get("save_version", -1)) != SAVE_VERSION:
		return false
	for key in ["turn_count", "current_player_idx", "players", "available_artifacts", "traps"]:
		if not d.has(key):
			return false
	var players: Variant = d["players"]
	if not (players is Array) or players.size() != 2:
		return false
	for p in players:
		if not (p is Dictionary):
			return false
		if not GameData.HEROES.has(str(p.get("hero_id", ""))):
			return false
		var step: int = int(p.get("step", -1))
		if step < 0 or step > 90:
			return false
		if not (p.get("artifacts", null) is Array):
			return false
		for aid in p["artifacts"]:
			if not GameData.ARTIFACTS.has(str(aid)):
				return false
		if str(p.get("side", "")) not in ["left", "right"]:
			return false
	if not (d["available_artifacts"] is Array) or not (d["traps"] is Array):
		return false
	for aid in d["available_artifacts"]:
		if not GameData.ARTIFACTS.has(str(aid)):
			return false
	if str(d.get("mode", "hotseat")) not in ["hotseat", "ai"]:
		return false
	var cur: int = int(d["current_player_idx"])
	return cur == 0 or cur == 1

# Краткая сводка для главного меню: номер хода, герои и клетки
static func summary(d: Dictionary) -> String:
	var parts: Array[String] = []
	for p in d["players"]:
		var tag: String = I18n.t("save.ai_tag") if bool(p.get("is_ai", false)) else ""
		parts.append(I18n.t("save.player") % [GameData.hero_short(str(p["hero_id"])), I18n.player_name(str(p.get("base_name", "")).get_slice(" ", 0)), tag, int(p["step"])])
	var level: String = I18n.t("difficulty.novice") if str(d.get("ai_difficulty", "")) == "novice" else I18n.t("difficulty.experienced")
	var mode_txt: String = I18n.t("save.mode_ai") % level if str(d.get("mode", "hotseat")) == "ai" else ""
	return I18n.t("save.summary") % [mode_txt, int(d["turn_count"]) + 1, parts[0], parts[1]]
