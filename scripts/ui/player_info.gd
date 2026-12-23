class_name PlayerInfo
extends RefCounted
# Сведения об игроке: тот же инвентарь (InventoryPanel), но только просмотр; открыт обоим.

var board: Node2D # game_board.gd

const TOKEN_TAP_RADIUS: float = 40.0

var popup: Control

func _init(p_board: Node2D) -> void:
	board = p_board

# Фишка под точкой мира (-1 — нет). Если обе рядом, приоритет у противника ходящего.
func token_at(world: Vector2) -> int:
	for idx in [1 - board.current_turn, board.current_turn]:
		if board.players[idx].token.sprite.global_position.distance_to(world) <= TOKEN_TAP_RADIUS:
			return idx
	return -1

# Состояние героя одной строкой под именем: место, пропуски, кубик, защиты, ловушки
func short_line(player_idx: int) -> String:
	var p: PlayerState = board.players[player_idx]
	var parts: Array[String] = [I18n.t("inv.cell") % [board.cam.zone_title(p.step), p.step]]
	if p.skip_turns > 0:
		parts.append(I18n.t("inv.skip") % p.skip_turns)
	if p.dice_modifier != 0:
		parts.append(I18n.t("inv.die") % p.dice_modifier)
	for flag in [[p.shield_active, "inv.shield"], [p.guard_active, "inv.guard"], [p.shadow_active, "inv.shadow"], [p.voodoo, "inv.voodoo"]]:
		if flag[0]:
			parts.append(I18n.t(flag[1]))
	if p.fixed_roll > 0:
		parts.append(I18n.t("inv.mantle") % p.fixed_roll)
	var cells: Array = board.traps.filter(func(t): return t["owner"] == player_idx).map(func(t): return int(t["cell"]))
	if not cells.is_empty():
		cells.sort()
		parts.append(I18n.t("inv.traps") % ", ".join(cells.map(func(c): return str(c))))
	return " · ".join(parts)

func show(player_idx: int) -> void:
	if board.players.size() < 2 or board.players[player_idx].hero_id.is_empty() or board._intro_active or board.is_modal_open or board.victory.overlay.visible:
		return
	close()
	board.cell_hints.close()
	var back := UITheme.make_overlay()
	back.color = Color(UITheme.SHADE, 0.61)
	board.hud_layer.add_child(back)
	popup = back
	var panel := InventoryPanel.new()
	back.add_child(panel)
	panel.closed.connect(close)
	panel.open(board.hero_panel.head_of(player_idx), board.hero_panel.items_of(player_idx), true)

func close() -> void:
	if popup != null and is_instance_valid(popup):
		popup.queue_free()
	popup = null
