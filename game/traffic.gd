extends Node3D

signal player_infraction
signal player_collision

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")
const Cab = preload("res://game/cab.gd")
const ModelParts = preload("res://game/model_parts.gd")
const WheelRig = preload("res://game/wheel_rig.gd")
const AudioEvents = preload("res://game/audio_events.gd")
const EXPLOSION_SHEET = preload("res://textures/finale_explosion.png")
const EXPLOSION_TILE := 80
const EXPLOSION_ANIMATION := &"burst"
const CAR_MODELS: Array[PackedScene] = [
	preload("res://new_models/carr1 (2).fbx"), preload("res://new_models/carr2 (2).fbx"),
	preload("res://new_models/carr3 (2).fbx"), preload("res://new_models/carr4 (2).fbx"),
	preload("res://new_models/carr5 (2).fbx"), preload("res://new_models/carr6 (2).fbx"),
]

const TRAFFIC_SPEED_MIN := 40.0 / 3.6
const TRAFFIC_SPEED_MAX := 70.0 / 3.6
const HORN_SPEED_BONUS := 5.2
const HORN_DURATION := 3.0
const CAR_SPACING := 8.0
const RIVAL_LATERAL_CLEARANCE := 2.2
const SPAWN_SPACING := 19.0
const FINALE_SPAWN_SPACING := 14.0
const SPAWN_DISTANCE := 84.0
const RESTORE_AHEAD := 52.0
const RESTORE_BEHIND := 36.0
const FAR_AHEAD := 220.0
const FAR_BEHIND := -180.0
const CARS_PER_LANE := 7
const REGULAR_CAR_COUNT := CARS_PER_LANE * Road.LANE_COUNT
const FINALE_CAR_COUNT := roundi(REGULAR_CAR_COUNT * 2 * 0.70)
const FINALE_HORN_INTERVAL_MULTIPLIER := 3.0
const OPENING_FINAL_GAPS := [47.0, -12.0, 54.0]
const CAR_MERGE_SECONDS := 1.35
const DEPARTURE_SHOVE_RATE := 4.5
const FLIGHT_SECONDS := 1.15
const FINALE_APPROACH_LENGTH := 130.0
const FINALE_CLEAR_AHEAD := 22.0
const FINALE_CONTACT_BUFFER := 1.2
const SIDE_YIELD_SECONDS := 1.2
const SIDE_YIELD_SPEED := 5.0
const SHUNT_SECONDS := 0.52
enum SideContact { CLEAR, BLOCKED, PUSH }


class Car:
	var model: Node3D
	var body: MeshInstance3D
	var horn: AudioStreamPlayer3D
	var horn_cooldown: float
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
	var merge_rate := 1.0
	var merge_cooldown: float
	var boost_left := 0.0
	var horn_yield_pending := false
	var touching := false
	var player_penalized := false
	var counted_for_player := false
	var shunt_left := 0.0
	var shunt_speed := 0.0
	var yield_left := 0.0
	var yield_speed := 0.0
	var scatter_side := 0.0
	var scatter_time := 0.0

	func in_flow() -> bool:
		return model.visible and not swallowed and scatter_side == 0.0

	func occupies_lane(index: int) -> bool:
		return lane == index or absf(lateral - Road.lane_center(index)) < RIVAL_LATERAL_CLEARANCE


var _cars: Array[Car] = []
var _opening_cars: Array[Car] = []
var _finale_reserve: Array[Car] = []
var _reference_progress := 0.0
var _traffic_suppressed := false
var _rival_progress := INF
var _rival_lateral := INF
var _blocker_progress := INF
var _blocker_lateral := INF
var _clear_left_from := INF
var _clear_left_until := -INF
var _clear_pass_lane := -1
var _clear_pass_range := Vector2(INF, -INF)
var _finale := false
var _finale_line := INF
var _finale_start_lanes := 0
var _next_scatter_side := -1.0
var _explosion_frames := SpriteFrames.new()
var _rng := RandomNumberGenerator.new()
var _paint: Array[Color] = [
	Color("d66e54"), Color("d8ab56"), Color("64a3b2"), Color("77a789"), Color("bac9ce"),
]


