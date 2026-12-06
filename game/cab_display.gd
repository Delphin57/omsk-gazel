extends Control

enum Kind { ROUTE, SPEEDOMETER, MANIFEST }

const FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")
const SURFACE = preload("res://game/instrument_surface.gdshader")
const INK := Color("0b2120")
const LIGHT := Color("49ff5f")
const MUTED := Color("34d674")
const LINE := Color("287649")
const ROUTE_LINE := Color("39d069")
const ACTIVE := Color("ffae00")
const DEPARTURE := Color.RED
const SCORE_GAIN := Color("27ff43")
const SCORE_LOSS := Color("ff2525")
const SCORE_CHANGE_SECONDS := 0.9
const MAP_FEED_TOP := 47.0
const MAP_FEED_BOTTOM := 230.0
const MAP_FEED_HEIGHT := MAP_FEED_BOTTOM - MAP_FEED_TOP
const MAP_CURSOR_Y := 114.0
const MAP_ROW_SPACING := 68.0
const MAP_BEND_LIMIT := 14.0
const MAP_BEND_ANGLE := deg_to_rad(42.0)
const MAP_CURVE_STEPS := 16

var surface: MeshInstance3D
var _kind: Kind
var _viewport: SubViewport
var _material: ShaderMaterial
var _powered := false
var _map_feed: Control
var _names := PackedStringArray()
var _distances := PackedFloat32Array()
var _road_sample: Callable
var _finish_distance := 0.0
var _speed := -1
var _marker := 0.0
var _map_bend := 0.0
var _finish := false
var _stop := 0
var _status := ""
var _departing := false
var _stop_warning := false
var _warning_lit := false
var _score := 0
var _passengers := 0
var _capacity := 0
var _score_change := 0
var _score_change_left := 0.0


func bind(model: Node3D, kind: Kind) -> void:
	_kind = kind
	_viewport = SubViewport.new()
	_viewport.name = "InstrumentContent"
	_viewport.disable_3d = true
	match _kind:
		Kind.ROUTE:
			_viewport.size = Vector2i(400, 280)
		Kind.SPEEDOMETER:
			_viewport.size = Vector2i(192, 192)
		Kind.MANIFEST:
			_viewport.size = Vector2i(384, 160)
	model.add_child(_viewport)
	_viewport.add_child(self)
	set_process(false)
	size = Vector2(_viewport.size)
	surface = model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_project_texture(surface)
	if _kind == Kind.ROUTE:
		_build_map_feed()
	_refresh()


func configure_route(stop_names: PackedStringArray, stop_distances: PackedFloat32Array, finish_distance: float, road_sample: Callable) -> void:
	_names = stop_names
	_distances = stop_distances
	_finish_distance = finish_distance
	_road_sample = road_sample
	_refresh()


func power_on() -> void:
	_powered = true
	_material.set_shader_parameter("powered_on", true)
	_refresh()


func update_speed(speed: float) -> void:
	var kmh := roundi(speed * 3.6)
	if _speed == kmh:
		return
	_speed = kmh
	_refresh()


func update_manifest(score: int, passengers: int, capacity: int) -> void:
	if _score == score and _passengers == passengers and _capacity == capacity:
		return
	if _capacity > 0 and _score != score:
		_score_change = score - _score
		_score_change_left = SCORE_CHANGE_SECONDS
		set_process(true)
	_score = score
	_passengers = passengers
	_capacity = capacity
	_refresh()


func _process(delta: float) -> void:
	_score_change_left -= delta
	if _score_change_left <= 0.0:
		_score_change = 0
		set_process(false)
		_refresh()


func update_position(progress: float, stop_index: int, status: String, departing: bool, stop_warning: bool, warning_lit: bool) -> void:
	var marker := 0.0
	if not _distances.is_empty():
		var index := 0
		while index < _distances.size() and progress >= _distances[index]:
			index += 1
		var start := _distances[index - 1] if index > 0 else 0.0
		var end := _distances[index] if index < _distances.size() else _finish_distance
		var fraction := clampf(inverse_lerp(start, end, progress), 0.0, 1.0)
		marker = snappedf((index + fraction) * MAP_ROW_SPACING, 0.125)
	var bend := _local_road_bend(progress)
	var finish := stop_index >= _distances.size()
	if (_marker == marker and _map_bend == bend and _stop == stop_index and _status == status
			and _finish == finish and _departing == departing and _stop_warning == stop_warning and _warning_lit == warning_lit):
		return
	_marker = marker
	_map_bend = bend
	_stop = stop_index
	_status = status
	_finish = finish
	_departing = departing
	_stop_warning = stop_warning
	_warning_lit = warning_lit
	_map_feed.visible = not (departing or stop_warning)
	_refresh()


