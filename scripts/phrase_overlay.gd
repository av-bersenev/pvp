class_name PhraseOverlay
extends Control
# Крупные рисованные фразы на поле: что случилось с героем («−2 КЛЕТКИ», «−1 ХОД») и комбо хода над ней.
# Рисунки художника — InkFX от 23.12.2026: если есть готовая картинка с теми же словами, берётся она, иначе InkPhrase
# собирает надпись из её деталей. Тексты — phrase.* в переводах.
# Ничего не ждёт и не перехватывает нажатия. Чтобы не закрывать анимацию, фраза выходит после эффекта (held)
# и встаёт на свободном месте поля: снизу или сверху, где нет героев.

const SHOW: float = 1.5 # сколько видна последняя фраза
const SHOW_QUEUED: float = 0.85 # то же, если за ней стоит следующая
const FADE: float = 0.22
const GRACE: float = 0.12 # эффект может начаться чуть позже самого события: даём ему успеть
const WIDTH: float = 0.72 # не шире этой доли поля
const HEIGHT: float = 0.24 # и не выше этой
const RAMPAGE_FROM: int = 4 # с этого комбо — «НЕУДЕРЖИМО»
const SILENT: Array[String] = ["double"] # эффект сам пишет результат: считаем, но фразу не повторяем
# готовые картинки (слова на них русские): вид, число, комбо → файл
const PICTURES: Dictionary = {"skip:1:1": "lose_turn", "block:0:2": "shield", "forward:3:3": "forward", "back:3:3": "back", "freed:1:1": "extra_turn"}

var held: bool = false # идёт показ, который фраза закрыла бы: ждём
var yielding: bool = false # то же для фразы, которая уже на экране (отъезд камеры ей не мешает)
var busy_areas: Callable # () -> Array[Rect2]: где на поле стоят герои
var _queue: Array[Dictionary] = []
var _box: InkPhrase = null
var _sparks: Array = [] # [направление, дальность, размер]
var _item: Dictionary = {}
var _age: float = 0.0
var _wait: float = 0.0
var _center := Vector2.ZERO
var _fit: float = 1.0

func _init() -> void:
	name = "PhraseOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

# Что написать крупно; пусто — фразы нет
static func text_of(kind: String, amount: int) -> String:
	var n: int = absi(amount)
	if kind in SILENT:
		return ""
	match kind:
		"skip", "freed":
			return ("−" if kind == "skip" else "+") + "%d %s" % [maxi(n, 1), I18n.word("plural.turn", maxi(n, 1)).to_upper()]
		"bonus":
			return ("+" if amount >= 0 else "−") + str(n)
		"forward", "back":
			return "%s%d %s" % ["+" if kind == "forward" else "−", n, I18n.word("plural.cell_acc", n).to_upper()]
	return I18n.t("phrase." + kind)

static func combo_text(combo: int) -> String:
	if combo < 2:
		return ""
	return I18n.t("phrase.rampage" if combo >= RAMPAGE_FROM else "phrase.combo") % combo

static func picture_of(kind: String, amount: int, combo: int) -> String:
	if I18n.locale() != "ru":
		return ""
	if kind == "skip":
		amount = maxi(absi(amount), 1)
	elif kind == "block":
		amount = 0
	return PICTURES.get("%s:%d:%d" % [kind, absi(amount), maxi(combo, 1)], "")

func push(who: String, color: Color, kind: String, amount: int, combo: int) -> void:
	var text: String = text_of(kind, amount)
	if text.is_empty() and combo < 2:
		return
	if is_idle():
		_wait = GRACE
	_queue.append({"who": who, "color": color, "text": text, "sign": Fate.KINDS[kind], "combo": combo, "picture": picture_of(kind, amount, combo)})

func clear() -> void:
	_queue.clear()
	_drop()

func is_idle() -> bool:
	return _queue.is_empty() and _box == null

