extends Node3D

signal queue_collected(stop_index: int, boarded: int, exited: int)

const ModelParts = preload("res://game/model_parts.gd")
const MINIBUS = preload("res://new_models/marchirutka_protivnik (2).fbx")
const IDLE_SOUND = preload("res://audio/new/dvigotel_protivnika_stoit.ogg")
const DRIVING_SOUND = preload("res://audio/new/dvig_final_.ogg")
const REV_SOUND = preload("res://audio/new/gaz_protivnik.ogg")
const PASS_SOUND = preload("res://audio/new/zvuk_pronosa.ogg")
const REV_GAIN := 0.40
const FINALE_REV_GAIN := REV_GAIN / 2.0
const DRIVING_GAIN := 0.25
const FINALE_DRIVING_GAIN := 0.50
const Road = preload("res://game/road.gd")
const Cab = preload("res://game/cab.gd")
const WheelRig = preload("res://game/wheel_rig.gd")
const BusStop = preload("res://game/bus_stop.gd")
const AudioEvents = preload("res://game/audio_events.gd")
const RivalRockets = preload("res://game/rival_rockets.gd")

const LANE := 2
const CRUISE_SPEED := 20.0
const ACCELERATION := 4.0
const BRAKING := 4.8
const PLATFORM_SECONDS := 3.8
const LANE_DRIFT_SPEED := 5.4

class FadeSurface:
	var mesh: MeshInstance3D
	var index: int
	var original: Material
	var faded: StandardMaterial3D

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
var acceleration := ACCELERATION
var traffic_limit := INF
var half_length := 0.0
var half_width := 0.0
var drift_yaw := 0.0
var in_finale := false

var _speed := 0.0
var _horn: AudioStreamPlayer3D
var _passing_sound: AudioStreamPlayer3D
var _idle_sound: AudioStreamPlayer3D
var _driving_sound: AudioStreamPlayer3D
var _rev_sound: AudioStreamPlayer3D
var _idle_gain := 0.0
var _driving_mix := 0.0
var _rev_gain := 0.0
var _rev_sample_gain := REV_GAIN
var _model: Node3D
var _rockets: RivalRockets
var _wheels := WheelRig.new()
var _wheel_progress := -19.0
var _motion_time := 0.0
var _rev_strength := 0.0
var _platform_left := 0.0
var _platform_boarded := 0
var _fade_surfaces: Array[FadeSurface] = []
var _fading := false


func _ready() -> void:
	var model := ModelParts.vehicle_model(self, MINIBUS, 0.83)
	_model = model
	model.name = "Minibus"
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var hull := mesh.get_aabb().get_longest_axis_size() > 0.04
		ModelParts.paint(mesh, 0, Color("945abb") if hull else Color("292b30"))
	var bounds := ModelParts.model_bounds(model)
	half_length = bounds.size.z * 0.5 - 0.10
	half_width = bounds.size.x * 0.5 - 0.08
	_wheels.bind(model)
	_horn = AudioEvents.spatial_horn(self, 0.84, 3.0, AudioEvents.RIVAL_HORN)
	_passing_sound = _engine_sound("PassingEngine", PASS_SOUND, 1.0, 55.0)
	_idle_sound = _engine_sound("IdleEngine", IDLE_SOUND, -80.0, 39.0)
	_driving_sound = _engine_sound("DrivingEngine", DRIVING_SOUND, -80.0, 55.0)
	_rev_sound = _engine_sound("RevEngine", REV_SOUND, -80.0, 55.0)
	position.x = Road.lane_center(LANE)
	position.z = -progress


