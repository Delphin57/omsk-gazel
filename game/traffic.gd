extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")
const Cab = preload("res://game/cab.gd")
const ModelParts = preload("res://game/model_parts.gd")
const VehicleLights = preload("res://game/vehicle_lights.gd")
const WheelRig = preload("res://game/wheel_rig.gd")
const CAR_MODELS: Array[PackedScene] = [
	preload("res://new_models/carr1 (2).fbx"), preload("res://new_models/carr2 (2).fbx"),
	preload("res://new_models/carr3 (2).fbx"), preload("res://new_models/carr4 (2).fbx"),
	preload("res://new_models/carr5 (2).fbx"), preload("res://new_models/carr6 (2).fbx"),
]

const TRAFFIC_SPEED_MIN := 40.0 / 3.6
const TRAFFIC_SPEED_MAX := 70.0 / 3.6
const HORN_SPEED_BONUS := 2.7
const HORN_DURATION := 3.0
const CAR_SPACING := 8.0
const RIVAL_LATERAL_CLEARANCE := 2.2
const SPAWN_SPACING := 19.0
const SPAWN_DISTANCE := 84.0
const FAR_AHEAD := 220.0
const FAR_BEHIND := -180.0
const CARS_PER_LANE := 7
const OPENING_FINAL_GAPS := [47.0, -12.0, 54.0]
const CAR_MERGE_SECONDS := 1.35
const FLIGHT_SECONDS := 1.15


class Car:
	var model: Node3D
	var body: MeshInstance3D
	var headlights: VehicleLights
	var wheels := WheelRig.new()
	var swallowed := false
	var color: StandardMaterial3D
	var horn_color: StandardMaterial3D
	var half_length: float
	var half_width: float
	var lane: int
	var slot: int
	var gap: float
	var speed: float
	var current_speed: float
	var lateral: float
	var merge_start: float
	var merge_time := CAR_MERGE_SECONDS
	var merge_cooldown: float
	var boost_left := 0.0
	var touching := false
	var scatter_side := 0.0
	var scatter_time := 0.0

	func in_flow() -> bool:
		return model.visible and not swallowed and scatter_side == 0.0

	func occupies_lane(index: int) -> bool:
		return lane == index or absf(lateral - Road.lane_center(index)) < RIVAL_LATERAL_CLEARANCE


var _cars: Array[Car] = []
var _opening_cars: Array[Car] = []
var _reference_progress := 0.0
var _rival_progress := INF
var _rival_lateral := INF
var _blocker_progress := INF
var _blocker_lateral := INF
var _clear_left_from := INF
var _clear_left_until := -INF
var _clear_pass_lane := -1
var _clear_pass_range := Vector2(INF, -INF)
var _finale := false
var _next_scatter_side := -1.0
var _rng := RandomNumberGenerator.new()
var _paint: Array[Color] = [
	Color("d66e54"), Color("d8ab56"), Color("64a3b2"), Color("77a789"), Color("bac9ce"),
]


func _ready() -> void:
	_rng.seed = 5520
	for lane in Road.LANE_COUNT:
		for slot in CARS_PER_LANE:
			var car := Car.new()
			car.lane = lane
			car.lateral = Road.lane_center(lane)
			car.merge_start = car.lateral
			car.merge_cooldown = _rng.randf_range(12.0, 30.0)
			car.slot = slot
			car.gap = 20.0 + lane * 6.0 + slot * 51.0
			car.speed = _rng.randf_range(TRAFFIC_SPEED_MIN, TRAFFIC_SPEED_MAX)
			car.current_speed = car.speed
			var variant := (lane * CARS_PER_LANE + slot) % CAR_MODELS.size()
			car.model = ModelParts.vehicle_model(self, CAR_MODELS[variant], 0.86)
			car.model.name = "Car_%d_%d" % [lane, slot]
			var bounds := ModelParts.model_bounds(car.model)
			car.half_length = bounds.size.z * 0.5
			car.half_width = bounds.size.x * 0.5
			for child in car.model.find_children("*", "MeshInstance3D", true, false):
				var mesh := child as MeshInstance3D
				if mesh.mesh.get_surface_count() > 1:
					car.body = mesh
					car.color = ModelParts.paint(mesh, 0, _paint[(lane + slot * 3) % _paint.size()])
					car.horn_color = car.color.duplicate() as StandardMaterial3D
					car.horn_color.emission_enabled = true
					car.horn_color.emission = Color("fce073")
					car.horn_color.emission_energy_multiplier = 0.38
					ModelParts.paint(mesh, 1, Color("e3dfcc"))
				else:
					ModelParts.paint(mesh, 0, Color("25292d"))
			car.headlights = VehicleLights.new()
			car.model.add_child(car.headlights)
			car.headlights.setup(bounds)
			car.wheels.bind(car.model)
			_cars.append(car)
			if lane != Road.RIGHT_LANE - 1 and slot == 0:
				_opening_cars.append(car)


