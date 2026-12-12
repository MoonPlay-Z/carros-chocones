class_name AbilitySystem
extends RefCounted

## Modular 3-slot ability dispatcher. Balance data lives in ChoconesConfig.ABILITIES;
## timed physical states live on VehicleBody (status dictionary + multipliers).

class Mine extends Node3D:
	var owner_car: VehicleBody
	var vehicles_ref: Array = []
	var effects: EffectsManager
	var combat: CombatSystem
	var life: float = ChoconesConfig.MINE_LIFETIME
	var arm_timer: float = ChoconesConfig.MINE_ARM_DELAY
	var visual_only: bool = false
	var _detonated: bool = false

	func _ready() -> void:
		add_to_group("network_mine")
		var body := MeshInstance3D.new()
		var body_mesh := CylinderMesh.new()
		body_mesh.top_radius = 0.32
		body_mesh.bottom_radius = 0.42
		body_mesh.height = 0.22
		body.mesh = body_mesh
		var body_material := StandardMaterial3D.new()
		body_material.albedo_color = Color("#40511d")
		body_material.metallic = 0.58
		body_material.roughness = 0.34
		body_material.emission_enabled = true
		body_material.emission = Color("#a3e635")
		body_material.emission_energy_multiplier = 1.8
		body.material_override = body_material
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(body)

		var indicator := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.45
		ring.outer_radius = 0.53
		indicator.mesh = ring
		indicator.position.y = 0.08
		var ring_material := StandardMaterial3D.new()
		ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_material.albedo_color = Color("#bef264")
		ring_material.emission_enabled = true
		ring_material.emission = Color("#a3e635")
		ring_material.emission_energy_multiplier = 3.2
		indicator.material_override = ring_material
		indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(indicator)

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		if visual_only or _detonated:
			return
		if arm_timer > 0.0:
			arm_timer -= delta
			if arm_timer <= 0.0 and effects != null:
				effects.spawn_spark(global_position + Vector3.UP * 0.2, 0.35, 3.2, Color("#a3e635"))
			return
		if owner_car == null or not is_instance_valid(owner_car):
			return
		for other in vehicles_ref:
			if other == null or not is_instance_valid(other) or not other.alive or other == owner_car:
				continue
			if other.is_player == owner_car.is_player:
				continue
			if global_position.distance_to(other.global_position) <= ChoconesConfig.MINE_TRIGGER_RADIUS:
				_detonate()
				return

	func _detonate() -> void:
		_detonated = true
		if combat != null:
			combat.spawn_explosion(
				global_position,
				owner_car,
				ChoconesConfig.MINE_BLAST_RADIUS,
				ChoconesConfig.MINE_DAMAGE,
				16.0,
				0.4
			)
		queue_free()


class Turret extends Node3D:
	var owner_car = null
	var life: float = 10.0
	var fire_cd: float = 0.0
	var effects: EffectsManager = null
	var visual_only: bool = false

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.42
		sph.height = 0.84
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("#22d3ee")
		mat.emission_enabled = true
		mat.emission = Color("#22d3ee")
		mat.emission_energy_multiplier = 2.5
		mi.mesh = sph
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

	func _process(delta: float) -> void:
		rotate_y(delta * 3.0)
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		if visual_only:
			return
		fire_cd -= delta
		if fire_cd > 0.0 or owner_car == null or not is_instance_valid(owner_car):
			return
		var best = null
		var best_d: float = ChoconesConfig.ABILITY_MAX_RANGE
		for other in owner_car.vehicles_ref:
			if other == null or not is_instance_valid(other) or not other.alive or other == owner_car:
				continue
			if other.is_player == owner_car.is_player:
				continue
			var center_distance: float = global_position.distance_to(other.global_position)
			if center_distance > ChoconesConfig.ABILITY_MAX_RANGE:
				continue
			var target_radius: float = ChoconesConfig.VEHICLE_LENGTH * 0.5 * ChoconesConfig.COMBAT_COLLISION_SCALE
			var d: float = maxf(0.0, center_distance - target_radius)
			if d < best_d:
				best_d = d
				best = other
		if best == null:
			return
		fire_cd = 0.55
		best.apply_damage(4.0, best.global_position, owner_car.is_player, owner_car)
		best.set_status("slow", 1.2)
		if effects != null:
			effects.spawn_spark(best.global_position + Vector3(0.0, 0.8, 0.0), 0.3, 4.0, Color("#22d3ee"))


