extends RefCounted

const Road = preload("res://game/road.gd")
const Rival = preload("res://game/rival.gd")

enum Stage { OFF, FADING, WAITING, PASSING }

const FADE_OUT := 0.52
const FADE_IN := 0.17
const PASS_SPEED := 30.0
const PASS_END := 31.0
const FOLLOW_DISTANCE := 42.0
const BAY_DIVIDER := Road.PARKING_X - Road.LANE_WIDTH * 0.5

var stage := Stage.OFF
var following_stop := -1
var _followed_player := false
var _observed_stop := -1
var _rival_entered := false
var _played := false
var _marker := 0.0
var _elapsed := 0.0


func is_fading_or_hidden() -> bool:
	return stage in [Stage.FADING, Stage.WAITING]


func advance(game, delta: float) -> bool:
	if following_stop >= 0:
		if game.rival.checkpoint == following_stop and (game._player_served[following_stop]
				or game.stop_index == following_stop and game.lane == Road.BUS_LANE):
			return false
		following_stop = -1
	if stage == Stage.OFF:
		_observe_bay(game)
		if stage == Stage.OFF:
			return false
	var rival: Rival = game.rival
	if is_fading_or_hidden() and (game.stop_index != _observed_stop or game.lane != Road.BUS_LANE):
		rival.set_visual_alpha(1.0)
		_played = false
		stage = Stage.OFF
		return false
	_elapsed += delta
	match stage:
		Stage.FADING:
			rival.progress = minf(rival.progress + rival.current_speed() * delta, maxf(rival.progress, _marker - 6.0))
			rival.place_on_road(game.road, 0.0)
			rival.set_visual_alpha(1.0 - smoothstep(0.0, FADE_OUT, _elapsed))
			if _elapsed >= FADE_OUT:
				stage = Stage.WAITING
		Stage.WAITING:
			if game.phase == game.Phase.STOPPED and (game._exit_total == 0 or game._exit_progress > 0.0 or game._exited > 0):
				_start_pass(game)
		Stage.PASSING:
			var previous := rival.progress
			rival.progress += PASS_SPEED * delta
			rival.place_on_road(game.road, 0.0)
			rival.set_visual_alpha(smoothstep(0.0, FADE_IN, _elapsed))
			if previous < _marker and rival.progress >= _marker:
				rival.skip_platform(false)
			if rival.progress >= _marker + PASS_END:
				rival.set_visual_alpha(1.0)
				game.traffic.release_passing_lane()
				stage = Stage.OFF
	return true


func finish_following(stop: int) -> bool:
	if following_stop != stop:
		return false
	following_stop = -1
	_followed_player = true
	return true


func _observe_bay(game) -> void:
	var stop: int = game.stop_index
	if stop >= game._stop_distances.size():
		return
	if _observed_stop != stop:
		_observed_stop = stop
		_rival_entered = false
		_played = false
	var marker: float = game._stop_distances[stop]
	var rival: Rival = game.rival
	# The split formation already owns its approach to the platform.
	if game.sequence.late.claims_platform(stop) or game._platforms[stop].queue_taken_by_rival or rival.checkpoint > stop:
		_rival_entered = true
		return
	if rival.checkpoint == stop and rival.progress >= marker - Road.BAY_BEFORE and rival.lateral >= BAY_DIVIDER:
		_rival_entered = true
	if _played or game.lane != Road.BUS_LANE or game.cab._lane_offset < BAY_DIVIDER:
		return
	if game.progress < marker - Road.BAY_BEFORE or game.progress > marker:
		return
	var lead: float = game.progress - rival.progress
	if (not _followed_player and rival.checkpoint == stop and not rival.at_platform
			and rival.passengers > 0 and lead > 0.0 and lead <= FOLLOW_DISTANCE):
		following_stop = stop
		return
	if _rival_entered and not game._player_has_bay_priority():
		return
	_played = true
	_marker = marker
	_elapsed = 0.0
	stage = Stage.FADING


func _start_pass(game) -> void:
	var rival: Rival = game.rival
	var lead_time := clampf(game._exit_total * 0.14, 0.27, 0.66)
	var from := _marker - PASS_SPEED * lead_time
	var lane := Road.RIGHT_LANE
	var right_limit: float = game.traffic.front_limit(from - 8.0, Road.lane_center(lane))
	var left_limit: float = game.traffic.front_limit(from - 8.0, Road.lane_center(lane - 1))
	if right_limit < _marker + PASS_END and left_limit > right_limit:
		lane -= 1
	game.traffic.reserve_passing_lane(lane, from - 8.0, _marker + PASS_END + 8.0, game.progress)
	rival.at_platform = false
	rival.checkpoint = _observed_stop
	rival.progress = from
	rival.travel_lane = lane
	rival.lateral = Road.lane_center(lane)
	rival.launch(PASS_SPEED)
	rival.place_on_road(game.road, 0.0)
	rival.play_pass()
	_elapsed = 0.0
	stage = Stage.PASSING
