class_name HeroRules
extends RefCounted
# Правила сил героев, которым хватает данных партии. Применение силы (_activate_hero_power) пока в game_board.gd.

# Почему сила героя сейчас недоступна ("" — можно применять).
# Общая проверка для окна героя и для автотеста.
static func power_block_reason(state: GameState, player_idx: int) -> String:
	var p: PlayerState = state.players[player_idx]
	if p.hero_uses <= 0:
		return I18n.t("block.spent")
	if p.hero_id == "fatih":
		return I18n.t("block.auto")
	# Активные способности — только в свой непропускаемый ход
	if player_idx != state.current_turn:
		return I18n.t("block.own_turn")
	if p.skip_turns > 0 and state.turn_phase == GameState.TurnPhase.PRE_ROLL:
		return I18n.t("block.skipping")
	# Дистанции считаются только на общем треке: ветки 0–31 у героев разные
	var dist := MoveRules.shared_distance(state, player_idx)
	match p.hero_id:
		"jane":
			if dist < 0:
				return I18n.t("block.branches")
			if dist > 2:
				return I18n.t("block.dist2") % dist
		"chuck":
			if dist < 0:
				return I18n.t("block.branches")
			if dist < 1 or dist > 2:
				return I18n.t("block.dist12") % dist
	return ""
