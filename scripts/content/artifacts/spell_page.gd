extends "res://scripts/content/artifacts/spellbook.gd"
# «Страница заклинаний» (мини-артефакт): один заряд «Книги заклинаний». Новое число обязательно, если не сыграть ещё один переброс.

func _init() -> void:
	bot_value = 4.2
	group = "mini"
	shelf = 2

func bot_negate(_board: Node, _who: int) -> bool:
	return false
