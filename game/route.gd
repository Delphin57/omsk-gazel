extends Node3D

const Road = preload("res://game/road.gd")
const Traffic = preload("res://game/traffic.gd")
const BusStop = preload("res://game/bus_stop.gd")
const Cab = preload("res://game/cab.gd")
const Dashboard = preload("res://game/dashboard.gd")
const AudioEvents = preload("res://game/audio_events.gd")
const Rival = preload("res://game/rival.gd")
const RaceGates = preload("res://game/race_gates.gd")
const SpeedView = preload("res://game/speed_view.gd")
const CourseEvents = preload("res://game/course_events.gd")

enum Phase { INTRO, READY, DRIVING, STOPPED, FINISHED }

const INTRO_COMPLETE := 4.7
const INTRO_APPROACH := 2.0
const INTRO_YELLOW := 3.65
const INTRO_PROGRESS := -11.0
const FINISH_RUNOUT := 80.0
const STOP_SECONDS := 10.0
const APPROACH_DISTANCE := 65.0
const MIN_SPEED := 10.0
const CRUISE_SPEED := 18.0
const MAX_SPEED := 24.0
const SPEED_RESPONSE := 6.0
const COLLISION_SPEED_LOSS := 4.0
const PASSENGER_STEP := 0.9
const SERVICE_BOOST_DURATION := 2.4
const SERVICE_BOOST_RATE := 2.5
const SIGNAL_BRAKE := 7.0
const SIGNAL_HONK_REPLY := 0.62
const SIGNAL_YELLOW_AT := 1.65
const SIGNAL_RELEASE_AT := 2.65
const DRIFT_LEAD_DISTANCE := 29.0
const DRIFT_CLEAR_BEFORE := 26.0
const DRIFT_CLEAR_AFTER := 48.0
const DRIFT_DURATION := 2.15

@export_range(180.0, 600.0, 10.0) var stop_spacing := 240.0
@export_range(0.0, 1.0, 0.05) var drift_chance := 0.65
@export var events_seed := 5505
@export_range(0, 100) var points_per_passenger := 10
@export_range(0, 100) var missed_stop_penalty := 5
@export var stop_names := PackedStringArray([
	"Главпочтамт",
	"Библиотека Пушкина",
	"Улица Ленина",
	"Омская крепость",
	"Площадь Победы",
])

var phase := Phase.INTRO
var phase_remaining := 0.0
var progress := INTRO_PROGRESS
var elapsed := 0.0
var finish_time := -1.0
var stop_index := 0
var lane := 1
var speed := 0.0
var score := 0
var passengers := 0

var _events := CourseEvents.new()
var _signals: Dictionary[int, Node3D] = {}
var _green_signals: Dictionary[int, bool] = {}
var _signal_wait := 0.0
var _drift_leg := -1
var _drift_time := 0.0
var _rival_was_ahead := false
var _finish_gate: Node3D
var _platforms: Array[BusStop] = []
var _stop_distances := PackedFloat32Array()
var _player_served: Array[bool] = []
var _finish_distance := 0.0
var _intro_elapsed := 0.0
var _exit_total := 0
var _board_total := 0
var _exited := 0
var _boarded := 0
var _exchange_progress := 0.0
var _service_boost_left := 0.0
var _controls_active := false
var _has_started := false

@onready var road: Road = $Road
@onready var traffic: Traffic = $Traffic
@onready var gates: RaceGates = $Gates
@onready var rival: Rival = $Rival
@onready var cab: Cab = $Cab
@onready var speed_view: SpeedView = $SpeedView
@onready var dashboard: Dashboard = $Dashboard
@onready var audio: AudioEvents = $AudioEvents


func _ready() -> void:
	_build_course()
	rival.queue_collected.connect(_on_rival_queue_collected)
	cab.place(road.sample(progress), lane, false, 1.0)
	rival.place_on_road(road, 0.0)
	traffic.place_cars(road, progress)
	_stream_course()
	_set_controls_active(DisplayServer.get_name() == "headless")
	_update_hud()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_set_controls_active(false)


