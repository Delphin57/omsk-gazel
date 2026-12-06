extends Node3D

const Blocks = preload("res://game/blocks.gd")
const ModelParts = preload("res://game/model_parts.gd")
const CourseEvents = preload("res://game/course_events.gd")
const RoadsideBuildings = preload("res://game/roadside_buildings.gd")
const SidewalkWalkers = preload("res://game/sidewalk_walkers.gd")
const ASPHALT_TEXTURE = preload("res://textures/asphalt.png")
const SIDEWALK_TEXTURE = preload("res://textures/sidewalk.png")
const STREET_LAMP = preload("res://new_models/models1/fonar.fbx")
const GUARDRAIL = preload("res://new_models/models1/otboinik.fbx")
const STREET_FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")

const LANE_COUNT := 4
const LANE_WIDTH := 3.35
const RIGHT_LANE := LANE_COUNT - 1
const BUS_LANE := LANE_COUNT
const PARKING_X := 2.5 * LANE_WIDTH
const CURB_X := 10.26
const ROAD_EDGE := 7.30
const BAY_EDGE := 10.10
const SIDEWALK_WIDTH := 4.5
const SIDEWALK_Y := 0.10
const BRANCH_X := -47.2
const BRANCH_LENGTH := 82.0
const BRANCH_WIDTH := 9.6
const BRANCH_SIDEWALK_EDGE := BRANCH_WIDTH * 0.5 + 2.05
const BAY_BEFORE := 110.0
const BAY_AFTER := 48.0
const BAY_TAPER := 15.0
const SIGHT_LIMIT := 74.0
const BUILD_AHEAD := 96.0
const SECTION_LENGTH := 24.0
const TURN_LENGTH := 42.0
const TURN_RADIUS := TURN_LENGTH / (PI * 0.5)
const STOP_STRAIGHT_BEFORE := BAY_BEFORE
const STOP_STRAIGHT_AFTER := BAY_AFTER
const JUNCTION_STRAIGHT_BEFORE := 46.0
const JUNCTION_STRAIGHT_AFTER := 24.0
const SWEEP_LENGTH := 108.0
const SWEEP_GAP := 12.0
const SWEEP_RADIUS := 55.0
const RAILS_PER_SECTION := 10
const LAMP_WIRE_HEIGHT := 5.15

class Bend:
	var start: float
	var length: float
	var radius: float
	var direction: float
	var entrance: Transform3D
	var exit: Transform3D

var _events: CourseEvents
var _stops := PackedFloat32Array()
var _bus_bays := PackedFloat32Array()
var _finish := 0.0
var _turns: Array[Bend] = []
var _sweep_direction := 1.0
var _sections: Dictionary[int, Node3D] = {}
var _buildings: RoadsideBuildings
var _walkers: SidewalkWalkers
var _first_section: int
var _last_section: int
var _rail_mesh: Mesh
var _rail_material: Material
var _rail_transform: Transform3D
var _rail_length: float

var _asphalt := Blocks.material(Color.WHITE)
var _ground := Blocks.material(Color("606361"))
var _sidewalk := Blocks.material(Color.WHITE)
var _paint := Blocks.material(Color("c8c0a3"))
var _lamp := Blocks.material(Color("aca77f"))
var _wire := Blocks.material(Color("242723"))
var _bus_paint := Blocks.material(Color("f0c65e"))


static func lane_center(lane: int) -> float:
	return (float(lane) - (LANE_COUNT - 1) * 0.5) * LANE_WIDTH


func _ready() -> void:
	Blocks.box(self, "Ground", Vector3(20000, 0.2, 20000), Vector3(0, -0.22, 0), _ground)
	_asphalt.albedo_texture = ModelParts.posterized_albedo(ASPHALT_TEXTURE)
	_asphalt.uv1_triplanar = true
	_asphalt.uv1_world_triplanar = true
	_asphalt.uv1_scale = Vector3.ONE / 8.0
	_asphalt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sidewalk.albedo_texture = SIDEWALK_TEXTURE
	_sidewalk.uv1_triplanar = true
	_sidewalk.uv1_world_triplanar = true
	_sidewalk.uv1_scale = Vector3.ONE / 2.4
	_sidewalk.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_sidewalk.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bus_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wire.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lamp.emission_enabled = true
	_lamp.emission = Color("aca77f")
	_lamp.emission_energy_multiplier = 0.4

	var rail := GUARDRAIL.instantiate() as Node3D
	add_child(rail)
	var part := rail.get_node("Cylinder_016") as MeshInstance3D
	var bounds := ModelParts.model_bounds(rail)
	_rail_mesh = part.mesh
	_rail_material = ModelParts.paint(part, 0, Color("7b8282"))
	_rail_length = bounds.size.x
	_rail_transform = part.transform
	_rail_transform.origin.x -= bounds.get_center().x
	_rail_transform.origin.z -= bounds.get_center().z
	rail.free()
	_buildings = RoadsideBuildings.new(self)
	_walkers = SidewalkWalkers.new()
	_walkers.name = "SidewalkWalkers"
	add_child(_walkers)


