extends Control

const FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

var text := ""
var tint := Color.WHITE
var _font_size := 24
var _alignment := HORIZONTAL_ALIGNMENT_LEFT
var _phase := 0.0
var _motion_time := 0.0
var _words := PackedStringArray()
var _widths := PackedFloat32Array()
var _width := 0.0
var _space := 0.0


func configure(value: String, font_size: int, color: Color, alignment: HorizontalAlignment, phase: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_size = font_size
	tint = color
	_alignment = alignment
	_phase = phase
	_space = FONT.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
	set_text(value)


func set_text(value: String) -> void:
	if text == value:
		return
	text = value
	accessibility_name = text
	_words = value.split(" ", false)
	_widths.resize(_words.size())
	_width = maxf(0.0, (_words.size() - 1) * _space)
	for index in _words.size():
		_widths[index] = FONT.get_string_size(_words[index], HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
		_width += _widths[index]
	queue_redraw()


func animate(time: float) -> void:
	_motion_time = time
	queue_redraw()


func _draw() -> void:
	var left := 0.0
	if _alignment == HORIZONTAL_ALIGNMENT_CENTER:
		left = (size.x - _width) * 0.5
	elif _alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		left = size.x - _width
	var baseline := FONT.get_ascent(_font_size) - FONT.get_height(_font_size) * 0.5
	for index in _words.size():
		var phase := _phase + index * 2.37
		var drift := Vector2(sin(_motion_time * 2.23 + phase) * 0.32, cos(_motion_time * 2.71 + phase) * 0.38)
		var center := Vector2(left + _widths[index] * 0.5, size.y * 0.5)
		draw_set_transform(center + drift, sin(_motion_time * 2.04 + phase) * 0.003)
		draw_string(FONT, Vector2(-_widths[index] * 0.5, baseline), _words[index],
			HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, tint)
		left += _widths[index] + _space
	draw_set_transform(Vector2.ZERO)
