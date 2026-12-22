class_name PlayerToken
extends RefCounted
# Фишка игрока на карте: только показ. Правила её не читают; PlayerState хранит на неё ссылку (token),
# в проверках без сцены она пустая.

var sprite: Sprite2D # невидимый якорь позиции и раскладки; рисует героя actor
var actor: HeroActor
var route: Array[Vector2] # центры клеток 0–90 на карте
var offset: Vector2 # сдвиг фишки, когда на клетке стоят обе

func _init(p_sprite: Sprite2D, p_route: Array[Vector2], p_offset: Vector2) -> void:
	sprite = p_sprite
	route = p_route
	offset = p_offset
