extends RefCounted

var _axles: Array[Node3D] = []
var _radii := PackedFloat32Array()


func bind(vehicle: Node3D) -> void:
	# The FBX files contain one separate mesh per axle, with a pivot on the hub.
	for node in vehicle.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var in_vehicle := vehicle.global_transform.affine_inverse() * mesh.global_transform
		var bounds := in_vehicle * mesh.get_aabb()
		if bounds.size.x < 1.2 or bounds.size.y > 0.94 or bounds.size.z > 0.96 or bounds.get_center().y > 0.52:
			continue
		var axle := Node3D.new()
		axle.name = "WheelAxle"
		vehicle.add_child(axle)
		axle.position = vehicle.to_local(mesh.global_position)
		mesh.reparent(axle, true)
		_axles.append(axle)
		_radii.append(bounds.size.y * 0.5)


func roll(distance: float) -> void:
	for index in _axles.size():
		var axle := _axles[index]
		axle.rotation.x = wrapf(axle.rotation.x - distance / _radii[index], -PI, PI)
