extends RefCounted

const Blocks = preload("res://game/blocks.gd")
const FORWARD_ROTATION := -PI * 0.5
static var _reduced_palettes: Dictionary[Texture2D, Texture2D] = {}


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
		if material.albedo_texture != null:
			material.albedo_texture = posterized_albedo(material.albedo_texture)
	mesh.set_surface_override_material(index, material)
	return material


static func posterized_albedo(source: Texture2D) -> Texture2D:
	if _reduced_palettes.has(source):
		return _reduced_palettes[source]
	var pixels := source.get_image()
	if pixels == null or pixels.is_empty() or pixels.is_compressed() and pixels.decompress() != OK:
		return source
	var with_mipmaps := pixels.has_mipmaps()
	pixels.clear_mipmaps()
	pixels.convert(Image.FORMAT_RGBA4444)
	pixels.convert(Image.FORMAT_RGBA8)
	if with_mipmaps:
		pixels.generate_mipmaps()
	var texture := ImageTexture.create_from_image(pixels)
	texture.resource_name = source.resource_path.get_file().get_basename() + " (16 shades)"
	_reduced_palettes[source] = texture
	return texture
