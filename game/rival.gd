extends Node3D

signal queue_collected(stop_index: int)

const ModelParts = preload("res://game/model_parts.gd")
const MINIBUS = preload("res://new_models/marchirutka_protivnik (2).fbx")
const Road = preload("res://game/road.gd")
const Cab = preload("res://game/cab.gd")
const VehicleLights = preload("res://game/vehicle_lights.gd")
const WheelRig = preload("res://game/wheel_rig.gd")
const BusStop = preload("res://game/bus_stop.gd")
const InterfaceFont = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

const LANE := 2
const CRUISE_SPEED := 20.0
const ACCELERATION := 4.0
const BRAKING := 4.8
const DEPARTURE_CUE_DISTANCE := 12.0
const LANE_DRIFT_SPEED := 5.4

@export_range(0.0, 2.0) var engine_vibration := 1.0

var progress := -19.0
var checkpoint := 0
var at_platform := false
var score := 0
var passengers := 0
var time := -1.0
var travel_lane := LANE
var lateral := Road.lane_center(LANE)
var cruise_target := CRUISE_SPEED
var traffic_limit := INF
var half_length := 0.0
var half_width := 0.0
var drift_yaw := 0.0

var _speed := 0.0
var _horn := AudioStreamPlayer3D.new()
var _passing_sound := AudioStreamPlayer3D.new()
var _model: Node3D
var _wheels := WheelRig.new()
var _wheel_progress := -19.0
var _motion_time := 0.0
var _rev_strength := 0.0


func _ready() -> void:
	var model := ModelParts.vehicle_model(self, MINIBUS, 0.83)
	_model = model
	model.name = "Minibus"
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var hull := mesh.get_aabb().get_longest_axis_size() > 0.04
		ModelParts.paint(mesh, 0, Color("945abb") if hull else Color("292b30"))
	var marking := Label3D.new()
	marking.text = "СОПЕРНИК"
	marking.font = InterfaceFont
	marking.font_size = 36
	marking.pixel_size = 0.011
	marking.outline_size = 4
	var bounds := ModelParts.model_bounds(model)
	half_length = bounds.size.z * 0.5
	half_width = bounds.size.x * 0.5
	var headlights := VehicleLights.new()
	model.add_child(headlights)
	headlights.setup(bounds)
	_wheels.bind(model)
	marking.position = Vector3(0, bounds.end.y * 0.62, bounds.end.z + 0.015)
	model.add_child(marking)
	_horn.name = "Horn"
	_horn.stream = preload("res://audio/horn.wav")
	_horn.unit_size = 12.0
	_horn.pitch_scale = 0.85
	_horn.volume_db = -3.0
	add_child(_horn)
	_passing_sound.name = "PassingEngine"
	_passing_sound.stream = preload("res://audio/rival_pass.wav")
	_passing_sound.unit_size = 9.0
	_passing_sound.max_distance = 55.0
	_passing_sound.volume_db = -1.0
	add_child(_passing_sound)
	position.x = Road.lane_center(LANE)
	position.z = -progress


func _process(delta: float) -> void:
	_motion_time += delta
	_rev_strength = move_toward(_rev_strength, 0.0, delta * 2.0)
	var moving := smoothstep(2.0, 13.0, _speed) if visible and not at_platform else 0.0
	_model.position.x = (sin(_motion_time * 4.7) + 0.4 * sin(_motion_time * 7.3)) * moving * 0.13
	_model.position.y = sin(_motion_time * 41.0) * (0.008 + 0.021 * _rev_strength) * engine_vibration
	_model.rotation.x = sin(_motion_time * 37.0) * (0.003 + 0.013 * _rev_strength) * engine_vibration
	_model.rotation.y = cos(_motion_time * 4.7) * moving * 0.027
	_model.rotation.z = sin(_motion_time * 32.0) * 0.003 * engine_vibration


func rev(intensity: float) -> void:
	_rev_strength = intensity


func launch(speed: float) -> void:
	_speed = speed
	_rev_strength = 0.0


func current_speed() -> float:
	return _speed


func honk() -> void:
	if DisplayServer.get_name() != "headless":
		_horn.play()


func play_pass() -> void:
	if DisplayServer.get_name() != "headless":
		_passing_sound.play()


