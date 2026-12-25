class_name BoardCamera
extends RefCounted
# Камера поля: в покое стоит у героя, чей ход, во время действий подъезжает ближе; зоны обзора, «+» и «−», перетаскивание
# и щипок. Крупность, время и место героя в кадре — таблица друга «PvP_Camera_Godot4.pdf» (24.12.2026).
# Подвижные приёмы в быстром режиме (автотест, повтор, headless) мгновенны или пропускаются.

var board: Node2D # game_board.gd

const WORLD_W: float = 1080.0
const TOTAL_H: float = 2979.0 * WORLD_W / 2048.0 # 1570.96 — высота единой карты PvP_Map.png в мире
const MOUNTAIN_H: float = 1692.0 * WORLD_W / 2048.0 # 892.27 — Y стыка Горы и Подземелья
const HEAD_ROOM: float = 95.0 # запас над картой (рисунок полей MapMargin): герой и стрелка на верхней клетке 19 справа видны целиком
const DUNGEON_H: float = TOTAL_H - MOUNTAIN_H # 678.69
const START_OVERHANG: float = 24.0 # «СТАРТ» слегка нависает над стыком: зона «Гора» захватывает его целиком
const START_ZOOM: float = 2.6 # крупный план старта
const MANUAL_ZOOM_MAX: float = 4.2 # предел ручного приближения («+», щипок)
# Крупность, × от «весь стол». Единица таблицы друга снята с его картинок: ×1 у него — это 2.16 наших
const ZOOM_UNIT: float = 2.16
const HOME_ZOOM: float = 1.2 * ZOOM_UNIT # покой: начало хода, бросок кубика, решение после шага
const WALK_ZOOM: float = 1.65 * ZOOM_UNIT # ходьба
const PORTAL_ZOOM: float = 2.0 * ZOOM_UNIT # проход через портал
const FIGHT_ZOOM: float = 2.2 * ZOOM_UNIT # удар чудища, поединок, эффект клетки
const TURN_ZOOM: float = 2.5 * ZOOM_UNIT # артефакт и сила героя
const HOME_TIME: float = 0.6 # возврат к покою и переезд к следующему герою
const LEVEL_TIME: Dictionary = {WALK_ZOOM: 0.5, PORTAL_ZOOM: 0.5, FIGHT_ZOOM: 0.4, TURN_ZOOM: 0.5} # подъезд к действию
const FEET_AT: Dictionary = {HOME_ZOOM: 0.6, WALK_ZOOM: 0.62} # на какой доле видимой высоты стоят ноги героя
const FEET_CLOSE: float = 0.55 # то же на крупных планах
const HOLD: float = 0.7 # после последнего действия камера ещё стоит на месте; пока действие игрока не закончено, отсчёт не идёт
const LEAD_SECONDS: float = 0.2 # на ходьбе камера смотрит чуть вперёд: туда, где герой будет через столько секунд
const LEAD_MAX: float = 130.0
const TURN_FOLLOW_SPEED: float = 9.0 # резкость слежения камеры за героем, 1/с (разгон и торможение плавные, см. _smooth)
const ZOOM_SPEED: float = 6.0 # как быстро меняется крупность между ходьбой и действием, 1/с
const CAM_LEAD_SPEED: float = 9.0 # то же, когда камеру ведёт не герой, а событие (_cam_lead)
const ZONE_HERO: String = "hero" # обычный вид: у героя, чей ход
const ZONE_MOUNTAIN: String = "mountain"
const ZONE_DUNGEON: String = "dungeon"
const ZONE_ALL: String = "all"
const ZONE_FREE: String = "free" # камеру сдвинули мышкой/пальцем
const VIEW_GAP: float = 16.0
const TAP_SLOP: float = 22.0 # тап пальцем отличается от перетаскивания этим сдвигом, px

