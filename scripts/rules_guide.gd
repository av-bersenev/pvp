class_name RulesGuide
extends ColorRect
# Памятка «Как играть»: слайдер из пяти пергаментных карточек.
# Переиспользуемый оверлей: открывается из главного меню и из меню паузы партии.

signal closed

const SLIDES: Array = [
	{"title": "rules.1.title",
		"subtitle": "rules.1.subtitle",
		"desc": "rules.1.desc"},
	{"title": "rules.2.title",
		"subtitle": "rules.2.subtitle",
		"desc": "rules.2.desc"},
	{"title": "rules.3.title",
		"subtitle": "rules.3.subtitle",
		"desc": "rules.3.desc"},
	{"title": "rules.4.title",
		"subtitle": "rules.4.subtitle",
		"desc": "rules.4.desc"},
	{"title": "rules.5.title",
		"subtitle": "rules.5.subtitle",
		"desc": "rules.5.desc"},
]

var _idx: int = 0
var _card_holder: VBoxContainer
var _counter: Label
var _back: Button
var _next: Button
var _done: Button

func _init() -> void:
	color = UITheme.SHADE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	var vb: VBoxContainer = UITheme.make_window(self, Vector2(1000, 1500), true)
	vb.add_child(UITheme.make_title(I18n.t("menu.rules")))
	_counter = UITheme.make_label("", 30, UITheme.GOLD_LIGHT, false)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_counter)
	_card_holder = VBoxContainer.new()
	_card_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_card_holder)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 14)
	vb.add_child(nav)
	_back = UITheme.make_button(I18n.t("ui.back"), "stone", 30)
	_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back.pressed.connect(func(): _show(_idx - 1))
	nav.add_child(_back)
	_next = UITheme.make_button(I18n.t("ui.next"), "gold", 30)
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.pressed.connect(func(): _show(_idx + 1))
	nav.add_child(_next)
	_done = UITheme.make_button(I18n.t("ui.got_it"), "gold", 32)
	_done.pressed.connect(func(): closed.emit())
	vb.add_child(_done)
	_show(0)

func _slide(i: int) -> Dictionary:
	var d: Dictionary = {}
	for key in SLIDES[i]:
		d[key] = I18n.t(SLIDES[i][key])
	return d

func _show(i: int) -> void:
	_idx = clampi(i, 0, SLIDES.size() - 1)
	for c in _card_holder.get_children():
		_card_holder.remove_child(c)
		c.queue_free()
	var card: PanelContainer = UITheme.make_card(_slide(_idx), false, false)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# крупнее шрифты карточки: слайд читается с телефона (заголовок, подзаголовок, текст)
	var bigger: Dictionary = {30: 42, 22: 30, 23: 32}
	for lbl in card.find_children("*", "Label", true, false):
		var fs: int = lbl.get_theme_font_size("font_size")
		lbl.add_theme_font_size_override("font_size", bigger.get(fs, fs))
	_card_holder.add_child(card)
	_counter.text = "%d / %d" % [_idx + 1, SLIDES.size()]
	_back.disabled = _idx == 0
	_next.visible = _idx < SLIDES.size() - 1
	_done.visible = _idx == SLIDES.size() - 1