func _engine_sound(player_name: String, sample: AudioStream, volume_db: float, reach: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = player_name
	player.stream = sample
	player.unit_size = 16.0
	player.max_distance = reach
	player.volume_db = volume_db
	AudioEvents.add_effect_player(self, player)
	return player


func _process(delta: float) -> void:
	_mix_engine(delta)
	_motion_time += delta
	_rev_strength = move_toward(_rev_strength, 0.0, delta * 2.0)
	var moving := smoothstep(2.0, 13.0, _speed) if visible and not at_platform else 0.0
	var dip := 0.0
	if at_platform and _platform_boarded > 0:
		var phase := maxf(0.0, 1.0 - _platform_left / PLATFORM_SECONDS) * _platform_boarded
		dip = Cab.boarding_dip(fposmod(phase, 1.0))
	_model.position.x = (sin(_motion_time * 4.7) + 0.4 * sin(_motion_time * 7.3)) * moving * 0.13
	_model.position.y = sin(_motion_time * 41.0) * (lerpf(0.002, 0.008, moving) + 0.021 * _rev_strength) * engine_vibration - Cab.BOARDING_DIP_DROP * dip
	_model.rotation.x = sin(_motion_time * 37.0) * (lerpf(0.001, 0.003, moving) + 0.013 * _rev_strength) * engine_vibration
	_model.rotation.y = cos(_motion_time * 4.7) * moving * 0.027
	_model.rotation.z = sin(_motion_time * 32.0) * lerpf(0.001, 0.003, moving) * engine_vibration - Cab.BOARDING_DIP_ANGLE * dip


func _mix_engine(delta: float) -> void:
	if not AudioEvents.effects_enabled():
		return
	var audible := is_visible_in_tree() and not _fading
	var stopped := audible and _speed < 0.45
	var revving := stopped and _rev_sound.playing
	_rev_gain = move_toward(_rev_gain, 1.0 if revving else 0.0, delta * 4.0)
	_rev_sound.volume_db = linear_to_db(maxf(0.0001, _rev_gain * _rev_sample_gain))
	if _rev_sound.playing and not revving and _rev_gain == 0.0:
		_rev_sound.stop()
	var idle := stopped and not revving
	if idle and not _idle_sound.playing:
		_idle_sound.play()
	_idle_gain = move_toward(_idle_gain, 1.1 if idle else 0.0, delta * 4.0)
	_idle_sound.volume_db = linear_to_db(maxf(0.0001, _idle_gain))
	if not idle and _idle_gain == 0.0:
		_idle_sound.stop()
	var driving := audible and not stopped
	if driving and not _driving_sound.playing:
		_driving_sound.play()
	var driving_target := smoothstep(0.45, 3.5, _speed) if driving else 0.0
	_driving_mix = move_toward(_driving_mix, driving_target, delta * 4.0)
	var driving_gain := FINALE_DRIVING_GAIN if in_finale else DRIVING_GAIN
	_driving_sound.volume_db = linear_to_db(maxf(0.0001, _driving_mix * driving_gain))
	if _driving_sound.playing and not driving and _driving_mix == 0.0:
		_driving_sound.stop()


func rev(intensity: float) -> void:
	_rev_strength = intensity


func play_rev(finale_signal: bool = false) -> void:
	_rev_sample_gain = FINALE_REV_GAIN if finale_signal else REV_GAIN
	if AudioEvents.effects_enabled() and not _rev_sound.playing:
		_rev_sound.play()
		rev(0.9)


func launch(speed: float) -> void:
	_speed = speed
	_rev_strength = 0.0


func start_finale() -> void:
	in_finale = true
	if _rockets == null:
		_rockets = RivalRockets.new()
		_rockets.name = "RocketEngines"
		_model.add_child(_rockets)


func deploy_rockets() -> void:
	_rockets.deploy()


func stop_rocket_exhaust() -> void:
	_rockets.stop_exhaust()


func current_speed() -> float:
	return _speed


func honk() -> void:
	AudioEvents.play_effect(_horn)


func play_pass() -> void:
	AudioEvents.play_effect(_passing_sound)


func set_visual_alpha(alpha: float) -> void:
	visible = alpha > 0.0
	if alpha >= 1.0:
		if _fading:
			for surface in _fade_surfaces:
				surface.mesh.set_surface_override_material(surface.index, surface.original)
		_fading = false
		return
	if _fade_surfaces.is_empty():
		for node in _model.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			for index in mesh.mesh.get_surface_count():
				var source := mesh.get_active_material(index) as StandardMaterial3D
				if source == null:
					continue
				var surface := FadeSurface.new()
				surface.mesh = mesh
				surface.index = index
				surface.original = mesh.get_surface_override_material(index)
				surface.faded = source.duplicate() as StandardMaterial3D
				surface.faded.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_fade_surfaces.append(surface)
	for surface in _fade_surfaces:
		surface.faded.albedo_color.a = alpha
		if not _fading:
			surface.mesh.set_surface_override_material(surface.index, surface.faded)
	_fading = true


func skip_platform(sound: bool = true) -> void:
	if sound:
		honk()
	checkpoint += 1


func advance(
	delta: float,
	clock: float,
	stops: PackedFloat32Array,
	platform: BusStop,
	finish_distance: float,
	points_per_passenger: int,
) -> void:
	if time >= 0.0:
		# Roll out from under the finish marker after the recorded crossing.
		progress = minf(progress + CRUISE_SPEED * delta, minf(finish_distance + 120.0, maxf(progress, traffic_limit)))
	elif at_platform:
		_platform_left -= delta
		if _platform_left <= 0.0:
			at_platform = false
			checkpoint += 1
			travel_lane = Road.BUS_LANE
	else:
		var wants_platform := platform != null
		var stopping_point := stops[checkpoint] if wants_platform else INF
		_roll(delta, stopping_point)
		if checkpoint < stops.size() and progress >= stops[checkpoint]:
			if wants_platform and absf(lateral - Road.PARKING_X) <= 0.34:
				collect_at(stops[checkpoint], points_per_passenger, platform.waiting_count())
			elif not wants_platform:
				skip_platform()
		if progress >= finish_distance:
			time = clock


func collect_at(distance: float, points_per_passenger: int, waiting: int) -> void:
	progress = distance
	at_platform = true
	_platform_left = PLATFORM_SECONDS
	travel_lane = Road.BUS_LANE
	_speed = 0.0
	var exits := BusStop.roll_exit_count(passengers)
	_platform_boarded = waiting
	score += exits * points_per_passenger + _platform_boarded * BusStop.BOARDING_POINTS
	passengers += _platform_boarded - exits
	queue_collected.emit(checkpoint, _platform_boarded, exits)


func wait_for_unloading(seconds: float) -> void:
	_platform_left += seconds


func approach_signal(delta: float, distance: float, next_lane: int) -> void:
	travel_lane = next_lane
	_roll(delta, distance)


func _roll(delta: float, stopping_point: float) -> void:
	var previous_speed := _speed
	_speed = move_toward(_speed, cruise_target, acceleration * delta)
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
	return Road.lane_center(lane)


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
