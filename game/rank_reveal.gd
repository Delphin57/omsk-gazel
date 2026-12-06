extends Control

const ResultsLine = preload("res://game/results_line.gd")
const COLORS := {
	"D": Color("999999"),
	"C": Color("00d9ff"),
	"B": Color("33ff33"),
	"A": Color("bf2eff"),
	"S": Color.YELLOW,
}
const BADGE_SIZE := Vector2(400, 370)
const REVEAL_CENTER := Vector2(640, 350)
const DOCK_CENTER := Vector2(981, 373)

var _glow := TextureRect.new()
var _glyph := ResultsLine.new()
var _caption := ResultsLine.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = BADGE_SIZE
	pivot_offset = size * 0.5
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.26, 0.64, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.06), Color(1, 1, 1, 0),
	])
	var texture := GradientTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = gradient
	_glow.texture = texture
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.size = Vector2(348, 348)
	_glow.position = (size - _glow.size) * 0.5
	add_child(_glow)
	_caption.position = Vector2(60, 35)
	_caption.size = Vector2(280, 44)
	_caption.configure("РАНГ", 29, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 1.33)
	add_child(_caption)
	_glyph.position = Vector2(55, 75)
	_glyph.size = Vector2(290, 235)
	_glyph.configure("", 214, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 4.07)
	add_child(_glyph)
	hide()


func set_rank(value: String) -> void:
	_glow.modulate = COLORS[value]
	_glyph.set_text(value)


func animate(age: float) -> void:
	if age < 0.0:
		hide()
		return
	show()
	var settle := smoothstep(0.63, 1.40, age)
	position = REVEAL_CENTER.lerp(DOCK_CENTER, settle) - pivot_offset
	scale = Vector2.ONE * lerpf(2.05, 1.0, settle)
	modulate.a = lerpf(0.22, 1.0, smoothstep(0.0, 0.18, age))
	_glyph.animate(age)
	_caption.animate(age)
