extends Node3D

const Events = preload("res://game/course_events.gd")
const Road = preload("res://game/road.gd")
const Cab = preload("res://game/cab.gd")
const Rival = preload("res://game/rival.gd")
const ModelParts = preload("res://game/model_parts.gd")
const AudioEvents = preload("res://game/audio_events.gd")
const ORB_MODEL = preload("res://new_models/models1/nlo.fbx")
const ORB_BEAM = preload("res://game/orb_beam.gdshader")

const ORB_SPEED := 32.0
const ORB_AHEAD := 18.0
const ORB_HEIGHT := 8.6
const ORB_RADIUS := 3.65
const ORB_ASCENT := 12.0
const ORB_TRANSITION_SECONDS := 1.15
const ORB_EXIT_DISTANCE := 92.0
const BEAM_RADIUS := 9.0
const BEAM_HEIGHT := 6.4
const SPLIT_SPEED := 18.0
const SPLIT_SECONDS := 1.15
const SPLIT_MERGE_DISTANCE := 82.0
const SPLIT_ENTRY_DISTANCE := 24.0
const SPLIT_VIEW_GAP := 41.0
const FINAL_SPRINT := 1120.0
const FINAL_STRETCH := 200.0
const FINAL_MARGIN := 4.0
const FINAL_MIN_PACE := 70.0 / 3.6
const FINAL_SPEED := 150.0 / 3.6

var game
var events: Events
var orb_active := false
var split_active := false
var final_time := -1.0
var _orb: Node3D
var _beam: MeshInstance3D
var _orb_visual: Node3D
var _orb_material: StandardMaterial3D
var _orb_transition := 0.0
var _beam_material: ShaderMaterial
var _beam_light: OmniLight3D
var _clones: Array[Rival] = []
var _split_leg := -1
var _split_origin := 0.0
var _split_time := 0.0
var _split_played := false
var _split_repositioned := false
var _final_lane_direction := -1
var _final_lane_wait := 0.0
var _final_entry_gap := INF


func configure(route, schedule: Events) -> void:
	game = route
	events = schedule
	for encounter in events.encounters:
		if encounter.kind == Events.Kind.SPLIT:
			_split_leg = encounter.leg
	_build_orb()


static func finale_impact_loss(speed: float) -> float:
	var kmh := speed * 3.6
	var below_120 := clampf(inverse_lerp(100.0, 120.0, kmh), 0.0, 1.0)
	var above_120 := clampf(inverse_lerp(120.0, 150.0, kmh), 0.0, 1.0)
	return (5.0 * below_120 + 10.0 * above_120) / 3.6


func advance(delta: float) -> void:
	var leg: int = game.stop_index
	var current := events.for_leg(leg)
	var leg_start: float = game._stop_distances[leg - 1] if leg > 0 else 0.0
	orb_active = current != null and current.kind == Events.Kind.ORB and leg < game._stop_distances.size()
	orb_active = orb_active and game.progress >= leg_start + 30.0 and game.progress < game._stop_distances[leg] - ORB_EXIT_DISTANCE
	_orb_transition = move_toward(_orb_transition, 1.0 if orb_active else 0.0, delta / ORB_TRANSITION_SECONDS)
	_orb.visible = _orb_transition > 0.0
	if _orb.visible:
		var opacity := smoothstep(0.0, 1.0, _orb_transition)
		var lift := (1.0 - opacity) * ORB_ASCENT
		_orb.global_position = game.road.sample(game.progress + ORB_AHEAD).origin
		_orb_visual.rotate_y(delta * 2.4)
		_orb_visual.position.y = ORB_HEIGHT + lift
		_orb_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if _orb_transition == 1.0 else BaseMaterial3D.TRANSPARENCY_ALPHA
		_orb_material.albedo_color.a = opacity
		_beam_material.set_shader_parameter("strength", opacity)
		_beam.scale.y = BEAM_HEIGHT + lift
		_beam.position.y = _beam.scale.y * 0.5 + 0.05
		_beam_light.light_energy = 1.3 * opacity
	var beam_active := orb_active and _orb_transition >= 0.92
	game.traffic.absorb_in_beam(delta, _orb.global_position, BEAM_RADIUS if beam_active else 0.0,
		_orb_visual.global_position, game.road, game.progress)

	if final_time >= 0.0:
		final_time += delta


func player_limit() -> float:
	if not split_active:
		return INF
	var marker: float = game._stop_distances[_split_leg]
	if game.rival.progress < marker - SPLIT_MERGE_DISTANCE:
		return game.rival.progress - 15.0
	# Once the formation starts merging, only copies still occupying the player's lane affect it.
	var player_x: float = game.cab._lane_offset
	var limit := INF
	for clone in _clones:
		if clone.visible and clone.progress >= game.progress and game._rival_overlaps_laterally(player_x, clone.lateral, 0.0):
			var clearance: float = game._rival_longitudinal_clearance(true, player_x, clone.lateral, 0.0)
			limit = minf(limit, clone.progress - clearance)
	return limit


func claims_platform(stop: int) -> bool:
	return stop == _split_leg and (not _split_played or split_active)


