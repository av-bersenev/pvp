class_name RulesGuide
extends ColorRect
# Памятка «Как играть»: слайдер из пяти пергаментных карточек.
# Переиспользуемый оверлей: открывается из главного меню и из меню паузы партии.

signal closed

const SLIDES: Array = [
	{"title": "1. Цель и поле",
		"subtitle": "Дойти до клетки 90",
		"desc": "Побеждает тот, кто первым достигнет клетки 90 (кубок). Точное число на кубике не нужно: достаточно дойти или перешагнуть.\n\nУ каждого игрока своя личная ветка — клетки 0–31 (левая и правая, эффекты у них разные, герои на них не пересекаются). Дальше ветки сходятся в общий трек: клетки 32–90. Дистанции способностей считаются только на общем треке."},
	{"title": "2. Портал 33 → 34",
		"subtitle": "Из Горы в Подземелье",
		"desc": "Портал срабатывает, когда герой проходит мимо клетки 33 или останавливается на ней при движении вперёд.\n\nГерой доходит до 33, переносится на 34 и сразу выбирает 1 артефакт, затем дошагивает оставшиеся шаги. Шаг на клетку 33 считается, а сам перенос бесплатный."},
	{"title": "3. Порядок хода",
		"subtitle": "Что происходит по очереди",
		"desc": "1. Пропуск хода: если он есть, счётчик уменьшается и ход переходит сопернику.\n2. Окно реакции соперника (Сфера безмолвия, Корона власти).\n3. Подготовка: сила героя и артефакты «в свой ход».\n4. Бросок кубика d6 (с учётом активированных Амулета и Книги), модификаторы (+1, −1). Меньше нуля не бывает.\n5. Движение вперёд.\n6. Эффекты клетки, на которой герой остановился."},
	{"title": "4. Особые клетки и чудища",
		"subtitle": "Эффект только там, где остановился",
		"desc": "Эффект срабатывает на клетке остановки, а не при пролёте. Бывают: телепорты, пропуск хода, отбрасывание противника на 4 клетки назад, поединок на кубиках и награда-артефакт.\n\nВ логове чудища (клетки 44–47, 66–69, 81–86) нападение происходит при каждой остановке: герой пропускает 2 или 3 хода. Тап по любой клетке на поле покажет её эффект."},
	{"title": "5. Реакции и Щит героя",
		"subtitle": "Ответ в чужой ход",
		"desc": "Окно ответа появляется, только если у вас есть подходящая карта. Четыре повода: соперник собирается бросить кубик; соперник разыгрывает артефакт; соперник применяет способность героя; ваш герой остановился в логове чудища.\n\nЩит героя можно включить заранее в свой ход: он сам отразит ближайшую атаку без окна ответа. Отражённое действие отменяется, а потраченная карта или заряд не возвращаются."},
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
	vb.add_child(UITheme.make_title("Как играть"))
	_counter = UITheme.make_label("", 30, UITheme.GOLD_LIGHT, false)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_counter)
	_card_holder = VBoxContainer.new()
	_card_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_card_holder)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 14)
	vb.add_child(nav)
	_back = UITheme.make_button("Назад", "stone", 30)
	_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back.pressed.connect(func(): _show(_idx - 1))
	nav.add_child(_back)
	_next = UITheme.make_button("Далее", "gold", 30)
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.pressed.connect(func(): _show(_idx + 1))
	nav.add_child(_next)
	_done = UITheme.make_button("Понятно", "gold", 32)
	_done.pressed.connect(func(): closed.emit())
	vb.add_child(_done)
	_show(0)

func _show(i: int) -> void:
	_idx = clampi(i, 0, SLIDES.size() - 1)
	for c in _card_holder.get_children():
		_card_holder.remove_child(c)
		c.queue_free()
	var card: PanelContainer = UITheme.make_card(SLIDES[_idx], false, false)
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
