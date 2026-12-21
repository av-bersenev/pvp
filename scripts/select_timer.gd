class_name SelectTimer
extends VBoxContainer
# Остаток времени на выбор внутри полноэкранных экранов драфта (герой, артефакт): подпись и полоска.
# Обычное окно показывает то же в _modal_timer_box, но экран выбора закрывает его целиком.
# Время считает игра (GameBoard._refresh_modal_timer), здесь только рисуется.

var _label: Label
var _bar: ColorRect

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_theme_constant_override("separation", 4)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", UITheme.bold_font())
	_label.add_theme_font_size_override("font_size", 30)
	_label.add_theme_color_override("font_outline_color", UITheme.OUTLINE)
	_label.add_theme_constant_override("outline_size", 8)
	add_child(_label)
	var track := Control.new()
	track.custom_minimum_size = Vector2(0, 8)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(track)
	_bar = ColorRect.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

# text — «Время на выбор: 0:45», fraction — сколько осталось (0..1), alarm — последние секунды (красным)
func show_time(text: String, fraction: float, alarm: bool) -> void:
	visible = true
	_label.text = text
	_label.add_theme_color_override("font_color", Color("#FF5040") if alarm else Color("#F9D87E"))
	_bar.color = Color("#E5372A") if alarm else Color("#E6B34A")
	_bar.anchor_right = clampf(fraction, 0.0, 1.0)

func hide_time() -> void:
	visible = false