class Decoy extends Node3D:
	var vel: Vector3 = Vector3.ZERO
	var life: float = 2.6
	var owner_car = null
	var effects: EffectsManager = null
	var is_armed: bool = true
	var visual_only: bool = false

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.1, 0.7, 1.8)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.94, 0.67, 0.99, 0.65)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.emission_enabled = true
		mat.emission = Color("#f0abfc")
		mat.emission_energy_multiplier = 2.0
		mi.mesh = box
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

	func _process(delta: float) -> void:
		life -= delta
		global_position += vel * delta
		if effects != null and randf() < delta * 20.0:
			effects.spawn_smoke(global_position, 0.4, 0.8)
		if not visual_only and is_armed and owner_car != null and is_instance_valid(owner_car):
			for other in owner_car.vehicles_ref:
				if other == null or not is_instance_valid(other) or not other.alive or other == owner_car:
					continue
				if other.is_player == owner_car.is_player:
					continue
				var center_distance: float = global_position.distance_to(other.global_position)
				var target_radius: float = ChoconesConfig.VEHICLE_LENGTH * 0.5 * ChoconesConfig.COMBAT_COLLISION_SCALE
				var d: float = maxf(0.0, center_distance - target_radius)
				if d < 3.0 * ChoconesConfig.COMBAT_COLLISION_SCALE:
					is_armed = false
					other.set_status("confused", 2.0)
					if effects != null:
						effects.burst_smoke(global_position, 12, 1.0, 2.4)
					queue_free()
					return
		if life <= 0.0:
			if effects != null:
				effects.burst_smoke(global_position, 8, 0.8, 1.8)
			queue_free()


class FlamesEffect extends Node3D:
	var owner_car: VehicleBody

	func _ready() -> void:
		name = "FlamesVisual"
		for side in [-1.0, 1.0]:
			var particles := GPUParticles3D.new()
			particles.position = Vector3(side * 0.95, 0.55, 0.1)
			particles.amount = 36
			particles.lifetime = 0.42
			particles.explosiveness = 0.0
			particles.randomness = 0.28
			particles.local_coords = true
			particles.emitting = true
			particles.visibility_aabb = AABB(Vector3(-7.0, -3.0, -7.0), Vector3(14.0, 7.0, 14.0))

			var process_material := ParticleProcessMaterial.new()
			process_material.direction = Vector3(side, 0.12, 0.0)
			process_material.spread = 20.0
			process_material.initial_velocity_min = 8.0
			process_material.initial_velocity_max = 13.0
			process_material.gravity = Vector3(0.0, 1.4, 0.0)
			process_material.scale_min = 0.48
			process_material.scale_max = 0.9
			process_material.color_ramp = _make_flame_gradient()
			particles.process_material = process_material

			var flame_mesh := SphereMesh.new()
			flame_mesh.radius = 0.2
			flame_mesh.height = 0.4
			var flame_material := StandardMaterial3D.new()
			flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			flame_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			flame_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			flame_material.albedo_color = Color("#ff8b38")
			flame_material.emission_enabled = true
			flame_material.emission = Color("#ff5a1f")
			flame_material.emission_energy_multiplier = 3.8
			flame_mesh.material = flame_material
			particles.draw_pass_1 = flame_mesh
			add_child(particles)

	func _process(_delta: float) -> void:
		if owner_car == null or not is_instance_valid(owner_car) or not owner_car.alive or not owner_car.has_status("flames"):
			queue_free()

	func _make_flame_gradient() -> GradientTexture1D:
		var gradient := Gradient.new()
		gradient.set_color(0, Color("#fff5a8"))
		gradient.add_point(0.42, Color("#ff9a2f"))
		gradient.set_color(2, Color(0.85, 0.12, 0.015, 0.0))
		var texture := GradientTexture1D.new()
		texture.gradient = gradient
		return texture


