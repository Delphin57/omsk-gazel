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
const Menu = preload("res://game/menu.gd")
const RaceIntro = preload("res://game/race_intro.gd")
const RouteSequence = preload("res://game/route_sequence.gd")
const LateRace = preload("res://game/late_race.gd")
const RoadBlocker = preload("res://game/road_blocker.gd")

enum Phase { INTRO, DRIVING, STOPPED, FINISHED }

const FINISH_RUNOUT := 80.0
const FINISH_FADE_SECONDS := 0.9
const STOP_SECONDS := 10.0 * BusStop.WALK_TIME_SCALE
const DEPARTURE_PROMPT_SECONDS := 2.0
const LANE_HINT_SECONDS := 7.0
const TRAFFIC_HINT_SECONDS := 5.0
const MAX_SPEED := 20.5
const THROTTLE_RATE := 5.2
const ORB_ACCELERATION := 8.6
const FINALE_FAST_GEAR := 90.0 / 3.6
const FINALE_FAST_ACCELERATION := 1.15
const COAST_RATE := 1.4
const BRAKE_RATE := 9.0
const APPROACH_BRAKE := 5.5
const IMPACT_COOLDOWN := 0.26
const TRAFFIC_PENALTY := 2
const DEPARTURE_RAMP := 1.3
const RIVAL_CONTACT_MARGIN := 0.05
const EXIT_STEP := 0.9
const RIVAL_EXIT_SECONDS := 0.55
const BOARD_STEP := 0.62
const SIGNAL_LANE_LOCK_DISTANCE := 16.0
const SIGNAL_HONK_REPLY := 0.62
const SIGNAL_WAIT_SECONDS := 5.0
const SIGNAL_YELLOW_AT := SIGNAL_WAIT_SECONDS - 1.0
const FINALE_COUNTDOWN_SECONDS := 3.0
const FINALE_SECOND_CARD := 3.25710
const FINALE_THIRD_CARD := 6.5534
const FINALE_DROP := 13.055608
const SIGNAL_RIVAL_TIMEOUT := 4.0
const SIGNAL_QUEUE_DISTANCE := 9.0
const SIGNAL_TRAFFIC_DISTANCE := 58.0
const GREEN_RUNOUT := 72.0
const HORN_REACH := 9.0
const DRIFT_LEAD_DISTANCE := 29.0
const DRIFT_CLEAR_BEFORE := 26.0
const DRIFT_CLEAR_AFTER := 48.0
const DRIFT_DURATION := 2.15
const SUSTAINED_GAS_TIME := 1.6
const RIVAL_ASSIST_SPEED := 19.1
const RIVAL_PASS_SPEED := 23.2
const RIVAL_LANE_COOLDOWN := 2.5
const RIVAL_CATCHUP_START := 100.0
const RIVAL_CATCHUP_END := 50.0
const RIVAL_CATCHUP_SPEED := 200.0 / 3.6
const RIVAL_CATCHUP_ACCELERATION := 25.0

@export_range(500.0, 700.0, 10.0) var first_stop_distance := 650.0
@export_range(500.0, 700.0, 10.0) var stop_spacing := 590.0
@export_range(500.0, 700.0, 10.0) var rematch_leg_spacing := 640.0
@export var leg_events: Array[CourseEvents.Kind] = [
	CourseEvents.Kind.NONE, CourseEvents.Kind.BLOCKER, CourseEvents.Kind.REMATCH,
	CourseEvents.Kind.ORB, CourseEvents.Kind.SPLIT, CourseEvents.Kind.NONE, CourseEvents.Kind.FINALE,
]
@export_range(0.0, 1.0, 0.05) var drift_chance := 0.65
@export var events_seed := 5505
@export_range(0, 100) var points_per_passenger := 10
@export var stop_names := PackedStringArray([
	"Главпочтамт",
	"Библиотека Пушкина",
	"Улица Ленина",
	"Омская крепость",
	"Площадь Победы",
	"Соборная площадь",
])

var phase := Phase.INTRO
var phase_remaining := 0.0
var progress := RaceIntro.START_POSITION
var elapsed := 0.0
var finish_time := -1.0
var _finish_fade_elapsed := 0.0
var stop_index := 0
var lane := Road.RIGHT_LANE
var speed := 0.0
var score := 0
var passengers := 0
var delivered_passengers := 0
var cars_hit := 0
var horn_presses := 0

var _events := CourseEvents.new()
var _signals: Dictionary[int, Node3D] = {}
var _green_signals: Dictionary[int, bool] = {}
var _signal_wait := 0.0
var _signal_arrival_wait := 0.0
var _signal_rev_leg := -1
var _finale_timeline := 0.0
var _green_runout_end := -INF
var _impact_left := 0.0
var _departure_time := DEPARTURE_RAMP
var _drift_leg := -1
var _drift_time := 0.0
var _rival_was_ahead := false
var _finish_gate: Node3D
var _platforms: Array[BusStop] = []
var _stop_distances := PackedFloat32Array()
var _player_served: Array[bool] = []
var _bay_claim := -1
var _bay_request := -1
var _finish_distance := 0.0
var _steady_throttle := 0.0
var _rival_lane_cooldown := 0.0
var _rival_horn_cooldown := 3.0
var _passing_stop_sounded := -1
var _departed_platform := false
var _departure_merge_end := -INF
var _rival_catching_up := false
var _exit_total := 0
var _board_total := 0
var _exited := 0
var _boarded := 0
var _exit_progress := 0.0
var _board_progress := 0.0
var _pending_exits := 0
var _departure_prompt_until := -INF

@onready var road: Road = $Road
@onready var traffic: Traffic = $Traffic
@onready var gates: RaceGates = $Gates
@onready var rival: Rival = $Rival
@onready var cab: Cab = $Cab
@onready var speed_view: SpeedView = $SpeedView
@onready var dashboard: Dashboard = $Dashboard
@onready var audio: AudioEvents = $AudioEvents
@onready var pause_menu: Menu = $PauseMenu
@onready var intro: RaceIntro = $RaceIntro
@onready var sequence: RouteSequence = $RouteSequence