func stage_opening(road: Road, progress: float, approach: float) -> void:
	for car in _cars:
		car.model.visible = _opening_cars.has(car)
	for index in _opening_cars.size():
		var car := _opening_cars[index]
		car.gap = lerpf(-20.0 + index * 6.0, OPENING_FINAL_GAPS[index], approach) - progress
	place_cars(road, progress)


func start_race(road: Road, progress: float) -> void:
	for car in _cars:
		if not car.model.visible:
			var side := 1.0 if car.slot < 4 else -1.0
			car.gap = side * (SPAWN_DISTANCE + (car.slot % 4) * 32.0 + car.lane * 2.0)
			if car.lane == Road.RIGHT_LANE - 2 and car.slot in [1, 2, 3]:
				car.gap += 22.0
			if car.slot == 0:
				car.gap = Road.SIGHT_LIMIT
				car.speed = TRAFFIC_SPEED_MIN
				car.current_speed = car.speed
		car.model.show()
	place_cars(road, progress)


func overtaking_lane(rival_progress: float, lane: int, player_progress: float, player_lane: int) -> int:
	var room := minf(55.0, _space_ahead(rival_progress, lane))
	if lane == player_lane and player_progress > rival_progress:
		room = minf(room, player_progress - rival_progress)
	var best := lane
	var best_space := room
	var open_lane := lane
	var open_space := 38.0
	for candidate in [lane - 1, lane + 1]:
		if candidate < 0 or candidate >= Road.LANE_COUNT:
			continue
		if candidate == player_lane and absf(rival_progress - player_progress) < 24.0:
			continue
		if not can_merge(rival_progress, Road.lane_center(candidate)):
			continue
		var space := _space_ahead(rival_progress, candidate)
		if candidate == player_lane and player_progress > rival_progress:
			space = minf(space, player_progress - rival_progress)
		if space > maxf(room + 7.0, best_space):
			best = candidate
			best_space = space
		if space > open_space:
			open_lane = candidate
			open_space = space
	return open_lane if best == lane else best


func _space_ahead(rival_progress: float, lane: int, ignored: Car = null) -> float:
	var space := INF
	if absf(Road.lane_center(lane) - _blocker_lateral) < RIVAL_LATERAL_CLEARANCE and _blocker_progress > rival_progress:
		space = _blocker_progress - rival_progress
	for car in _cars:
		if car == ignored or not car.in_flow() or not car.occupies_lane(lane):
			continue
		var offset := _reference_progress + car.gap - rival_progress
		if offset > 0.0:
			space = minf(space, offset)
	return space


func can_merge(progress: float, lateral: float, previous_lateral: float = INF) -> bool:
	for car in _cars:
		if not car.in_flow():
			continue
		var lane_x := car.lateral
		if absf(lane_x - lateral) < RIVAL_LATERAL_CLEARANCE and absf(lane_x - previous_lateral) >= RIVAL_LATERAL_CLEARANCE:
			if absf(_reference_progress + car.gap - progress) < CAR_SPACING + 1.5:
				return false
	return true


func front_limit(progress: float, lateral: float) -> float:
	var limit := INF
	for car in _cars:
		if not car.in_flow():
			continue
		if absf(car.lateral - lateral) < RIVAL_LATERAL_CLEARANCE:
			var car_progress := _reference_progress + car.gap
			if car_progress > progress:
				limit = minf(limit, car_progress - CAR_SPACING)
	return limit


func rival_limit(progress: float, lateral: float) -> float:
	var limit := front_limit(progress, lateral)
	if absf(lateral - _blocker_lateral) < RIVAL_LATERAL_CLEARANCE and _blocker_progress > progress:
		limit = minf(limit, _blocker_progress - CAR_SPACING)
	return limit


func track_blocker(progress: float, lateral: float) -> void:
	_blocker_progress = progress
	_blocker_lateral = lateral


func lane_clear_for_player(lane: int, progress: float, speed: float, duration: float) -> bool:
	for car in _cars:
		if not car.in_flow() or not car.occupies_lane(lane):
			continue
		var gap := _reference_progress + car.gap - progress
		var boost_distance := HORN_SPEED_BONUS * minf(car.boost_left, duration)
		var forecast_speed := car.current_speed if gap > 0.0 else car.speed
		var projected_gap := gap + (forecast_speed - speed) * duration + (0.0 if gap > 0.0 else boost_distance)
		if not Cab.has_merge_clearance(gap, projected_gap, car.half_length):
			return false
	return true


