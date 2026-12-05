extends Node

const AudioEvents = preload("res://game/audio_events.gd")
const BusStop = preload("res://game/bus_stop.gd")
const Cab = preload("res://game/cab.gd")
const Road = preload("res://game/road.gd")

enum Stage {
	FADE, BOARDING, MAP, SPEEDOMETER, WAIT_GAS, APPROACH,
	LOOK_LEFT, LOOK_RIGHT, CHALLENGE, REV, WORD_BE, RED_AGAIN, WORD_FIRST, COUNTDOWN, COMPLETE,
}

const START_POSITION := -74.0
const RIVAL_LANE := Road.RIGHT_LANE - 1
const APPROACH_SECONDS := 8.4
const BOARD_SECONDS := 0.9
const REQUIRED_HONKS := 3
const COUNTDOWN_SECONDS := 5
const EPSILON := 0.000001
const RACE_PROMPTS: Array[String] = [
	"Обгоните соперника и прибудьте первым на остановку",
	"Сигнальте, чтобы разгонять машины",
	"ГОНИТЕ",
]

var stage := Stage.FADE
var _time := 0.0
var _platform: BusStop
var _honks := 0
var _boarding_charge := 0.0
var _boarding_progress := 0.0
var _arrivals := 0
var _count := 0
var _race_prompt := -1

@onready var game = get_parent()


func begin() -> void:
	_platform = BusStop.new()
	_platform.name = "TutorialStop"
	game.get_node("Stops").add_child(_platform)
	_platform.place_platform("Стартовая остановка", START_POSITION)
	_platform.transform = game.road.sample(START_POSITION).translated_local(
		Vector3(BusStop.PLATFORM_X, 0.0, BusStop.DRIVER_OFFSET_Z)
	)
	_platform.prepare_service(0, BusStop.QUEUE_SIZE, true)
	game.cab.place(game.road.sample(START_POSITION), game.lane, true, 1.0)
	game.cab.set_service_door(true)
	game.cab.guide_view(deg_to_rad(-86.0), -0.23, 3.0)
	game.rival.travel_lane = RIVAL_LANE
	game.rival.lateral = Road.lane_center(RIVAL_LANE)
	game.rival.hide()
	game.traffic.stage_opening(game.road, START_POSITION, 0.0)
	game.speed_view.set_speed_fraction(0.0)
	game.dashboard.set_race_clock_visible(false)
	game.dashboard.set_intro_fade(1.0)


func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and stage in [Stage.BOARDING, Stage.WAIT_GAS, Stage.CHALLENGE]:
		game.cab.look(event.screen_relative)
	if event.is_action_pressed("honk"):
		game._set_player_horn(true)
		if stage == Stage.BOARDING:
			_honks += 1
			_boarding_charge = minf(3.0, _boarding_charge + 0.85)
			_show_boarding_prompt()
		elif stage == Stage.CHALLENGE:
			_enter(Stage.REV)
	elif event.is_action_released("honk"):
		game._set_player_horn(false)
	if stage == Stage.WAIT_GAS and event.is_action_pressed("accelerate"):
		_enter(Stage.APPROACH)


func advance(delta: float) -> void:
	_time += delta
	match stage:
		Stage.FADE:
			game.dashboard.set_intro_fade(1.0 - smoothstep(0.0, 1.3, _time))
			if _time >= 1.3:
				_enter(Stage.BOARDING)
		Stage.BOARDING:
			_board_passengers(delta)
		Stage.MAP:
			game.cab.focus_on_display(false, delta)
			if _time >= 3.5:
				_enter(Stage.SPEEDOMETER)
		Stage.SPEEDOMETER:
			game.cab.focus_on_display(true, delta)
			if _time >= 3.2:
				_enter(Stage.WAIT_GAS)
		Stage.APPROACH:
			_approach_light(delta)
		Stage.LOOK_LEFT:
			game.cab.guide_view(deg_to_rad(96.0), -0.04, delta)
			if _time >= 1.25:
				_enter(Stage.LOOK_RIGHT)
		Stage.LOOK_RIGHT:
			game.cab.guide_view(deg_to_rad(-12.0), 0.08, delta)
			if _time >= 0.9:
				_enter(Stage.CHALLENGE)
		Stage.REV:
			game.cab.guide_view(deg_to_rad(83.0), -0.04, delta)
			game.rival.rev(1.35)
			if _time >= 1.65:
				_enter(Stage.WORD_BE)
		Stage.WORD_BE:
			game.cab.guide_view(0.0, 0.10, delta)
			if _time >= 0.72:
				_enter(Stage.RED_AGAIN)
		Stage.RED_AGAIN:
			game.rival.rev(0.65)
			if _time >= 0.8:
				_enter(Stage.WORD_FIRST)
		Stage.WORD_FIRST:
			game.cab.guide_view(0.0, 0.12, delta)
			if _time >= 0.86:
				_enter(Stage.COUNTDOWN)
		Stage.COUNTDOWN:
			_advance_countdown(delta)
	game._update_hud()


