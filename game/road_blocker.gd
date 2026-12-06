extends Node3D

const AudioEvents = preload("res://game/audio_events.gd")
const Cab = preload("res://game/cab.gd")
const ModelParts = preload("res://game/model_parts.gd")
const Road = preload("res://game/road.gd")
const Traffic = preload("res://game/traffic.gd")
const WheelRig = preload("res://game/wheel_rig.gd")
const CAR_MODEL = preload("res://new_models/carr4 (2).fbx")

enum Mode { OFF, APPROACH, BLOCKING, CLEARING }

const SLOW_SPEED := 65.0 / 3.6
const FAST_SPEED := 86.0 / 3.6
const PACE_PERIOD := 11.0
const FREE_CRUISE_SPEED := 74.0 / 3.6
const CLEAR_SPEED := 34.0
const FOLLOW_DELAY := 0.48
const ENGAGE_GAP := 31.0
const MIN_ENGAGEMENT := 2.4
const REACTION_SECONDS := 0.75
const FOLLOW_BUFFER := 0.32
const FOLLOW_COMFORT := 0.20
const MIN_DISTANCE_SCALE := 1.0 - Road.ROAD_EDGE / Road.TURN_RADIUS
const CLEAR_MERGE_SECONDS := 1.0
const RIVAL_MERGE_GAP := 13.0
const RIVAL_LOOKAHEAD := 1.35
const LATERAL_TRACK_RATE := 1.5 * Road.LANE_WIDTH / Cab.LANE_SHIFT_SECONDS

var mode := Mode.OFF
var progress := 0.0
var lateral := 0.0
var speed := 0.0
var player_free_speed := 0.0
var half_length := 0.0
var reaction_count := 0
var _end := 0.0
var _engagement_time := 0.0
var _exit_from := 0.0
var _exit_time := 0.0
var _reaction_left := 0.0
var _deferred_motion: Array[Vector2] = []
var _follow_speed := 0.0
var _follow_lateral := 0.0
var _horn: AudioStreamPlayer3D
var _wheels := WheelRig.new()


func _ready() -> void:
	var model := ModelParts.vehicle_model(self, CAR_MODEL, 0.76)
	_horn = AudioEvents.spatial_horn(model, 1.0, -2.0)
	var bounds := ModelParts.model_bounds(model)
	half_length = bounds.size.z * 0.5
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh.get_surface_count() > 1:
			ModelParts.paint(mesh, 0, Color("d8a139"))
			ModelParts.paint(mesh, 1, Color("e9debd"))
		else:
			ModelParts.paint(mesh, 0, Color("36332b"))
	_wheels.bind(model)
	hide()


func stage(road: Road, traffic: Traffic, end: float, player_progress: float, player_lateral: float, player_speed: float) -> void:
	_end = end
	progress = player_progress + Road.SIGHT_LIMIT + 8.0
	lateral = _road_lateral(player_lateral)
	speed = 5.0
	player_free_speed = player_speed
	mode = Mode.APPROACH
	reaction_count = 0
	_reaction_left = 0.0
	_engagement_time = 0.0
	_deferred_motion.clear()
	_follow_lateral = lateral
	_follow_speed = player_speed
	_place(road, traffic)
	show()


