extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Cab = preload("res://game/cab.gd")
const ModelParts = preload("res://game/model_parts.gd")
const Road = preload("res://game/road.gd")
const Traffic = preload("res://game/traffic.gd")
const VehicleLights = preload("res://game/vehicle_lights.gd")
const WheelRig = preload("res://game/wheel_rig.gd")
const CAR_MODEL = preload("res://new_models/carr4 (2).fbx")

enum Mode { OFF, APPROACH, BLOCKING, CLEARING }

const SPEED_DIFFERENCE := 10.0 / 3.6
const CLEAR_SPEED := 34.0
const FOLLOW_DELAY := 0.48
const ENGAGE_GAP := 31.0
const MIN_ENGAGEMENT := 2.4
const REACTION_SECONDS := 0.75
const FOLLOW_BUFFER := 1.8
const FOLLOW_COMFORT := 0.9
const MIN_DISTANCE_SCALE := 1.0 - Road.ROAD_EDGE / Road.TURN_RADIUS
const CLEAR_MERGE_SECONDS := 1.0
const RIVAL_MERGE_GAP := 13.0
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
var _exit_lane := 0
var _exit_from := 0.0
var _exit_time := 0.0
var _reaction_left := 0.0
var _deferred_motion: Array[Vector2] = []
var _follow_speed := 0.0
var _follow_lateral := 0.0
var _brake_lights: StandardMaterial3D
var _wheels := WheelRig.new()


func _ready() -> void:
	var model := ModelParts.vehicle_model(self, CAR_MODEL, 0.76)
	var bounds := ModelParts.model_bounds(model)
	half_length = bounds.size.z * 0.5
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh.get_surface_count() > 1:
			ModelParts.paint(mesh, 0, Color("d8a139"))
			ModelParts.paint(mesh, 1, Color("e9debd"))
		else:
			ModelParts.paint(mesh, 0, Color("36332b"))
	var headlights := VehicleLights.new()
	model.add_child(headlights)
	headlights.setup(bounds)
	_wheels.bind(model)
	_brake_lights = Blocks.material(Color("e64535"))
	_brake_lights.emission_enabled = true
	_brake_lights.emission = Color("ff392a")
	for side in [-1.0, 1.0]:
		var rear := Vector3(side * bounds.size.x * 0.36, bounds.size.y * 0.33, bounds.end.z + 0.035)
		Blocks.box(model, "BrakeLamp", Vector3(bounds.size.x * 0.14, 0.12, 0.085), rear, _brake_lights)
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
	if mode == Mode.APPROACH and gap <= ENGAGE_GAP:
		mode = Mode.BLOCKING
	if mode == Mode.BLOCKING:
		_engagement_time += delta
		if _engagement_time >= MIN_ENGAGEMENT and (queue_taken or game.progress >= _end - 15.0):
			mode = Mode.CLEARING
			var lane: int = mini(game.lane, Road.RIGHT_LANE)
			_exit_lane = lane - 1 if lane > 0 else 1
			_exit_from = lateral
			_exit_time = 0.0
	_reaction_left = maxf(0.0, _reaction_left - delta)
	_brake_lights.emission_energy_multiplier = lerpf(0.55, 2.45, _reaction_left / REACTION_SECONDS)
	var next_x := _follow_lateral
	var requested_speed := 7.0
	if mode == Mode.BLOCKING:
		requested_speed = maxf(0.0, _follow_speed - SPEED_DIFFERENCE)
	elif mode == Mode.CLEARING:
		requested_speed = CLEAR_SPEED
		_exit_time = minf(CLEAR_MERGE_SECONDS, _exit_time + delta)
		next_x = lerpf(_exit_from, Road.lane_center(_exit_lane), smoothstep(0.0, CLEAR_MERGE_SECONDS, _exit_time))
	var limit: float = game.traffic.front_limit(progress, lateral)
	var rival = game.rival
	if rival.progress > progress and absf(rival.lateral - lateral) < Traffic.RIVAL_LATERAL_CLEARANCE:
		var room: float = rival.progress - progress - Traffic.CAR_SPACING
		requested_speed = minf(requested_speed, rival.current_speed() + maxf(0.0, room) * 0.85)
		limit = minf(limit, rival.progress - half_length - rival.half_length - 0.4)
	var acceleration := 6.0 if mode == Mode.CLEARING or requested_speed < speed else 3.4
	speed = move_toward(speed, requested_speed, acceleration * delta)
	var step := maxf(0.0, minf(speed * delta, limit - progress))
	progress += step
	_wheels.roll(step)
	speed = step / delta
	var near_rival: bool = absf(progress - rival.progress) < Traffic.CAR_SPACING and absf(next_x - rival.lateral) < Traffic.RIVAL_LATERAL_CLEARANCE
	if not near_rival and game.traffic.can_merge(progress, next_x, lateral):
		lateral = move_toward(lateral, next_x, LATERAL_TRACK_RATE * delta)
	if mode == Mode.CLEARING and absf(game.progress - progress) > Road.BUILD_AHEAD:
		mode = Mode.OFF
		hide()
		game.traffic.track_blocker(INF, INF)
		return
	_place(game.road, game.traffic)


func challenge(player_progress: float) -> bool:
	if mode != Mode.BLOCKING or progress < player_progress or progress - player_progress > Cab.FRONT_LENGTH + half_length + 9.0:
		return false
	reaction_count += 1
	_reaction_left = REACTION_SECONDS
	return true


func player_limit(player_progress: float, player_lateral: float) -> float:
	if mode == Mode.OFF or progress < player_progress:
		return INF
	if mode == Mode.BLOCKING or absf(lateral - player_lateral) < Traffic.RIVAL_LATERAL_CLEARANCE:
		# Use the tightest curve to keep the safe gap constant across bend boundaries.
		var clearance := (Cab.FRONT_LENGTH + half_length + FOLLOW_BUFFER) / MIN_DISTANCE_SCALE
		return progress - clearance
	return INF


func _road_lateral(at: float) -> float:
	return clampf(at, Road.lane_center(0), Road.lane_center(Road.RIGHT_LANE))


func blocks_player_merge(player_progress: float, from_x: float, to_x: float) -> bool:
	if not _enters_lane(from_x, to_x):
		return false
	var gap := progress - player_progress
	return not Cab.has_merge_clearance(gap, gap, half_length)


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