func _ready() -> void:
	_explosion_frames.add_animation(EXPLOSION_ANIMATION)
	_explosion_frames.set_animation_loop(EXPLOSION_ANIMATION, false)
	_explosion_frames.set_animation_speed(EXPLOSION_ANIMATION, 16.0)
	for index in 6:
		var tile := AtlasTexture.new()
		tile.atlas = EXPLOSION_SHEET
		tile.region = Rect2(index % 3 * EXPLOSION_TILE, floori(index / 3.0) * EXPLOSION_TILE, EXPLOSION_TILE, EXPLOSION_TILE)
		tile.filter_clip = true
		_explosion_frames.add_frame(EXPLOSION_ANIMATION, tile)
	_rng.seed = 5520
	for lane in Road.LANE_COUNT:
		for slot in CARS_PER_LANE:
			var car := _build_car(lane, slot)
			car.merge_cooldown = _rng.randf_range(12.0, 30.0)
			car.gap = 20.0 + lane * 6.0 + slot * 51.0
			car.speed = _rng.randf_range(TRAFFIC_SPEED_MIN, TRAFFIC_SPEED_MAX)
			car.current_speed = car.speed
			_cars.append(car)
			if lane != Road.RIGHT_LANE - 1 and slot == 0:
				_opening_cars.append(car)
	for index in FINALE_CAR_COUNT - REGULAR_CAR_COUNT:
		var lane := index % Road.LANE_COUNT
		var slot := CARS_PER_LANE + floori(float(index) / Road.LANE_COUNT)
		var car := _build_car(lane, slot)
		car.model.hide()
		_finale_reserve.append(car)


func _build_car(lane: int, slot: int) -> Car:
	var car := Car.new()
	car.lane = lane
	car.slot = slot
	car.lateral = Road.lane_center(lane)
	car.merge_start = car.lateral
	var variant := (lane * CARS_PER_LANE + slot) % CAR_MODELS.size()
	car.model = ModelParts.vehicle_model(self, CAR_MODELS[variant], 0.86)
	car.model.name = "Car_%d_%d" % [lane, slot]
	car.horn = AudioEvents.spatial_horn(car.model, 1.02 + variant * 0.045, -2.0)
	car.horn_cooldown = 1.4 + fposmod(slot * 2.7 + lane * 1.3, 10.0)
	var bounds := ModelParts.model_bounds(car.model)
	car.half_length = bounds.size.z * 0.5 - 0.10
	car.half_width = bounds.size.x * 0.5 - 0.08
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
	car.wheels.bind(car.model)
	return car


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


func rival_limit(progress: float, lateral: float, ignore_cars: bool = false) -> float:
	var limit := INF if ignore_cars else front_limit(progress, lateral)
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
	var buffer := FINALE_CONTACT_BUFFER if is_finale_approach(progress) else 0.12
	for car in _cars:
		var car_progress := _reference_progress + car.gap
		if car.in_flow() and absf(car.lateral - lateral) < Cab.HALF_WIDTH + car.half_width and car_progress >= progress:
			limit = minf(limit, car_progress - Cab.FRONT_LENGTH - car.half_length - buffer)
	return maxf(progress, limit)


func follow_speed(progress: float, lateral: float) -> float:
	var pace := INF
	for car in _cars:
		var gap := _reference_progress + car.gap - progress
		if car.in_flow() and gap >= 0.0 and absf(car.lateral - lateral) < Cab.HALF_WIDTH + car.half_width:
			var room := gap - Cab.FRONT_LENGTH - car.half_length - FINALE_CONTACT_BUFFER - 2.0
			pace = minf(pace, maxf(0.0, car.current_speed + room * 0.65))
	return pace


func can_sideswipe(lane: int, progress: float, speed: float) -> bool:
	for car in _cars:
		if not car.in_flow() or not car.occupies_lane(lane):
			continue
		var gap := _reference_progress + car.gap - progress
		if absf(gap) <= 3.8 and absf(speed - car.current_speed) < 10.0:
			return true
	return false


