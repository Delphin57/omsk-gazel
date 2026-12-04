extends RefCounted


static func material(color: Color) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = 0.86
	return surface


static func box(
	parent: Node3D,
	part_name: String,
	size: Vector3,
	center: Vector3,
	surface: Material,
) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = shape
	part.material_override = surface
	part.position = center
	parent.add_child(part)
	return part
