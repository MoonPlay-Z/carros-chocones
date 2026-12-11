class_name RefVisuals
extends RefCounted

## Procedural textures, shaders, and 3D prop/VFX builders matching the
## publicidad/ reference sheets (Choque Arcano: Mundo Abierto).

static func make_chevron_barrier_texture() -> ImageTexture:
	var w: int = 256
	var h: int = 128
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var concrete := Color(0.56, 0.57, 0.58)
	var dark := Color(0.36, 0.37, 0.39)
	var yellow := Color("#f59e0b")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4012

	for y in h:
		for x in w:
			var n: float = rng.randf_range(-0.04, 0.04)
			var c := Color(concrete.r + n, concrete.g + n, concrete.b + n)
			if y < 10 or y > h - 14 or x < 4 or x > w - 5:
				c = c.darkened(0.22)
			# Panel seam in middle
			if abs(x - w / 2) <= 1:
				c = dark
			img.set_pixel(x, y, c)

	# Paint 3 bold amber chevron arrows >>> across the concrete block
	for ci in 3:
		var cx: int = 38 + ci * 74
		for dy in range(-28, 29):
			var shift_x: int = 18 - int(abs(dy) * 0.68)
			for thick in range(0, 18):
				var px: int = cx + shift_x + thick
				var py: int = h / 2 + dy
				if px >= 0 and px < w and py >= 0 and py < h:
					var edge: bool = (thick < 2 or thick > 15 or abs(dy) > 26)
					img.set_pixel(px, py, Color("#b45309") if edge else yellow)

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func make_paving_texture() -> ImageTexture:
	var sz: int = 256
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8821
	var stone := Color(0.46, 0.43, 0.39)
	var mortar := Color(0.24, 0.22, 0.19)

	for y in sz:
		for x in sz:
			var row: int = y / 42
			var ox: int = (x + (row % 2) * 32) % 64
			var oy: int = y % 42
			var is_mortar: bool = ox < 3 or oy < 3
			if is_mortar:
				img.set_pixel(x, y, mortar)
			else:
				var cell_hash: float = float(((x + (row % 2) * 32) / 64) * 31 + row * 17)
				var shade: float = 0.90 + 0.16 * absf(sin(cell_hash))
				var n: float = rng.randf_range(-0.03, 0.03)
				img.set_pixel(x, y, Color(stone.r * shade + n, stone.g * shade + n, stone.b * shade + n))

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func make_rune_texture(col_outer: Color = Color("#38bdf8"), col_inner: Color = Color("#fbbf24")) -> ImageTexture:
	var sz: int = 256
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(sz * 0.5, sz * 0.5)

	for y in sz:
		for x in sz:
			var p := Vector2(float(x), float(y)) - c
			var r: float = p.length()
			var ang: float = atan2(p.y, p.x)

			# Outer concentric glowing rings
			var d_outer: float = absf(r - 108.0)
			var d_mid: float = absf(r - 86.0)
			var d_inner: float = absf(r - 48.0)

			var alpha: float = 0.0
			var pix_col := col_outer

			if d_outer < 4.0:
				alpha = maxf(alpha, 1.0 - d_outer / 4.0)
			if d_mid < 2.5:
				alpha = maxf(alpha, (1.0 - d_mid / 2.5) * 0.85)
				pix_col = col_inner
			if d_inner < 3.0:
				alpha = maxf(alpha, 1.0 - d_inner / 3.0)

			# 6-point hexagram star (two equilateral triangles)
			for tri in 2:
				var rot: float = float(tri) * PI / 3.0
				var p_rot := p.rotated(rot)
				for side in 3:
					var sp := p_rot.rotated(float(side) * TAU / 3.0)
					if absf(sp.y + 42.0) < 2.5 and absf(sp.x) < 74.0:
						alpha = maxf(alpha, 0.95)
						pix_col = col_outer if tri == 0 else col_inner

			# Radial rune ticks between outer and mid rings
			if r > 90.0 and r < 104.0:
				var sector: float = absf(sin(ang * 6.0))
				if sector > 0.94:
					alpha = maxf(alpha, 0.9)
					pix_col = col_inner

			if alpha > 0.01:
				img.set_pixel(x, y, Color(pix_col.r, pix_col.g, pix_col.b, clampf(alpha, 0.0, 1.0)))

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func build_aurora_sky(parent: Node3D) -> MeshInstance3D:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform float speed = 0.25;

