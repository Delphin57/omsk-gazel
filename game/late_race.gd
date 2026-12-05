extends Node3D

const Events = preload("res://game/course_events.gd")
const Road = preload("res://game/road.gd")
const Rival = preload("res://game/rival.gd")
const Blocks = preload("res://game/blocks.gd")
const AudioEvents = preload("res://game/audio_events.gd")

const ORB_SPEED := 32.0
const SPLIT_SPEED := 18.0
const FINAL_SPRINT := 1120.0

var game
var events: Events
var orb_active := false
var split_active := false
var final_time := -1.0
var _orb: Node3D
var _clones: Array[Rival] = []
var _split_leg := -1
var _empty_leg := -1
var _final_lane_direction := -1
var _final_lane_wait := 0.0


func configure(route, schedule: Events) -> void:
	game = route
	events = schedule
	for encounter in events.encounters:
		if encounter.kind == Events.Kind.SPLIT:
			_split_leg = encounter.leg
			if encounter.leg + 1 < game._stop_distances.size():
				_empty_leg = encounter.leg + 1
	_build_orb()


func advance(delta: float) -> void:
	var leg: int = game.stop_index
	var current := events.for_leg(leg)
	var leg_start: float = game._stop_distances[leg - 1] if leg > 0 else 0.0
	if current != null and current.kind == Events.Kind.ORB:
		var before := orb_active
		orb_active = game.progress >= leg_start + 30.0 and game.progress < game._stop_distances[leg] - 25.0
		if orb_active and not before:
			game.dashboard.show_intro_prompt("ШАР РАСЧИЩАЕТ ДОРОГУ   [W] ГАЗ")
			game.speed_view.surge(1.0, 1.35)
		elif before and not orb_active:
			game.dashboard.show_intro_prompt("")
	else:
		orb_active = false
	_orb.visible = orb_active
	if orb_active:
		_orb.global_position = game.road.sample(game.progress + 34.0).origin + Vector3.UP * 3.0
		_orb.rotate_y(delta * 2.4)
	game.traffic.absorb_ahead(delta, 58.0 if orb_active else 0.0, _orb.global_position, game.road, game.progress)

	if current != null and current.kind == Events.Kind.SPLIT and not split_active and not game._platforms[leg].queue_taken_by_rival:
		if game.progress >= leg_start + 24.0 and game.rival.progress > game.progress + 11.0:
			_start_split()
	if leg == _empty_leg:
		game.rival.hide()
	elif not game.rival.visible and current != null and current.kind == Events.Kind.FINALE:
		_stage_finale(current.distance)
	if final_time >= 0.0:
		final_time += delta


func approach_hold() -> float:
	if game.stop_index == _empty_leg and game.lane != Road.RIGHT_LANE:
		return game._stop_distances[_empty_leg] - 15.0
	return INF


func skip_platform() -> bool:
	return game.stop_index == _split_leg and game._platforms[_split_leg].queue_taken_by_rival


func player_limit() -> float:
	if split_active:
		return game.rival.progress - 15.0
	return INF


func advance_rival(delta: float) -> bool:
	if game.stop_index == _empty_leg:
		game.rival.progress = game.progress - 150.0
		return true
	if game.stop_index == _split_leg and game.rival.at_platform and game.rival.checkpoint == _split_leg:
		game._place_rival(delta)
		return true
	if split_active:
		var marker: float = game._stop_distances[_split_leg]
		game.rival.progress = minf(marker, game.rival.progress + SPLIT_SPEED * delta)
		game.traffic.clear_corridor(game.rival.progress - 9.0, game.rival.progress + 12.0, game.progress, game.road)
		game.rival.place_on_road(game.road, 0.0)
		for clone in _clones:
			clone.progress = game.rival.progress
			clone.place_on_road(game.road, 0.0)
		if game.rival.progress >= marker:
			game.rival.collect_at(marker, game.points_per_passenger)
			split_active = false
			for clone in _clones:
				clone.hide()
			game.dashboard.show_intro_prompt("")
		return true
	if final_time >= 0.0:
		_pace_finale(delta)
		return true
	return false