class GravityTrap extends Node3D:
	var owner_car: VehicleBody
	var vehicles_ref: Array = []
	var life: float = ChoconesConfig.GRAVITY_TRAP_LIFETIME
	var visual_only: bool = false
	var _field: MeshInstance3D

	func _ready() -> void:
		add_to_group("network_gravity_trap")
		_field = MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.78
		ring.outer_radius = 0.92
		_field.mesh = ring
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.51, 0.53, 0.98, 0.68)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.emission_enabled = true
		material.emission = Color("#818cf8")
		material.emission_energy_multiplier = 2.8
		_field.material_override = material
		_field.scale = Vector3.ONE * ChoconesConfig.GRAVITY_TRAP_RADIUS
		_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_field)

		var core := MeshInstance3D.new()
		var core_mesh := SphereMesh.new()
		core_mesh.radius = 0.38
		core_mesh.height = 0.76
		core.mesh = core_mesh
		core.position.y = 0.5
		core.material_override = material
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(core)

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		if _field != null:
			_field.rotate_y(delta * 1.4)
		if visual_only:
			return
		for other in vehicles_ref:
			if other == null or not is_instance_valid(other) or not other.alive:
				continue
			if owner_car != null and is_instance_valid(owner_car) and other.is_player == owner_car.is_player:
				continue
			if other.global_position.distance_to(global_position) > ChoconesConfig.GRAVITY_TRAP_RADIUS:
				continue
			var pull: Vector3 = global_position - other.global_position
			pull.y = 0.0
			if pull.length_squared() > 0.01:
				other.linear_velocity += pull.normalized() * 12.0 * delta
			other.set_status("slow", 0.2)


class HolographicBait extends Node3D:
	var owner_car: VehicleBody
	var vehicles_ref: Array = []
	var effects: EffectsManager
	var life: float = ChoconesConfig.HOLOGRAM_LIFETIME
	var visual_only: bool = false
	var _affected_ids: Dictionary = {}

	func _ready() -> void:
		add_to_group("network_holographic_bait")
		var marker := MeshInstance3D.new()
		var marker_mesh := PrismMesh.new()
		marker_mesh.size = Vector3(1.25, 1.8, 1.25)
		marker.mesh = marker_mesh
		marker.position.y = 1.0
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.91, 0.47, 0.98, 0.48)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.emission_enabled = true
		material.emission = Color("#e879f9")
		material.emission_energy_multiplier = 2.6
		marker.material_override = material
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(marker)

		var ring := MeshInstance3D.new()
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.65
		ring_mesh.outer_radius = 0.78
		ring.mesh = ring_mesh
		ring.position.y = 0.1
		ring.material_override = material
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			if effects != null and not visual_only:
				effects.burst_smoke(global_position, 10, 0.8, 2.0)
			queue_free()
			return
		rotate_y(delta * 0.8)
		if visual_only:
			return
		for other in vehicles_ref:
			if other == null or not is_instance_valid(other) or not other.alive:
				continue
			if owner_car != null and is_instance_valid(owner_car) and other.is_player == owner_car.is_player:
				continue
			var other_id: int = other.get_instance_id()
			if _affected_ids.has(other_id):
				continue
			if other.global_position.distance_to(global_position) > ChoconesConfig.HOLOGRAM_RADIUS:
				continue
			_affected_ids[other_id] = true
			other.set_status("confused", 1.8)
			other.set_status("slow", 0.7)
			if effects != null:
				effects.spawn_spark(other.global_position + Vector3.UP, 0.35, 4.5, Color("#e879f9"))


static func data(ability_id: String) -> Dictionary:
	for a in ChoconesConfig.ABILITIES:
		if a["id"] == ability_id:
			return a
	return {}


static func find_target(v, max_dist: float, use_mouse_aim: bool = false):
	max_dist = minf(max_dist, ChoconesConfig.ABILITY_MAX_RANGE)
	var aim_origin: Vector3 = v.global_position
	var aim_dir: Vector3 = -v.global_transform.basis.z
	if use_mouse_aim and v.has_mouse_aim:
		aim_dir = (v.aim_world_pos - aim_origin).normalized()
	aim_dir.y = 0.0
	aim_dir = aim_dir.normalized()
	var best = null
	var best_score: float = INF
	for other in v.vehicles_ref:
		if other == null or not is_instance_valid(other) or other == v or not other.alive:
			continue
		if other.is_player == v.is_player:
			continue
		var to: Vector3 = other.global_position - aim_origin
		var center_distance: float = to.length()
		if center_distance > max_dist or center_distance < 0.01:
			continue
		var d: float = _collision_distance(aim_origin, other.global_position)
		var dot: float = to.normalized().dot(aim_dir)
		if dot < -0.25:
			continue
		var score: float = d * (1.0 - 0.55 * maxf(0.0, dot))
		if score < best_score:
			best_score = score
			best = other
	return best


static func _collision_distance(origin: Vector3, target: Vector3) -> float:
	var target_radius: float = ChoconesConfig.VEHICLE_LENGTH * 0.5 * ChoconesConfig.COMBAT_COLLISION_SCALE
	return maxf(0.0, origin.distance_to(target) - target_radius)