func update_race_prompts(elapsed: float) -> void:
	var index := 0
	if elapsed >= 12.0:
		index = RACE_PROMPTS.size()
	elif elapsed >= 9.0:
		index = 2
	elif elapsed >= 4.5:
		index = 1
	if index != _race_prompt:
		_race_prompt = index
		game.dashboard.show_intro_prompt(RACE_PROMPTS[index] if index < RACE_PROMPTS.size() else "", index == 2)


func _enter(next: Stage) -> void:
	stage = next
	_time = 0.0
	game.dashboard.show_intro_prompt("")
	match stage:
		Stage.BOARDING:
			_show_boarding_prompt()
		Stage.MAP:
			game.cab.power_display(false)
			game.dashboard.show_intro_prompt("На карте видно, где вы и сколько метров до следующей остановки")
		Stage.SPEEDOMETER:
			game.cab.power_display(true)
			game.dashboard.show_intro_prompt("Спидометр показывает, насколько мощно вы мчитесь")
		Stage.WAIT_GAS:
			game.dashboard.show_intro_prompt("Нажмите W, чтобы тронуться")
		Stage.APPROACH:
			game.cab.set_service_door(false)
		Stage.LOOK_LEFT:
			game.audio.play(AudioEvents.Event.INTRO_CHALLENGE)
		Stage.CHALLENGE:
			game.dashboard.show_intro_prompt("Посигнальте, чтобы принять вызов  [ПРОБЕЛ]")
		Stage.REV:
			game.audio.play(AudioEvents.Event.INTRO_REV)
		Stage.WORD_BE:
			game.dashboard.show_intro_card("БУДЬ")
			game.audio.play(AudioEvents.Event.INTRO_WORD_BE)
		Stage.RED_AGAIN:
			game.dashboard.show_intro_card("")
		Stage.WORD_FIRST:
			game.dashboard.show_intro_card("БУДЬ ПЕРВЫМ", Color("ff5750"), false)
			game.audio.play(AudioEvents.Event.INTRO_WORD_FIRST)
		Stage.COUNTDOWN:
			game.dashboard.show_intro_card("")
			game.dashboard.show_intro_prompt("W – гнать во всю мощь")
			_show_count(COUNTDOWN_SECONDS)
			game.audio.play(AudioEvents.Event.INTRO_COUNTDOWN)
			game.audio.play(AudioEvents.Event.INTRO_REV)
		Stage.COMPLETE:
			_platform.queue_free()
			game.dashboard.show_countdown(0)
			game.dashboard.set_race_clock_visible(true)
			game.audio.play(AudioEvents.Event.INTRO_GO)
			game.launch_race()
			update_race_prompts(0.0)


func _show_boarding_prompt() -> void:
	game.dashboard.show_intro_prompt(
		"ПРОБЕЛ – посигналить. Чем чаще сигналите, тем быстрее садятся пассажиры.  %d/%d"
		% [mini(_honks, REQUIRED_HONKS), REQUIRED_HONKS]
	)


func _board_passengers(delta: float) -> void:
	_boarding_progress += delta * (1.0 + _boarding_charge)
	_boarding_charge = move_toward(_boarding_charge, 0.0, delta * 0.42)
	while _boarding_progress >= BOARD_SECONDS and _arrivals < BusStop.QUEUE_SIZE:
		_boarding_progress -= BOARD_SECONDS
		_arrivals += 1
	game.passengers = _arrivals
	game.cab.set_passengers(game.passengers)
	_platform.show_exchange(0, _arrivals, 0.0, _boarding_progress / BOARD_SECONDS)
	if _honks >= REQUIRED_HONKS and _arrivals >= BusStop.QUEUE_SIZE:
		_enter(Stage.MAP)


func _approach_light(delta: float) -> void:
	var approach := smoothstep(0.0, 1.0, minf(1.0, _time / APPROACH_SECONDS))
	var next_progress := lerpf(START_POSITION, 0.0, approach)
	var previous_speed: float = game.speed
	game.speed = (next_progress - game.progress) / delta
	game.progress = next_progress
	game.cab.place(game.road.sample(game.progress), game.lane, false, delta)
	game.cab.update_pitch((game.speed - previous_speed) / delta, delta)
	game.cab.guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
	game.traffic.stage_opening(game.road, game.progress, approach)
	game._stream_course()
	if approach >= 0.7:
		game.rival.show()
		game.rival.progress = lerpf(-30.0, 0.8, smoothstep(0.7, 1.0, approach))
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


func _advance_countdown(delta: float) -> void:
	game.cab.guide_view(0.0, Cab.DEFAULT_LOOK_PITCH, delta)
	game.rival.rev(1.0)
	var remaining := maxi(0, ceili(COUNTDOWN_SECONDS - _time - EPSILON))
	if remaining != _count:
		_show_count(remaining)
	if remaining == 0:
		_enter(Stage.COMPLETE)