func can_cut_in(lane: int, progress: float, speed: float) -> bool:
	var following_close := false
	for car in _cars:
		if not car.in_flow() or not car.occupies_lane(lane):
			continue
		var gap := _reference_progress + car.gap - progress
		if not Cab.has_merge_clearance(gap, gap, car.half_length):
			return false
		following_close = following_close or (gap < 0.0 and gap > -13.0 and car.current_speed - speed > 1.8)
	return following_close


func check_player_cut_in(progress: float, from: float, to: float, speed: float) -> void:
	if is_equal_approx(from, to):
		return
	for car in _cars:
		if not car.in_flow() or car.current_speed - speed <= 1.8:
			continue
		var width := Cab.HALF_WIDTH + car.half_width
		var gap := progress - (_reference_progress + car.gap)
		if gap > 0.0 and gap < 13.0 and absf(car.lateral - from) >= width and absf(car.lateral - to) < width:
			_report_player_contact(car)


func _report_player_contact(car: Car) -> void:
	if not car.player_penalized:
		car.player_penalized = true
		player_infraction.emit()


func _report_player_collision(car: Car) -> void:
	if not car.counted_for_player:
		car.counted_for_player = true
		player_collision.emit()


func push_side(progress: float, from: float, to: float) -> SideContact:
	if is_equal_approx(from, to):
		return SideContact.CLEAR
	var direction := signf(to - from)
	for car in _cars:
		if not car.in_flow():
			continue
		var width := Cab.HALF_WIDTH + car.half_width
		if (car.lateral - from) * direction <= 0.0 or absf(car.lateral - to) >= width:
			continue
		var gap := _reference_progress + car.gap - progress
		if Cab.has_merge_clearance(gap, gap, car.half_length):
			continue
		var touched := gap <= Cab.FRONT_LENGTH + car.half_length + 0.24 and gap >= -Cab.REAR_LENGTH - car.half_length - 0.24
		if touched:
			if is_finale_approach(progress):
				return SideContact.BLOCKED
			_report_player_contact(car)
			_report_player_collision(car)
			if car.yield_left <= 0.0:
				car.yield_left = SIDE_YIELD_SECONDS
				car.yield_speed = clampf(car.current_speed * 0.25, 0.0, SIDE_YIELD_SPEED)
				car.boost_left = 0.0
				if car.body != null:
					car.body.set_surface_override_material(0, car.color)
				car.horn_yield_pending = false
				car.shunt_left = 0.0
			return SideContact.PUSH
		return SideContact.BLOCKED
	return SideContact.CLEAR


func clear_departure_merge(progress: float, speed: float, duration: float, next_lateral: float) -> bool:
	for car in _cars:
		if not car.in_flow() or car.lane != Road.RIGHT_LANE:
			continue
		var gap := _reference_progress + car.gap - progress
		var projected := gap + (car.current_speed - speed) * duration
		if not Cab.has_merge_clearance(gap, projected, car.half_length):
			_shove_left(car)
	for car in _cars:
		if not car.in_flow() or absf(car.lateral - next_lateral) >= Cab.HALF_WIDTH + car.half_width:
			continue
		var gap := _reference_progress + car.gap - progress
		if gap > -Cab.REAR_LENGTH - car.half_length and gap < Cab.FRONT_LENGTH + car.half_length:
			return false
	return true


func _shove_left(car: Car) -> void:
	var target := car.lane - 1
	if target > 0:
		for other in _cars:
			if other.in_flow() and other.lane == target and absf(other.gap - car.gap) < CAR_SPACING:
				_shove_left(other)
	else:
		# The outermost lane has no lane to its left. Use the first gap ahead.
		var adjusted_gap := car.gap
		while true:
			var next_gap := adjusted_gap
			for other in _cars:
				if other.in_flow() and other.lane == target and absf(other.gap - adjusted_gap) < CAR_SPACING:
					next_gap = maxf(next_gap, other.gap + CAR_SPACING)
			if next_gap == adjusted_gap:
				break
			adjusted_gap = next_gap
		car.gap = adjusted_gap
	_begin_merge(car, target)
	car.merge_rate = DEPARTURE_SHOVE_RATE
	car.merge_cooldown = 4.0