func _process(delta: float) -> void:
	if _box != null:
		_age += delta
		var life: float = SHOW if _queue.is_empty() else SHOW_QUEUED
		if yielding: # начался новый эффект: фраза сразу гаснет и уступает ему место
			_age = maxf(_age, life - FADE)
		_animate(life)
		if _age >= life:
			_drop()
	_wait = maxf(_wait - delta, 0.0)
	if _box == null and not held and _wait <= 0.0 and not _queue.is_empty():
		_build(_queue.pop_front())

func _drop() -> void:
	if _box != null:
		_box.queue_free()
		_box = null
		queue_redraw()

func _build(item: Dictionary) -> void:
	_item = item
	_age = 0.0
	_box = InkPhrase.new()
	_box.setup(item["who"], item["color"], item["text"], combo_text(item["combo"]), item["sign"], item["picture"])
	_box.modulate.a = 0.0
	_box.pivot_offset = _box.size * 0.5
	add_child(_box)
	var field: Rect2 = _field()
	_fit = minf(field.size.x * WIDTH / _box.size.x, field.size.y * HEIGHT / _box.size.y)
	_center = _free_place(field, _box.size * _fit)
	_sparks.clear()
	for i in 14 + mini(item["combo"], 5) * 5:
		_sparks.append([Vector2.from_angle(i * 2.39996), 0.55 + 0.45 * absf(sin(i * 42.78)), 5.0 + 8.0 * absf(sin(i))])

# Снизу или сверху поля — там, где фраза меньше закрывает героев; поровну — снизу (эффекты чаще над головой)
func _free_place(field: Rect2, box: Vector2) -> Vector2:
	var areas: Array = busy_areas.call() if busy_areas.is_valid() else []
	var best := Vector2.ZERO
	var least: float = INF
	for y in [field.end.y - box.y * 0.5 - 24.0, field.position.y + box.y * 0.5 + 24.0]:
		var c := Vector2(field.get_center().x, y)
		var covered: float = 0.0
		for r in areas:
			covered += Rect2(c - box * 0.5, box).intersection(r).get_area()
		if covered < least - 1.0:
			least = covered
			best = c
	return best

# Появление рывком, у плохих событий — дрожь; потом медленно всплывает и гаснет
func _animate(life: float) -> void:
	var hit: float = sin(PI * clampf((_age - 0.05) / 0.2, 0.0, 1.0))
	_box.scale = Vector2.ONE * _fit * (0.6 + 0.4 * smoothstep(0.0, 0.12, _age) + 0.08 * hit)
	_box.modulate.a = minf(smoothstep(0.0, 0.1, _age), 1.0 - smoothstep(life - FADE, life, _age))
	var shift := Vector2(hit * sin(_age * 90.0) * 7.0 if _item["sign"] < 0 else 0.0, -10.0 * _age)
	_box.position = _center + shift - _box.size * 0.5
	queue_redraw()

# Искры разлетаются только вокруг самой фразы: вверх светлые звёздочки, вниз угольки
func _draw() -> void:
	if _box == null:
		return
	var k: float = clampf((_age - 0.05) / 0.6, 0.0, 1.0)
	if k <= 0.0 or k >= 1.0:
		return
	var good: bool = _item["sign"] >= 0
	var half: Vector2 = _box.size * _fit * 0.5
	for s in _sparks:
		var at: Vector2 = _center + s[0] * half * (0.5 + 0.65 * s[1] * (1.0 - pow(1.0 - k, 3.0))) + Vector2(0, (-26.0 if good else 26.0) * k)
		var color := Color(Color("#FFF6C1") if good else Color("#FF7949"), (1.0 - k) * 0.9)
		if good:
			var star := PackedVector2Array()
			for i in 8:
				star.append(at + Vector2.from_angle(PI * i / 4.0) * s[2] * (0.24 if i % 2 else 1.0))
			draw_colored_polygon(star, color)
		else:
			draw_line(at, at + s[0] * (26.0 * (1.0 - k) + 5.0), color, 3.0, true)

# Свободное поле: карта без карточек игроков сверху и ленты снизу
func _field() -> Rect2:
	var hud: Node = get_parent()
	while hud != null and not hud.has_method("free_field"):
		hud = hud.get_parent()
	return hud.free_field() if hud != null else Rect2(Vector2.ZERO, size)
