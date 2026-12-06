extends Node

const AudioEvents = preload("res://game/audio_events.gd")
const BusStop = preload("res://game/bus_stop.gd")
const Cab = preload("res://game/cab.gd")
const Road = preload("res://game/road.gd")

enum Stage {
	BOARDING, MAP, SPEEDOMETER, WAIT_GAS, APPROACH,
	LOOK_LEFT, LOOK_RIGHT, CHALLENGE, REV, WORD_BE, CARD_PAUSE, WORD_FIRST, COUNTDOWN, COMPLETE,
}

const START_POSITION := -74.0
const RIVAL_LANE := Road.RIGHT_LANE - 1
const APPROACH_SECONDS := 8.4
const BOARD_SECONDS := 0.9
const REQUIRED_HONKS := 3
const COUNTDOWN_SECONDS := 5
const MANUAL_LOOK_SECONDS := 1.35
const EPSILON := 0.000001

var stage := Stage.BOARDING
var _time := 0.0
var _platform: BusStop
var _honks := 0
var _boarding_progress := 0.0
var _arrivals := 0
var _queue_size := 0
var _count := 0
var _manual_look_left := 0.0

@onready var game = get_parent()


func begin() -> void:
	_platform = BusStop.new()
	_platform.name = "TutorialStop"
	game.get_node("Stops").add_child(_platform)
	_platform.place_platform("Стартовая остановка", START_POSITION, true)
	_queue_size = _platform.waiting_count()
	_platform.transform = game.road.sample(START_POSITION).translated_local(
		Vector3(BusStop.PLATFORM_X, 0.0, BusStop.DRIVER_OFFSET_Z)
	)
	_platform.prepare_service(PackedInt32Array(), _queue_size, true)
	game.cab.place(game.road.sample(START_POSITION), game.lane, true, 1.0)
	game.cab.set_service_door(true)
	game.rival.travel_lane = RIVAL_LANE
	game.rival.lateral = Road.lane_center(RIVAL_LANE)
	game.rival.hide()
	game.traffic.stage_opening(game.road, START_POSITION, 0.0)
	game.speed_view.set_speed_fraction(0.0)
	game.dashboard.set_race_clock_visible(false)
	_enter(Stage.BOARDING)
	_update_cabin_prompt()


func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not event.screen_relative.is_zero_approx():
		game.cab.look(event.screen_relative)
		_manual_look_left = MANUAL_LOOK_SECONDS
	if event.is_action_pressed("honk"):
		game._set_player_horn(true)
		if stage == Stage.BOARDING:
			_honks += 1
			_platform.boost_service()
		elif stage == Stage.CHALLENGE:
			_enter(Stage.REV)
	elif event.is_action_released("honk"):
		game._set_player_horn(false)
	if stage == Stage.WAIT_GAS and event.is_action_pressed("accelerate"):
		_enter(Stage.APPROACH)


func advance(delta: float) -> void:
	_time += delta
	_manual_look_left = maxf(0.0, _manual_look_left - delta)
	match stage:
		Stage.BOARDING:
			_board_passengers(delta)
		Stage.MAP:
			if _manual_look_left == 0.0:
				game.cab.focus_on_display(false, delta)
			if _time >= 3.5:
				_enter(Stage.SPEEDOMETER)
		Stage.SPEEDOMETER:
			if _manual_look_left == 0.0:
				game.cab.focus_on_display(true, delta)
			if _time >= 3.2:
				_enter(Stage.WAIT_GAS)
		Stage.WAIT_GAS:
			if _time < 1.0:
				_guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
		Stage.APPROACH:
			_approach_light(delta)
		Stage.LOOK_LEFT:
			_guide_view(deg_to_rad(96.0), -0.04, delta)
			if _time >= 1.25:
				_enter(Stage.LOOK_RIGHT)
		Stage.LOOK_RIGHT:
			_guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
			if _time >= 0.9:
				_enter(Stage.CHALLENGE)
		Stage.REV:
			_guide_view(deg_to_rad(83.0), -0.04, delta)
			game.rival.rev(1.35)
			if _time >= 1.65:
				_enter(Stage.WORD_BE)
		Stage.WORD_BE:
			_guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
			if _time >= 0.72:
				_enter(Stage.CARD_PAUSE)
		Stage.CARD_PAUSE:
			_guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
			game.rival.rev(0.65)
			if _time >= 0.8:
				_enter(Stage.WORD_FIRST)
		Stage.WORD_FIRST:
			_guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
			if _time >= 0.86:
				_enter(Stage.COUNTDOWN)
		Stage.COUNTDOWN:
			_advance_countdown()
	_update_cabin_prompt()
	game._update_hud()


func _guide_view(yaw: float, pitch: float, delta: float) -> void:
	if _manual_look_left == 0.0:
		game.cab.guide_view(yaw, pitch, delta)


