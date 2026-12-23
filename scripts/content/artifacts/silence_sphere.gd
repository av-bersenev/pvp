extends ArtifactDef
# «Сфера безмолвия»: в ответ на бросок соперника отменить его ход.

func _init() -> void:
	bot_value = 14.0
	bot_reaction = 1
	group = "control"
	shelf = 3

const BOT_FROM: float = 5.0 # ход соперника не хуже этой оценки стоит отменить

func apply(ctx: RulesContext, idx: int, _picked: Dictionary) -> void:
	ctx.state.turn_cancelled = true
	ctx.impact(1 - idx, "cancel")
	ctx.view.event(I18n.t("log.art_cancel") % [title(), ctx.state.players[1 - idx].display_name()])
	await ctx.view.relic(id, idx)

func bot_answers_roll(worth: float) -> bool:
	return worth >= BOT_FROM # бережём на удачный бросок
