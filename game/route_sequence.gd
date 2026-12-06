extends Node

const CourseEvents = preload("res://game/course_events.gd")
const RoadBlocker = preload("res://game/road_blocker.gd")
const LateRace = preload("res://game/late_race.gd")
const PlatformPass = preload("res://game/platform_pass.gd")

const REMATCH_HEAD_START_SECONDS := 1.65
const LEAD_BEFORE_ORB := 45.0

var blocker := RoadBlocker.new()
var late := LateRace.new()
var platform_pass := PlatformPass.new()
var _events: CourseEvents
var _blocker_leg := -1
var _rematch_head_start := 0.0

@onready var game = get_parent()


func _ready() -> void:
	blocker.name = "RoadBlocker"
	add_child(blocker)
	add_child(late)


func configure(events: CourseEvents) -> void:
	_events = events
	late.configure(game, events)


func advance(delta: float) -> void:
	_advance_blocker(delta)
	late.advance(delta)
	_rematch_head_start = maxf(0.0, _rematch_head_start - delta)


func rival_assistance_allowed() -> bool:
	var leg := _events.for_leg(game.stop_index)
	return _rematch_head_start == 0.0 and (leg == null or leg.kind != CourseEvents.Kind.BLOCKER)


func restart_at_green() -> void:
	_rematch_head_start = REMATCH_HEAD_START_SECONDS


func rival_limit_before_orb() -> float:
	var next := _events.for_leg(game.stop_index + 1)
	if next != null and next.kind == CourseEvents.Kind.ORB and game.stop_index < game._stop_distances.size():
		return game._stop_distances[game.stop_index] + LEAD_BEFORE_ORB
	return INF


func sync_traffic() -> void:
	var encounter := _events.for_leg(game.stop_index)
	var on_blocker_leg := encounter != null and encounter.kind == CourseEvents.Kind.BLOCKER
	if not on_blocker_leg:
		blocker.clear_after_event()
	game.traffic.set_traffic_suppressed(on_blocker_leg, game.road, game.progress)


func _advance_blocker(delta: float) -> void:
	var encounter := _events.for_leg(game.stop_index)
	var on_blocker_leg := encounter != null and encounter.kind == CourseEvents.Kind.BLOCKER
	if blocker.mode == RoadBlocker.Mode.OFF and on_blocker_leg and _blocker_leg != encounter.leg and game.progress >= encounter.distance - 105.0:
		_blocker_leg = encounter.leg
		blocker.stage(game.road, game.traffic, game._stop_distances[_blocker_leg], game.progress, game.cab._lane_offset, game.speed)
	if blocker.mode != RoadBlocker.Mode.OFF:
		blocker.advance(delta, game, game._platforms[_blocker_leg].queue_taken_by_rival)
		if blocker.mode == RoadBlocker.Mode.OFF:
			sync_traffic()
