extends CanvasLayer

const RetroScreen = preload("res://game/speed_blur.gdshader")
const RESPONSE := 6.0
const CAMERA_FAR := 82.0

@export var world_environment: WorldEnvironment
@export_range(75.0, 110.0, 1.0) var maximum_fov := 98.0
@export_range(30.0, 66.0, 1.0) var fog_end_at_speed := 56.0

var _screen := ColorRect.new()
var _material := ShaderMaterial.new()
var _camera: Camera3D
var _base_fov: float
var _base_fog_end: float
var _target := 0.0
var _strength := 0.0


func _ready() -> void:
	_camera = get_viewport().get_camera_3d()
	_camera.far = CAMERA_FAR
	_base_fov = _camera.fov
	_base_fog_end = world_environment.environment.fog_depth_end
	_material.shader = RetroScreen
	_screen.name = "RetroScreen"
	_screen.material = _material
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_speed_fraction(fraction: float) -> void:
	_target = pow(clampf(fraction, 0.0, 1.0), 1.35)


func _process(delta: float) -> void:
	if _strength == _target:
		return
	_strength = lerpf(_strength, _target, 1.0 - exp(-RESPONSE * delta))
	if absf(_strength - _target) < 0.001:
		_strength = _target
	_camera.fov = lerpf(_base_fov, maximum_fov, _strength)
	world_environment.environment.fog_depth_end = lerpf(_base_fog_end, fog_end_at_speed, _strength)
	_material.set_shader_parameter("strength", _strength)