var view_menu: HBoxContainer # «Гора / Подземелье / Весь стол», видно только при выборе клетки
var _press_pos: Vector2 = Vector2.ZERO
var _press_moved: bool = false
var view_buttons: Dictionary = {} # зона -> Button
var view_mode: String = ZONE_ALL
var _tween: Tween
var _dragging: bool = false
var turn_zoom_depth: int = 0 # вложенность действий хода: приближение держится, пока не закончится вся цепочка
var turn_zoom_active: bool = false # камера приближена к герою
var turn_follow_on: bool = false # камера плавно едет за героем
var lead_point: Variant = null # точка события, за которой едет камера вместо героя (Vector2 или null)
var _lead_speed: float = CAM_LEAD_SPEED
var _levels: Array[float] = [] # крупность каждого вложенного действия, рядом с turn_zoom_focus
var _frame_zoom: float = 0.0 # крупность кадра на несколько точек (frame_points); 0 — обычная
var _speed := Vector3.ZERO # скорость камеры: x, y — место, z — крупность (в логарифме)
var turn_zoom_focus: Array[int] = [] # за кем следит камера (стек вложенных действий)
var _turn_saved_view: Dictionary = {} # вид до приближения: режим, позиция, масштаб (нужен, когда слежение выключено)
var _home_in: float = 0.0 # через сколько секунд камера вернётся к покою; 0 — возврат не назначен
var _home_now: bool = false # ждут покоя посреди действия (бросок кубика): отсчёт идёт сразу
var _hero_was: Vector2 = Vector2.INF # где был герой кадр назад: по сдвигу видно, куда он идёт
var _ahead: Vector2 = Vector2.ZERO # на сколько камера смотрит вперёд героя
var touches: Dictionary = {} # индекс касания -> позиция (жест двумя пальцами)
var pinch_dist: float = 0.0
var _pinch_mid: Vector2 = Vector2.ZERO

func _init(p_board: Node2D) -> void:
	board = p_board

# --- покой: у героя, чей ход ---
# Место и крупность покоя для героя idx
func home_spot(idx: int) -> Vector2:
	var p: PlayerState = board.players[idx]
	return _hero_center(MapLayers.stand(p), fit_zoom() * HOME_ZOOM, HOME_ZOOM)

# Встать к герою, чей ход. Идёт показ или пауза после него — камера уедет туда сама, без промежуточных остановок
func rest(duration: float = HOME_TIME) -> void:
	if board.players.size() < 2 or board.camera == null or turn_zoom_active or _home_in > 0.0:
		return
	go_home(duration)

func go_home(duration: float = HOME_TIME) -> void:
	_home_in = 0.0
	view_mode = ZONE_HERO
	update_view_buttons()
	var z: float = fit_zoom() * HOME_ZOOM
	var spot: Vector2 = home_spot(board.current_turn)
	if not is_flying() and board.camera.position.distance_to(spot) < 1.0 and is_equal_approx(board.camera.zoom.x, z):
		return
	move_to(spot, z, duration)

# Вернуться к покою через HOLD секунд: новое действие отменяет возврат, и камера остаётся рядом
func rest_soon() -> void:
	if board._follow_enabled() and not turn_zoom_active:
		if board._fast_mode():
			go_home(0.0)
		else:
			_home_in = HOLD

# Дождаться, пока камера встанет в покой (перед броском кубика), не дольше limit секунд
func at_rest(limit: float = 2.0) -> void:
	var t: float = 0.0
	_home_now = true
	while t < limit and not board._fast_mode() and board.is_inside_tree() and (_home_in > 0.0 or is_flying()):
		await board.get_tree().process_frame
		t += board.get_process_delta_time()
	_home_now = false

# Середина кадра, при которой ноги героя стоят на нужной доле видимой высоты
func _hero_center(feet: Vector2, zoom: float, level: float) -> Vector2:
	var view: float = board.board_viewport.size.y
	var pad: Vector2 = board.hud.view_insets()
	var line: float = pad.x + (view - pad.x - pad.y) * float(FEET_AT.get(level, FEET_CLOSE))
	return clamped_center(feet + Vector2(0, (view / 2.0 - line) / zoom), zone_rect(ZONE_ALL), zoom)