func advance_rival(delta: float) -> bool:
	if split_active:
		_advance_split(delta)
		return true
	if game.stop_index == _split_leg and not _split_played:
		return _approach_split(delta)
	if final_time >= 0.0 and not game._rival_catching_up:
		_pace_finale(delta)
		return true
	return false


func _approach_split(delta: float) -> bool:
	var rival: Rival = game.rival
	var start: float = game._stop_distances[_split_leg - 1] if _split_leg > 0 else 0.0
	var marker: float = game._stop_distances[_split_leg]
	var gap: float = rival.progress - game.progress
	var ready: bool = game.progress >= start + SPLIT_ENTRY_DISTANCE
	if ready and gap >= 12.0 and gap <= SPLIT_VIEW_GAP and not rival.at_platform:
		_start_split()
		return true
	if not _split_repositioned and (gap < -36.0 or gap > Road.SIGHT_LIMIT + 18.0):
		var lane := _split_passing_lane()
		var start_ahead: float = game.progress + Road.SIGHT_LIMIT + 10.0
		while start_ahead < marker - 100.0 and game.road.sample(start_ahead).origin.distance_to(game.cab.global_position) < Road.SIGHT_LIMIT:
			start_ahead += 12.0
		rival.progress = minf(start_ahead, marker - SPLIT_MERGE_DISTANCE - 24.0)
		rival.at_platform = false
		rival.travel_lane = lane
		rival.lateral = Road.lane_center(lane)
		rival.launch(7.0)
		rival.place_on_road(game.road, 0.0)
		_split_repositioned = true
		return true
	if gap > SPLIT_VIEW_GAP:
		var pace: float = minf(7.0, game.speed * 0.42)
		rival.progress += pace * delta
		rival.launch(pace)
		rival.place_on_road(game.road, delta)
		return true
	if not ready or rival.at_platform:
		return false
	rival.travel_lane = _split_passing_lane()
	var pace: float = maxf(Rival.CRUISE_SPEED + 8.0, game.speed + 9.0)
	var next: float = rival.progress + pace * delta
	var next_x := rival.next_lateral(delta)
	if game._rival_contact(game.cab._lane_offset, next, next_x, 0.0):
		next = rival.progress
	var room: float = game.traffic.rival_limit(rival.progress, rival.lateral)
	var before := rival.progress
	rival.progress = maxf(before, minf(next, room))
	rival.launch((rival.progress - before) / delta)
	game._place_rival(delta)
	return true


func _split_passing_lane() -> int:
	return Road.RIGHT_LANE if game.lane <= 1 else 0


func start_finale() -> void:
	final_time = 0.0
	_final_entry_gap = INF
	game.rival.at_platform = false
	game.rival.travel_lane = game._meeting_lane()
	game.rival.launch(FINAL_MIN_PACE)
	_final_lane_wait = 1.8
	game.cab.lane_shift_seconds = Cab.FINALE_LANE_SHIFT_SECONDS


func _start_split() -> void:
	split_active = true
	_split_played = true
	_split_time = 0.0
	_split_origin = game.rival.lateral
	var rival_lane := clampi(game.rival.travel_lane, 0, Road.RIGHT_LANE)
	game.rival.checkpoint = _split_leg
	game.rival.at_platform = false
	game.rival.travel_lane = rival_lane
	for lane in Road.LANE_COUNT:
		if lane == rival_lane:
			continue
		var clone := Rival.new()
		add_child(clone)
		clone.travel_lane = lane
		clone.lateral = _split_origin
		clone.progress = game.rival.progress
		clone.place_on_road(game.road, 0.0)
		_clones.append(clone)


func _advance_split(delta: float) -> void:
	_split_time += delta
	var marker: float = game._stop_distances[_split_leg]
	var speed := minf(SPLIT_SPEED, maxf(4.0, sqrt(8.0 * maxf(0.0, marker - game.rival.progress))))
	game.rival.progress = minf(marker, game.rival.progress + speed * delta)
	var spread := smoothstep(0.0, SPLIT_SECONDS, _split_time)
	var join := smoothstep(marker - SPLIT_MERGE_DISTANCE, marker - 13.0, game.rival.progress)
	game.traffic.clear_corridor(game.rival.progress - 9.0, game.rival.progress + 12.0, game.progress, game.road)
	_pose_split_vehicle(game.rival, spread, join, speed)
	for clone in _clones:
		clone.progress = game.rival.progress - 2.2 * sin(PI * spread * (1.0 - join))
		_pose_split_vehicle(clone, spread, join, speed)
		clone.scale = Vector3.ONE * lerpf(1.0, 0.52, join)
		clone.visible = join < 0.98
	if game.rival.progress >= marker:
		var waiting: int = game._platforms[_split_leg].waiting_count()
		game.rival.collect_at(marker, game.points_per_passenger, waiting)
		split_active = false
		for clone in _clones:
			clone.queue_free()
		_clones.clear()


