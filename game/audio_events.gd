extends Node

const TRAFFIC_HORN = preload("res://audio/horn.wav")

enum Event {
	HORN, LANE_CHANGE, COLLISION, ARRIVAL, MISSED_STOP, DEPARTURE, PASSENGER_EXIT, PASSENGER_BOARD,
	INTRO_CHALLENGE, INTRO_REV, INTRO_WORD_BE, INTRO_WORD_FIRST, INTRO_COUNTDOWN, INTRO_TICK, INTRO_GO,
}

@export var horn: AudioStream = TRAFFIC_HORN
@export var held_horn: AudioStream = preload("res://audio/horn_hold.wav")
@export var lane_change: AudioStream
@export var collision: AudioStream = preload("res://audio/impact.wav")
@export var arrival: AudioStream
@export var missed_stop: AudioStream
@export var departure: AudioStream
@export var passenger_exit: AudioStream
@export var passenger_board: AudioStream
@export_group("Race introduction")
@export var intro_challenge: AudioStream
@export var intro_rev: AudioStream
@export var intro_word_be: AudioStream
@export var intro_word_first: AudioStream
@export var intro_countdown: AudioStream
@export var intro_tick: AudioStream
@export var intro_go: AudioStream

var _players: Dictionary[Event, AudioStreamPlayer] = {}
var _held_horn_player := AudioStreamPlayer.new()


static func spatial_horn(parent: Node3D, pitch: float, volume: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = "Horn"
	player.stream = TRAFFIC_HORN
	player.pitch_scale = pitch
	player.volume_db = volume
	player.unit_size = 23.0
	player.max_distance = 66.0
	player.attenuation_filter_cutoff_hz = 12000.0
	player.attenuation_filter_db = -4.0
	parent.add_child(player)
	return player


func _ready() -> void:
	_held_horn_player.name = "HeldHorn"
	_held_horn_player.stream = held_horn
	_held_horn_player.volume_db = -5.0
	add_child(_held_horn_player)
	var streams := {
		Event.HORN: horn,
		Event.LANE_CHANGE: lane_change,
		Event.COLLISION: collision,
		Event.ARRIVAL: arrival,
		Event.MISSED_STOP: missed_stop,
		Event.DEPARTURE: departure,
		Event.PASSENGER_EXIT: passenger_exit,
		Event.PASSENGER_BOARD: passenger_board,
		Event.INTRO_CHALLENGE: intro_challenge,
		Event.INTRO_REV: intro_rev,
		Event.INTRO_WORD_BE: intro_word_be,
		Event.INTRO_WORD_FIRST: intro_word_first,
		Event.INTRO_COUNTDOWN: intro_countdown,
		Event.INTRO_TICK: intro_tick,
		Event.INTRO_GO: intro_go,
	}
	for event: Event in streams:
		var stream: AudioStream = streams[event]
		if stream == null:
			continue
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = -5.0
		add_child(player)
		_players[event] = player


func play(event: Event) -> void:
	if DisplayServer.get_name() != "headless" and _players.has(event):
		_players[event].play()


func set_horn_pressed(pressed: bool) -> void:
	if pressed and held_horn != null and DisplayServer.get_name() != "headless":
		if not _held_horn_player.playing:
			_held_horn_player.play()
	else:
		_held_horn_player.stop()
