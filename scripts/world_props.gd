class_name WorldProps
extends Node3D

## Chunked MultiMesh vegetation with modular trees/rocks and destructible shrubs.

const CHUNK_SIZE: float = 64.0
const GRID_HALF_CHUNKS: int = 3 # Covers [-192, +192] meters in fewer draw calls
const GRASS_PER_CHUNK: int = 1300
const MODULAR_TREES_PER_CHUNK: int = 1
const SHRUBS_PER_CHUNK: int = 18
const MODULAR_ROCKS_PER_CHUNK: int = 1
const CELL_SIZE: float = 12.0

class DestructibleProp:
	var kind: String # "bush" or "lamp"
	var network_id: int = -1
	var pos: Vector3
	var radius: float
	var hp: float
	var max_hp: float
	var alive: bool = true
	var hit_cooldown: float = 0.0
	var regen_timer: float = 0.0
	var grow_t: float = 1.0
	var base_xf: Transform3D
	var base_color: Color
	var col_shape: CollisionShape3D
	var mm_single: MultiMesh = null
	var mm_idx: int = -1
	var node_ref: Node3D = null

var _grass_mesh: ArrayMesh
var _rock_meshes: Array[Mesh] = []
var _rock_mat: StandardMaterial3D
var _bush_mesh: ArrayMesh
var _grass_materials: Array[ShaderMaterial] = []

var _props: Array[DestructibleProp] = []
var _modular_parts: Array[ModularEnvironmentPart3D] = []
var _structure_positions: Array[Vector2] = []
var _spatial_hash: Dictionary = {} # Vector2i -> Array[DestructibleProp]
var _regrowing: Array[DestructibleProp] = []

var _bark_material: StandardMaterial3D
var _leaf_material: StandardMaterial3D
var effects: EffectsManager = null
var audio: AudioEngine = null
var weather: WeatherSystem = null


func populate(terrain: Terrain3D) -> void:
	if terrain == null:
		return

	_build_meshes()
	var rng := RandomNumberGenerator.new()
	rng.seed = 133742

	for cz in range(-GRID_HALF_CHUNKS, GRID_HALF_CHUNKS):
		for cx in range(-GRID_HALF_CHUNKS, GRID_HALF_CHUNKS):
			var min_x: float = float(cx) * CHUNK_SIZE
			var min_z: float = float(cz) * CHUNK_SIZE
			_build_chunk(terrain, rng, min_x, min_z)


func register_lamp(lamp_node: Node3D, world_pos: Vector3, col_shape: CollisionShape3D) -> void:
	var p := DestructibleProp.new()
	p.kind = "lamp"
	p.pos = world_pos
	p.radius = 0.9
	p.max_hp = ChoconesConfig.LAMP_HP
	p.hp = p.max_hp
	p.base_xf = lamp_node.transform
	p.col_shape = col_shape
	p.node_ref = lamp_node
	_register_prop(p)


func _register_prop(p: DestructibleProp) -> void:
	p.network_id = _props.size()
	_props.append(p)
	var cell := Vector2i(int(floor(p.pos.x / CELL_SIZE)), int(floor(p.pos.z / CELL_SIZE)))
	if not _spatial_hash.has(cell):
		_spatial_hash[cell] = []
	_spatial_hash[cell].append(p)


