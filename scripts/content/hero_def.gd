class_name HeroDef
extends RefCounted
# Один герой целиком: когда его сила недоступна, что она делает, как ею пользуется бот. Каждый герой — файл
# scripts/content/heroes/<id>.gd с этой основой; берут его через Heroes.of(id). Имя и число зарядов — строка в GameData.HEROES,
# тексты — hero.<id>.* и enc.hero.<id> в переводах, анимация — листы hero_<id>_*. Объект один на всю игру, состояния не хранит.

var id: String = "" # ставит Heroes.of
var bot_value: float = 0.0 # сила героя на драфте: больше — берут раньше (по замерам баланса)
var bot_likes: Dictionary = {} # артефакты, которые этому герою полезнее обычного: id → прибавка
var action: String = "inv.apply" # надпись на кнопке инвентаря
var counts_at_start: bool = true # false — сила засчитается сама, после выбора клеток (его можно отменить)

# Своя причина, почему силу сейчас нельзя применить ("" — можно). Заряды, чей ход и пропуск проверяет HeroRules
func block_reason(_state: GameState, _idx: int) -> String:
	return ""

# Сила срабатывает сама, в меню её не применяют
func is_automatic() -> bool:
	return false

# Герой показывает, что применяет силу: камера подъезжает к нему вплотную
func show_call(ctx: RulesContext, idx: int) -> void:
	await ctx.view.hero_call(idx)

# Применить силу (заряд тратит сама)
func activate(_ctx: RulesContext, _idx: int) -> void:
	pass

# Соперник бросил кубик и получил result. true — бросок надо повторить
func on_foe_roll(_ctx: RulesContext, _idx: int, _result: int) -> bool:
	return false

# Засчитать применение силы: счётчики партии и журнал баланса
func count_use(ctx: RulesContext, idx: int) -> void:
	ctx.stat("hero:" + id)
	ctx.state.count_stat("hero_powers", idx)
	ctx.state.log_event("hero", idx, id)

# Бот: применять ли силу сейчас, если она доступна
func bot_should_use(_board: Node, _idx: int) -> bool:
	return true

# Бот: заставить ли соперника перебросить result
func bot_reroll(_board: Node, _result: int) -> bool:
	return false
