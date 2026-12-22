class_name BoardMarks
extends RefCounted
# Метки на карте: ловушки, подпись «СТАРТ», финиш.

var board: Node2D # game_board.gd

const SKELETON_MAP_SCALE: float = 0.32 # кадр скелета 256 → ~82 единицы карты, фигура чуть ниже героя

var start_mark: StartMark
var finish_marker: Node2D

func _init(p_board: Node2D) -> void:
	board = p_board

func build_start() -> void:
	start_mark = StartMark.new()
	start_mark.name = "StartMark"
	board.add_child(start_mark)
	board.move_child(start_mark, board.get_node("Players").get_index()) # поверх клеток и подсветки, под фишками
	start_mark.global_position = board.path_p1_node.get_child(0).global_position
	start_mark.refresh()

# Значок ловушки на карте (показ); правила знают о ловушке только запись в traps
func make_trap(cell_idx: int, owner_idx: int, kind: String) -> Node2D:
	var opp: PlayerState = board.players[1 - owner_idx]
	var marker := Node2D.new()
	marker.global_position = opp.token.route[cell_idx]
	marker.z_index = 1

	var skel: SpriteFrames = ArtAssets.skeleton_frames() if kind == "skeleton" else null
	if skel != null: # живой скелет из фиолетового дыма вместо значка
		var a := AnimatedSprite2D.new()
		a.name = "Skeleton"
		a.sprite_frames = skel
		a.centered = false
		a.scale = Vector2.ONE * SKELETON_MAP_SCALE
		a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		# ступни (90% кадра) чуть позади и правее центра клетки: герой, наступивший на клетку, стоит перед ним
		a.position = Vector2(14.0 - ArtAssets.FRAME_SIZE * 0.5 * SKELETON_MAP_SCALE, -6.0 - ArtAssets.FRAME_SIZE * 0.9 * SKELETON_MAP_SCALE)
		var spawning: bool = not board._fast_mode() and skel.has_animation("spawn")
		a.play("spawn" if spawning else "idle")
		a.animation_finished.connect(func(): if a.animation == "spawn": a.play("idle"))
		marker.add_child(a)
		marker.set_meta("anim", a)
		board.skeleton_markers_root.add_child(marker)
		return marker

	var trap_tex: Texture2D = ArtAssets.world_texture("trap_skeleton.png" if kind == "skeleton" else "trap_joker.png")
	if trap_tex != null: # картинка Волны А3 вместо кружка с буквами
		var icon := Sprite2D.new()
		icon.texture = trap_tex
		icon.scale = Vector2.ONE * (34.0 / maxf(trap_tex.get_width(), trap_tex.get_height()))
		marker.add_child(icon)
		board.skeleton_markers_root.add_child(marker)
		return marker
	if kind == "joker" and ResourceLoader.exists("res://assets/art/fx/joker_trap/token.webp"): # метка и кольцо художника
		for part in ["ring", "token"]:
			var icon := Sprite2D.new()
			icon.texture = load("res://assets/art/fx/joker_trap/%s.webp" % part)
			var cell_w: float = RelicSheets.DATA["joker_trap/" + part][0].x
			icon.scale = Vector2.ONE * (cell_w / icon.texture.get_width() * TrapCastFX.MARK * (1.0 if part == "ring" else 0.83))
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			marker.add_child(icon)
		board.skeleton_markers_root.add_child(marker)
		return marker
	# значок поверх клетки: красный — скелет Скайрона, фиолетовый — Ловушка Джокера
	var color: Color = Color(0.85, 0.12, 0.12) if kind == "skeleton" else Color(0.55, 0.2, 0.85)
	var badge := Polygon2D.new()
	badge.polygon = _circle_points(15.0)
	badge.color = color
	marker.add_child(badge)
	var ring := Line2D.new()
	ring.points = _circle_points(15.0)
	ring.closed = true
	ring.width = 3.0
	ring.default_color = Color.WHITE
	marker.add_child(ring)

	var lbl := Label.new()
	lbl.text = I18n.t("mark.skeleton") if kind == "skeleton" else I18n.t("mark.joker")
	lbl.set_meta("i18n_key", "mark.skeleton" if kind == "skeleton" else "mark.joker")
	lbl.size = Vector2(30, 30)
	lbl.position = Vector2(-15, -15)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	marker.add_child(lbl)

	board.skeleton_markers_root.add_child(marker)
	return marker