func _ready() -> void:
	_build_course()
	sequence.configure(_events)
	rival.queue_collected.connect(_on_rival_queue_collected)
	traffic.player_infraction.connect(_on_player_infraction)
	traffic.player_collision.connect(_on_player_collision)
	intro.begin()
	_stream_course()
	pause_menu.resume_requested.connect(_resume_game)
	_capture_mouse()
	_update_hud()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and phase != Phase.FINISHED:
		_pause_game()


func _process(delta: float) -> void:
	audio.update_motion(delta, speed, _speed_limit())


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_pause_game()
		return
	if phase == Phase.FINISHED:
		if event.is_action_pressed("restart"):
			get_tree().reload_current_scene()
		return
	if phase == Phase.INTRO:
		intro.handle_input(event)
		return
	if event is InputEventMouseMotion:
		cab.look(event.screen_relative)
	if event.is_action_pressed("honk"):
		_honk()
	elif event.is_action_released("honk"):
		_set_player_horn(false)
	if phase == Phase.STOPPED and event.is_action_pressed("accelerate") and not Input.is_action_pressed("decelerate"):
		_depart()
	if event.is_action_pressed("lane_left"):
		_change_lane(-1)
	elif event.is_action_pressed("lane_right"):
		_change_lane(1)


func _physics_process(delta: float) -> void:
	if phase == Phase.FINISHED:
		_advance_finish(delta)
		return
	if phase == Phase.INTRO:
		intro.advance(delta)
		return

	elapsed += delta
	_impact_left = maxf(0.0, _impact_left - delta)
	sequence.advance(delta)
	var previous_speed := speed
	if phase == Phase.DRIVING:
		if Input.is_action_pressed("accelerate") and not Input.is_action_pressed("decelerate"):
			_steady_throttle += delta
		else:
			_steady_throttle = 0.0
		_advance_drive(delta)
	elif phase == Phase.STOPPED:
		_steady_throttle = 0.0
		phase_remaining = maxf(0.0, phase_remaining - delta)
		_advance_stop(delta)
		if phase_remaining <= 0.000001:
			_depart()
	if phase == Phase.DRIVING and _departure_prompt_until == INF and progress > _stop_distances[stop_index - 1] + 0.05:
		_departure_prompt_until = elapsed + DEPARTURE_PROMPT_SECONDS

	_advance_rival(delta)
	var traffic_rival := rival.progress if not sequence.platform_pass.is_fading_or_hidden() else INF
	if phase == Phase.FINISHED:
		traffic.advance(delta, cab._lane_offset, speed, false, road, progress, traffic_rival, rival.lateral)
		_update_hud()
		return
	var parked := phase == Phase.STOPPED
	if traffic.advance(delta, cab._lane_offset, speed, parked, road, progress, traffic_rival, rival.lateral):
		_vehicle_impact(0.36)
	_place_player(parked, delta)
	cab.update_pitch((speed - previous_speed) / delta, delta)
	_detect_overtake()
	_stream_course()
	speed_view.set_speed_fraction(speed / MAX_SPEED if phase == Phase.DRIVING else 0.0)
	_update_hud()


func _advance_finish(delta: float) -> void:
	if _finish_fade_elapsed >= FINISH_FADE_SECONDS and rival.time >= 0.0:
		return
	var roll_time := minf(delta, FINISH_FADE_SECONDS - _finish_fade_elapsed)
	if roll_time > 0.0:
		progress += speed * roll_time
		if sequence.late.final_time >= 0.0:
			_scatter_from_player(progress, cab._lane_offset)
		_place_player(false, roll_time)
		cab.update_pitch(0.0, roll_time)
		_finish_fade_elapsed += roll_time
		dashboard.set_intro_fade(smoothstep(0.0, FINISH_FADE_SECONDS, _finish_fade_elapsed))
		_stream_course()
		_update_hud()
	if rival.time < 0.0 or roll_time > 0.0:
		elapsed += delta
		_advance_rival(delta)
		traffic.advance(delta, cab._lane_offset, speed, false, road, progress, rival.progress, rival.lateral)
	if _finish_fade_elapsed >= FINISH_FADE_SECONDS:
		dashboard.show_finish(score, finish_time, rival.score, rival.time, delivered_passengers, cars_hit, horn_presses)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _build_course() -> void:
	var count := maxi(1, stop_names.size())
	var map_names := PackedStringArray()
	var distance := clampf(first_stop_distance, 500.0, 700.0)
	var spacing_rng := RandomNumberGenerator.new()
	spacing_rng.seed = events_seed
	for index in count:
		if index > 0:
			var rematch := index < leg_events.size() and leg_events[index] == CourseEvents.Kind.REMATCH
			var spacing := rematch_leg_spacing if rematch else stop_spacing
			distance += clampf(spacing + spacing_rng.randf_range(-65.0, 65.0), 500.0, 700.0)
		var platform := BusStop.new()
		platform.name = "Stop%02d" % (index + 1)
		$Stops.add_child(platform)
		var stop_name := stop_names[index] if index < stop_names.size() else "Остановка"
		map_names.append(stop_name)
		platform.place_platform(stop_name, distance)
		_platforms.append(platform)
		_stop_distances.append(distance)
		_player_served.append(false)
	var has_finale := count < leg_events.size() and leg_events[count] == CourseEvents.Kind.FINALE
	var runout := 118.0 + LateRace.FINAL_SPRINT if has_finale else FINISH_RUNOUT
	_finish_distance = _stop_distances[-1] + runout
	_events.build(_stop_distances, events_seed, leg_events, _finish_distance)
	road.configure(_events, _stop_distances, _finish_distance, RaceIntro.START_POSITION)
	_finish_gate = gates.place_finish(road.sample(_finish_distance))
	cab.configure_route(map_names, _stop_distances, _finish_distance, road.sample)
	_place_platforms()


func launch_race() -> void:
	phase = Phase.DRIVING
	speed = 0.0
	_green_runout_end = progress + GREEN_RUNOUT
	rival.launch(8.0)
	rival.place_on_road(road, 0.0)
	traffic.start_race(road, progress)
	sequence.sync_traffic()


