class_name CombatSystem
extends Node3D

## Manages weapon projectiles and shockwaves.

signal player_hit_confirmed

class Projectile:
	var node: Area3D = null
	var visual: MeshInstance3D = null
	var vel: Vector3 = Vector3.ZERO
	var life: float = 5.0
	var damage: float = 22.0
	var owner_car: VehicleBody = null
	var reflected: bool = false
	var active: bool = true
	var is_explosive: bool = false
	var priority: int = 1
	var explosion_radius: float = 2.8
	var explosion_damage_scale: float = 0.35
	var age: float = 0.0
	var step_start: Vector3 = Vector3.ZERO
	var step_motion: Vector3 = Vector3.ZERO
	var visual_scale: Vector3 = Vector3.ONE
	var distance_travelled: float = 0.0
	var trail_distance_to_next: float = ChoconesConfig.ARCANE_TRAIL_SPACING
	var max_range: float = ChoconesConfig.ABILITY_MAX_RANGE
	var collision_shape: SphereShape3D = null
	var wall_mult: float = 1.0
	var pierce_left: int = 0
	var knockback: float = 0.0
	var is_arcane: bool = false
	var is_elemental_orb: bool = false
	var ability_color: Color = Color.WHITE
	var visual_only: bool = false
	var owner_peer_id: int = 0
	var shot_sequence: int = 0
	var weapon_index: int = -1
	var surface_radius: float = 1.8
	var surface_depth: float = 0.1
	var surface_rim: float = 0.03
	var pierced_wall_ids: Array[int] = []
	var ignored_rids: Array[RID] = []

var _projectiles: Array[Projectile] = []
var _projectiles_by_instance: Dictionary = {}
var _predicted_shots: Dictionary = {}
var _bolt_mesh: BoxMesh = null
var _rocket_mesh: CapsuleMesh = null
var _elemental_orb_mesh: SphereMesh = null
var _elemental_orb_material: StandardMaterial3D = null
var _weapon_mats: Array[StandardMaterial3D] = []
var terrain = null
var surface_damage: TerrainDamageSystem
var effects = null
var audio = null
var world_props = null
var vehicles_ref: Array = []
var _walls: Array[Dictionary] = []
var _effects_nodes: Array[Dictionary] = []
var _next_wall_group_id: int = 1

func _ready() -> void:
	_bolt_mesh = BoxMesh.new()
	_bolt_mesh.size = Vector3(0.18, 0.18, 0.9)
	_rocket_mesh = CapsuleMesh.new()
	_rocket_mesh.radius = 0.24
	_rocket_mesh.height = 1.5
	_elemental_orb_mesh = SphereMesh.new()
	_elemental_orb_mesh.radius = 0.52
	_elemental_orb_mesh.height = 1.04
	_elemental_orb_material = StandardMaterial3D.new()
	_elemental_orb_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_elemental_orb_material.albedo_color = Color("#38e8c6")
	_elemental_orb_material.emission_enabled = true
	_elemental_orb_material.emission = Color("#38e8c6")
	_elemental_orb_material.emission_energy_multiplier = 4.2
	for weapon in ChoconesConfig.WEAPONS:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = weapon["color"] as Color
		mat.emission_enabled = true
		mat.emission = weapon["color"] as Color
		mat.emission_energy_multiplier = 4.0
		_weapon_mats.append(mat)

func update_all(delta: float, paused: bool) -> void:
	if paused:
		return

	for p in _projectiles:
		if not p.active or p.node == null or not is_instance_valid(p.node):
			continue
		p.life -= delta
		if p.life <= 0.0:
			_retire_projectile(p)
			continue
		p.step_start = p.node.global_position
		p.step_motion = p.vel * delta
		var remaining_range: float = p.max_range - p.distance_travelled
		if remaining_range <= 0.0:
			_retire_projectile(p)
			continue
		if p.step_motion.length() > remaining_range:
			p.step_motion = p.step_motion.normalized() * remaining_range
		_animate_projectile(p, delta)

	for i in _projectiles.size():
		var first: Projectile = _projectiles[i]
		if not first.active:
			continue
		for j in range(i + 1, _projectiles.size()):
			var second: Projectile = _projectiles[j]
			if not second.active or first.visual_only or second.visual_only:
				continue
			_resolve_swept_projectile_pair(first, second)

	for i in range(_projectiles.size()-1, -1, -1):
		var p: Projectile = _projectiles[i]
		if not p.active or p.node == null or not is_instance_valid(p.node):
			_projectiles_by_instance.erase(p.node.get_instance_id() if is_instance_valid(p.node) else 0)
			_projectiles.remove_at(i)
			continue
		if _check_projectile_hit(p, p.step_start, p.step_motion):
			_apply_arcane_trail(p, p.step_start, p.node.global_position)
			continue
		p.node.global_position = p.step_start + p.step_motion
		p.distance_travelled += p.step_motion.length()
		_apply_arcane_trail(p, p.step_start, p.node.global_position)
		if p.distance_travelled >= p.max_range:
			_retire_projectile(p)
	for i in range(_walls.size()-1, -1, -1):
		var wall: Dictionary = _walls[i]
		wall["life"] = float(wall["life"]) - delta
		if float(wall["life"]) <= 0.0:
			var wall_node: Node3D = wall["node"]
			if is_instance_valid(wall_node):
				wall_node.queue_free()
			_walls.remove_at(i)
	for i in range(_effects_nodes.size()-1, -1, -1):
		var fx: Dictionary = _effects_nodes[i]
		var life: float = float(fx["life"]) - delta
		fx["life"] = life
		var node: Node3D = fx["node"]
		if life <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			_effects_nodes.remove_at(i)
		elif is_instance_valid(node):
			var ratio: float = clampf(life / float(fx["max_life"]), 0.0, 1.0)
			node.scale = Vector3.ONE * lerpf(float(fx["start_scale"]), float(fx["end_scale"]), 1.0 - ratio)


