extends CanvasLayer

const OSD_FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")
const RankReveal = preload("res://game/rank_reveal.gd")
const RANKS := ["D", "C", "B", "A", "S"]

const PAPER := Color("e9e9d8")
const MUTED := Color("a5aea2")
const AMBER := Color("ffce79")
const TRACK := Color("414b49")
const HINT_BOUNDS := Rect2(-474, 22, 450, 106)

var _root := Control.new()
var _score: Label
var _passengers: Label
var _score_changes := VBoxContainer.new()
var _race_clock: Label
var _intro_fade: ColorRect
var _intro_title: Label
var _intro_hint: Label
var _cabin_hint: Label
var _countdown: Label
var _shake_time := 0.0
var _hint_shaking := false
var _results: Panel
var _result_title: Label
var _result_player_points: Label
var _result_player_time: Label
var _result_rival_points: Label
var _result_rival_status: Label
var _result_rank: Label
var _result_delivered: Label
var _rank_reveal := RankReveal.new()


func _ready() -> void:
	_root.name = "Instruments"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_header()
	_build_race_panels()
	_build_intro()


func _process(delta: float) -> void:
	if _hint_shaking:
		_shake_time += delta
		var offset := roundf(sin(_shake_time * 68.0) * 4.0)
		_intro_hint.offset_left = HINT_BOUNDS.position.x + offset
		_intro_hint.offset_right = HINT_BOUNDS.end.x + offset
		_intro_hint.offset_top = HINT_BOUNDS.position.y + roundf(cos(_shake_time * 93.0) * 3.0)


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


func show_intro_prompt(value: String, shake: bool = false) -> void:
	_intro_hint.text = value
	_intro_hint.visible = not value.is_empty()
	_hint_shaking = shake
	_shake_time = 0.0
	_intro_hint.offset_left = HINT_BOUNDS.position.x
	_intro_hint.offset_right = HINT_BOUNDS.end.x
	_intro_hint.offset_top = HINT_BOUNDS.position.y
	_intro_hint.add_theme_font_size_override("font_size", 31 if shake else 22)


func show_countdown(count: int) -> void:
	_countdown.text = str(count)
	_countdown.visible = count > 0


func show_cabin_prompt(value: String, camera: Camera3D = null, anchor: Vector3 = Vector3.ZERO) -> void:
	_cabin_hint.hide()
	if value.is_empty() or camera == null or camera.is_position_behind(anchor):
		return
	var projected := camera.unproject_position(anchor)
	var viewport_size := get_viewport().get_visible_rect().size
	if not Rect2(Vector2.ZERO, viewport_size).has_point(projected):
		return
	_cabin_hint.text = value
	var point := projected / viewport_size * _root.size
	var offset := Vector2(_cabin_hint.size.x * 0.5, _cabin_hint.size.y + 12.0)
	_cabin_hint.position = (point - offset).clamp(Vector2(12, 12), _root.size - _cabin_hint.size - Vector2(12, 12))
	_cabin_hint.show()


func show_finish(score: int, elapsed: float, rival_score: int, rival_time: float, delivered: int) -> void:
	var first_show := not _results.visible
	_results.show()
	_result_player_points.text = "%d очк." % score
	_result_player_time.text = _format_time(elapsed)
	_result_rival_points.text = "%d очк." % rival_score
	_result_rival_status.text = "В пути" if rival_time < 0.0 else _format_time(rival_time)
	_result_title.text = "ПЕРВЫЙ" if rival_time < 0.0 or elapsed < rival_time else "ВТОРОЙ"
	var rank := rank_for_score(score)
	_result_rank.text = "РАНГ " + rank
	if first_show:
		_rank_reveal.reveal(_result_rank, RANKS.find(rank))
	_result_delivered.text = "ДОВЕЗЛИ %d ПАСС." % delivered


static func rank_for_score(score: int) -> String:
	if score >= 200:
		return "S"
	if score >= 150:
		return "A"
	if score >= 90:
		return "B"
	return "C" if score >= 40 else "D"


func _format_time(seconds: float) -> String:
	var tenths := roundi(seconds * 10.0)
	return "%02d:%02d.%d" % [floori(tenths / 600.0), floori(tenths / 10.0) % 60, tenths % 10]


func update_driver(score: int, passengers: int, capacity: int) -> void:
	_score.text = str(score)
	_passengers.text = "%d/%d" % [passengers, capacity]