# --- действия хода ---
# Камера приближается к герою и едет за ним по той же карте. Вложенные вызовы держат приближение до конца цепочки, а после
# неё камера ещё HOLD секунд стоит на месте: следующее действие подхватывает её оттуда.
# focus_idx — за чьим героем ехать (по умолчанию за тем, чей ход). В быстром режиме камера не двигается.
# lead — куда смотреть сначала вместо героя (стрелок «Алмазной стрелы»); null — сразу на героя
# level — крупность (*_ZOOM); у вложенного действия может быть своя
func begin_turn_zoom(focus_idx: int = -1, lead: Variant = null, level: float = TURN_ZOOM) -> void:
	turn_zoom_depth += 1
	lead_point = lead
	_lead_speed = CAM_LEAD_SPEED
	turn_zoom_focus.append(focus_idx if focus_idx >= 0 else board.current_turn)
	_levels.append(level)
	_frame_zoom = 0.0
	_hero_was = Vector2.INF
	if board._fast_mode() or board.players.size() < 2 or board.camera == null or not board.is_inside_tree():
		return
	if turn_zoom_active:
		if lead != null or not is_equal_approx(_zoom_goal(), board.camera.zoom.x):
			await settle()
		return
	turn_zoom_active = true
	turn_follow_on = false
	if _home_in <= 0.0: # между действиями одной цепочки запоминать нечего
		_turn_saved_view = {"mode": view_mode, "pos": board.camera.position, "zoom": board.camera.zoom.x}
	_home_in = 0.0
	board.hud.set_zoom_visible(false)
	var z: float = _zoom_goal()
	var spot: Vector2 = _turn_center(z)
	_speed = Vector3.ZERO
	_ahead = Vector2.ZERO
	if board.camera.position.distance_to(spot) < 12.0 and absf(log(z / board.camera.zoom.x)) < 0.04: # уже на месте
		turn_follow_on = true
		return
	move_to(spot, z, float(LEVEL_TIME.get(level, HOME_TIME)))
	if _tween != null and _tween.is_valid():
		await _tween.finished
	turn_follow_on = turn_zoom_active

# Сменить крупность текущего действия (портал посреди ходьбы); камера доедет сама
func set_level(level: float) -> void:
	if not _levels.is_empty():
		_levels[-1] = level

# Крупность, к которой камера сейчас идёт: кадр на несколько точек или план текущего действия
func _zoom_goal() -> float:
	if _frame_zoom > 0.0:
		return _frame_zoom
	return fit_zoom() * (_levels.back() if not _levels.is_empty() else TURN_ZOOM)

# Куда встаёт середина кадра во время хода: на событие, если его ведут, иначе герой на своей линии (на ходьбе — с запасом вперёд)
func _turn_center(zoom: float) -> Vector2:
	if lead_point != null:
		return clamped_center(lead_point, zone_rect(ZONE_ALL), zoom)
	return _hero_center(board.players[turn_zoom_focus.back()].token.sprite.global_position + _ahead, zoom, _levels.back() if not _levels.is_empty() else TURN_ZOOM)

# Повести камеру за событием: выстрел, чудище. null — вернуть её герою
func lead_to(pos: Variant, speed: float = CAM_LEAD_SPEED) -> void:
	lead_point = pos
	_lead_speed = speed

# Дождаться, пока камера доедет до цели слежения (не дольше limit секунд)
func settle(limit: float = 0.8) -> void:
	var t: float = 0.0
	while t < limit and turn_follow_on and board.is_inside_tree():
		if board.camera.position.distance_to(_turn_center(board.camera.zoom.x)) < 12.0 \
				and absf(log(_zoom_goal() / board.camera.zoom.x)) < 0.04:
			return
		await board.get_tree().process_frame
		t += board.get_process_delta_time()