func start_finale() -> void:
	final_time = 0.0
	game.rival.travel_lane = maxi(0, game.rival.travel_lane)
	_final_lane_wait = 1.8
	game.speed_view.surge(1.0, 1.5)


func _start_split() -> void:
	split_active = true
	var rival_lane: int = game.rival.travel_lane
	game.rival.lateral = Road.lane_center(rival_lane)
	for lane in Road.LANE_COUNT:
		if lane == rival_lane:
			continue
		var clone := Rival.new()
		add_child(clone)
		clone.travel_lane = lane
		clone.lateral = Road.lane_center(lane)
		_clones.append(clone)
	game.dashboard.show_intro_prompt("СОПЕРНИК ЗАНЯЛ ВСЕ ПОЛОСЫ")
	game.speed_view.surge(0.9, 1.1)


func _stage_finale(line: float) -> void:
	game.rival.checkpoint = game._stop_distances.size()
	game.rival.at_platform = false
	game.rival.progress = line - 16.0
	game.rival.travel_lane = Road.RIGHT_LANE - 1
	game.rival.lateral = Road.lane_center(game.rival.travel_lane)
	game.rival.launch(0.0)
	game.rival.place_on_road(game.road, 0.0)
	game.rival.show()


func _pace_finale(delta: float) -> void:
	var rival: Rival = game.rival
	var previous := rival.progress
	if rival.time >= 0.0:
		rival.progress = minf(rival.progress + Rival.CRUISE_SPEED * delta, game._finish_distance + 85.0)
	elif game._finish_distance - game.progress > 48.0:
		var target_gap := sin(final_time * 0.62) * 8.5
		var target: float = game.progress + target_gap
		var step := clampf((target - rival.progress) * 2.5 * delta + game.speed * delta, 0.0, 31.0 * delta)
		rival.progress = minf(game.progress + 9.8, rival.progress + step)
	else:
		rival.progress += 21.0 * delta
	if previous < game.progress and game._rival_overlaps_laterally(game.cab._lane_offset, rival.lateral, 0.0):
		var clearance: float = game._rival_longitudinal_clearance(false, game.cab._lane_offset, rival.lateral, 0.0)
		rival.progress = minf(rival.progress, maxf(previous, game.progress - clearance))
	rival.launch(maxf(0.0, rival.progress - previous) / delta)
	if rival.time < 0.0 and rival.progress >= game._finish_distance:
		var crossing := clampf((game._finish_distance - previous) / maxf(0.001, rival.progress - previous), 0.0, 1.0)
		rival.time = game.elapsed - delta + crossing * delta
	_final_lane_wait = maxf(0.0, _final_lane_wait - delta)
	if _final_lane_wait == 0.0 and absf(rival.lateral - Road.lane_center(rival.travel_lane)) < 0.05:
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
	if game.traffic.scatter_in_rival_path(rival.progress, rival.lateral, rival.half_length) > 0:
		game.audio.play(AudioEvents.Event.COLLISION)
		game.speed_view.surge(0.55, 0.48)


func _build_orb() -> void:
	_orb = Node3D.new()
	_orb.name = "TrafficOrb"
	add_child(_orb)
	var sphere := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 2.55
	shape.height = 5.1
	sphere.mesh = shape
	var surface := Blocks.material(Color("322353"))
	surface.emission_enabled = true
	surface.emission = Color("7a51cc")
	surface.emission_energy_multiplier = 1.25
	sphere.material_override = surface
	_orb.add_child(sphere)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.84
	torus.outer_radius = 3.02
	ring.mesh = torus
	ring.rotation.z = 0.36
	ring.material_override = surface
	_orb.add_child(ring)
	_orb.hide()