func advance(delta: float, game, queue_taken: bool) -> void:
	if mode == Mode.OFF:
		return
	_deferred_motion.append(Vector2(_road_lateral(game.cab._lane_offset), player_free_speed))
	if _deferred_motion.size() > maxi(1, roundi(FOLLOW_DELAY / delta)):
		var delayed: Vector2 = _deferred_motion.pop_front()
		_follow_lateral = delayed.x
		_follow_speed = delayed.y
	var gap: float = progress - game.progress
	var rival = game.rival
	var rival_gap: float = progress - rival.progress
	var rival_visible: bool = rival.visible and not game.sequence.platform_pass.is_fading_or_hidden()
	if rival_visible and mode != Mode.CLEARING:
		var closing_speed: float = maxf(0.0, rival.current_speed() - speed)
		var reach := RIVAL_MERGE_GAP + closing_speed * RIVAL_LOOKAHEAD
		var separation: float = minf(absf(lateral - rival.lateral), absf(_follow_lateral - rival.lateral))
		if rival_gap >= -RIVAL_MERGE_GAP and rival_gap < reach and separation < Traffic.RIVAL_LATERAL_CLEARANCE:
			clear_after_event()
	if mode == Mode.APPROACH and gap <= ENGAGE_GAP:
		mode = Mode.BLOCKING
	if mode == Mode.BLOCKING:
		_engagement_time += delta
		if _engagement_time >= MIN_ENGAGEMENT and (queue_taken or game.progress >= _end - 15.0):
			clear_after_event()
	_reaction_left = maxf(0.0, _reaction_left - delta)
	var next_x := _follow_lateral
	var requested_speed := 7.0
	if mode == Mode.BLOCKING:
		var phase := fposmod(_engagement_time, PACE_PERIOD)
		var surge := smoothstep(2.6, 4.0, phase) * (1.0 - smoothstep(5.8, 7.2, phase))
		var pace := lerpf(SLOW_SPEED, FAST_SPEED, surge)
		var pace_at_pedals := pace + minf(0.0, _follow_speed - FREE_CRUISE_SPEED)
		var pull_ahead := 2.4 * _reaction_left / REACTION_SECONDS
		var leash_speed := _follow_speed + (ENGAGE_GAP + 3.0 - gap) * 0.65
		requested_speed = maxf(0.0, minf(pace_at_pedals + pull_ahead, leash_speed))
	elif mode == Mode.CLEARING:
		var left_edge := Road.lane_center(0)
		requested_speed = CLEAR_SPEED if absf(lateral - left_edge) < 0.08 else maxf(speed, FREE_CRUISE_SPEED)
		_exit_time = minf(CLEAR_MERGE_SECONDS, _exit_time + delta)
		next_x = lerpf(_exit_from, left_edge, smoothstep(0.0, CLEAR_MERGE_SECONDS, _exit_time))
	var next_lateral := move_toward(lateral, next_x, LATERAL_TRACK_RATE * delta)
	var before_separation: float = absf(lateral - rival.lateral)
	var after_separation: float = absf(next_lateral - rival.lateral)
	var enters_rival_lane := after_separation < minf(before_separation, Traffic.RIVAL_LATERAL_CLEARANCE)
	if rival_visible and enters_rival_lane and absf(rival_gap) < RIVAL_MERGE_GAP:
		next_lateral = lateral
	var limit: float = game.traffic.front_limit(progress, lateral)
	if rival_visible and rival.progress > progress and minf(before_separation, after_separation) < Traffic.RIVAL_LATERAL_CLEARANCE:
		var room: float = rival.progress - progress - Traffic.CAR_SPACING
		requested_speed = minf(requested_speed, rival.current_speed() + maxf(0.0, room) * 0.85)
		limit = minf(limit, rival.progress - half_length - rival.half_length - 0.4)
	var acceleration := 6.0 if mode == Mode.CLEARING or requested_speed < speed else 3.4
	speed = move_toward(speed, requested_speed, acceleration * delta)
	var step := maxf(0.0, minf(speed * delta, limit - progress))
	progress += step
	_wheels.roll(step)
	speed = step / delta
	if game.traffic.can_merge(progress, next_lateral, lateral):
		lateral = next_lateral
	if mode == Mode.CLEARING and absf(game.progress - progress) > Road.BUILD_AHEAD:
		mode = Mode.OFF
		hide()
		game.traffic.track_blocker(INF, INF)
		return
	_place(game.road, game.traffic)


func challenge(driver_progress: float, driver_lateral: float, front_length: float) -> bool:
	var gap := progress - driver_progress
	if (mode != Mode.BLOCKING or gap < 0.0 or gap > front_length + half_length + 9.0
			or absf(lateral - _road_lateral(driver_lateral)) >= Traffic.RIVAL_LATERAL_CLEARANCE):
		return false
	reaction_count += 1
	if _reaction_left == 0.0 and not _horn.playing and DisplayServer.get_name() != "headless":
		_horn.play()
	_reaction_left = REACTION_SECONDS
	return true


func player_limit(player_progress: float, player_lateral: float, road: Road) -> float:
	if mode == Mode.OFF or progress < player_progress:
		return INF
	if mode == Mode.BLOCKING or absf(lateral - player_lateral) < Traffic.RIVAL_LATERAL_CLEARANCE:
		var clearance := Cab.FRONT_LENGTH + half_length + FOLLOW_BUFFER
		var path_x := _road_lateral((player_lateral + lateral) * 0.5)
		var front := road.sample(progress, path_x).origin
		var near := clearance
		if front.distance_to(road.sample(progress - near, path_x).origin) >= clearance - 0.001:
			return progress - near
		# Measure across the bend so the safe gap grows smoothly as the leader enters it.
		var far := clearance / MIN_DISTANCE_SCALE
		for sample in 9:
			var middle := (near + far) * 0.5
			if front.distance_to(road.sample(progress - middle, path_x).origin) < clearance:
				near = middle
			else:
				far = middle
		return progress - far
	return INF


func _road_lateral(at: float) -> float:
	return clampf(at, Road.lane_center(0), Road.lane_center(Road.RIGHT_LANE))


func blocks_player_merge(player_progress: float, from_x: float, to_x: float) -> bool:
	if not _enters_lane(from_x, to_x):
		return false
	var gap := progress - player_progress
	return not Cab.has_merge_clearance(gap, gap, half_length)


func clear_after_event() -> void:
	if mode == Mode.APPROACH or mode == Mode.BLOCKING:
		mode = Mode.CLEARING
		_exit_from = lateral
		_exit_time = 0.0


func give_way_on_departure(player_progress: float, lane_x: float) -> void:
	var gap := progress - player_progress
	if absf(lateral - lane_x) < Traffic.RIVAL_LATERAL_CLEARANCE and not Cab.has_merge_clearance(gap, gap, half_length):
		clear_after_event()


func blocks_rival_merge(rival_progress: float, from_x: float, to_x: float) -> bool:
	return _enters_lane(from_x, to_x) and absf(progress - rival_progress) < RIVAL_MERGE_GAP


func _enters_lane(from_x: float, to_x: float) -> bool:
	return (
		mode != Mode.OFF
		and absf(to_x - lateral) < Traffic.RIVAL_LATERAL_CLEARANCE
		and absf(from_x - lateral) >= Traffic.RIVAL_LATERAL_CLEARANCE
	)


func _place(road: Road, traffic: Traffic) -> void:
	transform = road.sample(progress, lateral)
	traffic.track_blocker(progress, lateral)
