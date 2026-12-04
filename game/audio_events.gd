extends Node

enum Event { HORN, LANE_CHANGE, COLLISION, ARRIVAL, MISSED_STOP, DEPARTURE, PASSENGER_EXIT, PASSENGER_BOARD }

@export var horn: AudioStream = preload("res://audio/horn.wav")
@export var lane_change: AudioStream
@export var collision: AudioStream
@export var arrival: AudioStream
@export var missed_stop: AudioStream
@export var departure: AudioStream
@export var passenger_exit: AudioStream
@export var passenger_board: AudioStream

var _players: Dictionary[Event, AudioStreamPlayer] = {}


func _ready() -> void:
	var streams := {
		Event.HORN: horn,
		Event.LANE_CHANGE: lane_change,
		Event.COLLISION: collision,
		Event.ARRIVAL: arrival,
		Event.MISSED_STOP: missed_stop,
		Event.DEPARTURE: departure,
		Event.PASSENGER_EXIT: passenger_exit,
		Event.PASSENGER_BOARD: passenger_board,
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
