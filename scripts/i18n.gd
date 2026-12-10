class_name I18n
extends RefCounted
# Перевод строк интерфейса (таблица assets/i18n/translations.csv, локали ru и en).
# Все методы статические — вызываются и из обычных скриптов, и из GameData / UITheme / SaveManager.

static func t(key: String, args: Array = []) -> String:
	var s: String = String(TranslationServer.translate(key))
	return s if args.is_empty() else s % args

static func locale() -> String:
	return "ru" if TranslationServer.get_locale().begins_with("ru") else "en"

# Форма слова по числу: ru — one/few/many (1 ход / 2 хода / 5 ходов), en — one/many
static func plural_form(n: int) -> String:
	var a: int = absi(n)
	if locale() != "ru":
		return "one" if a == 1 else "many"
	if a % 10 == 1 and a % 100 != 11:
		return "one"
	if a % 10 in [2, 3, 4] and not (a % 100 in [12, 13, 14]):
		return "few"
	return "many"

static func word(base: String, n: int) -> String:
	return t("%s.%s" % [base, plural_form(n)])

static func turns(n: int) -> String:
	return "%d %s" % [n, word("plural.turn", n)]

static func cells(n: int) -> String:
	return "%d %s" % [n, word("plural.cell", n)]

# Винительный падеж: «на 1 клетку»
static func cells_acc(n: int) -> String:
	return "%d %s" % [n, word("plural.cell_acc", n)]

# Имя игрока из внутреннего base_name («Синий Л» хранится в сохранении и задаёт цвет фишки)
static func player_name(base_name: String) -> String:
	var parts: PackedStringArray = base_name.split(" ")
	var out: String = t("player.blue" if parts[0] == "Синий" else "player.red")
	if parts.size() > 1:
		out += " " + t("player.side_l" if parts[1] == "Л" else "player.side_r")
	return out