void fragment() {
	float t = TIME * speed;
	float wave1 = sin(UV.x * 16.0 + t + sin(UV.y * 6.0) * 1.4);
	float wave2 = cos(UV.x * 11.0 - t * 0.7 + UV.y * 4.0);
	float band = smoothstep(0.15, 0.85, 0.5 + 0.5 * wave1 * wave2);
	float vfade = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.35, UV.y);
	float hfade = smoothstep(0.0, 0.15, UV.x) * smoothstep(1.0, 0.15, UV.x);
	vec3 col = mix(vec3(0.12, 0.95, 0.65), vec3(0.62, 0.30, 0.98), 0.5 + 0.5 * sin(UV.x * 8.0 + t));
	ALBEDO = col * 1.35;
	ALPHA = band * vfade * hfade * 0.42;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 36
	var radius: float = 195.0
	for i in segs:
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(-PI * 0.85, -PI * 0.15, u0)
		var a1: float = lerpf(-PI * 0.85, -PI * 0.15, u1)
		var w0: float = sin(u0 * 7.0) * 14.0
		var w1: float = sin(u1 * 7.0) * 14.0
		var b0 := Vector3(cos(a0) * (radius + w0), 58.0, sin(a0) * (radius + w0))
		var b1 := Vector3(cos(a1) * (radius + w1), 58.0, sin(a1) * (radius + w1))
		var t0 := Vector3(cos(a0) * (radius + w0), 96.0, sin(a0) * (radius + w0))
		var t1 := Vector3(cos(a1) * (radius + w1), 96.0, sin(a1) * (radius + w1))
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(b1)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(t1)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(t1)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(t0)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func build_light_tower(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.28, 0.31, 0.35)
	steel.metallic = 0.75
	steel.roughness = 0.45

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(1.0, 0.94, 0.76)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.90, 0.60)
	bulb_mat.emission_energy_multiplier = 3.2

	# 4 corner truss posts
	for sx in [-0.45, 0.45]:
		for sz in [-0.45, 0.45]:
			var post := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.14, 14.0, 0.14)
			post.mesh = b
			post.material_override = steel
			post.position = Vector3(sx, 7.0, sz)
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(post)

	# Cross braces every 2.4m
	for tier in 5:
		var brace := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(1.05, 0.12, 1.05)
		brace.mesh = bb
		brace.material_override = steel
		brace.position = Vector3(0.0, 2.2 + float(tier) * 2.4, 0.0)
		brace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(brace)

	# Floodlight rack at top
	var rack := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(3.6, 2.2, 0.45)
	rack.mesh = rb
	rack.material_override = steel
	rack.position = Vector3(0.0, 14.5, 0.0)
	rack.rotation.x = 0.35
	rack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(rack)

	for r in 3:
		for c in 4:
			var bulb := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 0.22
			sp.height = 0.44
			sp.radial_segments = 8
			sp.rings = 4
			bulb.mesh = sp
			bulb.material_override = bulb_mat
			bulb.position = Vector3(-1.2 + float(c) * 0.8, -0.65 + float(r) * 0.65, 0.22)
			bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rack.add_child(bulb)

	parent.add_child(root)


static func build_elemental_altar(parent: Node3D, pos: Vector3, rune_tex: Texture2D, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.position = pos

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.42, 0.40, 0.38)
	stone_mat.roughness = 0.90

	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.8
	cyl.bottom_radius = 3.4
	cyl.height = 0.55
	cyl.radial_segments = 8
	base.mesh = cyl
	base.material_override = stone_mat
	base.position = Vector3(0.0, 0.27, 0.0)
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(base)

	var decal := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(5.2, 5.2)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_texture = rune_tex
	rmat.albedo_color = accent
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	decal.mesh = q
	decal.material_override = rmat
	decal.rotation.x = -PI * 0.5
	decal.position = Vector3(0.0, 0.57, 0.0)
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(decal)

	parent.add_child(root)
	return root


static func build_fire_tornado(parent: Node3D, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 col_hot : source_color = vec4(1.0, 0.85, 0.25, 1.0);
uniform vec4 col_mid : source_color = vec4(1.0, 0.32, 0.05, 1.0);

void fragment() {
	float twist = sin(UV.x * 24.0 + UV.y * 14.0 - TIME * 11.0);
	float streak = smoothstep(-0.2, 0.85, twist);
	float fade = smoothstep(0.0, 0.15, UV.y) * smoothstep(1.0, 0.2, UV.y);
	vec3 c = mix(col_mid.rgb, col_hot.rgb, 1.0 - UV.y * 0.65);
	ALBEDO = c * (1.2 + streak * 0.9);
	ALPHA = (0.35 + streak * 0.55) * fade;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader

	for layer in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.bottom_radius = 0.55 + float(layer) * 0.35
		cm.top_radius = 1.65 + float(layer) * 0.75
		cm.height = 6.2 + float(layer) * 0.6
		cm.radial_segments = 16
		cm.cap_top = false
		cm.cap_bottom = false
		cone.mesh = cm
		cone.material_override = mat
		cone.position = Vector3(0.0, 3.2, 0.0)
		cone.rotation.y = float(layer) * 1.1
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cone)

	parent.add_child(root)
	return root


static func build_arcane_portal(parent: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color("#c084fc")
	ring_mat.emission_enabled = true
	ring_mat.emission = Color("#a855f7")
	ring_mat.emission_energy_multiplier = 3.4

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.35
	tm.outer_radius = 1.75
	ring.mesh = tm
	ring.material_override = ring_mat
	ring.rotation.x = PI * 0.5
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.55, 0.25, 0.95, 0.45)
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.3
	cm.bottom_radius = 1.3
	cm.height = 0.08
	core.mesh = cm
	core.material_override = core_mat
	core.rotation.x = PI * 0.5
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

	parent.add_child(root)
	return root


static func build_lightning_arc(parent: Node3D, p0: Vector3, p1: Vector3) -> MeshInstance3D:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#7dd3fc")
	mat.emission_enabled = true
	mat.emission = Color("#38bdf8")
	mat.emission_energy_multiplier = 4.5

	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	update_lightning_arc(mi, p0, p1)
	return mi


static func update_lightning_arc(mi: MeshInstance3D, p0: Vector3, p1: Vector3) -> void:
	var im := mi.mesh as ImmediateMesh
	if im == null:
		return
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var steps: int = 10
	for i in steps + 1:
		var t: float = float(i) / float(steps)
		var pt: Vector3 = p0.lerp(p1, t)
		if i > 0 and i < steps:
			pt += Vector3(randf_range(-0.9, 0.9), randf_range(-0.7, 0.9), randf_range(-0.9, 0.9))
		im.surface_add_vertex(pt)
	im.surface_end()
