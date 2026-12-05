extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")
const Cab = preload("res://game/cab.gd")
const ModelParts = preload("res://game/model_parts.gd")
const PLATFORM = preload("res://new_models/ostanovka_wip (2).fbx")
const StreetFont = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

const QUEUE_SIZE := 5
const DRIVER_OFFSET_Z := -1.15
const PLATFORM_X := Road.CURB_X + 0.54
const CAB_OFFSET := Vector3(Road.PARKING_X - PLATFORM_X, 0, -DRIVER_OFFSET_Z)
const DOOR_STEP := CAB_OFFSET + Cab.DOOR_STEP
const DOOR_INSIDE := CAB_OFFSET + Cab.DOOR_INSIDE
const DOOR_APPROACH := Vector3(0.28, 0.68, DOOR_STEP.z)

var queue_taken_by_rival := false

var _stop_name: Label3D
var _boarding: Array[MeshInstance3D] = []
var _leaving: Array[MeshInstance3D] = []
var _exit_total := 0
var _board_total := 0
var _board_from_front := false


func _ready() -> void:
	position.x = PLATFORM_X
	_build_platform()
	_build_passengers()
	hide()


func place_platform(stop_name: String, distance: float) -> void:
	_stop_name.text = stop_name
	position.z = DRIVER_OFFSET_Z - distance
	prepare_service(0, QUEUE_SIZE)
	show()


func prepare_service(exit_total: int, board_total: int, board_from_front: bool = false) -> void:
	_exit_total = exit_total
	_board_total = board_total
	_board_from_front = board_from_front
	show_exchange(0, 0, 0.0, 0.0)


func clear_rival_queue() -> void:
	queue_taken_by_rival = true
	prepare_service(0, 0)


func finish_service(exited: int, boarded: int) -> void:
	_exit_total = exited
	show_exchange(exited, boarded, 0.0, 0.0)


func show_exchange(exited: int, boarded: int, exit_progress: float, board_progress: float) -> void:
	for index in _leaving.size():
		var passenger := _leaving[index]
		passenger.visible = index < _exit_total and (index < exited or (index == exited and exit_progress > 0.0))
		var exit_destination := Vector3(1.18 + (index % 2) * 0.57, 0.68, -1.48 - index * 0.65)
		passenger.position = _board_path(exit_destination, 1.0 - exit_progress) if index == exited else exit_destination
	for index in _boarding.size():
		var arriving := _boarding[index]
		arriving.visible = index >= boarded and index < _board_total
		var place_in_line := Vector3(0.34 + (index % 2) * 0.70, 0.68, 0.62 + index * 0.69)
		if _board_from_front:
			place_in_line = Vector3(0.68 + (index % 2) * 0.34, 0.68, -0.92 - index * 1.07)
		arriving.position = _board_path(place_in_line, board_progress) if index == boarded else place_in_line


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
	var colors: Array[StandardMaterial3D] = [
		Blocks.material(Color("ce785f")),
		Blocks.material(Color("e0af58")),
		Blocks.material(Color("78a798")),
		Blocks.material(Color("9b91ab")),
		Blocks.material(Color("7d9bb4")),
	]
	var size := Vector3(0.51, 1.16, 0.51)
	for index in QUEUE_SIZE:
		_boarding.append(Blocks.box(self, "BoardingPassenger", size, Vector3.ZERO, colors[index]))
	for index in Cab.CAPACITY:
		_leaving.append(Blocks.box(self, "LeavingPassenger", size, Vector3.ZERO, colors[(index + 2) % QUEUE_SIZE]))
