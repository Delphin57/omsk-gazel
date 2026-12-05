extends Node3D

const Blocks = preload("res://game/blocks.gd")
const CourseEvents = preload("res://game/course_events.gd")

const LANE_COUNT := 4
const LANE_WIDTH := 3.35
const RIGHT_LANE := LANE_COUNT - 1
const PARKING_X := 7.30
const CURB_X := 8.56
const SIGHT_LIMIT := 74.0
const BUILD_AHEAD := 96.0
const SECTION_LENGTH := 24.0
const TURN_LENGTH := 42.0
const TURN_RADIUS := TURN_LENGTH / (PI * 0.5)
const STOP_STRAIGHT_BEFORE := 56.0
const STOP_STRAIGHT_AFTER := 22.0
const JUNCTION_STRAIGHT_BEFORE := 46.0
const JUNCTION_STRAIGHT_AFTER := 24.0
const SWEEP_LENGTH := 108.0
const SWEEP_GAP := 12.0
const SWEEP_RADIUS := 55.0

class Bend:
	var start: float
	var length: float
	var radius: float
	var direction: float
	var entrance: Transform3D
	var exit: Transform3D

var _events: CourseEvents
var _stops := PackedFloat32Array()
var _finish := 0.0
var _turns: Array[Bend] = []
var _sweep_direction := 1.0
var _sections: Dictionary[int, Node3D] = {}

var _asphalt := Blocks.material(Color("41434a"))
var _ground := Blocks.material(Color("606361"))
var _sidewalk := Blocks.material(Color("898373"))
var _paint := Blocks.material(Color("c8c0a3"))
var _pole := Blocks.material(Color("404744"))
var _lamp := Blocks.material(Color("aca77f"))
var _facades: Array[StandardMaterial3D] = [
	Blocks.material(Color("825e51")),
	Blocks.material(Color("8e7862")),
	Blocks.material(Color("617175")),
	Blocks.material(Color("77766e")),
	Blocks.material(Color("69595b")),
]


static func lane_center(lane: int) -> float:
	return (float(lane) - (LANE_COUNT - 1) * 0.5) * LANE_WIDTH


func _ready() -> void:
	Blocks.box(self, "Ground", Vector3(20000, 0.2, 20000), Vector3(0, -0.22, 0), _ground)
	_asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sidewalk.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED


func configure(events: CourseEvents, stops: PackedFloat32Array, finish: float) -> void:
	_events = events
	_stops = stops
	_finish = finish
	_rebuild_bends()


func refresh_from(encounter: CourseEvents.Encounter, progress: float) -> void:
	_rebuild_bends()
	var affected := floori((encounter.distance - TURN_LENGTH * 0.5) / SECTION_LENGTH)
	for index in _sections.keys():
		if index >= affected:
			_sections[index].hide()
			_sections[index].queue_free()
			_sections.erase(index)
	follow(progress)


func sample(progress: float, lateral: float = 0.0) -> Transform3D:
	var frame := Transform3D.IDENTITY
	var previous_end := 0.0
	for bend in _turns:
		if progress < bend.start:
			break
		if progress < bend.start + bend.length:
			return _bend_frame(bend, progress - bend.start).translated_local(Vector3(lateral, 0, 0))
		frame = bend.exit
		previous_end = bend.start + bend.length
	return frame.translated_local(Vector3(lateral, 0, previous_end - progress))


func lane_distance_scale(progress: float, lateral: float) -> float:
	for bend in _turns:
		if progress < bend.start:
			break
		if progress < bend.start + bend.length:
			return 1.0 + lateral * bend.direction / bend.radius
	return 1.0


func follow(progress: float) -> void:
	var first := floori((progress - SIGHT_LIMIT - SECTION_LENGTH) / SECTION_LENGTH)
	var last := floori((progress + BUILD_AHEAD) / SECTION_LENGTH)
	for index in _sections.keys():
		if index < first or index > last:
			_sections[index].hide()
			_sections[index].queue_free()
			_sections.erase(index)
	for index in range(first, last + 1):
		if not _sections.has(index):
			_sections[index] = _build_section(index)


func _rebuild_bends() -> void:
	_turns.clear()
	_sweep_direction = 1.0
	var from := 48.0
	for leg in range(_stops.size() + 1):
		var to := _stops[leg] if leg < _stops.size() else _finish
		var end := to - STOP_STRAIGHT_BEFORE
		var encounter := _events.for_leg(leg)
		if encounter != null and (encounter.is_signal() or encounter.kind in [
			CourseEvents.Kind.TURN_LEFT, CourseEvents.Kind.TURN_RIGHT, CourseEvents.Kind.DRIFT,
		]):
			_add_sweeps(from, minf(end, encounter.distance - JUNCTION_STRAIGHT_BEFORE))
			if encounter.kind in [CourseEvents.Kind.TURN_LEFT, CourseEvents.Kind.TURN_RIGHT]:
				var direction := 1.0 if encounter.kind == CourseEvents.Kind.TURN_LEFT else -1.0
				_add_bend(encounter.distance - TURN_LENGTH * 0.5, TURN_LENGTH, TURN_RADIUS, direction)
			from = maxf(from, encounter.distance + JUNCTION_STRAIGHT_AFTER)
		_add_sweeps(from, end)
		from = to + STOP_STRAIGHT_AFTER


