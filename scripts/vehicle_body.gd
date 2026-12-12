class_name VehicleBody
extends RigidBody3D

## Open-world vehicle physics, terrain slope alignment, animated 3D wheels/lights/suspension,
## detachable modular parts, ammo/reload, healing channel, force-field shield, and AI combat.

signal vehicle_damaged(vehicle: VehicleBody, amount: float, world_pos: Vector3)
signal vehicle_destroyed(vehicle: VehicleBody, by_player: bool, world_pos: Vector3)
signal vehicle_collision(a: VehicleBody, b: Node3D, contact_pos: Vector3, closing_speed: float)
signal status_message(text: String, color: Color)

class VehiclePart:
	var name: String
	var local_pos: Vector3
	var size: Vector3
	var hp: float
	var max_hp: float
	var base_color: Color
	var hidden: bool
	var wheel: bool
	var structural: bool
	var broken: bool = false
	var mesh_node: Node3D = null
	var spin_node: Node3D = null
	var mat: StandardMaterial3D = null

	func _init(def: Dictionary, body_color: Color, toughness: float, layout: Dictionary) -> void:
		name = def["n"]
		size = def["size"]
		max_hp = float(def["hp"]) * toughness
		hp = max_hp
		hidden = bool(def["hidden"])
		wheel = bool(def["wheel"])
		structural = bool(def["structural"])
		var c: Color = def["col"]
		base_color = body_color if c.r < 0.0 else c

		var wx: float = float(layout["wx"])
		var wfz: float = float(layout["wfz"])
		var wrz: float = float(layout["wrz"])
		var wy: float = float(layout["wy"])
		var wr: float = float(layout["wr"])
		var roof_y: float = float(layout["roof_y"])
		var hood_y: float = float(layout["hood_y"])
		var hl: Vector3 = layout["hl"]
		var tl: Vector3 = layout["tl"]

		match name:
			"Rueda FI":
				local_pos = Vector3(-wx, wy, wfz)
				size = Vector3(0.28, wr * 2.0, wr * 2.0)
			"Rueda FD":
				local_pos = Vector3(wx, wy, wfz)
				size = Vector3(0.28, wr * 2.0, wr * 2.0)
			"Rueda TI":
				local_pos = Vector3(-wx, wy, wrz)
				size = Vector3(0.28, wr * 2.0, wr * 2.0)
			"Rueda TD":
				local_pos = Vector3(wx, wy, wrz)
				size = Vector3(0.28, wr * 2.0, wr * 2.0)
			"Parachoques":
				local_pos = Vector3(0.0, wy + 0.14, hl.z - 0.04)
				size = Vector3(wx * 1.8, 0.22, 0.20)
			"Capó":
				local_pos = Vector3(0.0, hood_y + 0.06, hl.z * 0.68)
				size = Vector3(wx * 1.15, 0.10, absf(hl.z) * 0.42)
			"Puerta Izq":
				local_pos = Vector3(-wx + 0.02, hood_y - 0.05, 0.0)
				size = Vector3(0.12, 0.34, maxf(1.0, absf(wrz - wfz) * 0.62))
			"Puerta Der":
				local_pos = Vector3(wx - 0.02, hood_y - 0.05, 0.0)
				size = Vector3(0.12, 0.34, maxf(1.0, absf(wrz - wfz) * 0.62))
			"Techo":
				local_pos = Vector3(0.0, roof_y + 0.05, 0.15)
				size = Vector3(wx * 1.1, 0.10, maxf(0.8, absf(wrz - wfz) * 0.45))
			"Maletero":
				local_pos = Vector3(0.0, tl.y + 0.10, tl.z - 0.04)
				size = Vector3(wx * 1.45, 0.14, 0.30)
			_:
				local_pos = def["pos"]

static var _model_cache: Dictionary = {}
static var _shield_shader: Shader = null

var is_player: bool = false
var networked: bool = false
var network_peer_id: int = 0
var _pending_network_shot_sequence: int = 0
var _predicted_fire_snapshots: Dictionary = {}
var model_index: int = 0
var character_index: int = 0
var base_color: Color = Color("#ff4a37")
var toughness: float = 1.0
var max_speed: float = 23.0
var ai_power: float = 20.0

var max_health: float = 200.0
var health: float = 200.0
var health_pct: float = 100.0
var alive: bool = true

var engine_on: bool = true
var stall_clock: float = 0.0
var in_water: bool = false
var in_hole: bool = false
var tc_enabled: bool = true
var drift_assist: bool = true
var tc_active: bool = false
var drifting: bool = false
var boosting: bool = false
var steer_angle: float = 0.0
var slip_speed: float = 0.0

# 4 Weapons & Per-weapon Ammo / Reload ([1] + Tab/Z/Wheel + R)
var active_weapon: int = 0
var weapon_ammo: Array[int] = []
var reload_timer: float = 0.0
var reload_duration: float = 1.8
var weather_traction: float = 1.0
var gatling_heat: float = 0.0
var gatling_lockout: float = 0.0
var _gatling_activity_timer: float = 0.0
var railgun_charge: float = 0.0
var fire_held: bool = false
var surface_id: String = ""
var _lava_damage_clock: float = 0.0

# Healing system ([5] or F)
var heal_timer: float = 0.0
var cd_heal: float = 0.0
var _heal_rate: float = 0.0

# Combat & magic state
var energy: float = 100.0
var skill_level: int = 1
var ability_power: float = 1.0
var cd_multiplier: float = 1.0
var aiming_down_sights: bool = false
var shield_timer: float = 0.0
var shield_hp: float = 0.0
var shield_max_hp: float = 120.0
var _shield_hit_pulse: float = 0.0
var _shield_anim_t: float = 0.0
var cd_weapon: float = 0.0
var cd_shield: float = 0.0
var cd_earth: float = 0.0
var cd_arcane: float = 0.0

var aim_world_pos: Vector3 = Vector3.ZERO
var has_mouse_aim: bool = false

var flash_timer: float = 0.0
var smoke_clock: float = 0.0
var water_clock: float = 0.0
var _heal_fx_clock: float = 0.0

var parts: Array[VehiclePart] = []
var _visual_root: Node3D
var _body_tilt_node: Node3D
var _shield_mesh: MeshInstance3D
var _heal_mesh: MeshInstance3D
var _shield_mat: ShaderMaterial
var _heal_mat: ShaderMaterial

var _glb_materials: Array[StandardMaterial3D] = []
var _glb_base_colors: Array[Color] = []
var _headlight_mats: Array[StandardMaterial3D] = []
var _taillight_mats: Array[StandardMaterial3D] = []
var _boost_mats: Array[StandardMaterial3D] = []
var _bumper_mat: StandardMaterial3D = null
var _drift_fx_clock: float = 0.0
var _exhaust_fx_clock: float = 0.0
var _layout: Dictionary = {}

# External references injected by GameManager
var terrain: Terrain3D = null
var effects: EffectsManager = null
var audio: AudioEngine = null
var combat: CombatSystem = null
var world_props: WorldProps = null
var player_ref: VehicleBody = null
var vehicles_ref: Array[VehicleBody] = []
var ai_target: VehicleBody = null
var ai_target_timer: float = 0.0
var last_attacker: VehicleBody = null
var aggro_timer: float = 0.0
var energy_regen_mult: float = 1.0

# Modular ability system
var ability_ids: Array[String] = ["plasma", "absorb", "fire_comet"]
var ability_cd: Array[float] = [0.0, 0.0, 0.0]
var ultimate_charge: float = 0.0
var status: Dictionary = {}
var absorb_hits: int = 0
var vortex_pos: Vector3 = Vector3.ZERO
var speed_mult: float = 1.0
var mass_mult: float = 1.0
var traction_mult: float = 1.0
var base_mass: float = 1000.0
var base_max_speed: float = 23.0
var current_round: int = 1

# Per-frame control inputs
var ctrl_throttle: float = 0.0
var ctrl_brake: float = 0.0
var ctrl_steer: float = 0.0
var ctrl_handbrake: bool = false
var ctrl_boost: bool = false

var _prev_vel: Vector3 = Vector3.ZERO
var _susp_pitch: float = 0.0
var _susp_roll: float = 0.0
var _ai_stuck_timer: float = 0.0
var _ai_unstuck_dir: float = 1.0


