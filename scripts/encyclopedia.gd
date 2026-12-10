class_name Encyclopedia
extends ColorRect
# Энциклопедия «Герои и артефакты»: три вкладки с пергаментными карточками.
# Переиспользуемый оверлей: открывается из главного меню и из меню паузы партии.

signal closed

const HERO_CONDITIONS: Dictionary = {
	"charlie": "Применяется в свой ход. Работает, когда Чарли на общем треке (32+). Откат назад не блокируется.",
	"jane": "Применяется в свой ход. Оба героя на общем треке, дистанция не больше 2.",
	"fatih": "Вручную не применяется: срабатывает при броске соперника. Переброс можно отменить Щитом героя.",
	"chuck": "Применяется в свой ход. Оба героя на общем треке, дистанция 1–2.",
	"skairon": "Применяется в свой ход. Нужны две разные свободные клетки общего трека (не больше одной ловушки на клетку).",
	"false_richard": "Применяется в свой ход. Поединок на кубиках: при ничьей — переброс. Способность может отразить Щит героя.",
}

# Группы артефактов (порядок вывода)
const ARTIFACT_GROUPS: Array = [
	["Перемещение", ["sword_of_honor", "diamond_arrow", "poison_arrow", "portal_scroll", "lords_mark"]],
	["Кубик", ["pathfinder_boots", "sorcery_curse", "spellbook", "fortune_mantle", "double_dragon"]],
	["Контроль и ловушки", ["dream_scepter", "crown_of_power", "silence_sphere", "joker_trap"]],
	["Чудища и защита", ["hero_shield", "chief_talisman", "void_lasso", "black_king_rod"]],
]

var _tab: int = 0
var _tab_buttons: Array[Button] = []
var _content: VBoxContainer
var _scroll: ScrollContainer

func _init() -> void:
	color = UITheme.SHADE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	var vb: VBoxContainer = UITheme.make_window(self, Vector2(1020, 1740), true)
	vb.add_child(UITheme.make_title("Герои и артефакты"))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	vb.add_child(tabs)
	var titles: Array = ["Герои (%d)" % GameData.HEROES.size(), "Артефакты (%d)" % GameData.ARTIFACTS.size(), "Чудища и поле"]
	for i in titles.size():
		var b := UITheme.make_button(titles[i], "view", 26)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_select_tab.bind(i))
		tabs.add_child(b)
		_tab_buttons.append(b)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 16)
	_scroll.add_child(_content)
	var close := UITheme.make_button("Закрыть", "gold", 32)
	close.pressed.connect(func(): closed.emit())
	vb.add_child(close)
	_select_tab(0)

func _select_tab(i: int) -> void:
	_tab = i
	for k in _tab_buttons.size():
		_tab_buttons[k].button_pressed = (k == i)
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_scroll.scroll_vertical = 0
	match i:
		0:
			_content.add_child(_grid(_hero_cards()))
		1:
			_build_artifacts()
		2:
			_build_field()

func _grid(cards: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 16)
	for c in cards:
		g.add_child(UITheme.make_card(c, false, false))
	return g

func _header(text: String) -> Label:
	var l := UITheme.make_label(text, 30, UITheme.GOLD_LIGHT, false)
	return l

func _hero_cards() -> Array:
	var cards: Array = []
	for hid in GameData.HEROES.keys():
		var h: Dictionary = GameData.HEROES[hid]
		cards.append({
			"title": h["name"],
			"icon": ArtAssets.hero_portrait(hid),
			"icon_round": true,
			"icon_size": 144.0,
			"subtitle": "«%s» · заряды: %d" % [h["ability"], h["uses"]],
			"desc": "%s\n\n%s" % [h["desc"], HERO_CONDITIONS.get(hid, "")],
		})
	return cards

func _build_artifacts() -> void:
	for g in ARTIFACT_GROUPS:
		_content.add_child(_header(g[0]))
		var cards: Array = []
		for aid in g[1]:
			var a: Dictionary = GameData.ARTIFACTS[aid]
			var title: String = a["name"]
			if a.has("charges"):
				title += " (заряды: %d)" % a["charges"]
			cards.append({"title": title, "tags": UITheme.artifact_tags(a["use"], a.get("dungeon_only", false)), "desc": a["desc"], "icon": ArtAssets.artifact_icon(aid)})
		_content.add_child(_grid(cards))

func _build_field() -> void:
	_content.add_child(_header("Чудища"))
	var cards: Array = []
	for mid in GameData.MONSTERS.keys():
		var m: Dictionary = GameData.MONSTERS[mid]
		cards.append({
			"title": m["name"],
			"icon": ArtAssets.monster_icon(mid),
			"icon_size": 144.0,
			"icon_bg": UITheme.PARCHMENT_DARK,
			"subtitle": "Клетки %d–%d" % [m["min"], m["max"]],
			"desc": "Нападает при каждой остановке в логове: пропуск ходов — %d. Отразить можно Щитом героя, а Аркан пустоты отправляет атаку на соперника." % m["skip"],
		})
	_content.add_child(_grid(cards))
	_content.add_child(_header("Особые клетки"))
	_content.add_child(_grid([
		{"title": "Портал %d → %d" % [GameData.PORTAL_FROM, GameData.PORTAL_TO],
			"subtitle": "Из Горы в Подземелье",
			"desc": "Срабатывает при проходе или остановке на клетке %d при движении вперёд: перенос на %d и выбор 1 артефакта, затем герой дошагивает оставшиеся шаги." % [GameData.PORTAL_FROM, GameData.PORTAL_TO]},
		{"title": "Развилка %d" % GameData.SHARED_START,
			"subtitle": "Начало общего трека",
			"desc": "Остановка на клетке %d телепортирует героя на клетку %d его личной ветки." % [GameData.SHARED_START, GameData.SHARED_CELLS[GameData.SHARED_START]["teleport"]]},
		{"title": "Поединок «Между собойчик»",
			"subtitle": "Клетки 12, 16, 30 личных веток и 42 общего трека",
			"desc": "Оба бросают кубики. Победитель идёт вперёд на свой результат, проигравший — назад на свой. Ничья — переброс."},
		{"title": "Отбрасывание",
			"subtitle": "Противник отходит на 4 клетки назад",
			"desc": "Личные ветки: клетка 13 (левая) и 16 (правая). Общий трек: клетки 53 и 75."},
		{"title": "Пропуск хода",
			"subtitle": "1 ход",
			"desc": "Личные ветки: клетки 4, 9 (левая) и 4, 7 (правая). Общий трек: клетки 39 и 40."},
		{"title": "Телепорты и артефакты",
			"subtitle": "Клетки с наградой",
			"desc": "Телепорты: 5 → 10, 18 → 10, 22 → 19 в ветках, 60 → 56 на общем треке. Выбор артефакта: клетки 23, 24, 25, 30 веток и 62, 63, 80 общего трека."},
	]))
