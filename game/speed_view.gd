extends CanvasLayer

const StreakBlur = preload("res://game/speed_blur.gdshader")
const RESPONSE := 6.0

@export var world_environment: WorldEnvironment
@export_range(75.0, 110.0, 1.0) var maximum_fov := 98.0
@export_range(0.008, 0.090, 0.001) var maximum_fog_density := 0.036

var _blur := ColorRect.new()
var _material := ShaderMaterial.new()
var _camera: Camera3D
var _base_fov: float
var _base_density: float
var _target := 0.0
var _strength := 0.0


func _ready() -> void:
	_camera = get_viewport().get_camera_3d()
	_base_fov = _camera.fov
	_base_density = world_environment.environment.fog_density
	_material.shader = StreakBlur
	_blur.name = "PeripheralBlur"
	_blur.material = _material
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_blur)
	_blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blur.hide()


func set_speed_fraction(fraction: float) -> void:
	_target = pow(clampf(fraction, 0.0, 1.0), 1.35)


func _process(delta: float) -> void:
	if _strength == _target:
		return
	_strength = lerpf(_strength, _target, 1.0 - exp(-RESPONSE * delta))
	if absf(_strength - _target) < 0.001:
		_strength = _target
	_camera.fov = lerpf(_base_fov, maximum_fov, _strength)
	world_environment.environment.fog_density = lerpf(_base_density, maximum_fog_density, _strength)
	_material.set_shader_parameter("strength", _strength)
	_blur.visible = _strength > 0.008
