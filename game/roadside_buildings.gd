extends RefCounted

const ModelParts = preload("res://game/model_parts.gd")
const HOUSE_SOURCES: Array[PackedScene] = [
	preload("res://new_models/doma_i_dostoprem/doma/dom1.fbx"),
	preload("res://new_models/doma_i_dostoprem/doma/dom2.fbx"),
	preload("res://new_models/doma_i_dostoprem/doma/dom3.fbx"),
	preload("res://new_models/doma_i_dostoprem/doma/dom4.fbx"),
	preload("res://new_models/doma_i_dostoprem/doma/dom5.fbx"),
	preload("res://new_models/doma_i_dostoprem/doma/dom6.fbx"),
]
const LANDMARK_SOURCES: Array[PackedScene] = [
	preload("res://new_models/doma_i_dostoprem/dostoprem/bibl_push.fbx"),
	preload("res://new_models/doma_i_dostoprem/dostoprem/cercov.fbx"),
	preload("res://new_models/doma_i_dostoprem/dostoprem/dram_teatr.fbx"),
	preload("res://new_models/doma_i_dostoprem/dostoprem/mayakovsk.fbx"),
	preload("res://new_models/doma_i_dostoprem/dostoprem/mus_kino.fbx"),
	preload("res://new_models/doma_i_dostoprem/dostoprem/pojar_kolonhc.fbx"),
	preload("res://new_models/doma_i_dostoprem/dostoprem/tars_vorot.fbx"),
]
const LANDMARK_SCALES := [0.36, 0.43, 0.66, 0.65, 0.34, 0.65, 0.93]
const REVERSED_LANDMARKS := ["bibl_push", "mayakovsk", "mus_kino"]
const LANDMARK_SHARE := 0.30
const LOT_MARGIN := 0.85
const GRID_SIZE := 32.0
const ROAD_STEP := 4.0
const GROUND_Y := -0.12
const REAR_SETBACK := 20.0
const REAR_LOT_MARGIN := 0.35
const HOUSE_YAW := deg_to_rad(9.0)
const MAX_NEIGHBOUR_WIRE_GAP := 29.0


class Asset:
	var source: PackedScene
	var size: Vector3
	var offset: Vector3
	var model_scale: float
	var landmark: bool
	var yaw_offset: float
	var placements := 0
	var materials: Array[Material] = []


class Footprint:
	var points: PackedVector2Array
	var bounds: Rect2
	var building := false

	func _init(polygon: PackedVector2Array) -> void:
		points = polygon
		bounds = Rect2(points[0], Vector2.ZERO)
		for point in points:
			bounds = bounds.expand(point)


class Lot:
	var asset: Asset
	var frame: Transform3D
	var footprint: Footprint
	var distance: float
	var side: int
	var frontage: float


var _road
var _houses: Array[Asset] = []
var _landmarks: Array[Asset] = []
var _lots_by_section: Dictionary[int, Array] = {}
var _rear_lots_by_section: Dictionary[int, Array] = {}
var _wires_by_section: Dictionary[int, Array] = {}
var _occupied: Dictionary[Vector2i, Array] = {}
var _last_landmark: Asset
var _frontage := Vector2.ZERO
var _landmark_frontage := Vector2.ZERO


func _init(road: Node3D) -> void:
	_road = road
	for source in HOUSE_SOURCES:
		_houses.append(_measure(source, 0.52, false))
	for index in LANDMARK_SOURCES.size():
		_landmarks.append(_measure(LANDMARK_SOURCES[index], LANDMARK_SCALES[index], true))


