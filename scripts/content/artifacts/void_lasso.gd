extends ArtifactDef
# «Шлем сомнений»: в ответ на удар чудища направить его на соперника (окно — MonsterRules.window).

func _init() -> void:
	bot_value = 18.0
	bot_reaction = 5
	group = "defense"
	shelf = 3

# Удар чудища monster_id достаётся сопернику idx; число пропусков от чудища не зависит
func redirect(ctx: RulesContext, idx: int, monster_id: String) -> void:
	var opp: PlayerState = ctx.state.players[1 - idx]
	ctx.state.count_stat("monster_hits", 1 - idx)
	punish(ctx, idx, GameData.HELM_SKIP)
	ctx.view.event(I18n.t("log.lasso") % [GameData.monster_name(monster_id), opp.display_name(), GameData.HELM_SKIP])
	print("Шлем сомнений: «%s» перенаправлен на %s (+%d пропуск(а))" % [GameData.MONSTERS[monster_id]["name"], opp.display_name(), GameData.HELM_SKIP])
	await ctx.view.relic(id, idx, {"monster": monster_id})
