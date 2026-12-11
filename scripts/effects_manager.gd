class_name EffectsManager
extends Node3D

## Lightweight pooled particle, debris, explosion flash, and wreck manager.
## Uses two MultiMeshInstance3D pools (sparks + smoke) for minimal draw calls on Intel UHD 630.

const MAX_SPARKS: int = 280
const MAX_SMOKE: int = 160
const MAX_DEBRIS: int = 40

class ParticlePool:
	var count: int
	var cursor: int = 0
	var gravity: float
	var multi_mesh: MultiMesh
	var instance: MultiMeshInstance3D
	var pos: PackedVector3Array
	var vel: PackedVector3Array
	var life: PackedFloat32Array
	var max_life: PackedFloat32Array
	var colors: PackedColorArray
	var base_scale: float

	func _init(p_count: int, p_scale: float, p_gravity: float, p_additive: bool) -> void:
		count = p_count
		base_scale = p_scale
		gravity = p_gravity

		pos.resize(count)
		vel.resize(count)
		life.resize(count)
		max_life.resize(count)
		colors.resize(count)

		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		if p_additive:
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mesh.material = mat

		multi_mesh = MultiMesh.new()
		multi_mesh.transform_format = MultiMesh.TRANSFORM_3D
		multi_mesh.use_colors = true
		multi_mesh.mesh = mesh
		multi_mesh.instance_count = count

		instance = MultiMeshInstance3D.new()
		instance.multimesh = multi_mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.extra_cull_margin = 100.0
		reset()

	func spawn(p: Vector3, p_life: float, speed: float, col: Color) -> void:
		var i: int = cursor
		cursor = (cursor + 1) % count
		var ang: float = randf_range(0.0, TAU)
		var spd: float = randf_range(0.15, 1.0) * speed
		pos[i] = p
		vel[i] = Vector3(cos(ang) * spd, randf_range(0.4, 1.5) * speed * 0.65, sin(ang) * spd)
		life[i] = p_life
		max_life[i] = maxf(p_life, 0.01)
		colors[i] = col

	func burst(p: Vector3, n: int, p_life: float, speed: float, col: Color) -> void:
		for _k in n:
			spawn(p, p_life, speed, col)

	func update(dt: float) -> void:
		var hidden_xf := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
		for i in count:
			if life[i] <= 0.0:
				multi_mesh.set_instance_transform(i, hidden_xf)
				continue
			life[i] -= dt
			if life[i] <= 0.0:
				multi_mesh.set_instance_transform(i, hidden_xf)
				continue
			vel[i].y -= gravity * dt
			pos[i] += vel[i] * dt
			if pos[i].y < 0.08:
				pos[i].y = 0.08
				vel[i].y = absf(vel[i].y) * 0.25
			var ratio: float = clampf(life[i] / max_life[i], 0.0, 1.0)
			var s: float = base_scale * (0.4 + 0.6 * ratio)
			var xf := Transform3D(Basis().scaled(Vector3(s, s, s)), pos[i])
			multi_mesh.set_instance_transform(i, xf)
			var c: Color = colors[i]
			c.a *= ratio
			multi_mesh.set_instance_color(i, c)

	func reset() -> void:
		var hidden_xf := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
		for i in count:
			life[i] = 0.0
			pos[i] = Vector3(0.0, -500.0, 0.0)
			multi_mesh.set_instance_transform(i, hidden_xf)
			multi_mesh.set_instance_color(i, Color.TRANSPARENT)


var _sparks: ParticlePool
var _smoke: ParticlePool
var _debris: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _wrecks: Array[Node3D] = []

var _flash_mesh: SphereMesh
var _wreck_mat: StandardMaterial3D


func _ready() -> void:
	_sparks = ParticlePool.new(MAX_SPARKS, 0.16, 16.0, true)
	add_child(_sparks.instance)
	_smoke = ParticlePool.new(MAX_SMOKE, 0.45, -1.4, false)
	add_child(_smoke.instance)

	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.65
	_flash_mesh.height = 1.3
	_flash_mesh.radial_segments = 12
	_flash_mesh.rings = 6

	_wreck_mat = StandardMaterial3D.new()
	_wreck_mat.albedo_color = Color(0.16, 0.13, 0.12)
	_wreck_mat.roughness = 0.95
	_wreck_mat.metallic = 0.15


func spawn_spark(p: Vector3, p_life: float = 0.35, speed: float = 4.5, col: Color = Color(1.0, 0.72, 0.25)) -> void:
	_sparks.spawn(p, p_life, speed, col)


func burst_sparks(p: Vector3, n: int, p_life: float = 0.55, speed: float = 7.5, col: Color = Color(1.0, 0.72, 0.25)) -> void:
	_sparks.burst(p, n, p_life, speed, col)


func spawn_muzzle_flash(pos: Vector3, direction: Vector3, color: Color) -> void:
	_sparks.burst(pos, 5, 0.14, 2.8, color)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2

	var flash := MeshInstance3D.new()
	flash.mesh = _flash_mesh
	flash.material_override = mat
	flash.scale = Vector3(0.22, 0.22, 0.72)
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	flash.global_position = pos
	if direction.length_squared() > 0.001:
		flash.look_at_from_position(pos, pos + direction, Vector3.UP)
	_flashes.append({
		"node": flash,
		"mat": mat,
		"life": 0.10,
		"duration": 0.10,
		"start_scale": 0.5,
		"end_scale": 1.0,
		"alpha": 0.9,
	})


