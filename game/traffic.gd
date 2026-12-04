extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")

const TRAFFIC_SPEED_MIN := 13.6
const TRAFFIC_SPEED_MAX := 15.6
const HORN_SPEED_BONUS := 11.5
const HORN_DURATION := 3.0
const CONTACT_GAP := 3.35
const CAR_SPACING := 8.0
const SPAWN_SPACING := 19.0
const FAR_AHEAD := 218.0
const FAR_BEHIND := -92.0


class Car:
	var mesh: MeshInstance3D
	var color: StandardMaterial3D
	var lane: int
	var gap: float
	var speed: float
	var boost_left := 0.0
	var touching := false


var _cars: Array[Car] = []
var _clear_left_from := INF
var _clear_left_until := -INF
var _rng := RandomNumberGenerator.new()
var _highlight := Blocks.material(Color("fce073"))
var _paint: Array[StandardMaterial3D] = [
	Blocks.material(Color("d66e54")),
	Blocks.material(Color("d8ab56")),
	Blocks.material(Color("64a3b2")),
	Blocks.material(Color("77a789")),
	Blocks.material(Color("bac9ce")),
]


func _ready() -> void:
	_rng.seed = 5520
	for lane in Road.LANE_COUNT:
		for slot in range(3):
			var car := Car.new()
			car.lane = lane
			car.gap = 20.0 + lane * 6.0 + slot * 51.0
			car.speed = _rng.randf_range(TRAFFIC_SPEED_MIN, TRAFFIC_SPEED_MAX)
			car.color = _paint[(lane + slot * 3) % _paint.size()]
			car.mesh = Blocks.box(self, "Car", Vector3(1.75, 1.35, 3.8), Vector3(Road.lane_center(lane), 0.675, -car.gap), car.color)
			_cars.append(car)


func boost_car_ahead(lane: int) -> bool:
	var closest: Car
	for car in _cars:
		if car.lane == lane and car.gap > 0.0 and (closest == null or car.gap < closest.gap):
			closest = car
	if closest == null:
		return false
	closest.boost_left = HORN_DURATION
	closest.mesh.material_override = _highlight
	return true


func advance(delta: float, player_speed: float, player_lane: int, parked: bool, road: Road, progress: float, rival_gap: float = INF, rival_lane: int = -1) -> bool:
	_cars.sort_custom(func(a: Car, b: Car) -> bool: return a.gap > b.gap)
	var lead_gaps: Array[float] = [INF, INF, INF, INF]
	var collided := false
	for car in _cars:
		var boosted_seconds := minf(car.boost_left, delta)
		var desired_gap := car.gap + (car.speed - player_speed) * delta + HORN_SPEED_BONUS * boosted_seconds
		if car.lane == rival_lane:
			if car.gap >= rival_gap:
				desired_gap = maxf(desired_gap, rival_gap + CAR_SPACING)
			else:
				desired_gap = minf(desired_gap, rival_gap - CAR_SPACING)
		var previous_position := progress - player_speed * delta + car.gap
		if car.lane == 0 and previous_position < _clear_left_from:
			desired_gap = minf(desired_gap, _clear_left_from - progress - 0.25)
		car.gap = minf(desired_gap, lead_gaps[car.lane] - CAR_SPACING)
		if not parked and car.lane == player_lane and absf(car.gap) < CONTACT_GAP:
			car.gap = CONTACT_GAP if car.gap >= 0.0 else -CONTACT_GAP
			collided = collided or not car.touching
			car.touching = true
		elif parked or car.lane != player_lane or absf(car.gap) > CONTACT_GAP + 0.7:
			car.touching = false
		lead_gaps[car.lane] = car.gap
		car.boost_left -= boosted_seconds
		if car.boost_left <= 0.0:
			car.mesh.material_override = car.color
	for car in _cars:
		if car.gap < FAR_BEHIND or car.gap > FAR_AHEAD:
			_recycle(car, parked, progress)
		# A player can drive into the cleared section while a car waits at its entrance.
		if car.lane == 0 and _in_left_reservation(progress + car.gap):
			car.gap = _clear_left_from - progress - 0.25
	place_cars(road, progress)
	return collided


func place_cars(road: Road, progress: float) -> void:
	for car in _cars:
		car.mesh.transform = road.sample(progress + car.gap, Road.lane_center(car.lane)).translated_local(Vector3(0, 0.675, 0))


func reserve_left(from_progress: float, until_progress: float, player_progress: float) -> void:
	_clear_left_from = from_progress
	_clear_left_until = until_progress
	for car in _cars:
		if car.lane == 0 and _in_left_reservation(player_progress + car.gap):
			_recycle(car, false, player_progress)


func release_left() -> void:
	_clear_left_from = INF
	_clear_left_until = -INF


func _in_left_reservation(progress: float) -> bool:
	return progress >= _clear_left_from and progress <= _clear_left_until


func _recycle(car: Car, parked: bool, player_progress: float) -> void:
	var direction := -1.0 if parked else 1.0
	var gap := -65.0 - _rng.randf_range(0, 7) if parked else 94.0 + _rng.randf_range(0, 17)
	var same_lane: Array[Car] = []
	for other in _cars:
		if other != car and other.lane == car.lane:
			same_lane.append(other)
	same_lane.sort_custom(func(a: Car, b: Car) -> bool: return a.gap * direction < b.gap * direction)
	for other in same_lane:
		if absf(gap - other.gap) < SPAWN_SPACING:
			gap = other.gap + direction * SPAWN_SPACING
	if car.lane == 0 and _in_left_reservation(player_progress + gap):
		gap = _clear_left_until - player_progress + SPAWN_SPACING
		for other in same_lane:
			if absf(gap - other.gap) < SPAWN_SPACING:
				gap = other.gap + SPAWN_SPACING
	car.gap = gap
	car.speed = _rng.randf_range(TRAFFIC_SPEED_MIN, TRAFFIC_SPEED_MAX)
	car.touching = false
	car.boost_left = 0.0
	car.mesh.material_override = car.color