func end_turn_zoom() -> void:
	lead_point = null
	turn_zoom_depth = maxi(0, turn_zoom_depth - 1)
	if not turn_zoom_focus.is_empty():
		turn_zoom_focus.pop_back()
	if not _levels.is_empty():
		_levels.pop_back()
	_frame_zoom = 0.0
	if turn_zoom_depth > 0 or not turn_zoom_active:
		return
	if not board._follow_enabled() or board._fast_mode():
		reset_turn_zoom(true)
		if _tween != null and _tween.is_valid():
			await _tween.finished
		return
	_release()
	view_mode = ZONE_HERO
	_home_in = HOLD

func _release() -> void:
	turn_zoom_active = false
	turn_follow_on = false
	_frame_zoom = 0.0
	_ahead = Vector2.ZERO
	if board.hud != null:
		board.hud.set_zoom_visible(true)

# Прервать приближение: к покою, а если слежение выключено — на вид до хода. animate = false — сразу (новая партия, загрузка)
func reset_turn_zoom(animate: bool) -> void:
	var was_active: bool = turn_zoom_active or _home_in > 0.0
	_release()
	_home_in = 0.0
	var saved: Dictionary = _turn_saved_view
	_turn_saved_view = {}
	if not was_active or board.players.size() < 2 or board.camera == null:
		return
	var duration: float = HOME_TIME if animate and not board._fast_mode() else 0.0
	var mode: String = saved.get("mode", ZONE_ALL)
	if board._follow_enabled() or mode == ZONE_HERO:
		go_home(duration)
	elif mode == ZONE_FREE:
		move_to(saved["pos"], saved["zoom"], duration)
		view_mode = ZONE_FREE
	else:
		view_zone(mode, Vector2.INF, duration)

# Камера плавно едет за героем, пока идёт ход (вызывается каждый кадр)
func update_turn_follow(delta: float) -> void:
	if _home_in > 0.0 and (_home_now or board.commands_running <= 0):
		_home_in -= delta
		if _home_in <= 0.0 and board.players.size() == 2:
			go_home()
	if not turn_follow_on or turn_zoom_focus.is_empty() or board.camera == null or board.players.size() < 2:
		return
	var z: Vector2 = _smooth(log(board.camera.zoom.x), log(_zoom_goal()), _speed.z, ZOOM_SPEED, delta)
	board.camera.zoom = Vector2.ONE * exp(z.x)
	_look_ahead(delta)
	var target: Vector2 = _turn_center(board.camera.zoom.x)
	var w: float = (TURN_FOLLOW_SPEED if lead_point == null else _lead_speed) * 1.4
	var x: Vector2 = _smooth(board.camera.position.x, target.x, _speed.x, w, delta)
	var y: Vector2 = _smooth(board.camera.position.y, target.y, _speed.y, w, delta)
	board.camera.position = Vector2(x.x, y.x)
	_speed = Vector3(x.y, y.y, z.y)

# Герой идёт — камера смотрит туда, где он скоро будет: впереди видно больше, чем позади. Рывок (телепорт) ходьбой не считается
func _look_ahead(delta: float) -> void:
	var now: Vector2 = board.players[turn_zoom_focus.back()].token.sprite.global_position
	var speed: Vector2 = (now - _hero_was) / maxf(delta, 0.001) if _hero_was != Vector2.INF else Vector2.ZERO
	_hero_was = now
	if speed.length() > 1500.0 or lead_point != null:
		speed = Vector2.ZERO
	_ahead = _ahead.lerp((speed * LEAD_SECONDS).limit_length(LEAD_MAX), 1.0 - exp(-8.0 * delta))

