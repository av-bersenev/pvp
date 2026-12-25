class_name MatchClock
extends RefCounted
# Сколько партия длится в жизни, в секундах: выбор героев и артефактов, раздумья людей, показ (анимации, паузы, ход ИИ).
# Нужно для проверки на живых игроках. На правила не влияет, в отпечаток партии не входит (GameState.HASH_EXCLUDED).
# Отдельно — сколько думает человек за один свой ход: по этим числам выберем лимит времени на ход.
# Меню паузы и окна из него время не тратят (по сети тратят: соперник ждёт), свёрнутая игра тоже.

var board: Node2D # game_board.gd

const MAX_GAP: float = 2.0 # дольше между кадрами — игра была свёрнута, этот промежуток не считаем

var choosing: float = 0.0
var thinking: float = 0.0
var showing: float = 0.0
var turns: int = 0 # сыгранных ходов людей за этим устройством (пропущенные не в счёт)
var turns_time: float = 0.0 # сколько на них думали всего
var longest: float = 0.0 # самый долгий ход
var partial: bool = false # часть партии прошла без часов (вернулись по сети, старое сохранение): длину не показываем
var _last_ms: int = 0
var _reported: bool = false # итог партии уже напечатан
var _turn_key: String = ""
var _turn_time: float = 0.0

func _init(p_board: Node2D) -> void:
	board = p_board

func reset() -> void:
	choosing = 0.0
	thinking = 0.0
	showing = 0.0
	turns = 0
	turns_time = 0.0
	longest = 0.0
	_turn_time = 0.0
	partial = false
	_reported = false

func total() -> float:
	return choosing + thinking + showing

func tick() -> void:
	var now: int = Time.get_ticks_msec()
	var gap: float = float(now - _last_ms) / 1000.0
	_last_ms = now
	if board.game_over:
		_close_turn()
	if board.game_over and not _reported and total() > 0.0 and not RunMode.headless:
		_reported = true
		print(summary())
	if gap > MAX_GAP or not RunMode.has("timer") or board.game_over or board.is_auto_test or board.replay != null:
		return
	if board.net == null and (board.pause_menu.is_open or board.overlay_layer.get_child_count() > 0):
		return
	if board._in_draft:
		choosing += gap
	elif not board._game_started:
		showing += gap # вступление
	elif board.is_modal_open or not board.is_busy:
		thinking += gap
		_tick_turn(gap)
	else:
		showing += gap

# Раздумья ходящего: его кнопки и его окна. Ответы сопернику, ход ИИ и ход соперника по сети сюда не входят
func _tick_turn(gap: float) -> void:
	var who: int = board.current_turn
	var key: String = "%d:%d" % [board._turn_number(), who]
	if key != _turn_key:
		_close_turn()
		_turn_key = key
	if board.players[who].is_ai or board.online.is_remote(who) or board.timer.skip_pending() or (board.is_modal_open and board._modal_who not in [-1, who]):
		return
	_turn_time += gap

func _close_turn() -> void:
	if _turn_time > 0.0:
		turns += 1
		turns_time += _turn_time
		longest = maxf(longest, _turn_time)
	_turn_time = 0.0

func average_turn() -> float:
	return turns_time / turns if turns > 0 else 0.0

# Полных минут для экрана итогов; 0 — показывать нечего
func minutes() -> int:
	return 0 if partial or total() <= 0.0 else maxi(1, roundi(total() / 60.0))

func to_list() -> Array:
	return [roundi(choosing), roundi(thinking), roundi(showing), turns, roundi(turns_time), roundi(longest)]

func from_list(list: Array, turns_played: int) -> void:
	reset()
	if list.size() >= 3:
		choosing = float(list[0])
		thinking = float(list[1])
		showing = float(list[2])
	if list.size() >= 6: # до 25.12.2026 ходы отдельно не считались
		turns = int(list[3])
		turns_time = float(list[4])
		longest = float(list[5])
	partial = list.size() < 3 and turns_played > 0

func summary() -> String:
	var per_turn: String = ", на свой ход в среднем %d с, самый долгий %d с" % [roundi(average_turn()), roundi(longest)] if turns > 0 else ""
	return "Длина партии: %s (выбор %s, раздумья %s, показ %s), ходов %d%s%s" % [_mmss(total()), _mmss(choosing), _mmss(thinking), _mmss(showing),
		board.turn_count, per_turn, "; начало партии не учтено" if partial else ""]

static func _mmss(seconds: float) -> String:
	var s: int = roundi(seconds)
	return "%d:%02d" % [s / 60, s % 60]