func player_limit(progress: float, lateral: float) -> float:
	var limit := INF
	for car in _cars:
		var car_progress := _reference_progress + car.gap
		if car.in_flow() and absf(car.lateral - lateral) < Cab.HALF_WIDTH + car.half_width and car_progress >= progress:
			limit = minf(limit, car_progress - Cab.FRONT_LENGTH - car.half_length - 0.12)
	return maxf(progress, limit)


func blocks_player_merge(progress: float, from: float, to: float) -> bool:
	for car in _cars:
		if not car.in_flow():
			continue
		var width := Cab.HALF_WIDTH + car.half_width
		if absf(car.lateral - from) >= width and absf(car.lateral - to) < width:
			var gap := _reference_progress + car.gap - progress
			if not Cab.has_merge_clearance(gap, gap, car.half_length):
				return true
	return false


func boost_car_ahead(lane: int, driver_progress: float, reach: float = INF) -> bool:
	var closest: Car
	for car in _cars:
		var gap := _reference_progress + car.gap - driver_progress
		if car.in_flow() and car.occupies_lane(lane) and gap > 0.0 and gap <= reach and (closest == null or car.gap < closest.gap):
			closest = car
	if closest == null:
		return false
	closest.boost_left = HORN_DURATION
	if closest.body != null:
		closest.body.set_surface_override_material(0, closest.horn_color)
	return true


func advance(delta: float, player_lateral: float, player_speed: float, parked: bool, road: Road, progress: float, rival_progress: float, rival_lateral: float) -> bool:
	_cars.sort_custom(func(a: Car, b: Car) -> bool: return a.gap > b.gap)
	_rival_progress = rival_progress
	_rival_lateral = rival_lateral
	for car in _cars:
		if car.in_flow():
			_advance_merge(car, delta, progress, player_lateral, player_speed)
	var leaders: Array[Car] = []
	var collided := false
	for car in _cars:
		if car.swallowed:
			car.gap += _reference_progress - progress
			continue
		var boosted_seconds := minf(car.boost_left, delta)
		var previous_position := _reference_progress + car.gap
		if car.scatter_side != 0.0:
			_advance_scattered(car, delta, previous_position - progress)
			continue
		var desired_gap := previous_position - progress + car.speed * delta + HORN_SPEED_BONUS * boosted_seconds
		if previous_position <= rival_progress and absf(car.lateral - rival_lateral) < RIVAL_LATERAL_CLEARANCE:
			desired_gap = minf(desired_gap, rival_progress - progress - CAR_SPACING)
		if previous_position <= _blocker_progress and absf(car.lateral - _blocker_lateral) < RIVAL_LATERAL_CLEARANCE:
			desired_gap = minf(desired_gap, _blocker_progress - progress - CAR_SPACING)
		var ahead := previous_position >= _reference_progress
		var contact_gap := (Cab.FRONT_LENGTH if ahead else Cab.REAR_LENGTH) + car.half_length + 0.12
		var closed := _reserved_range(car.lane)
		if previous_position < closed.x:
			desired_gap = minf(desired_gap, closed.x - progress - CAR_SPACING)
		for leader in leaders:
			if absf(leader.lateral - car.lateral) < leader.half_width + car.half_width + 0.18:
				desired_gap = minf(desired_gap, leader.gap - CAR_SPACING)
		var traffic_gap := maxf(previous_position - progress, desired_gap)
		if not parked and absf(car.lateral - player_lateral) < Cab.HALF_WIDTH + car.half_width:
			if (ahead and traffic_gap < contact_gap + 0.55) or (not ahead and traffic_gap > -contact_gap):
				collided = collided or not car.touching
				car.touching = true
			elif absf(traffic_gap) > contact_gap + 0.7:
				car.touching = false
			if not ahead:
				traffic_gap = minf(traffic_gap, -contact_gap)
		else:
			car.touching = false
		car.gap = traffic_gap
		var distance := maxf(0.0, progress + car.gap - previous_position)
		car.current_speed = distance / delta
		car.wheels.roll(distance)
		leaders.append(car)
		car.boost_left -= boosted_seconds
		if car.body != null and boosted_seconds > 0.0 and car.boost_left <= 0.0:
			car.body.set_surface_override_material(0, car.color)
	for car in _cars:
		var behind := car.gap < (FAR_BEHIND if car.scatter_side == 0.0 else -Road.SIGHT_LIMIT - 12.0)
		if not car.swallowed and (behind or (not _finale and car.gap > FAR_AHEAD)):
			_recycle(car, -1.0 if car.gap > FAR_AHEAD else 1.0, progress)
	place_cars(road, progress)
	return collided