func _advance_drive(delta: float) -> void:
	var final_leg := stop_index >= _stop_distances.size()
	var marker := _finish_distance if final_leg else _stop_distances[stop_index]
	var signal_event := _red_signal(stop_index)
	var finale_approach := signal_event != null and signal_event.kind == CourseEvents.Kind.FINALE
	var finale := sequence.late.final_time >= 0.0
	var signal_pullaway := progress < _green_runout_end
	var follow_traffic := not finale and (signal_pullaway or signal_event != null and signal_event.distance - progress <= SIGNAL_TRAFFIC_DISTANCE)
	if finale_approach:
		traffic.prepare_finale_approach(signal_event.distance, mini(lane, Road.RIGHT_LANE), _meeting_lane())
	var bay_end := road.bus_bay_end(progress)
	var return_at := maxf(18.0, speed * (cab.lane_shift_seconds + 0.25))
	_try_enter_bay()
	if lane == Road.BUS_LANE and (not is_finite(bay_end) or bay_end - progress <= return_at):
		lane = Road.RIGHT_LANE
	var stop_at_marker := not final_leg and lane == Road.BUS_LANE
	var braking_point := marker if stop_at_marker else INF
	if signal_event != null:
		braking_point = signal_event.distance
	var leaving_bay := is_finite(bay_end) and lane != Road.BUS_LANE and cab._lane_offset > Road.lane_center(Road.RIGHT_LANE) + 0.38
	var previous_speed := speed
	if Input.is_action_pressed("accelerate") and not Input.is_action_pressed("decelerate"):
		_departure_time = minf(DEPARTURE_RAMP, _departure_time + delta)
	speed = _pedal_speed(speed, delta)
	var blocker := sequence.blocker
	var blocker_limit := blocker.player_limit(progress, cab._lane_offset, road)
	if blocker.mode in [RoadBlocker.Mode.APPROACH, RoadBlocker.Mode.BLOCKING]:
		# Following the blocker must not feed the reduced speed back into its pace.
		blocker.player_free_speed = _pedal_speed(blocker.player_free_speed, delta)
	if blocker.mode == RoadBlocker.Mode.BLOCKING and is_finite(blocker_limit):
		var gap := blocker_limit - progress - blocker.speed * delta - RoadBlocker.FOLLOW_COMFORT
		var follow_speed := maxf(0.0, blocker.speed + gap * 0.85)
		speed = minf(speed, maxf(follow_speed, previous_speed - APPROACH_BRAKE * delta))
	if braking_point != INF:
		var projected_step := (previous_speed + speed) * 0.5 * delta
		var gap_after_step := maxf(0.0, braking_point - progress - projected_step)
		var approach_speed := sqrt(2.0 * APPROACH_BRAKE * gap_after_step)
		speed = minf(speed, maxf(approach_speed, previous_speed - APPROACH_BRAKE * delta))
	if follow_traffic or finale_approach:
		var traffic_speed := traffic.follow_speed(progress, cab._lane_offset)
		speed = minf(speed, maxf(traffic_speed, previous_speed - APPROACH_BRAKE * delta))
	var traffic_limit := sequence.late.player_limit()
	traffic_limit = minf(traffic_limit, blocker_limit)
	if leaving_bay:
		traffic_limit = minf(traffic_limit, bay_end)
	if not sequence.platform_pass.is_fading_or_hidden() and rival.progress >= progress and _rival_overlaps_laterally(cab._lane_offset, rival.lateral, rival.drift_yaw):
		var clearance := _rival_longitudinal_clearance(true, cab._lane_offset, rival.lateral, rival.drift_yaw)
		if finale_approach:
			clearance += Traffic.FINALE_CONTACT_BUFFER
		var room := rival.progress - progress - clearance - 1.5
		var rival_pace := maxf(0.0, rival.current_speed() + room * 0.75)
		speed = minf(speed, maxf(rival_pace, previous_speed - APPROACH_BRAKE * delta))
		traffic_limit = minf(traffic_limit, rival.progress - clearance)
	var next_progress := progress + (previous_speed + speed) * 0.5 * delta
	if next_progress > progress:
		var contact_progress := minf(next_progress, maxf(progress, traffic_limit))
		if finale:
			_scatter_from_player(contact_progress, cab._lane_offset)
		elif not finale_approach and not follow_traffic:
			var impact := traffic.push_from_behind(contact_progress, cab._lane_offset, speed)
			if impact > 0.0:
				_vehicle_impact(impact)
	if not finale:
		traffic_limit = minf(traffic_limit, traffic.player_limit(progress, cab._lane_offset))
	if next_progress > traffic_limit:
		next_progress = maxf(progress, traffic_limit)
		speed = minf(speed, (next_progress - progress) / delta)
	if signal_event != null:
		if next_progress >= signal_event.distance - 0.025:
			progress = signal_event.distance
			speed = 0.0
			_wait_for_green(signal_event, delta)
			return
		var distance := signal_event.distance - next_progress
		var queued := distance <= SIGNAL_TRAFFIC_DISTANCE and next_progress >= traffic_limit - Traffic.FINALE_CONTACT_BUFFER - 2.0
		if not finale_approach and (_signal_wait > 0.0 or speed < 1.0 and (distance <= SIGNAL_QUEUE_DISTANCE or queued)):
			_wait_for_green(signal_event, delta)
	if braking_point == marker and next_progress >= marker - 0.025:
		next_progress = marker
	var previous_progress := progress
	progress = minf(next_progress, marker) if stop_at_marker else next_progress
	if progress < marker:
		return
	if final_leg:
		_place_player(false, delta)
		var crossing := clampf((marker - previous_progress) / maxf(0.001, next_progress - previous_progress), 0.0, 1.0)
		finish_time = elapsed - delta + crossing * delta
		phase = Phase.FINISHED
		_set_player_horn(false)
		audio.finish_race()
	elif lane == Road.BUS_LANE:
		if absf(cab._lane_offset - Road.PARKING_X) <= 0.30:
			_start_stop()
	else:
		_miss_stop()


func _scatter_from_player(at: float, lateral: float, rear_length: float = 0.0) -> void:
	var hits := traffic.scatter_in_path(at, lateral, Cab.FRONT_LENGTH, Cab.HALF_WIDTH, cab, rear_length)
	if hits > 0:
		speed = maxf(0.0, speed - LateRace.finale_impact_loss(speed) * hits)
		_vehicle_impact(0.72)


