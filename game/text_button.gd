extends Button

const HOVER_SCALE := 1.07
const HOVER_SECONDS := 0.16

var _scale_tween: Tween


func _ready() -> void:
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, empty)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_disabled_color", "font_focus_color"]:
		add_theme_color_override(color, Color.WHITE)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_update_pivot)
	mouse_entered.connect(_on_hover)
	mouse_exited.connect(_animate_scale.bind(false))
	focus_entered.connect(refresh_hover)
	focus_exited.connect(refresh_hover)
	_update_pivot()


func refresh_hover() -> void:
	_animate_scale(is_hovered())


func _update_pivot() -> void:
	pivot_offset = Vector2(0.0 if alignment == HORIZONTAL_ALIGNMENT_LEFT else size.x * 0.5, size.y * 0.5)


func _on_hover() -> void:
	if not disabled:
		GameSettings.play_button_hover()
	_animate_scale(true)


func _animate_scale(hovered: bool) -> void:
	if _scale_tween != null:
		_scale_tween.kill()
	var active := not disabled and (hovered or has_focus(true))
	var target := Vector2.ONE * (HOVER_SCALE if active else 1.0)
	_scale_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(self, "scale", target, HOVER_SECONDS)