func _advance_merge(car: Car, delta: float, progress: float, player_lateral: float, player_speed: float) -> void:
	if car.merge_time < CAR_MERGE_SECONDS:
		car.merge_time = minf(CAR_MERGE_SECONDS, car.merge_time + delta)
		car.lateral = lerpf(car.merge_start, Road.lane_center(car.lane), smoothstep(0.0, CAR_MERGE_SECONDS, car.merge_time))
		return
	car.merge_cooldown -= delta
	if car.merge_cooldown > 0.0:
		return
	car.merge_cooldown = _rng.randf_range(14.0, 32.0)
	if absf(car.gap) > Road.SIGHT_LIMIT + 28.0:
		return
	var origin := _reference_progress + car.gap
	var first := -1 if _rng.randf() < 0.5 else 1
	for direction in [first, -first]:
		var target: int = car.lane + direction
		if target < 0 or target >= Road.LANE_COUNT or not _car_lane_is_clear(car, target, progress, player_lateral, player_speed):
			continue
		var room := _space_ahead(origin, target, car)
		var current_room := _space_ahead(origin, car.lane, car)
		if room < minf(26.0, current_room + 5.0):
			continue
		car.merge_start = car.lateral
		car.merge_time = 0.0
		car.lane = target
		return


func _car_lane_is_clear(car: Car, lane: int, player_progress: float, player_lateral: float, player_speed: float) -> bool:
	var center := Road.lane_center(lane)
	var at := _reference_progress + car.gap
	var after := at + car.speed * CAR_MERGE_SECONDS
	var closed := _reserved_range(lane)
	if at < closed.y + CAR_SPACING and after > closed.x - CAR_SPACING:
		return false
	if absf(center - _blocker_lateral) < RIVAL_LATERAL_CLEARANCE and absf(at - _blocker_progress) < 34.0:
		return false
	if absf(center - _rival_lateral) < RIVAL_LATERAL_CLEARANCE and absf(at - _rival_progress) < 36.0:
		return false
	if absf(center - player_lateral) < RIVAL_LATERAL_CLEARANCE:
		var gap := player_progress - at
		var future_gap := gap + (player_speed - car.speed) * CAR_MERGE_SECONDS
		if not Cab.has_merge_clearance(-gap, -future_gap, car.half_length):
			return false
	for other in _cars:
		if other == car or not other.in_flow() or not other.occupies_lane(lane):
			continue
		var gap := other.gap - car.gap
		var future_gap := gap + (other.current_speed - car.speed) * CAR_MERGE_SECONDS
		var spacing := CAR_SPACING + 2.0
		if minf(gap, future_gap) < spacing and maxf(gap, future_gap) > -spacing:
			return false
	return true


func place_cars(road: Road, progress: float) -> void:
	_reference_progress = progress
	for car in _cars:
		if car.swallowed:
			continue
		car.model.transform = road.sample(progress + car.gap, car.lateral)
		if car.scatter_side != 0.0:
			var flight := car.scatter_time / FLIGHT_SECONDS
			var lift := sin(PI * flight)
			car.model.translate_object_local(Vector3(car.scatter_side * 13.0 * flight, 3.8 * lift, 0.0))
			car.model.rotate_object_local(Vector3.UP, car.scatter_side * flight * 2.6)
			car.model.rotate_object_local(Vector3.FORWARD, car.scatter_side * (lift * 3.5 + flight * 1.1))
		car.headlights.set_beam_visible(car.in_flow() and absf(car.gap) < 38.0)


func stage_finale(road: Road, progress: float) -> void:
	_finale = true
	for index in _cars.size():
		var car := _cars[index]
		car.lane = index % Road.LANE_COUNT
		var slot := index / float(Road.LANE_COUNT)
		var gap := 18.0 + car.lane * 5.0 + floorf(slot) * 31.0
		_reset_car(car, gap, _rng.randf_range(7.5, 11.0))
	place_cars(road, progress)


func scatter_in_rival_path(rival_progress: float, rival_lateral: float, half_length: float) -> int:
	var hits := 0
	for car in _cars:
		if not car.in_flow() or absf(car.lateral - rival_lateral) >= RIVAL_LATERAL_CLEARANCE:
			continue
		var gap := _reference_progress + car.gap - rival_progress
		if gap >= -car.half_length and gap <= half_length + car.half_length + 1.0:
			car.scatter_side = _next_scatter_side
			car.scatter_time = 0.0
			car.touching = false
			_next_scatter_side = -_next_scatter_side
			hits += 1
	return hits