static func area_hit(v, pos: Vector3, radius: float, dmg: float, push: float, effects: EffectsManager, world_props, combat) -> void:
	var offset: Vector3 = pos - v.global_position
	if offset.length() > ChoconesConfig.ABILITY_MAX_RANGE:
		pos = v.global_position + offset.normalized() * ChoconesConfig.ABILITY_MAX_RANGE
	var scaled_radius: float = minf(radius * ChoconesConfig.COMBAT_COLLISION_SCALE, ChoconesConfig.ABILITY_MAX_RANGE)
	if combat != null:
		combat.spawn_shockwave(pos + Vector3(0.0, 0.35, 0.0), Color(1.0, 0.55, 0.2), 0.7, 1.1, 0.4)
	if world_props != null:
		world_props.damage_at_point(pos, scaled_radius, dmg, Vector3.UP, false, v)
	if combat != null:
		combat.damage_wall_at(pos, scaled_radius, dmg, Vector3.UP)
	var lift_target: Variant = null
	var lift_d: float = INF
	for other in v.vehicles_ref:
		if other == null or not is_instance_valid(other) or other == v or not other.alive:
			continue
		if other.global_position.distance_to(v.global_position) > ChoconesConfig.ABILITY_MAX_RANGE:
			continue
		var d: float = _collision_distance(pos, other.global_position)
		if d > scaled_radius:
			continue
		if d < lift_d:
			lift_d = d
			lift_target = other
		var falloff: float = clampf(1.0 - d / maxf(scaled_radius, 0.01), 0.2, 1.0)
		other.apply_damage(dmg * falloff, other.global_position, v.is_player, v)
		var dir: Vector3 = other.global_position - pos
		dir.y = 0.0
		if dir.length_squared() < 0.01:
			dir = Vector3.FORWARD
		if not other.has_status("armour"):
			other.linear_velocity += dir.normalized() * push * falloff
			other.set_status("stun", 0.45 * falloff)
	if lift_target != null and is_instance_valid(lift_target):
		lift_target.linear_velocity.y += 20.0


static func seismic_wave(v, pos: Vector3, radius: float, damage: float, push: float, effects: EffectsManager, world_props, combat) -> void:
	if combat != null:
		combat.spawn_ground_wave(pos, Color("#f59e0b"), 0.75, 0.45, radius)
		combat.spawn_shockwave(pos + Vector3.UP * 0.3, Color("#f59e0b"), 0.42, 0.7, 0.25)
	if world_props != null:
		world_props.damage_at_point(pos, radius, damage, Vector3.UP, false, v)
	if combat != null:
		combat.damage_wall_at(pos, radius, damage, Vector3.UP)
	for other in v.vehicles_ref:
		if other == null or not is_instance_valid(other) or other == v or not other.alive:
			continue
		if other.is_player == v.is_player:
			continue
		var distance: float = _collision_distance(pos, other.global_position)
		if distance > radius:
			continue
		var falloff: float = clampf(1.0 - distance / maxf(radius, 0.01), 0.25, 1.0)
		other.apply_damage(damage * falloff, other.global_position, v.is_player, v)
		other.set_status("stun", 0.35 * falloff)
		var direction: Vector3 = other.global_position - pos
		direction.y = 0.0
		if direction.length_squared() > 0.01 and not other.has_status("armour"):
			other.linear_velocity += direction.normalized() * push * falloff
			other.linear_velocity.y += 2.5 * falloff
		if effects != null:
			effects.spawn_spark(other.global_position + Vector3.UP * 0.65, 0.28, 4.0, Color("#f59e0b"))


static func _show_ability_feedback(v, position: Vector3, color: Color, radius: float) -> void:
	if v.combat != null:
		v.combat.spawn_shockwave(position, color, 0.55, radius, 0.2)
	if v.effects != null:
		v.effects.spawn_impact(position, color)
	if NetworkManager.is_online and NetworkManager.is_server:
		NetworkManager.broadcast_impact(position, color)


static func _ensure_flames_visual(v) -> void:
	if v.get_node_or_null("FlamesVisual") != null:
		return
	var flame_effect := FlamesEffect.new()
	flame_effect.owner_car = v
	v.add_child(flame_effect)


