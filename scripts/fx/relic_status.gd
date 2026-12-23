class_name RelicStatus
extends Node2D
# Долгие следы артефактов на герое: кольцо «Сапог» или дымка «Чар» у ног, звёзды и число оставшихся пропусков, знак запрета «Куклы Вуду».
# Два экземпляра на героя: под фигурой (behind) и над ней. Что показывать, задаёт HeroActor.set_marks по состоянию партии.

var behind: bool = false
var die_mod: int = 0
var skips: int = 0 # сколько ходов герой ещё пропустит
var banned: bool = false
var _time: float = 0.0
var _tex: Dictionary = {}
var _aura: float = 0.0
var _shown_mod: int = 0

func _process(delta: float) -> void:
	_time += delta
	if die_mod != 0:
		_shown_mod = die_mod
	_aura = move_toward(_aura, 1.0 if die_mod != 0 else 0.0, delta * 2.0)
	if _aura > 0.0 or skips > 0 or banned:
		queue_redraw()

func set_marks(mod: int, skip: int, ban: bool) -> void:
	if mod == die_mod and skip == skips and ban == banned:
		return
	die_mod = mod
	skips = skip
	banned = ban
	queue_redraw()

func _draw() -> void:
	var ground := Vector2(0, HeroActor.FEET_Y)
	if _aura > 0.0:
		var part: String = "back" if behind else "front"
		if _shown_mod > 0:
			_put("pathfinder_boots/aura_" + part, floori(_time * 10.0) % 24, ground, 0.44, _aura)
		else:
			_put("sorcery_curse/mist_" + part, floori(_time * 12.0) % 24, ground, 0.34, _aura)
	if behind:
		return
	if skips > 0:
		_put("dream_scepter/stars", floori(_time * 20.0) % 30, Vector2(0, -88), 0.16, 1.0)
		_skip_badge(Vector2(0, -116))
	if banned:
		_put("voodoo_doll/ban", 0, Vector2(24, -84 + 1.5 * sin(_time * 3.0)), 0.13, 1.0)

# Песочные часы и число: сколько ходов ещё пропускать
func _skip_badge(at: Vector2) -> void:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("#4A1210")
	plate.border_color = Color("#FFB08A")
	plate.set_border_width_all(2)
	plate.set_corner_radius_all(13)
	plate.anti_aliasing_size = 0.5
	draw_style_box(plate, Rect2(at - Vector2(25, 14), Vector2(50, 28)))
	var c: Vector2 = at + Vector2(-11, 0)
	var sand := Color("#FFD97A")
	draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -8), c + Vector2(6, -8), c]), sand)
	draw_colored_polygon(PackedVector2Array([c, c + Vector2(6, 8), c + Vector2(-6, 8)]), sand)
	for y in [-9.0, 9.0]:
		draw_line(c + Vector2(-8, y), c + Vector2(8, y), Color("#FFF1CC"), 2.5, true)
	# текст крупно и с уменьшением: при приближении камеры цифра остаётся чёткой
	draw_set_transform(at + Vector2(-1, 8), 0.0, Vector2.ONE * 0.25)
	draw_string(UITheme.bold_font(), Vector2.ZERO, str(skips), HORIZONTAL_ALIGNMENT_CENTER, 88, 92, Color.WHITE)
	draw_set_transform(Vector2.ZERO)

func _put(key: String, n: int, pos: Vector2, k: float, a: float) -> void:
	draw_set_transform(pos, 0.0, Vector2(k, k))
	RelicFX.paint(self, _tex, key, n, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO)