func reset_all() -> void:
	for p in _projectiles:
		_retire_projectile(p)
	_projectiles.clear()
	_projectiles_by_instance.clear()
	_predicted_shots.clear()
	for wall in _walls:
		if is_instance_valid(wall["node"]):
			wall["node"].queue_free()
	_walls.clear()
	for fx in _effects_nodes:
		if is_instance_valid(fx["node"]):
			fx["node"].queue_free()
	_effects_nodes.clear()
	for child in get_children():
		if is_instance_valid(child):
			child.queue_free()


func clear_owner_refs(owner) -> void:
	for child in get_children():
		if "owner_car" in child and child.owner_car == owner:
			child.queue_free()
	for i in range(_projectiles.size()-1, -1, -1):
		var p: Projectile = _projectiles[i]
		if p.owner_car == owner:
			_retire_projectile(p)
			_projectiles.remove_at(i)
	for i in range(_walls.size()-1, -1, -1):
		var wall: Dictionary = _walls[i]
		if wall["owner"] == owner:
			if is_instance_valid(wall["node"]):
				wall["node"].queue_free()
			_walls.remove_at(i)


func _retire_projectile(projectile: Projectile) -> void:
	if not projectile.active:
		return
	projectile.active = false
	projectile.life = 0.0
	if projectile.node != null and is_instance_valid(projectile.node):
		_projectiles_by_instance.erase(projectile.node.get_instance_id())
		projectile.node.queue_free()


func _animate_projectile(projectile: Projectile, delta: float) -> void:
	if projectile.visual == null or not is_instance_valid(projectile.visual):
		return
	projectile.age += delta
	var pulse: float = 0.92 + 0.10 * sin(projectile.age * 24.0)
	projectile.visual.scale = projectile.visual_scale * pulse
	projectile.visual.rotate_object_local(Vector3.FORWARD, delta * 5.0)


func _apply_arcane_trail(projectile: Projectile, start: Vector3, end: Vector3) -> void:
	if (
		not projectile.is_arcane
		or projectile.visual_only
		or surface_damage == null
		or (NetworkManager.is_online and not NetworkManager.is_server)
	):
		return
	var segment: Vector3 = end - start
	var segment_length: float = segment.length()
	if segment_length <= 0.001:
		return

	var direction: Vector3 = segment / segment_length
	var remaining: float = segment_length
	var distance_to_next: float = projectile.trail_distance_to_next
	while remaining >= distance_to_next:
		var distance_in_segment: float = segment_length - remaining + distance_to_next
		var trail_position: Vector3 = start + direction * distance_in_segment
		if (
			absf(trail_position.x) <= ChoconesConfig.WORLD_HALF
			and absf(trail_position.z) <= ChoconesConfig.WORLD_HALF
		):
			surface_damage.apply_impact(
				trail_position,
				ChoconesConfig.ARCANE_TRAIL_RADIUS,
				ChoconesConfig.ARCANE_TRAIL_DEPTH,
				ChoconesConfig.ARCANE_TRAIL_RIM,
				ChoconesConfig.TERRAIN_REGEN_TIME
			)
		remaining -= distance_to_next
		distance_to_next = ChoconesConfig.ARCANE_TRAIL_SPACING
	projectile.trail_distance_to_next = distance_to_next - remaining


func _resolve_swept_projectile_pair(first: Projectile, second: Projectile) -> void:
	if first.owner_car == second.owner_car or first.collision_shape == null or second.collision_shape == null:
		return
	var relative_start: Vector3 = first.step_start - second.step_start
	var relative_motion: Vector3 = first.step_motion - second.step_motion
	var motion_squared: float = relative_motion.length_squared()
	var t: float = 0.0
	if motion_squared > 0.0001:
		t = clampf(-relative_start.dot(relative_motion) / motion_squared, 0.0, 1.0)
	var separation: Vector3 = relative_start + relative_motion * t
	var combined_radius: float = first.collision_shape.radius + second.collision_shape.radius
	if separation.length_squared() > combined_radius * combined_radius:
		return

	var first_position: Vector3 = first.step_start + first.step_motion * t
	var second_position: Vector3 = second.step_start + second.step_motion * t
	_resolve_projectile_collision(first, second, (first_position + second_position) * 0.5)


func _on_projectile_area_entered(other_area: Area3D, projectile: Projectile) -> void:
	if other_area == null or not is_instance_valid(other_area) or not other_area.is_in_group("projectile"):
		return
	if projectile.node == null or not is_instance_valid(projectile.node):
		return
	if projectile.node.get_instance_id() > other_area.get_instance_id():
		return
	var other: Projectile = _projectiles_by_instance.get(other_area.get_instance_id())
	if other != null:
		_resolve_projectile_collision(projectile, other, projectile.node.global_position.lerp(other.node.global_position, 0.5))


func _resolve_projectile_collision(first: Projectile, second: Projectile, impact_position: Vector3) -> void:
	if not first.active or not second.active or first.owner_car == second.owner_car:
		return

	if first.priority == second.priority:
		_retire_projectile(first)
		_retire_projectile(second)
		_spawn_projectile_clash(impact_position)
		return

	var stronger: Projectile = first if first.priority > second.priority else second
	var weaker: Projectile = second if stronger == first else first
	if weaker.node != null and is_instance_valid(weaker.node):
		stronger.ignored_rids.append(weaker.node.get_rid())
	_retire_projectile(weaker)
	stronger.damage *= 0.82
	if stronger.visual != null and is_instance_valid(stronger.visual):
		stronger.visual.scale *= 0.9
	_spawn_projectile_clash(impact_position)