# Плавный ход к цели без рывка на старте и без перелёта (пружина с критическим затуханием): возвращает (место, скорость)
static func _smooth(from: float, to: float, speed: float, w: float, delta: float) -> Vector2:
	var gap: float = from - to
	var k: float = (speed + w * gap) * delta
	var fade: float = exp(-w * delta)
	return Vector2(to + (gap + k) * fade, (speed - w * k) * fade)

func on_board_resized() -> void:
	if turn_zoom_active: # идёт показ: кадр поправит слежение
		return
	if view_mode == ZONE_FREE:
		move_to(clamped_center(board.camera.position, zone_rect(ZONE_ALL), board.camera.zoom.x), board.camera.zoom.x, 0.0)
	elif board.players.size() == 2:
		view_zone(view_mode, Vector2.INF, 0.0)
	else:
		move_to(whole_center(), fit_zoom(), 0.0)

func zoom_by(factor: float) -> void:
	if board._intro_active or turn_zoom_active:
		return
	_home_in = 0.0
	var z: float = clampf(board.camera.zoom.x * factor, fit_zoom(), fit_zoom() * MANUAL_ZOOM_MAX)
	move_to(clamped_center(board.camera.position, zone_rect(ZONE_ALL), z), z, 0.2)
	view_mode = ZONE_FREE
	update_view_buttons()

# Во время приближения отъехать так, чтобы все точки с героями попали в кадр; ближе плана текущего действия не подъезжать
func frame_points(points: Array) -> void:
	if not turn_zoom_active:
		return
	var box := Rect2(points[0], Vector2.ZERO)
	for pt in points:
		box = box.expand(pt)
	box = box.grow_individual(60.0, 125.0, 60.0, 50.0)
	var view := Vector2(board.board_viewport.size)
	lead_to(box.get_center())
	_frame_zoom = clampf(minf(view.x / box.size.x, view.y / box.size.y), fit_zoom(), fit_zoom() * (_levels.back() if not _levels.is_empty() else TURN_ZOOM))
	await settle(1.0)

# Короткая тряска камеры при ударе чудища
func shake(strength: float = 7.0) -> void:
	if board._fast_mode() or board.camera == null:
		return
	var tw := board.create_tween()
	for i in 5:
		tw.tween_property(board.camera, "offset", Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * (1.0 - i / 5.0), 0.04)
	tw.tween_property(board.camera, "offset", Vector2.ZERO, 0.04)

func zone_of(step: int) -> String:
	return ZONE_MOUNTAIN if step <= GameData.PORTAL_FROM else ZONE_DUNGEON

func zone_title(step: int) -> String:
	return I18n.t("zone.mountain") if step <= GameData.PORTAL_FROM else I18n.t("zone.dungeon")

func zone_rect(zone: String) -> Rect2:
	if zone == ZONE_MOUNTAIN:
		return Rect2(0, -HEAD_ROOM, WORLD_W, MOUNTAIN_H + START_OVERHANG + HEAD_ROOM)
	if zone == ZONE_DUNGEON:
		return Rect2(0, MOUNTAIN_H, WORLD_W, DUNGEON_H)
	return Rect2(0, -HEAD_ROOM, WORLD_W, TOTAL_H + HEAD_ROOM)

# Масштаб, при котором весь стол помещается в окно
func fit_zoom() -> float:
	var vs: Vector2 = Vector2(board.board_viewport.size) if board.board_viewport != null else board.get_viewport_rect().size
	var all_rect: Rect2 = zone_rect(ZONE_ALL)
	var pad: Vector2 = board.hud.view_insets()
	return minf(vs.x / all_rect.size.x, (vs.y - pad.x - pad.y) / all_rect.size.y)

# Середина поля «Весь стол» между верхними и нижними плашками
func whole_center() -> Vector2:
	return clamped_center(zone_rect(ZONE_ALL).get_center(), zone_rect(ZONE_ALL), fit_zoom())

