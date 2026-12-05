extends CanvasLayer

const RetroScreen = preload("res://game/speed_blur.gdshader")
const SpeedStreaks = preload("res://game/speed_streaks.gd")
const VisualEffects = preload("res://game/visual_effects.gd")
const RESPONSE := 6.0
const CAMERA_FAR := 82.0

@export var world_environment: WorldEnvironment
@export var effects: VisualEffects = VisualEffects.new()
## Set to 0–1 in the Remote Inspector to preview the effects at a fixed speed. -1 follows the race.
@export_range(-1.0, 1.0, 0.05) var preview_speed := -1.0
## Trigger one camera kick in the Remote Inspector.
@export var preview_impact := false
@export_range(30.0, 66.0, 1.0) var fog_end_at_speed := 56.0

var _screen := ColorRect.new()
var _material := ShaderMaterial.new()
var _camera: Camera3D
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
	var line_strength := maxf(smoothstep(effects.line_threshold, 1.001, _strength) * 0.53, maxf(_scene_intensity * 0.72, pulse))
	if preview_speed >= 0.0:
		visual_strength = preview_speed
		line_strength = smoothstep(effects.line_threshold, 1.001, preview_speed) * 0.53
	_cab.apply_camera_effects(effects, preview_speed)
	if preview_impact:
		preview_impact = false
		_cab.impact(1.0)
	_camera.fov = lerpf(effects.base_fov, effects.maximum_fov, visual_strength) if effects.dynamic_fov else effects.base_fov
	world_environment.environment.fog_depth_end = lerpf(_base_fog_end, fog_end_at_speed, visual_strength)
	_material.set_shader_parameter("strength", visual_strength * effects.motion_blur)
	_material.set_shader_parameter("pixel_height", float(effects.pixel_height) if effects.pixelation else 0.0)
	_material.set_shader_parameter("color_steps", float(effects.color_levels - 1))
	_material.set_shader_parameter("posterization", effects.posterization_strength if effects.posterization else 0.0)
	_material.set_shader_parameter("dithering", effects.dithering)
	var forward := -_cab.global_basis.z
	var facing := smoothstep(0.38, 0.92, forward.dot(-_camera.global_basis.z))
	var flow := clampf(line_strength * effects.line_intensity, 0.0, 1.0) if effects.speed_lines else 0.0
	var center := Vector2(0.5, 0.46)
	if flow * facing > 0.01:
		var vanishing_point := _camera.global_position + forward * 64.0
		center = (_camera.unproject_position(vanishing_point) / get_viewport().get_visible_rect().size).clamp(Vector2(0.22, 0.25), Vector2(0.78, 0.75))
	_streaks.advance(delta, flow * facing, center, effects)
