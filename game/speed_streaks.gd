extends Control

const PARTICLE_COUNT := 42
const VisualEffects = preload("res://game/visual_effects.gd")

class Streak:
	var ray: Vector2
	var phase: float
	var rate: float
	var length: float
	var width: float
	var opacity: float


var _particles: Array[Streak] = []
var _intensity := 0.0
var _center := Vector2(0.5, 0.46)
var _line_count := PARTICLE_COUNT
var _line_color := Color.WHITE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 61122
	for index in PARTICLE_COUNT:
		var line := Streak.new()
		var angle := TAU * (index + rng.randf_range(-0.4, 0.4)) / PARTICLE_COUNT
		line.ray = Vector2.from_angle(angle)
		line.phase = rng.randf()
		line.rate = rng.randf_range(0.7, 1.45)
		line.length = rng.randf_range(0.12, 0.35)
		line.width = rng.randf_range(0.9, 2.45)
		line.opacity = rng.randf_range(0.35, 0.95)
		_particles.append(line)
	hide()


func advance(delta: float, intensity: float, center: Vector2, effects: VisualEffects) -> void:
	visible = intensity > 0.01
	if not visible:
		return
	_intensity = intensity
	_center = center
	_line_count = clampi(effects.line_count, 1, PARTICLE_COUNT)
	_line_color = effects.line_color
	for line in _particles:
		line.phase = fposmod(line.phase + delta * line.rate * effects.line_speed * lerpf(0.55, 1.9, intensity), 1.0)
	queue_redraw()


func _draw() -> void:
	var half_screen := size * 0.5
	var origin := size * _center
	for index in _line_count:
		var line := _particles[floori(float(index) * PARTICLE_COUNT / _line_count)]
		var travel := pow(line.phase, 1.8)
		var distance := lerpf(0.39, 1.5, travel)
		var tail_distance := maxf(0.36, distance - line.length * lerpf(0.55, 1.25, _intensity) * (0.35 + travel))
		var ray := line.ray * half_screen
		var across := ray.normalized().orthogonal() * line.width * (0.35 + travel * 0.8)
		var head := origin + ray * distance
		var tail := origin + ray * tail_distance
		var opacity := smoothstep(0.02, 0.30, line.phase) * (1.0 - smoothstep(0.82, 1.0, line.phase))
		var tint := _line_color
		tint.a *= opacity * line.opacity * _intensity * 0.83
		draw_colored_polygon(PackedVector2Array([tail, head - across, head + across]), tint)
