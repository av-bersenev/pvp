class_name Encyclopedia
extends ColorRect
# Энциклопедия «Герои и артефакты»: три вкладки с пергаментными карточками.
# Переиспользуемый оверлей: открывается из главного меню и из меню паузы партии.

signal closed

const HERO_CONDITIONS: Dictionary = {
	"charlie": "enc.hero.charlie",
	"jane": "enc.hero.jane",
	"fatih": "enc.hero.fatih",
	"chuck": "enc.hero.chuck",
	"skairon": "enc.hero.skairon",
	"false_richard": "enc.hero.false_richard",
}

# Группы артефактов (порядок вывода)
const ARTIFACT_GROUPS: Array = [
	["enc.group.move", ["sword_of_honor", "diamond_arrow", "poison_arrow", "portal_scroll", "lords_mark", "clan_harpoon"]],
	["enc.group.dice", ["pathfinder_boots", "sorcery_curse", "spellbook", "fortune_mantle", "double_dragon"]],
	["enc.group.control", ["dream_scepter", "crown_of_power", "silence_sphere", "joker_trap", "voodoo_doll"]],
	["enc.group.defense", ["hero_shield", "chief_talisman", "void_lasso", "black_king_rod"]],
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
	vb.add_child(UITheme.make_title(I18n.t("menu.encyclopedia")))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	vb.add_child(tabs)
	var titles: Array = [I18n.t("enc.tab_heroes") % GameData.HEROES.size(), I18n.t("enc.tab_artifacts") % GameData.ARTIFACTS.size(), I18n.t("enc.tab_field")]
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
	var close := UITheme.make_button(I18n.t("ui.close"), "gold", 32)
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
	g.columns = 1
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
			"title": GameData.hero_name(hid),
			"icon": ArtAssets.hero_portrait(hid),
			"icon_round": true,
			"icon_size": 144.0,
			"subtitle": I18n.t("enc.hero_subtitle") % [GameData.hero_ability(hid), h["uses"]],
			"desc": "%s\n\n%s" % [GameData.hero_desc(hid), I18n.t(HERO_CONDITIONS[hid]) if HERO_CONDITIONS.has(hid) else ""],
		})
	return cards

func _build_artifacts() -> void:
	for g in ARTIFACT_GROUPS:
		_content.add_child(_header(I18n.t(g[0])))
		var cards: Array = []
		for aid in g[1]:
			var a: Dictionary = GameData.ARTIFACTS[aid]
			var title: String = GameData.artifact_name(aid)
			if a.has("charges"):
				title += I18n.t("enc.charges") % a["charges"]
			cards.append({"title": title, "tags": UITheme.artifact_tags(a["use"], a.get("dungeon_only", false)), "desc": GameData.artifact_desc(aid), "icon": ArtAssets.artifact_icon(aid)})
		_content.add_child(_grid(cards))

func _build_field() -> void:
	_content.add_child(_header(I18n.t("enc.monsters")))
	var cards: Array = []
	for mid in GameData.MONSTERS.keys():
		var m: Dictionary = GameData.MONSTERS[mid]
		cards.append({
			"title": GameData.monster_name(mid),
			"icon": ArtAssets.monster_icon(mid),
			"icon_size": 144.0,
			"icon_bg": UITheme.PARCHMENT_DARK,
			"subtitle": I18n.t("enc.cells_range") % [m["min"], m["max"]],
			"desc": I18n.t("enc.monster_desc_once" if m.get("once", false) else "enc.monster_desc") % m["skip"],
		})
	_content.add_child(_grid(cards))
	_content.add_child(_header(I18n.t("enc.special")))
	_content.add_child(_grid([
		{"title": I18n.t("enc.portal_title") % [GameData.PORTAL_FROM, GameData.PORTAL_TO],
			"subtitle": I18n.t("rules.2.subtitle"),
			"desc": I18n.t("enc.portal_desc") % [GameData.PORTAL_FROM, GameData.PORTAL_TO]},
		{"title": I18n.t("enc.fork_title") % GameData.SHARED_START,
			"subtitle": I18n.t("enc.fork_subtitle"),
			"desc": I18n.t("enc.fork_desc") % [GameData.SHARED_START, GameData.SHARED_CELLS[GameData.SHARED_START]["teleport"]]},
		{"title": I18n.t("enc.clash_title"),
			"subtitle": I18n.t("enc.clash_subtitle"),
			"desc": I18n.t("enc.clash_desc")},
		{"title": I18n.t("enc.push_title"),
			"subtitle": I18n.t("enc.push_subtitle"),
			"desc": I18n.t("enc.push_desc")},
		{"title": I18n.t("enc.skip_title"),
			"subtitle": I18n.t("enc.skip_subtitle"),
			"desc": I18n.t("enc.skip_desc")},
		{"title": I18n.t("enc.tp_title"),
			"subtitle": I18n.t("enc.tp_subtitle"),
			"desc": I18n.t("enc.tp_desc")},
	]))
