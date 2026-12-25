extends SceneTree
# Готовит рисованные надписи художника (InkFX, 23.12.2026) для PhraseOverlay: целые картинки копируются,
# а из них же вырезаются детали рамки без букв (кристалл с камнями сверху и снизу, крыло) — ими обрамляются остальные фразы.
# Запуск: godot --headless --path . --script res://tools/cut_ink_fx.gd

const SRC: String = "res://assets/incoming/23.12.2026/InkFX/BattleWords/art/"
const OUT: String = "res://assets/art/fx/ink_words/"
const WHOLE: Array[String] = ["lose_turn", "shield", "forward", "back", "extra_turn"] # «оглушение» не берём: оно скрыло бы число пропусков
const PARTS: Dictionary = {
	"good_crest": ["forward", Rect2i(190, 4, 262, 58)],
	"good_base": ["forward", Rect2i(166, 253, 354, 66)],
	"good_wing": ["shield", Rect2i(4, 110, 66, 94)],
	"bad_crest": ["back", Rect2i(190, 4, 275, 57)],
	"bad_base": ["back", Rect2i(166, 253, 374, 66)],
	"bad_wing": ["lose_turn", Rect2i(6, 72, 68, 86)],
}

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	for id in WHOLE:
		Image.load_from_file(SRC + id + ".png").save_webp(OUT + id + ".webp", false)
	for id in PARTS:
		var img: Image = Image.load_from_file(SRC + PARTS[id][0] + ".png").get_region(PARTS[id][1])
		img.convert(Image.FORMAT_RGBA8)
		img.save_webp(OUT + id + ".webp", false)
	quit()
