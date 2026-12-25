class_name MapLayers
extends RefCounted
# Слои карты (поля, узоры, стрелки, подсветка, эффекты) и фишки героев на ней.

var board: Node2D # game_board.gd

const HUD_NAVY := Color(0.008, 0.055, 0.125) # фон интерфейса матча
const START_SPREAD: float = 44.0 # на старте герои стоят порознь: левый левее клетки, правый правее
const TOKEN_PAIR_SCALE: float = 0.85 # на одной клетке фишки чуть меньше, чтобы не лезть на соседние
const SYMBOLS_PATH: String = "res://assets/PvP_Symbols.png"
const PATTERNS_PATH: String = "res://assets/PvP_Patterns.png" # трещины и кости на тропах Горы
const MAP_MARGIN_PATH: String = "res://assets/art/world/map_margin.png" # продолжение рисунка за краями карты (tools/make_map_margin.gd)
const MAP_MARGIN_PX := Vector2i(190, 142) # поля слева-справа и сверху-снизу в пикселях этой картинки; равно MARGIN_PX в инструменте

func _init(p_board: Node2D) -> void:
	board = p_board

# Живая карта между WorldMap и WorldCellsLayer: MapAmbientFX под чудищами, MapProps над ними
func mount_animator() -> void:
	var lairs: Node2D = board.board_viewport.get_node_or_null("DungeonMonsters")
	if lairs == null:
		return
	board.world_animator = WorldAnimator.new()
	board.world_animator.mount(board.board_viewport, lairs)
	var shared: Array[Vector2] = []
	for cell in board.path_shared_node.get_children():
		shared.append(cell.global_position)
	board.world_animator.set_routes(board._build_route(board.path_p1_node).slice(0, 32), shared)

func build() -> void:
	# слой символов клеток и стрелок телепортов: 1:1 поверх PvP_Cells.png, под подсветкой и героями
	var cells_layer: Sprite2D = board.get_node("WorldCellsLayer")
	# поля за краями карты: при «Весь стол» на высоком или широком экране вместо пустых полос продолжается рисунок
	if ResourceLoader.exists(MAP_MARGIN_PATH):
		var margin := Sprite2D.new()
		margin.name = "MapMargin"
		margin.centered = false
		margin.texture = load(MAP_MARGIN_PATH)
		var inner: Vector2 = margin.texture.get_size() - Vector2(MAP_MARGIN_PX) * 2.0
		margin.scale = (board.get_node("WorldMap").texture.get_size() * board.get_node("WorldMap").scale) / inner
		margin.position = -Vector2(MAP_MARGIN_PX) * margin.scale
		board.add_child(margin)
		board.move_child(margin, board.get_node("WorldMap").get_index()) # под картой
		# выше полей — тёмный фон интерфейса: верх рисунка плавно в него уходит
		var sky := Polygon2D.new()
		sky.name = "SkyFade"
		var top: float = margin.position.y
		var side: float = -margin.position.x
		sky.polygon = PackedVector2Array([Vector2(-side, top - 2.0), Vector2(board.WORLD_W + side, top - 2.0), Vector2(board.WORLD_W + side, top * 0.35), Vector2(-side, top * 0.35)])
		sky.vertex_colors = PackedColorArray([HUD_NAVY, HUD_NAVY, Color(HUD_NAVY, 0.0), Color(HUD_NAVY, 0.0)])
		board.add_child(sky)
		board.move_child(sky, board.get_node("WorldMap").get_index())
		var ground: Polygon2D = sky.duplicate() # то же внизу: карта на весь экран выше поля
		ground.name = "GroundFade"
		ground.scale.y = -1.0
		ground.position.y = board.TOTAL_H
		board.add_child(ground)
		board.move_child(ground, board.get_node("WorldMap").get_index())
	# трещины и кости: сразу над картой и ПОД клетками, иначе они перечёркивают номера
	if ResourceLoader.exists(PATTERNS_PATH):
		var patterns := Sprite2D.new()
		patterns.name = "PatternsOverlay"
		patterns.centered = false
		patterns.texture = load(PATTERNS_PATH)
		# файл может быть меньше карты: растягиваем на всю ширину мира
		var map_width: float = board.get_node("WorldMap").texture.get_width() * board.get_node("WorldMap").scale.x
		patterns.scale = Vector2.ONE * (map_width / patterns.texture.get_width())
		board.add_child(patterns)
		board.move_child(patterns, board.get_node("WorldMap").get_index() + 1)
	board.symbols_overlay = Sprite2D.new()
	board.symbols_overlay.name = "SymbolsOverlay"
	board.symbols_overlay.centered = cells_layer.centered
	board.symbols_overlay.position = cells_layer.position
	board.symbols_overlay.scale = cells_layer.scale
	board.symbols_overlay.texture = load(SYMBOLS_PATH) if ResourceLoader.exists(SYMBOLS_PATH) else null
	board.symbols_overlay.visible = board.symbols_overlay.texture != null
	board.add_child(board.symbols_overlay)
	board.move_child(board.symbols_overlay, cells_layer.get_index()) # стрелки под клетками
	board.highlight_layer = BoardHighlights.new()
	board.highlight_layer.name = "HighlightLayer"
	board.add_child(board.highlight_layer)
	board.move_child(board.highlight_layer, cells_layer.get_index() + 1) # над кружками и символами клеток, под значками и фишками
	board.skeleton_markers_root = Node2D.new()
	board.skeleton_markers_root.name = "SkeletonMarkers"
	board.add_child(board.skeleton_markers_root)
	board.move_child(board.skeleton_markers_root, board.get_node("Players").get_index()) # значки ловушек лежат под фишками
	board.fx = CombatFX.new()
	board.fx.name = "CombatVFXLayer"
	board.add_child(board.fx)
	board.move_child(board.fx, board.get_node("Players").get_index() + 1) # эффекты поверх героев