func push_from_behind(driver_progress: float, lateral: float, speed: float) -> float:
	if _finale:
		return 0.0
	for car in _cars:
		if not car.in_flow() or car.shunt_left > 0.0 or absf(car.lateral - lateral) >= Cab.HALF_WIDTH + car.half_width:
			continue
		var gap := _reference_progress + car.gap - driver_progress
		var closing := speed - car.current_speed
		if gap >= 0.0 and gap <= Cab.FRONT_LENGTH + car.half_length + 0.24 and closing > 0.85:
			_report_player_contact(car)
			_report_player_collision(car)
			if car.merge_time >= CAR_MERGE_SECONDS:
				_try_yield_lane(car, driver_progress, lateral, speed)
			car.shunt_speed = clampf(closing * 0.75, 2.1, 7.0)
			car.shunt_left = SHUNT_SECONDS
			return clampf(0.45 + closing * 0.06, 0.45, 1.0)
	return 0.0


func boost_car_ahead(lane: int, driver_progress: float, reach: float = INF, reply: bool = false) -> bool:
	var closest: Car
	for car in _cars:
		var gap := _reference_progress + car.gap - car.half_length - driver_progress
		if car.in_flow() and car.occupies_lane(lane) and gap >= -0.5 and gap <= reach and (closest == null or car.gap < closest.gap):
			closest = car
	if closest == null:
		return false
	closest.boost_left = HORN_DURATION
	closest.horn_yield_pending = true
	if reply and closest.horn_cooldown <= 0.0:
		_honk(closest)
	if closest.body != null:
		closest.body.set_surface_override_material(0, closest.horn_color)
	return true


func advance(delta: float, player_lateral: float, player_speed: float, parked: bool, road: Road, progress: float, rival_progress: float, rival_lateral: float) -> bool:
	_rival_progress = rival_progress
	_rival_lateral = rival_lateral
	if _traffic_suppressed:
		_reference_progress = progress
		return false
	_cars.sort_custom(func(a: Car, b: Car) -> bool: return a.gap > b.gap)
	for car in _cars:
		if car.in_flow():
			if car.horn_yield_pending and car.boost_left > 0.0 and car.merge_time >= CAR_MERGE_SECONDS:
				car.horn_yield_pending = not _try_yield_lane(car, progress, player_lateral, player_speed)
			_advance_merge(car, delta, progress, player_lateral, player_speed)
	var leaders: Array[Car] = []
	var collided := false
	var finale_approach := is_finale_approach(progress)
	for car in _cars:
		if car.swallowed:
			car.gap += _reference_progress - progress
			continue
		var boosted_seconds := minf(car.boost_left, delta)
		var previous_position := _reference_progress + car.gap
		if car.scatter_side != 0.0:
			_advance_scattered(car, delta, previous_position - progress)
			continue
		var yielding := car.yield_left > 0.0
		var requested_speed := minf(car.speed, car.yield_speed) if yielding else car.speed
		var shunt := car.shunt_speed * (car.shunt_left / SHUNT_SECONDS)
		var desired_gap := previous_position - progress + (requested_speed + shunt) * delta + HORN_SPEED_BONUS * boosted_seconds
		car.shunt_left = maxf(0.0, car.shunt_left - delta)
		car.yield_left = maxf(0.0, car.yield_left - delta)
		if previous_position <= rival_progress and absf(car.lateral - rival_lateral) < RIVAL_LATERAL_CLEARANCE:
			desired_gap = minf(desired_gap, rival_progress - progress - CAR_SPACING)
		if previous_position <= _blocker_progress and absf(car.lateral - _blocker_lateral) < RIVAL_LATERAL_CLEARANCE:
			desired_gap = minf(desired_gap, _blocker_progress - progress - CAR_SPACING)
		var ahead := previous_position >= _reference_progress
		var contact_gap := (Cab.FRONT_LENGTH if ahead else Cab.REAR_LENGTH) + car.half_length + 0.12
		var alongside_player := not parked and absf(car.lateral - player_lateral) < Cab.HALF_WIDTH + car.half_width
		if finale_approach and alongside_player and not ahead:
			desired_gap = minf(desired_gap, -contact_gap - FINALE_CONTACT_BUFFER)
		var closed := _reserved_range(car.lane)
		if previous_position < closed.x:
			desired_gap = minf(desired_gap, closed.x - progress - CAR_SPACING)
		for leader in leaders:
			if absf(leader.lateral - car.lateral) < leader.half_width + car.half_width + 0.18:
				desired_gap = minf(desired_gap, leader.gap - CAR_SPACING)
		var traffic_gap := maxf(previous_position - progress, desired_gap)
		if alongside_player and not finale_approach:
			if (ahead and traffic_gap < contact_gap + 0.55) or (not ahead and traffic_gap > -contact_gap):
				if not car.touching:
					collided = true
					_report_player_collision(car)
				car.touching = true
			elif absf(traffic_gap) > contact_gap + 0.7:
				car.touching = false
			if not ahead:
				traffic_gap = minf(traffic_gap, -contact_gap)
		else:
			car.touching = false
		car.gap = traffic_gap
		var distance := progress + car.gap - previous_position
		car.current_speed = distance / delta
		car.horn_cooldown = maxf(0.0, car.horn_cooldown - delta)
		if car.horn_cooldown == 0.0 and absf(traffic_gap) < 33.0:
			if car.current_speed + 2.0 < car.speed or (absf(car.lateral - player_lateral) < 4.0 and absf(traffic_gap) < 14.0):
				_honk(car)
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


