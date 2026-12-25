class_name GameState
extends RefCounted
# «Паспорт» партии: данные, которые решают правила и которые входят в сохранение и в отпечаток.
# Экран, камера, окна, таймеры, номер партии, случайные потоки, журнал решений и связь с сервером сюда
# не входят: у них свои места (game_board.gd, game_rng.gd, decision_log.gd, net_session.gd).
# Режим партии и сложность бота пока лежат в game_board.gd (game_mode, ai_difficulty): это настройки сеанса.
#
# game_board.gd держит один такой объект (`state`) и пересылает в него прежние имена (players, traps,
# current_turn…), поэтому тесты и бот ничего не заметили. Пересылки уйдут на этапе 5, когда правила
# начнут читать `state` напрямую.

enum TurnPhase { PRE_ROLL, POST_MOVE } # до броска / после движения (до «ЗАВЕРШИТЬ ХОД»)

# Данные, зависящие от устройства или от способа игры: в отпечаток партии (его сверяют две копии игры
# по сети) они не входят
const HASH_EXCLUDED: Array[String] = ["rng_choices", "recent_events", "decisions", "ai_difficulty", "fate", "play_time"]

var players: Array[PlayerState] = []
var available_artifacts: Array[String] = [] # каждый артефакт существует в одном экземпляре на партию
var traps: Array = [] # [{cell: int, owner: int, kind: String, node: Node2D}]; node — только для показа
var current_turn: int = 0
var turn_phase: int = TurnPhase.PRE_ROLL
var turn_count: int = 0 # ходов в партии (включая пропущенные)
var monster_pending: bool = false # ходящий встал в логово: чудище нападёт в конце хода, если он не уйдёт
var cell_pending: bool = false # эффект клетки ходящего (пропуск, стрелка, отбрасывание, поединок) сработает в конце хода
var match_stats: Dictionary = MatchStats.empty() # счётчики для экрана итогов
var fate: Dictionary = Fate.empty() # хорошее и плохое по героям и комбо хода: только для показа
var event_log: Array = [] # журнал для статистики баланса: {kind: got|used|hero, player, id}

# Временное: в сохранение и в отпечаток не входит (партия сохраняется и сверяется между ходами)
var game_over: bool = false
var move_effect: String = "" # артефакт, чей эффект заменяет обычный шаг в ближайшем перемещении
var turn_cancelled: bool = false # соперник ответил на бросок и отменил текущий ход
var turn_lost: bool = false # отменённый ход заканчивается: сам ходящий так и не походил
var turn_ending: bool = false # идёт конец хода: эффекты по цепочке уже не откладываются
var roll_artifact: String = "" # артефакт, только что сыгранный на выпавшее число и не отменённый соперником
var duel_move: bool = false # ближайшее перемещение — итог поединка: выведет из логова — вернутся пропуски от чудища
var roll_walk: bool = false # ближайшее перемещение — обычный шаг по броску, а не эффект
var linked: bool = false # следующий эффект — вторая половина того же события: комбо не растёт
var skipped_turn: bool = false # идущий ход пропущен: Кукла Вуду на нём не тратится
var skip_lifted: bool = false # пропуск этого хода отменён («Сломанный щит»): герой ходит, даже если впереди есть ещё пропуски

# Пропадёт ли ход, который игрок сейчас начинает
func skips_now(player_idx: int) -> bool:
	return players[player_idx].skip_turns > 0 and turn_phase == TurnPhase.PRE_ROLL and not skip_lifted

func log_event(kind: String, player_idx: int, id: String) -> void:
	event_log.append({"kind": kind, "player": player_idx, "id": id})

func count_stat(key: String, player_idx: int) -> void:
	MatchStats.count(match_stats, key, player_idx)

# Запись в сохранение: только данные состояния. Номер партии, случайные потоки, журнал решений и
# ленту событий добавляет game_board.gd. Ключи менять нельзя: от них зависит формат файла.
func to_dict() -> Dictionary:
	var plist: Array = []
	for p in players:
		plist.append(p.to_dict())
	var tlist: Array = []
	for t in traps:
		tlist.append({"step": t["cell"], "type": t["kind"], "owner_idx": t["owner"]})
	var d: Dictionary = {
		"match_stats": match_stats.duplicate(true),
		"turn_count": turn_count,
		"current_player_idx": current_turn,
		"players": plist,
		"available_artifacts": available_artifacts.duplicate(),
		"traps": tlist,
		"event_log": event_log.duplicate(true),
		"turn_phase": turn_phase,
		"monster_pending": monster_pending,
	}
	if cell_pending: # ключ только когда нужен: отпечатки старых сохранений не меняются
		d["cell_pending"] = true
	if fate != Fate.empty():
		d["fate"] = fate.duplicate(true)
	return d

# Читает из сохранения всё, кроме игроков и ловушек: им нужны фишки и значки на карте, их создаёт
# game_board.gd. Числа из JSON — float, приводим к int; чего нет в старом файле — значения по умолчанию.
func apply_dict(d: Dictionary) -> void:
	available_artifacts.clear()
	for aid in d["available_artifacts"]:
		available_artifacts.append(str(aid))
	match_stats = MatchStats.from_saved(d.get("match_stats", {}))
	fate = Fate.from_saved(d.get("fate", {}))
	turn_count = int(d["turn_count"])
	current_turn = int(d["current_player_idx"])
	event_log.clear()
	for e in d.get("event_log", []):
		event_log.append({"kind": str(e.get("kind", "")), "player": int(e.get("player", 0)), "id": str(e.get("id", ""))})
	turn_phase = TurnPhase.POST_MOVE if int(d.get("turn_phase", 0)) == TurnPhase.POST_MOVE else TurnPhase.PRE_ROLL
	monster_pending = bool(d.get("monster_pending", false))
	cell_pending = bool(d.get("cell_pending", false))

# Отпечаток партии: из полной записи состояния убирается то, что у двух копий игры может различаться
static func hash_of(full_state: Dictionary) -> String:
	var state: Dictionary = full_state.duplicate()
	for key in HASH_EXCLUDED:
		state.erase(key)
	return JSON.stringify(state).md5_text()
