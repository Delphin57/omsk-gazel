extends Node

const TRAFFIC_HORNS: Array[AudioStream] = [
	preload("res://audio/new/bib1.ogg"),
	preload("res://audio/new/bib2.ogg"),
	preload("res://audio/new/bib3.ogg"),
	preload("res://audio/new/bib4.ogg"),
]
const PLAYER_HORN = preload("res://audio/new/bib_our.ogg")
const RIVAL_HORN = preload("res://audio/new/bib_prot.ogg")
const HORN_GAIN := 0.40
const RaceMusic = preload("res://game/race_music.gd")
const PlayerEngine = preload("res://game/player_engine.gd")

enum Event {
	HORN, LANE_CHANGE, COLLISION, ARRIVAL, MISSED_STOP, DEPARTURE, PASSENGER_EXIT, PASSENGER_BOARD,
	INTRO_CHALLENGE, INTRO_REV, INTRO_WORD_BE, INTRO_WORD_FIRST, INTRO_COUNTDOWN, INTRO_TICK, INTRO_GO,
}

@export var horn: AudioStream = PLAYER_HORN
@export var held_horn: AudioStream = PLAYER_HORN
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
var music := RaceMusic.new()
var _engine := PlayerEngine.new()

static var _horn_rng := RandomNumberGenerator.new()


static func spatial_horn(parent: Node3D, pitch: float, volume_db: float, recording: AudioStream = null) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = "Horn"
	player.stream = recording if recording != null else TRAFFIC_HORNS[_horn_rng.randi_range(0, TRAFFIC_HORNS.size() - 1)]
	player.pitch_scale = pitch
	player.volume_db = volume_db + linear_to_db(HORN_GAIN)
	player.unit_size = 23.0
	player.max_distance = 66.0
	player.attenuation_filter_cutoff_hz = 12000.0
	player.attenuation_filter_db = -4.0
	parent.add_child(player)
	return player


func _ready() -> void:
	music.name = "RaceMusic"
	add_child(music)
	_engine.name = "PlayerEngine"
	add_child(_engine)
	_held_horn_player.name = "HeldHorn"
	_held_horn_player.stream = held_horn
	if held_horn is AudioStreamOggVorbis:
		var looped_horn := held_horn.duplicate() as AudioStreamOggVorbis
		looped_horn.loop = true
		_held_horn_player.stream = looped_horn
	_held_horn_player.volume_db = -5.0 + linear_to_db(HORN_GAIN)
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
		if event in [Event.HORN, Event.INTRO_CHALLENGE]:
			player.volume_db += linear_to_db(HORN_GAIN)
		add_child(player)
		_players[event] = player


func update_motion(delta: float, speed: float, speed_limit: float) -> void:
	music.update_motion(delta, speed)
	_engine.update_motion(delta, speed, speed_limit)


func finish_race() -> void:
	music.play_finish()
	_engine.fade_at_finish()


func play(event: Event) -> void:
	if DisplayServer.get_name() != "headless" and _players.has(event):
		_players[event].play()


func set_horn_pressed(pressed: bool) -> void:
	if pressed and held_horn != null and DisplayServer.get_name() != "headless":
		if not _held_horn_player.playing:
			_held_horn_player.play()
	else:
		_held_horn_player.stop()
