class_name RulesView
extends RefCounted
# «Пульт» между правилами и экраном (этап 5 рефакторинга): всё, что правилам нужно показать или
# спросить у человека, они делают только через эти методы. Базовая версия ничего не показывает и
# не ждёт: так правила запускаются без сцены (тесты ядра, повтор партии, сервер в будущем).
# Рабочая версия для игры — scripts/presentation/board_view.gd.
#
# Правила этого файла:
# - метод не меняет состояние партии (GameState): ни шагов, ни пропусков, ни счётчиков;
# - методы «async» можно вызывать только через await, как и раньше;
# - в быстром режиме (автотест, повтор, headless) рабочая версия сама пропускает анимации и паузы:
#   правила про быстрый режим ничего не знают.

# --- лента событий и паузы ---
func event(_text: String) -> void: # строка в ленту событий и в статус
	pass

func pause(_seconds: float) -> void: # пауза «прочитать»: учитывает длину последней строки ленты
	pass

func wait(_seconds: float) -> void: # пауза «прочитать» без текста
	pass

func delay(_seconds: float) -> void: # настоящая пауза по таймеру (не зависит от быстрого режима)
	pass

func forget_event() -> void: # последняя строка ленты больше не ждёт паузы
	pass

func draft_pause(_player_idx: int) -> void: # пауза между выборами стартового драфта
	pass

# --- герой на поле ---
func hero_cast(_idx: int) -> void:
	pass

func hero_call(_idx: int) -> void: # async: герой применяет свою силу, камера вплотную
	pass

func duel_call(_idx: int) -> void: # async: вызов Лжеричарда VII на поединок
	pass

func hero_hit(_idx: int, _strong: bool = false) -> void:
	pass

func hero_flash(_idx: int, _color: Color, _size: float, _duration: float) -> void:
	pass

func arrow_hit(_idx: int) -> void: # только без анимации стрелы: она сама показывает удар
	pass

# --- эффекты на карте (в быстром режиме ничего не рисуют) ---
func fx_flash(_idx: int, _step: int, _color: Color, _size: float, _duration: float) -> void:
	pass

func fx_ring(_idx: int, _step: int, _color: Color, _size: float, _duration: float) -> void:
	pass

func cell_shot(_idx: int, _opp_idx: int) -> void: # катапульта на клетке 53 и баллиста на 75
	pass

func cell_skip(_idx: int) -> void: # async: клетка пропуска ударила героя (на 9 слева падает камень)
	pass

func mantle(_value: int) -> void: # async
	pass

# Герой получил эффект: крупная фраза; combo — который по счёту за ход (0 — вторая половина того же события)
func impact(_idx: int, _kind: String, _amount: int, _combo: int) -> void:
	pass

# async: показ артефакта 07–20 целиком, с ударом по герою. idx — кто сыграл (у "joker_hit" — кто наступил на ловушку)
func relic(_id: String, _idx: int, _data: Dictionary = {}) -> void:
	pass

# async: артефакт, который сейчас отменят: его показ идёт до удара и обрывается. choice — что выбрал игрок {value, cells}, by — чем отменят
func artifact_try(_aid: String, _idx: int, _choice: Dictionary, _by: String) -> void:
	pass

func shield(_victim_idx: int, _source_idx: int, _with_arrow: bool) -> void: # async
	pass

func monster_lunge(_idx: int, _monster_id: String) -> void: # async
	pass

func monster_shield(_idx: int, _monster_id: String) -> void: # async: щит отражает выпад чудища
	pass

func shake() -> void:
	pass

# --- камера ---
func zoom_begin(_idx: int, _close: bool = false) -> void: # async; close — крупный план действия, иначе план ходьбы
	pass

func zoom_end() -> void: # async
	pass

func follow(_idx: int, _step: int) -> void:
	pass

func camera_to_dungeon(_idx: int) -> void:
	pass

# --- движение героя ---
func walk(_idx: int, _from_step: int, _to_step: int) -> void: # async
	pass

func jump(_idx: int, _to_step: int) -> void: # async
	pass

func walk_or_effect(_effect_id: String, _idx: int, _from_step: int, _to_step: int) -> void: # async
	pass

func portal_out(_idx: int) -> void: # async
	pass

func portal_in(_idx: int) -> void: # async
	pass

func swap_jumps(_idx: int, _step_a: int, _step_b: int) -> void: # async: оба героя прыгают одновременно
	pass

# --- кубики и итоги ---
func show_turn_roll(_idx: int, _shown_rolls: Array, _chosen_raw: int, _doubled: bool, _result: int) -> void: # async
	pass

func show_duel(_a_idx: int, _roll_a: int, _b_idx: int, _roll_b: int, _title: String) -> void: # async
	pass

func victory(_idx: int) -> void: # async: салют, кубок, экран победы, удаление сохранения
	pass

# --- ловушки на карте ---
func trap_marker(_cell: int, _owner: int, _kind: String) -> Object: # значок ловушки; null без экрана
	return null

func trap_removed(_marker: Object) -> void: # сработавшая ловушка исчезает с анимацией
	pass

func trap_discarded(_marker: Object) -> void: # ловушка убрана сразу
	pass

# --- вопросы игроку ---
# Без экрана ответы подставляет тест; null — «никто не ответил»
func ask(_about: Dictionary, _title: String, _desc: String, _options: Array, _who: int, _art: Texture2D = null) -> Variant: # async
	return null

func ask_board(_about: Dictionary, _title: String, _desc: String, _options: Array, _marks: Array, _who: int) -> Variant: # async
	return null

func pick_trap_cell(_idx: int, _title: String, _desc: String, _from_cell: int, _picked: Array[int], _banned: Array = []) -> Variant: # async
	return null

func artifact_pick_begin(_idx: int, _starter: bool) -> String: # оформление окна выбора; возвращает текст-подсказку
	return ""

func artifact_pick_end() -> void:
	pass

func artifact_option(_aid: String) -> Dictionary: # строка выбора артефакта: подпись, значение, карточка
	return {}

func move_marks(_idx: int, _moves: Array, _kind: String) -> Array: # подсветка клеток для выбора на карте
	return []

func monster_art(_monster_id: String) -> Texture2D:
	return null

func dice_face_icon(_n: int) -> Texture2D:
	return null