func _circle_points(radius: float, count: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in count:
		var a: float = TAU * float(i) / float(count)
		pts.append(Vector2(cos(a), sin(a)) * radius)
	return pts

# Клетка 90 (Финиш): только подпись. Кубок — большой живой (DungeonObjects, Партия 21.12) стоит рядом;
# без его листов рисуется маленький процедурный кубок
func build_finish() -> void:
	finish_marker = Node2D.new()
	finish_marker.name = "FinishMarker"
	finish_marker.z_index = 1
	finish_marker.global_position = board.path_shared_node.get_child(board.path_shared_node.get_child_count() - 1).global_position
	var big_cup: bool = ArtAssets.world_texture(DungeonObjects.CUP_FILE) != null
	var gold := Color(1.0, 0.82, 0.15)
	var dark := Color(0.45, 0.3, 0.0)
	if not big_cup:
		# чаша, ножка и основание кубка
		for shape in [
			[PackedVector2Array([Vector2(-13, -15), Vector2(13, -15), Vector2(10, 1), Vector2(4, 7), Vector2(-4, 7), Vector2(-10, 1)]), gold],
			[PackedVector2Array([Vector2(-3, 7), Vector2(3, 7), Vector2(3, 13), Vector2(-3, 13)]), gold],
			[PackedVector2Array([Vector2(-10, 13), Vector2(10, 13), Vector2(10, 18), Vector2(-10, 18)]), dark],
		]:
			var poly := Polygon2D.new()
			poly.polygon = shape[0]
			poly.color = shape[1]
			finish_marker.add_child(poly)
			var edge := Line2D.new()
			edge.points = shape[0]
			edge.closed = true
			edge.width = 2.0
			edge.default_color = dark
			finish_marker.add_child(edge)
		for side in [-1.0, 1.0]: # ручки
			var handle := Line2D.new()
			handle.points = PackedVector2Array([Vector2(13 * side, -12), Vector2(20 * side, -10), Vector2(18 * side, -2), Vector2(10 * side, 0)])
			handle.width = 3.0
			handle.default_color = dark
			finish_marker.add_child(handle)
	var lbl := Label.new()
	lbl.text = I18n.t("mark.finish")
	lbl.set_meta("i18n_key", "mark.finish")
	lbl.position = Vector2(-60, 28)
	lbl.size = Vector2(120, 30)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", Color(1, 0.9, 0.3))
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 8)
	finish_marker.add_child(lbl)
	board.add_child(finish_marker)
	board.move_child(finish_marker, board.get_node("Players").get_index()) # под фишками героев
	if not board._fast_mode():
		var tw := finish_marker.create_tween().set_loops()
		tw.tween_property(finish_marker, "scale", Vector2(1.12, 1.12), 0.8).set_trans(Tween.TRANS_SINE)
		tw.tween_property(finish_marker, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)

# Подпись «СТАРТ / START» на кружке клетки 0: в картинке клеток её нет
class StartMark extends Node2D:
	const MAX_SIZE: int = 24
	const MAX_WIDTH: float = 82.0 # внутренняя ширина кружка в мировых единицах
	var text: String = ""

	func refresh() -> void:
		text = I18n.t("board.start")
		queue_redraw()

	func _draw() -> void:
		var font: Font = UITheme.bold_font()
		var size: int = MAX_SIZE
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		while width > MAX_WIDTH:
			size -= 1
			width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var pos := Vector2(-width / 2.0, (font.get_ascent(size) - font.get_descent(size)) / 2.0)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("#181A1F"))
