extends Node3D

const AudioEvents = preload("res://game/audio_events.gd")
const ModelParts = preload("res://game/model_parts.gd")
const ROCKET_MODEL = preload("res://audio/new/rocet.fbx")
const ROCKET_SOUND = preload("res://audio/new/rocet1121.ogg")
const FLAME_SHADER = preload("res://game/rocket_flame.gdshader")
const SMOKE_TEXTURE = preload("res://textures/rocket_smoke.png")
const ENGINE_MESHES := [^"Cylinder_017", ^"Cylinder_018", ^"Cylinder_019"]
const ENGINE_NAMES := [&"LeftEngine", &"RightEngine", &"RoofEngine"]
const STOWED_NOZZLES := [
	Vector3(-0.56, 1.31, 2.10), Vector3(0.56, 1.31, 2.10), Vector3(0.0, 1.77, 2.10),
]
const EXTENDED_NOZZLES := [
	Vector3(-1.07, 1.38, 3.08), Vector3(1.07, 1.38, 3.08), Vector3(0.0, 2.35, 3.02),
]
const ENGINE_SCALE := 0.46
const FLAME_LENGTH := 2.6
const FLAME_START := 0.76
const DEPLOY_SECONDS := 0.62
const IGNITION_SECONDS := 0.17
const SMOKE_LIFETIME := 1.68
const ROCKET_VOLUME_DB := -10.0

class EnginePod:
	var mount: Node3D
	var housing: MeshInstance3D
	var flame: MeshInstance3D
	var flame_material: ShaderMaterial
	var smoke: CPUParticles3D

var _pods: Array[EnginePod] = []
var _extension := 0.0
var _power := 0.0
var _exhaust_stopped := false
var _sound := AudioStreamPlayer3D.new()


func _ready() -> void:
	var source := ROCKET_MODEL.instantiate() as Node3D
	add_child(source)
	var flame_mesh := CylinderMesh.new()
	flame_mesh.top_radius = 0.012
	flame_mesh.bottom_radius = 0.23
	flame_mesh.height = 1.0
	flame_mesh.radial_segments = 12
	flame_mesh.rings = 4
	flame_mesh.cap_top = false
	flame_mesh.cap_bottom = false
	var smoke_mesh := _smoke_mesh()
	var smoke_opacity := Gradient.new()
	smoke_opacity.offsets = PackedFloat32Array([0.0, 0.07, 0.45, 0.80, 1.0])
	smoke_opacity.colors = PackedColorArray([
		Color(1, 1, 1, 0.28), Color(1, 1, 1, 0.78), Color(1, 1, 1, 0.65),
		Color(1, 1, 1, 0.21), Color(1, 1, 1, 0.0),
	])
	var smoke_growth := Curve.new()
	smoke_growth.max_value = 3.0
	smoke_growth.add_point(Vector2(0.0, 0.68))
	smoke_growth.add_point(Vector2(0.23, 1.55))
	smoke_growth.add_point(Vector2(1.0, 2.70))
	for index in ENGINE_MESHES.size():
		var pod := EnginePod.new()
		pod.mount = Node3D.new()
		pod.mount.name = ENGINE_NAMES[index]
		pod.mount.position = STOWED_NOZZLES[index]
		add_child(pod.mount)
		pod.housing = source.get_node(ENGINE_MESHES[index]) as MeshInstance3D
		var bounds := pod.housing.transform * pod.housing.get_aabb()
		var nozzle := Vector3(bounds.position.x, bounds.get_center().y, bounds.get_center().z)
		var frame := Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * ENGINE_SCALE)
		pod.housing.reparent(pod.mount, false)
		pod.housing.transform = Transform3D(frame, -(frame * nozzle)) * pod.housing.transform
		pod.housing.name = "Housing"
		var paint := ModelParts.paint(pod.housing, 0, Color("656269"))
		paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		pod.housing.hide()

		pod.flame = MeshInstance3D.new()
		pod.flame.name = "Flame"
		pod.flame.mesh = flame_mesh
		pod.flame.rotation.x = PI * 0.5
		pod.flame.scale.y = FLAME_LENGTH
		pod.flame.position.z = FLAME_LENGTH * 0.5 - 0.04
		pod.flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pod.flame_material = ShaderMaterial.new()
		pod.flame_material.shader = FLAME_SHADER
		pod.flame_material.set_shader_parameter("phase", index * 2.1)
		pod.flame.material_override = pod.flame_material
		pod.flame.hide()
		pod.mount.add_child(pod.flame)
		pod.smoke = _make_smoke(smoke_mesh, smoke_opacity, smoke_growth)
		pod.mount.add_child(pod.smoke)
		_pods.append(pod)
	source.queue_free()

	_sound.name = "RocketSound"
	_sound.position = Vector3(0.0, 1.52, 2.8)
	_sound.stream = ROCKET_SOUND
	_sound.volume_db = -80.0
	_sound.unit_size = 22.0
	_sound.max_distance = 74.0
	AudioEvents.add_effect_player(self, _sound)
	set_process(false)


func deploy() -> void:
	set_process(true)


func stop_exhaust() -> void:
	if _exhaust_stopped:
		return
	_exhaust_stopped = true
	for pod in _pods:
		pod.flame.hide()
		pod.smoke.emitting = false


func _process(delta: float) -> void:
	_extension = minf(1.0, _extension + delta / DEPLOY_SECONDS)
	var travel := smoothstep(0.0, 1.0, _extension)
	var firing := travel >= FLAME_START
	if firing:
		_power = minf(1.0, _power + delta / IGNITION_SECONDS)
	for index in _pods.size():
		var pod := _pods[index]
		pod.mount.position = STOWED_NOZZLES[index].lerp(EXTENDED_NOZZLES[index], travel)
		pod.housing.visible = _extension > 0.0
		pod.flame.visible = _power > 0.0 and not _exhaust_stopped
		pod.flame_material.set_shader_parameter("power", _power)
		pod.smoke.emitting = firing and not _exhaust_stopped
		pod.smoke.visible = firing

	_sound.volume_db = ROCKET_VOLUME_DB + linear_to_db(maxf(0.0001, _power))
	if firing and not _sound.playing:
		AudioEvents.play_effect(_sound)
	if _extension == 1.0 and _power == 1.0:
		set_process(false)


static func _smoke_mesh() -> QuadMesh:
	var material := StandardMaterial3D.new()
	material.albedo_texture = SMOKE_TEXTURE
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.66, 1.66)
	mesh.material = material
	return mesh


static func _make_smoke(mesh: QuadMesh, opacity: Gradient, growth: Curve) -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.position.z = 0.95
	smoke.mesh = mesh
	smoke.emitting = false
	smoke.hide()
	smoke.amount = 64
	smoke.lifetime = SMOKE_LIFETIME
	smoke.lifetime_randomness = 0.13
	smoke.randomness = 0.35
	smoke.local_coords = false
	smoke.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	smoke.visibility_aabb = AABB(Vector3(-65.0, -6.0, -24.0), Vector3(130.0, 20.0, 110.0))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.19
	smoke.direction = Vector3.BACK
	smoke.spread = 20.0
	smoke.gravity = Vector3(0.0, 0.68, 0.0)
	smoke.initial_velocity_min = 1.6
	smoke.initial_velocity_max = 4.7
	smoke.damping_min = 0.35
	smoke.damping_max = 0.8
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.angular_velocity_min = -38.0
	smoke.angular_velocity_max = 38.0
	smoke.scale_amount_min = 0.86
	smoke.scale_amount_max = 1.16
	smoke.scale_amount_curve = growth
	smoke.color_ramp = opacity
	return smoke