func _vehicle_impact(strength: float) -> void:
	if _impact_left > 0.0:
		return
	_impact_left = IMPACT_COOLDOWN
	cab.impact(strength)
	audio.play(AudioEvents.Event.COLLISION)


func _pedal_speed(from_speed: float, delta: float) -> float:
	if Input.is_action_pressed("decelerate"):
		return move_toward(from_speed, 0.0, BRAKE_RATE * delta)
	if not Input.is_action_pressed("accelerate"):
		return move_toward(from_speed, 0.0, COAST_RATE * delta)
	var pullaway := lerpf(0.18, 1.0, smoothstep(0.0, DEPARTURE_RAMP, _departure_time))
	var acceleration := THROTTLE_RATE
	if sequence.late.final_time >= 0.0:
		acceleration = THROTTLE_RATE if from_speed < FINALE_FAST_GEAR else FINALE_FAST_ACCELERATION
	elif sequence.late.orb_active:
		acceleration = ORB_ACCELERATION
	return move_toward(from_speed, _speed_limit(), acceleration * delta * pullaway)


func _speed_limit() -> float:
	if sequence.late.final_time >= 0.0:
		return LateRace.FINAL_SPEED
	if sequence.late.orb_active:
		return LateRace.ORB_SPEED
	return MAX_SPEED


func _advance_rival(delta: float) -> void:
	if sequence.platform_pass.advance(self, delta):
		return
	_update_rival_catchup()
	if sequence.late.advance_rival(delta):
		return
	var before := rival.progress
	var ramming := _rival_catching_up and not rival.at_platform
	var following := sequence.platform_pass.following_stop == rival.checkpoint
	var yields_bay := _player_has_bay_priority() or (following and rival.checkpoint == stop_index)
	var passing_platform := not following and phase == Phase.STOPPED and rival.checkpoint == stop_index and not rival.at_platform
	var has_assistance := _steady_throttle >= SUSTAINED_GAS_TIME and sequence.rival_assistance_allowed()
	rival.cruise_target = RIVAL_ASSIST_SPEED if has_assistance else Rival.CRUISE_SPEED
	if rival.progress < progress - 9.0 and sequence.rival_assistance_allowed():
		rival.cruise_target = RIVAL_PASS_SPEED
	if passing_platform:
		rival.cruise_target = RIVAL_PASS_SPEED
	rival.acceleration = RIVAL_CATCHUP_ACCELERATION if ramming else Rival.ACCELERATION
	if ramming:
		rival.cruise_target = RIVAL_CATCHUP_SPEED
	rival.traffic_limit = traffic.rival_limit(rival.progress, rival.lateral, ramming)
	var orb_limit := sequence.rival_limit_before_orb()
	if is_finite(orb_limit):
		var room := maxf(0.0, orb_limit - rival.progress)
		rival.traffic_limit = minf(rival.traffic_limit, orb_limit)
		rival.cruise_target = minf(rival.cruise_target, sqrt(2.0 * Rival.BRAKING * room))
	if ramming:
		rival.traffic_limit = minf(rival.traffic_limit, progress - RIVAL_CATCHUP_END)
	if yields_bay:
		var clearance := _rival_longitudinal_clearance(false, Road.PARKING_X, rival.lateral, rival.drift_yaw)
		rival.traffic_limit = minf(rival.traffic_limit, progress - clearance - 0.8)
	elif rival.progress < progress and _rival_overlaps_laterally(cab._lane_offset, rival.lateral, rival.drift_yaw):
		var clearance := _rival_longitudinal_clearance(false, cab._lane_offset, rival.lateral, rival.drift_yaw)
		rival.traffic_limit = minf(rival.traffic_limit, progress - clearance)
	if _update_drift(delta):
		return
	var signal_event := _red_signal(rival.checkpoint)
	if signal_event != null and not rival.at_platform:
		var meeting_point := minf(signal_event.distance, progress + Road.SIGHT_LIMIT - 14.0)
		rival.approach_signal(delta, meeting_point, _meeting_lane())
		if _signal_rev_leg != signal_event.leg and absf(rival.progress - signal_event.distance) < 0.4 and rival.current_speed() < 0.4:
			_signal_rev_leg = signal_event.leg
			rival.play_rev(signal_event.kind == CourseEvents.Kind.FINALE)
	else:
		var wants_platform := (rival.checkpoint < _stop_distances.size()
			and (following or (not yields_bay and not _player_served[rival.checkpoint])))
		var stop_ahead := _stop_distances[rival.checkpoint] - rival.progress if rival.checkpoint < _stop_distances.size() else INF
		_rival_lane_cooldown = maxf(0.0, _rival_lane_cooldown - delta)
		var in_lane := absf(rival.lateral - Rival.lane_target(rival.travel_lane)) < 0.05
		var bay_end := road.bus_bay_end(rival.progress)
		if yields_bay and is_finite(bay_end):
			rival.travel_lane = Road.BUS_LANE
		elif passing_platform and stop_ahead < Road.BAY_BEFORE and rival.travel_lane == Road.BUS_LANE:
			rival.travel_lane = traffic.overtaking_lane(rival.progress, Road.RIGHT_LANE, progress, Road.BUS_LANE)
		elif wants_platform and stop_ahead <= Road.BAY_BEFORE - Road.BAY_TAPER and not rival.at_platform:
			rival.travel_lane = Road.BUS_LANE
		elif rival.travel_lane == Road.BUS_LANE and not rival.at_platform and (not is_finite(bay_end) or bay_end - rival.progress < 21.0 or not wants_platform and stop_ahead <= Road.BAY_BEFORE):
			rival.travel_lane = Road.RIGHT_LANE
		elif _rival_lane_cooldown == 0.0 and in_lane and not rival.at_platform and rival.travel_lane != Road.BUS_LANE:
			var passing_lane := traffic.overtaking_lane(rival.progress, mini(rival.travel_lane, Road.RIGHT_LANE), progress, lane)
			if passing_lane != rival.travel_lane:
				rival.travel_lane = passing_lane
				_rival_lane_cooldown = RIVAL_LANE_COOLDOWN
			else:
				_rival_lane_cooldown = 0.4
		if is_finite(bay_end) and rival.travel_lane != Road.BUS_LANE and rival.lateral > Road.lane_center(Road.RIGHT_LANE) + 0.38:
			rival.traffic_limit = minf(rival.traffic_limit, bay_end)
		if not ramming:
			_honk_rival(delta)
		var platform := _platforms[rival.checkpoint] if wants_platform else null
		rival.advance(delta, elapsed, _stop_distances, platform, _finish_distance, points_per_passenger)
	_place_rival(delta)
	if ramming and rival.progress > before:
		if traffic.scatter_in_path(before, rival.lateral, rival.half_length, rival.half_width,
				rival, 0.0, rival.progress - before) > 0:
			audio.play(AudioEvents.Event.COLLISION)
		if progress - rival.progress <= RIVAL_CATCHUP_END:
			_update_rival_catchup()
	if passing_platform and _passing_stop_sounded != stop_index and rival.progress >= progress - 16.0 and rival.progress < progress + 9.0:
		if rival.current_speed() >= 4.0 and rival.lateral < Road.PARKING_X - 2.45:
			_passing_stop_sounded = stop_index
			rival.play_pass()


