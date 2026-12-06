extends Node

const TRAFFIC_HORNS: Array[AudioStream] = [
	preload("res://audio/new/bib1.ogg"),
	preload("res://audio/new/bib2.ogg"),
	preload("res://audio/new/bib3.ogg"),
	preload("res://audio/new/bib4.ogg"),
]
const PLAYER_HORN = preload("res://audio/new/bib_our.ogg")
const RIVAL_HORN = preload("res://audio/new/bib_prot.ogg")
const OTHER_HORN_GAIN := 0.16
const RIVAL_HORN_GAIN := OTHER_HORN_GAIN * 0.5
const EVENT_VOLUME_DB := -5.0
const ORB_VOLUME_DB := 8.0
const EFFECTS_BUS := &"RaceEffects"
const EFFECT_PLAYERS := &"RaceEffectPlayers"
const RaceMusic = preload("res://game/race_music.gd")
const PlayerEngine = preload("res://game/player_engine.gd")

enum Event {
	HORN, LANE_CHANGE, COLLISION, ARRIVAL, MISSED_STOP, DEPARTURE, PASSENGER_EXIT, PASSENGER_BOARD,
	INTRO_CHALLENGE, INTRO_REV, INTRO_WORD_BE, INTRO_WORD_FIRST, INTRO_COUNTDOWN, INTRO_TICK, INTRO_GO,
	ORB_APPEAR,
}

@export var horn: AudioStream = PLAYER_HORN
@export var held_horn: AudioStream = PLAYER_HORN
@export var lane_change: AudioStream
@export var collision: AudioStream = preload("res://audio/collision_sounds.tres")
@export var arrival: AudioStream
@export var missed_stop: AudioStream
@export var departure: AudioStream
@export var passenger_exit: AudioStream
@export var passenger_board: AudioStream
@export var orb_appear: AudioStream = preload("res://audio/new/ufo1.ogg")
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


static func add_effect_player(parent: Node, player: Node) -> void:
	player.set(&"bus", EFFECTS_BUS)
	player.add_to_group(EFFECT_PLAYERS)
	parent.add_child(player)


static func effects_enabled() -> bool:
	return not AudioServer.is_bus_mute(AudioServer.get_bus_index(EFFECTS_BUS))


static func play_effect(player: Node) -> void:
	if DisplayServer.get_name() != "headless" and effects_enabled():
		player.call(&"play")


static func spatial_horn(parent: Node3D, pitch: float, volume_db: float, recording: AudioStream = null) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = "Horn"
	player.stream = recording if recording != null else TRAFFIC_HORNS[_horn_rng.randi_range(0, TRAFFIC_HORNS.size() - 1)]
	player.pitch_scale = pitch
	var gain := RIVAL_HORN_GAIN if recording == RIVAL_HORN else OTHER_HORN_GAIN
	player.volume_db = volume_db + linear_to_db(gain)
	player.unit_size = 23.0
	player.max_distance = 66.0
	player.attenuation_filter_cutoff_hz = 12000.0
	player.attenuation_filter_db = -4.0
	add_effect_player(parent, player)
	return player


func _ready() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(EFFECTS_BUS), false)
	music.name = "RaceMusic"
	add_child(music)
	_engine.name = "PlayerEngine"
	add_effect_player(self, _engine)
	_held_horn_player.name = "HeldHorn"
	_held_horn_player.stream = held_horn
	if held_horn is AudioStreamOggVorbis:
		var looped_horn := held_horn.duplicate() as AudioStreamOggVorbis
		looped_horn.loop = true
		_held_horn_player.stream = looped_horn
	_held_horn_player.volume_db = EVENT_VOLUME_DB
	add_effect_player(self, _held_horn_player)
	var streams := {
		Event.HORN: horn,
		Event.LANE_CHANGE: lane_change,
		Event.COLLISION: collision,
		Event.ARRIVAL: arrival,
		Event.MISSED_STOP: missed_stop,
		Event.DEPARTURE: departure,
		Event.PASSENGER_EXIT: passenger_exit,
		Event.PASSENGER_BOARD: passenger_board,
		Event.ORB_APPEAR: orb_appear,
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
		player.volume_db = EVENT_VOLUME_DB
		if event == Event.INTRO_CHALLENGE:
			player.volume_db += linear_to_db(RIVAL_HORN_GAIN)
		elif event == Event.ORB_APPEAR:
			player.volume_db = ORB_VOLUME_DB
		add_effect_player(self, player)
		_players[event] = player


func update_motion(delta: float, speed: float, speed_limit: float) -> void:
	if not effects_enabled():
		return
	music.update_motion(delta, speed)
	_engine.update_motion(delta, speed, speed_limit)


func finish_race() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(EFFECTS_BUS), true)
	get_tree().call_group(EFFECT_PLAYERS, &"stop")
	music.play_finish()


func play(event: Event) -> void:
	if _players.has(event):
		play_effect(_players[event])


func set_horn_pressed(pressed: bool) -> void:
	if pressed and held_horn != null:
		if not _held_horn_player.playing:
			play_effect(_held_horn_player)
	else:
		_held_horn_player.stop()
