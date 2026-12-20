class_name Sfx
# Проигрывание коротких звуков. Временные заглушки лежат в assets/audio/placeholder/<группа>/,
# окончательные — в assets/audio/sfx/<группа>/ и имеют приоритет: замена не требует правки кода.

const FINAL_DIR: String = "res://assets/audio/sfx/"
const PLACEHOLDER_DIR: String = "res://assets/audio/placeholder/"

static func path(group: String, sound: String) -> String:
	var final_path: String = FINAL_DIR + "%s/%s.wav" % [group, sound]
	return final_path if ResourceLoader.exists(final_path) else PLACEHOLDER_DIR + "%s/%s.wav" % [group, sound]

# host — узел, переживающий эффект (поле): звук не обрывается, когда эффект убирает свои узлы.
# Возвращает null, если звук выключен в настройках или файла нет.
static func play(host: Node, group: String, sound: String) -> AudioStreamPlayer:
	var session: Node = host.get_node_or_null("/root/GameSession")
	var volume: float = session.sound_volume if session != null else 1.0
	var file: String = path(group, sound)
	if volume <= 0.0 or not ResourceLoader.exists(file):
		return null
	var player := AudioStreamPlayer.new()
	player.stream = load(file)
	player.volume_db = linear_to_db(volume)
	player.finished.connect(player.queue_free)
	host.add_child(player)
	player.play()
	return player
