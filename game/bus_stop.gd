extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")
const Cab = preload("res://game/cab.gd")
const Passenger = preload("res://game/passenger.gd")
const ModelParts = preload("res://game/model_parts.gd")
const PLATFORM = preload("res://new_models/ostanovka_wip (2).fbx")
const StreetFont = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

const QUEUE_SIZE := 5
const WALK_TIME_SCALE := 3.0
const HORN_BOOST_SECONDS := 1.0
const HORN_BOOST_RATE := 5.0
const DRIVER_OFFSET_Z := -1.15
const PLATFORM_X := Road.CURB_X + 0.54
const CAB_OFFSET := Vector3(Road.PARKING_X - PLATFORM_X, 0, -DRIVER_OFFSET_Z)
const SIDEWALK_Y := 0.10
const DOOR_STEP := CAB_OFFSET + Cab.DOOR_STEP - Vector3.UP * 0.58
const DOOR_INSIDE := CAB_OFFSET + Cab.DOOR_INSIDE - Vector3.UP * 0.58
const DOOR_APPROACH := Vector3(0.28, SIDEWALK_Y, DOOR_STEP.z)

var queue_taken_by_rival := false

var _stop_name: Label3D
var _boarding: Array[Passenger] = []
var _leaving: Array[Passenger] = []
var _exit_total := 0
var _board_total := 0
var _board_from_front := false
var _horn_boost_left := 0.0


func _ready() -> void:
	position.x = PLATFORM_X
	_build_platform()
	_build_passengers()
	hide()


func place_platform(stop_name: String, distance: float) -> void:
	_stop_name.text = stop_name
	position.z = DRIVER_OFFSET_Z - distance
	prepare_service(PackedInt32Array(), QUEUE_SIZE)
	show()


func prepare_service(exiting_models: PackedInt32Array, board_total: int, board_from_front: bool = false) -> void:
	_horn_boost_left = 0.0
	_exit_total = exiting_models.size()
	_board_total = board_total
	_board_from_front = board_from_front
	for index in _exit_total:
		if index == _leaving.size():
			var leaving := Passenger.new()
			leaving.name = "LeavingPassenger%d" % index
			add_child(leaving)
			_leaving.append(leaving)
		_leaving[index].set_variant(exiting_models[index])
	show_exchange(0, 0, 0.0, 0.0)


func boost_service() -> void:
	_horn_boost_left = HORN_BOOST_SECONDS


func service_time(delta: float) -> float:
	var boosted_seconds := minf(_horn_boost_left, delta)
	_horn_boost_left -= boosted_seconds
	return (delta + (HORN_BOOST_RATE - 1.0) * boosted_seconds) / WALK_TIME_SCALE


func clear_rival_queue() -> void:
	queue_taken_by_rival = true
	prepare_service(PackedInt32Array(), 0)


func boarding_variant(index: int) -> int:
	return _boarding[index].variant


func finish_service(exited: int, boarded: int) -> void:
	_exit_total = exited
	show_exchange(exited, boarded, 0.0, 0.0)


func show_exchange(exited: int, boarded: int, exit_progress: float, board_progress: float) -> void:
	for index in _leaving.size():
		var passenger := _leaving[index]
		passenger.visible = index < _exit_total and (index < exited or (index == exited and exit_progress > 0.0))
		if not passenger.visible:
			continue
		var exit_destination := Vector3(1.18 + (index % 2) * 0.57, SIDEWALK_Y, -1.48 - index * 0.65)
		_walk(passenger, exit_destination, exit_progress if index == exited else 1.0, true)
	for index in _boarding.size():
		var arriving := _boarding[index]
		arriving.visible = index >= boarded and index < _board_total
		if not arriving.visible:
			continue
		var place_in_line := Vector3(0.34 + (index % 2) * 0.70, SIDEWALK_Y, 0.62 + index * 0.69)
		if _board_from_front:
			place_in_line = Vector3(0.68 + (index % 2) * 0.34, SIDEWALK_Y, -0.92 - index * 1.07)
		_walk(arriving, place_in_line, board_progress if index == boarded else 0.0, false)


func _walk(person: Passenger, sidewalk: Vector3, progress: float, leaving: bool) -> void:
	progress = clampf(progress, 0.0, 1.0)
	var fraction := 1.0 - progress if leaving else progress
	var from := _board_path(sidewalk, maxf(0.0, fraction - 0.035))
	var to := _board_path(sidewalk, minf(1.0, fraction + 0.035))
	var direction := from - to if leaving else to - from
	var motion := smoothstep(0.0, 0.10, progress) * (1.0 - smoothstep(0.86, 1.0, progress))
	person.pose(_board_path(sidewalk, fraction), direction, 2.45 * progress + 0.21 * person.variant, motion)


func _board_path(from: Vector3, fraction: float) -> Vector3:
	if fraction < 0.53:
		return from.lerp(DOOR_APPROACH, smoothstep(0.0, 0.53, fraction))
	if fraction < 0.78:
		return DOOR_APPROACH.lerp(DOOR_STEP, smoothstep(0.53, 0.78, fraction))
	return DOOR_STEP.lerp(DOOR_INSIDE, smoothstep(0.78, 1.0, fraction))


func _build_platform() -> void:
	var yellow := Blocks.material(Color("dfb45e"))
	Blocks.box(self, "StopMarking", Vector3(0.18, 0.015, 8.6), Vector3(-1.18, 0.02, 0), yellow)
	var shelter := ModelParts.vehicle_model(self, PLATFORM, 1.0)
	shelter.name = "Shelter"
	shelter.position = Vector3(1.39, 0.1, -0.62)
	for child in shelter.find_children("*", "MeshInstance3D", true, false):
		ModelParts.paint(child as MeshInstance3D, 0, Color("507b70"))
	_stop_name = _street_label("", Vector3(0.19, 2.41, -0.62), 0.008)


func _street_label(text_value: String, center: Vector3, pixel_scale: float) -> Label3D:
	var sign_text := Label3D.new()
	sign_text.font = StreetFont
	sign_text.text = text_value
	sign_text.font_size = 28
	sign_text.pixel_size = pixel_scale
	sign_text.outline_size = 5
	sign_text.modulate = Color("e8f7e9")
	sign_text.outline_modulate = Color("233e40")
	sign_text.position = center
	sign_text.rotation.y = -PI * 0.5
	add_child(sign_text)
	return sign_text


func _build_passengers() -> void:
	for index in QUEUE_SIZE:
		var waiting := Passenger.new()
		waiting.name = "BoardingPassenger%d" % index
		add_child(waiting)
		waiting.set_variant(index)
		_boarding.append(waiting)
