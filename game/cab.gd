extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")

const MOUSE_SENSITIVITY := 0.0025
const SEAT_ROWS := 5
const SEATS_PER_ROW := 4
const CAPACITY := SEAT_ROWS * SEATS_PER_ROW

var _head := Node3D.new()
var _camera := Camera3D.new()
var _occupants: Array[MeshInstance3D] = []
var _lane_offset := 0.0


func _ready() -> void:
	_head.name = "Head"
	_head.position = Vector3(-0.34, 1.94, 0.36)
	add_child(_head)
	_camera.name = "DriverView"
	_camera.fov = 73.0
	_camera.near = 0.035
	_camera.far = 310.0
	_camera.rotation.x = -0.06
	_head.add_child(_camera)
	_camera.make_current()
	_build_interior()


func look(motion: Vector2) -> void:
	_head.rotation.y = wrapf(_head.rotation.y - motion.x * MOUSE_SENSITIVITY, -PI, PI)
	_camera.rotation.x = clampf(_camera.rotation.x - motion.y * MOUSE_SENSITIVITY, -1.40, 1.40)


func place(frame: Transform3D, lane: int, parked: bool, delta: float) -> void:
	var target_x := Road.PARKING_X if parked else Road.lane_center(lane)
	_lane_offset = move_toward(_lane_offset, target_x, 19.0 * delta)
	transform = frame.translated_local(Vector3(_lane_offset, 0, 0))


func set_passengers(count: int) -> void:
	for index in _occupants.size():
		_occupants[index].visible = index < count


func _build_interior() -> void:
	var trim := Blocks.material(Color("273a40"))
	var dark_trim := Blocks.material(Color("18262a"))
	var body := Blocks.material(Color("c6894d"))
	var bench := Blocks.material(Color("405f60"))
	_interior("Dashboard", Vector3(2.48, 0.26, 0.68), Vector3(0, 1.30, -1.37), trim)
	_interior("Footwell", Vector3(2.44, 0.82, 0.64), Vector3(0, 0.91, -1.34), dark_trim)
	_interior("Roof", Vector3(2.47, 0.13, 5.11), Vector3(0, 2.67, 1.65), dark_trim)
	_interior("Floor", Vector3(2.38, 0.13, 5.25), Vector3(0, 0.52, 1.51), dark_trim)
	for side: int in [-1, 1]:
		_interior("WindshieldPillar", Vector3(0.075, 1.24, 0.085), Vector3(1.19 * side, 2.04, -0.56), body)
		_interior("FrontDoor", Vector3(0.13, 0.91, 0.60), Vector3(1.19 * side, 0.98, -0.39), body)
		_interior("SideRail", Vector3(0.12, 0.25, 4.65), Vector3(1.19 * side, 1.00, 1.80), body)
		_interior("RearPillar", Vector3(0.12, 1.66, 0.12), Vector3(1.19 * side, 1.82, 3.99), body)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.235
	wheel.outer_radius = 0.295
	wheel.rings = 24
	wheel.ring_segments = 12
	var steering := MeshInstance3D.new()
	steering.name = "SteeringWheel"
	steering.mesh = wheel
	steering.material_override = dark_trim
	steering.position = Vector3(-0.34, 1.40, -0.76)
	steering.rotation_degrees.x = 72.0
	steering.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(steering)
	_interior("SteeringSpoke", Vector3(0.49, 0.065, 0.052), Vector3(-0.34, 1.40, -0.76), trim)
	_interior("SteeringColumn", Vector3(0.13, 0.13, 0.33), Vector3(-0.34, 1.40, -0.92), dark_trim)
	_build_seats(bench)


func _build_seats(bench: Material) -> void:
	var passenger_colors: Array[StandardMaterial3D] = [
		Blocks.material(Color("e9b46b")),
		Blocks.material(Color("7fb1ab")),
		Blocks.material(Color("c88072")),
		Blocks.material(Color("aaa9c8")),
		Blocks.material(Color("a6ae72")),
	]
	var seat_x: Array[float] = [-0.90, -0.49, 0.49, 0.90]
	for row in SEAT_ROWS:
		var z := 0.96 + row * 0.62
		for side: int in [-1, 1]:
			_interior("Seat", Vector3(0.82, 0.23, 0.47), Vector3(side * 0.69, 0.76, z), bench)
		for column in SEATS_PER_ROW:
			var color := passenger_colors[_occupants.size() % passenger_colors.size()]
			var occupant := _interior("Passenger", Vector3(0.34, 0.76, 0.35), Vector3(seat_x[column], 1.24, z), color)
			occupant.hide()
			_occupants.append(occupant)


func _interior(part_name: String, size: Vector3, center: Vector3, surface: Material) -> MeshInstance3D:
	var part := Blocks.box(self, part_name, size, center, surface)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part
