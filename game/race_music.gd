extends Node

const START := preload("res://audio/new/nachalo.ogg")
const DRIVING := preload("res://audio/new/cikl_musika.ogg")
const RADIO := preload("res://audio/new/cikl_musika_radio.ogg")
const FINALE := preload("res://audio/new/konechnaia.ogg")
const AFTER_FINALE := preload("res://audio/new/posle_conechnoi.ogg")
const AFTER_FINALE_REPLY := preload("res://audio/new/posle_pisle_conechoi.ogg")
const FINISH := preload("res://audio/new/finish.ogg")
const ROAD_VOLUME := 1.6 * 1.15
const START_GAIN := 2.0
const DRIVING_GAIN := 1.20 * 1.30
const RADIO_GAIN := 1.20 / 1.15 * 1.30
const FINALE_VOLUME := 1.4 * 1.30 * 1.15
const FINISH_VOLUME := 1.15 * 1.30 / 2.5
const FINISH_FADE := 1.2

var _road_mix := AudioStreamSynchronized.new()
var _road: AudioStreamPlayer
var _finale: AudioStreamPlayer
var _finish: AudioStreamPlayer
var _after_finale := AudioStreamPlaylist.new()
var _driving_mix := 0.0
var _last_finale_position := 0.0
var _finished := false


func _ready() -> void:
	_road_mix.stream_count = 2
	_road_mix.set_sync_stream(0, DRIVING)
	_road_mix.set_sync_stream(1, RADIO)
	update_motion(0.0, 0.0)
	_road = _player("RouteMusic", _start_and_loop(_road_mix), ROAD_VOLUME)
	_finale = _player("FinaleMusic", FINALE, FINALE_VOLUME)
	_finish = _player("FinishMusic", FINISH, 0.0)
	_after_finale.stream_count = 2
	_after_finale.set_list_stream(0, AFTER_FINALE)
	_after_finale.set_list_stream(1, AFTER_FINALE_REPLY)
	_after_finale.loop = true
	_after_finale.fade_time = 0.05
	_finale.finished.connect(_play_after_finale)


func _start_and_loop(loop_track: AudioStream) -> AudioStreamInteractive:
	var countdown := AudioStreamSynchronized.new()
	countdown.stream_count = 1
	countdown.set_sync_stream(0, START)
	countdown.set_sync_stream_volume(0, linear_to_db(START_GAIN))
	var stream := AudioStreamInteractive.new()
	stream.clip_count = 2
	stream.set_clip_name(0, &"Countdown")
	stream.set_clip_name(1, &"Route")
	stream.set_clip_stream(0, countdown)
	stream.set_clip_stream(1, loop_track)
	stream.set_clip_auto_advance(0, AudioStreamInteractive.AUTO_ADVANCE_ENABLED)
	stream.set_clip_auto_advance_next_clip(0, 1)
	stream.add_transition(0, 1, AudioStreamInteractive.TRANSITION_FROM_TIME_END,
		AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_DISABLED, 0.0)
	return stream


func _player(player_name: String, stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.stream = stream
	player.volume_linear = volume
	add_child(player)
	return player


func start_countdown() -> void:
	_road.play()


func update_motion(delta: float, speed: float) -> void:
	var driving := smoothstep(0.1, 0.8, speed)
	_driving_mix = move_toward(_driving_mix, driving, delta / 0.65)
	_road_mix.set_sync_stream_volume(0, linear_to_db(maxf(0.0001, _driving_mix * DRIVING_GAIN)))
	_road_mix.set_sync_stream_volume(1, linear_to_db(maxf(0.0001, (1.0 - _driving_mix) * RADIO_GAIN)))


func start_finale() -> void:
	_last_finale_position = 0.0
	_finale.play()
	_fade_out(_road, 0.28)


func finale_position(simulated_time: float) -> float:
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy" or not _finale.playing:
		return simulated_time
	var heard := _finale.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	_last_finale_position = maxf(_last_finale_position, heard)
	return _last_finale_position


func _play_after_finale() -> void:
	if _finished or _finale.stream != FINALE:
		return
	_finale.stream = _after_finale
	_finale.play()


func play_finish() -> void:
	_finished = true
	_fade_out(_road, FINISH_FADE)
	_fade_out(_finale, FINISH_FADE)
	_finish.play()
	create_tween().tween_property(_finish, "volume_linear", FINISH_VOLUME, FINISH_FADE)


func _fade_out(player: AudioStreamPlayer, seconds: float) -> void:
	if not player.playing:
		return
	var fade := create_tween()
	fade.tween_property(player, "volume_linear", 0.0, seconds)
	fade.tween_callback(player.stop)
