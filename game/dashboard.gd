extends CanvasLayer

const Road = preload("res://game/road.gd")

const PAPER := Color("edf4eb")
const MUTED := Color("a8bebb")
const AMBER := Color("ffcc7c")
const MINT := Color("9be6cb")
const ALERT := Color("ffab96")
const TRACK := Color("3b525a")

var _root := Control.new()
var _strong := FontVariation.new()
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
var _rival_score: Label
var _start: Panel
var _start_title: Label
var _start_hint: Label
var _results: Panel
var _result_title: Label
var _result_player_points: Label
var _result_player_time: Label
var _result_rival_points: Label
var _result_rival_time: Label


func _ready() -> void:
	_root.name = "Instruments"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_strong.base_font = ThemeDB.fallback_font
	_strong.variation_embolden = 0.65
	_build_header()
	_build_footer()
	_build_race_panels()
	_capture = _panel(Vector2(0.5, 0.5), Rect2(-213, -44, 426, 88))
	_capture_label = _label(_capture, "", Rect2(12, 12, 402, 36), 25, PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_label(_capture, "Esc освобождает курсор", Rect2(12, 51, 402, 23), 15, MUTED, false, HORIZONTAL_ALIGNMENT_CENTER)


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
		_status.text = "Готовы к остановке" if right_lane else "Перестройтесь в крайний правый ряд"
	_timer.modulate = tint
	_timer_bar.color = tint
	_timer_bar.size.x = 366.0 * clampf(distance / leg_length, 0.0, 1.0)
	_status.modulate = tint if distance <= approach else MUTED


func update_stop(destination: String, remaining: float, duration: float) -> void:
	_timer.text = "0:%02d" % maxi(0, ceili(remaining - 0.00001))
	_phase.text = "СТОЯНКА"
	_destination.text = destination
	_timer.modulate = MINT
	_status.modulate = MINT
	_timer_bar.color = MINT
	_timer_bar.size.x = 366.0 * remaining / duration


func update_race(elapsed: float, rival_score: int) -> void:
	_race_clock.text = _format_time(elapsed)
	_rival_score.text = "Соперник  •  %d очк." % rival_score


func show_start(challenge: bool, yellow: bool) -> void:
	_start.show()
	_start_title.text = "БУДЬ ПЕРВЫМ" if challenge else "СТАРТ МАРШРУТА"
	_start_hint.text = "Жёлтый  •  приготовьтесь" if yellow else "Красный  •  ждите зелёного"
	_start_hint.modulate = AMBER if yellow else ALERT


func show_go() -> void:
	_start_hint.text = "Зелёный  •  W — трогайтесь"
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
	_result_rival_points.text = "%d очк." % rival_score
	if rival_time < 0.0:
		_result_title.text = "МАРШРУТ ЗАВЕРШЁН"
		_result_rival_time.text = "в пути"
		return
	_result_rival_time.text = _format_time(rival_time)
	var player_tenths := roundi(elapsed * 10.0)
	var rival_tenths := roundi(rival_time * 10.0)
	if score == rival_score and player_tenths == rival_tenths:
		_result_title.text = "НИЧЬЯ"
	else:
		var player_won := score > rival_score or (score == rival_score and player_tenths < rival_tenths)
		_result_title.text = "ВЫ ПОБЕДИЛИ" if player_won else "СОПЕРНИК ПОБЕДИЛ"


func _format_time(seconds: float) -> String:
	var tenths := roundi(seconds * 10.0)
	return "%d:%02d,%d" % [floori(tenths / 600.0), floori(tenths / 10.0) % 60, tenths % 10]


func update_exchange(exited: int, exit_total: int, boarded: int, board_total: int, can_depart: bool) -> void:
	if can_depart:
		_status.text = "Обмен завершён  •  W — отправиться"
	else:
		_status.text = "Вышли %d/%d     Вошли %d/%d" % [exited, exit_total, boarded, board_total]


func update_driver(speed: float, lane: int, score: int, passengers: int, capacity: int) -> void:
	_speed.text = "%02d" % roundi(speed * 3.6)
	_score.text = str(score)
	_passengers.text = "%d / %d" % [passengers, capacity]
	for index in _lane_marks.size():
		var inactive := Color("4d776f") if index == Road.RIGHT_LANE else TRACK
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
	var title := _panel(Vector2.ZERO, Rect2(30, 26, 192, 90))
	_bar(title, Rect2(0, 17, 3, 55), AMBER)
	_label(title, "ОМСК", Rect2(17, 8, 151, 41), 34, PAPER, true)
	_label(title, "МАРШРУТЧИК", Rect2(18, 54, 152, 23), 14, AMBER, true)
	var race := _panel(Vector2.ZERO, Rect2(30, 128, 192, 88))
	_label(race, "ВРЕМЯ ЗАЕЗДА", Rect2(17, 7, 157, 21), 13, MUTED, true)
	_race_clock = _label(race, "", Rect2(17, 25, 150, 33), 28, PAPER, true)
	_rival_score = _label(race, "", Rect2(17, 60, 160, 20), 14, Color("e4b7f4"), true)
	var route := _panel(Vector2(0.5, 0), Rect2(-203, 26, 406, 122))
	_phase = _label(route, "", Rect2(20, 10, 255, 24), 14, MUTED, true)
	_destination = _label(route, "", Rect2(20, 33, 263, 38), 24, PAPER, true)
	_timer = _label(route, "", Rect2(288, 26, 98, 47), 36, PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_status = _label(route, "", Rect2(20, 73, 366, 26), 16, PAPER)
	_bar(route, Rect2(20, 103, 366, 3), TRACK)
	_timer_bar = _bar(route, Rect2(20, 103, 366, 3), PAPER)
	var manifest := _panel(Vector2(1, 0), Rect2(-252, 26, 222, 90))
	_label(manifest, "СЧЁТ", Rect2(17, 12, 80, 23), 14, MUTED, true)
	_label(manifest, "В САЛОНЕ", Rect2(113, 12, 97, 23), 14, MUTED, true)
	_bar(manifest, Rect2(100, 17, 1, 57), TRACK)
	_score = _label(manifest, "", Rect2(17, 36, 82, 39), 31, PAPER, true)
	_passengers = _label(manifest, "", Rect2(113, 36, 96, 39), 26, PAPER, true)


func _build_footer() -> void:
	var instruments := _panel(Vector2(0, 1), Rect2(30, -120, 222, 94))
	_speed = _label(instruments, "", Rect2(15, 5, 61, 48), 37, PAPER, true)
	_label(instruments, "КМ/Ч", Rect2(77, 21, 60, 25), 14, MUTED, true)
	_label(instruments, "ПОЛОСА", Rect2(129, 21, 75, 25), 13, MUTED, true, HORIZONTAL_ALIGNMENT_RIGHT)
	for index in Road.LANE_COUNT:
		_lane_marks.append(_bar(instruments, Rect2(17 + index * 49, 64, 41, 5), TRACK))
	var controls := _panel(Vector2.ONE, Rect2(-258, -146, 228, 120))
	var keys := ["W / S", "A / D", "МЫШЬ", "ПРОБЕЛ"]
	var functions := ["скорость", "полоса", "обзор", "сигнал"]
	for index in keys.size():
		var y := 10 + index * 25
		var tint := AMBER if index == keys.size() - 1 else PAPER
		_label(controls, keys[index], Rect2(16, y, 100, 24), 14, tint, true)
		_label(controls, functions[index], Rect2(112, y, 99, 24), 15, MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT)
	_toast = _panel(Vector2(0.5, 1), Rect2(-233, -79, 466, 44))
	_toast_label = _label(_toast, "", Rect2(10, 7, 446, 30), 17, PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.hide()


func _build_race_panels() -> void:
	_start = _panel(Vector2(0.5, 0.5), Rect2(-222, -41, 444, 98))
	_start_title = _label(_start, "", Rect2(16, 11, 412, 47), 36, PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_start_hint = _label(_start, "", Rect2(16, 61, 412, 24), 17, PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_start.hide()
	_results = _panel(Vector2(0.5, 0.5), Rect2(-268, -145, 536, 290))
	_label(_results, "ФИНИШ  /  РЕЗУЛЬТАТЫ ЗАЕЗДА", Rect2(28, 22, 480, 26), 15, AMBER, true)
	_result_title = _label(_results, "", Rect2(27, 55, 482, 57), 35, PAPER, true)
	_bar(_results, Rect2(28, 124, 480, 1), TRACK)
	var violet := Color("e4b7f4")
	_label(_results, "Вы", Rect2(28, 139, 162, 42), 24, PAPER, true)
	_label(_results, "Соперник", Rect2(28, 183, 162, 40), 24, violet)
	_result_player_points = _label(_results, "", Rect2(198, 139, 132, 42), 24, PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_result_player_time = _label(_results, "", Rect2(354, 139, 142, 42), 24, PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_result_rival_points = _label(_results, "", Rect2(198, 183, 132, 40), 24, violet, false, HORIZONTAL_ALIGNMENT_RIGHT)
	_result_rival_time = _label(_results, "", Rect2(354, 183, 142, 40), 24, violet, false, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(_results, "R  •  Новый заезд", Rect2(28, 245, 480, 23), 16, MUTED, true)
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
	style.bg_color = Color(0.063, 0.109, 0.13, 0.95)
	style.border_color = Color(0.50, 0.67, 0.70, 0.38)
	style.shadow_color = Color(0.02, 0.06, 0.07, 0.33)
	style.shadow_offset = Vector2(0, 3)
	style.shadow_size = 8
	style.set_corner_radius_all(6)
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _label(
	parent: Control,
	value: String,
	bounds: Rect2,
	font_size: int,
	color: Color,
	strong: bool = false,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = value
	label.position = bounds.position
	label.size = bounds.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if strong:
		label.add_theme_font_override("font", _strong)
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
