extends Node

const CAB_LAYER := 1 << 19
const MIRROR_NAMES := ["LeftMirror", "CenterMirror", "RightMirror"]
const FEED_HEIGHT := 256

var _body: Node3D
var _viewports: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _mounts: Array[Transform3D] = []
var _pane_vertices: Array[PackedVector3Array] = []
var _next_feed := -1


func bind(body: Node3D, model: Node3D) -> void:
	_body = body
	for part: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		part.layers = CAB_LAYER

	var glass := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var to_cab := body.global_transform.affine_inverse() * glass.global_transform
	var source := glass.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var cab_points := PackedVector3Array()
	for vertex in vertices:
		cab_points.append(to_cab * vertex)

	# The FBX stores all three panes in one surface. Separate them by their place on the cab.
	var panes: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for offset in range(0, indices.size(), 3):
		var x := cab_points[indices[offset]].x
		var pane := 1
		if absf(x) > 0.6:
			pane = 0 if x < 0.0 else 2
		for corner in 3:
			panes[pane].append(indices[offset + corner])

	var reflective_mesh := ArrayMesh.new()
	var materials: Array[StandardMaterial3D] = []
	for index in MIRROR_NAMES.size():
		var axes := _pane_axes(cab_points, panes[index])
		var bounds := AABB(cab_points[panes[index][0]], Vector3.ZERO)
		var points := PackedVector3Array()
		var low := Vector2.INF
		var high := -Vector2.INF
		for corner in panes[index]:
			var point := cab_points[corner]
			bounds = bounds.expand(point)
			var projected := Vector2(point.dot(axes.x), point.dot(axes.y))
			low = low.min(projected)
			high = high.max(projected)
			if not points.has(point):
				points.append(point)
		_pane_vertices.append(points)
		var pane := SurfaceTool.new()
		pane.begin(Mesh.PRIMITIVE_TRIANGLES)
		for corner in panes[index]:
			var point := cab_points[corner]
			pane.set_uv(Vector2(
				inverse_lerp(high.x, low.x, point.dot(axes.x)),
				inverse_lerp(high.y, low.y, point.dot(axes.y))
			))
			pane.add_vertex(vertices[corner])
		pane.index()
		pane.commit(reflective_mesh)
		reflective_mesh.surface_set_name(index, MIRROR_NAMES[index])
		var aspect := (high.x - low.x) / (high.y - low.y)
		materials.append(_make_feed(index, bounds.get_center(), aspect))

	glass.mesh = reflective_mesh
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for index in materials.size():
		glass.set_surface_override_material(index, materials[index])


func _pane_axes(points: PackedVector3Array, corners: PackedInt32Array) -> Basis:
	var normal := Vector3.ZERO
	for index in range(0, corners.size(), 3):
		var start := points[corners[index]]
		normal += (points[corners[index + 1]] - start).cross(points[corners[index + 2]] - start)
	normal = normal.normalized()
	if normal.z < 0.0:
		normal = -normal
	var right := Vector3.UP.cross(normal).normalized()
	return Basis(right, normal.cross(right), normal)


func _make_feed(index: int, center: Vector3, aspect: float) -> StandardMaterial3D:
	var side := index - 1
	var viewport := SubViewport.new()
	viewport.name = MIRROR_NAMES[index] + "View"
	viewport.size = Vector2i(roundi(FEED_HEIGHT * aspect), FEED_HEIGHT)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)

	var camera := Camera3D.new()
	camera.cull_mask &= ~CAB_LAYER
	camera.keep_aspect = Camera3D.KEEP_WIDTH if side == 0 else Camera3D.KEEP_HEIGHT
	camera.fov = 77.0 if side == 0 else 94.0
	camera.near = 0.09
	camera.far = 79.0
	viewport.add_child(camera)
	camera.make_current()
	var at := Vector3(0, center.y, 2.55) if side == 0 else center + Vector3(side * 0.22, 0.1, 0)
	var looking := Vector3(side * 0.20, -0.15, 1.0)
	_mounts.append(Transform3D(Basis.looking_at(looking), at))
	_cameras.append(camera)
	_viewports.append(viewport)

	var material := StandardMaterial3D.new()
	material.resource_name = MIRROR_NAMES[index]
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_texture = viewport.get_texture()
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.texture_repeat = false
	return material


func screen_regions(camera: Camera3D) -> PackedVector4Array:
	var regions := PackedVector4Array()
	var size := camera.get_viewport().get_visible_rect().size
	for pane in _pane_vertices:
		var low := Vector2.INF
		var high := -Vector2.INF
		for vertex in pane:
			var point := _body.to_global(vertex)
			if not camera.is_position_behind(point):
				var pixel := camera.unproject_position(point)
				low = low.min(pixel)
				high = high.max(pixel)
		if not low.is_finite() or not Rect2(low, high - low).intersects(Rect2(Vector2.ZERO, size)):
			regions.append(Vector4(1, 1, 0, 0))
			continue
		low = (low - Vector2.ONE) / size
		high = (high + Vector2.ONE) / size
		regions.append(Vector4(low.x, low.y, high.x, high.y))
	return regions


func _process(_delta: float) -> void:
	if _cameras.is_empty():
		return
	for index in _cameras.size():
		if _next_feed < 0 or index == _next_feed:
			_cameras[index].global_transform = _body.global_transform * _mounts[index]
			_viewports[index].render_target_update_mode = SubViewport.UPDATE_ONCE
	_next_feed = (_next_feed + 1) % _cameras.size()
