extends Node3D

const PEAK_COUNT: int = 36
const HORIZON_RADIUS: float = 238.0


func _ready() -> void:
	name = "HorizonMountains"
	_build_mountains()


func _build_mountains() -> void:
	var mountain_mesh := CylinderMesh.new()
	mountain_mesh.top_radius = 0.015
	mountain_mesh.bottom_radius = 1.0
	mountain_mesh.height = 1.0
	mountain_mesh.radial_segments = 5
	mountain_mesh.rings = 1

	var rng := RandomNumberGenerator.new()
	rng.seed = 40821
	var transforms_by_biome: Array[Array] = [[], [], [], []]
	for i in PEAK_COUNT:
		var angle: float = TAU * float(i) / float(PEAK_COUNT) + rng.randf_range(-0.035, 0.035)
		var radius: float = HORIZON_RADIUS + rng.randf_range(-10.0, 10.0)
		var width: float = rng.randf_range(20.0, 31.0)
		var height: float = rng.randf_range(27.0, 53.0)
		var depth: float = width * rng.randf_range(0.75, 1.15)
		var biome_index: int = _biome_index(angle)
		transforms_by_biome[biome_index].append(_peak_transform(angle, radius, width, height, depth, 0.0))

		if i % 2 == 0:
			var smaller_height: float = height * rng.randf_range(0.48, 0.68)
			var smaller_width: float = width * rng.randf_range(0.62, 0.82)
			transforms_by_biome[biome_index].append(_peak_transform(
				angle + rng.randf_range(-0.10, 0.10),
				radius + rng.randf_range(10.0, 20.0),
				smaller_width,
				smaller_height,
				depth * 0.72,
				rng.randf_range(-10.0, 10.0)
			))

	var biome_colors: Array[Color] = [
		Color("#463d40"),
		Color("#607d8e"),
		Color("#806443"),
		Color("#3f6141")
	]
	for biome_index in 4:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mountain_mesh
		multimesh.instance_count = transforms_by_biome[biome_index].size()
		for i in multimesh.instance_count:
			multimesh.set_instance_transform(i, transforms_by_biome[biome_index][i])

		var material := StandardMaterial3D.new()
		material.albedo_color = biome_colors[biome_index]
		material.roughness = 1.0
		material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		var mountain_instances := MultiMeshInstance3D.new()
		mountain_instances.multimesh = multimesh
		mountain_instances.material_override = material
		mountain_instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mountain_instances.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mountain_instances.extra_cull_margin = 64.0
		add_child(mountain_instances)


func _peak_transform(
		angle: float,
		radius: float,
		width: float,
		height: float,
		depth: float,
		tangent_offset: float
) -> Transform3D:
	var direction := Vector3(cos(angle), 0.0, sin(angle))
	var tangent := Vector3(-direction.z, 0.0, direction.x)
	var center := direction * radius + tangent * tangent_offset
	var basis := Basis(Vector3.UP, angle).scaled(Vector3(width, height, depth))
	var position := center + Vector3.UP * (height * 0.5 - 5.0)
	return Transform3D(basis, position)


func _biome_index(angle: float) -> int:
	var direction := Vector2(cos(angle), sin(angle))
	if direction.x < 0.0 and direction.y < 0.0:
		return 0
	if direction.x >= 0.0 and direction.y < 0.0:
		return 1
	if direction.x >= 0.0 and direction.y >= 0.0:
		return 2
	return 3
