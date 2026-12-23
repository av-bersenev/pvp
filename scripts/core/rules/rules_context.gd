class_name RulesContext
extends RefCounted
# Всё, что правилам нужно, кроме самого состояния партии: «пульт» к экрану, поток случайности правил и
# счётчики событий для автотеста. Правила — функции в
# scripts/core/rules/*_rules.gd — получают либо только GameState (если им хватает данных партии),
# либо этот контекст (он держит и состояние).
# Объекты здесь те же, что у game_board.gd, поэтому тесты и автопрогон видят одни и те же данные.

var state: GameState
var view: RulesView
var rng: GameRng # rng_rules: то, что решают правила (кубик, цвета и стороны)
var play_stats: Dictionary # счётчики событий партии для tests/autorun.gd: ключ -> сколько раз

func _init(p_state: GameState, p_view: RulesView, p_rng: GameRng, p_play_stats: Dictionary) -> void:
	state = p_state
	view = p_view
	rng = p_rng
	play_stats = p_play_stats

# Один бросок кубика 1–6
func base_roll() -> int:
	return rng.roll_die()

func stat(key: String) -> void:
	play_stats[key] = int(play_stats.get(key, 0)) + 1

# Герой player_idx получил эффект (виды — Fate.KINDS): накопитель партии, комбо хода и крупная фраза.
# Звать сразу после изменения состояния и до показа (view.relic, view.shield): фраза сама дождётся удара
func impact(player_idx: int, kind: String, amount: int = 0) -> void:
	var combo: int = Fate.add(state.fate, kind, player_idx, state.current_turn, state.linked)
	state.linked = false
	view.impact(player_idx, kind, amount, combo)

# Безопасная проверка отмены: значения опций бывают int/bool/String,
# а сравнение int == String в Godot 4 — ошибка выполнения.
static func is_cancel(val: Variant) -> bool:
	return val == null or (val is String and val == "__cancel__")
