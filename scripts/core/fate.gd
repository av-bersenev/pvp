class_name Fate
extends RefCounted
# «Накопитель» партии: сколько хорошего и плохого получил каждый герой, и комбо — сколько эффектов подряд за один ход.
# Только для показа: правила отсюда ничего не читают, поэтому в отпечаток партии (GameState.HASH_EXCLUDED) это не входит.
# Правила сообщают об эффекте через RulesContext.impact(). Обычный шаг по броску кубика эффектом не считается.

# Вид эффекта → хорошо (1), плохо (-1) или ни то ни другое (0) для того, кто его получил
const KINDS: Dictionary = {
	"forward": 1, "back": -1, # сдвинут не броском: стрелки, поединок, артефакты, силы героев
	"skip": -1, "cancel": -1, "ban": -1, # пропуск ходов, отменённый ход, запрет артефактов
	"die_up": 1, "die_down": -1, "double": 1, "reroll": 0,
	"artifact": 1, "block": 1, "negate": 1, # получил артефакт; отразил Щитом; отменил Жезлом
}

static func empty() -> Dictionary:
	return {"good": [0, 0], "bad": [0, 0], "best": [0, 0], "combo": 0}

# Записать эффект и вернуть комбо хода. linked — вторая половина того же события (проигравший в поединке,
# второй герой при обмене): в накопитель идёт, комбо не растит, возвращается 0.
static func add(fate: Dictionary, kind: String, player_idx: int, turn_owner: int, linked: bool) -> int:
	var sign_of: int = KINDS[kind]
	if sign_of != 0:
		fate["good" if sign_of > 0 else "bad"][player_idx] += 1
	if linked:
		return 0
	fate["combo"] += 1
	fate["best"][turn_owner] = maxi(fate["best"][turn_owner], fate["combo"])
	return fate["combo"]

# Из сохранения; в старых файлах накопителя нет — начинаем с нуля
static func from_saved(saved: Dictionary) -> Dictionary:
	var fate: Dictionary = empty()
	for key in ["good", "bad", "best"]:
		var arr: Array = saved.get(key, [0, 0])
		for i in mini(2, arr.size()):
			fate[key][i] = int(arr[i])
	fate["combo"] = int(saved.get("combo", 0))
	return fate
