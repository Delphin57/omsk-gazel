extends Node3D

const Passenger = preload("res://game/passenger.gd")
const SPACING := 40.0
const PATH_OFFSET := 2.95
const TURN_RADIUS := 0.55
const TURN_ARC := PI * TURN_RADIUS
const STOP_CLEARANCE := 18.0
const BRANCH_CLEARANCE := 10.0


class Walker:
	var phase: float
	var variant: int
	var height: float
	var person: Passenger


class Path:
	var start: float
	var end: float
	var side: int
	var speed: float
	var length: float
	var loop_length: float
	var walkers: Array[Walker] = []


@onready var _road = get_parent()
var _paths: Array[Path] = []
var _elapsed := 0.0
var _progress := 0.0


func configure(start: float, end: float, stops: PackedFloat32Array, branches: PackedFloat32Array) -> void:
	for child in get_children():
		child.queue_free()
	_paths.clear()
	_elapsed = 0.0
	_build_paths(start, end, -1, branches, BRANCH_CLEARANCE)
	_build_paths(start, end, 1, stops, STOP_CLEARANCE)


func follow(progress: float) -> void:
	_progress = progress


func _build_paths(start: float, end: float, side: int, gaps: PackedFloat32Array, clearance: float) -> void:
	var cursor := start
	for gap in gaps:
		_add_path(cursor, minf(end, gap - clearance), side)
		cursor = maxf(cursor, gap + clearance)
	_add_path(cursor, end, side)


func _add_path(start: float, end: float, side: int) -> void:
	var length := end - start
	if length < 25.0:
		return
	var path := Path.new()
	path.start = start
	path.end = end
	path.side = side
	path.length = length
	path.loop_length = 2.0 * (path.length + TURN_ARC)
	var rng := RandomNumberGenerator.new()
	var seed_value := roundi(start * 10.0) * 137 + side * 251
	rng.seed = posmod(seed_value, 2147483647)
	path.speed = rng.randf_range(1.13, 1.42)
	var count := maxi(2, roundi(path.loop_length / SPACING))
	var interval := path.loop_length / count
	var phase_shift := rng.randf_range(0.0, interval)
	for index in count:
		var walker := Walker.new()
		walker.phase = phase_shift + (index + rng.randf_range(-0.2, 0.2)) * interval
		walker.variant = rng.randi_range(0, Passenger.MODELS.size() - 1)
		walker.height = rng.randf_range(1.60, 1.78)
		path.walkers.append(walker)
	_paths.append(path)


func _process(delta: float) -> void:
	_elapsed += delta
	var spawn_distance: float = _road.BUILD_AHEAD
	for path in _paths:
		for walker in path.walkers:
			var travel := walker.phase + _elapsed * path.speed
			var location := _path_point(path, travel)
			var distance := absf(location.x - _progress)
			if distance > spawn_distance + 10.0:
				if walker.person != null:
					walker.person.queue_free()
					walker.person = null
				continue
			if walker.person == null:
				if distance > spawn_distance:
					continue
				walker.person = Passenger.new()
				walker.person.name = "Pedestrian"
				walker.person.height = walker.height
				add_child(walker.person, true)
				walker.person.set_variant(walker.variant)
			var at := _world_point(location, path.side)
			var ahead := _world_point(_path_point(path, travel + 0.10), path.side)
			walker.person.pose(at, ahead - at, travel * 1.23, 0.55)


func _path_point(path: Path, travel: float) -> Vector2:
	var phase := fposmod(travel, path.loop_length)
	if phase < path.length:
		return Vector2(path.start + phase, PATH_OFFSET - TURN_RADIUS)
	phase -= path.length
	if phase < TURN_ARC:
		var angle := phase / TURN_RADIUS
		return Vector2(path.end + sin(angle) * TURN_RADIUS, PATH_OFFSET - cos(angle) * TURN_RADIUS)
	phase -= TURN_ARC
	if phase < path.length:
		return Vector2(path.end - phase, PATH_OFFSET + TURN_RADIUS)
	var angle := (phase - path.length) / TURN_RADIUS
	return Vector2(path.start - sin(angle) * TURN_RADIUS, PATH_OFFSET + cos(angle) * TURN_RADIUS)


func _world_point(point: Vector2, side: int) -> Vector3:
	var lateral: float = _road.sidewalk_lateral(point.x, side, point.y)
	var frame: Transform3D = _road.sample(point.x, lateral)
	return frame.origin + Vector3.UP * _road.SIDEWALK_Y
