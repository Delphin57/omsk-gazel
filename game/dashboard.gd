extends CanvasLayer

const OSD_FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")
const RaceResults = preload("res://game/race_results.gd")

const PAPER := Color.WHITE

var _root := Control.new()
var _race_clock: Label
var _intro_fade: ColorRect
var _intro_title: Label
var _cabin_hint: Label
var _cabin_camera: Camera3D
var _cabin_anchor: Marker3D
var _countdown: Label
var _results := RaceResults.new()


func _ready() -> void:
	_root.name = "Instruments"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_header()
	_build_intro()
	_results.name = "RaceResults"
	_results.z_index = 3
	_root.add_child(_results)
	_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	_position_cabin_hint()


func update_race(elapsed: float, _rival_score: int) -> void:
	_race_clock.text = _format_time(elapsed)


func set_race_clock_visible(active: bool) -> void:
	_race_clock.visible = active


func set_intro_fade(alpha: float) -> void:
	_intro_fade.color.a = alpha
	_intro_fade.visible = alpha > 0.0


func show_intro_card(word: String, tint: Color = Color.WHITE) -> void:
	set_intro_fade(0.0 if word.is_empty() else 1.0)
	_intro_title.text = word
	_intro_title.modulate = tint
	_intro_title.visible = not word.is_empty()


func show_countdown(count: int) -> void:
	_countdown.text = str(count)
	_countdown.visible = count > 0


func show_cabin_prompt(value: String, camera: Camera3D = null, anchor: Marker3D = null) -> void:
	if _cabin_hint.text == value and _cabin_camera == camera and _cabin_anchor == anchor:
		return
	_cabin_hint.text = value
	_cabin_camera = camera
	_cabin_anchor = anchor
	_position_cabin_hint()


func _position_cabin_hint() -> void:
	if _cabin_hint.text.is_empty() or not is_instance_valid(_cabin_camera) or not is_instance_valid(_cabin_anchor):
		_cabin_hint.hide()
		return
	var anchor := _cabin_anchor.global_position
	var projected := _cabin_camera.unproject_position(anchor)
	var viewport_rect := get_viewport().get_visible_rect()
	_cabin_hint.visible = not _cabin_camera.is_position_behind(anchor) and viewport_rect.has_point(projected)
	if _cabin_hint.visible:
		var point := projected / viewport_rect.size * _root.size
		_cabin_hint.position = point - Vector2(_cabin_hint.size.x * 0.5, _cabin_hint.size.y + 12.0)


func show_finish(score: int, elapsed: float, rival_score: int, rival_time: float,
		delivered: int, cars_hit: int, horn_presses: int) -> void:
	if not _results.visible:
		var first := rival_time < 0.0 or elapsed < rival_time
		_results.begin(first, _format_time(elapsed), PackedInt32Array([cars_hit, delivered, horn_presses, score]),
			rank_for_score(score))
	_results.update_rival(rival_score, "В ПУТИ" if rival_time < 0.0 else _format_time(rival_time))


static func rank_for_score(score: int) -> String:
	if score >= 350:
		return "S"
	if score >= 250:
		return "A"
	if score >= 80:
		return "B"
	return "C" if score >= 40 else "D"


func _format_time(seconds: float) -> String:
	var tenths := roundi(seconds * 10.0)
	return "%02d:%02d.%d" % [floori(tenths / 600.0), floori(tenths / 10.0) % 60, tenths % 10]


func _build_header() -> void:
	_race_clock = _label(_root, "", Rect2(-150, 15, 300, 58), 48, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_race_clock.anchor_left = 0.5
	_race_clock.anchor_right = 0.5
	_race_clock.offset_left = -150
	_race_clock.offset_right = 150
	_race_clock.add_theme_constant_override("outline_size", 4)
	_race_clock.add_theme_color_override("font_outline_color", Color("171b1b"))

func _build_intro() -> void:
	_intro_fade = _bar(_root, Rect2(), Color.BLACK)
	_intro_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro_fade.z_index = 1
	_countdown = _intro_label(Vector2(0.5, 0.0), Rect2(-90, 14, 180, 90), 78)
	_cabin_hint = _intro_label(Vector2.ZERO, Rect2(0, 0, 420, 60), 21)
	_cabin_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intro_title = _intro_label(Vector2(0.5, 0.5), Rect2(-590, -83, 1180, 166), 110)
	_intro_title.z_index = 2
	set_intro_fade(0.0)


func _intro_label(anchor: Vector2, bounds: Rect2, font_size: int) -> Label:
	var label := _label(_root, "", bounds, font_size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	label.set_anchor(SIDE_LEFT, anchor.x, true)
	label.set_anchor(SIDE_RIGHT, anchor.x, true)
	label.set_anchor(SIDE_TOP, anchor.y, true)
	label.set_anchor(SIDE_BOTTOM, anchor.y, true)
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color("171b1b"))
	label.hide()
	return label


func _label(
	parent: Control,
	value: String,
	bounds: Rect2,
	font_size: int,
	color: Color,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", OSD_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.text = value
	label.position = bounds.position
	label.size = bounds.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = alignment
	parent.add_child(label)
	return label


func _bar(parent: Control, bounds: Rect2, color: Color) -> ColorRect:
	var bar := ColorRect.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.position = bounds.position
	bar.size = bounds.size
	bar.color = color
	parent.add_child(bar)
	return bar

