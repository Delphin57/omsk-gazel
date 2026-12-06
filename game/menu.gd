extends CanvasLayer

signal resume_requested

const OSD_FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")
const MENU_SCENE := "res://game/menu.tscn"
const RACE_SCENE := "res://game/main.tscn"

const INK := Color("0c1010")
const PAPER := Color.WHITE
const FRAME := Color("626c65")
const AMBER := Color("ffae00")

@export var for_pause := false

var _actions: VBoxContainer
var _settings: VBoxContainer
var _primary: Button
var _settings_button: Button
var _volume: HSlider
var _look: HSlider
var _volume_value: Label
var _look_value: Label


func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.0, 0.0, 0.0, 0.67) if for_pause else Color.BLACK
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.theme = _menu_theme()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_actions = _column(center)
	if for_pause:
		_heading(_actions, "ПАУЗА")
	_primary = _button(_actions, "Продолжить" if for_pause else "Играть", _on_primary)
	_settings_button = _button(_actions, "Настройки", _open_settings)
	_button(_actions, "Выход", _leave)
	_build_settings(center)
	_settings.hide()
	if for_pause:
		hide()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_primary.grab_focus()


func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if _settings.visible:
		get_viewport().set_input_as_handled()
		_close_settings()
	elif for_pause:
		get_viewport().set_input_as_handled()
		resume_requested.emit()


func open_pause() -> void:
	show()
	_settings.hide()
	_actions.show()
	_primary.grab_focus()


func _on_primary() -> void:
	if for_pause:
		resume_requested.emit()
	else:
		get_tree().change_scene_to_file(RACE_SCENE)


func _leave() -> void:
	GameSettings.save()
	if for_pause:
		get_tree().paused = false
		get_tree().change_scene_to_file(MENU_SCENE)
	else:
		get_tree().quit()


func _open_settings() -> void:
	_volume.set_value_no_signal(GameSettings.volume * 100.0)
	_look.set_value_no_signal(GameSettings.look_multiplier * 100.0)
	_volume_value.text = "%d%%" % roundi(_volume.value)
	_look_value.text = "%d%%" % roundi(_look.value)
	_actions.hide()
	_settings.show()
	_volume.grab_focus()


func _close_settings() -> void:
	GameSettings.save()
	_settings.hide()
	_actions.show()
	_settings_button.grab_focus()


func _build_settings(center: CenterContainer) -> void:
	_settings = _column(center)
	_heading(_settings, "НАСТРОЙКИ")
	_volume_value = _setting_label("Громкость")
	_volume = _slider(0.0, 100.0, _change_volume)
	_look_value = _setting_label("Скорость поворота камеры")
	_look = _slider(GameSettings.LOOK_MIN * 100.0, GameSettings.LOOK_MAX * 100.0, _change_look)
	_button(_settings, "Назад", _close_settings)


func _change_volume(value: float) -> void:
	GameSettings.set_volume(value / 100.0)
	_volume_value.text = "%d%%" % roundi(value)


func _change_look(value: float) -> void:
	GameSettings.set_look_multiplier(value / 100.0)
	_look_value.text = "%d%%" % roundi(value)


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 408
	column.add_theme_constant_override("separation", 14)
	parent.add_child(column)
	return column


func _heading(parent: Control, text_value: String) -> void:
	var heading := Label.new()
	heading.text = text_value
	heading.add_theme_font_size_override("font_size", 34)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.custom_minimum_size.y = 56
	parent.add_child(heading)


func _button(parent: Control, text_value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size.y = 54
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _setting_label(text_value: String) -> Label:
	var row := HBoxContainer.new()
	var title := Label.new()
	title.text = text_value
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var value := Label.new()
	value.add_theme_font_size_override("font_size", 20)
	value.add_theme_color_override("font_color", AMBER)
	row.add_child(value)
	_settings.add_child(row)
	return value


func _slider(minimum: float, maximum: float, action: Callable) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 1.0
	slider.custom_minimum_size.y = 28
	slider.value_changed.connect(action)
	_settings.add_child(slider)
	return slider


func _menu_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = OSD_FONT
	theme.default_font_size = 24
	theme.set_color("font_color", "Label", PAPER)
	theme.set_color("font_color", "Button", PAPER)
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Button", AMBER)
	theme.set_stylebox("normal", "Button", _box(INK, FRAME))
	theme.set_stylebox("hover", "Button", _box(Color("222823"), AMBER))
	theme.set_stylebox("pressed", "Button", _box(Color("2d3025"), AMBER))
	var focus := _box(Color.TRANSPARENT, AMBER)
	focus.draw_center = false
	theme.set_stylebox("focus", "Button", focus)
	theme.set_stylebox("slider", "HSlider", _box(Color("1c2221"), FRAME, 8.0))
	var fill := _box(Color("997d4a"), Color("997d4a"), 8.0)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var handle := Image.create_empty(12, 22, false, Image.FORMAT_RGBA8)
	handle.fill(PAPER)
	theme.set_icon("grabber", "HSlider", ImageTexture.create_from_image(handle))
	handle.fill(AMBER)
	theme.set_icon("grabber_highlight", "HSlider", ImageTexture.create_from_image(handle))
	return theme


func _box(fill: Color, outline: Color, height: float = 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(1)
	style.content_margin_top = height * 0.5
	style.content_margin_bottom = height * 0.5
	return style