func rebuild(first: int, last: int, replace_from: int, branches: PackedFloat32Array) -> int:
	_occupied.clear()
	_last_landmark = null
	_frontage = Vector2.ZERO
	_landmark_frontage = Vector2.ZERO
	for asset in _landmarks:
		asset.placements = 0
	_reserve_streets(first, last, branches)

	var first_changed := replace_from
	var section_length: float = _road.SECTION_LENGTH
	for index in range(first, last + 1):
		var lots: Array[Lot] = []
		if index < replace_from:
			for lot: Lot in _lots_by_section.get(index, []):
				if lot.asset == _last_landmark or not _is_clear(lot.footprint):
					first_changed = mini(first_changed, index)
					continue
				lots.append(lot)
				_record(lot)
		else:
			var rng := RandomNumberGenerator.new()
			rng.seed = 70243 + index * 137
			for row in 2:
				var distance := (index + (row * 2.0 + 1.0) / 4.0) * section_length
				_place_row(lots, distance + rng.randf_range(-1.6, 1.6), rng)
		_lots_by_section[index] = lots
	first_changed = mini(first_changed, _rebuild_rear(first, last, replace_from))
	first_changed = mini(first_changed, _rebuild_wires(first, last, replace_from))
	_occupied.clear()
	return first_changed


func populate(section: Node3D, index: int) -> Array[PackedVector3Array]:
	_add_models(section, _lots_by_section.get(index, []), "")
	_add_models(section, _rear_lots_by_section.get(index, []), "Rear_")
	if _wires_by_section.has(index):
		return _wires_by_section[index]
	return []


func _add_models(section: Node3D, lots: Array, prefix: String) -> void:
	for lot: Lot in lots:
		var asset := lot.asset
		var pivot := Node3D.new()
		pivot.name = "%s%s_%s_%d" % [prefix, asset.source.resource_path.get_file().get_basename(),
			"Left" if lot.side < 0 else "Right", roundi(lot.distance)]
		pivot.transform = lot.frame
		section.add_child(pivot, true)
		var model := asset.source.instantiate() as Node3D
		pivot.add_child(model)
		model.scale = Vector3.ONE * asset.model_scale
		model.position = asset.offset
		_apply_materials(model, asset)


func _rebuild_rear(first: int, last: int, replace_from: int) -> int:
	var first_changed := replace_from
	var section_length: float = _road.SECTION_LENGTH
	for index in range(first, last + 1):
		var lots: Array[Lot] = []
		if index < replace_from:
			for lot: Lot in _rear_lots_by_section.get(index, []):
				if not _is_clear(lot.footprint):
					first_changed = mini(first_changed, index)
					continue
				lots.append(lot)
				_reserve(lot.footprint)
		else:
			var rng := RandomNumberGenerator.new()
			rng.seed = 88297 + index * 149
			for row in 2:
				for side: int in [-1, 1]:
					var distance := (index + (row * 2.0 + 1.0) / 4.0) * section_length + rng.randf_range(-2.2, 2.2)
					var lot := _find_lot(_houses, side, distance, rng, REAR_SETBACK)
					if lot != null:
						lots.append(lot)
						_reserve(lot.footprint)
		_rear_lots_by_section[index] = lots
	return first_changed


func _measure(source: PackedScene, model_scale: float, landmark: bool) -> Asset:
	var model := source.instantiate() as Node3D
	_road.add_child(model)
	var bounds := ModelParts.model_bounds(model)
	model.free()
	var center := bounds.get_center()
	var asset := Asset.new()
	asset.source = source
	asset.size = bounds.size * model_scale
	asset.offset = -Vector3(center.x, bounds.position.y, center.z) * model_scale
	asset.model_scale = model_scale
	asset.landmark = landmark
	var name := source.resource_path.get_file().get_basename()
	asset.yaw_offset = PI if not landmark or name in REVERSED_LANDMARKS else 0.0
	return asset


func _apply_materials(model: Node3D, asset: Asset) -> void:
	var surface_index := 0
	var cached := not asset.materials.is_empty()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		for surface in part.mesh.get_surface_count():
			if cached:
				part.set_surface_override_material(surface, asset.materials[surface_index])
			else:
				var material := ModelParts.paint(part, surface, Color("a39c91"))
				material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
				asset.materials.append(material)
			surface_index += 1


