class_name PlayerState
extends RefCounted
# Состояние одного игрока партии: всё, что решают правила и что попадает в сохранение и в отпечаток
# (state_hash).

var base_name: String
var side: String

var token: RefCounted = null # фишка на карте (PlayerToken): только показ, правила её не читают

# --- правила ---
var hero_id: String = ""
var hero_uses: int = 0
var artifacts: Array[String] = []
var dice_modifier: int = 0
var step: int = 0
var skip_turns: int = 0
var lair_skips: int = 0 # сколько из них — от чудища, в чьём логове герой стоит: поединок, который его выведет, их снимет
var kit_given: bool = false # «Огненный шар» и «Подкова» уже выданы (в сохранениях до 25.12.2026 их нет)
var portal_passed: bool = false # уже проходил через портал: артефакт за него даётся один раз
var king_attacked: bool = false # Король Бездны уже напал в этом пребывании в логове (сбрасывается выходом из логова)
var guard_active: bool = false
var shadow_active: bool = false
var shield_active: bool = false # «Щит героя» включён заранее и отразит ближайшую атаку
var fixed_roll: int = 0 # число «Мантии фортуны» вместо ближайшего броска хода
var double_next_roll: bool = false # только из старых сохранений: TurnRules вернёт карту в руку
var advantage_next_roll: bool = false # только из старых сохранений: TurnRules вернёт заряд
var voodoo: bool = false # «Кукла Вуду»: в свой ближайший настоящий ход игрок не может играть артефакты
var artifact_charges: Dictionary = {} # заряды артефактов с ограничением (Книга заклинаний)
var is_ai: bool = false # игрок управляется ИИ (режим «Против ИИ»)

func _init(p_name: String, p_side: String, p_token: RefCounted = null) -> void:
	base_name = p_name
	side = p_side
	token = p_token

func display_name() -> String:
	if hero_id.is_empty():
		return I18n.player_name(base_name)
	return "%s (%s)" % [GameData.hero_short(hero_id), I18n.player_name(base_name)]

# Запись в сохранение и в отпечаток. Ключи и их порядок менять нельзя: от них зависит формат файла
# сохранения (SaveManager.SAVE_VERSION) и совпадение отпечатков у двух копий игры.
func to_dict() -> Dictionary:
	var d: Dictionary = {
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
	# ключи только когда нужны: отпечатки старых сохранений не меняются
	if lair_skips > 0:
		d["lair_skips"] = lair_skips
	if portal_passed != (step >= GameData.PORTAL_TO): # обычно это видно по клетке
		d["portal_passed"] = portal_passed
	if kit_given:
		d["kit"] = true
	return d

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
	lair_skips = int(pd.get("lair_skips", 0))
	kit_given = bool(pd.get("kit", false))
	portal_passed = bool(pd.get("portal_passed", step >= GameData.PORTAL_TO))
	king_attacked = bool(pd.get("king_attacked", false))
	guard_active = bool(pd.get("guard_active", false))
	shadow_active = bool(pd.get("shadow_active", false))
	shield_active = bool(pd.get("shield_active", false))
	fixed_roll = int(pd.get("fixed_roll", 0))
	double_next_roll = bool(pd.get("double_next_roll", false))
	advantage_next_roll = bool(pd.get("advantage_next_roll", false))
	voodoo = bool(pd.get("voodoo", false))
	is_ai = bool(pd.get("is_ai", false))