# Центр камеры: следуем за точкой, но не выходим за границы зоны
func clamped_center(target: Vector2, rect: Rect2, zoom: float) -> Vector2:
	var half: Vector2 = Vector2(board.board_viewport.size) / zoom / 2.0
	var pad: Vector2 = board.hud.view_insets() / zoom # закрыто плашками сверху (x) и снизу (y): край поля встаёт под них, а не за них
	var c := Vector2.ZERO
	c.x = rect.get_center().x if rect.size.x <= half.x * 2.0 else clampf(target.x, rect.position.x + half.x, rect.end.x - half.x)
	var world: Rect2 = zone_rect(ZONE_ALL)
	# зона ниже окна — по центру; потом не показывать пустоту за краем поля
	for r in [rect, world]:
		var from: float = r.position.y + half.y - pad.x
		var to: float = r.end.y - half.y + pad.y
		if r == rect:
			c.y = (from + to) / 2.0 if from >= to else clampf(target.y, from, to)
		elif from < to:
			c.y = clampf(c.y, from, to)
	return c

# Камера сама едет к новому виду (подъезд к герою, возврат)
func is_flying() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()

func move_to(pos: Vector2, zoom: float, duration: float = 0.9) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if duration <= 0.0 or board._fast_mode():
		board.camera.position = pos
		board.camera.zoom = Vector2(zoom, zoom)
		return
	_tween = board.create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(board.camera, "position", pos, duration)
	_tween.tween_property(board.camera, "zoom", Vector2(zoom, zoom), duration)

# Показать зону поля. Точка фокуса по умолчанию — активный игрок, если он в этой зоне.
func view_zone(zone: String, focus: Vector2 = Vector2.INF, duration: float = 0.7) -> void:
	if board.players.is_empty():
		return
	_home_in = 0.0
	if zone == ZONE_HERO:
		go_home(duration)
		return
	view_mode = zone
	update_view_buttons()
	if zone == ZONE_ALL:
		move_to(whole_center(), fit_zoom(), duration)
		return
	if focus == Vector2.INF:
		focus = zone_rect(zone).get_center()
		for idx in [board.current_turn, 1 - board.current_turn]:
			var q: PlayerState = board.players[idx]
			if zone_of(q.step) == zone:
				focus = q.token.route[q.step]
				break
	var zoom: float = fit_zoom() * board.picker.ZONE_ZOOM
	move_to(clamped_center(focus, zone_rect(zone), zoom), zoom, duration)

# Камера едет за ходящим героем, если игрок не выбрал «Весь стол»
func follow_move(p: PlayerState, to_step: int) -> void:
	if turn_zoom_active:
		return # камера уже следит за героем (_update_turn_follow)
	if view_mode != ZONE_HERO or not board._follow_enabled():
		return
	move_to(_hero_center(p.token.route[to_step], fit_zoom() * HOME_ZOOM, HOME_ZOOM), fit_zoom() * HOME_ZOOM, 0.35)

func update_view_buttons() -> void:
	board.hud.set_whole_map(view_mode == ZONE_ALL)
	for zone in view_buttons.keys():
		view_buttons[zone].button_pressed = (zone == view_mode)

# Кнопки обзора видны только в окне выбора клетки; в обычной игре — «+»/«−», перетаскивание и Tab
func refresh_view_ui() -> void:
	view_menu.visible = board.is_modal_open and board.picker.modal_picks_cells
	place_view_ui()

# Кнопки обзора стоят наверху, под вырезом экрана
func place_view_ui() -> void:
	if view_menu == null or board.modal.peek_back_button == null:
		return
	var screen: Vector2 = board.get_viewport_rect().size
	var safe: Vector4 = UITheme.safe_insets(board)
	view_menu.position = Vector2(safe.x + 20.0, safe.y + VIEW_GAP)
	view_menu.size = Vector2(screen.x - safe.x - safe.z - 40.0, board.hud_setup.VIEW_HEIGHT)
	board.modal.peek_back_button.position = Vector2((screen.x - 600.0) / 2.0, safe.y + board.hud_setup.VIEW_HEIGHT + VIEW_GAP * 4.0)