func _spawn_projectile_clash(impact_position: Vector3) -> void:
	var blast := Explosion3D.new()
	add_child(blast)
	blast.configure(impact_position, null, effects, audio, world_props, 1.2, 0.0, 0.0, 0.18)
	blast.detonate()


func spawn_explosion(
		impact_position: Vector3,
		source_entity: Node,
		blast_radius: float,
		blast_damage: float,
		blast_impulse: float,
		shake_strength: float
) -> void:
	_spawn_explosion(impact_position, source_entity, blast_radius, blast_damage, blast_impulse, shake_strength)


func _spawn_explosion(
		impact_position: Vector3,
		source_entity: Node,
		blast_radius: float,
		blast_damage: float,
		blast_impulse: float,
		shake_strength: float
) -> void:
	var blast := Explosion3D.new()
	add_child(blast)
	if surface_damage != null:
		var crater_radius: float = clampf(blast_radius * 1.2, 2.0, 9.0)
		var crater_depth: float = clampf(blast_radius * 0.14, 0.12, 1.2)
		surface_damage.apply_impact(
			impact_position,
			crater_radius,
			crater_depth,
			minf(0.26, crater_depth * 0.25),
			ChoconesConfig.TERRAIN_REGEN_TIME
		)
	blast.configure(impact_position, source_entity, effects, audio, world_props, blast_radius, blast_damage, blast_impulse, shake_strength)
	blast.detonate()


func _create_projectile_area(
		projectile: Projectile,
		mesh: Mesh,
		material: Material,
		start_position: Vector3,
		direction: Vector3,
		color: Color,
		visual_scale: Vector3
) -> void:
	var area := Area3D.new()
	area.name = "ProjectileArea"
	area.collision_layer = ChoconesConfig.COLLISION_LAYER_PROJECTILE
	area.collision_mask = ChoconesConfig.COLLISION_MASK_PROJECTILE
	area.monitoring = true
	area.monitorable = true
	area.add_to_group("projectile")
	if projectile.owner_car != null and is_instance_valid(projectile.owner_car):
		area.set_meta("source_entity_id", projectile.owner_car.get_instance_id())

	var shape_node := CollisionShape3D.new()
	shape_node.shape = projectile.collision_shape
	area.add_child(shape_node)

	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.scale = visual_scale * (1.45 if projectile.is_arcane else 1.0)
	if projectile.weapon_index == 4:
		visual.rotation.x = PI * 0.5
	area.add_child(visual)
	if projectile.is_arcane:
		var halo := MeshInstance3D.new()
		var halo_mesh := SphereMesh.new()
		halo_mesh.radius = 0.58
		halo_mesh.height = 1.16
		var halo_material := StandardMaterial3D.new()
		halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_material.albedo_color = Color(0.65, 0.42, 1.0, 0.26)
		halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_material.emission_enabled = true
		halo_material.emission = Color("#c4b5fd")
		halo_material.emission_energy_multiplier = 3.2
		halo.mesh = halo_mesh
		halo.material_override = halo_material
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		area.add_child(halo)
		var glow := OmniLight3D.new()
		glow.light_color = Color("#a78bfa")
		glow.light_energy = 1.4
		glow.omni_range = 5.5
		glow.shadow_enabled = false
		area.add_child(glow)
	elif projectile.is_elemental_orb:
		var halo := MeshInstance3D.new()
		var halo_mesh := SphereMesh.new()
		halo_mesh.radius = 0.76
		halo_mesh.height = 1.52
		var halo_material := StandardMaterial3D.new()
		halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_material.albedo_color = Color(0.22, 0.91, 0.77, 0.24)
		halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_material.emission_enabled = true
		halo_material.emission = Color("#8affdf")
		halo_material.emission_energy_multiplier = 2.8
		halo.mesh = halo_mesh
		halo.material_override = halo_material
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		area.add_child(halo)
		var glow := OmniLight3D.new()
		glow.light_color = Color("#38e8c6")
		glow.light_energy = 1.1
		glow.omni_range = 4.8
		glow.shadow_enabled = false
		area.add_child(glow)

	var trail := GPUParticles3D.new()
	trail.name = "ProjectileTrail"
	trail.amount = 16
	trail.lifetime = 0.32
	trail.local_coords = false
	trail.emitting = true
	var process_material := ParticleProcessMaterial.new()
	process_material.direction = Vector3.BACK
	process_material.spread = 30.0
	process_material.initial_velocity_min = 0.15
	process_material.initial_velocity_max = 0.85
	process_material.gravity = Vector3.ZERO
	process_material.scale_min = 0.07
	process_material.scale_max = 0.16
	process_material.color = color
	trail.process_material = process_material
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.11
	particle_mesh.height = 0.22
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.albedo_color = color
	particle_material.emission_enabled = true
	particle_material.emission = color
	particle_material.emission_energy_multiplier = 3.0
	particle_mesh.material = particle_material
	trail.draw_pass_1 = particle_mesh
	area.add_child(trail)

	projectile.node = area
	projectile.visual = visual
	projectile.visual_scale = visual_scale
	area.area_entered.connect(_on_projectile_area_entered.bind(projectile))
	_projectiles_by_instance[area.get_instance_id()] = projectile
	add_child(area)
	area.global_position = start_position
	if direction.length_squared() > 0.001:
		area.look_at_from_position(start_position, start_position + direction, Vector3.UP)