func _place_row(lots: Array[Lot], distance: float, rng: RandomNumberGenerator) -> void:
	var first_side := -1 if rng.randi_range(0, 1) == 0 else 1
	var landmark_in_row := false
	for side: int in [first_side, -first_side]:
		var side_index := (side + 1) >> 1
		var deficit := _frontage[side_index] * LANDMARK_SHARE - _landmark_frontage[side_index]
		var lot: Lot
		if deficit > rng.randf_range(0.0, 5.0) and not landmark_in_row:
			# Leave room for a large building when a smaller neighbour would fill its next slot.
			var candidates: Array[Asset] = [_choose_landmark(rng)]
			lot = _find_lot(candidates, side, distance, rng)
		else:
			lot = _find_lot(_houses, side, distance, rng)
		if lot != null:
			landmark_in_row = landmark_in_row or lot.asset.landmark
			_record(lot)
			lots.append(lot)


func _choose_landmark(rng: RandomNumberGenerator) -> Asset:
	var start := rng.randi_range(0, _landmarks.size() - 1)
	var chosen: Asset
	for index in _landmarks.size():
		var asset := _landmarks[(start + index) % _landmarks.size()]
		if asset != _last_landmark and (chosen == null or asset.placements < chosen.placements):
			chosen = asset
	return chosen


func _find_lot(assets: Array[Asset], side: int, distance: float, rng: RandomNumberGenerator, extra_setback: float = 0.0) -> Lot:
	var start := rng.randi_range(0, assets.size() - 1)
	var front: float = _road.BAY_EDGE + _road.SIDEWALK_WIDTH + LOT_MARGIN + 0.35 + extra_setback
	var margin := REAR_LOT_MARGIN if extra_setback > 0.0 else LOT_MARGIN
	var street_frame: Transform3D = _road.sample(distance)
	var house_yaw := rng.randf_range(-HOUSE_YAW, HOUSE_YAW) if not assets[0].landmark else 0.0
	for setback: float in [0.0, 3.8, 7.6]:
		var lateral := side * (front + setback)
		for index in assets.size():
			var asset := assets[(start + index) % assets.size()]
			if asset == _last_landmark:
				continue
			var half_depth := (asset.size.z * cos(house_yaw) + asset.size.x * absf(sin(house_yaw))) * 0.5
			var center := lateral + side * half_depth
			if _road.lane_distance_scale(distance, center) <= 0.08:
				continue
			var origin := street_frame * Vector3(center, GROUND_Y, 0.0)
			var basis := street_frame.basis.rotated(Vector3.UP, side * PI * 0.5 + asset.yaw_offset + house_yaw)
			var frame := Transform3D(basis, origin)
			var footprint := _rectangle(frame, Vector2(asset.size.x, asset.size.z) * 0.5 + Vector2.ONE * margin)
			if _is_clear(footprint):
				var lot := Lot.new()
				lot.asset = asset
				lot.frame = frame
				lot.footprint = footprint
				footprint.building = true
				lot.distance = distance
				lot.side = side
				lot.frontage = asset.size.x * cos(house_yaw) / maxf(0.45, _road.lane_distance_scale(distance, lateral))
				return lot
	return null


func _record(lot: Lot) -> void:
	_reserve(lot.footprint)
	var side_index := (lot.side + 1) >> 1
	_frontage[side_index] += lot.frontage
	if lot.asset.landmark:
		lot.asset.placements += 1
		_last_landmark = lot.asset
		_landmark_frontage[side_index] += lot.frontage


func _rebuild_wires(first: int, last: int, replace_from: int) -> int:
	var first_changed := replace_from
	var previous: Lot
	var neighbour: Array[Lot] = [null, null]
	var rear_neighbour: Array[Lot] = [null, null]
	for index in range(first, last + 1):
		var wires: Array[PackedVector3Array] = []
		for lot: Lot in _lots_by_section[index]:
			_link_neighbour(wires, neighbour, lot, MAX_NEIGHBOUR_WIRE_GAP)
			if (previous != null and previous.distance == lot.distance
					and not previous.asset.landmark and not lot.asset.landmark):
				_add_wire(wires, previous, lot)
			previous = lot
		for lot: Lot in _rear_lots_by_section[index]:
			_link_neighbour(wires, rear_neighbour, lot, 40.0)
		if index < first_changed and wires != _wires_by_section.get(index, []):
			first_changed = index
		_wires_by_section[index] = wires
	return first_changed