func _create_grass_card_texture() -> ImageTexture:
	var w: int = 128
	var h: int = 128
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Draw 11 curved multi-tone grass blades per card for lush textured turf
	var rng := RandomNumberGenerator.new()
	rng.seed = 5519
	for b in 11:
		var base_x: float = lerpf(16.0, 112.0, float(b) / 10.0) + rng.randf_range(-4.0, 4.0)
		var blade_h: float = rng.randf_range(76.0, 122.0)
		var curve: float = rng.randf_range(-20.0, 20.0)
		var half_w_base: float = rng.randf_range(4.2, 6.2)
		var tint_g: float = rng.randf_range(0.85, 1.12)

		for py in int(blade_h):
			var t: float = float(py) / blade_h # 0 = bottom root, 1 = tip
			var y: int = h - 1 - py
			var cx: float = base_x + curve * (t * t)
			var hw: float = half_w_base * (1.0 - t * 0.92)
			var r_col: float = lerpf(0.16, 0.44, t) * tint_g
			var g_col: float = lerpf(0.30, 0.68, t) * tint_g
			var b_col: float = lerpf(0.10, 0.22, t) * tint_g

			for px in range(maxi(0, int(floor(cx - hw))), mini(w, int(ceil(cx + hw)) + 1)):
				var edge: float = absf(float(px) - cx) / maxf(hw, 0.25)
				var shade: float = 1.0 - edge * 0.22
				img.set_pixel(px, y, Color(clampf(r_col * shade, 0.0, 1.0), clampf(g_col * shade, 0.0, 1.0), clampf(b_col * shade, 0.0, 1.0), 1.0))

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_meshes() -> void:
	# 1. Original-map style crossed TextureCard grass with rich multi-blade cutout & wind sway
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var card_w: float = 1.3
	var card_h: float = 1.05
	for i in 2:
		var ang: float = float(i) * (PI * 0.5) + 0.35
		var rx: float = cos(ang) * (card_w * 0.5)
		var rz: float = sin(ang) * (card_w * 0.5)
		var nrm := Vector3(-sin(ang), 0.35, cos(ang)).normalized()
		var p0 := Vector3(-rx, 0.0, -rz)
		var p1 := Vector3(rx, 0.0, rz)
		var p2 := Vector3(rx, card_h, rz)
		var p3 := Vector3(-rx, card_h, -rz)

		st.set_normal(nrm); st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_normal(nrm); st.set_uv(Vector2(1, 1)); st.add_vertex(p1)
		st.set_normal(nrm); st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
		st.set_normal(nrm); st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_normal(nrm); st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
		st.set_normal(nrm); st.set_uv(Vector2(0, 0)); st.add_vertex(p3)
	_grass_mesh = st.commit()

	var grass_tex := _create_grass_card_texture()
	var grass_shader := Shader.new()
	grass_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap;
uniform float wind_strength = 1.0;

void vertex() {
	float sway = sin(TIME * (1.7 + wind_strength) + NODE_POSITION_WORLD.x * 0.4 + NODE_POSITION_WORLD.z * 0.4) * 0.14 * wind_strength;
	float tip = clamp(VERTEX.y, 0.0, 1.0);
	VERTEX.x += sway * tip * tip;
	VERTEX.z += sway * 0.35 * tip * tip;
}