func get_wall_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for wall in _walls:
		if is_instance_valid(wall["node"]):
			positions.append(wall["node"].global_position)
	return positions


func _check_projectile_hit(p: Projectile, start_pos: Vector3, movement: Vector3) -> bool:
	if p.visual_only:
		return false
	if movement.is_zero_approx() or p.collision_shape == null:
		return false
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = p.collision_shape
	query.transform = Transform3D(Basis.IDENTITY, start_pos)
	query.motion = movement
	query.collision_mask = ChoconesConfig.COLLISION_LAYER_WORLD | ChoconesConfig.COLLISION_LAYER_ENVIRONMENT
	query.collide_with_areas = false
	var excluded: Array[RID] = []
	if p.owner_car != null and is_instance_valid(p.owner_car):
		excluded.append(p.owner_car.get_rid())
	if p.node != null and is_instance_valid(p.node):
		excluded.append(p.node.get_rid())
	excluded.append_array(p.ignored_rids)
	query.exclude = excluded
	var fractions: PackedFloat32Array = space_state.cast_motion(query)
	if fractions.size() < 2 or fractions[0] >= 1.0:
		return false

	var hit_fraction: float = clampf(fractions[1], 0.0, 1.0)
	query.transform = Transform3D(Basis.IDENTITY, start_pos + movement * hit_fraction)
	var hit: Dictionary = space_state.get_rest_info(query)
	if hit.is_empty():
		query.transform.origin = start_pos + movement * fractions[0]
		hit = space_state.get_rest_info(query)
	if hit.is_empty():
		return false

	var hit_position: Vector3 = hit.get("point", start_pos + movement * fractions[0])
	var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
	var collider_id: int = int(hit.get("collider_id", 0))
	var collider: Object = instance_from_id(collider_id) if collider_id != 0 else null
	p.distance_travelled += movement.length() * fractions[0]
	p.node.global_position = hit_position

	var hit_wall_id: int = -1
	if collider is Node and (collider as Node).is_in_group("combat_wall"):
		hit_wall_id = int((collider as Node).get_meta("wall_group_id", -1))
	if collider is VehicleBody:
		var target := collider as VehicleBody
		if target.alive and target.has_status("mirror") and not p.reflected and p.owner_car != null and is_instance_valid(p.owner_car):
			var shooter := p.owner_car
			var reflected_dir: Vector3 = (shooter.global_position + Vector3(0.0, 0.8, 0.0) - hit_position).normalized()
			p.reflected = true
			p.owner_car = target
			p.vel = reflected_dir * p.vel.length()
			p.node.global_position = hit_position + reflected_dir * p.collision_shape.radius
			p.node.look_at(p.node.global_position + reflected_dir, Vector3.UP)
			return true
		if target.alive and p.is_arcane:
			_spawn_explosion(
				hit_position,
				p.owner_car,
				ChoconesConfig.ARCANE_RADIUS * ChoconesConfig.COMBAT_COLLISION_SCALE,
				p.damage,
				10.0,
				0.55
			)
		elif target.alive:
			target.apply_damage(p.damage, hit_position, p.owner_car != null and is_instance_valid(p.owner_car) and p.owner_car.is_player, p.owner_car)
			if p.knockback > 0.0:
				var mass_factor: float = maxf(0.5, target.mass / 100.0)
				target.linear_velocity += p.vel.normalized() * p.knockback / mass_factor
			if p.is_explosive:
				_spawn_explosion(hit_position, p.owner_car, p.explosion_radius, p.damage * p.explosion_damage_scale, 3.2, 0.2)
	elif collider is Node3D:
		if p.is_arcane:
			_spawn_explosion(
				hit_position,
				p.owner_car,
				ChoconesConfig.ARCANE_RADIUS * ChoconesConfig.COMBAT_COLLISION_SCALE,
				p.damage,
				10.0,
				0.55
			)
		elif hit_wall_id >= 0:
			damage_wall_at(hit_position, p.collision_shape.radius, p.damage * p.wall_mult, p.vel.normalized())
		elif collider.is_in_group("terrain"):
			if not p.is_explosive and surface_damage != null:
				surface_damage.apply_impact(
					hit_position,
					p.surface_radius,
					p.surface_depth,
					p.surface_rim,
					ChoconesConfig.TERRAIN_REGEN_TIME
				)
		elif collider.has_method("damage_part"):
			collider.call("damage_part", p.damage, hit_position, p.vel.normalized(), p.owner_car)
		elif world_props != null:
			world_props.damage_at_point(hit_position, p.collision_shape.radius, p.damage, p.vel.normalized(), false, p.owner_car)
		if hit_wall_id >= 0:
			if p.pierce_left > 0 and not p.pierced_wall_ids.has(hit_wall_id):
				p.pierce_left -= 1
				p.pierced_wall_ids.append(hit_wall_id)
				for wall_data in _walls:
					var wall_node: Node3D = wall_data["node"]
					if is_instance_valid(wall_node) and int(wall_node.get_meta("wall_group_id", -1)) == hit_wall_id:
						p.ignored_rids.append(wall_node.get_rid())
				p.node.global_position = hit_position + p.vel.normalized() * p.collision_shape.radius * 1.1
				return true
		if p.is_explosive and not p.is_arcane:
			_spawn_explosion(hit_position, p.owner_car, p.explosion_radius, p.damage * p.explosion_damage_scale, 3.2, 0.2)

	if effects != null:
		var impact_color: Color = _weapon_mats[0].albedo_color
		if p.is_arcane:
			impact_color = Color("#a78bfa")
		elif p.is_elemental_orb:
			impact_color = p.ability_color
		effects.spawn_impact(hit_position + hit_normal * 0.05, impact_color)
		if NetworkManager.is_online and NetworkManager.is_server:
			NetworkManager.broadcast_impact(hit_position + hit_normal * 0.05, impact_color)
	_retire_projectile(p)
	return true

