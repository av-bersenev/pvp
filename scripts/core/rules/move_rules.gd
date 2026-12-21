class_name MoveRules
extends RefCounted
# Правила расстояний и перемещения, которым хватает данных партии: куда на самом деле придёт герой,
# что лежит на клетке, есть ли на ней ловушка. Само движение с анимациями (_move_player_to) пока в game_board.gd.

# Расстояние между героями на общем треке (клетки 32–90). -1, если кто-то из них ещё на личной ветке:
# левая и правая ветки — разные дорожки, герои на них не пересекаются.
static func shared_distance(state: GameState, player_idx: int) -> int:
	var a: PlayerState = state.players[player_idx]
	var b: PlayerState = state.players[1 - player_idx]
	if a.step < GameData.SHARED_START or b.step < GameData.SHARED_START:
		return -1
	return absi(a.step - b.step)

# Куда на самом деле придёт герой: границы маршрута, портал и «Сторожевой пёс».
# Возвращает {step, via_portal, blocked}. Общий расчёт для движения и подсветки клеток.
static func resolve_destination(state: GameState, player_idx: int, new_step: int, is_teleport: bool = false) -> Dictionary:
	var p: PlayerState = state.players[player_idx]
	var opp: PlayerState = state.players[1 - player_idx]
	var old_step: int = p.step
	var max_index: int = GameData.FINISH_STEP
	new_step = clampi(new_step, 0, max_index)

	# Портал 33 → 34 срабатывает при проходе мимо 33 или остановке на ней (только вперёд).
	# Телепорт «проходом» не считается — только если он приземляется ровно на 33.
	# Шаг на клетку 33 — это шаг, перенос на 34 бесплатный, поэтому итоговая клетка сдвигается на +1.
	var via_portal: bool = false
	if new_step > old_step and old_step < GameData.PORTAL_FROM and new_step >= GameData.PORTAL_FROM \
			and (not is_teleport or new_step == GameData.PORTAL_FROM):
		via_portal = true
		new_step = mini(new_step + 1, max_index)

	# «Сторожевой пёс» Чарли: вперёд (в т.ч. телепортом) нельзя пройти через его клетку
	# или встать на неё — остановка за 1 клетку до Чарли. Откат назад не блокируется.
	# Работает только когда Чарли стоит на общем треке (32+): личные ветки героев не пересекаются.
	var blocked: bool = false
	if opp.guard_active and opp.step >= GameData.SHARED_START and new_step > old_step \
			and old_step < opp.step and new_step >= opp.step:
		var stop_step: int = opp.step - 1
		# Перенос порталом на клетку Чарли разрешён: герой встаёт на 34 и дальше не идёт
		if via_portal and opp.step == GameData.PORTAL_TO:
			stop_step = GameData.PORTAL_TO
		new_step = stop_step
		blocked = true

	# Если Чарли не пустил даже на 33 (стоит на 33 или раньше), портал не пройден
	if via_portal and new_step < GameData.PORTAL_TO:
		via_portal = false
	return {"step": new_step, "via_portal": via_portal, "blocked": blocked}

# Эффект клетки, на которой стоит игрок (пусто — клетка обычная). Ветки 0–31 у героев свои.
static func cell_effect(p: PlayerState) -> Dictionary:
	if p.step <= 31:
		var branch := GameData.LEFT_CELLS if p.side == "left" else GameData.RIGHT_CELLS
		return branch.get(p.step, {})
	return GameData.SHARED_CELLS.get(p.step, {})

static func has_trap_at(state: GameState, cell_idx: int) -> bool:
	for trap in state.traps:
		if trap["cell"] == cell_idx:
			return true
	return false