func _link_neighbour(wires: Array[PackedVector3Array], neighbours: Array[Lot], lot: Lot, max_gap: float) -> void:
	var side_index := (lot.side + 1) >> 1
	var neighbour := neighbours[side_index]
	if not lot.asset.landmark and neighbour != null and lot.distance - neighbour.distance <= max_gap:
		_add_wire(wires, neighbour, lot)
	neighbours[side_index] = null if lot.asset.landmark else lot


func _add_wire(wires: Array[PackedVector3Array], first: Lot, second: Lot) -> void:
	var from := _wire_anchor(first, second.frame.origin)
	var to := _wire_anchor(second, first.frame.origin)
	var start := _flat(from)
	var end := _flat(to)
	var bounds := Rect2(start, Vector2.ZERO).expand(end)
	for key in _cells(bounds):
		for other: Footprint in _occupied.get(key, []):
			if (not other.building or other == first.footprint or other == second.footprint
					or not bounds.intersects(other.bounds, true)):
				continue
			for edge in other.points.size():
				var next := (edge + 1) % other.points.size()
				if Geometry2D.segment_intersects_segment(start, end, other.points[edge], other.points[next]) != null:
					return
	wires.append(PackedVector3Array([from, to]))


func _wire_anchor(lot: Lot, toward: Vector3) -> Vector3:
	var direction := lot.frame.basis.transposed() * (toward - lot.frame.origin)
	var edge := minf(lot.asset.size.x / maxf(absf(direction.x), 0.0001),
		lot.asset.size.z / maxf(absf(direction.z), 0.0001)) * 0.5
	var height := minf(10.0, lot.asset.size.y - 0.40)
	return lot.frame * Vector3(direction.x * edge, height, direction.z * edge)


func _reserve_streets(first: int, last: int, branches: PackedFloat32Array) -> void:
	var clearance: float = _road.BAY_EDGE + _road.SIDEWALK_WIDTH + 0.15
	var start: float = (first - 2) * _road.SECTION_LENGTH
	var end: float = (last + 3) * _road.SECTION_LENGTH
	var previous: Transform3D = _road.sample(start)
	for index in ceili((end - start) / ROAD_STEP):
		var current: Transform3D = _road.sample(start + (index + 1) * ROAD_STEP)
		_reserve(Footprint.new(PackedVector2Array([
			_flat(previous * Vector3(-clearance, 0.0, 0.0)),
			_flat(previous * Vector3(clearance, 0.0, 0.0)),
			_flat(current * Vector3(clearance, 0.0, 0.0)),
			_flat(current * Vector3(-clearance, 0.0, 0.0)),
		])))
		previous = current
	for distance in branches:
		var frame: Transform3D = _road.sample(distance, _road.BRANCH_X)
		_reserve(_rectangle(frame, Vector2(_road.BRANCH_LENGTH * 0.5 + 2.0, _road.BRANCH_SIDEWALK_EDGE + 0.5)))


func _rectangle(frame: Transform3D, half_size: Vector2) -> Footprint:
	return Footprint.new(PackedVector2Array([
		_flat(frame * Vector3(-half_size.x, 0, -half_size.y)),
		_flat(frame * Vector3(half_size.x, 0, -half_size.y)),
		_flat(frame * Vector3(half_size.x, 0, half_size.y)),
		_flat(frame * Vector3(-half_size.x, 0, half_size.y)),
	]))


func _reserve(footprint: Footprint) -> void:
	for key in _cells(footprint.bounds):
		if not _occupied.has(key):
			_occupied[key] = []
		_occupied[key].append(footprint)


func _is_clear(footprint: Footprint) -> bool:
	for key in _cells(footprint.bounds):
		for other: Footprint in _occupied.get(key, []):
			if (footprint.bounds.intersects(other.bounds, true)
					and not Geometry2D.intersect_polygons(footprint.points, other.points).is_empty()):
				return false
	return true


func _cells(bounds: Rect2) -> Array[Vector2i]:
	var first := Vector2i((bounds.position / GRID_SIZE).floor())
	var last := Vector2i((bounds.end / GRID_SIZE).floor())
	var keys: Array[Vector2i] = []
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			keys.append(Vector2i(x, y))
	return keys


func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