func configure(events: CourseEvents, stops: PackedFloat32Array, finish: float, tutorial_stop: float = -INF) -> void:
	_events = events
	_stops = stops
	_bus_bays = stops.duplicate()
	if is_finite(tutorial_stop):
		_bus_bays.insert(0, tutorial_stop)
	_finish = finish
	_rebuild_bends()
	var start := tutorial_stop if is_finite(tutorial_stop) else 0.0
	_first_section = floori((start - SIGHT_LIMIT - SECTION_LENGTH) / SECTION_LENGTH)
	_last_section = ceili((finish + BUILD_AHEAD + SIGHT_LIMIT) / SECTION_LENGTH)
	_buildings.rebuild(_first_section, _last_section, _first_section, _branch_distances())
	_walkers.configure(_first_section * SECTION_LENGTH, (_last_section + 1) * SECTION_LENGTH,
		_bus_bays, _branch_distances(true))


func bus_bay_end(progress: float) -> float:
	for stop in _bus_bays:
		if progress >= stop - BAY_BEFORE + BAY_TAPER and progress <= stop + BAY_AFTER - BAY_TAPER:
			return stop + BAY_AFTER - BAY_TAPER
	return -INF


func has_bus_lane(progress: float) -> bool:
	return is_finite(bus_bay_end(progress))


func _right_edge(progress: float) -> float:
	for stop in _bus_bays:
		if progress >= stop - BAY_BEFORE and progress <= stop + BAY_AFTER:
			var entering := smoothstep(stop - BAY_BEFORE, stop - BAY_BEFORE + BAY_TAPER, progress)
			var leaving := 1.0 - smoothstep(stop + BAY_AFTER - BAY_TAPER, stop + BAY_AFTER, progress)
			return lerpf(ROAD_EDGE, BAY_EDGE, entering * leaving)
	return ROAD_EDGE


func sidewalk_lateral(progress: float, side: int, offset: float) -> float:
	return _right_edge(progress) + offset if side > 0 else -ROAD_EDGE - offset


func refresh_from(encounter: CourseEvents.Encounter, progress: float) -> void:
	_rebuild_bends()
	var affected := floori((encounter.distance - TURN_LENGTH * 0.5 - BRANCH_SIDEWALK_EDGE) / SECTION_LENGTH)
	affected = _buildings.rebuild(_first_section, _last_section, affected, _branch_distances())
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
	_walkers.follow(progress)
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
	_ribbon(section, chunk_start, chunk_end, -ROAD_EDGE, ROAD_EDGE, 0.0, _asphalt, 0.0, 1.0)
	_build_sidewalks(section, chunk_start, chunk_end)
	_markings(section, chunk_start)
	_build_guardrails(section, chunk_start)

	var rng := RandomNumberGenerator.new()
	rng.seed = 5502 + index * 137
	for wire in _buildings.populate(section, index):
		_hanging_wire(section, "BuildingWire", wire[0], wire[1], rng.randf_range(0.55, 1.10), 0.075)
	var lamp_distance := chunk_start + 17.0
	if not _near_branch(lamp_distance, 8.0):
		for side: int in [-1, 1]:
			var x := _lamp_x(lamp_distance, side)
			var lamp := STREET_LAMP.instantiate() as Node3D
			lamp.name = "LeftStreetLamp" if side < 0 else "RightStreetLamp"
			lamp.transform = sample(lamp_distance, x).translated_local(Vector3.UP * SIDEWALK_Y)
			lamp.rotate_object_local(Vector3.UP, -side * PI * 0.5)
			section.add_child(lamp)
			ModelParts.paint(lamp.get_node("Cube_015") as MeshInstance3D, 0, Color("404744"))
			(lamp.get_node("Cube_017") as MeshInstance3D).material_override = _lamp
			var next := lamp_distance + SECTION_LENGTH
			if not _near_branch(next, 8.0) and not _near_branch((lamp_distance + next) * 0.5, 15.0):
				var from := sample(lamp_distance, x).origin + Vector3.UP * LAMP_WIRE_HEIGHT
				var to := sample(next, _lamp_x(next, side)).origin + Vector3.UP * LAMP_WIRE_HEIGHT
				_hanging_wire(section, "LampWire", from, to, rng.randf_range(0.38, 0.68), 0.048)
	for stop in _bus_bays:
		for distance in [stop - 78.0, stop - 25.0, stop + 16.0]:
			if distance >= chunk_start and distance < chunk_end:
				_bus_stencil(section, distance)
	for encounter in _events.encounters:
		if encounter.kind == CourseEvents.Kind.DRIFT and encounter.distance >= chunk_start and encounter.distance < chunk_end:
			_build_branch(section, encounter.distance)
	return section