func _update_rival_catchup() -> void:
	var was_catching := _rival_catching_up
	var gap := progress - rival.progress
	var threshold := RIVAL_CATCHUP_END if was_catching else RIVAL_CATCHUP_START
	_rival_catching_up = (_departed_platform and phase == Phase.DRIVING and rival.time < 0.0 and gap > threshold
		and not sequence.late.orb_active and not sequence.late.split_active and not sequence.late.claims_platform(stop_index))
	if was_catching and not _rival_catching_up:
		var cap := LateRace.FINAL_SPEED if sequence.late.final_time >= 0.0 else Rival.CRUISE_SPEED
		if rival.current_speed() > cap:
			rival.launch(cap)


func _honk_rival(delta: float) -> void:
	_rival_horn_cooldown = maxf(0.0, _rival_horn_cooldown - delta)
	if _rival_horn_cooldown > 0.0 or rival.at_platform or rival.current_speed() < 4.0:
		return
	if absf(rival.lateral - Rival.lane_target(rival.travel_lane)) < 0.35:
		if _honk_at_traffic(rival.travel_lane, rival.progress, rival.lateral, rival.half_length):
			rival.honk()
			var interval := 5.5 + 1.2 * sin(rival.progress * 0.031)
			var multiplier := Traffic.FINALE_HORN_INTERVAL_MULTIPLIER if sequence.late.final_time >= 0.0 else 1.0
			_rival_horn_cooldown = interval * multiplier


func _place_player(parked: bool, delta: float) -> void:
	var next_lateral := cab.next_lateral(lane, parked, delta)
	var departure_merge := not parked and _is_departure_merge(lane)
	if departure_merge:
		sequence.blocker.give_way_on_departure(progress, Road.lane_center(lane))
	var blocked := not sequence.platform_pass.is_fading_or_hidden() and _rival_contact(next_lateral, rival.progress, rival.lateral, rival.drift_yaw)
	if blocked:
		blocked = absf(next_lateral - rival.lateral) <= absf(cab._lane_offset - rival.lateral)
	blocked = blocked or sequence.blocker.blocks_player_merge(progress, cab._lane_offset, next_lateral)
	if not parked and not blocked and not is_equal_approx(cab._lane_offset, next_lateral):
		if departure_merge:
			blocked = not traffic.clear_departure_merge(progress, speed, cab.lane_shift_seconds, next_lateral)
		elif sequence.late.final_time >= 0.0:
			_scatter_from_player(progress, next_lateral, Cab.REAR_LENGTH)
		else:
			var contact := traffic.push_side(progress, cab._lane_offset, next_lateral)
			blocked = contact != Traffic.SideContact.CLEAR
			if contact == Traffic.SideContact.PUSH:
				_vehicle_impact(0.38)
			if not blocked:
				traffic.check_player_cut_in(progress, cab._lane_offset, next_lateral, speed)
	cab.place(road.sample(progress), lane, parked, 0.0 if blocked else delta)


func _is_departure_merge(target_lane: int) -> bool:
	return (target_lane == Road.RIGHT_LANE and progress < _departure_merge_end
		and cab._lane_offset > Road.lane_center(Road.RIGHT_LANE) + 0.08)


func _place_rival(delta: float) -> void:
	var next_lateral := rival.next_lateral(delta)
	var free_of_traffic := sequence.late.final_time >= 0.0 or traffic.can_merge(rival.progress, next_lateral, rival.lateral)
	free_of_traffic = free_of_traffic and not sequence.blocker.blocks_rival_merge(rival.progress, rival.lateral, next_lateral)
	var clear_of_player := not _rival_contact(cab._lane_offset, rival.progress, next_lateral, 0.0)
	if not clear_of_player and (traffic.is_finale_approach(progress) or sequence.late.final_time >= 0.0):
		clear_of_player = absf(next_lateral - cab._lane_offset) > absf(rival.lateral - cab._lane_offset)
	if clear_of_player and progress < _green_runout_end and rival.progress > progress:
		if _rival_overlaps_laterally(cab._lane_offset, next_lateral, 0.0) and not _rival_overlaps_laterally(cab._lane_offset, rival.lateral, 0.0):
			var closing_speed := maxf(0.0, speed - rival.current_speed())
			var clearance := _rival_longitudinal_clearance(true, cab._lane_offset, next_lateral, 0.0)
			clear_of_player = rival.progress - progress >= clearance + 1.5 + closing_speed * closing_speed / (2.0 * APPROACH_BRAKE)
	rival.place_on_road(road, delta if free_of_traffic and clear_of_player else 0.0)


func _rival_contact(player_x: float, rival_distance: float, rival_x: float, yaw: float) -> bool:
	if not _rival_overlaps_laterally(player_x, rival_x, yaw):
		return false
	var gap := rival_distance - progress
	return absf(gap) < _rival_longitudinal_clearance(gap >= 0.0, player_x, rival_x, yaw)


func _rival_overlaps_laterally(player_x: float, rival_x: float, yaw: float) -> bool:
	var rival_width := rival.half_width * absf(cos(yaw)) + rival.half_length * absf(sin(yaw))
	return absf(player_x - rival_x) < Cab.HALF_WIDTH + rival_width + RIVAL_CONTACT_MARGIN