func setup(opts: Dictionary) -> void:
	collision_layer = ChoconesConfig.COLLISION_LAYER_WORLD
	collision_mask = ChoconesConfig.COLLISION_MASK_VEHICLE
	add_to_group("vehicles")
	is_player = bool(opts.get("is_player", false))
	model_index = clampi(int(opts.get("model_index", 0)), 0, ChoconesConfig.CAR_MODELS.size() - 1)
	character_index = clampi(int(opts.get("character_index", 0)), 0, ChoconesConfig.CHARACTERS.size() - 1)
	_layout = ChoconesConfig.get_model_layout(model_index)
	base_color = opts.get("color", Color("#ff4a37"))
	var pilot: Dictionary = ChoconesConfig.CHARACTERS[character_index]
	if is_player:
		base_color = pilot["color"]
	toughness = float(opts.get("toughness", 1.0))
	max_health = float(opts.get("health", ChoconesConfig.PLAYER_MAX_HEALTH if is_player else ChoconesConfig.ENEMY_BASE_HEALTH * toughness))
	health = max_health
	health_pct = 100.0
	max_speed = float(opts.get("max_speed", 23.0))
	ai_power = float(opts.get("ai_power", 20.0))
	mass = float(opts.get("mass", 1000.0))
	max_health *= float(pilot["health"])
	health = max_health
	max_speed *= float(pilot["speed"])
	ability_power *= float(pilot["power"])
	energy_regen_mult = float(pilot["energy"])
	base_mass = mass
	base_max_speed = max_speed
	set_build(int(opts.get("build_index", 0)))
	var refs = opts.get("vehicles_ref", [])
	if refs is Array:
		for v in refs:
			if v is VehicleBody:
				vehicles_ref.append(v)
	terrain = opts.get("terrain", null)
	effects = opts.get("effects", null)
	audio = opts.get("audio", null)
	combat = opts.get("combat", null)
	world_props = opts.get("world_props", null)
	player_ref = opts.get("player_ref", null)
	current_round = int(opts.get("round", 1))

	weapon_ammo.clear()
	for w in ChoconesConfig.WEAPONS:
		weapon_ammo.append(int(w["max_ammo"]))

	axis_lock_angular_x = true
	axis_lock_angular_z = true
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 6
	linear_damp = 0.30
	angular_damp = 1.2

	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.04
	phys_mat.bounce = 0.24
	physics_material_override = phys_mat

	# Chamfered octagonal collision hull prevents corners from snagging on trees, rocks, and walls!
	var col_shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	var hw: float = ChoconesConfig.VEHICLE_WIDTH * 0.5
	var hl: float = ChoconesConfig.VEHICLE_LENGTH * 0.5
	var cw: float = hw * 0.72
	var cl: float = hl * 0.78
	var y0: float = 0.15
	var y1: float = ChoconesConfig.VEHICLE_HEIGHT + 0.15
	hull.points = PackedVector3Array([
		Vector3(-cw, y0, -hl), Vector3(cw, y0, -hl),
		Vector3(hw, y0, -cl), Vector3(hw, y0, cl),
		Vector3(cw, y0, hl), Vector3(-cw, y0, hl),
		Vector3(-hw, y0, cl), Vector3(-hw, y0, -cl),
		Vector3(-cw, y1, -hl), Vector3(cw, y1, -hl),
		Vector3(hw, y1, -cl), Vector3(hw, y1, cl),
		Vector3(cw, y1, hl), Vector3(-cw, y1, hl),
		Vector3(-hw, y1, cl), Vector3(-hw, y1, -cl),
	])
	col_shape.shape = hull
	add_child(col_shape)

	_visual_root = Node3D.new()
	add_child(_visual_root)
	_body_tilt_node = Node3D.new()
	_visual_root.add_child(_body_tilt_node)

	_load_glb_visual()
	_init_parts_and_wheels()
	_init_vehicle_lights()
	_init_auras()


