class_name RelicStatus
extends Node2D
# Долгие следы артефактов на герое: кольцо «Сапог» или дымка «Чар» у ног, звёзды при пропуске хода, знак запрета «Куклы Вуду».
# Два экземпляра на героя: под фигурой (behind) и над ней. Что показывать, задаёт HeroActor.set_marks по состоянию партии.

var behind: bool = false
var die_mod: int = 0
var stunned: bool = false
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
	if _aura > 0.0 or stunned or banned:
		queue_redraw()

func set_marks(mod: int, stun: bool, ban: bool) -> void:
	if mod == die_mod and stun == stunned and ban == banned:
		return
	die_mod = mod
	stunned = stun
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
	if stunned:
		_put("dream_scepter/stars", floori(_time * 20.0) % 30, Vector2(0, -88), 0.16, 1.0)
	if banned:
		_put("voodoo_doll/ban", 0, Vector2(24, -84 + 1.5 * sin(_time * 3.0)), 0.13, 1.0)

func _put(key: String, n: int, pos: Vector2, k: float, a: float) -> void:
	draw_set_transform(pos, 0.0, Vector2(k, k))
	RelicFX.paint(self, _tex, key, n, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO)
