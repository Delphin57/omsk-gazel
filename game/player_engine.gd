extends AudioStreamPlayer

const IDLE := preload("res://audio/new/idle-dvig.ogg")
const LOW := preload("res://audio/new/dvig1.ogg")
const MEDIUM := preload("res://audio/new/dvig2.ogg")
const HIGH := preload("res://audio/new/dvig3.ogg")
const ENGINE_VOLUME := 1.15
const IDLE_GAIN := 1.10
const DRIVING_GAIN := 1.20
const MIX_SECONDS := 0.35

var _loops := AudioStreamSynchronized.new()
var _gears := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])
var _finished := false


func _ready() -> void:
	_loops.stream_count = 4
	_loops.set_sync_stream(0, IDLE)
	_loops.set_sync_stream(1, LOW)
	_loops.set_sync_stream(2, MEDIUM)
	_loops.set_sync_stream(3, HIGH)
	stream = _loops
	volume_linear = ENGINE_VOLUME
	update_motion(0.0, 0.0, 1.0)
	play()


func update_motion(delta: float, speed: float, speed_limit: float) -> void:
	if _finished:
		return
	var fraction := clampf(speed / speed_limit, 0.0, 1.0)
	var moving := smoothstep(0.1, 1.4, speed)
	var middle := smoothstep(0.24, 0.57, fraction)
	var high := smoothstep(0.68, 0.97, fraction)
	var target := Vector4(1.0 - moving, moving * (1.0 - middle), moving * middle * (1.0 - high), moving * high)
	for index in _gears.size():
		_gears[index] = move_toward(_gears[index], target[index], delta / MIX_SECONDS)
		var gain := IDLE_GAIN if index == 0 else DRIVING_GAIN
		_loops.set_sync_stream_volume(index, linear_to_db(maxf(0.0001, _gears[index] * gain)))


func fade_at_finish() -> void:
	_finished = true
	var fade := create_tween()
	fade.tween_property(self, "volume_linear", 0.0, 0.65)
	fade.tween_callback(stop)