func _local_road_bend(progress: float) -> float:
	if not _road_sample.is_valid():
		return 0.0
	# Show the nearby change of heading at a readable scale on the small screen.
	var before: Transform3D = _road_sample.call(clampf(progress - 8.0, 0.0, _finish_distance))
	var ahead: Transform3D = _road_sample.call(clampf(progress + 32.0, 0.0, _finish_distance))
	var forward := -ahead.basis.z
	var angle := atan2(before.basis.x.dot(forward), -before.basis.z.dot(forward))
	return snappedf(MAP_BEND_LIMIT * clampf(angle / MAP_BEND_ANGLE, -1.0, 1.0), 0.25)


func _build_map_feed() -> void:
	var window := Control.new()
	window.position = Vector2(0, MAP_FEED_TOP)
	window.size = Vector2(size.x, MAP_FEED_HEIGHT)
	window.clip_contents = true
	add_child(window)
	_map_feed = Control.new()
	window.add_child(_map_feed)
	_map_feed.draw.connect(_draw_map_feed)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	if _kind == Kind.MANIFEST:
		_draw_manifest()
		return
	if _kind == Kind.SPEEDOMETER:
		_centered(str(maxi(_speed, 0)), 113, 58, LIGHT)
		_centered("КМ/Ч", 143, 19, MUTED)
		return
	draw_rect(Rect2(7, 7, 386, 266), LINE, false, 2.0)
	if _departing:
		_centered("ГОНИТЕ!", 168, 70, DEPARTURE)
		return
	if _stop_warning:
		_centered("ОСТАНОВКА", 102, 54, ACTIVE)
		_centered(_names[_stop], 156, 34, LIGHT)
		if _warning_lit:
			draw_string(FONT, Vector2(102, 231), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 58, ACTIVE)
		draw_line(Vector2(162, 211), Vector2(259, 211), ACTIVE, 9.0)
		draw_polyline(PackedVector2Array([Vector2(234, 188), Vector2(259, 211), Vector2(234, 234)]), ACTIVE, 9.0)
		return
	_centered("МАРШРУТ", 36, 28, LIGHT)
	draw_line(Vector2(18, 235), Vector2(382, 235), LINE, 2)
	_centered(_status, 263, 28, LIGHT)


func _draw_manifest() -> void:
	var half := size.x * 0.5
	draw_rect(Rect2(Vector2(5, 5), size - Vector2(10, 10)), LINE, false, 2.0)
	draw_line(Vector2(half, 16), Vector2(half, size.y - 16), LINE, 2.0)
	_centered("ОЧКИ", 39, 32, MUTED, 0.0, half)
	_centered("В САЛОНЕ", 39, 32, MUTED, half, half)
	_centered(str(_score), 106, 62, LIGHT, 0.0, half)
	_centered("%d/%d" % [_passengers, _capacity], 106, 58, LIGHT, half, half)
	if _score_change != 0:
		var color := SCORE_GAIN if _score_change > 0 else SCORE_LOSS
		_centered("%+d" % _score_change, 142, 30, color, 0.0, half)


func _draw_map_feed() -> void:
	if not _road_sample.is_valid():
		return
	var start_y := MAP_CURSOR_Y + _marker
	var finish_y := start_y - (_names.size() + 1) * MAP_ROW_SPACING
	if finish_y < MAP_CURSOR_Y:
		_map_feed.draw_polyline(_map_curve(maxf(0.0, finish_y), MAP_CURSOR_Y), ROUTE_LINE, 5.0, true)
	if start_y > MAP_CURSOR_Y:
		_map_feed.draw_polyline(_map_curve(MAP_CURSOR_Y, minf(MAP_FEED_HEIGHT, start_y)), LINE, 5.0, true)
	_draw_stop(0, "Старт", MUTED)
	for index in _names.size():
		var color := ACTIVE if index == _stop else (MUTED if index < _stop else LIGHT)
		_draw_stop(index + 1, _names[index], color)
	_draw_stop(_names.size() + 1, "Конечная", ACTIVE if _finish else LIGHT)
	var cursor := _map_point(MAP_CURSOR_Y)
	_map_feed.draw_colored_polygon(PackedVector2Array([
		cursor + Vector2(0, -11), cursor + Vector2(8, 8), cursor + Vector2(-8, 8),
	]), ACTIVE)