func advance(
	delta: float,
	clock: float,
	player_progress: float,
	stops: PackedFloat32Array,
	player_served: Array[bool],
	finish_distance: float,
	points_per_passenger: int,
	missed_stop_penalty: int,
) -> void:
	if time >= 0.0:
		# Roll out from under the finish marker after the recorded crossing.
		progress = minf(progress + CRUISE_SPEED * delta, minf(finish_distance + 120.0, maxf(progress, traffic_limit)))
	elif at_platform:
		if stops[checkpoint] - player_progress <= DEPARTURE_CUE_DISTANCE:
			at_platform = false
			checkpoint += 1
			travel_lane = LANE
	else:
		var stopping_point := INF
		if checkpoint < stops.size() and not player_served[checkpoint]:
			stopping_point = stops[checkpoint]
		_roll(delta, stopping_point)
		if checkpoint < stops.size() and progress >= stops[checkpoint]:
			if player_served[checkpoint]:
				score = maxi(0, score - missed_stop_penalty)
				honk()
				checkpoint += 1
			else:
				collect_at(stops[checkpoint], points_per_passenger)
				# Leave right away when the player is already in the approach zone.
				if stops[checkpoint] - player_progress <= DEPARTURE_CUE_DISTANCE:
					at_platform = false
					checkpoint += 1
					travel_lane = LANE
		if progress >= finish_distance:
			time = clock


func collect_at(distance: float, points_per_passenger: int) -> void:
	progress = distance
	at_platform = true
	_speed = 0.0
	var exits := mini(passengers, BusStop.QUEUE_SIZE)
	score += exits * points_per_passenger
	passengers = mini(Cab.CAPACITY, passengers - exits + BusStop.QUEUE_SIZE)
	queue_collected.emit(checkpoint)


func approach_signal(delta: float, distance: float, next_lane: int) -> void:
	travel_lane = next_lane
	_roll(delta, distance)


func _roll(delta: float, stopping_point: float) -> void:
	var previous_speed := _speed
	_speed = move_toward(_speed, cruise_target, ACCELERATION * delta)
	if stopping_point != INF:
		var gap := stopping_point - progress
		if gap <= 0.0:
			_speed = 0.0
			return
		var projected_step := (previous_speed + _speed) * 0.5 * delta
		var approach_speed := sqrt(2.0 * BRAKING * maxf(0.0, gap - projected_step))
		_speed = minf(_speed, maxf(approach_speed, previous_speed - BRAKING * delta))
	var next_progress := progress + (previous_speed + _speed) * 0.5 * delta
	if next_progress > traffic_limit and traffic_limit < stopping_point:
		var clear_step := maxf(0.0, traffic_limit - progress)
		progress += clear_step
		_speed = minf(_speed, clear_step / delta)
	elif next_progress >= stopping_point - 0.025:
		progress = stopping_point
		_speed = 0.0
	else:
		progress = next_progress


func next_lateral(delta: float) -> float:
	var target_x := Road.PARKING_X if at_platform else lane_target(travel_lane)
	return move_toward(lateral, target_x, LANE_DRIFT_SPEED * delta)


static func lane_target(lane: int) -> float:
	return -Road.PARKING_X if lane < 0 else Road.lane_center(lane)


func place_on_road(road: Road, delta: float) -> void:
	drift_yaw = 0.0
	lateral = next_lateral(delta)
	transform = road.sample(progress, lateral)
	_roll_wheels()


func drift_position(anchor: float, fraction: float) -> Vector2:
	var merge := smoothstep(0.18, 0.83, fraction)
	var distance := anchor + lerpf(-1.5, 28.0, smoothstep(0.23, 1.0, fraction))
	return Vector2(lerpf(-76.0, Road.lane_center(0), merge), distance)


func drift_angle(fraction: float) -> float:
	var merge := smoothstep(0.18, 0.83, fraction)
	return lerpf(-PI * 0.5, 0.0, merge) + 0.45 * sin(PI * smoothstep(0.53, 1.0, fraction))


func place_drift(road: Road, offset: Vector2, yaw: float) -> void:
	_speed = CRUISE_SPEED
	lateral = offset.x
	progress = offset.y
	drift_yaw = yaw
	transform = road.sample(progress, lateral).rotated_local(Vector3.UP, yaw)
	_roll_wheels()


func _roll_wheels() -> void:
	var distance := progress - _wheel_progress
	if absf(distance) < 4.0:
		_wheels.roll(distance)
	_wheel_progress = progress
