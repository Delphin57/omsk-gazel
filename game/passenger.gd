extends Node3D

const ModelParts = preload("res://game/model_parts.gd")
const MODELS: Array[PackedScene] = [
	preload("res://people/pers1.fbx"),
	preload("res://people/pers2.fbx"),
	preload("res://people/pers3.fbx"),
	preload("res://people/pers4.fbx"),
	preload("res://people/pers5.fbx"),
]

var variant := -1
var height := 1.65
var max_width := 0.60
var render_layers := 1
var _mesh_root: Node3D


func set_variant(index: int) -> void:
	if index == variant:
		return
	if _mesh_root != null:
		_mesh_root.hide()
		_mesh_root.queue_free()
	variant = index
	_mesh_root = MODELS[variant].instantiate() as Node3D
	add_child(_mesh_root)
	_mesh_root.rotation.y = PI
	var bounds := _mesh_root.transform * ModelParts.model_bounds(_mesh_root)
	var factor := height / bounds.size.y
	var proportions := Vector3(minf(factor, max_width / bounds.size.x), factor, factor)
	_mesh_root.scale = proportions
	var center := bounds.get_center()
	_mesh_root.position = -Vector3(center.x, bounds.position.y, center.z) * proportions
	for node in _mesh_root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		part.layers = render_layers
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in part.mesh.get_surface_count():
			var material := ModelParts.paint(part, surface, Color("a39c91"))
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST


func pose(at: Vector3, direction: Vector3, stride: float = 0.0, motion: float = 0.0) -> void:
	position = at
	if Vector2(direction.x, direction.z).length_squared() > 0.000001:
		rotation.y = atan2(-direction.x, -direction.z)
	var sway := sin(stride * TAU)
	rotation.z = deg_to_rad(13.0) * sway * motion
	position.y += absf(sway) * 0.045 * motion
