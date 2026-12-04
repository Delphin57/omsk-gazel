extends Node3D

const Blocks = preload("res://game/blocks.gd")
const Road = preload("res://game/road.gd")

enum Light { RED, YELLOW, GREEN }

var _lamps: Array[MeshInstance3D] = []
var _lit: Array[StandardMaterial3D] = []
var _unlit := Blocks.material(Color("344549"))
var _frame := Blocks.material(Color("243b43"))


func _ready() -> void:
	var stripe := Blocks.material(Color("ede8cc"))
	Blocks.box(self, "StopLine", Vector3(Road.LANE_WIDTH * 4, 0.02, 0.43), Vector3(0, 0.018, -3.6), stripe)
	Blocks.box(self, "SignalPost", Vector3(0.18, 5.14, 0.18), Vector3(8.76, 2.67, -11.8), _frame)
	Blocks.box(self, "SignalArm", Vector3(8.4, 0.15, 0.20), Vector3(4.59, 5.15, -11.8), _frame)
	Blocks.box(self, "SignalHousing", Vector3(0.70, 1.57, 0.22), Vector3(0.55, 4.43, -11.8), _frame)
	var colors: Array[Color] = [Color("fc5b51"), Color("ffd261"), Color("6becac")]
	for index in colors.size():
		var surface := Blocks.material(colors[index])
		surface.emission_enabled = true
		surface.emission = colors[index]
		surface.emission_energy_multiplier = 0.6
		_lit.append(surface)
		_lamps.append(Blocks.box(self, "Lamp", Vector3(0.42, 0.40, 0.09), Vector3(0.55, 4.92 - index * 0.48, -11.66), _unlit))
	show_light(Light.RED)


func show_light(light: Light) -> void:
	for index in _lamps.size():
		_lamps[index].material_override = _lit[index] if index == light else _unlit


func place_finish(distance: float) -> void:
	var mint := Blocks.material(Color("539387"))
	var cream := Blocks.material(Color("f0e5cc"))
	for side: int in [-1, 1]:
		Blocks.box(self, "FinishPost", Vector3(0.34, 4.8, 0.36), Vector3(8.63 * side, 2.4, -distance), mint)
	Blocks.box(self, "FinishBeam", Vector3(17.6, 0.82, 0.46), Vector3(0, 4.54, -distance), _frame)
	var finish_text := Label3D.new()
	finish_text.text = "ФИНИШ"
	finish_text.font_size = 54
	finish_text.pixel_size = 0.011
	finish_text.outline_size = 0
	finish_text.modulate = Color("d9f3dd")
	finish_text.position = Vector3(0, 4.56, -distance + 0.244)
	add_child(finish_text)
	for row in range(2):
		for tile in range(16):
			if (row + tile) % 2 == 0:
				Blocks.box(self, "FinishPaint", Vector3(0.83, 0.016, 0.36), Vector3((tile - 7.5) * 0.83, 0.02, -distance + (row - 0.5) * 0.36), cream)
