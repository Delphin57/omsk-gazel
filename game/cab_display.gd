extends Control

const FONT = preload("res://fonts/vcrosdmonorus_vhsicons.ttf")
const SURFACE = preload("res://game/instrument_surface.gdshader")
const INK := Color("0b2120")
const LIGHT := Color("e8ffe9")
const MUTED := Color("94c4ab")
const LINE := Color("487b68")
const ACTIVE := Color("ffd381")
const MAP_FEED_TOP := 47.0
const MAP_FEED_BOTTOM := 230.0
const MAP_CURSOR_Y := 79.0
const MAP_ROW_SPACING := 68.0
const MAP_LINE_X := 33.0

var is_speedometer := false
var surface: MeshInstance3D
var _viewport: SubViewport
var _material: ShaderMaterial
var _powered := false
var _map_feed: Control
var _names := PackedStringArray()
var _distances := PackedFloat32Array()
var _finish_distance := 0.0
var _speed := -1
var _marker := 0.0
var _finish := false
var _stop := 0
var _status := ""
var _departing := false
var _stop_warning := false
var _warning_lit := false


func bind(model: Node3D, as_speedometer: bool) -> void:
	is_speedometer = as_speedometer
	_viewport = SubViewport.new()
	_viewport.name = "InstrumentContent"
	_viewport.disable_3d = true
	_viewport.size = Vector2i(192, 192) if is_speedometer else Vector2i(400, 280)
	model.add_child(_viewport)
	_viewport.add_child(self)
	size = Vector2(_viewport.size)
	surface = model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_project_texture(surface)
	if not is_speedometer:
		_build_map_feed()
	_refresh()


func configure_route(stop_names: PackedStringArray, stop_distances: PackedFloat32Array, finish_distance: float) -> void:
	_names = stop_names
	_distances = stop_distances
	_finish_distance = finish_distance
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


func update_position(progress: float, stop_index: int, status: String, departing: bool, stop_warning: bool, warning_lit: bool) -> void:
	var marker := 0.0
	if not _distances.is_empty():
		var index := 0
		while index < _distances.size() and progress >= _distances[index]:
			index += 1
		var start := _distances[index - 1] if index > 0 else 0.0
		var end := _distances[index] if index < _distances.size() else _finish_distance
		var fraction := clampf(inverse_lerp(start, end, progress), 0.0, 1.0)
		marker = snappedf((index + fraction) * MAP_ROW_SPACING, 0.25)
	var finish := stop_index >= _distances.size()
	if _marker == marker and _stop == stop_index and _status == status and _finish == finish and _departing == departing and _stop_warning == stop_warning and _warning_lit == warning_lit:
		return
	_marker = marker
	_stop = stop_index
	_status = status
	_finish = finish
	_departing = departing
	_stop_warning = stop_warning
	_warning_lit = warning_lit
	_map_feed.visible = not (departing or stop_warning)
	_refresh()


func _build_map_feed() -> void:
	var window := Control.new()
	window.position = Vector2(0, MAP_FEED_TOP)
	window.size = Vector2(size.x, MAP_FEED_BOTTOM - MAP_FEED_TOP)
	window.clip_contents = true
	add_child(window)
	_map_feed = Control.new()
	window.add_child(_map_feed)
	_map_feed.draw.connect(_draw_map_feed)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	if is_speedometer:
		_centered(str(maxi(_speed, 0)), 113, 58, LIGHT)
		_centered("КМ/Ч", 143, 19, MUTED)
		return
	draw_rect(Rect2(7, 7, 386, 266), LINE, false, 2.0)
	if _departing:
		_centered("ГОНИТЕ!", 168, 70, ACTIVE)
		return
	if _stop_warning:
		_centered("ОСТАНОВКА", 102, 54, ACTIVE)
		_centered(_names[_stop], 156, 34, LIGHT)
		if _warning_lit:
			draw_string(FONT, Vector2(102, 231), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 58, ACTIVE)
		draw_line(Vector2(162, 211), Vector2(259, 211), ACTIVE, 9.0)
		draw_polyline(PackedVector2Array([Vector2(234, 188), Vector2(259, 211), Vector2(234, 234)]), ACTIVE, 9.0)
		return
	draw_string(FONT, Vector2(18, 36), "МАРШРУТ", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, LIGHT)
	var cursor_y := MAP_FEED_TOP + MAP_CURSOR_Y
	draw_colored_polygon(PackedVector2Array([Vector2(12, cursor_y - 8), Vector2(26, cursor_y), Vector2(12, cursor_y + 8)]), ACTIVE)
	draw_line(Vector2(18, 235), Vector2(382, 235), LINE, 2)
	_draw_fitted(self, Vector2(18, 263), _status, 28, LIGHT)


func _draw_map_feed() -> void:
	_map_feed.draw_set_transform(Vector2(0, MAP_CURSOR_Y - _marker))
	var end := (_names.size() + 1) * MAP_ROW_SPACING
	var start := Vector2(MAP_LINE_X, 0)
	_map_feed.draw_line(start, Vector2(MAP_LINE_X, end), LINE, 5)
	_map_feed.draw_line(start, Vector2(MAP_LINE_X, _marker), MUTED, 5)
	_draw_stop(0, "Старт", MUTED)
	for index in _names.size():
		var color := ACTIVE if index == _stop else (MUTED if index < _stop else LIGHT)
		_draw_stop(index + 1, _names[index], color)
	_draw_stop(_names.size() + 1, "Конечная", ACTIVE if _finish else LIGHT)


func _draw_stop(index: int, text_value: String, color: Color) -> void:
	var y := index * MAP_ROW_SPACING
	_map_feed.draw_circle(Vector2(MAP_LINE_X, y), 6, color)
	_draw_fitted(_map_feed, Vector2(53, y + 9), text_value, 32, color)


func _draw_fitted(canvas: Control, at: Vector2, text_value: String, font_size: int, color: Color) -> void:
	var available := size.x - 18.0 - at.x
	var width := FONT.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var fitted_size := maxi(1, floori(font_size * available / width)) if width > available else font_size
	canvas.draw_string(FONT, at, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted_size, color)


func _centered(text_value: String, baseline: float, font_size: int, color: Color) -> void:
	var width := size.x - 36.0
	var text_width := FONT.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var fitted_size := maxi(1, floori(font_size * width / text_width)) if text_width > width else font_size
	draw_string(FONT, Vector2(18, baseline), text_value, HORIZONTAL_ALIGNMENT_CENTER, width, fitted_size, color)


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
	if not is_speedometer:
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