func get_weapon_muzzle_position(shooter: VehicleBody) -> Vector3:
	if shooter == null or not is_instance_valid(shooter):
		return Vector3.ZERO
	var forward: Vector3 = -shooter.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	return shooter.global_position + forward * 2.4 + Vector3(0.0, 0.95, 0.0)


func spawn_predicted_weapon_fire(shooter: VehicleBody, weapon_idx: int, aim_position: Vector3, sequence: int) -> void:
	var key: String = "%d:%d" % [shooter.network_peer_id, sequence]
	var previous_size: int = _projectiles.size()
	spawn_weapon_fire(shooter, weapon_idx, aim_position, sequence, true)
	var predicted: Array[Projectile] = []
	for i in range(previous_size, _projectiles.size()):
		predicted.append(_projectiles[i])
	_predicted_shots[key] = predicted


func reject_predicted_shot(sequence: int) -> void:
	var key: String = "%d:%d" % [NetworkManager.get_local_peer_id(), sequence]
	var predicted: Array = _predicted_shots.get(key, [])
	for projectile in predicted:
		if projectile is Projectile:
			_retire_projectile(projectile)
	_predicted_shots.erase(key)


func receive_authoritative_shot(owner_id: int, sequence: int, weapon_idx: int, origin: Vector3, direction: Vector3) -> void:
	if NetworkManager.is_server or weapon_idx < 0 or weapon_idx >= ChoconesConfig.WEAPONS.size():
		return
	var key: String = "%d:%d" % [owner_id, sequence]
	if _predicted_shots.has(key):
		var predicted: Array = _predicted_shots[key]
		var shooter: VehicleBody = _find_vehicle(owner_id)
		if shooter == null:
			return
		var weapon_config: Dictionary = ChoconesConfig.WEAPONS[weapon_idx]
		var spread: float = float(weapon_config.get("spread", 0.0))
		if weapon_idx == 1:
			spread += float(weapon_config.get("spread_growth", 0.0)) * shooter.gatling_heat / 4.0
		var spread_rng := RandomNumberGenerator.new()
		spread_rng.seed = int(sequence) * 7919 + owner_id * 104729
		var base_direction: Vector3 = direction.normalized()
		for i in predicted.size():
			var projectile = predicted[i]
			if projectile is Projectile and projectile.active and is_instance_valid(projectile.node):
				var pellet_direction: Vector3 = base_direction
				if spread > 0.0:
					pellet_direction = _spread_direction(base_direction, spread, spread_rng)
				projectile.node.global_position = origin
				projectile.step_start = origin
				projectile.step_motion = Vector3.ZERO
				projectile.vel = pellet_direction * float(weapon_config["speed"])
				projectile.node.look_at(origin + pellet_direction, Vector3.UP)
				projectile.visual_only = true
		_predicted_shots.erase(key)
		return
	var shooter: VehicleBody = _find_vehicle(owner_id)
	if shooter == null:
		return
	if audio != null:
		audio.play_weapon(weapon_idx)
	spawn_weapon_fire(shooter, weapon_idx, Vector3.INF, sequence, true, origin, direction)


func receive_authoritative_arcane(owner_id: int, sequence: int, origin: Vector3, direction: Vector3) -> void:
	if NetworkManager.is_server:
		return
	var key: String = "%d:%d" % [owner_id, sequence]
	if _predicted_shots.has(key):
		var predicted: Array = _predicted_shots[key]
		for projectile in predicted:
			if projectile is Projectile and projectile.active and is_instance_valid(projectile.node):
				projectile.node.global_position = origin
				projectile.step_start = origin
				projectile.step_motion = Vector3.ZERO
				projectile.vel = direction.normalized() * ChoconesConfig.ARCANE_SPEED
		_predicted_shots.erase(key)
		return
	var shooter: VehicleBody = _find_vehicle(owner_id)
	if shooter == null:
		return
	spawn_arcane_orb(shooter, sequence, true, origin, direction)
	if audio != null:
		audio.play_magic()


func spawn_elemental_orb(
		shooter: VehicleBody,
		aim_position: Vector3,
		visual_only: bool = false,
		origin_override: Vector3 = Vector3.INF,
		direction_override: Vector3 = Vector3.INF,
		lifetime: float = ChoconesConfig.ELEMENTAL_ORB_LIFETIME
) -> void:
	if shooter != null and (not is_instance_valid(shooter) or not shooter.alive):
		return
	var start_pos: Vector3 = origin_override
	var direction: Vector3
	if shooter != null and origin_override == Vector3.INF:
		start_pos = get_weapon_muzzle_position(shooter)
	if direction_override != Vector3.INF:
		direction = direction_override.normalized()
	elif shooter != null:
		direction = (aim_position - start_pos).normalized()
		if direction.length_squared() < 0.001:
			direction = -shooter.global_transform.basis.z
	else:
		return

	var projectile := Projectile.new()
	projectile.vel = direction * ChoconesConfig.ELEMENTAL_ORB_SPEED
	projectile.damage = ChoconesConfig.ELEMENTAL_ORB_DAMAGE * (
		shooter.ability_power if shooter != null else 1.0
	)
	projectile.owner_car = shooter
	projectile.owner_peer_id = shooter.network_peer_id if shooter != null else 0
	projectile.life = lifetime
	projectile.max_range = minf(
		ChoconesConfig.PROJECTILE_MAX_RANGE,
		ChoconesConfig.ELEMENTAL_ORB_SPEED * lifetime
	)
	projectile.collision_shape = SphereShape3D.new()
	projectile.collision_shape.radius = 0.48 * ChoconesConfig.COMBAT_COLLISION_SCALE
	projectile.is_explosive = true
	projectile.is_elemental_orb = true
	projectile.ability_color = Color("#38e8c6")
	projectile.explosion_radius = ChoconesConfig.ELEMENTAL_ORB_RADIUS
	projectile.explosion_damage_scale = 0.6
	projectile.knockback = 7.0
	projectile.visual_only = visual_only
	_create_projectile_area(
		projectile,
		_elemental_orb_mesh,
		_elemental_orb_material,
		start_pos,
		direction,
		Color("#38e8c6"),
		Vector3.ONE
	)
	_projectiles.append(projectile)
	if not visual_only and effects != null:
		effects.spawn_muzzle_flash(start_pos, direction, Color("#38e8c6"))