func _map_curve(from: float, to: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for step in range(MAP_CURVE_STEPS + 1):
		points.append(_map_point(lerpf(from, to, float(step) / MAP_CURVE_STEPS)))
	return points


func _map_point(y: float) -> Vector2:
	var ahead := (MAP_CURSOR_Y - y) / MAP_CURSOR_Y
	var steering := ahead * (0.50 + 0.50 * absf(ahead))
	return Vector2(size.x * 0.5 + _map_bend * steering, y)


func _draw_stop(index: int, text_value: String, color: Color) -> void:
	var y := MAP_CURSOR_Y + _marker - index * MAP_ROW_SPACING
	if y < 0.0 or y > MAP_FEED_HEIGHT:
		return
	var point := _map_point(y)
	var label_x := size.x * 0.5 + MAP_BEND_LIMIT + 16.0
	_map_feed.draw_circle(point, 5, color)
	_map_feed.draw_line(point + Vector2(7, 0), Vector2(label_x - 6, y), LINE, 1.5)
	_draw_fitted(_map_feed, Vector2(label_x, y + 8), text_value, 28, color)


func _draw_fitted(canvas: Control, at: Vector2, text_value: String, font_size: int, color: Color) -> void:
	var available := size.x - 18.0 - at.x
	var width := FONT.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var fitted_size := maxi(1, floori(font_size * available / width)) if width > available else font_size
	canvas.draw_string(FONT, at, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted_size, color)


func _centered(text_value: String, baseline: float, font_size: int, color: Color, left: float = 0.0, span: float = 0.0) -> void:
	var width := (span if span > 0.0 else size.x) - 36.0
	var text_width := FONT.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var fitted_size := maxi(1, floori(font_size * width / text_width)) if text_width > width else font_size
	draw_string(FONT, Vector2(left + 18.0, baseline), text_value, HORIZONTAL_ALIGNMENT_CENTER, width, fitted_size, color)


func _refresh() -> void:
	if not _powered:
		return
	queue_redraw()
	if _map_feed != null:
		_map_feed.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _project_texture(face: MeshInstance3D) -> void:
	var arrays := face.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var basis := face.global_transform.basis
	var normal := (basis.inverse().transposed() * normals[0]).normalized()
	var right := Vector3.UP.cross(normal).normalized()
	var up := normal.cross(right).normalized()
	if _kind != Kind.SPEEDOMETER:
		# Use the FBX panel edges, including the tilt of its bezel.
		var top_left := _corner(vertices, basis, up - right)
		var top_right := _corner(vertices, basis, up + right)
		var bottom_left := _corner(vertices, basis, -up - right)
		right = (top_right - top_left).normalized()
		up = (top_left - bottom_left).normalized()
	var local_right := basis.transposed() * right
	var local_up := basis.transposed() * up
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for vertex in vertices:
		var uv := Vector2(vertex.dot(local_right), vertex.dot(local_up))
		low = low.min(uv)
		high = high.max(uv)
	_material = ShaderMaterial.new()
	_material.shader = SURFACE
	_material.set_shader_parameter("screen_display", _viewport.get_texture())
	_material.set_shader_parameter("right_axis", local_right)
	_material.set_shader_parameter("up_axis", local_up)
	_material.set_shader_parameter("bounds_min", low)
	_material.set_shader_parameter("bounds_size", high - low)
	face.set_surface_override_material(0, _material)


func _corner(vertices: PackedVector3Array, basis: Basis, direction: Vector3) -> Vector3:
	var best := basis * vertices[0]
	for vertex in vertices:
		var candidate := basis * vertex
		if candidate.dot(direction) > best.dot(direction):
			best = candidate
	return best