func on_view_button_pressed(zone: String) -> void:
	if board.is_modal_open and not board.picker.modal_picks_cells:
		return
	view_zone(zone)
	board.modal.peek()

# Кнопка «вся карта»: вид целиком и обратно к герою
func toggle_whole() -> void:
	if board._intro_active or turn_zoom_active or board.players.size() < 2 \
			or (board.is_modal_open and not (board.picker.modal_picks_cells or board.roll_stop.is_open)):
		return
	view_zone(ZONE_HERO if view_mode == ZONE_ALL else ZONE_ALL, Vector2.INF, HOME_TIME)

func cycle_view() -> void:
	if board.is_modal_open and not board.picker.modal_picks_cells:
		return
	if turn_zoom_active:
		return
	var order: Array = [ZONE_HERO, ZONE_ALL, ZONE_MOUNTAIN, ZONE_DUNGEON]
	view_zone(order[(order.find(view_mode) + 1) % order.size()])
	board.modal.peek()

# Свободное перетаскивание камеры мышкой/пальцем в пределах поля
func on_map_input(event: InputEvent) -> void:
	if board._intro_active or board.camera == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position
			if touches.size() == 2:
				_pinch_start()
		else:
			touches.erase(event.index)
			if touches.size() < 2:
				pinch_dist = 0.0
		return
	if event is InputEventScreenDrag:
		touches[event.index] = event.position
		if touches.size() == 2 and pinch_dist > 10.0:
			_pinch_update()
		return
	if touches.size() >= 2 and (event is InputEventMouseButton or event is InputEventMouseMotion):
		return # эмулированная мышь не мешает жесту двумя пальцами
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_pos = event.position
			_press_moved = false
		elif not _press_moved and event.position.distance_to(_press_pos) < TAP_SLOP:
			if board.picker.choice.is_empty():
				board.cell_hints.try_tap(event.position)
			else:
				board.picker.try_pick(event.position)
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if event.position.distance_to(_press_pos) >= TAP_SLOP:
			_press_moved = true
		if turn_zoom_active:
			return # пока идёт ход, ручной сдвиг камеры заблокирован
		_home_in = 0.0
		if _tween != null and _tween.is_valid():
			_tween.kill()
		var z: float = board.camera.zoom.x
		board.camera.position = clamped_center(board.camera.position - event.relative / z, zone_rect(ZONE_ALL), z)
		if view_mode != ZONE_FREE:
			view_mode = ZONE_FREE
			update_view_buttons()

func _pinch_points() -> Array:
	var pts: Array = touches.values()
	return [pts[0].distance_to(pts[1]), (pts[0] + pts[1]) / 2.0]

func _pinch_start() -> void:
	var pp: Array = _pinch_points()
	pinch_dist = pp[0]
	_pinch_mid = pp[1]
	_dragging = false
	_press_moved = true # отпускание пальцев после жеста — не тап по клетке

func _pinch_update() -> void:
	if turn_zoom_active:
		return
	_home_in = 0.0
	var pp: Array = _pinch_points()
	var d: float = pp[0]
	var mid: Vector2 = pp[1]
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var z0: float = board.camera.zoom.x
	var z: float = clampf(z0 * d / pinch_dist, fit_zoom(), fit_zoom() * MANUAL_ZOOM_MAX)
	var pos: Vector2 = board.camera.position - (mid - _pinch_mid) / z0
	board.camera.zoom = Vector2(z, z)
	board.camera.position = clamped_center(pos, zone_rect(ZONE_ALL), z)
	pinch_dist = d
	_pinch_mid = mid
	_press_moved = true
	if view_mode != ZONE_FREE:
		view_mode = ZONE_FREE
		update_view_buttons()
