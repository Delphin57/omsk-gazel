extends Node3D

const Blocks = preload("res://game/blocks.gd")
const ModelParts = preload("res://game/model_parts.gd")
const Road = preload("res://game/road.gd")
const SIGNAL = preload("res://new_models/models1/svetofor.fbx")
const VCR_FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")
const LENS_NAMES := ["Cylinder_002", "Cylinder", "Cylinder_011"]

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
	_intro = create_signal(Transform3D.IDENTITY)
	_intro.name = "StartSignal"


func show_starting_count(count: int) -> void:
	var light := Light.RED
	if count == 1:
		light = Light.YELLOW
	elif count == 0:
		light = Light.GREEN
	set_signal(_intro, light)


func create_signal(at: Transform3D) -> Node3D:
	var gate := SignalHead.new()
	gate.name = "RouteSignal"
	gate.transform = at
	add_child(gate, true)
	var stripe := Blocks.material(Color("ede8cc"))
	Blocks.box(gate, "StopLine", Vector3(Road.LANE_WIDTH * Road.LANE_COUNT, 0.02, 0.43), Vector3(0, 0.018, 0), stripe)

	var model := SIGNAL.instantiate() as Node3D
	model.position = Vector3(8.76, 0, -8.2)
	model.rotation.y = -PI * 0.5
	gate.add_child(model)
	var support := model.get_node("Cube_008") as MeshInstance3D
	ModelParts.paint(support, 0, Color("243b43"))
	var housing := model.get_node("Cube_007") as MeshInstance3D
	ModelParts.paint(housing, 0, Color("243b43"))
	var head_z := housing.position.z
	var head := Node3D.new()
	model.add_child(head)
	housing.reparent(head, false)
	for lens_name in LENS_NAMES:
		model.get_node(lens_name).reparent(head, false)

	for lane in Road.LANE_COUNT:
		var lane_head := head if lane == 0 else head.duplicate() as Node3D
		lane_head.name = "Lane%dSignal" % (lane + 1)
		if lane != 0:
			model.add_child(lane_head)
		lane_head.position.z = model.position.x - head_z - Road.lane_center(lane)
		for lens_name in LENS_NAMES:
			gate.lamps.append(lane_head.get_node(lens_name) as MeshInstance3D)
	set_signal(gate, Light.RED)
	return gate


func set_signal(signal_root: Node3D, light: Light) -> void:
	var gate := signal_root as SignalHead
	for index in gate.lamps.size():
		var color := index % _lit.size()
		gate.lamps[index].material_override = _lit[color] if color == light else _unlit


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
	finish_text.text = "КОНЕЧНАЯ"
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