func _honk(car: Car) -> void:
	var interval := 7.0 + fposmod(car.slot * 1.9 + car.lane * 2.7, 7.0)
	car.horn_cooldown = interval * (FINALE_HORN_INTERVAL_MULTIPLIER if _finale else 1.0)
	AudioEvents.play_effect(car.horn)


func _advance_merge(car: Car, delta: float, progress: float, player_lateral: float, player_speed: float) -> void:
	if car.merge_time < CAR_MERGE_SECONDS:
		car.merge_time = minf(CAR_MERGE_SECONDS, car.merge_time + delta * car.merge_rate)
		car.lateral = lerpf(car.merge_start, Road.lane_center(car.lane), smoothstep(0.0, CAR_MERGE_SECONDS, car.merge_time))
		return
	if car.yield_left > 0.0:
		return
	var origin := _reference_progress + car.gap
	if _yields_at_finale(car.lane, origin):
		var next_lane := _finale_yield_lane(car.lane)
		if _car_lane_is_clear(car, next_lane, progress, player_lateral, player_speed, true):
			_begin_merge(car, next_lane)
		return
	car.merge_cooldown -= delta
	if car.merge_cooldown > 0.0:
		return
	car.merge_cooldown = _rng.randf_range(14.0, 32.0)
	if absf(car.gap) > Road.SIGHT_LIMIT + 28.0:
		return
	var first := -1 if _rng.randf() < 0.5 else 1
	for direction in [first, -first]:
		var target: int = car.lane + direction
		if target < 0 or target >= Road.LANE_COUNT or not _car_lane_is_clear(car, target, progress, player_lateral, player_speed):
			continue
		var room := _space_ahead(origin, target, car)
		var current_room := _space_ahead(origin, car.lane, car)
		if room < minf(26.0, current_room + 5.0):
			continue
		_begin_merge(car, target)
		return


func _begin_merge(car: Car, lane: int) -> void:
	car.merge_start = car.lateral
	car.merge_time = 0.0
	car.merge_rate = 1.0
	car.lane = lane
	car.yield_left = 0.0


func _try_yield_lane(car: Car, progress: float, player_lateral: float, player_speed: float) -> bool:
	for direction in [-1, 1]:
		var target := car.lane + int(direction)
		if target >= 0 and target < Road.LANE_COUNT and _car_lane_is_clear(car, target, progress, player_lateral, player_speed):
			_begin_merge(car, target)
			return true
	return false


