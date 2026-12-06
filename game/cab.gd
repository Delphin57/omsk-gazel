extends Node3D

const Road = preload("res://game/road.gd")
const Passenger = preload("res://game/passenger.gd")
const VisualEffects = preload("res://game/visual_effects.gd")
const ModelParts = preload("res://game/model_parts.gd")
const CabDisplay = preload("res://game/cab_display.gd")
const CabMirrors = preload("res://game/cab_mirrors.gd")
const VehicleLights = preload("res://game/vehicle_lights.gd")
const BUS = preload("res://new_models/new_march/marshir1.fbx")
const DOOR = preload("res://new_models/gg_marchirutka_dver (2).fbx")
const MAP = preload("res://new_models/gg_marchirutka_karta (2).fbx")
const SPEEDOMETER = preload("res://new_models/gg_marchirutka_speed (2).fbx")
const MIRRORS = preload("res://new_models/new_march/marshir_zerkalo.fbx")
const MANIFEST_PANEL = preload("res://new_models/new_march/marshir_info.fbx")
const DRIVER = preload("res://new_models/derjica_za_rul (2).fbx")
const DRIVER_HONKING = preload("res://new_models/derjica_za_rul_biiib (2).fbx")

const MODEL_SCALE := 0.9
const FRONT_LENGTH := 3.07
const REAR_LENGTH := 2.37
# Collision and scoring use the hull, excluding the mirror housings and glass.
const HALF_WIDTH := 1.10
const LANE_SHIFT_SECONDS := 0.68
const FINALE_LANE_SHIFT_SECONDS := 0.52
const MERGE_BUFFER := 1.15
const DOOR_HINGE := Vector3(0.96, 1.36, -1.68)
const DOOR_STEP := Vector3(1.02, 1.02, -1.35)
const DOOR_INSIDE := Vector3(0.56, 1.18, -1.35)
const STEERING_HINT_POSITION := Vector3(-0.56, 1.82, -2.20)
const WINDSHIELD_HINT_POSITION := Vector3(-0.56, 2.00, -2.36)
const BOARDING_DIP_SECONDS := 0.32
const BOARDING_DIP_ANGLE := deg_to_rad(1.9)
const BOARDING_DIP_DROP := 0.025
const CAMERA_MOTION_RESPONSE := 8.0
const IMPACT_SPRING_RATE := 14.0
const IMPACT_IMPULSE := 26.0

@export_range(0.0, 2.0) var engine_vibration := 1.0

const MOUSE_SENSITIVITY := 0.0025
const LOOK_YAW_LIMIT := deg_to_rad(110.0)
const DEFAULT_LOOK_PITCH := 0.0
const DRIVER_EYE_POSITION := Vector3(-0.57, 1.91, -1.68)
const SEAT_ROWS := 5
const SEATS_PER_ROW := 4
const CAPACITY := SEAT_ROWS * SEATS_PER_ROW

var _head := Node3D.new()
var lane_shift_seconds := LANE_SHIFT_SECONDS
var _body := Node3D.new()
var _sway := Node3D.new()
var _camera := Camera3D.new()
var _occupants: Array[Passenger] = []
var _driver: Node3D
var _driver_honking: Node3D
var _route_display: CabDisplay
var _speedometer: CabDisplay
var _manifest: CabDisplay
var steering_hint: Marker3D
var windshield_hint: Marker3D
var map_hint: Marker3D
var speedometer_hint: Marker3D
var _lane_offset := 0.0
var _lane_start := 0.0
var _lane_target := 0.0
var _lane_shift_time := LANE_SHIFT_SECONDS
var _door := Node3D.new()
var _door_open := false
var _motion_time := 0.0
var _engine_pitch := 0.0
var _boarding_dip_time := BOARDING_DIP_SECONDS
var _shake_target := 0.0
var _shake_strength := 0.0
var _camera_effects := VisualEffects.new()
var _camera_preview := -1.0
var _shake_time := 0.0
var _sway_time := 0.0
var _impact_offset := 0.0
var _impact_velocity := 0.0
var _horn_held := false
var _horn_reply_remaining := 0.0
var headlights := VehicleLights.new()


