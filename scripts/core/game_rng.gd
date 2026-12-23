class_name GameRng
extends RefCounted
# Поток случайных чисел партии: с тем же номером (seed) выдаёт те же значения.
# В партии таких потоков два (game_board.gd):
#   rng_rules   — то, что решают правила: кубик, цвета и стороны, случайный драфт;
#   rng_choices — решения вместо игрока: бот, автотест, выбор по тайм-ауту.
# Потоки раздельные, чтобы правка бота не меняла броски. Косметика берёт обычный randf().

var _rng := RandomNumberGenerator.new()

func reseed(value: int) -> void:
	_rng.seed = value

# Положение в потоке для сохранения партии. Строкой: в JSON большие числа теряют точность
func state_text() -> String:
	return str(_rng.state)

func restore(text: String) -> void:
	_rng.state = text.to_int()

# Кубик правил: 1–6
func roll_die() -> int:
	return range_i(1, 6)

func range_i(from: int, to: int) -> int:
	return _rng.randi_range(from, to)

# true с вероятностью p (0..1)
func chance(p: float) -> bool:
	return _rng.randf() < p

# Случайный элемент списка; null, если список пуст
func pick(list: Array) -> Variant:
	if list.is_empty():
		return null
	return list[_rng.randi_range(0, list.size() - 1)]

func shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp
