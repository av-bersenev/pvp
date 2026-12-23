extends GameRng
# Поток случайности с подставными бросками: сначала кубик показывает rolls по порядку, потом — настоящий поток.

var rolls: Array = []

func roll_die() -> int:
	return rolls.pop_front() if not rolls.is_empty() else super()