func _car_lane_is_clear(car: Car, lane: int, player_progress: float, player_lateral: float, player_speed: float, finale_yield: bool = false) -> bool:
	var center := Road.lane_center(lane)
	var at := _reference_progress + car.gap
	if not finale_yield and _yields_at_finale(lane, at):
		return false
	# A car slowing behind the starter can merge at its present pace.
	var merge_speed := minf(car.speed, car.current_speed + 2.0) if finale_yield else car.speed
	var after := at + merge_speed * CAR_MERGE_SECONDS
	var closed := _reserved_range(lane)
	if at < closed.y + CAR_SPACING and after > closed.x - CAR_SPACING:
		return false
	if absf(center - _blocker_lateral) < RIVAL_LATERAL_CLEARANCE and absf(at - _blocker_progress) < 34.0:
		return false
	if absf(center - _rival_lateral) < RIVAL_LATERAL_CLEARANCE and absf(at - _rival_progress) < 36.0:
		return false
	if absf(center - player_lateral) < RIVAL_LATERAL_CLEARANCE:
		var gap := player_progress - at
		var future_gap := gap + (player_speed - merge_speed) * CAR_MERGE_SECONDS
		if not Cab.has_merge_clearance(-gap, -future_gap, car.half_length):
			return false
	for other in _cars:
		if other == car or not other.in_flow() or not other.occupies_lane(lane):
			continue
		var gap := other.gap - car.gap
		var future_gap := gap + (other.current_speed - merge_speed) * CAR_MERGE_SECONDS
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


func prepare_finale_approach(stop_line: float, player_lane: int, rival_lane: int) -> void:
	_finale_line = stop_line
	_finale_start_lanes = (1 << player_lane) | (1 << rival_lane)


func is_finale_approach(progress: float) -> bool:
	return is_finite(_finale_line) and progress >= _finale_line - FINALE_APPROACH_LENGTH and progress <= _finale_line + FINALE_CLEAR_AHEAD


func _yields_at_finale(lane: int, progress: float) -> bool:
	return is_finale_approach(progress) and (_finale_start_lanes & (1 << lane)) != 0


func _finale_yield_lane(lane: int) -> int:
	var closest := -1
	for candidate in Road.LANE_COUNT:
		if (_finale_start_lanes & (1 << candidate)) == 0 and (closest < 0 or absi(candidate - lane) < absi(closest - lane)):
			closest = candidate
	return lane + signi(closest - lane)


func start_finale(road: Road) -> void:
	if _finale:
		return
	_finale = true
	_finale_line = INF
	for car in _cars:
		car.speed = minf(car.speed, _rng.randf_range(7.5, 11.0))
	for car in _finale_reserve:
		_recycle(car, 1.0, _reference_progress)
		_cars.append(car)
	_finale_reserve.clear()
	for car in _cars:
		car.horn_cooldown *= FINALE_HORN_INTERVAL_MULTIPLIER
	place_cars(road, _reference_progress)


func scatter_in_path(driver_progress: float, lateral: float, front_length: float, half_width: float,
		rammer: Node3D, rear_length: float = 0.0, forward_travel: float = 0.0) -> int:
	var hits := 0
	for car in _cars:
		if not car.in_flow() or absf(car.lateral - lateral) >= half_width + car.half_width:
			continue
		var gap := _reference_progress + car.gap - driver_progress
		if gap >= -rear_length - car.half_length and gap <= forward_travel + front_length + car.half_length + 0.65:
			_show_explosion(rammer, car.model.global_position, front_length)
			if rammer is Cab:
				_report_player_collision(car)
			car.scatter_side = _next_scatter_side
			car.scatter_time = 0.0
			car.touching = false
			_next_scatter_side = -_next_scatter_side
			hits += 1
	return hits


func _show_explosion(rammer: Node3D, impact_point: Vector3, front_length: float) -> void:
	var sprite := AnimatedSprite3D.new()
	sprite.name = "FinaleExplosion"
	sprite.sprite_frames = _explosion_frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.pixel_size = 0.070
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.animation_finished.connect(sprite.queue_free)
	rammer.add_child(sprite)
	var side := rammer.to_local(impact_point).x
	sprite.position = Vector3(clampf(side, -1.6, 1.6), 1.6, -front_length - 2.5)
	sprite.play(EXPLOSION_ANIMATION)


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