static func use(v, slot: int, combat, effects: EffectsManager, audio, world_props) -> bool:
	if v == null or not is_instance_valid(v) or not v.alive or slot < 0 or slot > 2:
		return false
	if slot >= v.ability_ids.size():
		return false
	var ability_id: String = v.ability_ids[slot]
	var d: Dictionary = data(ability_id)
	if d.is_empty():
		return false
	var prev_ult: float = v.ultimate_charge
	var prev_energy: float = v.energy
	var prev_cd: float = v.ability_cd[slot]
	if slot == 2:
		if v.ultimate_charge < ChoconesConfig.ULTIMATE_CHARGE_MIN:
			if v.is_player:
				v.status_message.emit(
					"CARGA INSUFICIENTE (%d/%d%%)" % [
						int(v.ultimate_charge),
						int(ChoconesConfig.ULTIMATE_CHARGE_MIN)
					],
					Color("#fbbf24")
				)
			return false
		v.ultimate_charge = 0.0
	else:
		if v.ability_cd[slot] > 0.0:
			if v.is_player:
				v.status_message.emit("HABILIDAD EN RECARGA: %.1f s" % v.ability_cd[slot], Color("#fbbf24"))
			return false
		if v.energy < float(d["cost"]):
			if v.is_player:
				v.status_message.emit("ENERGÍA INSUFICIENTE", Color("#fbbf24"))
			return false
		v.energy -= float(d["cost"])
		v.ability_cd[slot] = float(d["cd"]) * v.cd_multiplier

	var fwd: Vector3 = -v.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var kind: String = d["kind"]
	match kind:
		"plasma":
			if not v.try_fire_weapon():
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			return true
		"ram":
			v.set_status("ram", 1.5)
			v.set_speed_mult(1.4)
			v.linear_velocity += fwd * 7.0
		"harpoon":
			var target = find_target(v, 34.0, true)
			if target == null:
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			var mid: Vector3 = (v.global_position + target.global_position) * 0.5
			v.linear_velocity += (mid - v.global_position).normalized() * 17.0
			target.linear_velocity += (mid - target.global_position).normalized() * 17.0
			if effects != null:
				effects.spawn_spark(mid, 0.6, 6.0, Color("#94a3b8"))
		"flames":
			v.set_status("flames", ChoconesConfig.FLAMES_DURATION)
			_ensure_flames_visual(v)
			_show_ability_feedback(v, v.global_position + Vector3.UP * 0.45, Color("#fb5a24"), 2.8)
			if effects != null:
				effects.burst_sparks(v.global_position + Vector3.UP * 0.6, 18, 0.5, 6.0, Color("#ff8b38"))
		"fire":
			v.set_status("fire", 5.0)
			_show_ability_feedback(v, v.global_position + Vector3.UP * 0.4, Color("#fb5a24"), 3.0)
		"ice":
			v.set_status("ice_master", 6.0)
			v.set_traction_mult(1.6)
			var ipos: Vector3 = v.global_position + fwd * 12.0
			_show_ability_feedback(v, ipos, Color("#67d8ff"), 5.0)
			for other in v.vehicles_ref:
				if other == null or not is_instance_valid(other) or other == v or not other.alive:
					continue
				if other.is_player == v.is_player:
					continue
				if other.global_position.distance_to(v.global_position) > ChoconesConfig.ABILITY_MAX_RANGE:
					continue
				if _collision_distance(ipos, other.global_position) < 18.0 * ChoconesConfig.COMBAT_COLLISION_SCALE:
					other.set_status("ice", 4.0)
					other.set_traction_mult(0.15)
					if effects != null:
						effects.spawn_spark(other.global_position + Vector3.UP * 0.8, 0.45, 5.0, Color("#67d8ff"))
		"armour":
			v.set_status("armour", 8.0)
			v.set_mass_mult(2.0)
			v.set_speed_mult(0.85)
		"air":
			v.set_status("air", 5.0)
		"seismic_wave":
			var wave_position: Vector3 = v.global_position + fwd * 3.0
			seismic_wave(
				v,
				wave_position,
				ChoconesConfig.SEISMIC_WAVE_RADIUS,
				ChoconesConfig.SEISMIC_WAVE_DAMAGE * v.ability_power,
				ChoconesConfig.SEISMIC_WAVE_PUSH,
				effects,
				world_props,
				combat
			)
			if NetworkManager.is_online and NetworkManager.is_server:
				NetworkManager.broadcast_deployable("seismic_wave", wave_position, fwd, 0.75)
		"ghost_boost":
			v.set_status("ghost_dash", ChoconesConfig.GHOST_BOOST_DURATION)
			v.linear_velocity += fwd * ChoconesConfig.GHOST_BOOST_SPEED
			if combat != null:
				combat.spawn_shockwave(v.global_position, Color("#67e8f9"), 0.55, 1.2, 0.22)
			if effects != null:
				effects.burst_sparks(v.global_position - fwd * 1.5 + Vector3.UP * 0.55, 14, 0.45, 7.0, Color("#67e8f9"))
			if NetworkManager.is_online and NetworkManager.is_server:
				NetworkManager.broadcast_deployable("ghost_boost", v.global_position, fwd, ChoconesConfig.GHOST_BOOST_DURATION)
		"mine":
			if combat == null:
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			var mine := Mine.new()
			mine.owner_car = v
			mine.vehicles_ref = v.vehicles_ref
			mine.effects = effects
			mine.combat = combat
			combat.add_child(mine)
			mine.global_position = v.global_position - fwd * 3.2 + Vector3.UP * 0.18
			if v.terrain != null and v.terrain.data != null:
				var ground_height: float = v.terrain.data.get_height(mine.global_position)
				if not is_nan(ground_height):
					mine.global_position.y = ground_height + 0.18
			if NetworkManager.is_online and NetworkManager.is_server:
				NetworkManager.broadcast_deployable("mine", mine.global_position, Vector3.ZERO, mine.life)
		"elemental_orb":
			if combat == null:
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			var aim_position: Vector3 = v.get_aim_position()
			var origin: Vector3 = combat.get_weapon_muzzle_position(v)
			var direction: Vector3 = aim_position - origin
			if direction.length_squared() < 0.01:
				direction = fwd
			direction = direction.normalized()
			combat.spawn_elemental_orb(v, aim_position)
			if NetworkManager.is_online and NetworkManager.is_server:
				NetworkManager.broadcast_deployable(
					"elemental_orb",
					origin,
					direction * ChoconesConfig.ELEMENTAL_ORB_SPEED,
					ChoconesConfig.ELEMENTAL_ORB_LIFETIME
				)
		"magnet":
			v.set_status("magnet", 3.0)
			_show_ability_feedback(v, v.global_position + Vector3.UP * 0.35, Color("#38bdf8"), 4.0)
		"absorb":
			if not v.try_activate_shield():
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			v.set_status("absorb", 5.0)
			v.absorb_hits = 2
		"thorns":
			v.set_status("thorns", 4.0)
		"mirror":
			v.set_status("mirror", 4.0)
		"wall":
			if not v.try_raise_earth_wall(false):
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
		"ramp":
			v.linear_velocity += fwd * 9.0
			v.linear_velocity.y += 13.0
			if combat != null:
				combat.spawn_shockwave(v.global_position, Color("#facc15"), 0.5, 1.1, 0.3)
		"turret":
			if combat == null:
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			var t := Turret.new()
			t.owner_car = v
			t.effects = effects
			combat.add_child(t)
			t.global_position = v.global_position + Vector3(0.0, 1.8, 0.0)
			if NetworkManager.is_online and NetworkManager.is_server:
				NetworkManager.broadcast_deployable("turret", t.global_position, Vector3.ZERO, t.life)
		"decoys":
			if combat == null:
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			for i in 2:
				var dc := Decoy.new()
				dc.owner_car = v
				dc.effects = effects
				dc.vel = fwd * 18.0 + Vector3((i * 2 - 1) * 1.5, 0.0, 0.0)
				combat.add_child(dc)
				dc.global_position = v.global_position + Vector3(i * 1.8 - 0.9, 0.6, 0.0)
				if NetworkManager.is_online and NetworkManager.is_server:
					NetworkManager.broadcast_deployable("decoy", dc.global_position, dc.vel, dc.life)
		"holographic_bait":
			if combat == null:
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			var bait := HolographicBait.new()
			bait.owner_car = v
			bait.vehicles_ref = v.vehicles_ref
			bait.effects = effects
			combat.add_child(bait)
			bait.global_position = v.global_position + fwd * 4.5
			if NetworkManager.is_online and NetworkManager.is_server:
				NetworkManager.broadcast_deployable("holographic_bait", bait.global_position, Vector3.ZERO, bait.life)
		"gravity_trap":
			if combat == null:
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			var trap := GravityTrap.new()
			trap.owner_car = v
			trap.vehicles_ref = v.vehicles_ref
			combat.add_child(trap)
			trap.global_position = v.global_position + fwd * 5.5
			if v.terrain != null and v.terrain.data != null:
				var trap_height: float = v.terrain.data.get_height(trap.global_position)
				if not is_nan(trap_height):
					trap.global_position.y = trap_height + 0.12
			if NetworkManager.is_online and NetworkManager.is_server:
				NetworkManager.broadcast_deployable("gravity_trap", trap.global_position, Vector3.ZERO, trap.life)
		"fire_comet":
			v.set_status("comet", 8.0)
			v.set_speed_mult(1.4)
		"ice_wave":
			v.set_status("ice_master", 6.0)
			v.set_traction_mult(1.6)
			var pos: Vector3 = v.global_position + fwd * 12.0
			for other in v.vehicles_ref:
				if other == null or not is_instance_valid(other) or other == v or not other.alive:
					continue
				if other.global_position.distance_to(v.global_position) > ChoconesConfig.ABILITY_MAX_RANGE:
					continue
				if _collision_distance(pos, other.global_position) < 18.0 * ChoconesConfig.COMBAT_COLLISION_SCALE:
					other.set_status("ice", 4.0)
					other.set_traction_mult(0.18)
			area_hit(v, pos, 14.0, 8.0, 10.0, effects, world_props, combat)
		"tectonic":
			var pos: Vector3 = v.global_position + fwd * 9.0
			for i in 5:
				var pp: Vector3 = pos + fwd * float(i) * 3.0
				area_hit(v, pp, 4.5, 16.0, 16.0, effects, world_props, combat)
			if combat != null:
				combat.spawn_earth_wall(v, false, pos)
		"tornado":
			v.set_status("tornado", 8.0)
			v.vortex_pos = v.global_position + fwd * 10.0
		"blink":
			v.global_position += fwd * 10.0 + Vector3(0.0, 0.4, 0.0)
			if combat != null:
				combat.spawn_shockwave(v.global_position, Color("#a78bfa"), 0.5, 1.1, 0.3)
		"inverse_gravity":
			var pos: Vector3 = v.global_position + fwd * 8.0
			for other in v.vehicles_ref:
				if other == null or not is_instance_valid(other) or other == v or not other.alive:
					continue
				if other.is_player == v.is_player:
					continue
				if other.global_position.distance_to(v.global_position) > ChoconesConfig.ABILITY_MAX_RANGE:
					continue
				if _collision_distance(pos, other.global_position) < 11.0 * ChoconesConfig.COMBAT_COLLISION_SCALE:
					other.set_status("float", 2.0)
		"shrink":
			var target = find_target(v, 32.0, true)
			if target == null:
				v.ultimate_charge = prev_ult
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			target.set_status("shrink", 6.0)
			target.set_mass_mult(0.5)
			target.scale = Vector3(0.62, 0.62, 0.62)
		"swap":
			var target = find_target(v, 42.0, true)
			if target == null:
				v.ultimate_charge = prev_ult
				v.energy = prev_energy
				v.ability_cd[slot] = prev_cd
				return false
			var p1: Vector3 = v.global_position
			v.global_position = target.global_position
			target.global_position = p1
			if combat != null:
				combat.spawn_shockwave(p1, Color("#818cf8"), 0.6, 1.1, 0.35)
				combat.spawn_shockwave(v.global_position, Color("#818cf8"), 0.6, 1.1, 0.35)
		_:
			v.ultimate_charge = prev_ult
			v.energy = prev_energy
			v.ability_cd[slot] = prev_cd
			return false

	if audio != null:
		if kind == "elemental_orb":
			audio.play_magic()
		else:
			audio.play_shield()
	if v.is_player:
		v.status_message.emit(d["name"], Color(d["color"]))
	return true