func _add_sweeps(from: float, to: float) -> void:
	var region := to - from
	if region < 50.0:
		return
	var count := maxi(1, roundi(region / SWEEP_LENGTH))
	var cell := region / count
	var arc := minf(45.0, (cell - 2.0 * SWEEP_GAP) * 0.5)
	for index in count:
		var start := from + cell * index + (cell - 2.0 * arc) * 0.5 - SWEEP_GAP * 0.5
		_add_bend(start, arc, SWEEP_RADIUS, _sweep_direction)
		_add_bend(start + arc + SWEEP_GAP, arc, SWEEP_RADIUS, -_sweep_direction)
		_sweep_direction = -_sweep_direction


func _add_bend(start: float, length: float, radius: float, direction: float) -> void:
	var bend := Bend.new()
	bend.start = start
	bend.length = length
	bend.radius = radius
	bend.direction = direction
	bend.entrance = sample(start)
	bend.exit = _bend_frame(bend, length)
	_turns.append(bend)


func _bend_frame(bend: Bend, distance: float) -> Transform3D:
	var arc := distance / bend.radius
	var local_point := Vector3(-bend.direction * bend.radius * (1.0 - cos(arc)), 0, -bend.radius * sin(arc))
	return bend.entrance * Transform3D(Basis(Vector3.UP, bend.direction * arc), local_point)


func _build_section(index: int) -> Node3D:
	var chunk_start := index * SECTION_LENGTH
	var chunk_end := chunk_start + SECTION_LENGTH
	var section := Node3D.new()
	section.name = "Street_%d" % index
	add_child(section)
	_ribbon(section, chunk_start, chunk_end, -7.3, 8.4, 0.0, _asphalt)
	_ribbon(section, chunk_start, chunk_end, 8.4, 12.9, 0.10, _sidewalk)
	_markings(section, chunk_start)

	var rng := RandomNumberGenerator.new()
	rng.seed = 5502 + index * 137
	for block in range(2):
		var distance := chunk_start + 6.0 + block * 12.0
		for side: int in [-1, 1]:
			if absf(lane_distance_scale(distance, side) - 1.0) < 0.025 and (side == 1 or not _near_branch(distance, 13.0)):
				var height := rng.randf_range(4.5, 14.0)
				var size := Vector3(rng.randf_range(6.5, 10.0), height, rng.randf_range(7.5, 10.6))
				_prop(section, "Block", distance, side * rng.randf_range(18.5, 22.0), height * 0.5 - 0.12, size, _facades[rng.randi_range(0, _facades.size() - 1)])
	var lamp_distance := chunk_start + 17.0
	if not _near_branch(lamp_distance, 8.0):
		for side: int in [-1, 1]:
			_prop(section, "LampPost", lamp_distance, 9.02 * side, 2.60, Vector3(0.13, 5.2, 0.13), _pole)
			_prop(section, "LampHead", lamp_distance, 8.77 * side, 5.18, Vector3(0.74, 0.13, 0.28), _lamp)
	for encounter in _events.encounters:
		if encounter.kind == CourseEvents.Kind.DRIFT and encounter.distance >= chunk_start and encounter.distance < chunk_end:
			_build_branch(section, encounter.distance)
	return section


func _markings(section: Node3D, chunk_start: float) -> void:
	for offset in range(0, 24, 2):
		var start := chunk_start + offset
		if not _near_branch(start + 1.0, 5.1):
			_ribbon(section, start, start + 2.0, -12.0, -7.30, 0.10, _sidewalk)
			_ribbon(section, start, start + 2.0, -6.86, -6.76, 0.012, _paint)
	_ribbon(section, chunk_start, chunk_start + SECTION_LENGTH, 6.76, 6.86, 0.012, _paint)
	for offset in [2.0, 14.0]:
		for separator in range(1, LANE_COUNT):
			var x := (separator - LANE_COUNT * 0.5) * LANE_WIDTH
			_ribbon(section, chunk_start + offset, chunk_start + offset + 4.7, x - 0.065, x + 0.065, 0.012, _paint)


func _near_branch(distance: float, radius: float) -> bool:
	for encounter in _events.encounters:
		if encounter.kind == CourseEvents.Kind.DRIFT and absf(encounter.distance - distance) < radius:
			return true
	return false


func _build_branch(section: Node3D, distance: float) -> void:
	_prop(section, "SideStreet", distance, -47.2, -0.057, Vector3(82, 0.13, 9.6), _asphalt)
	_prop(section, "SideWalk", distance - 5.83, -48.2, 0.02, Vector3(74, 0.16, 2.05), _sidewalk)
	_prop(section, "SideWalk", distance + 5.83, -48.2, 0.02, Vector3(74, 0.16, 2.05), _sidewalk)
	for x in [-79.0, -69.0, -59.0, -49.0, -39.0, -29.0, -19.0]:
		_prop(section, "SideMark", distance, x, 0.017, Vector3(3.8, 0.014, 0.11), _paint)


func _prop(section: Node3D, part_name: String, distance: float, lateral: float, height: float, size: Vector3, surface: Material) -> void:
	var box := Blocks.box(section, part_name, size, Vector3.ZERO, surface)
	box.transform = sample(distance, lateral).translated_local(Vector3(0, height, 0))


func _ribbon(section: Node3D, start: float, end: float, left: float, right: float, height: float, surface: Material) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(surface)
	var count := ceili((end - start) / 2.0)
	for step in count:
		var from := sample(lerpf(start, end, float(step) / count))
		var to := sample(lerpf(start, end, float(step + 1) / count))
		var a := from * Vector3(left, height, 0)
		var b := from * Vector3(right, height, 0)
		var c := to * Vector3(left, height, 0)
		var d := to * Vector3(right, height, 0)
		for point in [a, c, b, b, c, d]:
			mesh.set_normal(Vector3.UP)
			mesh.add_vertex(point)
	var strip := MeshInstance3D.new()
	strip.mesh = mesh.commit()
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	section.add_child(strip)