func _enter(next: Stage) -> void:
	stage = next
	_time = 0.0
	game.dashboard.show_cabin_prompt("")
	match stage:
		Stage.MAP:
			game.cab.power_display(false)
		Stage.SPEEDOMETER:
			game.cab.power_display(true)
		Stage.APPROACH:
			game.cab.set_service_door(false)
		Stage.LOOK_LEFT:
			if game.audio.intro_challenge != null:
				game.audio.play(AudioEvents.Event.INTRO_CHALLENGE)
			else:
				game.rival.honk()
		Stage.REV:
			game.audio.play(AudioEvents.Event.INTRO_REV)
			game.rival.play_rev()
		Stage.WORD_BE:
			game.dashboard.show_intro_card("БУДЬ")
			game.audio.play(AudioEvents.Event.INTRO_WORD_BE)
		Stage.CARD_PAUSE:
			game.dashboard.show_intro_card("")
			game.dashboard.set_intro_fade(1.0)
		Stage.WORD_FIRST:
			game.dashboard.show_intro_card("ПЕРВЫМ", Color.RED)
			game.audio.play(AudioEvents.Event.INTRO_WORD_FIRST)
		Stage.COUNTDOWN:
			game.dashboard.show_intro_card("")
			_show_count(COUNTDOWN_SECONDS)
			game.audio.music.start_countdown()
			game.audio.play(AudioEvents.Event.INTRO_COUNTDOWN)
			game.audio.play(AudioEvents.Event.INTRO_REV)
			game.rival.play_rev()
		Stage.COMPLETE:
			_platform.queue_free()
			game.dashboard.show_countdown(0)
			game.dashboard.set_race_clock_visible(true)
			game.audio.play(AudioEvents.Event.INTRO_GO)
			game.launch_race()


func _update_cabin_prompt() -> void:
	var camera: Camera3D = game.cab._camera
	match stage:
		Stage.BOARDING:
			var text := "МЫШЬ — осмотреться\nПРОБЕЛ — гудок и ускоренная посадка пассажиров %d/%d" % [mini(_honks, REQUIRED_HONKS), REQUIRED_HONKS]
			game.dashboard.show_cabin_prompt(text, camera, game.cab.steering_hint)
		Stage.MAP:
			game.dashboard.show_cabin_prompt("Карта и расстояние до остановки", camera, game.cab.map_hint)
		Stage.SPEEDOMETER:
			game.dashboard.show_cabin_prompt("Текущая скорость", camera, game.cab.speedometer_hint)
		Stage.WAIT_GAS:
			game.dashboard.show_cabin_prompt("W — тронуться", camera, game.cab.windshield_hint)
		Stage.CHALLENGE:
			game.dashboard.show_cabin_prompt("ПРОБЕЛ — принять вызов", camera, game.cab.steering_hint)


func _board_passengers(delta: float) -> void:
	_boarding_progress += _platform.service_time(delta)
	while _boarding_progress >= BOARD_SECONDS and _arrivals < _queue_size:
		_boarding_progress -= BOARD_SECONDS
		game.board_passenger(_platform, _arrivals)
		_arrivals += 1
	if _arrivals < _queue_size:
		_platform.show_exchange(0, _arrivals, 0.0, _boarding_progress / BOARD_SECONDS)
	else:
		if _platform.waiting_count() > 0:
			_platform.finish_service(0, _arrivals)
		if _honks >= REQUIRED_HONKS:
			_enter(Stage.MAP)


func _approach_light(delta: float) -> void:
	var approach := smoothstep(0.0, 1.0, minf(1.0, _time / APPROACH_SECONDS))
	var next_progress := lerpf(START_POSITION, 0.0, approach)
	var previous_speed: float = game.speed
	game.speed = (next_progress - game.progress) / delta
	game.progress = next_progress
	game.cab.place(game.road.sample(game.progress), game.lane, false, delta)
	game.cab.update_pitch((game.speed - previous_speed) / delta, delta)
	_guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
	game.traffic.stage_opening(game.road, game.progress, approach)
	game._stream_course()
	if approach >= 0.7:
		game.rival.show()
		var rival_progress := lerpf(-30.0, 0.8, smoothstep(0.7, 1.0, approach))
		var rival_speed: float = (rival_progress - game.rival.progress) / delta
		game.rival.launch(0.0 if approach >= 1.0 else maxf(0.0, rival_speed))
		game.rival.progress = rival_progress
		game.rival.place_on_road(game.road, delta)
	if approach >= 1.0:
		game.speed = 0.0
		game.cab.update_pitch(0.0, 1.0)
		_enter(Stage.LOOK_LEFT)


func _show_count(count: int) -> void:
	_count = count
	game.gates.show_starting_count(count)
	game.dashboard.show_countdown(count)
	if count > 0:
		game.audio.play(AudioEvents.Event.INTRO_TICK)


func _advance_countdown() -> void:
	game.rival.rev(1.0)
	var remaining := maxi(0, ceili(COUNTDOWN_SECONDS - _time - EPSILON))
	if remaining != _count:
		_show_count(remaining)
	if remaining == 0:
		_enter(Stage.COMPLETE)