# Живой герой на месте старой фишки: Sprite2D остаётся невидимым якорем позиции и раскладки пары
func make_actor(p: PlayerState) -> void:
	if p.token.actor == null or not is_instance_valid(p.token.actor):
		var existing: Node = p.token.sprite.get_parent().get_node_or_null("Hero_" + p.token.sprite.name) # партия перезапущена или восстановлена
		if existing is HeroActor:
			p.token.actor = existing
		else:
			p.token.actor = HeroActor.new()
			p.token.actor.name = "Hero_" + p.token.sprite.name
			p.token.sprite.get_parent().add_child(p.token.actor)
	p.token.sprite.visible = false
	p.token.actor.reset_pose()
	p.token.actor.configure(p.hero_id, board._token_color(p), p.token.sprite.texture)
	if p.step == 0: # на старте каждый смотрит в сторону своей ветки
		p.token.actor.set_facing(p.side == "left")
	p.token.actor.global_position = p.token.sprite.global_position + p.token.sprite.offset * p.token.sprite.scale

# Каждый кадр: актёр стоит там, где визуальный центр фишки; статусы и режим быстрой игры
func sync_actors() -> void:
	var fast: bool = board._fast_mode()
	if board.world_animator != null:
		board.world_animator.fast_mode = fast
	if board.fx != null:
		board.fx.fast_mode = fast
	if board.dice_overlay != null:
		board.dice_overlay.fast_mode = fast
	for i in board.players.size():
		var p: PlayerState = board.players[i]
		if p.token.actor == null or not is_instance_valid(p.token.actor):
			continue
		p.token.actor.fast_mode = fast
		p.token.actor.show_ground_ring = true
		p.token.actor.global_position = p.token.sprite.global_position + p.token.sprite.offset * p.token.sprite.scale
		p.token.actor.set_pair_offset(Vector2.ZERO, p.token.sprite.scale.x / board._token_scale.x, true)
		p.token.actor.set_statuses(p.shield_active, p.skip_turns > 0, p.guard_active, p.shadow_active,
			i == board.current_turn and not board.game_over and not board._in_draft)
		if fast:
			p.token.actor.set_marks(0, 0, false)
		elif not board.shows.marks_hold: # след появляется с ударом, а не раньше эффекта
			p.token.actor.set_marks(p.dice_modifier, p.skip_turns, p.voodoo)

# Спрайт фишки по цвету игрока. В сцене Player1 окрашен красным, Player2 — синим:
# цвет названия («Синий»/«Красный») всегда совпадает с цветом фишки.
func sprite_for_color(color_name: String) -> Sprite2D:
	return board.player2_sprite if color_name.begins_with("Синий") else board.player1_sprite

# Место героя на его клетке: середина, а на старте — своя сторона
static func stand(p: PlayerState) -> Vector2:
	var cell: Vector2 = p.token.route[p.step]
	return cell + _start_shift(p) if p.step == 0 else cell

static func _start_shift(p: PlayerState) -> Vector2:
	return Vector2(-START_SPREAD if p.side == "left" else START_SPREAD, 0.0)

# Позиция фишки всегда «клетка + offset игрока». Пока на клетке она одна, картинка сдвигается обратно в центр; когда фишки
# на одной клетке — стоят рядом и чуть уменьшаются. На старте у каждого своё место, вместе они там или нет.
func layout_tokens(delta: float) -> void:
	var shared: bool = board.players[0].token.route[board.players[0].step].distance_to(board.players[1].token.route[board.players[1].step]) < 1.0
	var weight: float = 1.0 if board._fast_mode() else minf(delta * 12.0, 1.0)
	for p in board.players:
		var on_start: bool = p.token.sprite.global_position.distance_to(p.token.route[0] + p.token.offset) < 1.0
		var size: Vector2 = board._token_scale * (TOKEN_PAIR_SCALE if shared and not on_start else 1.0)
		p.token.sprite.scale = p.token.sprite.scale.lerp(size, weight)
		var shift: Vector2 = Vector2.ZERO if shared else -p.token.offset
		if on_start:
			shift = _start_shift(p) - p.token.offset
		p.token.sprite.offset = p.token.sprite.offset.lerp(shift / p.token.sprite.scale, weight)
