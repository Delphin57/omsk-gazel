extends Node3D

signal queue_collected(stop_index: int)

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")
const Cab = preload("res://game/cab.gd")
const BusStop = preload("res://game/bus_stop.gd")
const InterfaceFont = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

const LANE := 2
const CRUISE_SPEED := 18.5
const DEPARTURE_CUE_DISTANCE := 12.0
const INTRO_POSITION := 2.7

var progress := -19.0
var checkpoint := 0
var at_platform := false
var score := 0
var passengers := 0
var time := -1.0
var travel_lane := LANE
var lateral := Road.lane_center(LANE)

var _horn := AudioStreamPlayer3D.new()


func _ready() -> void:
	Blocks.box(self, "Minibus", Vector3(2.07, 2.50, 5.4), Vector3(0, 1.25, 0), Blocks.material(Color("945abb")))
	var marking := Label3D.new()
	marking.text = "СОПЕРНИК"
	marking.font = InterfaceFont
	marking.font_size = 36
	marking.pixel_size = 0.011
	marking.outline_size = 4
	marking.position = Vector3(0, 1.6, 2.71)
	add_child(marking)
	_horn.name = "Horn"
	_horn.stream = preload("res://audio/horn.wav")
	_horn.unit_size = 12.0
	_horn.pitch_scale = 0.85
	_horn.volume_db = -3.0
	add_child(_horn)
	position.x = Road.lane_center(LANE)
	position.z = -progress


func stage(intro_fraction: float) -> void:
	progress = lerpf(-19.0, INTRO_POSITION, smoothstep(0.0, 1.0, intro_fraction))


func honk() -> void:
	if DisplayServer.get_name() != "headless":
		_horn.play()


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
		progress = minf(progress + CRUISE_SPEED * delta, finish_distance + 120.0)
	elif at_platform:
		if stops[checkpoint] - player_progress <= DEPARTURE_CUE_DISTANCE:
			at_platform = false
			checkpoint += 1
			travel_lane = LANE
	else:
		progress += CRUISE_SPEED * delta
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
	var exits := mini(passengers, BusStop.QUEUE_SIZE)
	score += exits * points_per_passenger
	passengers = mini(Cab.CAPACITY, passengers - exits + BusStop.QUEUE_SIZE)
	queue_collected.emit(checkpoint)


func approach_signal(delta: float, distance: float, next_lane: int) -> void:
	travel_lane = next_lane
	var gap := maxf(0.0, distance - progress)
	var target_speed := clampf(sqrt(2.0 * 8.0 * gap), 2.8, CRUISE_SPEED)
	progress += minf(gap, target_speed * delta)


func place_on_road(road: Road, delta: float) -> void:
	var target_x := Road.PARKING_X if at_platform else Road.lane_center(travel_lane)
	lateral = move_toward(lateral, target_x, 11.0 * delta)
	transform = road.sample(progress, lateral)


func place_drift(road: Road, anchor: float, fraction: float) -> void:
	var merge := smoothstep(0.18, 0.83, fraction)
	progress = anchor + lerpf(-1.5, 28.0, smoothstep(0.23, 1.0, fraction))
	lateral = lerpf(-76.0, Road.lane_center(0), merge)
	var yaw := lerpf(-PI * 0.5, 0.0, merge) + 0.45 * sin(PI * smoothstep(0.53, 1.0, fraction))
	transform = road.sample(progress, lateral).rotated_local(Vector3.UP, yaw)
