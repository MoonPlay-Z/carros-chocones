class_name TerrainSetup
extends Node

## Configures a flat four-biome world with visible route painting and a matching
## full-map HeightMapShape3D collider.

const PLAZA_FLAT_RADIUS: float = 26.0
const TERRAIN_SIZE: int = 512
const ICE_LAKE_CENTER := Vector2(95.0, -75.0)
const VOLCANO_CENTER := Vector2(-148.0, -148.0)


static func get_road_factor(wx: float, wz: float) -> float:
	# 4 winding main roads radiating N/S/E/W + scenic ring road at r ~ 92m.
	var r: float = Vector2(wx, wz).length()
	if r < PLAZA_FLAT_RADIUS - 2.0 or r > 215.0:
		return 0.0

	var best: float = 0.0
	# East-West winding road
	var z_curve: float = sin(wx * 0.032) * 14.0
	var d_ew: float = absf(wz - z_curve)
	if absf(wx) > PLAZA_FLAT_RADIUS - 4.0:
		best = maxf(best, clampf(1.0 - (d_ew - 4.2) / 3.5, 0.0, 1.0))

	# North-South winding road
	var x_curve: float = cos(wz * 0.030) * 14.0
	var d_ns: float = absf(wx - x_curve)
	if absf(wz) > PLAZA_FLAT_RADIUS - 4.0:
		best = maxf(best, clampf(1.0 - (d_ns - 4.2) / 3.5, 0.0, 1.0))

	# Outer scenic ring road
	var d_ring: float = absf(r - (92.0 + sin(atan2(wz, wx) * 4.0) * 6.0))
	best = maxf(best, clampf(1.0 - (d_ring - 4.5) / 3.5, 0.0, 1.0))

	# Roads from the central ring into each biome landmark.
	best = maxf(best, _road_segment_factor(wx, wz, Vector2(-42.0, -60.0), Vector2(-96.0, -78.0)))
	best = maxf(best, _road_segment_factor(wx, wz, Vector2(-96.0, -78.0), Vector2(-148.0, -148.0)))
	best = maxf(best, _road_segment_factor(wx, wz, Vector2(42.0, -60.0), Vector2(98.0, -45.0)))
	best = maxf(best, _road_segment_factor(wx, wz, Vector2(98.0, -45.0), Vector2(146.0, -135.0)))
	best = maxf(best, _road_segment_factor(wx, wz, Vector2(60.0, 42.0), Vector2(95.0, 72.0)))
	best = maxf(best, _road_segment_factor(wx, wz, Vector2(95.0, 72.0), Vector2(145.0, 145.0)))
	best = maxf(best, _road_segment_factor(wx, wz, Vector2(-60.0, 42.0), Vector2(-102.0, 78.0)))
	best = maxf(best, _road_segment_factor(wx, wz, Vector2(-102.0, 78.0), Vector2(-145.0, 145.0)))
	return best


static func _road_segment_factor(wx: float, wz: float, start: Vector2, end: Vector2) -> float:
	var segment: Vector2 = end - start
	var point := Vector2(wx, wz)
	var t: float = clampf((point - start).dot(segment) / segment.length_squared(), 0.0, 1.0)
	var distance: float = point.distance_to(start + segment * t)
	return clampf(1.0 - (distance - 4.5) / 3.5, 0.0, 1.0)


