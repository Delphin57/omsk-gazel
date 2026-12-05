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

const BLOCK_SPEED := 16.8
const CLEAR_SPEED := 70.0 / 3.6
const REACTION_SECONDS := 0.75
const NEAR_STOP := 53.0
const TRACK_RATE := 22.0

var mode := Mode.OFF
var progress := 0.0
var lateral := 0.0
var speed := 0.0
var half_length := 0.0
var reaction_count := 0
var _end := 0.0
var _trigger := 0.0
var _exit_lane := 0
var _reaction_left := 0.0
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


func stage(road: Road, traffic: Traffic, trigger: float, end: float, player_progress: float, lane: int) -> void:
	_trigger = trigger
	_end = end
	progress = maxf(trigger + 12.0, player_progress + Road.SIGHT_LIMIT + 8.0)
	lateral = Road.lane_center(lane)
	while not traffic.can_merge(progress, lateral):
		progress += Traffic.SPAWN_SPACING
	speed = 5.0
	mode = Mode.APPROACH
	reaction_count = 0
	_reaction_left = 0.0
	_place(road, traffic)
	show()


func advance(delta: float, game, queue_taken: bool) -> void:
	if mode == Mode.OFF:
		return
	var gap: float = progress - game.progress
	if mode == Mode.APPROACH and (game.progress >= _trigger or gap <= 40.0):
		mode = Mode.BLOCKING
	if mode == Mode.BLOCKING and queue_taken and _end - game.progress <= NEAR_STOP:
		mode = Mode.CLEARING
		_exit_lane = game.lane - 1 if game.lane == Road.RIGHT_LANE else game.lane + 1
	_reaction_left = maxf(0.0, _reaction_left - delta)
	_brake_lights.emission_energy_multiplier = lerpf(0.55, 2.45, _reaction_left / REACTION_SECONDS)
	var lane_goal: int = _exit_lane if mode == Mode.CLEARING else game.lane
	var lean := -1.0 if reaction_count % 2 == 0 else 1.0
	var wiggle := lean * sin(_reaction_left * 12.0) * 0.26 * (_reaction_left / REACTION_SECONDS)
	var target_x := Road.lane_center(lane_goal) + wiggle
	var next_x := move_toward(lateral, target_x, TRACK_RATE * delta)
	var requested_speed := 7.0
	if mode == Mode.BLOCKING:
		requested_speed = minf(BLOCK_SPEED - _reaction_left * 1.8, maxf(8.0, game.speed + (18.0 - gap) * 0.65))
	elif mode == Mode.CLEARING:
		requested_speed = CLEAR_SPEED
	speed = move_toward(speed, requested_speed, 9.0 * delta)
	var limit: float = game.traffic.front_limit(progress, lateral)
	if mode != Mode.CLEARING:
		limit = minf(limit, _end - 7.0)
	var rival = game.rival
	if rival.progress > progress and absf(rival.lateral - lateral) < Traffic.RIVAL_LATERAL_CLEARANCE:
		limit = minf(limit, rival.progress - Traffic.CAR_SPACING)
	var step := maxf(0.0, minf(speed * delta, limit - progress))
	progress += step
	_wheels.roll(step)
	speed = step / delta
	var near_rival: bool = absf(progress - rival.progress) < Traffic.CAR_SPACING and absf(next_x - rival.lateral) < Traffic.RIVAL_LATERAL_CLEARANCE
	if not near_rival and game.traffic.can_merge(progress, next_x, lateral):
		lateral = next_x
	if mode == Mode.CLEARING and absf(game.progress - progress) > Road.BUILD_AHEAD:
		mode = Mode.OFF
		hide()
		game.traffic.track_blocker(INF, INF)
		return
	_place(game.road, game.traffic)


func challenge(player_progress: float) -> bool:
	if mode != Mode.BLOCKING or progress - player_progress > 49.0:
		return false
	reaction_count += 1
	_reaction_left = REACTION_SECONDS
	return true


func player_limit(player_progress: float, player_lateral: float) -> float:
	if mode == Mode.OFF or progress < player_progress:
		return INF
	if mode != Mode.BLOCKING and absf(lateral - player_lateral) >= Traffic.RIVAL_LATERAL_CLEARANCE:
		return INF
	return progress - Cab.FRONT_LENGTH - half_length - 0.24


func blocks_player_merge(player_progress: float, from_x: float, to_x: float) -> bool:
	if not _enters_lane(from_x, to_x):
		return false
	var gap := progress - player_progress
	return not Cab.has_merge_clearance(gap, gap, half_length)


func blocks_rival_merge(rival_progress: float, from_x: float, to_x: float) -> bool:
	return _enters_lane(from_x, to_x) and absf(progress - rival_progress) < Traffic.CAR_SPACING


func _enters_lane(from_x: float, to_x: float) -> bool:
	return (
		mode != Mode.OFF
		and absf(to_x - lateral) < Traffic.RIVAL_LATERAL_CLEARANCE
		and absf(from_x - lateral) >= Traffic.RIVAL_LATERAL_CLEARANCE
	)


func _place(road: Road, traffic: Traffic) -> void:
	transform = road.sample(progress, lateral)
	traffic.track_blocker(progress, lateral)