func show_score_change(points: int) -> void:
	if points == 0:
		return
	var color := Color("a8f7b3") if points > 0 else Color("ffa5a5")
	var popup := _label(_score_changes, "%+d" % points, Rect2(), 30, color)
	popup.add_theme_constant_override("outline_size", 5)
	popup.add_theme_color_override("font_outline_color", Color("171b1b"))
	_score_changes.move_child(popup, 0)
	var tween := popup.create_tween()
	tween.tween_interval(0.86)
	tween.tween_property(popup, "modulate:a", 0.0, 0.47)
	tween.tween_callback(popup.queue_free)


func _build_header() -> void:
	_race_clock = _label(_root, "", Rect2(-150, 15, 300, 58), 48, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_race_clock.anchor_left = 0.5
	_race_clock.anchor_right = 0.5
	_race_clock.offset_left = -150
	_race_clock.offset_right = 150
	_race_clock.add_theme_constant_override("outline_size", 4)
	_race_clock.add_theme_color_override("font_outline_color", Color("171b1b"))

	var manifest := _panel(Vector2.ZERO, Rect2(20, 22, 194, 70))
	_label(manifest, "СЧЁТ", Rect2(13, 9, 74, 16), 14, MUTED)
	_label(manifest, "В САЛОНЕ", Rect2(100, 9, 83, 16), 14, MUTED)
	_bar(manifest, Rect2(88, 10, 1, 50), TRACK)
	_score = _label(manifest, "", Rect2(13, 26, 73, 33), 28, PAPER)
	_passengers = _label(manifest, "", Rect2(100, 26, 83, 33), 25, PAPER)
	_score_changes.name = "ScoreChanges"
	_score_changes.position = Vector2(32, 99)
	_score_changes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_score_changes)


func _build_race_panels() -> void:
	_results = _panel(Vector2(0.5, 0.5), Rect2(-244, -163, 488, 326))
	_results.z_index = 2
	_label(_results, "ИТОГ ЗАЕЗДА", Rect2(24, 17, 440, 26), 16, AMBER)
	_result_title = _label(_results, "", Rect2(24, 46, 440, 48), 32, PAPER)
	_bar(_results, Rect2(24, 106, 440, 1), TRACK)
	_label(_results, "СЧЁТ", Rect2(174, 121, 130, 21), 15, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(_results, "ВРЕМЯ", Rect2(324, 121, 140, 21), 15, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(_results, "Вы", Rect2(24, 146, 136, 35), 23, PAPER)
	_label(_results, "Соперник", Rect2(24, 187, 136, 35), 23, MUTED)
	_result_player_points = _label(_results, "", Rect2(174, 146, 130, 35), 23, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	_result_player_time = _label(_results, "", Rect2(324, 146, 140, 35), 23, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	_result_rival_points = _label(_results, "", Rect2(174, 187, 130, 35), 23, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_result_rival_status = _label(_results, "", Rect2(324, 187, 140, 35), 17, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_rank_reveal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_results.add_child(_rank_reveal)
	_result_rank = _label(_results, "", Rect2(312, 49, 152, 40), 27, AMBER, HORIZONTAL_ALIGNMENT_RIGHT)
	_result_delivered = _label(_results, "", Rect2(24, 226, 440, 28), 21, PAPER)
	_label(_results, "R  -  Новый заезд", Rect2(24, 283, 440, 23), 16, MUTED)
	_results.hide()


func _build_intro() -> void:
	_intro_fade = _bar(_root, Rect2(), Color.BLACK)
	_intro_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro_fade.z_index = 1
	_countdown = _intro_label(Vector2(0.5, 0.0), Rect2(-90, 14, 180, 90), 78)
	_intro_hint = _intro_label(Vector2(1.0, 0.0), HINT_BOUNDS, 22)
	_intro_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_intro_hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_cabin_hint = _intro_label(Vector2.ZERO, Rect2(0, 0, 320, 58), 21)
	_cabin_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intro_title = _intro_label(Vector2(0.5, 0.5), Rect2(-590, -83, 1180, 166), 110)
	_intro_title.z_index = 2
	_intro_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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


func _panel(anchor: Vector2, bounds: Rect2) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(panel)
	panel.anchor_left = anchor.x
	panel.anchor_right = anchor.x
	panel.anchor_top = anchor.y
	panel.anchor_bottom = anchor.y
	panel.offset_left = bounds.position.x
	panel.offset_top = bounds.position.y
	panel.offset_right = bounds.end.x
	panel.offset_bottom = bounds.end.y
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.085, 0.085, 0.91)
	style.border_color = Color(0.53, 0.59, 0.55, 0.66)
	style.anti_aliasing = false
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_offset = Vector2(2, 2)
	style.shadow_size = 3
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
	return panel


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

