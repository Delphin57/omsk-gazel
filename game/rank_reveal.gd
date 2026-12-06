extends Control

const EXPLOSION_SHEET = preload("res://textures/finale_explosion.png")
const COLORS: Array[Color] = [
	Color("b6b8c5"), Color("459dff"), Color("29ff75"), Color("ffab0c"), Color("ff4429"),
]
const CUES: Array[AudioStream] = [
	null, preload("res://audio/rank_c.wav"), preload("res://audio/rank_b.wav"),
	preload("res://audio/rank_a.wav"), preload("res://audio/rank_s.wav"),
]

var _tier := 0
var _phase := 1.0
var _center := Vector2.ZERO


func reveal(badge: Label, tier: int) -> void:
	_tier = tier
	badge.add_theme_color_override("font_color", COLORS[tier])
	badge.add_theme_color_override("font_outline_color", Color("24202b"))
	badge.add_theme_constant_override("outline_size", 4)
	if tier == 0:
		return
	_center = badge.position + Vector2(badge.size.x - 42.0, badge.size.y * 0.55)
	_phase = 0.0
	badge.pivot_offset = Vector2(badge.size.x, badge.size.y * 0.5)
	badge.scale = Vector2.ONE * (0.74 if tier <= 2 else 1.44)
	badge.modulate.a = 0.55
	var effect := create_tween().set_parallel(true)
	effect.tween_property(badge, "scale", Vector2.ONE, 0.52).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	effect.tween_property(badge, "modulate:a", 1.0, 0.22)
	effect.tween_method(_animate, 0.0, 1.0, 0.30 + 0.21 * tier)
	if DisplayServer.get_name() != "headless":
		var cue := AudioStreamPlayer.new()
		cue.stream = CUES[tier]
		cue.volume_db = -4.0
		cue.finished.connect(cue.queue_free)
		add_child(cue)
		cue.play()
	if tier == 4:
		_burst()


func _animate(phase: float) -> void:
	_phase = phase
	queue_redraw()


func _draw() -> void:
	if _tier == 0 or _phase >= 1.0:
		return
	var speed := 1.0 - pow(1.0 - _phase, 2.5)
	var radius := lerpf(14.0, 24.0 + _tier * 19.0, speed)
	var color := COLORS[_tier]
	color.a = (1.0 - _phase) * (0.42 if _tier < 3 else 0.78)
	draw_arc(_center, radius, 0.0, TAU, 30, color, 2.0 + _tier * 0.65)
	if _tier >= 3:
		draw_arc(_center, radius * 0.72, 0.0, TAU, 28, color, 1.5)
	for index in _tier * 6:
		var ray := Vector2.from_angle(index * TAU / (_tier * 6.0))
		var reach := radius * (0.74 + 0.28 * sin(index * 17.0))
		var length := (5.0 + 3.0 * _tier) * (1.0 - _phase)
		draw_line(_center + ray * reach, _center + ray * (reach + length), color, 2.0)


func _burst() -> void:
	var frames := SpriteFrames.new()
	frames.set_animation_loop(&"default", false)
	frames.set_animation_speed(&"default", 14)
	for index in 6:
		var tile := AtlasTexture.new()
		tile.atlas = EXPLOSION_SHEET
		tile.region = Rect2(index % 3 * 80, floori(index / 3.0) * 80, 80, 80)
		frames.add_frame(&"default", tile)
	for index in 6:
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = frames
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var direction := Vector2.from_angle(index * TAU / 6.0)
		sprite.position = _center + direction * (39.0 if index % 2 == 0 else 66.0)
		sprite.scale = Vector2.ONE * (1.4 if index % 2 == 0 else 1.1)
		add_child(sprite)
		sprite.animation_finished.connect(sprite.queue_free)
		sprite.create_tween().tween_property(sprite, "position", sprite.position + direction * 34.0, 0.44)
		sprite.play(&"default", 1.0 - index * 0.05)