func _recycle(car: Car, direction: float, player_progress: float, spawn_distance: float = SPAWN_DISTANCE) -> void:
	var gap := direction * (spawn_distance + _rng.randf_range(0, 8))
	var spacing := FINALE_SPAWN_SPACING if _finale else SPAWN_SPACING
	while not _spawn_clear(car, gap, player_progress):
		gap += direction * spacing
	var speed := _rng.randf_range(7.5, 12.0) if _finale else _rng.randf_range(TRAFFIC_SPEED_MIN, TRAFFIC_SPEED_MAX)
	_reset_car(car, gap, speed)


func _reset_car(car: Car, gap: float, speed: float) -> void:
	car.gap = gap
	car.speed = speed
	car.current_speed = speed
	car.lateral = Road.lane_center(car.lane)
	car.merge_start = car.lateral
	car.merge_time = CAR_MERGE_SECONDS
	car.merge_rate = 1.0
	car.merge_cooldown = _rng.randf_range(14.0, 32.0)
	car.horn.stop()
	car.touching = false
	car.player_penalized = false
	car.counted_for_player = false
	car.boost_left = 0.0
	car.horn_yield_pending = false
	car.shunt_left = 0.0
	car.yield_left = 0.0
	car.swallowed = false
	car.scatter_side = 0.0
	car.scatter_time = 0.0
	car.model.show()
	if car.body != null:
		car.body.set_surface_override_material(0, car.color)


func set_traffic_suppressed(active: bool, road: Road, progress: float) -> void:
	if active == _traffic_suppressed:
		return
	_traffic_suppressed = active
	for index in _cars.size():
		var car := _cars[index]
		if active:
			car.model.hide()
			car.horn.stop()
		else:
			car.lane = index % Road.LANE_COUNT
			var ahead := index % (Road.LANE_COUNT * 2) < Road.LANE_COUNT
			_recycle(car, 1.0 if ahead else -1.0, progress, RESTORE_AHEAD if ahead else RESTORE_BEHIND)
	if not active:
		place_cars(road, progress)


func _spawn_clear(car: Car, gap: float, player_progress: float) -> bool:
	var position := player_progress + gap
	if _in_reservation(car.lane, position) or _yields_at_finale(car.lane, position):
		return false
	if absf(Road.lane_center(car.lane) - _rival_lateral) < RIVAL_LATERAL_CLEARANCE:
		if absf(position - _rival_progress) < SPAWN_SPACING:
			return false
	if absf(Road.lane_center(car.lane) - _blocker_lateral) < RIVAL_LATERAL_CLEARANCE:
		if absf(position - _blocker_progress) < SPAWN_SPACING:
			return false
	var spacing := FINALE_SPAWN_SPACING if _finale else SPAWN_SPACING
	for other in _cars:
		if other != car and other.in_flow() and other.occupies_lane(car.lane) and absf(gap - other.gap) < spacing:
			return false
	return true


func absorb_in_beam(delta: float, footprint: Vector3, radius: float, target: Vector3, road: Road, progress: float) -> int:
	if _traffic_suppressed:
		return 0
	var absorbed := 0
	for car in _cars:
		if radius > 0.0 and car.in_flow():
			var offset := car.model.global_position - footprint
			offset.y = 0.0
			if offset.length_squared() <= radius * radius:
				car.swallowed = true
				car.horn.stop()
				absorbed += 1
		if not car.swallowed:
			continue
		car.model.global_position = car.model.global_position.lerp(target, 1.0 - exp(-delta * 4.8))
		car.model.scale *= exp(-delta * 3.2)
		if car.model.scale.x < 0.14:
			_recycle(car, -1.0, progress)
			car.model.transform = road.sample(progress + car.gap, car.lateral)
	return absorbed


func clear_corridor(from: float, to: float, progress: float, road: Road) -> void:
	for car in _cars:
		if car.in_flow() and progress + car.gap >= from and progress + car.gap <= to:
			_recycle(car, -1.0, progress)
			car.model.transform = road.sample(progress + car.gap, car.lateral)