func _rival_longitudinal_clearance(ahead: bool, player_x: float, rival_x: float, yaw: float) -> float:
	var player_length := Cab.FRONT_LENGTH if ahead else Cab.REAR_LENGTH
	var rival_length := rival.half_length * absf(cos(yaw)) + rival.half_width * absf(sin(yaw))
	var clearance := player_length + rival_length + RIVAL_CONTACT_MARGIN
	# Road progress measures the centerline, which is longer than the inside lanes of a bend.
	var lateral := (player_x + rival_x) * 0.5
	var other := progress + (clearance if ahead else -clearance)
	var distance_scale := minf(1.0, minf(road.lane_distance_scale(progress, lateral), road.lane_distance_scale(other, lateral)))
	return clearance / maxf(0.5, distance_scale)


func _on_rival_queue_collected(index: int, boarded: int, exited: int) -> void:
	if sequence.platform_pass.finish_following(index):
		var unload_seconds := exited * RIVAL_EXIT_SECONDS
		rival.wait_for_unloading(unload_seconds)
		_platforms[index].collect_for_rival(boarded, exited, unload_seconds)
	else:
		_platforms[index].collect_for_rival(boarded)


func _on_player_infraction() -> void:
	if phase != Phase.FINISHED:
		_change_score(-TRAFFIC_PENALTY)


func _on_player_collision() -> void:
	if phase != Phase.FINISHED:
		cars_hit += 1


func _change_score(points: int) -> void:
	score += points


func board_passenger(platform: BusStop, queue_index: int) -> void:
	cab.board_passenger(passengers, platform.boarding_variant(queue_index))
	passengers += 1
	_change_score(BusStop.BOARDING_POINTS)


func _exchange_complete() -> bool:
	return _exited == _exit_total and _boarded == _board_total


func _advance_stop(delta: float) -> void:
	if _exchange_complete():
		return
	var platform := _platforms[stop_index]
	var service_time := platform.service_time(delta)
	if absf(cab._lane_offset - Road.PARKING_X) > 0.05:
		return
	if _exited < _exit_total:
		var exit_time := (_exit_total - _exited) * EXIT_STEP - _exit_progress
		var available_for_exit := minf(service_time, exit_time)
		service_time -= available_for_exit
		_exit_progress += available_for_exit
		while _exit_progress + 0.000001 >= EXIT_STEP and _exited < _exit_total:
			_exit_progress = maxf(0.0, _exit_progress - EXIT_STEP)
			_exited += 1
			delivered_passengers += 1
			passengers -= 1
			cab.disembark_passenger()
			_change_score(points_per_passenger)
			audio.play(AudioEvents.Event.PASSENGER_EXIT)
	if _boarded < _board_total and passengers < Cab.CAPACITY:
		_board_progress += service_time
		while _board_progress >= BOARD_STEP and _boarded < _board_total and passengers < Cab.CAPACITY:
			_board_progress -= BOARD_STEP
			board_passenger(platform, _boarded)
			_boarded += 1
			audio.play(AudioEvents.Event.PASSENGER_BOARD)
	platform.show_exchange(_exited, _boarded, _exit_progress / EXIT_STEP, _board_progress / BOARD_STEP)
	if _exchange_complete():
		_departure_prompt_until = INF


func _miss_stop() -> void:
	audio.play(AudioEvents.Event.MISSED_STOP)
	stop_index += 1
	sequence.sync_traffic()


func _start_stop() -> void:
	phase = Phase.STOPPED
	speed = 0.0
	_player_served[stop_index] = true
	var platform := _platforms[stop_index]
	_exit_total = maxi(mini(_pending_exits, passengers), BusStop.roll_exit_count(passengers))
	_board_total = mini(platform.waiting_count(), Cab.CAPACITY - passengers + _exit_total)
	var exchange_seconds := (_exit_total * EXIT_STEP + _board_total * BOARD_STEP) * BusStop.WALK_TIME_SCALE
	phase_remaining = maxf(STOP_SECONDS, exchange_seconds + 2.0)
	_exited = 0
	_boarded = 0
	_exit_progress = 0.0
	_board_progress = 0.0
	platform.prepare_service(cab.passenger_variants(_exit_total), _board_total)
	cab.set_service_door(true)
	var completed := _exchange_complete()
	_departure_prompt_until = INF if completed else -INF
	audio.play(AudioEvents.Event.ARRIVAL)


func _depart() -> void:
	_pending_exits = _exit_total - _exited
	_platforms[stop_index].finish_service(_exited, _boarded)
	cab.set_service_door(false)
	_departure_time = 0.0
	_departed_platform = true
	_departure_merge_end = road.bus_bay_end(progress) + 8.0
	stop_index += 1
	sequence.sync_traffic()
	phase = Phase.DRIVING
	audio.play(AudioEvents.Event.DEPARTURE)


func _change_lane(direction: int) -> void:
	if phase != Phase.DRIVING:
		return
	var signal_event := _red_signal(stop_index)
	if signal_event != null and signal_event.distance - progress <= SIGNAL_LANE_LOCK_DISTANCE:
		return
	if direction < 0:
		_bay_request = -1
	if lane == Road.RIGHT_LANE and direction > 0 and _approaching_platform():
		_bay_request = stop_index
		_try_enter_bay()
		return
	var bay_end := road.bus_bay_end(progress)
	var duration := cab.lane_shift_seconds
	var rightmost := Road.BUS_LANE if bay_end - progress > maxf(18.0, speed * (duration + 0.25)) else Road.RIGHT_LANE
	var next_lane := clampi(lane + direction, 0, rightmost)
	var cancel_entry := lane == Road.BUS_LANE and direction < 0
	var finale := sequence.late.final_time >= 0.0
	if next_lane == lane:
		return
	if cancel_entry and absf(cab._lane_offset - Road.lane_center(Road.RIGHT_LANE)) < 0.30:
		_bay_claim = -1
		lane = next_lane
		return
	var target_x := Road.lane_center(next_lane)
	var departure_merge := cancel_entry and _is_departure_merge(next_lane)
	if (not finale and not departure_merge and not traffic.lane_clear_for_player(next_lane, progress, speed, duration)
			and not traffic.can_sideswipe(next_lane, progress, speed) and not traffic.can_cut_in(next_lane, progress, speed)):
		return
	var rival_target := rival.lateral if _approaching_platform() else rival.next_lateral(duration)
	var rival_left := minf(rival.lateral, rival_target)
	var rival_right := maxf(rival.lateral, rival_target)
	var clearance := Cab.HALF_WIDTH + rival.half_width + RIVAL_CONTACT_MARGIN
	if (not sequence.platform_pass.is_fading_or_hidden()
			and target_x >= rival_left - clearance and target_x <= rival_right + clearance):
		var gap := rival.progress - progress
		var projected_gap := gap + (rival.current_speed() - speed) * duration
		if not Cab.has_merge_clearance(gap, projected_gap, rival.half_length):
			return
	_bay_claim = -1
	lane = next_lane
	audio.play(AudioEvents.Event.LANE_CHANGE)