func _build_sidewalks(section: Node3D, start: float, end: float) -> void:
	_ribbon(section, start, end, ROAD_EDGE, ROAD_EDGE + SIDEWALK_WIDTH, SIDEWALK_Y, _sidewalk, 1.0, 1.0)
	var cursor := start
	for encounter in _events.encounters:
		if encounter.kind != CourseEvents.Kind.DRIFT:
			continue
		var gap_start := encounter.distance - BRANCH_SIDEWALK_EDGE
		var gap_end := encounter.distance + BRANCH_SIDEWALK_EDGE
		if gap_start >= end or gap_end <= cursor:
			continue
		if gap_start > cursor:
			_ribbon(section, cursor, gap_start, -ROAD_EDGE - SIDEWALK_WIDTH, -ROAD_EDGE, SIDEWALK_Y, _sidewalk)
		cursor = gap_end
	if cursor < end:
		_ribbon(section, cursor, end, -ROAD_EDGE - SIDEWALK_WIDTH, -ROAD_EDGE, SIDEWALK_Y, _sidewalk)


func _markings(section: Node3D, chunk_start: float) -> void:
	for offset in range(0, 24, 2):
		var start := chunk_start + offset
		if not _near_branch(start + 1.0, 5.1):
			_ribbon(section, start, start + 2.0, -6.86, -6.76, 0.012, _paint)
	for offset in range(0, 24, 4):
		var start := chunk_start + offset
		if has_bus_lane(start + 2.0):
			_ribbon(section, start, start + 2.5, 6.67, 6.79, 0.012, _bus_paint)
			_ribbon(section, start, start + 4.0, ROAD_EDGE - 0.37, ROAD_EDGE - 0.24, 0.013, _paint, 1.0, 1.0)
		else:
			_ribbon(section, start, start + 4.0, 6.76, 6.86, 0.012, _paint)
	for offset in [2.0, 14.0]:
		for separator in range(1, LANE_COUNT):
			var x := (separator - LANE_COUNT * 0.5) * LANE_WIDTH
			_ribbon(section, chunk_start + offset, chunk_start + offset + 4.7, x - 0.065, x + 0.065, 0.012, _paint)


func _lamp_x(distance: float, side: int) -> float:
	return sidewalk_lateral(distance, side, 0.82 if side > 0 else 1.72)


func _build_guardrails(section: Node3D, chunk_start: float) -> void:
	var spacing := SECTION_LENGTH / RAILS_PER_SECTION
	var spans: Array[Transform3D] = []
	for index in RAILS_PER_SECTION:
		var start := chunk_start + index * spacing
		var end := start + spacing
		if _overlaps_bus_bay(start, end):
			continue
		var edge := ROAD_EDGE + 0.18
		spans.append(_rail_span(sample(start, edge).origin, sample(end, edge).origin))
		if not _near_branch((start + end) * 0.5, 4.8 + spacing * 0.5):
			spans.append(_rail_span(sample(end, -edge).origin, sample(start, -edge).origin))
	_add_guardrails(section, "Guardrails", spans)


func _overlaps_bus_bay(start: float, end: float) -> bool:
	for stop in _bus_bays:
		if start < stop + BAY_AFTER and end > stop - BAY_BEFORE:
			return true
	return false


func _rail_span(from: Vector3, to: Vector3) -> Transform3D:
	var offset := to - from
	var along := offset.normalized()
	var basis := Basis(offset / _rail_length, Vector3.UP, along.cross(Vector3.UP))
	return Transform3D(basis, from.lerp(to, 0.5) + Vector3.UP * 0.10) * _rail_transform


func _add_guardrails(section: Node3D, batch_name: String, spans: Array[Transform3D]) -> void:
	if spans.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _rail_mesh
	batch.instance_count = spans.size()
	for index in spans.size():
		batch.set_instance_transform(index, spans[index])
	var rails := MultiMeshInstance3D.new()
	rails.name = batch_name
	rails.multimesh = batch
	rails.material_override = _rail_material
	rails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	section.add_child(rails)


