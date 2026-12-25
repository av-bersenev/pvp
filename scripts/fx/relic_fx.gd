class_name RelicFX
extends ArtifactFX
# Основа эффектов артефактов 07–20 (комплекты художника от 22.12.2026). Отличия от ArtifactFX:
#   • time идёт в секундах ролика художника, а pace задаёт, за сколько его показать: [[секунда игры, секунда ролика], ...];
#   • части рисуются прямо из листов RelicSheets в пикселях художника (paint_back — под героями, paint_front — над ними);
#   • тап пропускает показ: все события (удар, звук результата) срабатывают сразу, потом уборка.

var real: float = 0.0
var pace: Array = [[0.0, 0.0], [1.0, 1.0]]
var me: HeroActor # кто сыграл (в ловушке — кто наступил)
var foe: HeroActor
var me_cell: Vector2
var foe_cell: Vector2
var data: Dictionary = {}
var hit: Callable = Callable() # реакция на удар в момент касания
var lead: Callable = Callable() # повести камеру
# --- постановка: что вокруг эффекта делает BoardShows.relic. Отличия артефакта задаёт _init его класса
enum Hit { NONE, LIGHT, HEAVY }
enum Shot { CLOSE, LEAD, FLAT } # камера: крупно герой; едет за эффектом (lead); обычный вид карты
var hit_kind: Hit = Hit.NONE # как вздрагивает тот, по кому пришлось
var hits_me: bool = false # удар по me, а не по сопернику
var shot: Shot = Shot.CLOSE
var star_me: bool = false # камера на me, а не на сопернике
var _tex: Dictionary = {}
var _labels: Array = []
var _skipping: bool = false
var halted: bool = false # артефакт отменяют: показ обрывается в миг удара, результата нет

static func make(id: String) -> RelicFX:
	match id:
		"poison_arrow": return PoisonFX.new()
		"pathfinder_boots": return BootsFX.new()
		"sorcery_curse": return CurseFX.new()
		"dream_scepter": return ScepterFX.new()
		"spellbook": return SpellbookFX.new()
		"chief_talisman": return TalismanFX.new()
		"void_lasso": return HelmFX.new()
		"black_king_rod": return RodFX.new()
		"silence_sphere": return SphereFX.new()
		"joker_trap": return TrapCastFX.new()
		"joker_hit": return TrapHitFX.new()
		"double_dragon": return DragonFX.new()
		"crown_of_power": return CrownFX.new()
		"voodoo_doll": return DollFX.new()
		"clan_harpoon": return HarpoonFX.new()
		"horseshoe": return HorseshoeFX.new()
		"slingshot", "spell_page", "rusty_dagger", "harpy_feather", "broken_shield": return MiniFX.new(id)
	return null

# Дополнить data для показа на поле: клетки, стороны, движение фишек
func stage(_board: Node, _p: PlayerState, _opp: PlayerState) -> void:
	pass

# Куда смотреть от клетки героя. Выше ног: корона, флакон и посох появляются над головой
func look() -> Vector2:
	return Vector2(0, -40)

# Точки, которые должны быть в кадре вместе; пусто — крупно один герой
func frame() -> Array:
	return []

func begin(host: Node, heroes: Node, id: String) -> void:
	setup(host, heroes, "joker_trap" if id == "joker_hit" else id)
	back.draw.connect(func(): paint_back(back))
	_prepare()
	duration = pace.back()[1]
	time = pace[0][1]
	_tick()

# Переопределяются эффектом
func _prepare() -> void:
	pass

func paint_back(_l: CanvasItem) -> void:
	pass

func paint_front(_l: CanvasItem) -> void:
	pass

func _draw() -> void:
	paint_front(self)

func _process(delta: float) -> void:
	if done:
		return
	real += minf(delta, MAX_STEP) * PACE
	time = _at_pace(real)
	_advance()

func _advance() -> void:
	while not _events.is_empty() and time >= _events[0]["t"]:
		_events.pop_front()["call"].call()
		if halted:
			stop()
			return
	_tick()
	for t in _labels: # надпись гаснет вместе с концом показа
		t.modulate.a = clampf((float(pace.back()[0]) - real) / 0.25, 0.0, 1.0)
	back.queue_redraw()
	queue_redraw()
	if time >= duration - 0.0001:
		stop()
	else:
		ticked.emit()

func _at_pace(t: float) -> float:
	for i in range(1, pace.size()):
		if t < pace[i][0]:
			return remap(t, pace[i - 1][0], pace[i][0], pace[i - 1][1], pace[i][1])
	return pace.back()[1]

# Тап: сразу к результату
func skip() -> void:
	if done or real < 0.2:
		return
	_skipping = true
	time = duration
	_advance()

func _sound(sound: String) -> void:
	if not _skipping:
		super(sound)