func _find_vehicle(peer_id: int) -> VehicleBody:
	for vehicle in vehicles_ref:
		if vehicle is VehicleBody and is_instance_valid(vehicle) and vehicle.network_peer_id == peer_id:
			return vehicle
	return null


func spawn_weapon_fire(
	shooter: VehicleBody,
	weapon_idx: int,
	aim_position: Vector3 = Vector3.INF,
	sequence: int = 0,
	visual_only: bool = false,
	origin_override: Vector3 = Vector3.INF,
	direction_override: Vector3 = Vector3.INF
) -> void:
	if shooter == null or not is_instance_valid(shooter) or not shooter.alive or weapon_idx < 0 or weapon_idx >= ChoconesConfig.WEAPONS.size():
		return
	var wcfg: Dictionary = ChoconesConfig.WEAPONS[weapon_idx]
	var fwd: Vector3 = -shooter.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var start_pos: Vector3 = get_weapon_muzzle_position(shooter)
	if origin_override != Vector3.INF:
		start_pos = origin_override
	if direction_override != Vector3.INF:
		fwd = direction_override.normalized()
	elif aim_position != Vector3.INF:
		var aim_delta: Vector3 = aim_position - start_pos
		if aim_delta.length_squared() > 0.001:
			fwd = aim_delta.normalized()
	var pellet_count: int = int(wcfg.get("pellets", 1))
	var base_spread: float = float(wcfg.get("spread", 0.0))
	if weapon_idx == 1:
		base_spread += float(wcfg.get("spread_growth", 0.0)) * shooter.gatling_heat / 4.0
	var spread_rng := RandomNumberGenerator.new()
	if sequence > 0:
		spread_rng.seed = int(sequence) * 7919 + shooter.network_peer_id * 104729
	else:
		spread_rng.randomize()
	for _pellet in pellet_count:
		var pellet_dir: Vector3 = fwd
		if base_spread > 0.0:
			pellet_dir = _spread_direction(fwd, base_spread, spread_rng)
		var p := Projectile.new()
		p.vel = pellet_dir * float(wcfg["speed"])
		p.damage = float(wcfg["damage"])
		p.owner_car = shooter
		p.owner_peer_id = shooter.network_peer_id
		p.shot_sequence = sequence
		p.weapon_index = weapon_idx
		p.visual_only = visual_only
		p.max_range = minf(float(wcfg["range"]), ChoconesConfig.PROJECTILE_MAX_RANGE)
		p.life = maxf(
			float(wcfg["range_life"]),
			p.max_range / maxf(p.vel.length(), 0.01) + 0.1
		)
		p.collision_shape = SphereShape3D.new()
		p.collision_shape.radius = (0.28 if weapon_idx == 4 else 0.18) * ChoconesConfig.COMBAT_COLLISION_SCALE
		p.wall_mult = float(wcfg.get("wall_mult", 1.0))
		p.pierce_left = int(wcfg.get("pierce_walls", 0))
		p.knockback = float(wcfg.get("knockback", 0.0))
		p.priority = int(wcfg.get("collision_priority", 1))
		p.is_explosive = bool(wcfg.get("explosive", false))
		p.explosion_radius = float(wcfg.get("explosion_radius", 2.8))
		p.explosion_damage_scale = float(wcfg.get("explosion_damage_scale", 0.35))
		p.surface_radius = float(wcfg.get("surface_radius", 1.8))
		p.surface_depth = float(wcfg.get("surface_depth", 0.1))
		p.surface_rim = float(wcfg.get("surface_rim", 0.03))
		_create_projectile_area(
			p,
			_rocket_mesh if weapon_idx == 4 else _bolt_mesh,
			_weapon_mats[weapon_idx],
			start_pos,
			pellet_dir,
			wcfg["color"],
			Vector3.ONE * ChoconesConfig.COMBAT_COLLISION_SCALE if weapon_idx == 4
			else Vector3(1.05, 1.05, 2.4) * ChoconesConfig.COMBAT_COLLISION_SCALE
		)
		_projectiles.append(p)
	if effects != null:
		effects.spawn_muzzle_flash(start_pos, fwd, wcfg["color"])


func _spread_direction(forward: Vector3, cone_angle: float, rng: RandomNumberGenerator) -> Vector3:
	var azimuth: float = rng.randf_range(0.0, TAU)
	var angle: float = sqrt(rng.randf()) * cone_angle
	var right: Vector3 = Vector3.UP.cross(forward).normalized()
	return (
		forward * cos(angle)
		+ right * sin(angle) * cos(azimuth)
		+ Vector3.UP * sin(angle) * sin(azimuth)
	).normalized()