func _input(event: InputEvent) -> void:
	if phase == Phase.FINISHED:
		if event.is_action_pressed("restart"):
			get_tree().reload_current_scene()
		return
	if event.is_action_pressed("ui_cancel"):
		_set_controls_active(false)
		return
	if not _controls_active:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_set_controls_active(true)
		return
	if event is InputEventMouseMotion:
		cab.look(event.screen_relative)
	if event.is_action_pressed("honk"):
		_honk()
	if phase == Phase.DRIVING and not road.locks_lanes(progress):
		if event.is_action_pressed("lane_left"):
			_change_lane(-1)
		elif event.is_action_pressed("lane_right"):
			_change_lane(1)


func _physics_process(delta: float) -> void:
	if phase == Phase.FINISHED:
		if rival.time < 0.0:
			elapsed += delta
			_advance_rival(delta)
			dashboard.update_race(finish_time, rival.score)
			dashboard.show_finish(score, finish_time, rival.score, rival.time)
		return
	if not _controls_active:
		return
	if phase == Phase.INTRO:
		_advance_intro(delta)
		return

	elapsed += delta
	var previous_progress := progress
	if phase == Phase.READY and Input.is_action_pressed("accelerate"):
		phase = Phase.DRIVING
	if phase == Phase.DRIVING:
		_advance_drive(delta)
	elif phase == Phase.STOPPED:
		phase_remaining = maxf(0.0, phase_remaining - delta)
		_advance_stop(delta)
		if phase_remaining <= 0.000001 or (_exchange_complete() and Input.is_action_pressed("accelerate")):
			_depart()

	_advance_rival(delta)
	if phase == Phase.FINISHED:
		speed_view.set_speed_fraction(0.0)
		dashboard.update_race(finish_time, rival.score)
		dashboard.show_finish(score, finish_time, rival.score, rival.time)
		return
	var parked := phase == Phase.STOPPED
	var rival_lane := rival.travel_lane if absf(rival.lateral - Road.lane_center(rival.travel_lane)) <= 0.9 else -1
	var step_speed := (progress - previous_progress) / delta
	if traffic.advance(delta, step_speed, lane, parked or phase == Phase.READY, road, progress, rival.progress - progress, rival_lane):
		speed = maxf(minf(speed, MIN_SPEED), speed - COLLISION_SPEED_LOSS)
		audio.play(AudioEvents.Event.COLLISION)
		dashboard.show_toast("Контакт с машиной  •  Скорость снижена", Dashboard.ALERT)
	cab.place(road.sample(progress), lane, parked, delta)
	_detect_overtake()
	_stream_course()
	speed_view.set_speed_fraction(speed / MAX_SPEED if phase == Phase.DRIVING else 0.0)
	_update_hud()


func _build_course() -> void:
	var count := maxi(1, stop_names.size())
	for index in count:
		var distance := (index + 1) * stop_spacing
		var platform := BusStop.new()
		platform.name = "Stop%02d" % (index + 1)
		$Stops.add_child(platform)
		var stop_name := stop_names[index] if index < stop_names.size() else "Остановка"
		platform.place_platform(stop_name, distance)
		_platforms.append(platform)
		_stop_distances.append(distance)
		_player_served.append(false)
	_events.build(_stop_distances, events_seed)
	road.configure(_events)
	_finish_distance = _stop_distances[-1] + FINISH_RUNOUT
	_finish_gate = gates.place_finish(road.sample(_finish_distance))
	_place_platforms()


func _advance_intro(delta: float) -> void:
	var previous := _intro_elapsed
	_intro_elapsed += delta
	var arrival := smoothstep(0.0, 1.0, _intro_elapsed / INTRO_APPROACH)
	progress = lerpf(INTRO_PROGRESS, 0.0, arrival)
	cab.place(road.sample(progress), lane, false, delta)
	traffic.place_cars(road, progress)
	rival.stage(_intro_elapsed / INTRO_APPROACH)
	rival.place_on_road(road, delta)
	_stream_course()
	dashboard.show_start(_intro_elapsed >= INTRO_APPROACH, _intro_elapsed >= INTRO_YELLOW)
	if previous < INTRO_APPROACH and _intro_elapsed >= INTRO_APPROACH:
		rival.honk()
	if previous < INTRO_YELLOW and _intro_elapsed >= INTRO_YELLOW:
		gates.show_light(RaceGates.Light.YELLOW)
	if _intro_elapsed >= INTRO_COMPLETE:
		gates.show_light(RaceGates.Light.GREEN)
		phase = Phase.READY
		dashboard.show_go()
	_update_hud()


