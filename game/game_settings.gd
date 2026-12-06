extends Node

const CONFIG_PATH := "user://settings.cfg"
const LOOK_MIN := 0.25
const LOOK_MAX := 2.50
const HOVER_SOUND := preload("res://audio/new/ui11121.ogg")

var volume := 1.0
var look_multiplier := 1.0
var _dirty := false
var _button_hover := AudioStreamPlayer.new()


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		volume = clampf(_read_number(config, "volume"), 0.0, 1.0)
		look_multiplier = clampf(_read_number(config, "look_multiplier"), LOOK_MIN, LOOK_MAX)
	_apply_volume()
	_button_hover.name = "ButtonHover"
	_button_hover.stream = HOVER_SOUND
	_button_hover.volume_db = -8.0
	_button_hover.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_button_hover)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	_apply_volume()
	_dirty = true


func set_look_multiplier(value: float) -> void:
	look_multiplier = clampf(value, LOOK_MIN, LOOK_MAX)
	_dirty = true


func play_button_hover() -> void:
	if DisplayServer.get_name() != "headless":
		_button_hover.play()


func save() -> void:
	if not _dirty:
		return
	var config := ConfigFile.new()
	config.set_value("settings", "volume", volume)
	config.set_value("settings", "look_multiplier", look_multiplier)
	var error := config.save(CONFIG_PATH)
	if error == OK:
		_dirty = false
	else:
		push_warning("Could not save game settings: %s" % error_string(error))


func _apply_volume() -> void:
	# Master is the first bus in every Godot audio bus layout.
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))
	AudioServer.set_bus_mute(0, volume == 0.0)


func _read_number(config: ConfigFile, key: String) -> float:
	var value: Variant = config.get_value("settings", key, 1.0)
	if (value is float or value is int) and is_finite(float(value)):
		return float(value)
	return 1.0