func _bus_stencil(section: Node3D, distance: float) -> void:
	var stencil := Label3D.new()
	stencil.font = STREET_FONT
	stencil.text = "А"
	stencil.font_size = 82
	stencil.pixel_size = 0.035
	stencil.outline_size = 0
	stencil.modulate = Color("ffbe13")
	section.add_child(stencil)
	stencil.transform = sample(distance, PARKING_X).translated_local(Vector3.UP * 0.022)
	stencil.rotate_object_local(Vector3.RIGHT, -PI * 0.5)


func _hanging_wire(section: Node3D, cable_name: String, from: Vector3, to: Vector3, sag: float, width: float) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(_wire)
	var down := Vector3.DOWN * width
	var previous := from
	var normal := (to - from).cross(Vector3.UP).normalized()
	for index in range(1, 13):
		var t := index / 12.0
		var current := from.lerp(to, t) + Vector3.DOWN * (4.0 * sag * t * (1.0 - t))
		for point in [previous, current, previous + down, previous + down, current, current + down]:
			mesh.set_normal(normal)
			mesh.add_vertex(point)
		previous = current
	var cable := MeshInstance3D.new()
	cable.name = cable_name
	cable.mesh = mesh.commit()
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	section.add_child(cable, true)


func _near_branch(distance: float, radius: float) -> bool:
	for encounter in _events.encounters:
		if encounter.kind == CourseEvents.Kind.DRIFT and absf(encounter.distance - distance) < radius:
			return true
	return false


func _branch_distances(include_possible: bool = false) -> PackedFloat32Array:
	var distances := PackedFloat32Array()
	for encounter in _events.encounters:
		if encounter.kind == CourseEvents.Kind.DRIFT or (include_possible and encounter.kind in [
			CourseEvents.Kind.LIGHT, CourseEvents.Kind.TURN_LEFT, CourseEvents.Kind.TURN_RIGHT,
		]):
			distances.append(encounter.distance)
	return distances


func _build_branch(section: Node3D, distance: float) -> void:
	_prop(section, "SideStreet", distance, BRANCH_X, -0.057, Vector3(BRANCH_LENGTH, 0.13, BRANCH_WIDTH), _asphalt)
	var walk_width := BRANCH_SIDEWALK_EDGE - BRANCH_WIDTH * 0.5
	var walk_length := -ROAD_EDGE - (BRANCH_X - BRANCH_LENGTH * 0.5)
	for side: int in [-1, 1]:
		var walk_distance := distance + side * (BRANCH_SIDEWALK_EDGE - walk_width * 0.5)
		_prop(section, "SideWalk", walk_distance, -ROAD_EDGE - walk_length * 0.5,
			SIDEWALK_Y - 0.08, Vector3(walk_length, 0.16, walk_width), _sidewalk)
	for x in [-79.0, -69.0, -59.0, -49.0, -39.0, -29.0, -19.0]:
		_prop(section, "SideMark", distance, x, 0.017, Vector3(3.8, 0.014, 0.11), _paint)
	var frame := sample(distance)
	var spans: Array[Transform3D] = []
	for index in 32:
		var from := -10.0 - index * 2.4
		var to := from - 2.4
		spans.append(_rail_span(frame * Vector3(from, 0, 4.98), frame * Vector3(to, 0, 4.98)))
		spans.append(_rail_span(frame * Vector3(to, 0, -4.98), frame * Vector3(from, 0, -4.98)))
	_add_guardrails(section, "SideStreetGuardrails", spans)


func _prop(section: Node3D, part_name: String, distance: float, lateral: float, height: float, size: Vector3, surface: Material) -> void:
	var box := Blocks.box(section, part_name, size, Vector3.ZERO, surface)
	box.transform = sample(distance, lateral).translated_local(Vector3(0, height, 0))


func _ribbon(section: Node3D, start: float, end: float, left: float, right: float, height: float, surface: Material, track_left: float = 0.0, track_right: float = 0.0) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(surface)
	var count := ceili((end - start) / 2.0)
	for step in count:
		var from_distance := lerpf(start, end, float(step) / count)
		var to_distance := lerpf(start, end, float(step + 1) / count)
		var from := sample(from_distance)
		var to := sample(to_distance)
		var from_extra := _right_edge(from_distance) - ROAD_EDGE
		var to_extra := _right_edge(to_distance) - ROAD_EDGE
		var a := from * Vector3(left + from_extra * track_left, height, 0)
		var b := from * Vector3(right + from_extra * track_right, height, 0)
		var c := to * Vector3(left + to_extra * track_left, height, 0)
		var d := to * Vector3(right + to_extra * track_right, height, 0)
		for point in [a, c, b, b, c, d]:
			mesh.set_normal(Vector3.UP)
			mesh.add_vertex(point)
	var strip := MeshInstance3D.new()
	strip.mesh = mesh.commit()
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	section.add_child(strip)
