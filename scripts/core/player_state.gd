class_name PlayerState
extends RefCounted
# Состояние одного игрока партии: всё, что решают правила и что попадает в сохранение и в отпечаток
# (state_hash). Поля показа (sprite, actor, route, offset) пока лежат здесь же: их вынесет этап 6
# рефакторинга, иначе пришлось бы править сотни мест. Правила их не читают, кроме route и step для
# расстояний и клеток.

var base_name: String
var side: String

# --- показ (переедет) ---
var sprite: Sprite2D # невидимый якорь позиции и раскладки; рисует героя actor
var actor: HeroActor
var route: Array[Vector2]
var offset: Vector2

# --- правила ---
var hero_id: String = ""
var hero_uses: int = 0
var artifacts: Array[String] = []
var dice_modifier: int = 0
var step: int = 0
var skip_turns: int = 0
var king_attacked: bool = false # Король Бездны уже напал в этом пребывании в логове (сбрасывается выходом из логова)
var guard_active: bool = false
var shadow_active: bool = false
var shield_active: bool = false # «Щит героя» включён заранее и отразит ближайшую атаку
var fixed_roll: int = 0 # число «Мантии фортуны» вместо ближайшего броска хода
var double_next_roll: bool = false # «Двойной дракон»: ближайший основной бросок удваивается
var advantage_next_roll: bool = false # «Книга заклинаний»: ближайший основной бросок — лучший из двух кубиков
var voodoo: bool = false # «Кукла Вуду»: в свой ближайший настоящий ход игрок не может играть артефакты
var artifact_charges: Dictionary = {} # заряды артефактов с ограничением (Книга заклинаний)
var is_ai: bool = false # игрок управляется ИИ (режим «Против ИИ»)

func _init(p_name: String, p_side: String, p_sprite: Sprite2D, p_route: Array[Vector2], p_offset: Vector2) -> void:
	base_name = p_name
	side = p_side
	sprite = p_sprite
	route = p_route
	offset = p_offset

func display_name() -> String:
	if hero_id.is_empty():
		return I18n.player_name(base_name)
	return "%s (%s)" % [GameData.hero_short(hero_id), I18n.player_name(base_name)]

# Запись в сохранение и в отпечаток. Ключи и их порядок менять нельзя: от них зависит формат файла
# сохранения (SaveManager.SAVE_VERSION) и совпадение отпечатков у двух копий игры.
func to_dict() -> Dictionary:
	return {
		"hero_id": hero_id,
		"base_name": base_name,
		"side": side,
		"color": "blue" if base_name.begins_with("Синий") else "red",
		"step": step,
		"skips": skip_turns,
		"king_attacked": king_attacked,
		"dice_mod": dice_modifier,
		"hero_charges": hero_uses,
		"artifacts": artifacts.duplicate(),
		"artifact_charges": artifact_charges.duplicate(),
		"guard_active": guard_active,
		"shadow_active": shadow_active,
		"shield_active": shield_active,
		"fixed_roll": fixed_roll,
		"double_next_roll": double_next_roll,
		"advantage_next_roll": advantage_next_roll,
		"voodoo": voodoo,
		"is_ai": is_ai,
	}

# Чтение из сохранения (словарь уже проверен SaveManager.validate; числа из JSON — float).
# Поля, которых нет в старых сохранениях, берут значения по умолчанию.
func apply_dict(pd: Dictionary) -> void:
	hero_id = str(pd["hero_id"])
	hero_uses = int(pd.get("hero_charges", 0))
	artifacts.clear()
	for aid in pd["artifacts"]:
		artifacts.append(str(aid))
	artifact_charges.clear()
	for aid in pd.get("artifact_charges", {}).keys():
		artifact_charges[str(aid)] = int(pd["artifact_charges"][aid])
	dice_modifier = int(pd.get("dice_mod", 0))
	step = int(pd["step"])
	skip_turns = int(pd.get("skips", 0))
	king_attacked = bool(pd.get("king_attacked", false))
	guard_active = bool(pd.get("guard_active", false))
	shadow_active = bool(pd.get("shadow_active", false))
	shield_active = bool(pd.get("shield_active", false))
	fixed_roll = int(pd.get("fixed_roll", 0))
	double_next_roll = bool(pd.get("double_next_roll", false))
	advantage_next_roll = bool(pd.get("advantage_next_roll", false))
	voodoo = bool(pd.get("voodoo", false))
	is_ai = bool(pd.get("is_ai", false))
