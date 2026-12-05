extends Node

const CourseEvents = preload("res://game/course_events.gd")
const RoadBlocker = preload("res://game/road_blocker.gd")
const LateRace = preload("res://game/late_race.gd")
const PlatformPass = preload("res://game/platform_pass.gd")

const STOP_WARNING := 148.0
const SECOND_SURGE_AT := 1.65

var blocker := RoadBlocker.new()
var late := LateRace.new()
var platform_pass := PlatformPass.new()
var _events: CourseEvents
var _prompt_leg := -1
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
	late.configure(game, events)


func advance(delta: float) -> void:
	var leg: int = game.stop_index
	if game.phase == game.Phase.DRIVING and leg < game._stop_distances.size() and _prompt_leg != leg:
		var distance: float = game._stop_distances[leg] - game.progress
		if distance <= STOP_WARNING:
			_prompt_leg = leg
			game.dashboard.show_intro_prompt("Въезжайте на полосу остановки справа  [D]")
	_advance_blocker(delta)
	late.advance(delta)
	if _restart_time >= 0.0:
		_restart_time += delta
		if _restart_time >= SECOND_SURGE_AT:
			_restart_time = -1.0
			game.speed_view.surge(0.94, 1.55)


func rival_assistance_allowed() -> bool:
	var leg := _events.for_leg(game.stop_index)
	return _restart_time < 0.0 and (leg == null or leg.kind != CourseEvents.Kind.BLOCKER)


func challenge_blocker() -> bool:
	return blocker.challenge(game.progress)


func restart_at_green() -> void:
	_restart_time = 0.0
	game.speed_view.surge(1.0, 1.40)


func sync_traffic() -> void:
	var encounter := _events.for_leg(game.stop_index)
	var on_blocker_leg := encounter != null and encounter.kind == CourseEvents.Kind.BLOCKER
	game.traffic.set_traffic_suppressed(on_blocker_leg or blocker.mode != RoadBlocker.Mode.OFF, game.road, game.progress)


func _advance_blocker(delta: float) -> void:
	var encounter := _events.for_leg(game.stop_index)
	var on_blocker_leg := encounter != null and encounter.kind == CourseEvents.Kind.BLOCKER
	if blocker.mode == RoadBlocker.Mode.OFF and on_blocker_leg and _blocker_leg != encounter.leg and game.progress >= encounter.distance - 105.0:
		_blocker_leg = encounter.leg
		_blocking_time = 0.0
		_headlight_prompt = false
		blocker.stage(game.road, game.traffic, game._stop_distances[_blocker_leg], game.progress, game.cab._lane_offset, game.speed)
	var before := blocker.mode
	if blocker.mode != RoadBlocker.Mode.OFF:
		blocker.advance(delta, game, game._platforms[_blocker_leg].queue_taken_by_rival)
		if blocker.mode == RoadBlocker.Mode.OFF:
			sync_traffic()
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
	var intensity: float = 0.0
	if blocker.mode == RoadBlocker.Mode.BLOCKING:
		intensity = smoothstep(6.0, 17.0, game.speed) * 0.79
	game.speed_view.set_scene_intensity(intensity)