func _approaching_platform() -> bool:
	if stop_index >= _stop_distances.size():
		return false
	var distance := _stop_distances[stop_index] - progress
	return distance >= 0.0 and distance <= Road.BAY_BEFORE


func _try_enter_bay() -> void:
	if _bay_request != stop_index or lane != Road.RIGHT_LANE or not _approaching_platform():
		return
	# Finish the move into the rightmost traffic lane before braking for the bay.
	if cab._lane_offset < Road.lane_center(Road.RIGHT_LANE) - 0.08:
		return
	if not road.has_bus_lane(progress):
		return
	var signal_event := _red_signal(stop_index)
	if signal_event != null and signal_event.distance - progress <= SIGNAL_LANE_LOCK_DISTANCE:
		return
	var claims_bay := _can_claim_bay_ahead()
	if not claims_bay and not sequence.platform_pass.is_fading_or_hidden() and _rival_overlaps_laterally(Road.PARKING_X, rival.lateral, rival.drift_yaw):
		var gap := rival.progress - progress
		if not Cab.has_merge_clearance(gap, gap, rival.half_length):
			return
	_bay_request = -1
	_bay_claim = stop_index if claims_bay else -1
	lane = Road.BUS_LANE
	audio.play(AudioEvents.Event.LANE_CHANGE)


func _can_claim_bay_ahead() -> bool:
	if (stop_index >= _stop_distances.size() or rival.checkpoint != stop_index or rival.at_platform
			or sequence.late.claims_platform(stop_index) or _platforms[stop_index].queue_taken_by_rival):
		return false
	if rival.travel_lane != Road.BUS_LANE and rival.lateral < sequence.platform_pass.BAY_DIVIDER:
		return false
	var marker := _stop_distances[stop_index]
	var clearance := _rival_longitudinal_clearance(false, Road.PARKING_X, rival.lateral, rival.drift_yaw)
	return progress >= rival.progress + 0.25 and progress <= marker and marker - rival.progress >= clearance + 0.8


func _player_has_bay_priority() -> bool:
	return (_bay_claim == stop_index and lane == Road.BUS_LANE and rival.checkpoint == stop_index
		and not rival.at_platform)


func _honk() -> void:
	horn_presses += 1
	_set_player_horn(true)
	if phase == Phase.DRIVING:
		_honk_at_traffic(lane, progress, cab._lane_offset, Cab.FRONT_LENGTH)
	elif phase == Phase.STOPPED and not _exchange_complete():
		_platforms[stop_index].boost_service()


func _honk_at_traffic(driver_lane: int, at: float, lateral: float, front_length: float) -> bool:
	return (sequence.blocker.challenge(at, lateral, front_length)
		or traffic.boost_car_ahead(driver_lane, at + front_length, HORN_REACH, true))


func _set_player_horn(active: bool) -> void:
	audio.set_horn_pressed(active)
	cab.set_horn_pose(active)
	cab.headlights.set_high_beam(active)


func _pause_game() -> void:
	if get_tree().paused:
		return
	_set_player_horn(false)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause_menu.open_pause()


func _resume_game() -> void:
	pause_menu.hide()
	get_tree().paused = false
	_capture_mouse()
	if phase != Phase.FINISHED:
		_set_player_horn(Input.is_action_pressed("honk"))


func _capture_mouse() -> void:
	if phase != Phase.FINISHED and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_hud() -> void:
	cab.update_manifest(score, passengers)
	dashboard.update_race(elapsed, rival.score)
	var final_leg := stop_index >= _stop_distances.size()
	var target := _finish_distance if final_leg else _stop_distances[stop_index]
	var distance := maxi(0, ceili(target - maxf(progress, 0.0)))
	var status := "До остановки %d м" % distance
	if phase == Phase.STOPPED:
		status = "%02d с   Выход %d/%d  Вход %d/%d" % [ceili(phase_remaining), _exited, _exit_total, _boarded, _board_total]
	elif final_leg:
		status = "До конечной %d м" % distance
	var stop_warning := phase == Phase.DRIVING and _approaching_platform()
	var warning_lit := stop_warning and fposmod(elapsed, 0.5) < 0.28
	cab.update_displays(speed, progress, stop_index, status, elapsed < _departure_prompt_until, stop_warning, warning_lit)
	if phase != Phase.INTRO:
		if phase == Phase.STOPPED and not _exchange_complete():
			dashboard.show_cabin_prompt("Нажимайте ПРОБЕЛ, чтобы ускорить пассажиров!", cab._camera, cab.steering_hint)
		elif phase == Phase.DRIVING and elapsed < LANE_HINT_SECONDS:
			dashboard.show_cabin_prompt("A / D — смена полосы", cab._camera, cab.windshield_hint)
		elif phase == Phase.DRIVING and elapsed < LANE_HINT_SECONDS + TRAFFIC_HINT_SECONDS:
			dashboard.show_cabin_prompt("ПРОБЕЛ — гудок машине впереди\nМашина ускорится и попробует перестроиться",
				cab._camera, cab.windshield_hint)
		else:
			dashboard.show_cabin_prompt("")


func _place_platforms() -> void:
	for index in _platforms.size():
		var offset := Vector3(BusStop.PLATFORM_X, 0, BusStop.DRIVER_OFFSET_Z)
		_platforms[index].transform = road.sample(_stop_distances[index]).translated_local(offset)
	_finish_gate.transform = road.sample(_finish_distance)