static func get_surface_at(wx: float, wz: float) -> Dictionary:
	var center_distance: float = Vector2(wx, wz).length()
	if center_distance < 38.0:
		return {"id": "arena", "name": "Coliseo Arcana", "friction": 0.85, "damage_per_second": 0.0}
	if Vector2(wx - VOLCANO_CENTER.x, wz - VOLCANO_CENTER.y).length() < 9.5:
		return {"id": "lava", "name": "Lava", "friction": 0.70, "damage_per_second": 14.0}
	if Vector2(wx - ICE_LAKE_CENTER.x, wz - ICE_LAKE_CENTER.y).length() < 22.0:
		return {"id": "ice_lake", "name": "Lago Helado", "friction": 0.12, "damage_per_second": 0.0}
	if wx < 0.0 and wz < 0.0:
		return {"id": "volcano", "name": "Tierras Volcánicas", "friction": 0.75, "damage_per_second": 0.0}
	if wx >= 0.0 and wz < 0.0:
		return {"id": "glacier", "name": "Glaciar Helado", "friction": 0.45, "damage_per_second": 0.0}
	if wx >= 0.0 and wz >= 0.0:
		return {"id": "desert", "name": "Ruinas del Desierto", "friction": 0.65, "damage_per_second": 0.0}
	return {"id": "forest", "name": "Bosque Arcana", "friction": 0.70, "damage_per_second": 0.0}


