extends RefCounted

const Blocks = preload("res://game/blocks.gd")
const FORWARD_ROTATION := -PI * 0.5


static func vehicle_model(parent: Node3D, source: PackedScene, model_scale: float) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	var model := source.instantiate() as Node3D
	pivot.add_child(model)
	model.rotation.y = FORWARD_ROTATION
	model.scale = Vector3.ONE * model_scale
	var bounds := model_bounds(pivot)
	model.position = Vector3(-bounds.get_center().x, -bounds.position.y, -bounds.get_center().z)
	return pivot


static func model_bounds(model: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var local_bounds := (model.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		result = local_bounds if first else result.merge(local_bounds)
		first = false
	return result


static func paint(mesh: MeshInstance3D, index: int, color: Color) -> StandardMaterial3D:
	var imported := mesh.get_active_material(index) as StandardMaterial3D
	var material := Blocks.material(color)
	if imported != null and (imported.albedo_texture != null or imported.albedo_color != Color.WHITE):
		material = imported.duplicate() as StandardMaterial3D
	mesh.set_surface_override_material(index, material)
	return material