func _ready() -> void:
	_body.name = "Body"
	add_child(_body)
	_head.name = "Head"
	_head.position = DRIVER_EYE_POSITION * MODEL_SCALE
	_body.add_child(_head)
	_camera.name = "DriverView"
	_camera.fov = 73.0
	_camera.near = 0.035
	_camera.far = 310.0
	_camera.rotation.x = DEFAULT_LOOK_PITCH
	_sway.name = "CameraSway"
	_head.add_child(_sway)
	_sway.add_child(_camera)
	_camera.make_current()
	_build_interior()


func look(motion: Vector2) -> void:
	var scaled := motion * (MOUSE_SENSITIVITY * GameSettings.look_multiplier)
	_head.rotation.y = clampf(_head.rotation.y - scaled.x, -LOOK_YAW_LIMIT, LOOK_YAW_LIMIT)
	_camera.rotation.x = clampf(_camera.rotation.x - scaled.y, -1.40, 1.40)


func guide_view(yaw: float, pitch: float, delta: float) -> void:
	var weight := 1.0 - exp(-5.0 * delta)
	_head.rotation.y = lerpf(_head.rotation.y, clampf(yaw, -LOOK_YAW_LIMIT, LOOK_YAW_LIMIT), weight)
	_camera.rotation.x = lerpf(_camera.rotation.x, pitch, weight)


func focus_on_display(speedometer: bool, delta: float) -> void:
	var face := _speedometer.surface if speedometer else _route_display.surface
	var target := face.to_global(face.get_aabb().get_center())
	var direction := _body.to_local(target) - _head.position
	guide_view(atan2(-direction.x, -direction.z), atan2(direction.y, Vector2(direction.x, direction.z).length()), delta)


func _display_hint_position(display: CabDisplay) -> Vector3:
	var face := display.surface
	return _body.to_local(face.to_global(face.get_aabb().get_center())) + Vector3.UP * 0.11


