extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")
const StreetFont = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

const QUEUE_SIZE := 5
const DRIVER_OFFSET_Z := -1.15
const DOOR := Vector3(-1.64, 0.68, 1.40)

var queue_taken_by_rival := false

var _stop_name: Label3D
var _boarding: Array[MeshInstance3D] = []
var _leaving: Array[MeshInstance3D] = []
var _exit_total := 0
var _board_total := 0


func _ready() -> void:
	position.x = Road.CURB_X + 0.54
	_build_platform()
	_build_passengers()
	hide()


func place_platform(stop_name: String, distance: float) -> void:
	_stop_name.text = stop_name
	position.z = DRIVER_OFFSET_Z - distance
	prepare_service(0, QUEUE_SIZE)
	show()


func prepare_service(exit_total: int, board_total: int) -> void:
	_exit_total = exit_total
	_board_total = board_total
	show_exchange(0, 0, 0.0)


func clear_rival_queue() -> void:
	queue_taken_by_rival = true
	prepare_service(0, 0)


func show_exchange(exited: int, boarded: int, progress: float) -> void:
	var movement := smoothstep(0.0, 1.0, progress)
	for index in QUEUE_SIZE:
		var passenger := _leaving[index]
		passenger.visible = index < _exit_total and index <= exited
		var exit_destination := Vector3(1.18 + (index % 2) * 0.57, 0.68, -1.48 - index * 0.65)
		passenger.position = DOOR.lerp(exit_destination, movement) if index == exited else exit_destination
		var arriving := _boarding[index]
		arriving.visible = index >= boarded and index < _board_total
		var place_in_line := Vector3(0.34 + (index % 2) * 0.70, 0.68, 0.62 + index * 0.69)
		var entering := exited == _exit_total and index == boarded
		arriving.position = place_in_line.lerp(DOOR, movement) if entering else place_in_line


func _build_platform() -> void:
	var green := Blocks.material(Color("25756f"))
	var dark := Blocks.material(Color("2f484b"))
	var yellow := Blocks.material(Color("dfb45e"))
	Blocks.box(self, "StopMarking", Vector3(0.18, 0.015, 8.6), Vector3(-1.18, 0.02, 0), yellow)
	Blocks.box(self, "ShelterBack", Vector3(0.16, 2.2, 5.5), Vector3(2.45, 1.2, -0.6), green)
	Blocks.box(self, "ShelterRoof", Vector3(2.48, 0.17, 5.75), Vector3(1.31, 2.42, -0.60), green)
	Blocks.box(self, "Bench", Vector3(0.53, 0.33, 2.3), Vector3(2.06, 0.37, -0.86), dark)
	Blocks.box(self, "StopPost", Vector3(0.12, 2.83, 0.12), Vector3(0.05, 1.51, -3.60), dark)
	Blocks.box(self, "StopPlate", Vector3(0.15, 0.52, 1.17), Vector3(0.06, 2.68, -3.60), green)
	var stop_mark := _street_label("ОМСК", Vector3(-0.025, 2.68, -3.60), 0.0105)
	stop_mark.modulate = Color("fff1c8")
	_stop_name = _street_label("", Vector3(0.06, 2.25, -0.72), 0.008)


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
		_leaving.append(Blocks.box(self, "LeavingPassenger", size, Vector3.ZERO, colors[(index + 2) % QUEUE_SIZE]))