func _advance_drive(delta: float) -> void:
	var throttle := Input.get_axis("decelerate", "accelerate")
	var target_speed := CRUISE_SPEED
	if throttle > 0.0:
		target_speed = lerpf(CRUISE_SPEED, MAX_SPEED, throttle)
	elif throttle < 0.0:
		target_speed = lerpf(CRUISE_SPEED, MIN_SPEED, -throttle)
	var signal_event := _red_signal(stop_index)
	if signal_event != null:
		var gap := maxf(0.0, signal_event.distance - progress)
		target_speed = minf(target_speed, sqrt(2.0 * SIGNAL_BRAKE * gap))
		speed = move_toward(speed, target_speed, SIGNAL_BRAKE * delta)
		if gap <= 0.045 or progress + speed * delta >= signal_event.distance:
			progress = signal_event.distance
			speed = 0.0
			_wait_for_green(signal_event, delta)
			return
	else:
		speed = move_toward(speed, target_speed, SPEED_RESPONSE * delta)
	var marker := _finish_distance if stop_index >= _stop_distances.size() else _stop_distances[stop_index]
	progress = minf(progress + speed * delta, marker)
	if progress < marker:
		return
	if stop_index >= _stop_distances.size():
		cab.place(road.sample(progress), lane, false, delta)
		finish_time = elapsed
		phase = Phase.FINISHED
		_set_controls_active(false)
	elif lane == Road.RIGHT_LANE:
		_start_stop()
	else:
		_miss_stop()


func _advance_rival(delta: float) -> void:
	if _update_drift(delta):
		return
	var signal_event := _red_signal(rival.checkpoint)
	if signal_event != null and not rival.at_platform:
		var meeting_point := minf(signal_event.distance, progress + Road.SIGHT_LIMIT - 14.0)
		rival.approach_signal(delta, meeting_point, _meeting_lane())
	else:
		var can_relocate := rival.time < 0.0 and not rival.at_platform and rival.progress - progress >= Road.SIGHT_LIMIT
		if can_relocate and rival.checkpoint < _stop_distances.size() and not _player_served[rival.checkpoint]:
			var viewer := road.sample(progress, cab._lane_offset).origin
			var from := road.sample(rival.progress, rival.lateral).origin
			var destination := _stop_distances[rival.checkpoint]
			var to := road.sample(destination, Road.PARKING_X).origin
			if from.distance_to(viewer) >= Road.SIGHT_LIMIT and to.distance_to(viewer) >= Road.SIGHT_LIMIT:
				rival.collect_at(destination, points_per_passenger)
				rival.lateral = Road.PARKING_X
		rival.advance(delta, elapsed, progress, _stop_distances, _player_served, _finish_distance, points_per_passenger, missed_stop_penalty)
	rival.place_on_road(road, delta)


func _on_rival_queue_collected(index: int) -> void:
	_platforms[index].clear_rival_queue()


func _exchange_complete() -> bool:
	return _exited == _exit_total and _boarded == _board_total


func _advance_stop(delta: float) -> void:
	if _exchange_complete():
		return
	var boosted_seconds := minf(_service_boost_left, delta)
	_service_boost_left -= boosted_seconds
	_exchange_progress += delta + (SERVICE_BOOST_RATE - 1.0) * boosted_seconds
	while _exchange_progress >= PASSENGER_STEP:
		_exchange_progress -= PASSENGER_STEP
		if _exited < _exit_total:
			_exited += 1
			passengers -= 1
			score += points_per_passenger
			audio.play(AudioEvents.Event.PASSENGER_EXIT)
		elif _boarded < _board_total:
			_boarded += 1
			passengers += 1
			audio.play(AudioEvents.Event.PASSENGER_BOARD)
		else:
			break
	cab.set_passengers(passengers)
	_platforms[stop_index].show_exchange(_exited, _boarded, _exchange_progress / PASSENGER_STEP)


func _miss_stop() -> void:
	var lost := mini(score, missed_stop_penalty)
	score -= lost
	audio.play(AudioEvents.Event.MISSED_STOP)
	var message := "Остановка пропущена"
	if lost > 0:
		message += "  •  -%d к счёту" % lost
	dashboard.show_toast(message, Dashboard.ALERT, 2.7)
	stop_index += 1