func strike() -> void:
	if hit.is_valid():
		hit.call()

# --- видимая часть карты: эффекты «на весь экран» привязаны к ней, а не к клеткам ---
func view_center() -> Vector2:
	var cam: Camera2D = get_viewport().get_camera_2d()
	return cam.get_screen_center_position() if cam != null else Vector2.ZERO

func view_size() -> Vector2:
	var cam: Camera2D = get_viewport().get_camera_2d()
	return get_viewport_rect().size / (cam.zoom if cam != null else Vector2.ONE)

# --- рисование ---
# n — номер кадра художника; k — мир на пиксель художника
func fr(l: CanvasItem, sheet: String, n: int, pos: Vector2, k: Vector2, a: float = 1.0, rot: float = 0.0, tint: Color = Color.WHITE) -> void:
	l.draw_set_transform(pos, rot, k)
	_cut(l, sheet, n, a, tint)
	l.draw_set_transform(Vector2.ZERO)

func fr_matrix(l: CanvasItem, sheet: String, n: int, m: Transform2D, a: float = 1.0) -> void:
	l.draw_set_transform_matrix(m)
	_cut(l, sheet, n, a, Color.WHITE)
	l.draw_set_transform(Vector2.ZERO)

func _cut(l: CanvasItem, sheet: String, n: int, a: float, tint: Color) -> void:
	paint(l, _tex, "%s/%s" % [effect_id, sheet], n, Color(tint, tint.a * a))

# Общий с RelicStatus: кадр листа в текущем преобразовании слоя
static func paint(l: CanvasItem, cache: Dictionary, key: String, n: int, tint: Color) -> void:
	var s: Array = RelicSheets.DATA[key]
	var i: int = n / int(s[4])
	if n < 0 or i >= int(s[3]) or tint.a <= 0.003:
		return
	if not cache.has(key):
		cache[key] = load("res://assets/art/fx/%s.webp" % key)
	var tex: Texture2D = cache[key]
	var cols: int = s[2]
	var cell: Vector2 = tex.get_size() / Vector2(cols, ceili(float(s[3]) / cols))
	l.draw_texture_rect_region(tex, Rect2(-(s[1] as Vector2), s[0]), Rect2(Vector2(i % cols, i / cols) * cell, cell), tint)

func one(l: CanvasItem, sheet: String, pos: Vector2, k: float, a: float = 1.0, rot: float = 0.0, tint: Color = Color.WHITE) -> void:
	fr(l, sheet, 0, pos, Vector2(k, k), a, rot, tint)

# Лист, начатый в момент from (секунды ролика) с частотой fps; after последнего кадра ничего не рисует
func seq(l: CanvasItem, sheet: String, from: float, fps: float, pos: Vector2, k: float, flip: float = 1.0, a: float = 1.0) -> void:
	fr(l, sheet, floori((time - from) * fps + 0.00001), pos, Vector2(k * flip, k), a)

# Кубик со своей гранью: сторона side в мире. После «Двойного дракона» такой грани может не быть — тогда просто число
func die_face(l: CanvasItem, n: int, pos: Vector2, side: float, a: float) -> void:
	if n >= 1 and n <= 6:
		l.draw_set_transform(pos, 0.0, Vector2.ONE * side / (RelicSheets.DATA["spellbook/dice_faces"][0] as Vector2).y)
		paint(l, _tex, "spellbook/dice_faces", n - 1, Color(1, 1, 1, a))
		l.draw_set_transform(Vector2.ZERO)
	else:
		number(l, str(n), pos, side * 0.75, a)

func number(l: CanvasItem, text: String, pos: Vector2, px: float, a: float) -> void:
	var font: Font = UITheme.bold_font()
	const SIZE: int = 64 # крупный шрифт, ужатый до нужного: на приближённой карте буквы чёткие
	var k: float = px / SIZE
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
	l.draw_set_transform(pos, 0.0, Vector2(k, k))
	l.draw_string_outline(font, Vector2(-width * 0.5, SIZE * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 14, Color(UITheme.OUTLINE, a))
	l.draw_string(font, Vector2(-width * 0.5, SIZE * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(1, 0.85, 0.3, a))
	l.draw_set_transform(Vector2.ZERO)

func veil(l: CanvasItem, color: Color) -> void:
	if color.a > 0.0:
		var size: Vector2 = view_size() * 1.2
		l.draw_rect(Rect2(view_center() - size * 0.5, size), color)

func say(text: String, at_pos: Vector2, k: float, color: Color = UITheme.GOLD_LIGHT) -> Label:
	var t: Label = label(text, at_pos, color)
	t.pivot_offset = t.size * 0.5
	t.scale = Vector2(k, k)
	_labels.append(t)
	return t

static func feet(cell: Vector2) -> Vector2:
	return cell + Vector2(0, HeroActor.FEET_Y)