func _stream_course() -> void:
	road.follow(progress)
	for index in _platforms.size():
		_platforms[index].visible = absf(_stop_distances[index] - progress) <= Road.BUILD_AHEAD
	_finish_gate.visible = absf(_finish_distance - progress) <= Road.BUILD_AHEAD
	for leg in _signals.keys():
		var encounter := _events.for_leg(leg)
		if not encounter.is_signal() or absf(encounter.distance - progress) > Road.BUILD_AHEAD:
			_signals[leg].hide()
			_signals[leg].queue_free()
			_signals.erase(leg)
	for encounter in _events.encounters:
		if encounter.is_signal() and absf(encounter.distance - progress) <= Road.BUILD_AHEAD:
			var frame := road.sample(encounter.distance)
			if not _signals.has(encounter.leg):
				_signals[encounter.leg] = gates.create_signal(frame)
				if _green_signals.has(encounter.leg):
					gates.set_signal(_signals[encounter.leg], RaceGates.Light.GREEN)
			else:
				_signals[encounter.leg].transform = frame


func _red_signal(leg: int) -> CourseEvents.Encounter:
	var encounter := _events.for_leg(leg)
	if encounter != null and encounter.is_signal() and not _green_signals.has(leg):
		return encounter
	return null


func _meeting_lane() -> int:
	var main_lane := mini(lane, Road.RIGHT_LANE)
	return main_lane - 1 if main_lane > 0 else 1


func _wait_for_green(encounter: CourseEvents.Encounter, delta: float) -> void:
	if encounter.kind == CourseEvents.Kind.FINALE and _signal_wait == 0.0:
		_signal_arrival_wait += delta
		var nearby := absf(rival.progress - encounter.distance) <= 2.0
		if not nearby and _signal_arrival_wait < SIGNAL_RIVAL_TIMEOUT:
			return
	var before := _signal_wait
	_signal_wait += delta
	if encounter.kind in [CourseEvents.Kind.REMATCH, CourseEvents.Kind.FINALE]:
		_advance_rematch_countdown(encounter, before)
		return
	if before == 0.0:
		rival.honk()
	if before < SIGNAL_HONK_REPLY and _signal_wait >= SIGNAL_HONK_REPLY and not Input.is_action_pressed("honk"):
		audio.play(AudioEvents.Event.HORN)
		if audio.horn != null:
			cab.play_horn_reply(audio.horn.get_length())
	if before < SIGNAL_YELLOW_AT and _signal_wait >= SIGNAL_YELLOW_AT:
		gates.set_signal(_signals[encounter.leg], RaceGates.Light.YELLOW)
	if _signal_wait >= SIGNAL_WAIT_SECONDS - 0.000001:
		_green_signals[encounter.leg] = true
		gates.set_signal(_signals[encounter.leg], RaceGates.Light.GREEN)
		_green_runout_end = progress + GREEN_RUNOUT
		_signal_wait = 0.0
		_signal_arrival_wait = 0.0


func _advance_rematch_countdown(encounter: CourseEvents.Encounter, before: float) -> void:
	var finale := encounter.kind == CourseEvents.Kind.FINALE
	if before == 0.0:
		rival.honk()
		dashboard.set_race_clock_visible(false)
		if finale:
			audio.music.start_finale()
			dashboard.show_intro_card("ФИНАЛЬНЫЙ РЫВОК")
	var now := _signal_wait
	var release_at := SIGNAL_WAIT_SECONDS
	if finale:
		now = audio.music.finale_position(before)
		before = _finale_timeline
		_finale_timeline = now
		release_at = FINALE_DROP
		var countdown_start := FINALE_DROP - FINALE_COUNTDOWN_SECONDS
		if now < countdown_start:
			if before < FINALE_THIRD_CARD and now >= FINALE_THIRD_CARD:
				dashboard.show_intro_card("ПЕРВЫМ", Color.RED)
			elif before < FINALE_SECOND_CARD and now >= FINALE_SECOND_CARD:
				dashboard.show_intro_card("БУДЬ")
			return
		if before < countdown_start:
			dashboard.show_intro_card("")
	var count := maxi(0, ceili(release_at - now - 0.000001))
	dashboard.show_countdown(count)
	rival.rev(0.9)
	if before < release_at - 1.0 and now >= release_at - 1.0:
		gates.set_signal(_signals[encounter.leg], RaceGates.Light.YELLOW)
	if count > 0:
		return
	_green_signals[encounter.leg] = true
	gates.set_signal(_signals[encounter.leg], RaceGates.Light.GREEN)
	_green_runout_end = progress + GREEN_RUNOUT
	dashboard.set_race_clock_visible(true)
	if finale:
		traffic.start_finale(road)
		sequence.late.start_finale()
		_rival_horn_cooldown *= Traffic.FINALE_HORN_INTERVAL_MULTIPLIER
	else:
		rival.travel_lane = maxi(0, rival.travel_lane)
		rival.launch(6.5)
		sequence.restart_at_green()
	_signal_wait = 0.0
	_signal_arrival_wait = 0.0


func _detect_overtake() -> void:
	if phase != Phase.DRIVING or _drift_leg >= 0:
		return
	if sequence.platform_pass.stage != sequence.platform_pass.Stage.OFF:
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
			var traffic_limit := maxf(rival.progress, rival.traffic_limit)
			rival.progress = minf(follow_limit, minf(traffic_limit, rival.progress + Rival.CRUISE_SPEED * delta))
		_place_rival(delta)
		return true
	if progress < encounter.distance - DRIFT_LEAD_DISTANCE:
		return true
	if _drift_time == 0.0:
		rival.checkpoint = encounter.leg
		rival.at_platform = false
		rival.travel_lane = 0
	var next_time := minf(DRIFT_DURATION, _drift_time + delta)
	var fraction := next_time / DRIFT_DURATION
	var offset := rival.drift_position(encounter.distance, fraction)
	var yaw := rival.drift_angle(fraction)
	if not _rival_contact(cab._lane_offset, offset.y, offset.x, yaw):
		_drift_time = next_time
		rival.place_drift(road, offset, yaw)
	return true
