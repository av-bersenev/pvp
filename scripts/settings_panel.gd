class_name SettingsPanel
extends ColorRect
# Окно настроек: скорость анимаций, автоследование камеры, удаление сохранения.
# Значения хранит и сохраняет менеджер сессии (autoload GameSession).

signal closed

var in_game: bool = false # в партии кнопка удаления сохранения скрыта
var _session: Node
var _speed_buttons: Array[Button] = []
var _volume_buttons: Array[Button] = []
const VOLUMES: Array[float] = [0.0, 0.5, 1.0]
var _follow_button: Button
var _onboarding_button: Button
var _limit_buttons: Array[Button] = []
var _delete_button: Button
var _language_buttons: Dictionary = {} # "ru" / "en" -> Button

func _init() -> void:
	color = UITheme.SHADE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_session = get_node_or_null("/root/GameSession")
	if _session != null:
		_session.language_changed.connect(_on_language_changed)
	_build()

func _exit_tree() -> void:
	if _session != null and _session.language_changed.is_connected(_on_language_changed):
		_session.language_changed.disconnect(_on_language_changed)

func _set_language(lang: String) -> void:
	if _session != null:
		_session.set_language(lang)

# Смена языка: окно собирается заново, подписи сразу на новом языке
func _on_language_changed(_lang: String) -> void:
	_language_buttons.clear()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_build()

func _build() -> void:
	_speed_buttons.clear()
	_limit_buttons.clear()
	_volume_buttons.clear()
	_delete_button = null
	var vb: VBoxContainer = UITheme.make_window(self, Vector2(960, 1500))
	vb.add_child(UITheme.make_title(I18n.t("menu.settings")))
	vb.add_child(UITheme.make_label(I18n.t("settings.speed"), 28, UITheme.PARCHMENT))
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
	vb.add_child(UITheme.make_label(I18n.t("settings.sound"), 28, UITheme.PARCHMENT))
	var volumes := HBoxContainer.new()
	volumes.add_theme_constant_override("separation", 12)
	vb.add_child(volumes)
	for level in VOLUMES:
		var b := UITheme.make_button(I18n.t("settings.off") if level == 0.0 else "%d%%" % int(level * 100), "view", 32)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_volume.bind(level))
		volumes.add_child(b)
		_volume_buttons.append(b)
	vb.add_child(UITheme.make_label(I18n.t("settings.limit"), 28, UITheme.PARCHMENT))
	var limits := HBoxContainer.new()
	limits.add_theme_constant_override("separation", 12)
	vb.add_child(limits)
	for sec in [0, 30, 45, 60]:
		var b := UITheme.make_button(I18n.t("settings.off") if sec == 0 else I18n.t("settings.seconds") % sec, "view", 32)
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
	vb.add_child(UITheme.make_label(I18n.t("settings.language"), 28, UITheme.PARCHMENT))
	var languages := HBoxContainer.new()
	languages.add_theme_constant_override("separation", 12)
	vb.add_child(languages)
	for pair in [["ru", "Русский"], ["en", "English"]]: # названия языков всегда на самих языках
		var b := UITheme.make_button(pair[1], "view", 32)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_language.bind(pair[0]))
		languages.add_child(b)
		_language_buttons[pair[0]] = b
	if not in_game:
		_delete_button = UITheme.make_button(I18n.t("settings.delete"), "stone", 30)
		_delete_button.pressed.connect(_delete_save)
		vb.add_child(_delete_button)
	var close := UITheme.make_button(I18n.t("ui.close"), "gold", 32)
	close.pressed.connect(func(): closed.emit())
	vb.add_child(close)
	_refresh()

func _speed() -> float:
	return _session.anim_speed if _session != null else 1.0

func _refresh() -> void:
	for lang in _language_buttons:
		_language_buttons[lang].button_pressed = I18n.locale() == lang
	_speed_buttons[0].button_pressed = _speed() < 2.0
	_speed_buttons[1].button_pressed = _speed() >= 2.0
	var volume: float = _session.sound_volume if _session != null else 1.0
	for i in _volume_buttons.size():
		_volume_buttons[i].button_pressed = is_equal_approx(VOLUMES[i], volume)
	var limit: int = _session.turn_time_limit if _session != null else 45
	for i in _limit_buttons.size():
		_limit_buttons[i].button_pressed = [0, 30, 45, 60][i] == limit
	var follow: bool = _session.camera_follow if _session != null else true
	_follow_button.text = I18n.t("settings.follow") % (I18n.t("settings.on_word") if follow else I18n.t("settings.off_word"))
	var done: bool = _session.onboarding_done if _session != null else false
	_onboarding_button.text = I18n.t("settings.hints") % (I18n.t("settings.off_word") if done else I18n.t("settings.on_word"))
	if _delete_button != null:
		_delete_button.disabled = not SaveManager.exists()

func _set_speed(sp: float) -> void:
	if _session != null:
		_session.anim_speed = sp
		_session.save_settings()
		_session.apply_speed()
	_refresh()

func _set_volume(level: float) -> void:
	if _session != null:
		_session.sound_volume = level
		_session.save_settings()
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
	if await UITheme.confirm(self, I18n.t("settings.delete_title"), I18n.t("settings.delete_text"), I18n.t("settings.delete_yes"), I18n.t("ui.cancel")):
		SaveManager.delete()
	_refresh()
