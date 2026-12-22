class_name PhraseOverlay
extends Control
# Крупные фразы на поле: что случилось с героем («НАЗАД 4», «ПРОПУСК ХОДА ×2») и комбо хода под ней.
# Простой вид до работы дизайнера (docs/BACKLOG.md, Д3 и Д4): всё оформление — в _build(), тексты — phrase.* в переводах.
# Ничего не ждёт и не перехватывает нажатия: игра идёт дальше, фразы показываются по очереди.

const SHOW: float = 1.15 # сколько видна последняя фраза
const SHOW_QUEUED: float = 0.6 # то же, если за ней стоит следующая
const FADE: float = 0.22
const PLACE: float = 0.7 # высота на поле: ниже героя, который при приближении стоит посередине
const RAMPAGE_FROM: int = 4 # с этого комбо — «НЕУДЕРЖИМО»
const SILENT: Array[String] = ["double", "block"] # эффект сам пишет результат: считаем, но фразу не повторяем
const TINT: Dictionary = {1: Color("#8BE36B"), -1: Color("#FF6A55"), 0: Color("#F9D87E")}

var held: bool = false # идёт показ артефакта: фраза ждёт удара
var _queue: Array[Dictionary] = []
var _box: VBoxContainer = null
var _age: float = 0.0

func _init() -> void:
	name = "PhraseOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

# Что написать крупно; пусто — фразы нет. total — сколько всего ходов герою теперь пропускать
static func text_of(kind: String, amount: int, total: int = 0) -> String:
	if kind in SILENT:
		return ""
	match kind:
		"skip":
			return I18n.t("phrase.skip") if maxi(amount, total) <= 1 else I18n.t("phrase.skips") % maxi(amount, total)
		"forward", "back":
			return I18n.t("phrase." + kind) % absi(amount)
	return I18n.t("phrase." + kind)

static func combo_text(combo: int) -> String:
	if combo < 2:
		return ""
	return I18n.t("phrase.rampage" if combo >= RAMPAGE_FROM else "phrase.combo") % combo

func push(who: String, color: Color, kind: String, amount: int, total: int, combo: int) -> void:
	var item := {"who": who, "color": color, "text": text_of(kind, amount, total), "tint": TINT[Fate.KINDS[kind]], "combo": combo}
	if item["text"].is_empty() and combo < 2:
		return
	_queue.append(item)

func clear() -> void:
	_queue.clear()
	_drop()

func is_idle() -> bool:
	return _queue.is_empty() and _box == null

func _process(delta: float) -> void:
	if _box != null:
		_age += delta
		var life: float = SHOW if _queue.is_empty() else SHOW_QUEUED
		_box.scale = Vector2.ONE * (1.0 + 0.35 * (1.0 - smoothstep(0.0, 0.14, _age)))
		_box.modulate.a = minf(smoothstep(0.0, 0.1, _age), 1.0 - smoothstep(life - FADE, life, _age))
		_place()
		if _age >= life:
			_drop()
	if _box == null and not held and not _queue.is_empty():
		_build(_queue.pop_front())

func _drop() -> void:
	if _box != null:
		_box.queue_free()
		_box = null

func _build(item: Dictionary) -> void:
	_age = 0.0
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", -6)
	if not item["text"].is_empty():
		_line(item["who"], 40, item["color"])
		_line(item["text"], 104, item["tint"])
	var combo: int = item["combo"]
	if combo >= 2:
		_line(combo_text(combo), 84 if combo >= RAMPAGE_FROM else 60, UITheme.GOLD_LIGHT)
	_box.modulate.a = 0.0
	add_child(_box)
	_place()

func _line(text: String, font_size: int, color: Color) -> void:
	var l: Label = UITheme.make_label(text, font_size, color, false)
	l.add_theme_font_override("font", UITheme.bold_font())
	l.add_theme_color_override("font_outline_color", UITheme.OUTLINE)
	l.add_theme_constant_override("outline_size", roundi(font_size * 0.24))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var wide: float = UITheme.bold_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var room: float = _field().size.x - 60.0
	if wide > room and room > 0.0: # длинная фраза на узком поле — мельче, но в одну строку
		l.add_theme_font_size_override("font_size", floori(font_size * room / wide))
	_box.add_child(l)

func _place() -> void:
	var field: Rect2 = _field()
	_box.size = _box.get_combined_minimum_size()
	_box.pivot_offset = _box.size * 0.5
	_box.position = Vector2(field.get_center().x, field.position.y + field.size.y * PLACE) - _box.size * 0.5

# Видимое поле: соседний SubViewportContainer карты
func _field() -> Rect2:
	for c in get_parent().get_children():
		if c is SubViewportContainer and c.visible:
			return Rect2(c.position, c.size)
	return Rect2(Vector2.ZERO, size)