func _start_stop() -> void:
	phase = Phase.STOPPED
	phase_remaining = STOP_SECONDS
	speed = 0.0
	_player_served[stop_index] = true
	var platform := _platforms[stop_index]
	_exit_total = mini(passengers, BusStop.QUEUE_SIZE)
	_board_total = 0 if platform.queue_taken_by_rival else mini(BusStop.QUEUE_SIZE, Cab.CAPACITY - passengers + _exit_total)
	_exited = 0
	_boarded = 0
	_exchange_progress = 0.0
	_service_boost_left = 0.0
	platform.prepare_service(_exit_total, _board_total)
	audio.play(AudioEvents.Event.ARRIVAL)
	if platform.queue_taken_by_rival:
		dashboard.show_toast("Соперник забрал очередь  •  Только высадка", Dashboard.AMBER, 3.0)
	else:
		dashboard.show_toast("Вы приехали первым  •  Платформа справа", Dashboard.MINT, 3.0)


func _depart() -> void:
	var empty_exchange := _exit_total == 0 and _board_total == 0
	stop_index += 1
	phase = Phase.DRIVING
	speed = MIN_SPEED
	audio.play(AudioEvents.Event.DEPARTURE)
	if not empty_exchange:
		dashboard.show_toast("Отправляемся", Dashboard.MINT)


func _change_lane(direction: int) -> void:
	if road.locks_lanes(progress):
		return
	var next_lane := clampi(lane + direction, 0, Road.RIGHT_LANE)
	if next_lane == lane:
		return
	lane = next_lane
	audio.play(AudioEvents.Event.LANE_CHANGE)


func _honk() -> void:
	audio.play(AudioEvents.Event.HORN)
	var message := "БИП-БИП"
	if phase == Phase.DRIVING:
		if traffic.boost_car_ahead(lane):
			message += "  •  Машина впереди ускорилась"
	elif phase == Phase.STOPPED and not _exchange_complete():
		_service_boost_left = SERVICE_BOOST_DURATION
		message += "  •  Пассажиры двигаются быстрее"
	dashboard.show_toast(message, Dashboard.AMBER)


func _set_controls_active(active: bool) -> void:
	_controls_active = active
	_has_started = _has_started or active
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if active else Input.MOUSE_MODE_VISIBLE
	dashboard.set_capture(active or phase == Phase.FINISHED, _has_started)


func _update_hud() -> void:
	dashboard.update_driver(speed, lane, score, passengers, Cab.CAPACITY)
	dashboard.update_race(elapsed, rival.score)
	if phase == Phase.INTRO or phase == Phase.READY:
		dashboard.update_distance(stop_names[0] if not stop_names.is_empty() else "Остановка", _stop_distances[0] - maxf(progress, 0.0), false, false, APPROACH_DISTANCE, stop_spacing)
		return
	dashboard.hide_start()
	var final_leg := stop_index >= _stop_distances.size()
	var target := _finish_distance if final_leg else _stop_distances[stop_index]
	var stop_name := "Конец маршрута" if final_leg else "Остановка"
	if not final_leg and stop_index < stop_names.size():
		stop_name = stop_names[stop_index]
	if phase == Phase.STOPPED:
		dashboard.update_stop(stop_name, phase_remaining, STOP_SECONDS)
		dashboard.update_exchange(_exited, _exit_total, _boarded, _board_total, _exchange_complete())
	else:
		dashboard.update_distance(stop_name, target - progress, final_leg, lane == Road.RIGHT_LANE, APPROACH_DISTANCE, FINISH_RUNOUT if final_leg else stop_spacing)

func _place_platforms() -> void:
	for index in _platforms.size():
		var offset := Vector3(Road.CURB_X + 0.54, 0, BusStop.DRIVER_OFFSET_Z)
		_platforms[index].transform = road.sample(_stop_distances[index]).translated_local(offset)
	_finish_gate.transform = road.sample(_finish_distance)


