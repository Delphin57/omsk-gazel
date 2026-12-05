extends CanvasLayer

const RetroScreen = preload("res://game/speed_blur.gdshader")
const SpeedStreaks = preload("res://game/speed_streaks.gd")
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
var _streaks := SpeedStreaks.new()
var _cab: Node3D
var _scene_intensity := 0.0
var _surge_left := 0.0
var _surge_duration := 1.0
var _surge_power := 0.0


func _ready() -> void:
	_camera = get_viewport().get_camera_3d()
	_cab = get_node("../Cab")
	_camera.far = CAMERA_FAR
	_base_fov = _camera.fov
	_base_fog_end = world_environment.environment.fog_depth_end
	_material.shader = RetroScreen
	_screen.name = "RetroScreen"
	_screen.material = _material
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_streaks.name = "SpeedStreaks"
	add_child(_streaks)
	_streaks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_speed_fraction(fraction: float) -> void:
	_target = pow(clampf(fraction, 0.0, 1.0), 1.35)


func set_scene_intensity(intensity: float) -> void:
	_scene_intensity = clampf(intensity, 0.0, 1.0)


func surge(power: float, seconds: float) -> void:
	_surge_power = clampf(power, 0.0, 1.0)
	_surge_duration = maxf(seconds, 0.01)
	_surge_left = _surge_duration
	_apply_effect(0.0)


func _process(delta: float) -> void:
	_strength = lerpf(_strength, _target, 1.0 - exp(-RESPONSE * delta))
	if absf(_strength - _target) < 0.001:
		_strength = _target
	_surge_left = maxf(0.0, _surge_left - delta)
	_apply_effect(delta)


func _apply_effect(delta: float) -> void:
	var pulse := _surge_power * smoothstep(0.0, 0.8, _surge_left / _surge_duration)
	var visual_strength := maxf(_strength, maxf(_scene_intensity, pulse))
	_camera.fov = lerpf(_base_fov, maximum_fov, visual_strength)
	world_environment.environment.fog_depth_end = lerpf(_base_fog_end, fog_end_at_speed, visual_strength)
	_material.set_shader_parameter("strength", visual_strength)
	var forward := -_cab.global_basis.z
	var facing := smoothstep(0.38, 0.92, forward.dot(-_camera.global_basis.z))
	var flow := maxf(smoothstep(0.41, 1.0, _strength) * 0.53, maxf(_scene_intensity * 0.72, pulse))
	var center := Vector2(0.5, 0.46)
	if flow * facing > 0.01:
		var vanishing_point := _camera.global_position + forward * 64.0
		center = (_camera.unproject_position(vanishing_point) / get_viewport().get_visible_rect().size).clamp(Vector2(0.22, 0.25), Vector2(0.78, 0.75))
	_streaks.advance(delta, flow * facing, center)