func _add_hint_marker(marker_name: String, local_position: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = marker_name
	marker.position = local_position
	_body.add_child(marker)
	return marker


func impact(strength: float) -> void:
	var impulse := clampf(strength, 0.0, 1.0) * IMPACT_IMPULSE
	_impact_velocity = minf(_impact_velocity + impulse, IMPACT_IMPULSE)


func apply_camera_effects(effects: VisualEffects, preview_speed: float) -> void:
	_camera_effects = effects
	_camera_preview = preview_speed


func next_lateral(lane: int, parked: bool, delta: float) -> float:
	var target_x := Road.PARKING_X if parked else Road.lane_center(lane)
	var elapsed := _lane_shift_time if target_x == _lane_target else 0.0
	var start := _lane_start if target_x == _lane_target else _lane_offset
	return lerpf(start, target_x, smoothstep(0.0, lane_shift_seconds, elapsed + delta))


func place(frame: Transform3D, lane: int, parked: bool, delta: float) -> void:
	var target_x := Road.PARKING_X if parked else Road.lane_center(lane)
	if target_x != _lane_target:
		_lane_start = _lane_offset
		_lane_shift_time = 0.0
		_lane_target = target_x
	_lane_offset = next_lateral(lane, parked, delta)
	_lane_shift_time = minf(lane_shift_seconds, _lane_shift_time + delta)
	transform = frame.translated_local(Vector3(_lane_offset, 0, 0))


static func has_merge_clearance(gap: float, projected_gap: float, obstacle_half_length: float) -> bool:
	var front_clearance := FRONT_LENGTH + obstacle_half_length + MERGE_BUFFER
	var rear_clearance := REAR_LENGTH + obstacle_half_length + MERGE_BUFFER
	return minf(gap, projected_gap) >= front_clearance or maxf(gap, projected_gap) <= -rear_clearance


func update_pitch(acceleration: float, delta: float) -> void:
	var target := deg_to_rad(clampf(acceleration * 0.49, -4.5, 1.5))
	_engine_pitch = lerpf(_engine_pitch, target, 1.0 - exp(-8.0 * delta))


func set_service_door(active: bool) -> void:
	_door_open = active


func board_passenger(seat_index: int, variant: int) -> void:
	var occupant := _occupants[seat_index]
	occupant.set_variant(variant)
	occupant.show()
	_boarding_dip_time = 0.0


static func boarding_dip(phase: float) -> float:
	return smoothstep(0.0, 0.28, phase) * (1.0 - smoothstep(0.28, 1.0, phase))


func disembark_passenger() -> void:
	var occupant: Passenger = _occupants.pop_front()
	occupant.hide()
	_occupants.append(occupant)


func passenger_variants(count: int) -> PackedInt32Array:
	var variants := PackedInt32Array()
	for index in count:
		variants.append(_occupants[index].variant)
	return variants


func set_horn_pose(active: bool) -> void:
	_horn_held = active
	_update_driver_pose()


func play_horn_reply(duration: float) -> void:
	_horn_reply_remaining = duration
	_update_driver_pose()


func _process(delta: float) -> void:
	_motion_time += delta
	_shake_strength = lerpf(_shake_strength, _shake_target, 1.0 - exp(-CAMERA_MOTION_RESPONSE * delta))
	var vibration := lerpf(0.28, 1.0, _shake_strength) * engine_vibration
	_boarding_dip_time = minf(BOARDING_DIP_SECONDS, _boarding_dip_time + delta)
	var dip := boarding_dip(_boarding_dip_time / BOARDING_DIP_SECONDS)
	_body.position.y = sin(_motion_time * 39.0) * 0.0035 * vibration - BOARDING_DIP_DROP * dip
	_body.rotation.x = _engine_pitch + sin(_motion_time * 35.0) * 0.0015 * vibration
	_body.rotation.z = cos(_motion_time * 31.0) * 0.0018 * vibration - BOARDING_DIP_ANGLE * dip
	var speed_motion := _camera_preview if _camera_preview >= 0.0 else _shake_strength
	_sway_time += delta * _camera_effects.sway_frequency
	_shake_time += delta * _camera_effects.shake_frequency
	var sway_amount := lerpf(_camera_effects.idle_sway, 1.0, speed_motion) * _camera_effects.camera_sway
	_sway.position.x = sin(_sway_time * 1.85) * 0.012 * sway_amount
	_sway.position.y = cos(_sway_time * 2.45) * 0.008 * sway_amount
	_sway.rotation.z = sin(_sway_time * 1.85 + 0.7) * 0.007 * sway_amount
	var shake := speed_motion * _camera_effects.camera_shake
	# Integrate the critically damped spring at the render frame rate.
	var spring := _impact_velocity + _impact_offset * IMPACT_SPRING_RATE
	var decay := exp(-IMPACT_SPRING_RATE * delta)
	_impact_offset = (_impact_offset + spring * delta) * decay
	_impact_velocity = (_impact_velocity - spring * IMPACT_SPRING_RATE * delta) * decay
	var kick := _impact_offset * _camera_effects.impact_shake
	_camera.h_offset = sin(_shake_time * 25.0) * 0.008 * shake + kick * 0.027
	_camera.v_offset = (sin(_shake_time * 34.0) + 0.3 * cos(_shake_time * 47.0)) * 0.010 * shake + kick * 0.032
	_camera.rotation.z = sin(_shake_time * 22.0) * 0.003 * shake + kick * 0.019
	_door.rotation.y = move_toward(_door.rotation.y, 1.58 if _door_open else 0.0, delta * 8.0)
	if _horn_reply_remaining > 0.0:
		_horn_reply_remaining = maxf(0.0, _horn_reply_remaining - delta)
		if _horn_reply_remaining == 0.0:
			_update_driver_pose()


func _update_driver_pose() -> void:
	var honking := _horn_held or _horn_reply_remaining > 0.0
	_driver.visible = not honking
	_driver_honking.visible = honking


func configure_route(stop_names: PackedStringArray, stop_distances: PackedFloat32Array, finish_distance: float, road_sample: Callable) -> void:
	_route_display.configure_route(stop_names, stop_distances, finish_distance, road_sample)


func power_display(speedometer: bool) -> void:
	var display := _speedometer if speedometer else _route_display
	display.power_on()


func update_displays(speed: float, progress: float, stop_index: int, status: String, departing: bool, stop_warning: bool, warning_lit: bool) -> void:
	_shake_target = smoothstep(0.0, 24.0, speed)
	_speedometer.update_speed(speed)
	_route_display.update_position(progress, stop_index, status, departing, stop_warning, warning_lit)


func update_manifest(score: int, passengers: int) -> void:
	_manifest.update_manifest(score, passengers, CAPACITY)


func _build_interior() -> void:
	# All cabin pieces share the same origin in the source files.
	var assembly := Node3D.new()
	assembly.name = "ImportedCab"
	_body.add_child(assembly)
	assembly.rotation.y = ModelParts.FORWARD_ROTATION
	assembly.scale = Vector3.ONE * MODEL_SCALE
	var body_mesh := _cabin_mesh(_mount(assembly, BUS))
	var palette: Array[Color] = [
		Color("343d40"), Color("d4a669"), Color("a6917a"), Color("596865"), Color("635052"),
	]
	for index in body_mesh.mesh.get_surface_count():
		ModelParts.paint(body_mesh, index, palette[index % palette.size()])
	_body.add_child(headlights)
	var bounds := (_body.global_transform.affine_inverse() * body_mesh.global_transform) * body_mesh.get_aabb()
	headlights.setup(bounds)
	_door.name = "ServiceDoor"
	_door.position = DOOR_HINGE
	_body.add_child(_door)
	var door_model := _mount(_door, DOOR)
	door_model.position = -DOOR_HINGE
	door_model.rotation.y = ModelParts.FORWARD_ROTATION
	door_model.scale = Vector3.ONE * MODEL_SCALE
	_cabin_mesh(door_model)
	_driver = _mount(assembly, DRIVER)
	_driver_honking = _mount(assembly, DRIVER_HONKING)
	for driver in [_driver, _driver_honking]:
		ModelParts.paint(_cabin_mesh(driver), 0, Color("697f6d"))
	set_horn_pose(false)
	_route_display = CabDisplay.new()
	_route_display.bind(_mount(assembly, MAP), CabDisplay.Kind.ROUTE)
	_speedometer = CabDisplay.new()
	_speedometer.bind(_mount(assembly, SPEEDOMETER), CabDisplay.Kind.SPEEDOMETER)
	_manifest = CabDisplay.new()
	_manifest.bind(_mount(assembly, MANIFEST_PANEL), CabDisplay.Kind.MANIFEST)
	_manifest.power_on()
	steering_hint = _add_hint_marker("SteeringHint", STEERING_HINT_POSITION * MODEL_SCALE)
	windshield_hint = _add_hint_marker("WindshieldHint", WINDSHIELD_HINT_POSITION * MODEL_SCALE)
	map_hint = _add_hint_marker("MapHint", _display_hint_position(_route_display))
	speedometer_hint = _add_hint_marker("SpeedometerHint", _display_hint_position(_speedometer))
	_build_passengers()
	var mirrors := CabMirrors.new()
	mirrors.name = "RearviewCameras"
	add_child(mirrors)
	mirrors.bind(_body, _mount(assembly, MIRRORS))


func _mount(parent: Node3D, source: PackedScene) -> Node3D:
	var part := source.instantiate() as Node3D
	parent.add_child(part)
	return part


func _cabin_mesh(part: Node3D) -> MeshInstance3D:
	var mesh := part.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh


func _build_passengers() -> void:
	var seat_x: Array[float] = [-0.82, -0.48, 0.48, 0.82]
	for row in SEAT_ROWS:
		for column in SEATS_PER_ROW:
			var occupant := Passenger.new()
			occupant.name = "Seat%d" % _occupants.size()
			occupant.position = Vector3(seat_x[column], 0.86, -0.72 + row * 0.61)
			occupant.height = 1.10
			occupant.max_width = 0.32
			occupant.render_layers = CabMirrors.CAB_LAYER
			_body.add_child(occupant)
			occupant.hide()
			_occupants.append(occupant)
