class_name AbilitySystem
extends RefCounted

## Modular 3-slot ability dispatcher. Balance data lives in ChoconesConfig.ABILITIES;
## timed physical states live on VehicleBody (status dictionary + multipliers).

class Turret extends Node3D:
	var owner_car = null
	var life: float = 10.0
	var fire_cd: float = 0.0
	var effects: EffectsManager = null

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
		if is_armed and owner_car != null and is_instance_valid(owner_car):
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
			return false
		v.ultimate_charge = 0.0
	else:
		if v.ability_cd[slot] > 0.0 or v.energy < float(d["cost"]):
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
			v.set_status("flames", 3.0)
		"fire":
			v.set_status("fire", 5.0)
		"ice":
			v.set_status("ice_master", 6.0)
			v.set_traction_mult(1.6)
			var ipos: Vector3 = v.global_position + fwd * 12.0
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
		"armour":
			v.set_status("armour", 8.0)
			v.set_mass_mult(2.0)
			v.set_speed_mult(0.85)
		"air":
			v.set_status("air", 5.0)
		"mine":
			var pos: Vector3 = v.global_position - fwd * 3.2
			await_area_mine(v, pos, effects, world_props, combat)
		"magnet":
			v.set_status("magnet", 3.0)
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
		audio.play_shield()
	if v.is_player:
		v.status_message.emit(d["name"], Color(d["color"]))
	return true


static func await_area_mine(v, pos: Vector3, effects: EffectsManager, world_props, combat) -> void:
	if effects != null:
		effects.spawn_spark(pos, 0.5, 5.0, Color("#a3e635"))
	area_hit(v, pos, 5.0, 26.0, 12.0, effects, world_props, combat)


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
		for other in v.vehicles_ref:
			if other == null or not is_instance_valid(other) or other == v or not other.alive:
				continue
			if other.is_player == v.is_player:
				continue
			if other.global_position.distance_to(v.global_position) <= ChoconesConfig.ABILITY_MAX_RANGE and _collision_distance(v.global_position, other.global_position) < 4.2 * ChoconesConfig.COMBAT_COLLISION_SCALE:
				other.apply_damage(14.0 * delta, other.global_position, v.is_player, v)
	if v.has_status("fire"):
		for other in v.vehicles_ref:
			if other == null or not is_instance_valid(other) or other == v or not other.alive:
				continue
			if other.is_player == v.is_player:
				continue
			if other.global_position.distance_to(v.global_position) <= ChoconesConfig.ABILITY_MAX_RANGE and _collision_distance(v.global_position, other.global_position) < 5.0 * ChoconesConfig.COMBAT_COLLISION_SCALE:
				other.apply_damage(10.0 * delta, other.global_position, v.is_player, v)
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
