extends CanvasLayer

const Road = preload("res://game/road.gd")
const OSD_FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

const PAPER := Color("e9e9d8")
const MUTED := Color("a5aea2")
const AMBER := Color("ffce79")
const MINT := Color("a9debc")
const ALERT := Color("ffab96")
const TRACK := Color("414b49")
const ROUTE_BAR_WIDTH := 386.0

var _root := Control.new()
var _timer: Label
var _phase: Label
var _destination: Label
var _status: Label
var _timer_bar: ColorRect
var _speed: Label
var _score: Label
var _passengers: Label
var _lane_marks: Array[ColorRect] = []
var _toast: Panel
var _toast_label: Label
var _toast_left := 0.0
var _capture: Panel
var _capture_label: Label
var _race_clock: Label
var _start: Panel
var _start_title: Label
var _start_hint: Label
var _results: Panel
var _result_title: Label
var _result_player_points: Label
var _result_player_time: Label


func _ready() -> void:
	_root.name = "Instruments"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_header()
	_build_footer()
	_build_race_panels()
	_capture = _panel(Vector2(0.5, 0.5), Rect2(-222, -44, 444, 88))
	_capture_label = _label(_capture, "", Rect2(12, 12, 420, 36), 25, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_label(_capture, "Esc освобождает курсор", Rect2(12, 51, 420, 23), 16, MUTED, HORIZONTAL_ALIGNMENT_CENTER)


func _process(delta: float) -> void:
	if _toast_left <= 0.0:
		return
	_toast_left -= delta
	if _toast_left <= 0.0:
		_toast.hide()


func update_distance(destination: String, distance: float, final_leg: bool, right_lane: bool, approach: float, leg_length: float) -> void:
	_timer.text = "%d м" % ceili(distance)
	_phase.text = "ФИНИШНАЯ ПРЯМАЯ" if final_leg else "СЛЕДУЮЩАЯ ОСТАНОВКА"
	_destination.text = destination
	var tint := PAPER
	if distance <= approach and not final_leg:
		tint = MINT if right_lane else AMBER
	_status.text = "Крайняя правая полоса у платформы"
	if final_leg:
		_status.text = "Пересеките финишную черту"
	elif distance <= approach:
		_status.text = "Готовы к остановке" if right_lane else "Перестройтесь в правый ряд"
	_timer.modulate = tint
	_timer_bar.color = tint
	_timer_bar.size.x = ROUTE_BAR_WIDTH * clampf(distance / leg_length, 0.0, 1.0)
	_status.modulate = tint if distance <= approach else MUTED


func update_stop(destination: String, remaining: float, duration: float) -> void:
	_timer.text = "0:%02d" % maxi(0, ceili(remaining - 0.00001))
	_phase.text = "СТОЯНКА"
	_destination.text = destination
	_timer.modulate = MINT
	_status.modulate = MINT
	_timer_bar.color = MINT
	_timer_bar.size.x = ROUTE_BAR_WIDTH * remaining / duration


func update_race(elapsed: float, _rival_score: int) -> void:
	_race_clock.text = _format_time(elapsed)


func show_start(challenge: bool, yellow: bool) -> void:
	_start.show()
	_start_title.text = "БУДЬ ПЕРВЫМ" if challenge else "СТАРТ МАРШРУТА"
	_start_hint.text = "Жёлтый  -  приготовьтесь" if yellow else "Красный  -  ждите зелёного"
	_start_hint.modulate = AMBER if yellow else ALERT


func show_go() -> void:
	_start_hint.text = "Зелёный  -  W, чтобы тронуться"
	_start_hint.modulate = MINT


func hide_start() -> void:
	_start.hide()


func show_finish(score: int, elapsed: float, rival_score: int, rival_time: float) -> void:
	_results.show()
	_toast.hide()
	_phase.text = "ФИНИШ"
	_timer.text = "0 м"
	_timer_bar.size.x = 0.0
	_status.text = "Заезд завершён"
	_speed.text = "00"
	_result_player_points.text = "%d очк." % score
	_result_player_time.text = _format_time(elapsed)
	_result_title.text = "МАРШРУТ ЗАВЕРШЁН"
	if rival_time < 0.0:
		return
	var player_tenths := roundi(elapsed * 10.0)
	var rival_tenths := roundi(rival_time * 10.0)
	if score == rival_score and player_tenths == rival_tenths:
		_result_title.text = "НИЧЬЯ"
	else:
		var player_won := score > rival_score or (score == rival_score and player_tenths < rival_tenths)
		_result_title.text = "ПОБЕДА" if player_won else "ПОРАЖЕНИЕ"


func _format_time(seconds: float) -> String:
	var tenths := roundi(seconds * 10.0)
	return "%02d:%02d.%d" % [floori(tenths / 600.0), floori(tenths / 10.0) % 60, tenths % 10]


func update_exchange(exited: int, exit_total: int, boarded: int, board_total: int, can_depart: bool) -> void:
	if can_depart:
		_status.text = "Обмен завершён  -  W для выезда"
	else:
		_status.text = "Вышли %d/%d     Вошли %d/%d" % [exited, exit_total, boarded, board_total]


func update_driver(speed: float, lane: int, score: int, passengers: int, capacity: int) -> void:
	_speed.text = "%02d" % roundi(speed * 3.6)
	_score.text = str(score)
	_passengers.text = "%d/%d" % [passengers, capacity]
	for index in _lane_marks.size():
		var inactive := Color("51665b") if index == Road.RIGHT_LANE else TRACK
		_lane_marks[index].color = AMBER if index == lane else inactive


func show_toast(message: String, tint: Color, duration: float = 1.65) -> void:
	_toast_label.text = message
	_toast_label.modulate = tint
	_toast_left = duration
	_toast.show()


func set_capture(active: bool, has_started: bool) -> void:
	_capture.visible = not active
	_capture_label.text = "Щёлкните, чтобы продолжить" if has_started else "Щёлкните, чтобы начать"


func _build_header() -> void:
	_race_clock = _label(_root, "", Rect2(-150, 15, 300, 58), 48, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_race_clock.anchor_left = 0.5
	_race_clock.anchor_right = 0.5
	_race_clock.offset_left = -150
	_race_clock.offset_right = 150
	_race_clock.add_theme_constant_override("outline_size", 4)
	_race_clock.add_theme_color_override("font_outline_color", Color("171b1b"))

	var route := _panel(Vector2(1, 0), Rect2(-438, 22, 418, 99))
	_phase = _label(route, "", Rect2(16, 8, 278, 18), 15, MUTED)
	_destination = _label(route, "", Rect2(16, 28, 268, 28), 21, PAPER)
	_destination.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_timer = _label(route, "", Rect2(286, 21, 116, 35), 30, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	_status = _label(route, "", Rect2(16, 60, 386, 20), 16, PAPER)
	_bar(route, Rect2(16, 86, ROUTE_BAR_WIDTH, 3), TRACK)
	_timer_bar = _bar(route, Rect2(16, 86, ROUTE_BAR_WIDTH, 3), PAPER)

	var manifest := _panel(Vector2.ZERO, Rect2(20, 22, 194, 70))
	_label(manifest, "СЧЁТ", Rect2(13, 9, 74, 16), 14, MUTED)
	_label(manifest, "В САЛОНЕ", Rect2(100, 9, 83, 16), 14, MUTED)
	_bar(manifest, Rect2(88, 10, 1, 50), TRACK)
	_score = _label(manifest, "", Rect2(13, 26, 73, 33), 28, PAPER)
	_passengers = _label(manifest, "", Rect2(100, 26, 83, 33), 25, PAPER)


func _build_footer() -> void:
	var instruments := _panel(Vector2(0, 1), Rect2(20, -90, 194, 70))
	_speed = _label(instruments, "", Rect2(13, 6, 51, 39), 34, PAPER)
	_label(instruments, "КМ/Ч", Rect2(68, 8, 98, 31), 15, MUTED)
	for index in Road.LANE_COUNT:
		_lane_marks.append(_bar(instruments, Rect2(13 + index * 43, 51, 39, 5), TRACK))
	_toast = _panel(Vector2(0.5, 1), Rect2(-290, -64, 580, 40))
	_toast_label = _label(_toast, "", Rect2(8, 6, 564, 28), 17, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.hide()


func _build_race_panels() -> void:
	_start = _panel(Vector2(0.5, 0.5), Rect2(-215, -41, 430, 98))
	_start_title = _label(_start, "", Rect2(16, 11, 398, 47), 36, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_start_hint = _label(_start, "", Rect2(16, 61, 398, 24), 17, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_start.hide()

	_results = _panel(Vector2(0.5, 0.5), Rect2(-244, -123, 488, 246))
	_label(_results, "ИТОГ ЗАЕЗДА", Rect2(24, 17, 440, 26), 16, AMBER)
	_result_title = _label(_results, "", Rect2(24, 46, 440, 48), 32, PAPER)
	_bar(_results, Rect2(24, 106, 440, 1), TRACK)
	_label(_results, "СЧЁТ", Rect2(24, 121, 206, 21), 15, MUTED)
	_label(_results, "ВРЕМЯ", Rect2(254, 121, 210, 21), 15, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_result_player_points = _label(_results, "", Rect2(24, 145, 206, 42), 30, PAPER)
	_result_player_time = _label(_results, "", Rect2(254, 145, 210, 42), 30, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(_results, "R  -  Новый заезд", Rect2(24, 202, 440, 23), 16, MUTED)
	_results.hide()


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

