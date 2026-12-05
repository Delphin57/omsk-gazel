extends Node

const Cab = preload("res://game/cab.gd")
const CourseEvents = preload("res://game/course_events.gd")
const Rival = preload("res://game/rival.gd")
const Road = preload("res://game/road.gd")
const RoadBlocker = preload("res://game/road_blocker.gd")
const LateRace = preload("res://game/late_race.gd")

enum FirstStop { WAITING, ARRIVAL, SERVICE, FADE_OUT, FADE_IN, COMPLETE }

const FIRST_STOP_WARNING := 148.0
const FIRST_STOP_HOLD := 15.0
const PASS_LANE := Road.RIGHT_LANE - 1
const ARRIVAL_BLACK := 0.25
const ARRIVAL_OPEN := 0.78
const PASS_START := 0.70
const PASS_END := 2.78
const EXIT_BLACK := 0.30
const EXIT_OPEN := 0.55
const SECOND_SURGE_AT := 1.65

var blocker := RoadBlocker.new()
var late := LateRace.new()
var _events: CourseEvents
var _scene_leg := -1
var _first_stop := FirstStop.WAITING
var _first_prompt_shown := false
var _arrival_time := 0.0
var _fade_time := 0.0
var _departure_requested := false
var _departure_prompt_shown := false
var _pass_staged := false
var _pass_sound_played := false
var _blocker_leg := -1
var _blocking_time := 0.0
var _headlight_prompt := false
var _restart_time := -1.0

@onready var game = get_parent()


func _ready() -> void:
	blocker.name = "RoadBlocker"
	add_child(blocker)
	add_child(late)


func configure(events: CourseEvents) -> void:
	_events = events
	var second_leg := events.for_leg(1)
	if second_leg != null and second_leg.kind == CourseEvents.Kind.BLOCKER:
		_scene_leg = 0
	late.configure(game, events)


func advance(delta: float) -> void:
	var encounter := _events.for_leg(game.stop_index)
	if encounter != null and encounter.kind == CourseEvents.Kind.ORB and _scene_leg != game.stop_index:
		_scene_leg = game.stop_index
		_first_stop = FirstStop.WAITING
		_first_prompt_shown = false
		_departure_requested = false
		_departure_prompt_shown = false
		_pass_staged = false
		_pass_sound_played = false
	_advance_first_stop(delta)
	_advance_blocker(delta)
	late.advance(delta)
	if _restart_time >= 0.0:
		_restart_time += delta
		if _restart_time >= SECOND_SURGE_AT:
			_restart_time = -1.0
			game.speed_view.surge(0.94, 1.55)


func staged_first_stop() -> bool:
	return _scene_leg == game.stop_index


func approach_hold() -> float:
	if staged_first_stop() and game.lane != Road.RIGHT_LANE:
		return game._stop_distances[_scene_leg] - FIRST_STOP_HOLD
	return late.approach_hold()


func begin_first_stop() -> void:
	if not staged_first_stop():
		return
	_first_stop = FirstStop.ARRIVAL
	_arrival_time = 0.0
	game.dashboard.show_intro_prompt("")


func service_can_run() -> bool:
	return not staged_first_stop() or _first_stop == FirstStop.SERVICE


func request_departure() -> bool:
	if not staged_first_stop():
		return false
	_departure_requested = true
	return true


func guides_camera() -> bool:
	return (
		_first_stop in [FirstStop.ARRIVAL, FirstStop.FADE_OUT, FirstStop.FADE_IN]
		or (_first_stop == FirstStop.SERVICE and _arrival_time < PASS_END)
	)


func advances_passing_rival(delta: float) -> bool:
	if _first_stop not in [FirstStop.ARRIVAL, FirstStop.SERVICE, FirstStop.FADE_OUT]:
		return false
	if not _pass_staged or _arrival_time < PASS_START:
		return true
	var marker: float = game._stop_distances[_scene_leg]
	var before: float = game.rival.progress
	game.rival.progress = minf(marker + 33.0, before + Rival.CRUISE_SPEED * delta)
	game.rival.place_on_road(game.road, 0.0)
	if not _pass_sound_played and game.rival.progress >= marker - 9.0:
		_pass_sound_played = true
		game.rival.play_pass()
	return true


func rival_limit() -> float:
	if staged_first_stop() and game.rival.checkpoint == _scene_leg:
		return game._stop_distances[_scene_leg] - 33.0
	if _scene_leg >= 0 and game.stop_index == _scene_leg + 1 and blocker.mode in [RoadBlocker.Mode.OFF, RoadBlocker.Mode.APPROACH]:
		return game.progress + 36.0
	return INF


func staged_passing_lane() -> int:
	if staged_first_stop() and game.rival.checkpoint == _scene_leg and _first_stop == FirstStop.WAITING:
		if game._stop_distances[_scene_leg] - game.rival.progress < 125.0:
			return PASS_LANE
	return -1


func rival_assistance_allowed() -> bool:
	var leg := _events.for_leg(game.stop_index)
	return _restart_time < 0.0 and (leg == null or leg.kind != CourseEvents.Kind.BLOCKER)


func challenge_blocker() -> bool:
	return blocker.challenge(game.progress)


func restart_at_green() -> void:
	_restart_time = 0.0
	game.speed_view.surge(1.0, 1.40)