static func configure_terrain(terrain: Terrain3D, camera: Camera3D, target: Node3D, physics_parent: Node3D) -> void:
	if terrain == null:
		return

	terrain.free_editor_textures = false
	terrain.set_camera(camera)
	if target != null:
		terrain.clipmap_target = target
	terrain.collision_target = null
	terrain.collision_mode = Terrain3DCollision.DISABLED
	terrain.render_layers = 1

	terrain.mesh_size = 16
	terrain.mesh_lods = 4
	terrain.tessellation_level = 0
	terrain.vertex_spacing = 1.0
	terrain.cull_margin = 0.0
	terrain.ocean_enabled = false
	terrain.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
	terrain.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	var assets := Terrain3DAssets.new()
	# Slot 0 = Rock (steep cliffs), Slot 1 = Grass (flat & rolling hills), matching original Terrain3D demo.
	var rock_asset := _make_texture_asset(
		"Cliff",
		"res://assets/textures/terrain/rock023_alb_ht.png",
		"res://assets/textures/terrain/rock023_nrm_rgh.png",
		0.08,
		Color(0.86, 0.84, 0.82),
		1.5
	)
	var grass_asset := _make_texture_asset(
		"Grass",
		"res://assets/textures/terrain/texturize_terrain_42_ground.png",
		"res://assets/textures/terrain/ground037_nrm_rgh.png",
		0.055,
		Color(0.84, 0.92, 0.80),
		1.15
	)
	# Slot 2 keeps the untouched source texture available for manual painting.
	var painted_asset := _make_texture_asset(
		"Pintado",
		"res://assets/textures/terrain/texturize_terrain_42_1024.png",
		"res://assets/textures/terrain/rock023_nrm_rgh.png",
		0.05,
		Color.WHITE,
		1.0
	)
	if rock_asset != null:
		assets.set_texture_asset(0, rock_asset)
	if grass_asset != null:
		assets.set_texture_asset(1, grass_asset)
	if painted_asset != null:
		assets.set_texture_asset(2, painted_asset)
	terrain.assets = assets

	var mat: Terrain3DMaterial = terrain.material
	if mat != null:
		mat.max_regions = 128
		mat.world_background = Terrain3DMaterial.NONE
		mat.texture_filtering = Terrain3DMaterial.LINEAR
		mat.auto_shader_enabled = true
		mat.dual_scaling_enabled = false
		mat.macro_variation_enabled = true
		mat.projection_enabled = false
		mat.shader_override_enabled = true
		mat.set_shader_param("auto_slope", 1.75)
		mat.set_shader_param("auto_height_reduction", 0.04)
		mat.set_shader_param("blend_sharpness", 0.55)
		mat.set_shader_param("auto_base_texture", 0)
		mat.set_shader_param("auto_overlay_texture", 1)
		mat.set_shader_param("macro_variation1", Color(0.86, 0.88, 0.90))
		mat.set_shader_param("macro_variation2", Color(0.92, 0.88, 0.78))
		mat.set_shader_param("noise_texture", _make_macro_noise_texture())

	terrain.region_size = Terrain3D.SIZE_512
	var img: Image = Image.create_empty(TERRAIN_SIZE, TERRAIN_SIZE, false, Image.FORMAT_RF)
	var color_img: Image = Image.create_empty(TERRAIN_SIZE, TERRAIN_SIZE, false, Image.FORMAT_RGBA8)
	var height_data := PackedFloat32Array()
	height_data.resize(TERRAIN_SIZE * TERRAIN_SIZE)

	var half: float = float(TERRAIN_SIZE) * 0.5
	for iz in TERRAIN_SIZE:
		var wz: float = float(iz) - half
		for ix in TERRAIN_SIZE:
			var wx: float = float(ix) - half
			var radial: float = Vector2(wx, wz).length()
			var road_f: float = get_road_factor(wx, wz)
			var h: float = 0.0
			img.set_pixel(ix, iz, Color(0.0, 0.0, 0.0, 1.0))

			# 4-biome palette from mundo.jpeg: NW Volcanic, NE Glacier/Ice, SE Desert, SW Forest
			var biome_col := Color(0.95, 0.95, 0.95, 1.0)
			if radial > PLAZA_FLAT_RADIUS + 8.0:
				var bf: float = clampf((radial - (PLAZA_FLAT_RADIUS + 8.0)) / 42.0, 0.0, 1.0)
				var wx_t: float = clampf(wx / 55.0, -1.0, 1.0) * 0.5 + 0.5
				var wz_t: float = clampf(wz / 55.0, -1.0, 1.0) * 0.5 + 0.5
				var nw_volc := Color(0.42, 0.31, 0.28, 1.0)
				var ne_ice := Color(0.88, 0.96, 1.06, 1.0)
				var sw_forest := Color(0.76, 0.98, 0.72, 1.0)
				var se_desert := Color(1.02, 0.82, 0.54, 1.0)
				var north_c := nw_volc.lerp(ne_ice, wx_t)
				var south_c := sw_forest.lerp(se_desert, wx_t)
				biome_col = biome_col.lerp(north_c.lerp(south_c, wz_t), bf)

			var col := biome_col.lerp(Color(0.76, 0.58, 0.40, 1.0), road_f)
			color_img.set_pixel(ix, iz, col)
			height_data[iz * TERRAIN_SIZE + ix] = h

	terrain.data.import_images([img, null, color_img], Vector3(-half, 0.0, -half), 0.0, 1.0)

	if physics_parent != null:
		var terrain_body := StaticBody3D.new()
		terrain_body.name = "OpenWorldTerrainCollision"
		terrain_body.add_to_group("terrain")
		terrain_body.collision_layer = ChoconesConfig.COLLISION_LAYER_WORLD
		terrain_body.collision_mask = 0
		var col := CollisionShape3D.new()
		col.name = "TerrainHeightShape"
		var hshape := HeightMapShape3D.new()
		hshape.map_width = TERRAIN_SIZE
		hshape.map_depth = TERRAIN_SIZE
		hshape.map_data = height_data
		col.shape = hshape
		col.position = Vector3(-0.5, 0.0, -0.5)
		terrain_body.add_child(col)
		physics_parent.add_child(terrain_body)


static func _make_texture_asset(
		asset_name: String,
		albedo_path: String,
		normal_path: String,
		uv_scale: float,
		tint: Color,
		normal_depth: float = 1.2
) -> Terrain3DTextureAsset:
	var ta := Terrain3DTextureAsset.new()
	ta.name = asset_name
	ta.uv_scale = uv_scale
	ta.albedo_color = tint
	ta.normal_depth = normal_depth
	if ResourceLoader.exists(albedo_path):
		ta.albedo_texture = load(albedo_path)
	if ResourceLoader.exists(normal_path):
		ta.normal_texture = load(normal_path)
	return ta


static func _make_macro_noise_texture() -> ImageTexture:
	var sz: int = 128
	var fnl := FastNoiseLite.new()
	fnl.seed = 7711
	fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fnl.frequency = 0.045
	fnl.fractal_octaves = 2
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var v: float = clampf((fnl.get_noise_2d(float(x), float(y)) + 1.0) * 0.5, 0.15, 0.95)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
