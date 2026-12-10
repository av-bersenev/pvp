class_name SettingsPanel
extends ColorRect
# Окно настроек: скорость анимаций, автоследование камеры, удаление сохранения.
# Значения хранит и сохраняет менеджер сессии (autoload GameSession).

signal closed

var in_game: bool = false # в партии кнопка удаления сохранения скрыта
var _session: Node
var _speed_buttons: Array[Button] = []
var _follow_button: Button
var _onboarding_button: Button
var _limit_buttons: Array[Button] = []
var _delete_button: Button

func _init() -> void:
	color = UITheme.SHADE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_session = get_node_or_null("/root/GameSession")
	var vb: VBoxContainer = UITheme.make_window(self, Vector2(960, 1500))
	vb.add_child(UITheme.make_title("Настройки"))
	vb.add_child(UITheme.make_label("Скорость анимаций", 28, UITheme.PARCHMENT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	for sp in [1.0, 2.0]:
		var b := UITheme.make_button("%dx" % int(sp), "view", 32)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_speed.bind(sp))
		row.add_child(b)
		_speed_buttons.append(b)
	vb.add_child(UITheme.make_label("Лимит времени на ход", 28, UITheme.PARCHMENT))
	var limits := HBoxContainer.new()
	limits.add_theme_constant_override("separation", 12)
	vb.add_child(limits)
	for sec in [0, 30, 45, 60]:
		var b := UITheme.make_button("Выкл" if sec == 0 else "%dс" % sec, "view", 32)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_limit.bind(sec))
		limits.add_child(b)
		_limit_buttons.append(b)
	_follow_button = UITheme.make_button("", "stone", 30)
	_follow_button.pressed.connect(_toggle_follow)
	vb.add_child(_follow_button)
	_onboarding_button = UITheme.make_button("", "stone", 30)
	_onboarding_button.pressed.connect(_toggle_onboarding)
	vb.add_child(_onboarding_button)
	if not in_game:
		_delete_button = UITheme.make_button("Удалить сохранение", "stone", 30)
		_delete_button.pressed.connect(_delete_save)
		vb.add_child(_delete_button)
	var close := UITheme.make_button("Закрыть", "gold", 32)
	close.pressed.connect(func(): closed.emit())
	vb.add_child(close)
	_refresh()

func _speed() -> float:
	return _session.anim_speed if _session != null else 1.0

func _refresh() -> void:
	_speed_buttons[0].button_pressed = _speed() < 2.0
	_speed_buttons[1].button_pressed = _speed() >= 2.0
	var limit: int = _session.turn_time_limit if _session != null else 45
	for i in _limit_buttons.size():
		_limit_buttons[i].button_pressed = [0, 30, 45, 60][i] == limit
	var follow: bool = _session.camera_follow if _session != null else true
	_follow_button.text = "Камера следует за героем: %s" % ("вкл." if follow else "выкл.")
	var done: bool = _session.onboarding_done if _session != null else false
	_onboarding_button.text = "Подсказки для новичков: %s" % ("выкл." if done else "вкл.")
	if _delete_button != null:
		_delete_button.disabled = not SaveManager.exists()

func _set_speed(sp: float) -> void:
	if _session != null:
		_session.anim_speed = sp
		_session.save_settings()
		_session.apply_speed()
	_refresh()

func _set_limit(sec: int) -> void:
	if _session != null:
		_session.turn_time_limit = sec
		_session.save_settings()
	_refresh()

func _toggle_follow() -> void:
	if _session != null:
		_session.camera_follow = not _session.camera_follow
		_session.save_settings()
	_refresh()

func _toggle_onboarding() -> void:
	if _session != null:
		_session.onboarding_done = not _session.onboarding_done
		_session.save_settings()
	_refresh()

func _delete_save() -> void:
	if await UITheme.confirm(self, "Удалить сохранение?", "Сохранённая партия будет потеряна без возможности восстановления.", "Удалить", "Отмена"):
		SaveManager.delete()
	_refresh()