func _advance_first_stop(delta: float) -> void:
	match _first_stop:
		FirstStop.WAITING:
			if staged_first_stop() and not _first_prompt_shown and game._stop_distances[_scene_leg] - game.progress <= FIRST_STOP_WARNING:
				_first_prompt_shown = true
				game.dashboard.show_intro_prompt("Встаньте в крайний правый ряд, чтобы заехать на остановку")
		FirstStop.ARRIVAL, FirstStop.SERVICE:
			_arrival_time += delta
			if _first_stop == FirstStop.ARRIVAL:
				_arrival_view(delta)
			elif _arrival_time < PASS_END:
				_pass_view(delta)
			elif _departure_requested:
				_first_stop = FirstStop.FADE_OUT
				_fade_time = 0.0
				game.dashboard.show_intro_prompt("")
			elif not _departure_prompt_shown and game._exchange_complete():
				_departure_prompt_shown = true
				game.dashboard.show_intro_prompt("Нажмите W, чтобы выехать с остановки")
		FirstStop.FADE_OUT:
			_fade_time += delta
			game.cab.guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
			game.dashboard.set_intro_fade(smoothstep(0.0, EXIT_BLACK, _fade_time))
			if _fade_time >= EXIT_BLACK:
				_first_stop = FirstStop.FADE_IN
				_fade_time = 0.0
				game.traffic.release_passing_lane()
				game._depart()
		FirstStop.FADE_IN:
			_fade_time += delta
			game.cab.guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
			game.dashboard.set_intro_fade(1.0 - smoothstep(0.0, EXIT_OPEN, _fade_time))
			if _fade_time >= EXIT_OPEN:
				_first_stop = FirstStop.COMPLETE


func _arrival_view(delta: float) -> void:
	game.cab.guide_view(deg_to_rad(-83.0), -0.21, delta)
	if _arrival_time < ARRIVAL_BLACK:
		game.dashboard.set_intro_fade(smoothstep(0.0, ARRIVAL_BLACK, _arrival_time))
		return
	if not _pass_staged:
		_stage_pass()
	game.dashboard.set_intro_fade(1.0 - smoothstep(ARRIVAL_BLACK + 0.08, ARRIVAL_OPEN, _arrival_time))
	if _arrival_time >= ARRIVAL_OPEN:
		_first_stop = FirstStop.SERVICE
		var prompt := "Чаще сигналите, чтобы пассажиры сели быстрее  [ПРОБЕЛ]"
		game.dashboard.show_intro_prompt(prompt)


func _stage_pass() -> void:
	var marker: float = game._stop_distances[_scene_leg]
	game.traffic.reserve_passing_lane(PASS_LANE, marker - 36.0, marker + 43.0, game.progress)
	game.rival.checkpoint = _scene_leg + 1
	game.rival.at_platform = false
	game.rival.travel_lane = PASS_LANE
	game.rival.lateral = Road.lane_center(PASS_LANE)
	game.rival.progress = marker - 24.0
	game.rival.launch(Rival.CRUISE_SPEED)
	game.rival.place_on_road(game.road, 0.0)
	_pass_staged = true


func _pass_view(delta: float) -> void:
	if _arrival_time < 1.18:
		game.cab.guide_view(deg_to_rad(-83.0), -0.21, delta)
		return
	var viewer_x: float = game.cab._lane_offset + Cab.DRIVER_EYE_POSITION.x * Cab.MODEL_SCALE
	var ahead: float = game.rival.progress - game.progress + Cab.DRIVER_EYE_POSITION.z * Cab.MODEL_SCALE
	var yaw := atan2(viewer_x - game.rival.lateral, ahead)
	game.cab.guide_view(yaw, -0.07, delta)


func _advance_blocker(delta: float) -> void:
	var encounter := _events.for_leg(game.stop_index)
	if blocker.mode == RoadBlocker.Mode.OFF and encounter != null and encounter.kind == CourseEvents.Kind.BLOCKER and _blocker_leg != encounter.leg:
		_blocker_leg = encounter.leg
		_blocking_time = 0.0
		_headlight_prompt = false
		blocker.stage(game.road, game.traffic, encounter.distance, game._stop_distances[_blocker_leg], game.progress, game.lane)
	var before := blocker.mode
	if blocker.mode != RoadBlocker.Mode.OFF:
		blocker.advance(delta, game, game._platforms[_blocker_leg].queue_taken_by_rival)
	if blocker.mode == RoadBlocker.Mode.BLOCKING:
		_blocking_time += delta
		if before != blocker.mode:
			game.dashboard.show_intro_prompt("Посигнальте машине впереди  [ПРОБЕЛ]")
			game.speed_view.surge(0.87, 0.95)
		elif not _headlight_prompt and _blocking_time >= 2.0:
			_headlight_prompt = true
			game.dashboard.show_intro_prompt("Сигнальте  [ПРОБЕЛ]    Дальний свет  [F]")
	elif before == RoadBlocker.Mode.BLOCKING:
		game.dashboard.show_intro_prompt("")
		game.dashboard.show_toast("Соперник успел первым", game.dashboard.AMBER, 2.8)
	var intensity: float = 0.0
	if blocker.mode == RoadBlocker.Mode.BLOCKING:
		intensity = smoothstep(6.0, 17.0, game.speed) * 0.79
	game.speed_view.set_scene_intensity(intensity)