func spawn_shockwave(pos: Vector3, color: Color, life: float, start_scale: float, end_scale: float) -> void:
	var mesh_instance := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	mesh_instance.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5
	mesh_instance.material_override = mat
	add_child(mesh_instance)
	mesh_instance.global_position = pos
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_effects_nodes.append({
		"node": mesh_instance,
		"life": life,
		"max_life": life,
		"start_scale": start_scale * ChoconesConfig.COMBAT_COLLISION_SCALE,
		"end_scale": end_scale * ChoconesConfig.COMBAT_COLLISION_SCALE,
	})


func spawn_ground_wave(pos: Vector3, color: Color, life: float, start_radius: float, end_radius: float) -> void:
	var mesh_instance := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.82
	ring.outer_radius = 1.0
	mesh_instance.mesh = ring
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color.r, color.g, color.b, 0.86)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 3.2
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)
	mesh_instance.global_position = pos + Vector3.UP * 0.12
	mesh_instance.scale = Vector3.ONE * start_radius * ChoconesConfig.COMBAT_COLLISION_SCALE
	_effects_nodes.append({
		"node": mesh_instance,
		"life": life,
		"max_life": life,
		"start_scale": start_radius * ChoconesConfig.COMBAT_COLLISION_SCALE,
		"end_scale": end_radius * ChoconesConfig.COMBAT_COLLISION_SCALE,
	})


func spawn_earth_wall(owner, behind: bool, target_pos: Vector3) -> void:
	if owner == null or not is_instance_valid(owner):
		return
	var fwd: Vector3 = -owner.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right: Vector3 = Vector3(fwd.z, 0.0, -fwd.x)
	var center: Vector3 = target_pos
	if behind:
		center = owner.global_position - fwd * 4.5
	elif not target_pos.is_finite():
		center = owner.global_position + fwd * 6.0
	if center.distance_to(owner.global_position) > ChoconesConfig.ABILITY_MAX_RANGE:
		center = owner.global_position + (center - owner.global_position).normalized() * ChoconesConfig.ABILITY_MAX_RANGE
	var existing_wall_groups: Array[int] = []
	for wall_data in _walls:
		if wall_data["owner"] == owner and not existing_wall_groups.has(int(wall_data["group_id"])):
			existing_wall_groups.append(int(wall_data["group_id"]))
	if existing_wall_groups.size() >= ChoconesConfig.MAX_WALLS_PER_OWNER:
		_remove_wall_group(existing_wall_groups[0])
	var wall_group_id: int = _next_wall_group_id
	_next_wall_group_id += 1
	for i in 6:
		var pos: Vector3 = center + right * (float(i) - 2.5) * 1.2 * ChoconesConfig.COMBAT_COLLISION_SCALE
		if owner.terrain != null and owner.terrain.data != null:
			var ground_height: float = owner.terrain.data.get_height(pos)
			if not is_nan(ground_height):
				pos.y = ground_height
		pos.y += 0.55 * ChoconesConfig.COMBAT_COLLISION_SCALE
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(1.0, 1.1, 0.32) * ChoconesConfig.COMBAT_COLLISION_SCALE
		shape.shape = box_shape
		wall.add_child(shape)
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 1.1, 0.32) * ChoconesConfig.COMBAT_COLLISION_SCALE
		mi.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#b45309")
		mat.roughness = 0.9
		mi.material_override = mat
		wall.add_child(mi)
		wall.add_to_group("combat_wall")
		wall.set_meta("wall_group_id", wall_group_id)
		add_child(wall)
		wall.global_position = pos
		wall.look_at_from_position(pos, pos + fwd, Vector3.UP)
		_walls.append({"node": wall, "owner": owner, "hp": ChoconesConfig.EARTH_WALL_HP, "life": ChoconesConfig.EARTH_WALL_DURATION, "group_id": wall_group_id})
	if NetworkManager.is_online and NetworkManager.is_server:
		NetworkManager.broadcast_wall(center, fwd, ChoconesConfig.EARTH_WALL_DURATION)


func spawn_network_wall(center: Vector3, direction: Vector3, lifetime: float) -> void:
	if NetworkManager.is_server:
		return
	var forward: Vector3 = direction.normalized()
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	var right: Vector3 = Vector3(forward.z, 0.0, -forward.x)
	var group_id: int = _next_wall_group_id
	_next_wall_group_id += 1
	for i in 6:
		var position: Vector3 = center + right * (float(i) - 2.5) * 1.2 * ChoconesConfig.COMBAT_COLLISION_SCALE
		if terrain != null and terrain.data != null:
			var ground_height: float = terrain.data.get_height(position)
			if not is_nan(ground_height):
				position.y = ground_height
		position.y += 0.55 * ChoconesConfig.COMBAT_COLLISION_SCALE
		var wall := StaticBody3D.new()
		wall.collision_layer = 0
		wall.collision_mask = 0
		var mesh_instance := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 1.1, 0.32) * ChoconesConfig.COMBAT_COLLISION_SCALE
		mesh_instance.mesh = box
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#b45309")
		material.roughness = 0.9
		mesh_instance.material_override = material
		wall.add_child(mesh_instance)
		wall.add_to_group("combat_wall")
		wall.set_meta("wall_group_id", group_id)
		add_child(wall)
		wall.look_at_from_position(position, position + forward, Vector3.UP)
		_walls.append({
			"node": wall,
			"owner": null,
			"hp": ChoconesConfig.EARTH_WALL_HP,
			"life": lifetime,
			"group_id": group_id,
		})