void fragment() {
	vec4 tex = texture(grass_tex, UV);
	if (tex.a < 0.45) {
		discard;
	}
	ALBEDO = tex.rgb * COLOR.rgb;
	ROUGHNESS = 0.90;
}
"""
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = grass_shader
	grass_mat.set_shader_parameter("grass_tex", grass_tex)
	_grass_materials.append(grass_mat)
	_grass_mesh.surface_set_material(0, grass_mat)

	# Bark material using ground normal map for rich tree trunks
	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color(0.28, 0.19, 0.12)
	bark_mat.roughness = 0.96
	bark_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_bark_material = bark_mat
	if ResourceLoader.exists("res://assets/textures/terrain/ground037_nrm_rgh.png"):
		bark_mat.normal_enabled = true
		bark_mat.normal_texture = load("res://assets/textures/terrain/ground037_nrm_rgh.png")
	bark_mat.uv1_scale = Vector3(2.0, 4.0, 2.0)

	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.albedo_color = Color.WHITE
	leaf_mat.roughness = 0.86
	leaf_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_leaf_material = leaf_mat
	if ResourceLoader.exists("res://assets/textures/terrain/ground037_nrm_rgh.png"):
		leaf_mat.normal_enabled = true
		leaf_mat.normal_texture = load("res://assets/textures/terrain/ground037_nrm_rgh.png")
	leaf_mat.uv1_scale = Vector3(3.0, 3.0, 3.0)

	# Procedural shrubs/undergrowth (small clustered foliage, no .max import needed)
	var sst := SurfaceTool.new()
	sst.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_octa_cluster(sst, Vector3(0.0, 0.45, 0.0), Vector3(0.72, 0.44, 0.72))
	_add_octa_cluster(sst, Vector3(-0.45, 0.34, 0.18), Vector3(0.48, 0.32, 0.48))
	_add_octa_cluster(sst, Vector3(0.42, 0.36, -0.20), Vector3(0.50, 0.34, 0.50))
	sst.generate_normals()
	_bush_mesh = sst.commit()
	_bush_mesh.surface_set_material(0, leaf_mat)

	# 3. High-detail Rocks from RockA/B/C GLBs with PBR rock023 texture & normal map
	_rock_mat = StandardMaterial3D.new()
	_rock_mat.vertex_color_use_as_albedo = true
	_rock_mat.albedo_color = Color(0.84, 0.82, 0.80)
	_rock_mat.roughness = 0.90
	_rock_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if ResourceLoader.exists("res://assets/textures/terrain/rock023_alb_ht.png"):
		_rock_mat.albedo_texture = load("res://assets/textures/terrain/rock023_alb_ht.png")
	if ResourceLoader.exists("res://assets/textures/terrain/rock023_nrm_rgh.png"):
		_rock_mat.normal_enabled = true
		_rock_mat.normal_texture = load("res://assets/textures/terrain/rock023_nrm_rgh.png")
	_rock_mat.uv1_scale = Vector3(2.2, 2.2, 2.2)

	for rpath in ["res://assets/models/props/RockA.glb", "res://assets/models/props/RockB.glb", "res://assets/models/props/RockC.glb"]:
		if ResourceLoader.exists(rpath):
			var packed := load(rpath) as PackedScene
			if packed != null:
				var inst := packed.instantiate()
				var found := _find_first_mesh(inst)
				if found != null:
					var dup := found.duplicate() as Mesh
					for s in dup.get_surface_count():
						dup.surface_set_material(s, _rock_mat)
					_rock_meshes.append(dup)
				inst.queue_free()


func _find_first_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for c in n.get_children():
		var m := _find_first_mesh(c)
		if m != null:
			return m
	return null


func _add_octa_cluster(st: SurfaceTool, center: Vector3, rad: Vector3) -> void:
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 8
	sph.rings = 4
	var arrays := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for k in range(0, idxs.size(), 3):
		for j in 3:
			var v: Vector3 = verts[idxs[k + j]]
			st.add_vertex(center + Vector3(v.x * rad.x, v.y * rad.y, v.z * rad.z))


func _build_chunk(terrain: Terrain3D, rng: RandomNumberGenerator, min_x: float, min_z: float) -> void:
	# Grass
	var grass_xforms: Array[Transform3D] = []
	var grass_cols: Array[Color] = []
	for _i in GRASS_PER_CHUNK:
		var wx: float = min_x + rng.randf_range(0.0, CHUNK_SIZE)
		var wz: float = min_z + rng.randf_range(0.0, CHUNK_SIZE)
		if maxf(absf(wx), absf(wz)) < 27.5 or TerrainSetup.get_road_factor(wx, wz) > 0.12:
			continue
		var pos := Vector3(wx, 0.0, wz)
		var h: float = terrain.data.get_height(pos)
		if is_nan(h) or h > 16.0:
			continue
		var nrm: Vector3 = terrain.data.get_normal(pos)
		if is_nan(nrm.y) or nrm.y < 0.80:
			continue
		var yaw: float = rng.randf_range(0.0, TAU)
		var sc: float = rng.randf_range(0.85, 1.55)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.8, 1.3), sc))
		grass_xforms.append(Transform3D(basis, Vector3(wx, h - 0.04, wz)))
		grass_cols.append(Color(rng.randf_range(0.8, 1.15), rng.randf_range(0.85, 1.15), rng.randf_range(0.75, 1.05)))

	if not grass_xforms.is_empty():
		_create_mm_chunk(_grass_mesh, grass_xforms, grass_cols, 90.0)

	for _i in MODULAR_TREES_PER_CHUNK:
		var tree_pos: Vector3 = _sample_structure_position(terrain, rng, min_x, min_z)
		if tree_pos.is_finite():
			_spawn_modular_tree(tree_pos, rng)

	# Shrubs: dense low undergrowth around the tree line, also destructible/regrowing
	var bush_xforms: Array[Transform3D] = []
	var bush_cols: Array[Color] = []
	var bush_props: Array[DestructibleProp] = []
	for _i in SHRUBS_PER_CHUNK:
		var wx: float = min_x + rng.randf_range(1.5, CHUNK_SIZE - 1.5)
		var wz: float = min_z + rng.randf_range(1.5, CHUNK_SIZE - 1.5)
		if maxf(absf(wx), absf(wz)) < 29.0 or TerrainSetup.get_road_factor(wx, wz) > 0.10:
			continue
		var pos := Vector3(wx, 0.0, wz)
		var h: float = terrain.data.get_height(pos)
		if is_nan(h) or h > 15.0:
			continue
		var nrm: Vector3 = terrain.data.get_normal(pos)
		if is_nan(nrm.y) or nrm.y < 0.80:
			continue
		var sc: float = rng.randf_range(0.75, 1.45)
		var yaw: float = rng.randf_range(0.0, TAU)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.04, wz))
		var prop := DestructibleProp.new()
		prop.kind = "bush"
		prop.pos = Vector3(wx, h + 0.35 * sc, wz)
		prop.radius = 0.75 * sc
		prop.max_hp = ChoconesConfig.BUSH_HP
		prop.hp = prop.max_hp
		prop.base_xf = xf
		prop.base_color = Color(rng.randf_range(0.24, 0.42), rng.randf_range(0.44, 0.66), rng.randf_range(0.16, 0.28))
		prop.mm_idx = bush_xforms.size()
		bush_xforms.append(xf)
		bush_cols.append(prop.base_color)
		bush_props.append(prop)
		_register_prop(prop)
	if not bush_xforms.is_empty():
		var mm_b := _create_mm_chunk(_bush_mesh, bush_xforms, bush_cols, 95.0)
		for p in bush_props:
			p.mm_single = mm_b

	if not _rock_meshes.is_empty():
		for _i in MODULAR_ROCKS_PER_CHUNK:
			var rock_pos: Vector3 = _sample_structure_position(terrain, rng, min_x, min_z)
			if rock_pos.is_finite():
				_spawn_modular_rock(rock_pos, rng)


func _sample_structure_position(terrain: Terrain3D, rng: RandomNumberGenerator, min_x: float, min_z: float) -> Vector3:
	for _attempt in 10:
		var wx: float = min_x + rng.randf_range(3.0, CHUNK_SIZE - 3.0)
		var wz: float = min_z + rng.randf_range(3.0, CHUNK_SIZE - 3.0)
		var radial: float = Vector2(wx, wz).length()
		if radial < 34.0 or radial > 195.0 or TerrainSetup.get_road_factor(wx, wz) > 0.08:
			continue
		var ground_height: float = terrain.data.get_height(Vector3(wx, 0.0, wz))
		if is_nan(ground_height):
			continue
		var candidate := Vector2(wx, wz)
		var clear: bool = true
		for existing_pos in _structure_positions:
			if candidate.distance_to(existing_pos) < 8.0:
				clear = false
				break
		if clear:
			_structure_positions.append(candidate)
			return Vector3(wx, ground_height, wz)
	return Vector3(INF, INF, INF)


func _spawn_modular_tree(world_pos: Vector3, rng: RandomNumberGenerator) -> void:
	var structure := Node3D.new()
	structure.name = "ModularPineTree" if rng.randf() < 0.58 else "ModularOakTree"
	structure.position = world_pos
	structure.rotation.y = rng.randf_range(0.0, TAU)
	add_child(structure)

	var lower_trunk := CylinderMesh.new()
	lower_trunk.top_radius = 0.34
	lower_trunk.bottom_radius = 0.52
	lower_trunk.height = 1.5
	var upper_trunk := CylinderMesh.new()
	upper_trunk.top_radius = 0.18
	upper_trunk.bottom_radius = 0.34
	upper_trunk.height = 2.0
	var lower_shape := CylinderShape3D.new()
	lower_shape.radius = 0.48
	lower_shape.height = 1.5
	var upper_shape := CylinderShape3D.new()
	upper_shape.radius = 0.32
	upper_shape.height = 2.0
	_create_modular_part(structure, lower_trunk, lower_shape, _bark_material, Vector3(0.0, 0.75, 0.0), Vector3.ONE, 65.0, 0, Color("#70462b"))
	_create_modular_part(structure, upper_trunk, upper_shape, _bark_material, Vector3(0.0, 2.4, 0.0), Vector3.ONE, 42.0, 1, Color("#805535"))

	var foliage_shape: Shape3D
	var foliage_mesh: Mesh
	var foliage_scale := Vector3.ONE
	if structure.name == "ModularPineTree":
		var cone := CylinderMesh.new()
		cone.top_radius = 0.08
		cone.bottom_radius = 1.65
		cone.height = 2.8
		foliage_mesh = cone
		var cone_collider := CylinderShape3D.new()
		cone_collider.radius = 1.25
		cone_collider.height = 2.8
		foliage_shape = cone_collider
		foliage_scale = Vector3(1.0, 1.0, 1.0)
	else:
		var canopy := SphereMesh.new()
		canopy.radius = 1.0
		canopy.height = 2.0
		canopy.radial_segments = 8
		canopy.rings = 5
		foliage_mesh = canopy
		var canopy_collider := SphereShape3D.new()
		canopy_collider.radius = 1.5
		foliage_shape = canopy_collider
		foliage_scale = Vector3(1.65, 1.35, 1.65)
	_create_modular_part(structure, foliage_mesh, foliage_shape, _leaf_material, Vector3(0.0, 4.5, 0.0), foliage_scale, 32.0, 2, Color("#4b8b39"))


func _spawn_modular_rock(world_pos: Vector3, rng: RandomNumberGenerator) -> void:
	if _rock_meshes.is_empty():
		return
	var structure := Node3D.new()
	structure.name = "ModularRock"
	structure.position = world_pos
	structure.rotation.y = rng.randf_range(0.0, TAU)
	add_child(structure)

	var rock_colors: Array[Color] = [Color("#8e8d88"), Color("#a09b91"), Color("#777b7e")]
	var offsets: Array[Vector3] = [Vector3(0.0, 0.48, 0.0), Vector3(-0.56, 0.72, 0.08), Vector3(0.54, 0.68, 0.24)]
	var scales: Array[Vector3] = [Vector3(0.48, 0.42, 0.48), Vector3(0.37, 0.34, 0.37), Vector3(0.35, 0.32, 0.35)]
	var hit_points: Array[float] = [72.0, 42.0, 38.0]
	for part_index in offsets.size():
		var rock_mesh: Mesh = _rock_meshes[rng.randi_range(0, _rock_meshes.size() - 1)]
		var collider := SphereShape3D.new()
		collider.radius = 0.92 if part_index == 0 else 0.68
		var support_level: int = 0 if part_index == 0 else 1
		_create_modular_part(
			structure,
			rock_mesh,
			collider,
			_rock_mat,
			offsets[part_index],
			scales[part_index],
			hit_points[part_index],
			support_level,
			rock_colors[part_index]
		)


func _create_modular_part(
		structure: Node3D,
		mesh: Mesh,
		shape: Shape3D,
		material: Material,
		local_pos: Vector3,
		visual_scale: Vector3,
		hit_points: float,
		support_level: int,
		tint: Color
) -> ModularEnvironmentPart3D:
	var part := ModularEnvironmentPart3D.new()
	part.position = local_pos
	part.network_id = _modular_parts.size()
	part.configure(mesh, shape, material, hit_points, support_level, visual_scale, tint)
	part.part_damaged.connect(_on_modular_part_damaged.bind(part))
	part.part_destroyed.connect(_on_modular_part_destroyed)
	structure.add_child(part)
	_modular_parts.append(part)
	return part


func _on_modular_part_damaged(world_pos: Vector3, tint: Color, part: ModularEnvironmentPart3D) -> void:
	if effects != null:
		effects.spawn_spark(world_pos, 0.16, 3.5, tint)
	if NetworkManager.is_online:
		NetworkManager.broadcast_modular_part_state(part)


func _on_modular_part_destroyed(part: ModularEnvironmentPart3D, source_entity: Node, impact_direction: Vector3) -> void:
	var structure := part.get_parent()
	if structure != null:
		for child in structure.get_children():
			if child is ModularEnvironmentPart3D and child.support_level > part.support_level:
				child.lose_support(impact_direction)
				if NetworkManager.is_online:
					NetworkManager.broadcast_modular_part_state(child, impact_direction)
	if NetworkManager.is_online:
		NetworkManager.broadcast_modular_part_state(part, impact_direction)

	if effects != null:
		effects.spawn_debris(
			part.global_position,
			part.global_rotation,
			impact_direction.normalized() * 4.0 + Vector3.UP * 4.0,
			Vector3(0.65, 0.5, 0.65),
			part.part_tint,
			-1
		)
	if audio != null:
		audio.play_prop_break()

	var blast := Explosion3D.new()
	add_child(blast)
	blast.configure(part.global_position, source_entity, effects, audio, self, 2.4, 5.0, 3.0, 0.14)
	blast.detonate()

func _create_mm_chunk(mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color], vis_range: float, cast_shadow: bool = false) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.visibility_range_end = vis_range
	mmi.visibility_range_end_margin = 12.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mmi)
	return mm


func set_wind(strength: float) -> void:
	for mat in _grass_materials:
		mat.set_shader_parameter("wind_strength", strength)


func damage_at_point(
		world_pos: Vector3,
		radius: float,
		dmg: float,
		hit_dir: Vector3 = Vector3.FORWARD,
		use_hit_cooldown: bool = false,
		source_entity: Node = null,
		include_modular: bool = true
) -> int:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return 0
	if dmg <= 0.0:
		return 0
	var cx: int = int(floor(world_pos.x / CELL_SIZE))
	var cz: int = int(floor(world_pos.z / CELL_SIZE))
	var hit_count: int = 0
	var r_cells: int = maxi(1, int(ceil(radius / CELL_SIZE)))

	for dz in range(-r_cells, r_cells + 1):
		for dx in range(-r_cells, r_cells + 1):
			var cell := Vector2i(cx + dx, cz + dz)
			if not _spatial_hash.has(cell):
				continue
			for p in _spatial_hash[cell]:
				if not p.alive or (use_hit_cooldown and p.hit_cooldown > 0.0):
					continue
				var dist2d: float = Vector2(world_pos.x - p.pos.x, world_pos.z - p.pos.z).length()
				if dist2d <= radius + p.radius:
					_damage_prop(p, dmg, hit_dir)
					if NetworkManager.is_online:
						NetworkManager.broadcast_prop_state(p.network_id, p.hp, p.alive, p.grow_t, p.base_color)
					if use_hit_cooldown:
						p.hit_cooldown = ChoconesConfig.DESTRUCTIBLE_HIT_COOLDOWN
					hit_count += 1
	if include_modular:
		for part in _modular_parts:
			if not is_instance_valid(part) or part.is_destroyed:
				continue
			var distance_2d: float = Vector2(world_pos.x - part.global_position.x, world_pos.z - part.global_position.z).length()
			if distance_2d <= radius + 1.5:
				part.damage_part(dmg, world_pos, hit_dir, source_entity)
				hit_count += 1
	return hit_count


func apply_network_prop_state(network_id: int, hp: float, alive: bool, grow_t: float, base_color: Color) -> void:
	if network_id < 0 or network_id >= _props.size():
		return
	var prop: DestructibleProp = _props[network_id]
	prop.hp = clampf(hp, 0.0, prop.max_hp)
	prop.alive = alive
	prop.grow_t = clampf(grow_t, 0.0, 1.0)
	prop.base_color = base_color
	prop.regen_timer = ChoconesConfig.PROP_REGEN_TIME if not alive else 0.0
	var ratio: float = clampf(prop.hp / prop.max_hp, 0.0, 1.0)
	var tint: Color = prop.base_color.lerp(Color(0.15, 0.12, 0.10), (1.0 - ratio) * 0.7)
	if prop.mm_single != null:
		prop.mm_single.set_instance_color(prop.mm_idx, tint if alive else prop.base_color)
	_set_prop_scale(prop, prop.grow_t if alive else 0.0)
	if prop.node_ref != null:
		prop.node_ref.visible = alive
	if prop.col_shape != null:
		prop.col_shape.set_deferred("disabled", not alive)
	if not alive and not _regrowing.has(prop):
		_regrowing.append(prop)


func apply_network_modular_part_state(
	network_id: int,
	hp: float,
	destroyed: bool,
	supported: bool,
	impact_direction: Vector3,
	world_transform: Transform3D,
	linear: Vector3,
	angular: Vector3,
	remaining_regen: float
) -> void:
	if network_id < 0 or network_id >= _modular_parts.size():
		return
	var part: ModularEnvironmentPart3D = _modular_parts[network_id]
	part.apply_network_state(hp, destroyed, supported, impact_direction, world_transform, linear, angular, remaining_regen)


func send_network_snapshot(peer_id: int) -> void:
	for prop in _props:
		if prop.alive and prop.hp >= prop.max_hp:
			continue
		NetworkManager.send_prop_state_to_peer(peer_id, prop.network_id, prop.hp, prop.alive, prop.grow_t, prop.base_color)
	for part in _modular_parts:
		if not is_instance_valid(part):
			continue
		if part.hp >= part.max_hp and not part.is_destroyed and part.is_supported:
			continue
		NetworkManager.send_modular_part_state_to_peer(peer_id, part)


func _damage_prop(p: DestructibleProp, dmg: float, hit_dir: Vector3) -> void:
	if not p.alive:
		return
	p.hp -= dmg
	var ratio: float = clampf(p.hp / p.max_hp, 0.0, 1.0)

	# Darken tint and sag the mesh as structural damage accumulates.
	var dmg_col: Color = p.base_color.lerp(Color(0.15, 0.12, 0.10), (1.0 - ratio) * 0.7)
	if p.mm_single != null:
		p.mm_single.set_instance_color(p.mm_idx, dmg_col)
	var damage_scale: float = 1.0 - (1.0 - ratio) * 0.18
	_set_prop_scale(p, damage_scale)

	if p.hp <= 0.0:
		p.alive = false
		p.regen_timer = ChoconesConfig.PROP_REGEN_TIME
		p.grow_t = 0.0
		if p.col_shape != null:
			p.col_shape.set_deferred("disabled", true)
		_set_prop_scale(p, 0.0)
		if p.node_ref != null:
			p.node_ref.visible = false
		if not _regrowing.has(p):
			_regrowing.append(p)

		if effects != null:
			var burst_col: Color = Color(0.55, 0.52, 0.48)
			if p.kind == "bush":
				burst_col = Color(0.28, 0.55, 0.22)
			effects.burst_smoke(p.pos + Vector3(0.0, 1.2, 0.0), 10, 1.1, 2.6)
			effects.burst_sparks(p.pos + Vector3(0.0, 1.0, 0.0), 14, 0.55, 6.0, burst_col)
			for _k in 3:
				var dvel := hit_dir.normalized() * randf_range(3.0, 7.0) + Vector3(randf_range(-3.0, 3.0), randf_range(4.0, 8.5), randf_range(-3.0, 3.0))
				effects.spawn_debris(p.pos + Vector3(0.0, 1.2, 0.0), Vector3(randf(), randf(), randf()), dvel, Vector3(0.45, 0.35, 0.85), burst_col, -1)
		if audio != null:
			audio.play_prop_break()


func _set_prop_scale(p: DestructibleProp, s: float) -> void:
	var xf: Transform3D
	if s <= 0.001:
		xf = Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	else:
		xf = Transform3D(p.base_xf.basis.scaled(Vector3(s, s, s)), p.base_xf.origin)
	if p.mm_single != null:
		p.mm_single.set_instance_transform(p.mm_idx, xf)


func update_regen(dt: float) -> void:
	for part in _modular_parts:
		if is_instance_valid(part):
			var was_destroyed: bool = part.is_destroyed
			var was_supported: bool = part.is_supported
			part.update_regen(dt)
			if NetworkManager.is_online and NetworkManager.is_server and (was_destroyed != part.is_destroyed or was_supported != part.is_supported):
				NetworkManager.broadcast_modular_part_state(part)
	for p in _props:
		p.hit_cooldown = maxf(0.0, p.hit_cooldown - dt)
	for i in range(_regrowing.size() - 1, -1, -1):
		var p: DestructibleProp = _regrowing[i]
		if not p.alive:
			p.regen_timer -= dt
			if p.regen_timer <= 0.0:
				p.alive = true
				p.hp = p.max_hp
				p.grow_t = 0.02
				if p.node_ref != null:
					p.node_ref.visible = true
					p.node_ref.scale = Vector3.ONE * 0.05
				if p.mm_single != null:
					p.mm_single.set_instance_color(p.mm_idx, p.base_color)
				if p.col_shape != null:
					p.col_shape.set_deferred("disabled", false)
				if effects != null:
					effects.burst_sparks(p.pos + Vector3(0.0, 0.8, 0.0), 8, 0.5, 3.5, Color("#69f0ae"))
				if NetworkManager.is_online and NetworkManager.is_server:
					NetworkManager.broadcast_prop_state(p.network_id, p.hp, p.alive, p.grow_t, p.base_color)
		else:
			p.grow_t = minf(1.0, p.grow_t + dt * 1.4)
			var ease_s: float = 1.0 - pow(1.0 - p.grow_t, 3.0)
			_set_prop_scale(p, ease_s)
			if p.node_ref != null:
				p.node_ref.scale = Vector3.ONE * ease_s
			if p.grow_t >= 1.0:
				_regrowing.remove_at(i)


func get_broken_count() -> int:
	var n: int = 0
	for p in _regrowing:
		if not p.alive:
			n += 1
	for part in _modular_parts:
		if is_instance_valid(part) and part.is_destroyed:
			n += 1
	return n


func reset_all_props() -> void:
	for part in _modular_parts:
		if is_instance_valid(part):
			part.reset_part()
	for p in _regrowing:
		p.alive = true
		p.hp = p.max_hp
		p.grow_t = 1.0
		_set_prop_scale(p, 1.0)
		if p.node_ref != null:
			p.node_ref.visible = true
			p.node_ref.scale = Vector3.ONE
		if p.mm_single != null:
			p.mm_single.set_instance_color(p.mm_idx, p.base_color)
		if p.col_shape != null:
			p.col_shape.set_deferred("disabled", false)
	_regrowing.clear()