func _pose_split_vehicle(vehicle: Rival, spread: float, join: float, speed: float) -> void:
	var lane_x := lerpf(_split_origin, Road.lane_center(vehicle.travel_lane), spread)
	vehicle.lateral = lerpf(lane_x, Road.PARKING_X, join)
	vehicle.launch(speed)
	vehicle.place_on_road(game.road, 0.0)


func _pace_finale(delta: float) -> void:
	var rival: Rival = game.rival
	var previous := rival.progress
	var remaining: float = game._finish_distance - game.progress
	var final_stretch := remaining <= FINAL_STRETCH
	if rival.time >= 0.0:
		var rollout_speed := move_toward(rival.current_speed(), Rival.CRUISE_SPEED, Rival.ACCELERATION * delta)
		rival.progress = minf(rival.progress + rollout_speed * delta, game._finish_distance + 85.0)
	elif not final_stretch:
		var target_gap := sin(final_time * 0.62) * 8.5
		var target: float = game.progress + target_gap
		var pace := clampf((target - rival.progress) * 2.5 + game.speed, FINAL_MIN_PACE, FINAL_SPEED)
		var step := minf(pace, rival.current_speed() + Rival.ACCELERATION * delta) * delta
		rival.progress += step
	else:
		if not is_finite(_final_entry_gap):
			_final_entry_gap = rival.progress - game.progress
		var lead := lerpf(_final_entry_gap, 2.5, smoothstep(0.0, 110.0, FINAL_STRETCH - remaining))
		var gap := lerpf(-FINAL_MARGIN, lead, smoothstep(0.0, 90.0, remaining))
		var correction: float = (game.progress + gap - rival.progress) * 1.8
		var pace := clampf(game.speed + correction, FINAL_MIN_PACE, FINAL_SPEED)
		rival.progress += move_toward(rival.current_speed(), pace, 2.8 * delta) * delta
	if previous < game.progress and game._rival_overlaps_laterally(game.cab._lane_offset, rival.lateral, 0.0):
		var clearance: float = game._rival_longitudinal_clearance(false, game.cab._lane_offset, rival.lateral, 0.0)
		rival.progress = minf(rival.progress, maxf(previous, game.progress - clearance))
	rival.launch(maxf(0.0, rival.progress - previous) / delta)
	if rival.time < 0.0 and rival.progress >= game._finish_distance:
		var crossing := clampf((game._finish_distance - previous) / maxf(0.001, rival.progress - previous), 0.0, 1.0)
		rival.time = game.elapsed - delta + crossing * delta
	_final_lane_wait = maxf(0.0, _final_lane_wait - delta)
	if rival.travel_lane == game.lane and (final_stretch or absf(game.progress - rival.progress) < 16.0):
		rival.travel_lane = game._meeting_lane()
	elif not final_stretch and _final_lane_wait == 0.0 and absf(rival.lateral - Road.lane_center(rival.travel_lane)) < 0.05:
		for direction in [_final_lane_direction, -_final_lane_direction]:
			var target: int = rival.travel_lane + direction
			if target < 0 or target >= Road.LANE_COUNT:
				continue
			if target == game.lane and absf(game.progress - rival.progress) < 15.0:
				continue
			rival.travel_lane = target
			_final_lane_direction = direction
			_final_lane_wait = 2.4
			break
	game._place_rival(delta)
	game._honk_rival(delta)
	var hits: int = game.traffic.scatter_in_path(rival.progress, rival.lateral, rival.half_length, rival.half_width, rival, rival.half_length)
	if hits > 0:
		var impact_speed := rival.current_speed()
		rival.launch(maxf(0.0, impact_speed - finale_impact_loss(impact_speed) * hits))
		game.audio.play(AudioEvents.Event.COLLISION)


func _build_orb() -> void:
	_orb = Node3D.new()
	_orb.name = "TrafficOrb"
	add_child(_orb)
	_orb_visual = Node3D.new()
	_orb_visual.position.y = ORB_HEIGHT
	_orb.add_child(_orb_visual)
	var model := ORB_MODEL.instantiate() as Node3D
	_orb_visual.add_child(model)
	var sphere := model.get_node("Icosphere") as MeshInstance3D
	var bounds := ModelParts.model_bounds(model)
	model.scale = Vector3.ONE * (2.0 * ORB_RADIUS / bounds.size.y)
	_orb_material = ModelParts.paint(sphere, 0, Color("322353"))
	_beam = MeshInstance3D.new()
	_beam.name = "TractorBeam"
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cone := CylinderMesh.new()
	cone.height = 1.0
	cone.bottom_radius = BEAM_RADIUS
	cone.top_radius = 0.7
	cone.radial_segments = 24
	cone.cap_bottom = false
	cone.cap_top = false
	_beam.mesh = cone
	_beam_material = ShaderMaterial.new()
	_beam_material.shader = ORB_BEAM
	_beam.material_override = _beam_material
	_orb.add_child(_beam)
	_beam_light = OmniLight3D.new()
	_beam_light.position.y = 3.0
	_beam_light.light_color = Color("a98bff")
	_beam_light.light_energy = 1.3
	_beam_light.omni_range = BEAM_RADIUS * 1.5
	_orb.add_child(_beam_light)
	_orb.hide()