func configure_network_synchronizer() -> void:
	var synchronizer := MultiplayerSynchronizer.new()
	synchronizer.name = "NetworkSynchronizer"
	synchronizer.root_path = NodePath("..")
	synchronizer.set_multiplayer_authority(1)
	var replication := SceneReplicationConfig.new()
	var continuous_properties: Array[NodePath] = [
		NodePath(".:position"),
		NodePath(".:rotation"),
		NodePath(".:linear_velocity"),
		NodePath(".:angular_velocity"),
		NodePath(".:energy"),
		NodePath(".:shield_timer"),
		NodePath(".:cd_shield"),
		NodePath(".:cd_earth"),
	]
	for property_path in continuous_properties:
		replication.add_property(property_path)
		replication.property_set_replication_mode(property_path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var changed_properties: Array[NodePath] = [
		NodePath(".:health"),
		NodePath(".:alive"),
		NodePath(".:active_weapon"),
		NodePath(".:weapon_ammo"),
		NodePath(".:boosting"),
		NodePath(".:shield_hp"),
		NodePath(".:ultimate_charge"),
	]
	for property_path in changed_properties:
		replication.add_property(property_path)
		replication.property_set_replication_mode(property_path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	synchronizer.replication_config = replication
	synchronizer.replication_interval = 0.05
	add_child(synchronizer)


func get_network_ability_state() -> Dictionary:
	return {
		"status": status.duplicate(true),
		"ability_cd": ability_cd.duplicate(),
		"ultimate_charge": ultimate_charge,
		"speed_mult": speed_mult,
		"mass_mult": mass_mult,
		"traction_mult": traction_mult,
		"scale": scale,
	}


func apply_network_ability_state(snapshot: Dictionary) -> void:
	var remote_status: Variant = snapshot.get("status", {})
	if remote_status is Dictionary:
		status = (remote_status as Dictionary).duplicate(true)
	var remote_cooldowns: Variant = snapshot.get("ability_cd", [])
	if remote_cooldowns is Array and (remote_cooldowns as Array).size() == ability_cd.size():
		ability_cd.clear()
		for cooldown in remote_cooldowns:
			ability_cd.append(float(cooldown))
	ultimate_charge = float(snapshot.get("ultimate_charge", ultimate_charge))
	set_speed_mult(float(snapshot.get("speed_mult", speed_mult)))
	set_mass_mult(float(snapshot.get("mass_mult", mass_mult)))
	set_traction_mult(float(snapshot.get("traction_mult", traction_mult)))
	var remote_scale: Variant = snapshot.get("scale", scale)
	if remote_scale is Vector3:
		scale = remote_scale


func set_build(build_idx: int) -> void:
	var idx: int = clampi(build_idx, 0, ChoconesConfig.BUILDS.size() - 1)
	var build: Dictionary = ChoconesConfig.BUILDS[idx]
	ability_ids.clear()
	for id in build["abilities"]:
		ability_ids.append(String(id))
	while ability_cd.size() < 3:
		ability_cd.append(0.0)
	for i in 3:
		ability_cd[i] = 0.0
	ultimate_charge = 0.0
	status.clear()
	absorb_hits = 0
	set_speed_mult(1.0)
	set_mass_mult(1.0)
	set_traction_mult(1.0)


func set_status(key: String, duration: float) -> void:
	status[key] = maxf(float(status.get(key, 0.0)), duration)


func has_status(key: String) -> bool:
	return status.has(key) and float(status[key]) > 0.0


func set_speed_mult(m: float) -> void:
	speed_mult = m
	max_speed = base_max_speed * m


func set_mass_mult(m: float) -> void:
	mass_mult = m
	mass = base_mass * m


func set_traction_mult(m: float) -> void:
	traction_mult = m


func add_ultimate_charge(amount: float) -> void:
	ultimate_charge = clampf(ultimate_charge + amount, 0.0, ChoconesConfig.ULTIMATE_CHARGE_MAX)


func get_aim_position() -> Vector3:
	if has_mouse_aim:
		return aim_world_pos
	return global_position - global_transform.basis.z * ChoconesConfig.PROJECTILE_MAX_RANGE


func try_use_ability(slot: int) -> bool:
	if networked and NetworkManager.is_online and not NetworkManager.is_server and network_peer_id == NetworkManager.get_local_peer_id():
		NetworkManager.request_ability(NetworkManager.next_shot_sequence(), slot, get_aim_position())
		return true
	return AbilitySystem.use(self, slot, combat, effects, audio, world_props)


func try_use_ability_authoritative(slot: int, owner_id: int, sequence: int) -> bool:
	_pending_network_shot_sequence = sequence
	var used: bool = AbilitySystem.use(self, slot, combat, effects, audio, world_props)
	_pending_network_shot_sequence = 0
	return used


func _init_auras() -> void:
	if _shield_shader == null:
		_shield_shader = Shader.new()
		_shield_shader.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 shield_color : source_color = vec4(0.22, 0.82, 1.0, 1.0);
uniform float pulse_speed = 4.0;
uniform float integrity = 1.0;
uniform float hit_pulse = 0.0;

void fragment() {
	float fresnel = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	float bands = 0.55 + 0.45 * sin(UV.y * 28.0 - TIME * pulse_speed);
	float crackle = sin(UV.x * 36.0 + TIME * 12.0) * cos(UV.y * 24.0 - TIME * 9.0);
	float damage_factor = clamp(1.0 - integrity, 0.0, 1.0);
	vec3 dmg_col = mix(shield_color.rgb, vec3(1.0, 0.55, 0.12), clamp(damage_factor * 1.4, 0.0, 1.0));
	dmg_col = mix(dmg_col, vec3(1.0, 0.16, 0.10), clamp((damage_factor - 0.55) * 2.2, 0.0, 1.0));
	dmg_col = mix(dmg_col, vec3(1.0, 1.0, 1.0), hit_pulse * 0.75);
	float flicker = mix(1.0, step(-0.35, crackle), damage_factor * 0.65);
	ALBEDO = dmg_col * (0.85 + bands * 0.55 + hit_pulse * 1.3);
	ALPHA = clamp((fresnel * 0.85 + 0.10 * bands + hit_pulse * 0.35) * flicker, 0.0, 0.90);
}
"""
	_shield_mat = ShaderMaterial.new()
	_shield_mat.shader = _shield_shader
	var col := Color(0.22, 0.86, 1.0, 1.0) if is_player else Color(1.0, 0.52, 0.20, 1.0)
	_shield_mat.set_shader_parameter("shield_color", col)
	_shield_mat.set_shader_parameter("integrity", 1.0)
	_shield_mat.set_shader_parameter("hit_pulse", 0.0)

	var sph := SphereMesh.new()
	sph.radius = 2.7
	sph.height = 3.6
	sph.radial_segments = 18
	sph.rings = 10

	_shield_mesh = MeshInstance3D.new()
	_shield_mesh.mesh = sph
	_shield_mesh.material_override = _shield_mat
	_shield_mesh.position = Vector3(0.0, 1.05, 0.0)
	_shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield_mesh.visible = false
	add_child(_shield_mesh)

	_heal_mat = ShaderMaterial.new()
	_heal_mat.shader = _shield_shader
	_heal_mat.set_shader_parameter("shield_color", Color(0.25, 1.0, 0.52, 1.0))
	_heal_mat.set_shader_parameter("pulse_speed", 7.0)
	_heal_mesh = MeshInstance3D.new()
	_heal_mesh.mesh = sph
	_heal_mesh.material_override = _heal_mat
	_heal_mesh.position = Vector3(0.0, 1.05, 0.0)
	_heal_mesh.scale = Vector3(0.95, 0.85, 1.05)
	_heal_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heal_mesh.visible = false
	add_child(_heal_mesh)


func _init_parts_and_wheels() -> void:
	parts.clear()
	var hub_mat := StandardMaterial3D.new()
	hub_mat.albedo_color = Color(0.75, 0.78, 0.82)
	hub_mat.metallic = 0.85
	hub_mat.roughness = 0.25

	var wr: float = float(_layout["wr"])

	for def in ChoconesConfig.PART_DEFS:
		var p := VehiclePart.new(def, base_color, toughness, _layout)
		parts.append(p)
		if p.hidden:
			continue

		var mat := StandardMaterial3D.new()
		mat.albedo_color = p.base_color
		mat.roughness = 0.88 if p.wheel else 0.35
		mat.metallic = 0.15 if p.wheel else 0.65
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.35, 0.12)
		mat.emission_energy_multiplier = 0.0
		p.mat = mat

		if p.wheel:
			var pivot := Node3D.new()
			pivot.position = p.local_pos
			var spin := Node3D.new()
			pivot.add_child(spin)

			var tire := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = wr
			cyl.bottom_radius = wr
			cyl.height = 0.28
			cyl.radial_segments = 14
			tire.mesh = cyl
			tire.rotation.z = PI * 0.5
			tire.material_override = mat
			tire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spin.add_child(tire)

			# Metallic rim spoke bar so wheel rotation is super obvious visually!
			var spoke := MeshInstance3D.new()
			var sbox := BoxMesh.new()
			sbox.size = Vector3(0.30, wr * 1.45, 0.08)
			spoke.mesh = sbox
			spoke.material_override = hub_mat
			spoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spin.add_child(spoke)

			var spoke2 := MeshInstance3D.new()
			var sbox2 := BoxMesh.new()
			sbox2.size = Vector3(0.30, 0.08, wr * 1.45)
			spoke2.mesh = sbox2
			spoke2.material_override = hub_mat
			spoke2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spin.add_child(spoke2)

			_visual_root.add_child(pivot)
			p.mesh_node = pivot
			p.spin_node = spin
		else:
			# Detachable external armor/bumper/plate mounted to body tilt frame
			var plate := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = p.size
			plate.mesh = box
			plate.material_override = mat
			plate.position = p.local_pos
			plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_body_tilt_node.add_child(plate)
			p.mesh_node = plate


func _init_vehicle_lights() -> void:
	var hl_pos: Vector3 = _layout["hl"]
	var tl_pos: Vector3 = _layout["tl"]

	for sx in [-1.0, 1.0]:
		var hmat := StandardMaterial3D.new()
		hmat.albedo_color = Color(1.0, 0.96, 0.82)
		hmat.emission_enabled = true
		hmat.emission = Color(1.0, 0.92, 0.65)
		hmat.emission_energy_multiplier = 2.8
		_headlight_mats.append(hmat)

		var hmesh := MeshInstance3D.new()
		var hbox := BoxMesh.new()
		hbox.size = Vector3(0.28, 0.14, 0.10)
		hmesh.mesh = hbox
		hmesh.material_override = hmat
		hmesh.position = Vector3(sx * hl_pos.x, hl_pos.y, hl_pos.z)
		hmesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body_tilt_node.add_child(hmesh)

		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = Color(0.55, 0.08, 0.08)
		tmat.emission_enabled = true
		tmat.emission = Color(1.0, 0.12, 0.10)
		tmat.emission_energy_multiplier = 1.1
		_taillight_mats.append(tmat)

		var tmesh := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(0.30, 0.14, 0.10)
		tmesh.mesh = tbox
		tmesh.material_override = tmat
		tmesh.position = Vector3(sx * tl_pos.x, tl_pos.y, tl_pos.z)
		tmesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body_tilt_node.add_child(tmesh)

		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.2, 0.85, 1.0)
		bmat.emission_enabled = true
		bmat.emission = Color(0.2, 0.85, 1.0)
		bmat.emission_energy_multiplier = 0.0
		_boost_mats.append(bmat)

		var bmesh := MeshInstance3D.new()
		var bbox := CylinderMesh.new()
		bbox.top_radius = 0.09
		bbox.bottom_radius = 0.09
		bbox.height = 0.18
		bmesh.mesh = bbox
		bmesh.rotation.x = PI * 0.5
		bmesh.material_override = bmat
		bmesh.position = Vector3(sx * (tl_pos.x * 0.55), tl_pos.y - 0.18, tl_pos.z + 0.04)
		bmesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body_tilt_node.add_child(bmesh)

	# Stylized bumper-car rubber + glowing elemental ring (modelos figura.jpeg)
	var rubber_mat := StandardMaterial3D.new()
	rubber_mat.albedo_color = Color(0.14, 0.15, 0.17)
	rubber_mat.roughness = 0.85
	var bumper := MeshInstance3D.new()
	var btorus := TorusMesh.new()
	btorus.inner_radius = 0.88
	btorus.outer_radius = 1.04
	btorus.rings = 24
	btorus.ring_segments = 8
	bumper.mesh = btorus
	bumper.material_override = rubber_mat
	bumper.position = Vector3(0.0, 0.36, 0.0)
	bumper.scale = Vector3(1.12, 0.72, 2.08)
	bumper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_tilt_node.add_child(bumper)

	_bumper_mat = StandardMaterial3D.new()
	_bumper_mat.albedo_color = base_color
	_bumper_mat.emission_enabled = true
	_bumper_mat.emission = base_color
	_bumper_mat.emission_energy_multiplier = 1.4
	var glow_ring := MeshInstance3D.new()
	var gtorus := TorusMesh.new()
	gtorus.inner_radius = 1.01
	gtorus.outer_radius = 1.07
	gtorus.rings = 24
	gtorus.ring_segments = 6
	glow_ring.mesh = gtorus
	glow_ring.material_override = _bumper_mat
	glow_ring.position = Vector3(0.0, 0.36, 0.0)
	glow_ring.scale = Vector3(1.12, 0.55, 2.08)
	glow_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_tilt_node.add_child(glow_ring)


func _load_glb_visual() -> void:
	var path: String = ChoconesConfig.CAR_MODELS[model_index]["path"]
	var packed: PackedScene = _model_cache.get(path, null)
	if packed == null and ResourceLoader.exists(path):
		packed = load(path) as PackedScene
		if packed != null:
			_model_cache[path] = packed
	if packed == null:
		return

	var inst: Node = packed.instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return

	var model_root := inst as Node3D
	if bool(_layout.get("kenney", false)):
		model_root.rotation.y = PI
		var sc: float = float(_layout.get("scale", 1.35))
		model_root.scale = Vector3.ONE * sc
		for c in model_root.get_children():
			if c is Node3D and str(c.name).begins_with("wheel"):
				(c as Node3D).visible = false
	var tint: Color = base_color.lerp(Color.WHITE, 0.52)
	_tint_node_recursive(model_root, tint)
	_body_tilt_node.add_child(model_root)
	_add_driver()


func _add_driver() -> void:
	var pilot: Dictionary = ChoconesConfig.CHARACTERS[character_index]
	var driver := make_driver_mesh(pilot["color"])
	driver.position = Vector3(0.0, float(_layout.get("roof_y", 1.2)) + 0.18, 0.15)
	_body_tilt_node.add_child(driver)


static func make_driver_mesh(color: Color) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.72
	var head := SphereMesh.new()
	head.radius = 0.20
	head.height = 0.40
	var hmi := MeshInstance3D.new()
	hmi.mesh = head
	hmi.material_override = mat
	hmi.position = Vector3(0.0, 0.42, 0.0)
	hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(hmi)
	var torso := CapsuleMesh.new()
	torso.radius = 0.22
	torso.height = 0.62
	var tmi := MeshInstance3D.new()
	tmi.mesh = torso
	tmi.material_override = mat
	tmi.position = Vector3(0.0, 0.05, 0.0)
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tmi)
	return root


func _tint_node_recursive(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var src_mat: Material = mi.get_active_material(s)
				if src_mat is BaseMaterial3D:
					var dup := src_mat.duplicate() as StandardMaterial3D
					if dup != null:
						dup.albedo_color = dup.albedo_color * tint
						dup.emission_enabled = true
						dup.emission = Color(1.0, 0.35, 0.12)
						dup.emission_energy_multiplier = 0.0
						mi.set_surface_override_material(s, dup)
						_glb_materials.append(dup)
						_glb_base_colors.append(dup.albedo_color)
	for child in node.get_children():
		_tint_node_recursive(child, tint)


func get_part(part_name: String) -> VehiclePart:
	for p in parts:
		if p.name == part_name:
			return p
	return null


func wheel_health() -> float:
	var sum: float = 0.0
	var count: int = 0
	for p in parts:
		if p.wheel:
			sum += 0.1 if p.broken else clampf(p.hp / p.max_hp, 0.0, 1.0)
			count += 1
	return sum / float(count) if count > 0 else 1.0


func sync_health() -> void:
	health = clampf(health, 0.0, max_health)
	health_pct = clampf((health / maxf(max_health, 1.0)) * 100.0, 0.0, 100.0)


func hurt_part(p: VehiclePart, amount: float) -> void:
	if p == null or p.broken or amount <= 0.0:
		return
	p.hp -= amount
	var ratio: float = clampf(p.hp / p.max_hp, 0.0, 1.0)
	if p.mat != null:
		p.mat.albedo_color = p.base_color.lerp(Color(0.09, 0.08, 0.07), 1.0 - ratio)
	# Dent/crook visual plate as it takes damage
	if p.mesh_node != null and not p.wheel:
		p.mesh_node.rotation.z = (1.0 - ratio) * (0.14 if int(p.local_pos.x * 10.0) >= 0 else -0.14)
		p.mesh_node.rotation.x = (1.0 - ratio) * 0.08
	if p.name == "Motor" and p.hp < p.max_hp * ChoconesConfig.STALL_THRESHOLD and engine_on:
		stall()
	if p.hp <= 0.0:
		_break_part(p)


func damage_shield(dmg: float, hit_pos: Vector3) -> void:
	if shield_hp <= 0.0:
		return
	shield_hp = maxf(0.0, shield_hp - dmg)
	_shield_hit_pulse = 1.0
	if effects != null:
		effects.burst_sparks(hit_pos, 10, 0.3, 6.0, Color("#4cc9f0") if shield_hp > 35.0 else Color("#ff5a1f"))
	if shield_hp <= 0.0:
		shield_timer = 0.0
		if combat != null:
			combat.spawn_shockwave(global_position + Vector3(0.0, 0.9, 0.0), Color("#4cc9f0"), 1.0, 4.5, 0.3)
		if effects != null:
			effects.burst_sparks(global_position + Vector3(0.0, 1.0, 0.0), 22, 0.45, 8.5, Color("#4cc9f0"))
		if is_player:
			status_message.emit("ESCUDO ROTO!", Color("#ff5252"))


func apply_damage(amount: float, world_pos: Vector3, by_player: bool, attacker: VehicleBody = null) -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return
	if not alive or amount <= 0.0:
		return

	if attacker != null and is_instance_valid(attacker) and attacker != self and not is_player:
		last_attacker = attacker
		aggro_timer = ChoconesConfig.AI_AGGRO_TIME
		ai_target = attacker

	var effective: float = amount
	if has_status("ghost_dash"):
		effective *= 0.45
	if attacker != null and is_instance_valid(attacker) and attacker != self:
		attacker.add_ultimate_charge(effective * 0.32)
	if has_status("absorb") and absorb_hits > 0:
		effective *= 0.22
		absorb_hits -= 1
		if combat != null:
			combat.spawn_shockwave(global_position, Color("#4cc9f0"), 0.8, 5.5, 0.35)
		for other in vehicles_ref:
			if other != null and is_instance_valid(other) and other != self and other.alive and global_position.distance_to(other.global_position) < 5.5:
				other.set_status("stun", 0.8)
		if absorb_hits <= 0:
			status.erase("absorb")
	if shield_hp > 0.0 and shield_timer > 0.0:
		damage_shield(amount, world_pos)
		effective *= 0.15

	flash_timer = 0.14
	health = maxf(0.0, health - effective)

	var local_hit: Vector3 = to_local(world_pos)
	var closest: VehiclePart = null
	var min_dist: float = INF
	for p in parts:
		if p.structural:
			continue
		var d: float = Vector2(local_hit.x - p.local_pos.x, local_hit.z - p.local_pos.z).length()
		if d < min_dist:
			min_dist = d
			closest = p

	for p in parts:
		if p.structural:
			continue
		var d: float = Vector2(local_hit.x - p.local_pos.x, local_hit.z - p.local_pos.z).length()
		var factor: float = 1.0 - d / ChoconesConfig.DAMAGE_RADIUS if d < ChoconesConfig.DAMAGE_RADIUS else (0.35 if p == closest else 0.0)
		if factor > 0.0:
			hurt_part(p, effective * ChoconesConfig.LOCAL_DAMAGE_FACTOR * factor)

	var chasis := get_part("Chasis")
	if chasis != null:
		hurt_part(chasis, effective * ChoconesConfig.RESIDUAL_FACTOR)

	if chasis != null and chasis.hp <= 0.0:
		health = 0.0

	sync_health()
	_update_glb_damage_tint()
	vehicle_damaged.emit(self, effective, world_pos)

	if health <= 0.0 and alive:
		alive = false
		vehicle_destroyed.emit(self, by_player, world_pos)


func _update_glb_damage_tint() -> void:
	var dmg_ratio: float = clampf(1.0 - health_pct / 100.0, 0.0, 1.0)
	for i in _glb_materials.size():
		_glb_materials[i].albedo_color = _glb_base_colors[i].lerp(Color(0.14, 0.11, 0.10), dmg_ratio * 0.65)


func stall() -> void:
	engine_on = false
	if is_player:
		status_message.emit("! MOTOR DAÑADO · Pulsa 5 o F para curar", Color("#ff5252"))


func _break_part(p: VehiclePart) -> void:
	if p.broken or p.hidden:
		return
	p.broken = true
	if p.mesh_node != null:
		p.mesh_node.visible = false
	if effects != null:
		var wp: Vector3 = to_global(p.local_pos) + Vector3(0.0, 0.25, 0.0)
		var wvel: Vector3 = Vector3(
			linear_velocity.x * 0.65 + randf_range(-4.0, 4.0),
			randf_range(4.0, 9.0),
			linear_velocity.z * 0.65 + randf_range(-4.0, 4.0)
		)
		effects.spawn_debris(wp, Vector3(randf_range(-0.4, 0.4), rotation.y, randf_range(-0.4, 0.4)), wvel, p.size, p.base_color, get_instance_id())


# --- Healing System (Channel duration 2.5s, Cooldown 10s) ---
func start_healing() -> bool:
	if not alive or heal_timer > 0.0 or cd_heal > 0.0:
		return false
	if health >= max_health - 0.5 and engine_on and _broken_count() == 0:
		if is_player:
			status_message.emit("Salud al 100%", Color("#69f0ae"))
		return false
	heal_timer = ChoconesConfig.HEAL_DURATION
	cd_heal = ChoconesConfig.HEAL_COOLDOWN * cd_multiplier
	_heal_rate = (ChoconesConfig.HEAL_AMOUNT * ability_power) / ChoconesConfig.HEAL_DURATION
	if audio != null:
		audio.play_shield()
	if is_player:
		status_message.emit("[+] Curando vehículo (2.5 s)...", Color("#69f0ae"))
	return true


func _broken_count() -> int:
	var n: int = 0
	for p in parts:
		if p.broken:
			n += 1
	return n


func heal_percent(pct: float) -> void:
	health = minf(max_health, health + max_health * pct / 100.0)
	for p in parts:
		p.hp = minf(p.max_hp, p.hp + p.max_hp * pct / 100.0)
		if p.hp > 0.0 and p.broken:
			p.broken = false
			if p.mesh_node != null:
				p.mesh_node.visible = true
				p.mesh_node.rotation = Vector3.ZERO
	sync_health()
	_update_glb_damage_tint()


func _finish_healing() -> void:
	for p in parts:
		p.hp = p.max_hp
		p.broken = false
		if p.mat != null:
			p.mat.albedo_color = p.base_color
		if p.mesh_node != null:
			p.mesh_node.visible = true
			p.mesh_node.rotation = Vector3.ZERO
	if effects != null:
		effects.clear_owner_debris(get_instance_id())
	engine_on = true
	stall_clock = 0.0
	sync_health()
	_update_glb_damage_tint()
	if is_player:
		status_message.emit("[OK] CURACIÓN COMPLETA (+90 HP)", Color("#69f0ae"))


# --- Weapons & Elemental Abilities ---
func get_current_ammo() -> int:
	if active_weapon >= 0 and active_weapon < weapon_ammo.size():
		return weapon_ammo[active_weapon]
	return 0


func get_current_max_ammo() -> int:
	return int(ChoconesConfig.WEAPONS[active_weapon]["max_ammo"])


func select_weapon(idx: int) -> void:
	var new_idx: int = clampi(idx, 0, ChoconesConfig.WEAPONS.size() - 1)
	if new_idx == active_weapon:
		return
	active_weapon = new_idx
	reload_timer = 0.0
	railgun_charge = 0.0
	if is_player:
		var wcfg: Dictionary = ChoconesConfig.WEAPONS[active_weapon]
		status_message.emit("Arma: %s (%d/%d)" % [wcfg["name"], get_current_ammo(), get_current_max_ammo()], wcfg["color"])


func cycle_weapon(dir: int = 1) -> void:
	var n: int = ChoconesConfig.WEAPONS.size()
	select_weapon((active_weapon + dir + n) % n)


func start_reload() -> bool:
	var max_a: int = get_current_max_ammo()
	if not alive or reload_timer > 0.0 or get_current_ammo() >= max_a:
		return false
	var wcfg: Dictionary = ChoconesConfig.WEAPONS[active_weapon]
	reload_duration = float(wcfg["reload"])
	reload_timer = reload_duration
	if is_player:
		status_message.emit("Recargando %s..." % wcfg["short"], wcfg["color"])
	return true


func try_fire_weapon() -> bool:
	if networked and NetworkManager.is_online:
		if not NetworkManager.is_server:
			if network_peer_id != NetworkManager.get_local_peer_id():
				return false
			return _try_fire_weapon_predicted()
		return try_fire_weapon_authoritative(active_weapon, get_aim_position(), network_peer_id, _pending_network_shot_sequence)
	return _perform_weapon_fire(active_weapon, get_aim_position(), 0, 0, false)


func try_activate_shield() -> bool:
	if not alive or cd_shield > 0.0 or shield_timer > 0.0 or energy < ChoconesConfig.SHIELD_COST:
		return false
	energy -= ChoconesConfig.SHIELD_COST
	cd_shield = ChoconesConfig.SHIELD_COOLDOWN * cd_multiplier
	shield_timer = ChoconesConfig.SHIELD_DURATION
	shield_max_hp = 120.0 * ability_power
	shield_hp = shield_max_hp
	_shield_anim_t = 0.0
	_shield_hit_pulse = 0.8
	if combat != null:
		combat.spawn_shockwave(global_position + Vector3(0.0, 0.5, 0.0), Color("#4cc9f0"), 0.5, 3.6, 0.28)
	if audio != null:
		audio.play_shield()
	if is_player:
		status_message.emit("CAMPO DE FUERZA ACTIVO (120 HP)", Color("#4cc9f0"))
	return true


func try_raise_earth_wall(behind: bool = false, custom_target: Vector3 = Vector3.INF) -> bool:
	if not alive or combat == null or cd_earth > 0.0 or energy < ChoconesConfig.EARTH_WALL_COST:
		return false
	energy -= ChoconesConfig.EARTH_WALL_COST
	cd_earth = ChoconesConfig.EARTH_WALL_COOLDOWN * cd_multiplier
	combat.spawn_earth_wall(self, behind, custom_target)
	if is_player:
		status_message.emit("MURO DE TIERRA INVOCADO", Color("#ffd23f"))
	return true


func _try_fire_weapon_predicted() -> bool:
	var sequence: int = NetworkManager.next_shot_sequence()
	if not predict_weapon_fire(sequence):
		return false
	NetworkManager.request_fire(sequence, active_weapon, get_aim_position())
	return true


func predict_weapon_fire(sequence: int) -> bool:
	if not _can_fire_weapon(active_weapon):
		return false
	_predicted_fire_snapshots[sequence] = {
		"energy": energy,
		"weapon": active_weapon,
		"ammo": weapon_ammo[active_weapon],
		"cooldown": cd_weapon,
		"reload": reload_timer,
	}
	if not _consume_weapon_fire(active_weapon):
		_predicted_fire_snapshots.erase(sequence)
		return false
	combat.spawn_predicted_weapon_fire(self, active_weapon, get_aim_position(), sequence)
	var recoil: float = float(ChoconesConfig.WEAPONS[active_weapon].get("recoil", 0.0))
	if recoil > 0.0:
		linear_velocity += global_transform.basis.z * recoil
	if audio != null:
		audio.play_weapon(active_weapon)
	return true


func reconcile_predicted_fire(sequence: int, accepted: bool) -> void:
	if not _predicted_fire_snapshots.has(sequence):
		return
	var snapshot: Dictionary = _predicted_fire_snapshots[sequence]
	if not accepted:
		energy = float(snapshot["energy"])
		weapon_ammo[int(snapshot["weapon"])] = int(snapshot["ammo"])
		cd_weapon = float(snapshot["cooldown"])
		reload_timer = float(snapshot["reload"])
	_predicted_fire_snapshots.erase(sequence)


func try_fire_weapon_authoritative(weapon_index: int, aim_position: Vector3, owner_id: int, sequence: int) -> bool:
	if weapon_index < 0 or weapon_index >= ChoconesConfig.WEAPONS.size():
		return false
	if sequence <= 0 and NetworkManager.is_online:
		sequence = NetworkManager.next_shot_sequence()
	if not _perform_weapon_fire(weapon_index, aim_position, owner_id, sequence, true):
		return false
	return true


func _can_fire_weapon(weapon_index: int) -> bool:
	if not alive or combat == null or cd_weapon > 0.0 or reload_timer > 0.0:
		return false
	if weapon_index < 0 or weapon_index >= ChoconesConfig.WEAPONS.size():
		return false
	if weapon_index == 1 and gatling_lockout > 0.0:
		return false
	if weapon_ammo.size() <= weapon_index:
		return false
	if weapon_ammo[weapon_index] <= 0:
		start_reload()
		return false
	var weapon_config: Dictionary = ChoconesConfig.WEAPONS[weapon_index]
	if energy < float(weapon_config["cost"]):
		return false
	if weapon_index == 3 and is_player and railgun_charge < float(weapon_config.get("charge", 0.4)):
		return false
	return true


func _consume_weapon_fire(weapon_index: int) -> bool:
	if not _can_fire_weapon(weapon_index):
		return false
	var weapon_config: Dictionary = ChoconesConfig.WEAPONS[weapon_index]
	energy -= float(weapon_config["cost"])
	weapon_ammo[weapon_index] -= 1
	cd_weapon = float(weapon_config["cooldown"]) * cd_multiplier
	if weapon_index == 1:
		_gatling_activity_timer = 0.20
	if weapon_index == 3:
		railgun_charge = 0.0
	if weapon_ammo[weapon_index] <= 0:
		start_reload()
	return true


func _perform_weapon_fire(weapon_index: int, aim_position: Vector3, owner_id: int, sequence: int, replicate: bool) -> bool:
	if not _consume_weapon_fire(weapon_index):
		return false
	active_weapon = weapon_index
	combat.spawn_weapon_fire(self, weapon_index, aim_position, sequence, false)
	if replicate:
		var forward: Vector3 = -global_transform.basis.z
		if aim_position != Vector3.INF:
			forward = (aim_position - combat.get_weapon_muzzle_position(self)).normalized()
		if forward.length_squared() < 0.001:
			forward = -global_transform.basis.z
		NetworkManager.broadcast_shot(owner_id, sequence, weapon_index, combat.get_weapon_muzzle_position(self), forward)
	var recoil: float = float(ChoconesConfig.WEAPONS[weapon_index].get("recoil", 0.0))
	if recoil > 0.0:
		linear_velocity += global_transform.basis.z * recoil
	if audio != null:
		audio.play_weapon(weapon_index)
	return true


func try_cast_arcane() -> bool:
	if networked and NetworkManager.is_online and not NetworkManager.is_server and network_peer_id == NetworkManager.get_local_peer_id():
		if not alive or combat == null or cd_arcane > 0.0 or energy < ChoconesConfig.ARCANE_COST:
			return false
		var sequence: int = NetworkManager.next_shot_sequence()
		combat.spawn_arcane_orb(self, sequence, true)
		if audio != null:
			audio.play_magic()
		NetworkManager.request_ability(sequence, -1, get_aim_position())
		return true
	return _try_cast_arcane_local()


func try_cast_arcane_authoritative(owner_id: int, sequence: int) -> bool:
	_pending_network_shot_sequence = sequence
	var result: bool = _try_cast_arcane_local()
	_pending_network_shot_sequence = 0
	return result


func _try_cast_arcane_local() -> bool:
	if not alive or combat == null or cd_arcane > 0.0 or energy < ChoconesConfig.ARCANE_COST:
		return false
	energy -= ChoconesConfig.ARCANE_COST
	cd_arcane = ChoconesConfig.ARCANE_COOLDOWN * cd_multiplier
	combat.spawn_arcane_orb(self, _pending_network_shot_sequence, false)
	if is_player:
		status_message.emit("ORBE ARCANO LANZADO", Color("#e879f9"))
	return true


func _process(delta: float) -> void:
	if not alive:
		return

	energy = minf(100.0, energy + ChoconesConfig.ENERGY_RECHARGE * energy_regen_mult * delta)
	cd_weapon = maxf(0.0, cd_weapon - delta)
	cd_shield = maxf(0.0, cd_shield - delta)
	cd_earth = maxf(0.0, cd_earth - delta)
	cd_arcane = maxf(0.0, cd_arcane - delta)
	cd_heal = maxf(0.0, cd_heal - delta)
	gatling_lockout = maxf(0.0, gatling_lockout - delta)
	if _gatling_activity_timer > 0.0:
		_gatling_activity_timer = maxf(0.0, _gatling_activity_timer - delta)
		gatling_heat = minf(float(ChoconesConfig.WEAPONS[1]["overheat_seconds"]), gatling_heat + delta)
		if gatling_heat >= float(ChoconesConfig.WEAPONS[1]["overheat_seconds"]):
			gatling_lockout = float(ChoconesConfig.WEAPONS[1]["overheat_lockout"])
			_gatling_activity_timer = 0.0
			if is_player:
				status_message.emit("GATLING SOBRECALENTADA", Color("#f97316"))
	else:
		gatling_heat = maxf(0.0, gatling_heat - delta * 2.5)
	if is_player and active_weapon == 3 and fire_held:
		railgun_charge = minf(float(ChoconesConfig.WEAPONS[3].get("charge", 0.4)), railgun_charge + delta)
	elif is_player and active_weapon == 3:
		railgun_charge = 0.0
	for i in ability_cd.size():
		ability_cd[i] = maxf(0.0, ability_cd[i] - delta)
	AbilitySystem.update(self, delta, effects)

	if reload_timer > 0.0:
		reload_timer -= delta
		if reload_timer <= 0.0:
			reload_timer = 0.0
			weapon_ammo[active_weapon] = get_current_max_ammo()
			if is_player:
				var wcfg: Dictionary = ChoconesConfig.WEAPONS[active_weapon]
				status_message.emit("%s cargado (%d/%d)" % [wcfg["short"], weapon_ammo[active_weapon], weapon_ammo[active_weapon]], wcfg["color"])

	if heal_timer > 0.0:
		heal_timer -= delta
		health = minf(max_health, health + _heal_rate * delta)
		sync_health()
		_heal_fx_clock -= delta
		if _heal_fx_clock <= 0.0 and effects != null:
			_heal_fx_clock = 0.09
			effects.spawn_spark(global_position + Vector3(randf_range(-1.1, 1.1), 0.7, randf_range(-1.5, 1.5)), 0.45, 2.2, Color("#69f0ae"))
		if heal_timer <= 0.0:
			heal_timer = 0.0
			_finish_healing()

	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
		if shield_timer <= 0.0:
			shield_hp = 0.0
	_shield_hit_pulse = maxf(0.0, _shield_hit_pulse - delta * 4.5)
	_shield_anim_t = minf(1.0, _shield_anim_t + delta * 6.0)
	if _shield_mesh != null:
		var active_s: bool = shield_timer > 0.0 and shield_hp > 0.0
		_shield_mesh.visible = active_s
		if active_s:
			var ease_s: float = 1.0 - pow(1.0 - _shield_anim_t, 3.0)
			var pulse_s: float = 1.0 + _shield_hit_pulse * 0.08
			_shield_mesh.scale = Vector3.ONE * lerpf(0.25, 1.0, ease_s) * pulse_s
			_shield_mesh.rotate_y(delta * 0.8)
			_shield_mat.set_shader_parameter("integrity", clampf(shield_hp / maxf(shield_max_hp, 1.0), 0.0, 1.0))
			_shield_mat.set_shader_parameter("hit_pulse", _shield_hit_pulse)
	if _heal_mesh != null:
		_heal_mesh.visible = heal_timer > 0.0

	flash_timer = maxf(0.0, flash_timer - delta)
	var glow: float = flash_timer * 1.1
	for m in _glb_materials:
		m.emission_energy_multiplier = glow
	for p in parts:
		if p.mat != null:
			p.mat.emission_energy_multiplier = glow

	# Animate wheels (rolling spin + front steering)
	var fwd: Vector3 = -global_transform.basis.z
	var v_long: float = linear_velocity.dot(fwd)
	var wr: float = float(_layout["wr"])
	var spin_delta: float = (v_long * delta) / maxf(wr, 0.2)
	for p in parts:
		if not p.wheel or p.broken or p.mesh_node == null:
			continue
		if p.name == "Rueda FI" or p.name == "Rueda FD":
			p.mesh_node.rotation.y = lerpf(p.mesh_node.rotation.y, -steer_angle * 0.85, minf(1.0, delta * 12.0))
		if p.spin_node != null:
			p.spin_node.rotate_x(-spin_delta)

	# Animate headlights, brake/reverse taillights, and nitro exhaust glow
	var hl_energy: float = 2.8 if engine_on else (0.5 if sin(Time.get_ticks_msec() * 0.025) > 0.0 else 0.05)
	for hm in _headlight_mats:
		hm.emission_energy_multiplier = hl_energy

	var braking: bool = ctrl_brake > 0.1 or ctrl_handbrake
	var reversing: bool = ctrl_throttle < -0.1
	for tm in _taillight_mats:
		if reversing:
			tm.emission = Color(0.95, 0.98, 1.0)
			tm.emission_energy_multiplier = 3.2
		elif braking:
			tm.emission = Color(1.0, 0.10, 0.08)
			tm.emission_energy_multiplier = 3.6
		else:
			tm.emission = Color(1.0, 0.12, 0.10)
			tm.emission_energy_multiplier = 1.1 if engine_on else 0.2

	for bm in _boost_mats:
		bm.emission_energy_multiplier = 4.2 if boosting else 0.0

	if _bumper_mat != null:
		if has_status("comet") or has_status("ram"):
			_bumper_mat.emission = Color("#f97316")
			_bumper_mat.emission_energy_multiplier = 3.6
		elif boosting:
			_bumper_mat.emission = Color("#38bdf8")
			_bumper_mat.emission_energy_multiplier = 2.8
		else:
			_bumper_mat.emission = base_color
			_bumper_mat.emission_energy_multiplier = 1.2

	# Align visual root to terrain normal + suspension pitch/roll
	if _visual_root != null:
		var target_basis := Basis.IDENTITY
		if terrain != null:
			var nrm: Vector3 = terrain.data.get_normal(global_position)
			if not is_nan(nrm.y) and nrm.length_squared() > 0.1:
				var local_nrm: Vector3 = (global_transform.basis.inverse() * nrm).normalized()
				var fwd_local := Vector3.FORWARD
				var right: Vector3 = fwd_local.cross(local_nrm).normalized()
				if right.length_squared() > 0.01:
					var aligned_fwd: Vector3 = local_nrm.cross(right).normalized()
					target_basis = Basis(right, local_nrm, -aligned_fwd)
		_visual_root.basis = _visual_root.basis.orthonormalized().slerp(target_basis, minf(1.0, delta * 9.0))

	if _body_tilt_node != null:
		var target_pitch: float = clampf(ctrl_throttle * 0.045 - ctrl_brake * 0.065, -0.08, 0.08)
		var target_roll: float = clampf(-steer_angle * clampf(absf(v_long) / 14.0, 0.0, 1.0) * 0.12, -0.10, 0.10)
		_susp_pitch = lerpf(_susp_pitch, target_pitch, minf(1.0, delta * 8.0))
		_susp_roll = lerpf(_susp_roll, target_roll, minf(1.0, delta * 8.0))
		var hurt_jitter: float = randf_range(-0.015, 0.015) if health_pct < 40.0 else 0.0
		_body_tilt_node.rotation = Vector3(_susp_pitch, 0.0, _susp_roll + hurt_jitter)

	if not is_player and not engine_on:
		stall_clock += delta
		if stall_clock > ChoconesConfig.AI_STALL_RESTART:
			stall_clock = 0.0
			var motor := get_part("Motor")
			if motor != null:
				motor.hp = maxf(motor.hp, motor.max_hp * 0.75)
			engine_on = true
	else:
		stall_clock = 0.0

	if effects != null:
		if health_pct < 35.0:
			smoke_clock -= delta
			if smoke_clock <= 0.0:
				smoke_clock = 0.09
				effects.spawn_smoke(global_position + Vector3(0.0, 1.0, 0.0), 0.9, 1.4)
		if in_water and linear_velocity.length() > 2.5:
			water_clock -= delta
			if water_clock <= 0.0:
				water_clock = 0.08
				effects.spawn_spark(global_position + Vector3(randf_range(-0.8, 0.8), 0.25, randf_range(-0.8, 0.8)), 0.35, 3.0, Color("#4cc9f0"))
				effects.spawn_smoke(global_position + Vector3(0.0, 0.35, 0.0), 0.5, 0.9, Color(0.7, 0.88, 1.0, 0.35))
		if boosting and engine_on:
			_exhaust_fx_clock -= delta
			if _exhaust_fx_clock <= 0.0:
				_exhaust_fx_clock = 0.045
				var rear_p: Vector3 = global_position - fwd * 2.15 + Vector3(0.0, 0.55, 0.0)
				effects.spawn_spark(rear_p, 0.26, 4.8, Color("#fb923c"))
				effects.spawn_spark(rear_p, 0.20, 3.6, Color("#facc15"))
		if drifting and absf(v_long) > 3.5:
			_drift_fx_clock -= delta
			if _drift_fx_clock <= 0.0:
				_drift_fx_clock = 0.07
				var tire_p: Vector3 = global_position - fwd * 1.3 + Vector3(randf_range(-0.9, 0.9), 0.2, randf_range(-0.4, 0.4))
				effects.spawn_smoke(tire_p, 0.55, 1.6, Color(0.68, 0.58, 0.46, 0.45))
				effects.spawn_spark(tire_p, 0.24, 3.5, Color("#f59e0b"))


func _physics_process(delta: float) -> void:
	if not alive:
		return
	if networked and NetworkManager.is_online and not NetworkManager.is_server:
		if network_peer_id != NetworkManager.get_local_peer_id():
			return
		_prev_vel = linear_velocity
		return
	_prev_vel = linear_velocity
	_update_zones(delta)
	if not is_player:
		_compute_ai_controls(delta)


func _update_zones(delta: float) -> void:
	in_water = false
	var inside_hole: bool = false
	var pos2 := Vector2(global_position.x, global_position.z)
	for z in ChoconesConfig.ZONES:
		var zpos: Vector2 = z["pos"]
		var zr: float = float(z["r"])
		if pos2.distance_to(zpos) >= zr:
			continue
		if z["type"] == "water":
			in_water = true
		else:
			inside_hole = true
			if not in_hole and global_position.y < 0.9:
				linear_velocity.y = 8.4
				angular_velocity.y += randf_range(-1.5, 1.5)
				apply_damage(12.0, global_position, false)
				if is_player:
					status_message.emit("[!] BACHE! (-12 HP)", Color("#ffb300"))
	in_hole = inside_hole
	var surface: Dictionary = TerrainSetup.get_surface_at(global_position.x, global_position.z)
	surface_id = String(surface["id"])
	var lava_dps: float = float(surface.get("damage_per_second", 0.0))
	if lava_dps > 0.0:
		_lava_damage_clock += delta
		apply_damage(lava_dps * delta, global_position, false)
		if is_player and _lava_damage_clock >= 1.0:
			_lava_damage_clock = 0.0
			status_message.emit("LAVA: DAÑO CONTINUO", Color("#ff6b35"))
	else:
		_lava_damage_clock = 0.0


func _pick_ai_target() -> VehicleBody:
	# Prioritise whoever attacked us recently, otherwise engage the closest
	# living vehicle - enemy or player alike.
	if aggro_timer > 0.0 and last_attacker != null and is_instance_valid(last_attacker) and last_attacker.alive and last_attacker != self:
		return last_attacker
	var best: VehicleBody = null
	var best_score: float = INF
	var pool: Array[VehicleBody] = vehicles_ref
	if pool.is_empty() and player_ref != null and is_instance_valid(player_ref):
		pool = [player_ref]
	for other in pool:
		if other == null or not is_instance_valid(other) or other == self or not other.alive:
			continue
		var d: float = global_position.distance_to(other.global_position)
		if d > 150.0:
			continue
		var score: float = d
		if other.is_player:
			score -= 4.0 # mild bias toward the main car, but not exclusive
		if other.health_pct < 45.0:
			score -= 6.0 # finish weakened targets
		if score < best_score:
			best_score = score
			best = other
	return best if best != null else player_ref


func _compute_ai_controls(delta: float) -> void:
	if not has_status("armour") and (has_status("stun") or has_status("float")):
		ctrl_throttle = 0.0
		ctrl_brake = 0.0
		ctrl_steer *= 0.5
		return
	if has_status("confused"):
		var phase: float = float(Time.get_ticks_msec()) * 0.004 + float(get_instance_id() % 997)
		ctrl_throttle = 0.35
		ctrl_brake = 0.0
		ctrl_steer = sin(phase) * 0.9
		return
	aggro_timer = maxf(0.0, aggro_timer - delta)
	ai_target_timer -= delta
	if ai_target_timer <= 0.0:
		ai_target_timer = ChoconesConfig.AI_TARGET_REFRESH
		ai_target = _pick_ai_target()

	var target_pos := Vector3.ZERO
	var has_target: bool = false
	if ai_target != null and is_instance_valid(ai_target) and ai_target.alive:
		target_pos = ai_target.global_position
		has_target = true
	elif player_ref != null and is_instance_valid(player_ref) and player_ref.alive:
		target_pos = player_ref.global_position
		has_target = true

	var to_target: Vector3 = target_pos - global_position
	var dist_to_target: float = to_target.length()
	var desired_dir := Vector2(to_target.x, to_target.z)

	var bound: float = ChoconesConfig.WORLD_HALF - 18.0
	if absf(global_position.x) > bound or absf(global_position.z) > bound:
		desired_dir = Vector2(-global_position.x, -global_position.z)

	var fwd3: Vector3 = -global_transform.basis.z
	var fwd2 := Vector2(fwd3.x, fwd3.z).normalized()
	var desired_n: Vector2 = desired_dir.normalized() if desired_dir.length_squared() > 0.001 else fwd2
	var angle_diff: float = fwd2.angle_to(desired_n)

	# 3-ray obstacle avoidance feelers so AI steers cleanly around trees, rocks, and earth walls!
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var avoid_bias: float = 0.0
	var center_blocked: bool = false
	var ray_origin: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)
	var exclude_rids: Array[RID] = [get_rid()]
	for ray_cfg in [[-0.48, -1.0], [0.0, 0.0], [0.48, 1.0]]:
		var rdir: Vector3 = (fwd3.rotated(Vector3.UP, float(ray_cfg[0]))).normalized()
		var q := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + rdir * 11.5)
		q.exclude = exclude_rids
		var hit: Dictionary = space_state.intersect_ray(q)
		if not hit.is_empty():
			var collider: Object = hit["collider"]
			if collider is Node and (collider as Node).name == "OpenWorldTerrainCollision":
				continue
			if collider == player_ref:
				continue
			var d: float = ray_origin.distance_to(hit["position"])
			var weight: float = clampf(1.0 - d / 11.5, 0.15, 1.0)
			if absf(float(ray_cfg[1])) < 0.1:
				center_blocked = d < 6.5
			else:
				avoid_bias += float(ray_cfg[1]) * weight * 1.4

	if linear_velocity.length() < 2.2 and engine_on and heal_timer <= 0.0:
		_ai_stuck_timer += delta
	else:
		_ai_stuck_timer = maxf(0.0, _ai_stuck_timer - delta * 2.5)

	if _ai_stuck_timer > 0.55:
		ctrl_throttle = -0.95
		ctrl_brake = 0.0
		ctrl_steer = _ai_unstuck_dir
		if _ai_stuck_timer > 1.35:
			_ai_stuck_timer = 0.0
			_ai_unstuck_dir *= -1.0
	else:
		var steer_cmd: float = angle_diff * 1.4 + avoid_bias
		if center_blocked and absf(avoid_bias) < 0.2:
			steer_cmd += _ai_unstuck_dir * 0.9
		ctrl_steer = clampf(steer_cmd, -1.0, 1.0)
		ctrl_throttle = 1.0 if (absf(angle_diff) < 1.9 and engine_on) else 0.45
		ctrl_brake = 0.0
	ctrl_handbrake = false
	ctrl_boost = false

	if has_target and not freeze:
		if dist_to_target < 48.0 and absf(angle_diff) < 0.28:
			if cd_arcane <= 0.0 and energy >= ChoconesConfig.ARCANE_COST and randf() < delta * 0.40:
				try_cast_arcane()
			elif cd_weapon <= 0.0 and randf() < delta * 2.0:
				try_fire_weapon()
		if health_pct < 60.0 and cd_shield <= 0.0 and dist_to_target < 36.0 and randf() < delta * 0.55:
			try_activate_shield()
		if health_pct < 50.0 and cd_earth <= 0.0 and dist_to_target < 28.0 and randf() < delta * 0.30:
			try_raise_earth_wall(false)
		if health_pct < 38.0 and cd_heal <= 0.0 and randf() < delta * 0.25:
			start_healing()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not alive:
		return

	var dt: float = state.step
	var fwd: Vector3 = -state.transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right: Vector3 = state.transform.basis.x
	right.y = 0.0
	right = right.normalized()

	var vel: Vector3 = state.linear_velocity
	var v_long: float = vel.dot(fwd)
	var v_lat: float = vel.dot(right)

	var surface: Dictionary = TerrainSetup.get_surface_at(state.transform.origin.x, state.transform.origin.z)
	var mu: float = float(surface["friction"]) * (0.55 if in_water else 1.0) * (0.5 + 0.5 * wheel_health()) * weather_traction * traction_mult
	var steer_max: float = 0.72 / (1.0 + absf(v_long) * 0.035)
	var target_steer: float = clampf(ctrl_steer, -1.0, 1.0) * steer_max
	steer_angle = lerpf(steer_angle, target_steer, minf(1.0, dt * 8.0))
	if absf(ctrl_steer) < 0.05:
		steer_angle *= pow(0.002, dt)

	var handbrake: bool = ctrl_handbrake
	var drive_acc: float = 0.0
	if engine_on:
		var base_power: float = 30.0 if is_player else ai_power
		drive_acc = clampf(ctrl_throttle, -1.0, 1.0) * base_power
	if boosting and engine_on:
		drive_acc += 24.0
		if effects != null and randf() < dt * 35.0:
			var rear: Vector3 = state.transform.origin - fwd * 2.1 + Vector3(0.0, 0.45, 0.0)
			effects.spawn_spark(rear, 0.28, 3.2, Color("#4cc9f0"))

	var brake_acc: float = clampf(ctrl_brake, 0.0, 1.0) * 24.0 * signf(v_long) if absf(v_long) > 0.2 else 0.0
	tc_active = false
	if tc_enabled and is_player:
		var max_drive: float = mu * 23.0
		if absf(drive_acc) > max_drive:
			drive_acc = signf(drive_acc) * max_drive
			tc_active = true
		if absf(v_lat) > 2.4:
			drive_acc *= maxf(0.35, 1.0 - (absf(v_lat) - 2.4) / 10.0)
			tc_active = true

	var a_long: float = drive_acc - brake_acc
	var max_lat: float = mu * 42.0 * (0.22 if handbrake else 1.0)
	var a_lat: float = clampf(-v_lat / maxf(dt, 0.001), -max_lat, max_lat)

	var acc_vec: Vector3 = fwd * a_long + right * a_lat
	vel.x += acc_vec.x * dt
	vel.z += acc_vec.z * dt

	var horiz := Vector2(vel.x, vel.z)
	var cap: float = max_speed + (9.0 if boosting else 0.0)
	if has_status("slow"):
		cap *= 0.55
	if horiz.length() > cap:
		horiz = horiz.normalized() * cap
		vel.x = horiz.x
		vel.z = horiz.y

	var pos_x: float = state.transform.origin.x
	var pos_z: float = state.transform.origin.z
	if absf(pos_x) > ChoconesConfig.WORLD_HALF:
		vel.x -= signf(pos_x) * 24.0 * dt
	if absf(pos_z) > ChoconesConfig.WORLD_HALF:
		vel.z -= signf(pos_z) * 24.0 * dt

	if terrain != null:
		var ground_h: float = terrain.data.get_height(state.transform.origin)
		if not is_nan(ground_h):
			if state.transform.origin.y < ground_h + 0.02:
				var xf := state.transform
				xf.origin.y = ground_h + 0.02
				state.transform = xf
				if vel.y < 0.0:
					vel.y = 0.0
			if state.transform.origin.y <= ground_h + 0.25 and vel.y <= 0.5:
				var nrm: Vector3 = terrain.data.get_normal(state.transform.origin)
				if not is_nan(nrm.y) and nrm.y > 0.35:
					var horiz_v := Vector3(vel.x, 0.0, vel.z)
					var slope_y: float = -(horiz_v.x * nrm.x + horiz_v.z * nrm.z) / maxf(nrm.y, 0.35)
					vel.y = lerpf(vel.y, clampf(slope_y, -14.0, 14.0), minf(1.0, dt * 16.0))

	state.linear_velocity = vel

	var desired_yaw: float = -v_long * tan(steer_angle) / 2.6
	var gain: float = 0.35 if handbrake else (0.90 if drift_assist else 0.65)
	var yaw: float = state.angular_velocity.y
	yaw += (desired_yaw - yaw) * gain * minf(1.0, dt * 7.5)
	if handbrake and absf(v_long) > 2.5:
		yaw += -signf(steer_angle if absf(steer_angle) > 0.05 else 0.01) * signf(v_long) * 1.4 * dt
	state.angular_velocity = Vector3(0.0, clampf(yaw, -3.8, 3.8), 0.0)

	slip_speed = absf(v_lat)
	drifting = handbrake or absf(v_lat) > 2.5
	if drifting and absf(v_long) > 4.5 and audio != null and is_player:
		audio.play_skid()

	for i in state.get_contact_count():
		var col_obj: Object = state.get_contact_collider_object(i)
		if not (col_obj is Node3D):
			continue
		var other := col_obj as Node3D
		var contact_world: Vector3 = state.transform.origin + state.get_contact_local_position(i)
		var contact_nrm: Vector3 = state.get_contact_local_normal(i)
		var imp: float = state.get_contact_impulse(i).length()
		var closing: float = imp / maxf(mass, 1.0)
		if col_obj is VehicleBody:
			var other_car := col_obj as VehicleBody
			closing = maxf(closing, (_prev_vel - other_car._prev_vel).length() * 0.65)
			if shield_timer > 0.0:
				var repel: Vector3 = (other_car.global_position - global_position)
				repel.y = 0.0
				if repel.length_squared() > 0.01:
					other_car.linear_velocity += repel.normalized() * 11.0 + Vector3(0.0, 2.5, 0.0)
			if closing > 2.4:
				vehicle_collision.emit(self, other, contact_world, closing)
		else:
			if other.name == "OpenWorldTerrainCollision" or other.is_in_group("terrain") or other.is_in_group("drivable") or contact_nrm.y > 0.45:
				continue
			var normal_spd: float = maxf(0.0, -_prev_vel.dot(contact_nrm))
			closing = maxf(closing, normal_spd)
			if world_props != null and closing > 4.5:
				world_props.damage_at_point(contact_world, 2.0, closing * 7.5, _prev_vel, true, self)
			if combat != null and closing > 4.5:
				combat.damage_wall_at(contact_world, 1.8, closing * 5.0, _prev_vel)
			if closing > 4.5:
				vehicle_collision.emit(self, other, contact_world, closing)
