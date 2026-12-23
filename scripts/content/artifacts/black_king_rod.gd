extends ArtifactDef
# «Жезл чёрного короля»: в ответ на любой артефакт соперника отменить его (окно и отмена — ReactionRules.artifact_negated).

func _init() -> void:
	bot_value = 15.0
	bot_reaction = 2
	group = "defense"
	shelf = 4