func _advance_scattered(car: Car, delta: float, gap: float) -> void:
	var step := minf(delta, FLIGHT_SECONDS - car.scatter_time)
	car.scatter_time += step
	car.gap = gap + step * lerpf(19.0, 0.0, car.scatter_time / FLIGHT_SECONDS)


func reserve_left(from_progress: float, until_progress: float, player_progress: float) -> void:
	_clear_left_from = from_progress
	_clear_left_until = until_progress
	for car in _cars:
		if car.in_flow() and car.occupies_lane(0) and _in_left_reservation(player_progress + car.gap):
			_recycle(car, 1.0, player_progress)


func release_left() -> void:
	_clear_left_from = INF
	_clear_left_until = -INF


func reserve_passing_lane(lane: int, from_progress: float, until_progress: float, player_progress: float) -> void:
	_clear_pass_lane = lane
	_clear_pass_range = Vector2(from_progress, until_progress)
	for car in _cars:
		if car.in_flow() and car.occupies_lane(lane) and _in_reservation(lane, player_progress + car.gap):
			_recycle(car, 1.0, player_progress)


func release_passing_lane() -> void:
	_clear_pass_lane = -1
	_clear_pass_range = Vector2(INF, -INF)


func _reserved_range(lane: int) -> Vector2:
	if lane == _clear_pass_lane:
		return _clear_pass_range
	if lane == 0:
		return Vector2(_clear_left_from, _clear_left_until)
	return Vector2(INF, -INF)


func _in_reservation(lane: int, progress: float) -> bool:
	var closed := _reserved_range(lane)
	return progress >= closed.x and progress <= closed.y


func _in_left_reservation(progress: float) -> bool:
	return progress >= _clear_left_from and progress <= _clear_left_until


func _recycle(car: Car, direction: float, player_progress: float) -> void:
	var gap := direction * (SPAWN_DISTANCE + _rng.randf_range(0, 8))
	while not _spawn_clear(car, gap, player_progress):
		gap += direction * SPAWN_SPACING
	var speed := _rng.randf_range(7.5, 12.0) if _finale else _rng.randf_range(TRAFFIC_SPEED_MIN, TRAFFIC_SPEED_MAX)
	_reset_car(car, gap, speed)


func _reset_car(car: Car, gap: float, speed: float) -> void:
	car.gap = gap
	car.speed = speed
	car.current_speed = speed
	car.lateral = Road.lane_center(car.lane)
	car.merge_start = car.lateral
	car.merge_time = CAR_MERGE_SECONDS
	car.merge_cooldown = _rng.randf_range(14.0, 32.0)
	car.touching = false
	car.boost_left = 0.0
	car.swallowed = false
	car.scatter_side = 0.0
	car.scatter_time = 0.0
	car.model.show()
	if car.body != null:
		car.body.set_surface_override_material(0, car.color)


func _spawn_clear(car: Car, gap: float, player_progress: float) -> bool:
	var position := player_progress + gap
	if _in_reservation(car.lane, position):
		return false
	if absf(Road.lane_center(car.lane) - _rival_lateral) < RIVAL_LATERAL_CLEARANCE:
		if absf(position - _rival_progress) < SPAWN_SPACING:
			return false
	if absf(Road.lane_center(car.lane) - _blocker_lateral) < RIVAL_LATERAL_CLEARANCE:
		if absf(position - _blocker_progress) < SPAWN_SPACING:
			return false
	for other in _cars:
		if other != car and other.in_flow() and other.occupies_lane(car.lane) and absf(gap - other.gap) < SPAWN_SPACING:
			return false
	return true


func absorb_ahead(delta: float, reach: float, target: Vector3, road: Road, progress: float) -> int:
	var absorbed := 0
	for car in _cars:
		if car.in_flow() and car.gap > 4.0 and car.gap < reach:
			car.swallowed = true
			absorbed += 1
		if not car.swallowed:
			continue
		car.headlights.set_beam_visible(false)
		car.model.position = car.model.position.lerp(target, minf(1.0, delta * 7.0))
		car.model.scale *= exp(-delta * 5.0)
		if car.model.scale.x < 0.14:
			_recycle(car, -1.0, progress)
			car.model.transform = road.sample(progress + car.gap, car.lateral)
	return absorbed


func clear_corridor(from: float, to: float, progress: float, road: Road) -> void:
	for car in _cars:
		if car.in_flow() and progress + car.gap >= from and progress + car.gap <= to:
			_recycle(car, -1.0, progress)
			car.model.transform = road.sample(progress + car.gap, car.lateral)