static func update(v, delta: float, effects: EffectsManager) -> void:
	if v == null or not is_instance_valid(v) or not v.alive:
		return
	for key in v.status.keys():
		var t: float = float(v.status[key]) - delta
		if t <= 0.0:
			v.status.erase(key)
			_on_status_end(v, key)
		else:
			v.status[key] = t

	if v.has_status("magnet"):
		for other in v.vehicles_ref:
			if other == null or not is_instance_valid(other) or other == v or not other.alive:
				continue
			if other.is_player == v.is_player:
				continue
			var center_distance: float = v.global_position.distance_to(other.global_position)
			var d: float = _collision_distance(v.global_position, other.global_position)
			if center_distance <= ChoconesConfig.ABILITY_MAX_RANGE and d < 7.5 * ChoconesConfig.COMBAT_COLLISION_SCALE and center_distance > 0.1:
				var dir: Vector3 = (other.global_position - v.global_position).normalized()
				other.linear_velocity += dir * 34.0 * delta
				if effects != null and randf() < delta * 8.0:
					effects.spawn_spark(v.global_position.lerp(other.global_position, 0.5), 0.25, 4.0, Color("#38bdf8"))
	elif v.has_status("tornado"):
		var vortex_range: float = minf(
			18.0 * ChoconesConfig.COMBAT_COLLISION_SCALE,
			maxf(0.0, ChoconesConfig.ABILITY_MAX_RANGE - v.global_position.distance_to(v.vortex_pos))
		)
		for other in v.vehicles_ref:
			if other == null or not is_instance_valid(other) or other == v or not other.alive:
				continue
			var center_distance: float = other.global_position.distance_to(v.vortex_pos)
			var d: float = _collision_distance(v.vortex_pos, other.global_position)
			if other.global_position.distance_to(v.global_position) <= ChoconesConfig.ABILITY_MAX_RANGE and d < vortex_range and center_distance > 0.5:
				var dir: Vector3 = (v.vortex_pos - other.global_position).normalized()
				var tangent: Vector3 = Vector3(-dir.z, 0.0, dir.x)
				other.linear_velocity += (dir * 12.0 + tangent * 18.0) * delta
	if v.has_status("flames"):
		_ensure_flames_visual(v)
		for other in v.vehicles_ref:
			if other == null or not is_instance_valid(other) or other == v or not other.alive:
				continue
			if other.is_player == v.is_player:
				continue
			if other.global_position.distance_to(v.global_position) <= ChoconesConfig.ABILITY_MAX_RANGE and _collision_distance(v.global_position, other.global_position) < ChoconesConfig.FLAMES_DAMAGE_RADIUS * ChoconesConfig.COMBAT_COLLISION_SCALE:
				other.apply_damage(ChoconesConfig.FLAMES_DAMAGE_PER_SECOND * v.ability_power * delta, other.global_position, v.is_player, v)
		if effects != null and randf() < delta * 12.0:
			effects.spawn_spark(v.global_position - v.global_transform.basis.z * 1.6 + Vector3.UP * 0.55, 0.36, 4.2, Color("#fb923c"))
	else:
		var flame_visual: Node = v.get_node_or_null("FlamesVisual")
		if flame_visual != null:
			flame_visual.queue_free()
	if v.has_status("fire"):
		for other in v.vehicles_ref:
			if other == null or not is_instance_valid(other) or other == v or not other.alive:
				continue
			if other.is_player == v.is_player:
				continue
			if other.global_position.distance_to(v.global_position) <= ChoconesConfig.ABILITY_MAX_RANGE and _collision_distance(v.global_position, other.global_position) < 5.0 * ChoconesConfig.COMBAT_COLLISION_SCALE:
				other.apply_damage(10.0 * delta, other.global_position, v.is_player, v)
		if effects != null and randf() < delta * 12.0:
			effects.spawn_spark(v.global_position - v.global_transform.basis.z * 1.5 + Vector3.UP * 0.5, 0.42, 4.8, Color("#fb5a24"))
	if v.has_status("ice") and effects != null and randf() < delta * 6.0:
		effects.spawn_spark(v.global_position + Vector3.UP * 0.75, 0.3, 3.5, Color("#67d8ff"))
	if v.has_status("air"):
		for other in v.vehicles_ref:
			if other == null or not is_instance_valid(other) or other == v or not other.alive:
				continue
			if other.is_player == v.is_player:
				continue
			var center_distance: float = v.global_position.distance_to(other.global_position)
			var ad: float = _collision_distance(v.global_position, other.global_position)
			if center_distance <= ChoconesConfig.ABILITY_MAX_RANGE and ad < 18.0 * ChoconesConfig.COMBAT_COLLISION_SCALE and center_distance > 0.5:
				var to: Vector3 = other.global_position - v.global_position
				var tan: Vector3 = Vector3(to.z, 0.0, -to.x)
				if tan.length_squared() < 0.01:
					tan = Vector3(1.0, 0.0, 0.0)
				other.linear_velocity += tan.normalized() * 10.0 * delta
	if v.has_status("comet") and effects != null and randf() < delta * 30.0:
		effects.spawn_spark(v.global_position + Vector3(0.0, 0.6, 0.0), 0.35, 4.0, Color("#ef4444"))


static func _on_status_end(v, key: String) -> void:
	match key:
		"ram":
			v.set_speed_mult(1.0)
		"comet":
			v.set_speed_mult(1.0)
		"shrink":
			v.set_mass_mult(1.0)
			v.scale = Vector3.ONE
		"armour":
			v.set_mass_mult(1.0)
			v.set_speed_mult(1.0)
		"ice":
			v.set_traction_mult(1.0)
		"ice_master":
			v.set_traction_mult(1.0)
		"absorb":
			if v.absorb_hits <= 0:
				v.absorb_hits = 0
