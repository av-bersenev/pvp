class_name HeroRules
extends RefCounted
# Силы героев: общие проверки и порядок применения. Что делает каждая — scripts/content/heroes/<id>.gd.

# Почему сила героя сейчас недоступна ("" — можно применять).
# Общая проверка для окна героя и для автотеста.
static func power_block_reason(state: GameState, player_idx: int) -> String:
	var p: PlayerState = state.players[player_idx]
	if p.hero_uses <= 0:
		return I18n.t("block.spent")
	var hero: HeroDef = Heroes.of(p.hero_id)
	if hero.is_automatic():
		return I18n.t("block.auto")
	# Активные способности — только в свой непропускаемый ход
	if player_idx != state.current_turn:
		return I18n.t("block.own_turn")
	if p.skip_turns > 0 and state.turn_phase == GameState.TurnPhase.PRE_ROLL:
		return I18n.t("block.skipping")
	return hero.block_reason(state, player_idx)

static func activate(ctx: RulesContext, player_idx: int) -> void:
	var p: PlayerState = ctx.state.players[player_idx]
	if not HeroRules.power_block_reason(ctx.state, player_idx).is_empty():
		return
	if ctx.state.turn_phase == GameState.TurnPhase.POST_MOVE:
		ctx.stat("post_move_hero")
	var hero: HeroDef = Heroes.of(p.hero_id)
	if hero.counts_at_start:
		hero.count_use(ctx, player_idx)
		ctx.view.event(I18n.t("log.uses") % [p.display_name(), GameData.hero_ability(p.hero_id)])
	await hero.show_call(ctx, player_idx)
	await hero.activate(ctx, player_idx)