func _stream_course() -> void:
	road.follow(progress)
	for index in _platforms.size():
		_platforms[index].visible = absf(_stop_distances[index] - progress) <= Road.BUILD_AHEAD
	_finish_gate.visible = absf(_finish_distance - progress) <= Road.BUILD_AHEAD
	for leg in _signals.keys():
		var encounter := _events.for_leg(leg)
		if encounter.kind != CourseEvents.Kind.LIGHT or absf(encounter.distance - progress) > Road.BUILD_AHEAD:
			_signals[leg].hide()
			_signals[leg].queue_free()
			_signals.erase(leg)
	for encounter in _events.encounters:
		if encounter.kind == CourseEvents.Kind.LIGHT and absf(encounter.distance - progress) <= Road.BUILD_AHEAD:
			var frame := road.sample(encounter.distance)
			if not _signals.has(encounter.leg):
				_signals[encounter.leg] = gates.create_signal(frame)
				if _green_signals.has(encounter.leg):
					gates.set_signal(_signals[encounter.leg], RaceGates.Light.GREEN)
			else:
				_signals[encounter.leg].transform = frame


func _red_signal(leg: int) -> CourseEvents.Encounter:
	var encounter := _events.for_leg(leg)
	if encounter != null and encounter.kind == CourseEvents.Kind.LIGHT and not _green_signals.has(leg):
		return encounter
	return null


func _meeting_lane() -> int:
	return lane + 1 if lane < Road.RIGHT_LANE else lane - 1


func _wait_for_green(encounter: CourseEvents.Encounter, delta: float) -> void:
	if absf(rival.progress - encounter.distance) > 0.5 or absf(rival.lateral - Road.lane_center(_meeting_lane())) > 0.65:
		return
	var before := _signal_wait
	_signal_wait += delta
	if before == 0.0:
		rival.honk()
		dashboard.show_toast("Красный свет", Dashboard.ALERT, 1.8)
	if before < SIGNAL_HONK_REPLY and _signal_wait >= SIGNAL_HONK_REPLY:
		audio.play(AudioEvents.Event.HORN)
	if before < SIGNAL_YELLOW_AT and _signal_wait >= SIGNAL_YELLOW_AT:
		gates.set_signal(_signals[encounter.leg], RaceGates.Light.YELLOW)
	if _signal_wait >= SIGNAL_RELEASE_AT:
		_green_signals[encounter.leg] = true
		gates.set_signal(_signals[encounter.leg], RaceGates.Light.GREEN)
		dashboard.show_toast("Зелёный свет", Dashboard.MINT)
		_signal_wait = 0.0


func _detect_overtake() -> void:
	if phase != Phase.DRIVING or _drift_leg >= 0:
		return
	var lead := rival.progress - progress
	if lead >= 4.0 and lead < Road.SIGHT_LIMIT and not rival.at_platform:
		_rival_was_ahead = true
	if not _rival_was_ahead or lead > -4.0:
		return
	_rival_was_ahead = false
	if rival.at_platform:
		return
	var next := _events.for_leg(stop_index + 1)
	if next == null or next.distance - progress - DRIFT_CLEAR_BEFORE <= Road.SIGHT_LIMIT:
		return
	if _events.try_schedule_drift(next.leg, drift_chance):
		_drift_leg = next.leg
		_drift_time = 0.0
		road.refresh_from(next, progress)
		_place_platforms()
		traffic.reserve_left(next.distance - DRIFT_CLEAR_BEFORE, next.distance + DRIFT_CLEAR_AFTER, progress)


func _update_drift(delta: float) -> bool:
	if _drift_leg < 0:
		return false
	var encounter := _events.for_leg(_drift_leg)
	if _drift_time >= DRIFT_DURATION:
		if progress > encounter.distance + DRIFT_CLEAR_AFTER:
			traffic.release_left()
			_drift_leg = -1
		return false
	if stop_index < _drift_leg:
		if _red_signal(stop_index) != null:
			return false
		var follow_limit := progress - 7.0
		if rival.progress < follow_limit:
			rival.progress = minf(follow_limit, rival.progress + Rival.CRUISE_SPEED * delta)
		rival.place_on_road(road, delta)
		return true
	if progress < encounter.distance - DRIFT_LEAD_DISTANCE:
		return true
	if _drift_time == 0.0:
		rival.checkpoint = encounter.leg
		rival.at_platform = false
		rival.travel_lane = 0
	_drift_time = minf(DRIFT_DURATION, _drift_time + delta)
	rival.place_drift(road, encounter.distance, _drift_time / DRIFT_DURATION)
	return true
