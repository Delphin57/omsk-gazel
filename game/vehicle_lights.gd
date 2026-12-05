extends Node3D

const Blocks = preload("res://game/blocks.gd")
const WARM_WHITE := Color("fff0c8")

var high_beam := false
var _lenses: StandardMaterial3D
var _beams: Array[SpotLight3D] = []


func setup(bounds: AABB) -> void:
	name = "Headlights"
	_lenses = Blocks.material(WARM_WHITE)
	_lenses.emission_enabled = true
	_lenses.emission = WARM_WHITE
	var lamp_x := bounds.get_center().x
	var lamp_y := bounds.position.y + bounds.size.y * 0.32
	var lamp_z := bounds.position.z - 0.05
	for side in [-1.0, 1.0]:
		var center := Vector3(lamp_x + side * bounds.size.x * 0.36, lamp_y, lamp_z)
		Blocks.box(self, "Lens", Vector3(bounds.size.x * 0.13, bounds.size.y * 0.085, 0.10), center, _lenses)
		_add_beam(center)
	_apply_low_beam()


func _apply_low_beam() -> void:
	high_beam = false
	_lenses.emission_energy_multiplier = 1.15
	_configure_beams(29.0, 33.0, 1.35, -0.085)


func set_high_beam(active: bool) -> void:
	if high_beam == active:
		return
	if active:
		high_beam = true
		_lenses.emission_energy_multiplier = 4.9
		_configure_beams(63.0, 24.0, 7.6, -0.035)
	else:
		_apply_low_beam()


func _add_beam(center: Vector3) -> void:
	var beam := SpotLight3D.new()
	beam.position = center
	beam.light_color = WARM_WHITE
	beam.spot_attenuation = 0.85
	beam.spot_angle_attenuation = 0.6
	beam.shadow_enabled = false
	add_child(beam)
	_beams.append(beam)


func _configure_beams(reach: float, angle: float, energy: float, pitch: float) -> void:
	for beam in _beams:
		beam.spot_range = reach
		beam.spot_angle = angle
		beam.light_energy = energy
		beam.rotation.x = pitch
