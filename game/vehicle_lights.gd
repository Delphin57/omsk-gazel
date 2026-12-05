extends Node3D

const Blocks = preload("res://game/blocks.gd")
const WARM_WHITE := Color("fff0c8")

var high_beam := false
var _lenses: StandardMaterial3D
var _beams: Array[SpotLight3D] = []


func setup(bounds: AABB, player_controlled: bool = false) -> void:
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
		if player_controlled:
			_add_beam(center)
	if not player_controlled:
		_add_beam(Vector3(lamp_x, lamp_y, lamp_z))
	apply_low_beam(player_controlled)


func apply_low_beam(player_controlled: bool) -> void:
	high_beam = false
	_lenses.emission_energy_multiplier = 1.15
	if player_controlled:
		_configure_beams(29.0, 33.0, 1.35, -0.085)
	else:
		_configure_beams(19.0, 39.0, 0.85, -0.10)


func toggle_high_beam() -> bool:
	if high_beam:
		apply_low_beam(true)
	else:
		high_beam = true
		_lenses.emission_energy_multiplier = 2.45
		_configure_beams(63.0, 24.0, 3.8, -0.035)
	return high_beam


func set_beam_visible(active: bool) -> void:
	for beam in _beams:
		beam.visible = active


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