func spawn_network_deployable(kind: String, position: Vector3, velocity: Vector3, lifetime: float) -> void:
	if NetworkManager.is_server:
		return
	match kind:
		"mine":
			var mine := AbilitySystem.Mine.new()
			mine.visual_only = true
			mine.life = lifetime
			add_child(mine)
			mine.global_position = position
		"turret":
			var turret := AbilitySystem.Turret.new()
			turret.visual_only = true
			turret.effects = effects
			turret.life = lifetime
			add_child(turret)
			turret.global_position = position
		"decoy":
			var decoy := AbilitySystem.Decoy.new()
			decoy.visual_only = true
			decoy.effects = effects
			decoy.life = lifetime
			decoy.vel = velocity
			add_child(decoy)
			decoy.global_position = position
		"elemental_orb":
			spawn_elemental_orb(null, Vector3.INF, true, position, velocity.normalized(), lifetime)
		"holographic_bait":
			var bait := AbilitySystem.HolographicBait.new()
			bait.visual_only = true
			bait.effects = effects
			bait.life = lifetime
			add_child(bait)
			bait.global_position = position
		"gravity_trap":
			var trap := AbilitySystem.GravityTrap.new()
			trap.visual_only = true
			trap.life = lifetime
			add_child(trap)
			trap.global_position = position
		"seismic_wave":
			spawn_ground_wave(position, Color("#f59e0b"), lifetime, 0.45, ChoconesConfig.SEISMIC_WAVE_RADIUS)
		"ghost_boost":
			spawn_shockwave(position, Color("#67e8f9"), lifetime, 1.2, 0.22)


func remove_network_mines_near(position: Vector3, radius: float) -> void:
	if NetworkManager.is_server:
		return
	for child in get_children():
		if child.is_in_group("network_mine") and child.global_position.distance_to(position) <= radius + 1.0:
			child.queue_free()


func _remove_wall_group(group_id: int) -> void:
	for i in range(_walls.size()-1, -1, -1):
		var wall: Dictionary = _walls[i]
		if int(wall["group_id"]) != group_id:
			continue
		var node: Node3D = wall["node"]
		if is_instance_valid(node):
			node.queue_free()
		_walls.remove_at(i)


func damage_wall_at(pos: Vector3, radius: float, damage: float, _impulse: Vector3) -> void:
	for i in range(_walls.size()-1, -1, -1):
		var wall: Dictionary = _walls[i]
		var node: Node3D = wall["node"]
		if not is_instance_valid(node):
			_walls.remove_at(i)
			continue
		if node.global_position.distance_to(pos) <= radius:
			wall["hp"] = float(wall["hp"]) - damage
			if float(wall["hp"]) <= 0.0:
				node.queue_free()
				_walls.remove_at(i)


func spawn_arcane_orb(
	owner: VehicleBody,
	sequence: int = 0,
	visual_only: bool = false,
	origin_override: Vector3 = Vector3.INF,
	direction_override: Vector3 = Vector3.INF
) -> void:
	if owner == null or not is_instance_valid(owner):
		return
	var fwd: Vector3 = -owner.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	if direction_override != Vector3.INF:
		fwd = direction_override.normalized()
	else:
		var aim_delta: Vector3 = owner.get_aim_position() - (owner.global_position + fwd * 2.2 + Vector3(0.0, 1.0, 0.0))
		if aim_delta.length_squared() > 0.001:
			fwd = aim_delta.normalized()
	var start_pos: Vector3 = owner.global_position + fwd * 2.2 + Vector3(0.0, 1.0, 0.0)
	if origin_override != Vector3.INF:
		start_pos = origin_override
	var sphere := SphereMesh.new()
	sphere.radius = 0.38
	sphere.height = 0.76
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#a78bfa")
	mat.emission_enabled = true
	mat.emission = Color("#a78bfa")
	mat.emission_energy_multiplier = 3.0
	var p := Projectile.new()
	p.vel = fwd * ChoconesConfig.ARCANE_SPEED
	p.damage = ChoconesConfig.ARCANE_DAMAGE
	p.max_range = ChoconesConfig.PROJECTILE_MAX_RANGE
	p.life = p.max_range / maxf(p.vel.length(), 0.01) + 0.1
	p.owner_car = owner
	p.owner_peer_id = owner.network_peer_id
	p.shot_sequence = sequence
	p.visual_only = visual_only
	p.is_arcane = true
	p.is_explosive = true
	p.priority = 2
	p.knockback = 10.0
	p.collision_shape = SphereShape3D.new()
	p.collision_shape.radius = sphere.radius * ChoconesConfig.COMBAT_COLLISION_SCALE
	_create_projectile_area(
		p,
		sphere,
		mat,
		start_pos,
		fwd,
		Color("#a78bfa"),
		Vector3.ONE * ChoconesConfig.COMBAT_COLLISION_SCALE
	)
	_projectiles.append(p)
	if visual_only and sequence > 0:
		var key: String = "%d:%d" % [owner.network_peer_id, sequence]
		if _predicted_shots.has(key):
			_predicted_shots[key].append(p)
		else:
			var predicted: Array[Projectile] = [p]
			_predicted_shots[key] = predicted
	elif NetworkManager.is_online and NetworkManager.is_server:
		if sequence <= 0:
			sequence = NetworkManager.next_shot_sequence()
			p.shot_sequence = sequence
		NetworkManager.broadcast_arcane(owner.network_peer_id, sequence, start_pos, fwd)
	if effects != null:
		effects.spawn_muzzle_flash(p.node.global_position, fwd, Color("#a78bfa"))
