extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")
const VCR_FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

enum Light { RED, YELLOW, GREEN }

class SignalHead extends Node3D:
	var lamps: Array[MeshInstance3D] = []


var _intro: Node3D
var _lit: Array[StandardMaterial3D] = []
var _unlit := Blocks.material(Color("344549"))
var _frame := Blocks.material(Color("243b43"))


func _ready() -> void:
	var colors: Array[Color] = [Color("fc5b51"), Color("ffd261"), Color("6becac")]
	for color in colors:
		var surface := Blocks.material(color)
		surface.emission_enabled = true
		surface.emission = color
		surface.emission_energy_multiplier = 0.6
		_lit.append(surface)
	_intro = create_signal(Transform3D(Basis.IDENTITY, Vector3(0, 0, -3.6)))
	_intro.name = "StartSignal"


func show_light(light: Light) -> void:
	set_signal(_intro, light)


func create_signal(at: Transform3D) -> Node3D:
	var gate := SignalHead.new()
	gate.name = "RouteSignal"
	gate.transform = at
	add_child(gate, true)
	var stripe := Blocks.material(Color("ede8cc"))
	Blocks.box(gate, "StopLine", Vector3(Road.LANE_WIDTH * 4, 0.02, 0.43), Vector3(0, 0.018, 0), stripe)
	Blocks.box(gate, "SignalPost", Vector3(0.18, 5.14, 0.18), Vector3(8.76, 2.67, -8.2), _frame)
	Blocks.box(gate, "SignalArm", Vector3(8.4, 0.15, 0.20), Vector3(4.59, 5.15, -8.2), _frame)
	Blocks.box(gate, "SignalHousing", Vector3(0.70, 1.57, 0.22), Vector3(0.55, 4.43, -8.2), _frame)
	for index in _lit.size():
		var center := Vector3(0.55, 4.92 - index * 0.48, -8.06)
		gate.lamps.append(Blocks.box(gate, "Lamp", Vector3(0.42, 0.40, 0.09), center, _unlit))
	set_signal(gate, Light.RED)
	return gate


func set_signal(signal_root: Node3D, light: Light) -> void:
	var gate := signal_root as SignalHead
	for index in gate.lamps.size():
		gate.lamps[index].material_override = _lit[index] if index == light else _unlit


func place_finish(at: Transform3D) -> Node3D:
	var gate := Node3D.new()
	gate.name = "FinishGate"
	gate.transform = at
	add_child(gate)
	var mint := Blocks.material(Color("539387"))
	var cream := Blocks.material(Color("f0e5cc"))
	for side: int in [-1, 1]:
		Blocks.box(gate, "FinishPost", Vector3(0.34, 4.8, 0.36), Vector3(8.63 * side, 2.4, 0), mint)
	Blocks.box(gate, "FinishBeam", Vector3(17.6, 0.82, 0.46), Vector3(0, 4.54, 0), _frame)
	var finish_text := Label3D.new()
	finish_text.text = "ФИНИШ"
	finish_text.font = VCR_FONT
	finish_text.font_size = 54
	finish_text.pixel_size = 0.011
	finish_text.outline_size = 0
	finish_text.modulate = Color("d9f3dd")
	finish_text.position = Vector3(0, 4.56, 0.244)
	gate.add_child(finish_text)
	for row in range(2):
		for tile in range(16):
			if (row + tile) % 2 == 0:
				Blocks.box(gate, "FinishPaint", Vector3(0.83, 0.016, 0.36), Vector3((tile - 7.5) * 0.83, 0.02, (row - 0.5) * 0.36), cream)
	return gate