func spawn_impact(pos: Vector3, color: Color = Color(1.0, 0.72, 0.25)) -> void:
	_sparks.burst(pos, 12, 0.28, 5.2, color)
	_smoke.burst(pos, 4, 0.42, 1.4, Color(0.62, 0.62, 0.64, 0.45))


func spawn_smoke(p: Vector3, p_life: float = 0.85, speed: float = 1.5, col: Color = Color(0.55, 0.57, 0.6, 0.55)) -> void:
	_smoke.spawn(p, p_life, speed, col)


func burst_smoke(p: Vector3, n: int, p_life: float = 1.6, speed: float = 2.8) -> void:
	_smoke.burst(p, n, p_life, speed, Color(0.48, 0.50, 0.53, 0.6))


func spawn_debris(world_pos: Vector3, world_rot: Vector3, vel: Vector3, size: Vector3, color: Color, owner_id: int) -> void:
	while _debris.size() >= MAX_DEBRIS:
		var old: Dictionary = _debris.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.45
	mat.metallic = 0.55
	box.material = mat
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = world_pos
	mi.rotation = world_rot
	add_child(mi)

	_debris.append({
		"node": mi,
		"owner_id": owner_id,
		"life": 8.0,
		"vel": vel,
		"spin": Vector3(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0), randf_range(-5.0, 5.0)),
	})


func clear_owner_debris(owner_id: int) -> void:
	for i in range(_debris.size() - 1, -1, -1):
		if _debris[i]["owner_id"] == owner_id:
			var n: Node3D = _debris[i]["node"]
			if is_instance_valid(n):
				n.queue_free()
			_debris.remove_at(i)


func spawn_explosion(pos: Vector3) -> void:
	_sparks.burst(pos + Vector3(0, 0.8, 0), 55, 0.85, 11.0, Color(1.0, 0.75, 0.25))
	_sparks.burst(pos + Vector3(0, 0.8, 0), 22, 1.15, 5.5, Color(1.0, 0.30, 0.16))
	burst_smoke(pos + Vector3(0, 1.0, 0), 20, 2.0, 3.0)

	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.70, 0.28, 0.9)
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var fm := MeshInstance3D.new()
	fm.mesh = _flash_mesh
	fm.material_override = flash_mat
	fm.position = pos + Vector3(0, 0.9, 0)
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fm)
	_flashes.append({
		"node": fm,
		"mat": flash_mat,
		"life": 0.42,
		"duration": 0.42,
		"start_scale": 1.0,
		"end_scale": 7.0,
		"alpha": 0.9,
	})


func spawn_wreck(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = Vector3(pos.x, 0.0, pos.z)
	root.rotation.y = yaw

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.85, 0.85, 3.8)
	bm.material = _wreck_mat
	body.mesh = bm
	body.position = Vector3(0, 0.45, 0)
	body.rotation.z = randf_range(-0.06, 0.06)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var cabin := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.45, 0.65, 1.65)
	cm.material = _wreck_mat
	cabin.mesh = cm
	cabin.position = Vector3(0, 1.05, 0.25)
	cabin.rotation.z = 0.07
	cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	root.add_child(body)
	root.add_child(cabin)
	add_child(root)
	_wrecks.append(root)


func update_all(dt: float, paused: bool) -> void:
	if paused:
		return
	_sparks.update(dt)
	_smoke.update(dt)

	for i in range(_flashes.size() - 1, -1, -1):
		var f: Dictionary = _flashes[i]
		f["life"] -= dt
		var node: MeshInstance3D = f["node"]
		if f["life"] <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_flashes.remove_at(i)
		else:
			var duration: float = maxf(float(f.get("duration", 0.42)), 0.001)
			var k: float = clampf(1.0 - float(f["life"]) / duration, 0.0, 1.0)
			var start_scale: float = float(f.get("start_scale", 1.0))
			var end_scale: float = float(f.get("end_scale", 7.0))
			node.scale = Vector3.ONE * lerpf(start_scale, end_scale, k)
			var mat: StandardMaterial3D = f["mat"]
			mat.albedo_color.a = float(f.get("alpha", 0.9)) * (1.0 - k)

	for i in range(_debris.size() - 1, -1, -1):
		var d: Dictionary = _debris[i]
		d["life"] -= dt
		var node: MeshInstance3D = d["node"]
		if d["life"] <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_debris.remove_at(i)
			continue
		var v: Vector3 = d["vel"]
		v.y -= 22.0 * dt
		node.position += v * dt
		if node.position.y < 0.2:
			node.position.y = 0.2
			v.y *= -0.28
			v *= 0.8
		d["vel"] = v
		node.rotation += d["spin"] * dt


func clear_wrecks() -> void:
	for w in _wrecks:
		if is_instance_valid(w):
			w.queue_free()
	_wrecks.clear()


func reset_all() -> void:
	_sparks.reset()
	_smoke.reset()
	for d in _debris:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	_debris.clear()
	for f in _flashes:
		if is_instance_valid(f["node"]):
			f["node"].queue_free()
	_flashes.clear()
	for w in _wrecks:
		if is_instance_valid(w):
			w.queue_free()
	_wrecks.clear()
