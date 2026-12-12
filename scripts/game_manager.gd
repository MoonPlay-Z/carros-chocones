class_name GameManager
extends Node3D

## Core game loop, arena/design prop generation, vehicle spawning, collision priority,
## camera rig (CHASE / HOOD / ARENA), input routing, skill progression, and HUD sync.

const SAVE_PATH: String = "user://chocones_save.cfg"
const HORIZON_BACKDROP_SCRIPT = preload("res://scripts/horizon_backdrop.gd")

var state: int = ChoconesConfig.GameState.MENU
var cam_mode: int = ChoconesConfig.CameraMode.CHASE
var player: VehicleBody = null
var vehicles: Array[VehicleBody] = []

@onready var camera: Camera3D = $Camera3D
@onready var terrain: Terrain3D = $Terrain3D
@onready var sun_light: DirectionalLight3D = $DirectionalLight3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var player_spawner: MultiplayerSpawner = $PlayersSpawner

var audio: AudioEngine
var effects: EffectsManager
var combat: CombatSystem
var world_props: WorldProps
var terrain_damage: TerrainDamageSystem
var weather: WeatherSystem
var hud: ChoconesHUD

var selected_model: int = 0
var selected_character: int = 0
var selected_base: int = 0
var selected_build: int = 0
var selected_difficulty: String = "normal"

var score: int = 0
var best_score: int = 0
var round_num: int = 1
var round_timer: float = -1.0
var transition_timer: float = 0.0
var boost_fuel: float = 100.0
var combo_mult: float = 1.0
var combo_timer: float = 0.0
var skill_xp: int = 0

var _menu_orbit_angle: float = 0.0
var _cam_pos_smooth: Vector3 = Vector3(0.0, 14.0, 22.0)
var _cam_look_smooth: Vector3 = Vector3.ZERO
var _camera_shake_strength: float = 0.0
var _camera_shake_time: float = 0.0
var _camera_shake_duration: float = 0.0
var _pair_hit_cd: Dictionary = {}
var _fire_tornado_node: Node3D = null
var _floating_rocks: Array[Node3D] = []
var _lightning_arc: MeshInstance3D = null
var _lightning_cd: float = 0.0
var _water_jet_clock: float = 0.0
var _barrier_tex: Texture2D = null
var _rune_tex: Texture2D = null
var _remote_input_sequences: Dictionary = {}
var _remote_fire_sequences: Dictionary = {}
var _remote_ability_sequences: Dictionary = {}
var _remote_fire_timestamps: Dictionary = {}
var _remote_ability_timestamps: Dictionary = {}
var _network_snapshot_timer: float = 0.0


func _ready() -> void:
	add_to_group("game_manager")
	player_spawner.spawn_function = _create_spawned_vehicle
	get_viewport().use_occlusion_culling = true
	_load_save()

	audio = AudioEngine.new()
	add_child(audio)

	effects = EffectsManager.new()
	add_child(effects)

	combat = CombatSystem.new()
	add_child(combat)

	world_props = WorldProps.new()
	add_child(world_props)

	weather = WeatherSystem.new()
	add_child(weather)

	hud = ChoconesHUD.new()
	add_child(hud)

	TerrainSetup.configure_terrain(terrain, camera, null, self)
	terrain_damage = TerrainDamageSystem.new()
	add_child(terrain_damage)
	var terrain_collision := get_node_or_null("OpenWorldTerrainCollision/TerrainHeightShape") as CollisionShape3D
	if terrain_collision != null and terrain_collision.shape is HeightMapShape3D:
		terrain_damage.setup(terrain, terrain_collision.shape as HeightMapShape3D)
	add_child(HORIZON_BACKDROP_SCRIPT.new())
	weather.setup(world_env, sun_light, audio)

	world_props.effects = effects
	world_props.audio = audio
	world_props.weather = weather
	world_props.populate(terrain)

	combat.terrain = terrain
	combat.surface_damage = terrain_damage
	combat.effects = effects
	combat.audio = audio
	combat.world_props = world_props
	combat.player_hit_confirmed.connect(_on_player_hit_confirmed)

	_build_plaza_arena()
	_build_design_props()
	_connect_hud()
	NetworkManager.status_changed.connect(hud.set_network_status)
	NetworkManager.peer_joined.connect(_on_network_peer_joined)
	NetworkManager.peer_left.connect(_on_network_peer_left)
	NetworkManager.session_closed.connect(_on_network_session_closed)
	_sync_hud_selection()

	state = ChoconesConfig.GameState.MENU
	hud.show_menu()


func _connect_hud() -> void:
	hud.set_bases(ChoconesConfig.BASES)
	hud.set_best_score(best_score)
	hud.start_pressed.connect(_start_match)
	hud.resume_pressed.connect(_resume_game)
	hud.restart_pressed.connect(_start_match)
	hud.menu_pressed.connect(_return_to_menu)
	hud.model_selected.connect(func(idx: int) -> void:
		selected_model = clampi(idx, 0, ChoconesConfig.CAR_MODELS.size() - 1)
		_sync_hud_selection()
	)
	hud.character_selected.connect(func(idx: int) -> void:
		selected_character = clampi(idx, 0, ChoconesConfig.CHARACTERS.size() - 1)
		_sync_hud_selection()
	)
	hud.base_selected.connect(func(idx: int) -> void:
		selected_base = clampi(idx, 0, ChoconesConfig.BASES.size() - 1)
		_sync_hud_selection()
	)
	hud.build_selected.connect(func(idx: int) -> void:
		selected_build = clampi(idx, 0, ChoconesConfig.BUILDS.size() - 1)
		_sync_hud_selection()
	)
	hud.difficulty_selected.connect(func(diff_key: String) -> void:
		if ChoconesConfig.DIFFICULTIES.has(diff_key):
			selected_difficulty = diff_key
		_sync_hud_selection()
	)
	hud.weapon_selected.connect(func(idx: int) -> void:
		if player != null and is_instance_valid(player) and state == ChoconesConfig.GameState.PLAYING:
			if idx < 0:
				player.cycle_weapon(1)
			else:
				player.select_weapon(idx)
	)
	hud.ability_pressed.connect(func(slot: int) -> void:
		_trigger_player_ability(slot)
	)
	hud.shield_pressed.connect(func() -> void:
		_trigger_universal_ability(-2)
	)
	hud.wall_pressed.connect(func() -> void:
		_trigger_universal_ability(-3)
	)
	hud.arcane_pressed.connect(func() -> void:
		if player != null and is_instance_valid(player) and state == ChoconesConfig.GameState.PLAYING:
			if player.try_cast_arcane():
				hud.trigger_reticle_fire()
	)
	hud.heal_pressed.connect(func() -> void:
		if player != null and is_instance_valid(player) and state == ChoconesConfig.GameState.PLAYING:
			player.start_healing()
	)
	hud.reload_pressed.connect(func() -> void:
		if player != null and is_instance_valid(player) and state == ChoconesConfig.GameState.PLAYING:
			player.start_reload()
	)
	hud.camera_pressed.connect(_cycle_camera)
	hud.weather_pressed.connect(_cycle_weather)
	hud.mute_pressed.connect(_toggle_mute)
	hud.pause_pressed.connect(_toggle_pause)
	hud.host_requested.connect(_host_network_game)
	hud.join_requested.connect(_join_network_game)
	hud.disconnect_requested.connect(NetworkManager.disconnect_from_game)


func _host_network_game(port: int) -> void:
	NetworkManager.host_game(port)


func _join_network_game(address: String, port: int) -> void:
	NetworkManager.join_game(address, port)


func _on_network_session_closed() -> void:
	_remote_input_sequences.clear()
	_remote_fire_sequences.clear()
	_remote_ability_sequences.clear()
	_remote_fire_timestamps.clear()
	_remote_ability_timestamps.clear()
	_clear_vehicles()
	combat.reset_all()
	effects.reset_all()
	terrain_damage.reset_all()
	state = ChoconesConfig.GameState.MENU
	hud.show_menu()


func _on_network_peer_joined(peer_id: int) -> void:
	if not NetworkManager.is_server:
		return
	if NetworkManager.match_started:
		NetworkManager.send_match_started(peer_id, NetworkManager.world_seed, selected_difficulty)
		_spawn_network_player(peer_id)
		world_props.send_network_snapshot(peer_id)
		NetworkManager.send_terrain_snapshot(peer_id, terrain_damage.make_network_snapshot())


func _on_network_peer_left(peer_id: int) -> void:
	if not NetworkManager.is_server:
		return
	for i in range(vehicles.size() - 1, -1, -1):
		var vehicle: VehicleBody = vehicles[i]
		if vehicle.network_peer_id != peer_id:
			continue
		combat.clear_owner_refs(vehicle)
		vehicles.remove_at(i)
		vehicle.queue_free()
	_refresh_vehicle_references()


func on_remote_match_started(seed_value: int, difficulty: String) -> void:
	if not NetworkManager.is_online or NetworkManager.is_server:
		return
	NetworkManager.world_seed = seed_value
	if ChoconesConfig.DIFFICULTIES.has(difficulty):
		selected_difficulty = difficulty
		hud.set_selected_difficulty(difficulty)
	combat.reset_all()
	effects.reset_all()
	world_props.reset_all_props()
	terrain_damage.reset_all()
	state = ChoconesConfig.GameState.PLAYING
	round_num = 1
	round_timer = -1.0
	hud.show_playing()
	hud.show_banner("RONDA 1", "¡Destruye a los rivales!", 2.4)


func apply_remote_input(peer_id: int, sequence: int, throttle: float, steer: float, brake: float, handbrake: bool, boost: bool, aim: Vector3, weapon_index: int) -> void:
	if not NetworkManager.is_server or state != ChoconesConfig.GameState.PLAYING:
		return
	var last_sequence: int = int(_remote_input_sequences.get(peer_id, -1))
	if sequence <= last_sequence:
		return
	_remote_input_sequences[peer_id] = sequence
	var vehicle := _get_vehicle_for_peer(peer_id)
	if vehicle == null or not vehicle.alive:
		return
	vehicle.ctrl_throttle = clampf(throttle, -1.0, 1.0)
	vehicle.ctrl_steer = clampf(steer, -1.0, 1.0)
	vehicle.ctrl_brake = clampf(brake, 0.0, 1.0)
	vehicle.ctrl_handbrake = handbrake
	vehicle.boosting = boost
	vehicle.active_weapon = clampi(weapon_index, 0, ChoconesConfig.WEAPONS.size() - 1)
	if aim.distance_to(vehicle.global_position) <= ChoconesConfig.PROJECTILE_MAX_RANGE * 2.0:
		vehicle.aim_world_pos = aim
		vehicle.has_mouse_aim = true


func apply_network_match_state(state_value: int, round_value: int, timer_value: float, score_value: int, best_value: int, combo_value: float, combo_remaining: float, difficulty: String) -> void:
	if not NetworkManager.is_online or NetworkManager.is_server:
		return
	round_num = round_value
	round_timer = timer_value
	score = score_value
	best_score = best_value
	combo_mult = combo_value
	combo_timer = combo_remaining
	if ChoconesConfig.DIFFICULTIES.has(difficulty):
		selected_difficulty = difficulty
	var next_state: int = state_value
	NetworkManager.match_started = next_state != ChoconesConfig.GameState.MENU
	if next_state == state:
		return
	state = next_state
	match state:
		ChoconesConfig.GameState.PLAYING:
			hud.show_playing()
		ChoconesConfig.GameState.TRANSITION:
			transition_timer = 2.4
			hud.show_banner("¡RONDA %d COMPLETADA!" % (round_num), "Siguiente oleada en camino...", 2.2)
		ChoconesConfig.GameState.OVER:
			hud.show_game_over("PARTIDA TERMINADA", score, best_score, round_num, false)
		ChoconesConfig.GameState.MENU:
			hud.show_menu()


func handle_remote_fire(peer_id: int, sequence: int, timestamp_usec: int, weapon_index: int, aim_position: Vector3) -> void:
	if not NetworkManager.is_server or state != ChoconesConfig.GameState.PLAYING:
		NetworkManager.reject_shot(peer_id, sequence)
		return
	var last_sequence: int = int(_remote_fire_sequences.get(peer_id, -1))
	var last_timestamp: int = int(_remote_fire_timestamps.get(peer_id, -1))
	if sequence <= last_sequence or timestamp_usec <= last_timestamp or timestamp_usec <= 0:
		NetworkManager.reject_shot(peer_id, sequence)
		return
	_remote_fire_sequences[peer_id] = sequence
	_remote_fire_timestamps[peer_id] = timestamp_usec
	var vehicle := _get_vehicle_for_peer(peer_id)
	if (
		vehicle == null
		or not vehicle.alive
		or weapon_index < 0
		or weapon_index >= ChoconesConfig.WEAPONS.size()
		or not aim_position.is_finite()
	):
		NetworkManager.reject_shot(peer_id, sequence)
		return
	if aim_position.distance_to(vehicle.global_position) > ChoconesConfig.PROJECTILE_MAX_RANGE * 2.0:
		NetworkManager.reject_shot(peer_id, sequence)
		return
	vehicle.aim_world_pos = aim_position
	if not vehicle.try_fire_weapon_authoritative(weapon_index, aim_position, peer_id, sequence):
		NetworkManager.reject_shot(peer_id, sequence)


func handle_remote_ability(peer_id: int, sequence: int, timestamp_usec: int, slot: int, aim_position: Vector3) -> void:
	if not NetworkManager.is_server or state != ChoconesConfig.GameState.PLAYING:
		NetworkManager.reject_ability(peer_id, sequence)
		return
	var last_sequence: int = int(_remote_ability_sequences.get(peer_id, -1))
	var last_timestamp: int = int(_remote_ability_timestamps.get(peer_id, -1))
	if sequence <= last_sequence or timestamp_usec <= last_timestamp or timestamp_usec <= 0:
		NetworkManager.reject_ability(peer_id, sequence)
		return
	_remote_ability_sequences[peer_id] = sequence
	_remote_ability_timestamps[peer_id] = timestamp_usec
	var vehicle := _get_vehicle_for_peer(peer_id)
	if vehicle == null or not vehicle.alive or not aim_position.is_finite():
		NetworkManager.reject_ability(peer_id, sequence)
		return
	var aim_distance: float = aim_position.distance_to(vehicle.global_position)
	if aim_distance <= ChoconesConfig.PROJECTILE_MAX_RANGE * 2.0:
		vehicle.aim_world_pos = aim_position
		vehicle.has_mouse_aim = true
	var ability_used: bool
	if slot == -1:
		ability_used = vehicle.try_cast_arcane_authoritative(peer_id, sequence)
	elif slot == -2:
		ability_used = vehicle.try_activate_shield()
	elif slot == -3:
		ability_used = vehicle.try_raise_earth_wall(false, aim_position)
	elif slot >= 0 and slot < 3:
		ability_used = vehicle.try_use_ability_authoritative(slot, peer_id, sequence)
	else:
		ability_used = false
	if not ability_used:
		NetworkManager.reject_ability(peer_id, sequence)
	else:
		_broadcast_vehicle_ability_states()


func receive_authoritative_shot(owner_id: int, sequence: int, weapon_index: int, origin: Vector3, direction: Vector3) -> void:
	if not NetworkManager.is_server and owner_id == NetworkManager.get_local_peer_id() and player != null and is_instance_valid(player):
		player.reconcile_predicted_fire(sequence, true)
	if combat != null:
		combat.receive_authoritative_shot(owner_id, sequence, weapon_index, origin, direction)


func apply_network_vehicle_ability_state(peer_id: int, snapshot: Dictionary) -> void:
	if NetworkManager.is_server:
		return
	var vehicle := _get_vehicle_for_peer(peer_id)
	if vehicle != null:
		vehicle.apply_network_ability_state(snapshot)


func _broadcast_vehicle_ability_states() -> void:
	if not NetworkManager.is_online or not NetworkManager.is_server:
		return
	for vehicle in vehicles:
		if is_instance_valid(vehicle) and vehicle.network_peer_id > 0:
			NetworkManager.broadcast_vehicle_ability_state(vehicle.network_peer_id, vehicle.get_network_ability_state())


func receive_authoritative_arcane(owner_id: int, sequence: int, origin: Vector3, direction: Vector3) -> void:
	if combat != null:
		combat.receive_authoritative_arcane(owner_id, sequence, origin, direction)


func reject_predicted_shot(sequence: int) -> void:
	if combat != null:
		combat.reject_predicted_shot(sequence)
	if player != null and is_instance_valid(player):
		player.reconcile_predicted_fire(sequence, false)


func reject_predicted_ability(sequence: int) -> void:
	if combat != null:
		combat.reject_predicted_shot(sequence)
	if player != null and is_instance_valid(player):
		player.reconcile_predicted_fire(sequence, false)
		hud.show_toast("Habilidad no disponible", Color("#f87171"))


func render_network_explosion(position: Vector3, radius: float, shake: float) -> void:
	if combat != null:
		combat.remove_network_mines_near(position, radius)
	if effects != null:
		effects.spawn_explosion(position)
	if audio != null:
		audio.play_explode()
	if player != null and is_instance_valid(player):
		var distance: float = player.global_position.distance_to(position)
		var falloff: float = clampf(1.0 - distance / maxf(radius * 4.0, 1.0), 0.0, 1.0)
		if falloff > 0.0:
			request_camera_shake(shake * falloff)


func render_network_wall(center: Vector3, direction: Vector3, lifetime: float) -> void:
	if combat != null:
		combat.spawn_network_wall(center, direction, lifetime)


func render_network_deployable(kind: String, position: Vector3, velocity: Vector3, lifetime: float) -> void:
	if combat != null:
		combat.spawn_network_deployable(kind, position, velocity, lifetime)


func _get_vehicle_for_peer(peer_id: int) -> VehicleBody:
	for vehicle in vehicles:
		if is_instance_valid(vehicle) and vehicle.network_peer_id == peer_id:
			return vehicle
	return null


func _sync_hud_selection() -> void:
	hud.set_selected_model(selected_model)
	hud.set_selected_character(selected_character)
	hud.set_selected_base(selected_base)
	hud.set_selected_build(selected_build)
	hud.set_selected_difficulty(selected_difficulty)
	hud.update_selection_info(
		ChoconesConfig.CAR_MODELS[selected_model],
		ChoconesConfig.CHARACTERS[selected_character],
		ChoconesConfig.BASES[selected_base],
		ChoconesConfig.BUILDS[selected_build]
	)


func _build_plaza_arena() -> void:
	var arena_root := Node3D.new()
	arena_root.name = "PlazaArena"
	add_child(arena_root)

	_barrier_tex = RefVisuals.make_chevron_barrier_texture()
	_rune_tex = RefVisuals.make_rune_texture()
	var paving_tex := RefVisuals.make_paving_texture()

	# Sky Aurora Borealis (elementos.jpeg / pantalla menu.jpeg)
	RefVisuals.build_aurora_sky(arena_root)

	# Central stone paving arena floor (texturas 1.jpeg)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = paving_tex
	floor_mat.albedo_color = Color(0.92, 0.90, 0.86)
	floor_mat.roughness = 0.88
	floor_mat.uv1_scale = Vector3(18.0, 18.0, 1.0)
	var floor_disc := MeshInstance3D.new()
	var fcm := CylinderMesh.new()
	fcm.top_radius = 25.0
	fcm.bottom_radius = 25.0
	fcm.height = 0.04
	fcm.radial_segments = 36
	floor_disc.mesh = fcm
	floor_disc.material_override = floor_mat
	floor_disc.position = Vector3(0.0, 0.01, 0.0)
	floor_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena_root.add_child(floor_disc)

	# Concrete perimeter barriers with yellow >>> chevrons (modelos figura.jpeg / texturas 1.jpeg)
	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_texture = _barrier_tex
	curb_mat.roughness = 0.85
	curb_mat.uv1_scale = Vector3(4.0, 1.0, 1.0)

	var half: float = ChoconesConfig.ARENA_HALF
	var seg_configs: Array[Dictionary] = [
		{"pos": Vector3(-16.0, 0.55, -half), "size": Vector3(16.0, 1.1, 1.2)},
		{"pos": Vector3(16.0, 0.55, -half), "size": Vector3(16.0, 1.1, 1.2)},
		{"pos": Vector3(-16.0, 0.55, half), "size": Vector3(16.0, 1.1, 1.2)},
		{"pos": Vector3(16.0, 0.55, half), "size": Vector3(16.0, 1.1, 1.2)},
		{"pos": Vector3(-half, 0.55, -16.0), "size": Vector3(1.2, 1.1, 16.0)},
		{"pos": Vector3(-half, 0.55, 16.0), "size": Vector3(1.2, 1.1, 16.0)},
		{"pos": Vector3(half, 0.55, -16.0), "size": Vector3(1.2, 1.1, 16.0)},
		{"pos": Vector3(half, 0.55, 16.0), "size": Vector3(1.2, 1.1, 16.0)},
	]
	for cfg in seg_configs:
		_spawn_static_box(arena_root, cfg["pos"], cfg["size"], Vector3.ZERO, curb_mat)

	# 4 Stadium Light Towers at plaza corners (modelos figura.jpeg)
	for corner in [
		{"pos": Vector3(-22.5, 0.0, -22.5), "yaw": PI * 0.25},
		{"pos": Vector3(22.5, 0.0, -22.5), "yaw": -PI * 0.25},
		{"pos": Vector3(-22.5, 0.0, 22.5), "yaw": PI * 0.75},
		{"pos": Vector3(22.5, 0.0, 22.5), "yaw": -PI * 0.75},
	]:
		RefVisuals.build_light_tower(arena_root, corner["pos"], corner["yaw"])

	# 8 destructible perimeter lanterns (Faro / Linterna Perimetral)
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.45, 0.43, 0.40)
	stone_mat.roughness = 0.90
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.38, 0.24, 0.14)
	wood_mat.roughness = 0.85
	var lamp_glow := StandardMaterial3D.new()
	lamp_glow.albedo_color = Color(1.0, 0.88, 0.55)
	lamp_glow.emission_enabled = true
	lamp_glow.emission = Color(1.0, 0.78, 0.35)
	lamp_glow.emission_energy_multiplier = 3.2

	var lamp_body := StaticBody3D.new()
	lamp_body.name = "PlazaLampColliders"
	arena_root.add_child(lamp_body)

	var lamp_angles: Array[float] = [0.35, 1.22, 1.92, 2.79, 3.49, 4.36, 5.06, 5.93]
	for ang in lamp_angles:
		var lx: float = cos(ang) * 21.5
		var lz: float = sin(ang) * 21.5
		var lamp_root := Node3D.new()
		lamp_root.position = Vector3(lx, 0.0, lz)

		var pedestal := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.75, 1.1, 0.75)
		pedestal.mesh = pbox
		pedestal.material_override = stone_mat
		pedestal.position = Vector3(0.0, 0.55, 0.0)
		pedestal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp_root.add_child(pedestal)

		var post := MeshInstance3D.new()
		var wbox := BoxMesh.new()
		wbox.size = Vector3(0.32, 2.4, 0.32)
		post.mesh = wbox
		post.material_override = wood_mat
		post.position = Vector3(0.0, 2.3, 0.0)
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp_root.add_child(post)

		var bulb := MeshInstance3D.new()
		var lbox := BoxMesh.new()
		lbox.size = Vector3(0.56, 0.72, 0.56)
		bulb.mesh = lbox
		bulb.material_override = lamp_glow
		bulb.position = Vector3(0.0, 3.8, 0.0)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp_root.add_child(bulb)

		var cap := MeshInstance3D.new()
		var cpyr := CylinderMesh.new()
		cpyr.top_radius = 0.05
		cpyr.bottom_radius = 0.55
		cpyr.height = 0.45
		cpyr.radial_segments = 4
		cap.mesh = cpyr
		cap.material_override = stone_mat
		cap.position = Vector3(0.0, 4.38, 0.0)
		cap.rotation.y = PI * 0.25
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp_root.add_child(cap)
		arena_root.add_child(lamp_root)

		var col := CollisionShape3D.new()
		var cshape := CylinderShape3D.new()
		cshape.radius = 0.45
		cshape.height = 4.6
		col.shape = cshape
		col.position = Vector3(lx, 2.3, lz)
		lamp_body.add_child(col)
		world_props.register_lamp(lamp_root, Vector3(lx, 0.0, lz), col)

	# Visual floor zones for water puddles & potholes from ChoconesConfig.ZONES
	for z in ChoconesConfig.ZONES:
		var zpos: Vector2 = z["pos"]
		var zr: float = float(z["r"])
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = zr
		cm.bottom_radius = zr
		cm.height = 0.06
		cm.radial_segments = 20
		var zmat := StandardMaterial3D.new()
		if z["type"] == "water":
			zmat.albedo_color = Color(0.14, 0.55, 0.85, 0.65)
			zmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			zmat.roughness = 0.12
		else:
			zmat.albedo_color = Color(0.10, 0.08, 0.07)
			zmat.roughness = 0.95
		disc.mesh = cm
		disc.material_override = zmat
		disc.position = Vector3(zpos.x, 0.03, zpos.y)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena_root.add_child(disc)

	# Summoning Runes + beacons at the 4 fixed BASES (elementos.jpeg / texturas 1.jpeg)
	for b in ChoconesConfig.BASES:
		var bp: Vector2 = b["pos"]
		var bh: float = _get_terrain_height(bp.x, bp.y)
		RefVisuals.build_elemental_altar(arena_root, Vector3(bp.x, bh, bp.y), _rune_tex, b["color"])

	_build_biome_landmarks(arena_root)


func _build_biome_landmarks(parent: Node3D) -> void:
	# NW Volcanic biome: glowing lava pools & crater ring near (-148, -148)
	var lava_mat := StandardMaterial3D.new()
	lava_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lava_mat.albedo_color = Color(1.0, 0.42, 0.08)
	lava_mat.emission_enabled = true
	lava_mat.emission = Color(1.0, 0.30, 0.04)
	lava_mat.emission_energy_multiplier = 3.2
	for lp in [Vector2(-118, -96), Vector2(-95, -128), Vector2(-148, -148)]:
		var lh: float = _get_terrain_height(lp.x, lp.y)
		var pool := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 8.5 if lp.x < -130 else 6.0
		pm.bottom_radius = pm.top_radius
		pm.height = 0.25
		pool.mesh = pm
		pool.material_override = lava_mat
		pool.position = Vector3(lp.x, lh + 0.12, lp.y)
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(pool)

	# NE Glacier / Ice biome: a low-traction frozen lake with surrounding crystal spires.
	var lake_mat := StandardMaterial3D.new()
	lake_mat.albedo_color = Color(0.35, 0.77, 0.94, 0.62)
	lake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lake_mat.emission_enabled = true
	lake_mat.emission = Color(0.10, 0.48, 0.78)
	lake_mat.emission_energy_multiplier = 0.55
	lake_mat.roughness = 0.12
	var lake := MeshInstance3D.new()
	var lake_mesh := CylinderMesh.new()
	lake_mesh.top_radius = 22.0
	lake_mesh.bottom_radius = 22.0
	lake_mesh.height = 0.08
	lake_mesh.radial_segments = 48
	lake.mesh = lake_mesh
	lake.material_override = lake_mat
	lake.position = Vector3(95.0, _get_terrain_height(95.0, -75.0) + 0.05, -75.0)
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(lake)

	var ice_mat := StandardMaterial3D.new()
	ice_mat.albedo_color = Color(0.55, 0.88, 1.0, 0.82)
	ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice_mat.emission_enabled = true
	ice_mat.emission = Color(0.25, 0.72, 0.98)
	ice_mat.emission_energy_multiplier = 0.8
	ice_mat.roughness = 0.15
	for ip in [Vector2(88, -88), Vector2(124, -108), Vector2(104, -135), Vector2(142, -82)]:
		var ih: float = _get_terrain_height(ip.x, ip.y)
		var spire := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.35
		cm.bottom_radius = 2.6
		cm.height = 11.5
		cm.radial_segments = 6
		spire.mesh = cm
		spire.material_override = ice_mat
		spire.position = Vector3(ip.x, ih + 5.2, ip.y)
		spire.rotation = Vector3(0.12, ip.x * 0.1, -0.08)
		spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(spire)

	# SE Desert / Arcane Ruins biome: sandstone arches & purple arcane obelisks
	var sand_mat := StandardMaterial3D.new()
	sand_mat.albedo_color = Color(0.78, 0.58, 0.36)
	sand_mat.roughness = 0.92
	var arc_mat := StandardMaterial3D.new()
	arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arc_mat.albedo_color = Color("#c084fc")
	arc_mat.emission_enabled = true
	arc_mat.emission = Color("#a855f7")
	arc_mat.emission_energy_multiplier = 3.0
	for dp in [Vector2(88, 86), Vector2(128, 112), Vector2(102, 138)]:
		var dh: float = _get_terrain_height(dp.x, dp.y)
		_spawn_static_box(parent, Vector3(dp.x - 3.0, dh + 3.0, dp.y), Vector3(1.5, 6.0, 1.5), Vector3.ZERO, sand_mat)
		_spawn_static_box(parent, Vector3(dp.x + 3.0, dh + 3.0, dp.y), Vector3(1.5, 6.0, 1.5), Vector3.ZERO, sand_mat)
		_spawn_static_box(parent, Vector3(dp.x, dh + 6.4, dp.y), Vector3(8.2, 1.2, 1.8), Vector3.ZERO, sand_mat)
		var beam := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.45
		bm.bottom_radius = 0.75
		bm.height = 14.0
		beam.mesh = bm
		beam.material_override = arc_mat
		beam.position = Vector3(dp.x, dh + 7.0, dp.y)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(beam)

	_build_biome_sign(parent, Vector2(-164.0, -158.0), "CALDERA VOLCÁNICA", "PELIGRO: LAVA", Color("#fb713d"))
	_build_biome_sign(parent, Vector2(151.0, -145.0), "GLACIAR", "LAGO DE BAJA TRACCIÓN", Color("#67d8ff"))
	_build_biome_sign(parent, Vector2(153.0, 151.0), "RUINAS ARCANAS", "RUTAS SOBRE TERRENO PLANO", Color("#c084fc"))
	_build_biome_sign(parent, Vector2(-153.0, 153.0), "BOSQUE ARCANO", "BOSQUE Y ROCAS MODULARES", Color("#86efac"))


func _build_biome_sign(parent: Node3D, map_pos: Vector2, title: String, subtitle: String, tint: Color) -> void:
	var ground_height: float = _get_terrain_height(map_pos.x, map_pos.y)
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_mat.albedo_color = tint
	beacon_mat.emission_enabled = true
	beacon_mat.emission = tint
	beacon_mat.emission_energy_multiplier = 1.4

	var beacon := MeshInstance3D.new()
	var beacon_mesh := CylinderMesh.new()
	beacon_mesh.top_radius = 0.16
	beacon_mesh.bottom_radius = 0.3
	beacon_mesh.height = 5.2
	beacon.mesh = beacon_mesh
	beacon.material_override = beacon_mat
	beacon.position = Vector3(map_pos.x, ground_height + 2.6, map_pos.y)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beacon)

	var label := Label3D.new()
	label.text = "%s\n%s" % [title, subtitle]
	label.font_size = 44
	label.pixel_size = 0.012
	label.outline_size = 8
	label.outline_modulate = Color(0.035, 0.045, 0.07, 0.95)
	label.modulate = tint
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(map_pos.x, ground_height + 6.2, map_pos.y)
	parent.add_child(label)


func _build_design_props() -> void:
	var props_root := Node3D.new()
	props_root.name = "DesignProps"
	add_child(props_root)

	# Concrete barriers keep the plaza playable while the terrain remains level.
	var barrier_mat := StandardMaterial3D.new()
	barrier_mat.albedo_texture = _barrier_tex
	barrier_mat.roughness = 0.88
	_spawn_static_box(props_root, Vector3(-11.5, 0.65, 4.5), Vector3(4.8, 1.3, 1.1), Vector3(0.0, 0.35, 0.0), barrier_mat)
	_spawn_static_box(props_root, Vector3(11.5, 0.65, 4.5), Vector3(4.8, 1.3, 1.1), Vector3(0.0, -0.35, 0.0), barrier_mat)

	# 3. Central Fire Tornado on Elemental Altar + Floating Rocks + Lightning Arc + Arcane Portal
	RefVisuals.build_elemental_altar(props_root, Vector3(0.0, 0.0, 0.0), _rune_tex, Color("#fb923c"))
	_fire_tornado_node = RefVisuals.build_fire_tornado(props_root, Vector3(0.0, 0.55, 0.0))

	var rock_paths: Array[String] = ["res://assets/models/props/RockA.glb", "res://assets/models/props/RockB.glb", "res://assets/models/props/RockC.glb"]
	var rock_positions: Array[Vector3] = [Vector3(-6.0, 4.6, -5.0), Vector3(6.5, 5.2, 4.5), Vector3(-12.0, 4.2, 10.0)]
	for i in rock_paths.size():
		if ResourceLoader.exists(rock_paths[i]):
			var packed := load(rock_paths[i]) as PackedScene
			if packed != null:
				var inst := packed.instantiate() as Node3D
				if inst != null:
					inst.position = rock_positions[i]
					inst.scale = Vector3.ONE * 0.42
					props_root.add_child(inst)
					_floating_rocks.append(inst)

	# Electric altar + crackling Lightning Arc to floating rock
	RefVisuals.build_elemental_altar(props_root, Vector3(-12.0, 0.0, -10.0), _rune_tex, Color("#38bdf8"))
	_lightning_arc = RefVisuals.build_lightning_arc(props_root, Vector3(-12.0, 0.6, -10.0), Vector3(-6.0, 4.6, -5.0))

	var teleport_portals := TeleportPortals.new()
	teleport_portals.name = "TeleportPortals"
	add_child(teleport_portals)
	teleport_portals.setup(props_root, terrain)


func _spawn_static_box(parent: Node3D, pos: Vector3, sz: Vector3, rot: Vector3, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation = rot

	var col := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = sz
	col.shape = bshape
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = sz
	mi.mesh = bmesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)

	parent.add_child(sb)
	return sb


func _get_terrain_height(wx: float, wz: float) -> float:
	if terrain != null and terrain.data != null:
		var h: float = terrain.data.get_height(Vector3(wx, 0.0, wz))
		if not is_nan(h):
			return h
	return 0.0


func _is_spawn_clear(pos: Vector3, min_dist: float = ChoconesConfig.MIN_SPAWN_DISTANCE) -> bool:
	for v in vehicles:
		if v != null and is_instance_valid(v):
			if v.global_position.distance_to(pos) < min_dist:
				return false
	return true


func _pick_enemy_spawn(slot_idx: int) -> Vector3:
	var base_count: int = ChoconesConfig.BASES.size()
	for offset in range(1, base_count + 1):
		var b_idx: int = (selected_base + slot_idx + offset) % base_count
		if b_idx == selected_base:
			continue
		var bp: Vector2 = ChoconesConfig.BASES[b_idx]["pos"]
		var candidate := Vector3(bp.x, _get_terrain_height(bp.x, bp.y) + 0.5, bp.y)
		if _is_spawn_clear(candidate):
			return candidate

	for ring in range(1, 12):
		var ang: float = float(slot_idx * 2 + ring) * 1.15
		var rad: float = 55.0 + float(ring) * 14.0
		var wx: float = cos(ang) * rad
		var wz: float = sin(ang) * rad
		var candidate := Vector3(wx, _get_terrain_height(wx, wz) + 0.5, wz)
		if _is_spawn_clear(candidate):
			return candidate

	return Vector3(0.0, _get_terrain_height(0.0, 28.0) + 0.5, 28.0 + float(slot_idx) * 22.0)


func _clear_vehicles() -> void:
	for v in vehicles:
		if v != null and is_instance_valid(v):
			combat.clear_owner_refs(v)
			v.queue_free()
	vehicles.clear()
	player = null
	combat.vehicles_ref = vehicles


func _start_match() -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		hud.set_network_status("Solo el anfitrión puede iniciar la partida.", true)
		return
	if NetworkManager.is_online:
		NetworkManager.request_start_match(133742, selected_difficulty)
	score = 0
	round_num = 1
	combo_mult = 1.0
	combo_timer = 0.0
	skill_xp = 0
	boost_fuel = 100.0
	_pair_hit_cd.clear()

	combat.reset_all()
	effects.reset_all()
	world_props.reset_all_props()
	terrain_damage.reset_all()

	_start_round(true)


func _start_round(fresh_player: bool) -> void:
	var diff: Dictionary = ChoconesConfig.DIFFICULTIES.get(selected_difficulty, ChoconesConfig.DIFFICULTIES["normal"])
	round_timer = -1.0
	state = ChoconesConfig.GameState.PLAYING

	if NetworkManager.is_online and NetworkManager.is_server:
		if fresh_player:
			_clear_vehicles()
			_spawn_network_player(1)
			for peer_id in NetworkManager.get_connected_peer_ids():
				_spawn_network_player(peer_id)
		else:
			for i in range(vehicles.size() - 1, -1, -1):
				var old_vehicle: VehicleBody = vehicles[i]
				if not old_vehicle.is_player:
					vehicles.remove_at(i)
					old_vehicle.queue_free()
			for vehicle in vehicles:
				if vehicle.is_player:
					vehicle.heal_percent(35.0)
					vehicle.energy = 100.0
					vehicle.current_round = round_num
	elif not NetworkManager.is_online and (fresh_player or player == null or not is_instance_valid(player)):
		_clear_vehicles()
		_spawn_player()
	elif not NetworkManager.is_online:
		# Keep player progression across rounds, remove old enemy wrecks
		for i in range(vehicles.size() - 1, -1, -1):
			var v: VehicleBody = vehicles[i]
			if v != player:
				if is_instance_valid(v):
					combat.clear_owner_refs(v)
					v.queue_free()
				vehicles.remove_at(i)
		player.heal_percent(35.0)
		player.energy = 100.0
		player.current_round = round_num

	if not NetworkManager.is_online or NetworkManager.is_server:
		_spawn_enemies(diff)

	# Sync full vehicles_ref to every car and CombatSystem
	for v in vehicles:
		if is_instance_valid(v):
			v.vehicles_ref = vehicles
			v.player_ref = player
	combat.vehicles_ref = vehicles
	if terrain != null and player != null:
		terrain.clipmap_target = player

	hud.show_playing()
	if player != null and is_instance_valid(player):
		hud.set_skill_level(player.skill_level, skill_xp, ChoconesConfig.XP_PER_LEVEL)
	hud.show_banner("RONDA %d" % round_num, "¡Destruye a los rivales!", 2.4)


func _spawn_network_player(peer_id: int) -> void:
	if _get_vehicle_for_peer(peer_id) != null:
		return
	var spawn_pos: Vector3
	if peer_id == 1:
		var base_pos: Vector2 = ChoconesConfig.BASES[selected_base]["pos"]
		spawn_pos = Vector3(base_pos.x, _get_terrain_height(base_pos.x, base_pos.y) + 0.5, base_pos.y)
	else:
		spawn_pos = _pick_enemy_spawn(peer_id + 4)
	var spawn_data := {
		"peer_id": peer_id,
		"is_player": true,
		"position": spawn_pos,
		"model_index": selected_model,
		"character_index": selected_character,
		"build_index": selected_build,
		"round": round_num,
	}
	var spawned: Node = player_spawner.spawn(spawn_data)
	if spawned is VehicleBody:
		_register_network_vehicle(spawned as VehicleBody, peer_id)


func _create_spawned_vehicle(data: Variant) -> Node:
	if not data is Dictionary:
		push_error("MultiplayerSpawner received invalid vehicle data.")
		return VehicleBody.new()
	var options: Dictionary = data as Dictionary
	var peer_id: int = int(options.get("peer_id", 0))
	var vehicle := VehicleBody.new()
	vehicle.position = options.get("position", Vector3.ZERO)
	var toward_center: Vector3 = Vector3(0.0, vehicle.position.y, 0.0) - vehicle.position
	vehicle.rotation.y = atan2(-toward_center.x, -toward_center.z)
	vehicle.setup({
		"is_player": bool(options.get("is_player", false)),
		"model_index": int(options.get("model_index", 0)),
		"character_index": int(options.get("character_index", 0)),
		"build_index": int(options.get("build_index", 0)),
		"color": options.get("color", Color("#ff4a37")),
		"mass": float(options.get("mass", 1000.0)),
		"max_speed": float(options.get("max_speed", 23.0)),
		"toughness": float(options.get("toughness", 1.0)),
		"ai_power": float(options.get("ai_power", 20.0)),
		"terrain": terrain,
		"effects": effects,
		"audio": audio,
		"combat": combat,
		"world_props": world_props,
		"vehicles_ref": vehicles,
		"player_ref": player,
		"round": int(options.get("round", round_num)),
	})
	vehicle.network_peer_id = peer_id
	vehicle.networked = true
	vehicle.set_multiplayer_authority(1, true)
	vehicle.configure_network_synchronizer()
	call_deferred("_register_network_vehicle", vehicle, peer_id)
	return vehicle


func _register_network_vehicle(vehicle: VehicleBody, peer_id: int) -> void:
	if not is_instance_valid(vehicle):
		return
	vehicle.network_peer_id = peer_id
	vehicle.networked = true
	if not vehicles.has(vehicle):
		vehicles.append(vehicle)
		_connect_vehicle_signals(vehicle)
	if peer_id == NetworkManager.get_local_peer_id() and vehicle.is_player:
		player = vehicle
		vehicle.freeze = false
	elif not NetworkManager.is_server:
		vehicle.freeze = true
	_refresh_vehicle_references()


func _connect_vehicle_signals(vehicle: VehicleBody) -> void:
	vehicle.vehicle_damaged.connect(_on_vehicle_damaged)
	vehicle.vehicle_destroyed.connect(_on_vehicle_destroyed)
	vehicle.vehicle_collision.connect(_on_vehicle_collision)
	vehicle.status_message.connect(func(txt: String, col: Color) -> void:
		if vehicle == player:
			hud.show_toast(txt, col)
	)


func _refresh_vehicle_references() -> void:
	for vehicle in vehicles:
		if is_instance_valid(vehicle):
			vehicle.vehicles_ref = vehicles
			vehicle.player_ref = player
	combat.vehicles_ref = vehicles
	if terrain != null and player != null:
		terrain.clipmap_target = player


func _spawn_player() -> void:
	var bp: Vector2 = ChoconesConfig.BASES[selected_base]["pos"]
	var spawn_pos := Vector3(bp.x, _get_terrain_height(bp.x, bp.y) + 0.4, bp.y)

	var p := VehicleBody.new()
	add_child(p)
	p.position = spawn_pos
	p.look_at(Vector3(0.0, spawn_pos.y, 0.0), Vector3.UP)
	p.setup({
		"is_player": true,
		"model_index": selected_model,
		"character_index": selected_character,
		"build_index": selected_build,
		"terrain": terrain,
		"effects": effects,
		"audio": audio,
		"combat": combat,
		"world_props": world_props,
		"vehicles_ref": vehicles,
		"round": round_num,
	})
	p.vehicle_damaged.connect(_on_vehicle_damaged)
	p.vehicle_destroyed.connect(_on_vehicle_destroyed)
	p.vehicle_collision.connect(_on_vehicle_collision)
	p.status_message.connect(func(txt: String, col: Color) -> void:
		hud.show_toast(txt, col)
	)
	player = p
	vehicles.append(p)


func _spawn_enemies(diff: Dictionary) -> void:
	var enemy_count: int = mini(2 + round_num, 5)
	var tough_scale: float = float(diff["toughness"]) * (1.0 + float(round_num - 1) * 0.12)
	var spd_scale: float = float(diff["speed"]) * (1.0 + float(round_num - 1) * 0.04)

	for i in enemy_count:
		var preset: Dictionary = ChoconesConfig.ENEMY_PRESETS[i % ChoconesConfig.ENEMY_PRESETS.size()]
		var spawn_pos: Vector3 = _pick_enemy_spawn(i)
		if NetworkManager.is_online:
			player_spawner.spawn({
				"peer_id": 0,
				"is_player": false,
				"position": spawn_pos,
				"model_index": (selected_model + i + 1) % ChoconesConfig.CAR_MODELS.size(),
				"character_index": (i + 1) % ChoconesConfig.CHARACTERS.size(),
				"build_index": i % ChoconesConfig.BUILDS.size(),
				"color": preset["color"],
				"mass": float(preset["mass"]),
				"max_speed": float(preset["max_speed"]) * spd_scale,
				"toughness": float(preset["toughness"]) * tough_scale,
				"ai_power": 18.0 + float(round_num) * 1.2,
				"round": round_num,
			})
			continue
		var e := VehicleBody.new()
		add_child(e)
		e.position = spawn_pos
		e.look_at(Vector3(0.0, spawn_pos.y, 0.0), Vector3.UP)
		e.setup({
			"is_player": false,
			"model_index": (selected_model + i + 1) % ChoconesConfig.CAR_MODELS.size(),
			"character_index": (i + 1) % ChoconesConfig.CHARACTERS.size(),
			"build_index": i % ChoconesConfig.BUILDS.size(),
			"color": preset["color"],
			"mass": float(preset["mass"]),
			"max_speed": float(preset["max_speed"]) * spd_scale,
			"toughness": float(preset["toughness"]) * tough_scale,
			"ai_power": 18.0 + float(round_num) * 1.2,
			"terrain": terrain,
			"effects": effects,
			"audio": audio,
			"combat": combat,
			"world_props": world_props,
			"player_ref": player,
			"vehicles_ref": vehicles,
			"round": round_num,
		})
		e.vehicle_damaged.connect(_on_vehicle_damaged)
		e.vehicle_destroyed.connect(_on_vehicle_destroyed)
		e.vehicle_collision.connect(_on_vehicle_collision)
		vehicles.append(e)


func _set_gameplay_paused(paused: bool) -> void:
	for v in vehicles:
		if is_instance_valid(v):
			v.freeze = paused
			v.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT


func _toggle_pause() -> void:
	if state == ChoconesConfig.GameState.PLAYING:
		state = ChoconesConfig.GameState.PAUSED
		_set_gameplay_paused(true)
		audio.update_engine(0.0, false, false)
		hud.show_pause()
	elif state == ChoconesConfig.GameState.PAUSED:
		_resume_game()


func _resume_game() -> void:
	if state == ChoconesConfig.GameState.PAUSED:
		state = ChoconesConfig.GameState.PLAYING
		_set_gameplay_paused(false)
		hud.show_playing()


func _return_to_menu() -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		NetworkManager.disconnect_from_game()
		return
	if NetworkManager.is_server:
		NetworkManager.match_started = false
	_set_gameplay_paused(false)
	_clear_vehicles()
	combat.reset_all()
	effects.reset_all()
	audio.update_engine(0.0, false, false)
	if terrain != null:
		terrain.clipmap_target = null
	state = ChoconesConfig.GameState.MENU
	hud.set_best_score(best_score)
	hud.show_menu()


func _trigger_game_over(reason: String) -> void:
	if state == ChoconesConfig.GameState.OVER:
		return
	state = ChoconesConfig.GameState.OVER
	audio.update_engine(0.0, false, false)
	var is_record: bool = score > best_score
	if is_record:
		best_score = score
		_save_best()
	hud.show_game_over(reason, score, best_score, round_num, is_record)


func _cycle_camera() -> void:
	cam_mode = (cam_mode + 1) % 3


func _cycle_weather() -> void:
	var w_idx: int = weather.cycle_weather()
	hud.show_toast("Clima: %s" % ChoconesConfig.WEATHER_NAMES[w_idx], Color("#38bdf8"))


func _toggle_mute() -> void:
	var m: bool = audio.toggle_mute()
	hud.set_muted(m)


func _trigger_player_ability(slot: int) -> void:
	if state != ChoconesConfig.GameState.PLAYING or player == null or not is_instance_valid(player):
		return
	if NetworkManager.is_online and not NetworkManager.is_server:
		var sequence: int = NetworkManager.next_shot_sequence()
		var ability_id: String = player.ability_ids[slot] if slot < player.ability_ids.size() else ""
		if slot == 0 and ability_id == "plasma":
			if not player.predict_weapon_fire(sequence):
				return
		NetworkManager.request_ability(sequence, slot, player.get_aim_position())
		if ability_id == "elemental_orb":
			var origin: Vector3 = combat.get_weapon_muzzle_position(player)
			var direction: Vector3 = (player.get_aim_position() - origin).normalized()
			effects.spawn_muzzle_flash(origin, direction, Color("#38e8c6"))
			audio.play_magic()
		else:
			combat.spawn_shockwave(player.global_position + Vector3(0.0, 0.6, 0.0), Color("#38bdf8"), 0.35, 1.8, 0.2)
		hud.trigger_reticle_fire()
		return
	if player.try_use_ability(slot):
		_broadcast_vehicle_ability_states()
		if slot == 0 and player.ability_ids[0] == "plasma":
			hud.trigger_reticle_fire()


func _trigger_universal_ability(slot: int) -> void:
	if state != ChoconesConfig.GameState.PLAYING or player == null or not is_instance_valid(player):
		return
	if slot != -2 and slot != -3:
		return
	if NetworkManager.is_online and not NetworkManager.is_server:
		NetworkManager.request_ability(NetworkManager.next_shot_sequence(), slot, player.get_aim_position())
		return
	var ability_used: bool
	if slot == -2:
		ability_used = player.try_activate_shield()
	else:
		ability_used = player.try_raise_earth_wall(false, player.get_aim_position())
	if ability_used:
		_broadcast_vehicle_ability_states()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev := event as InputEventKey
		if not kev.pressed or kev.echo:
			return
		match kev.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if state == ChoconesConfig.GameState.MENU:
					_start_match()
					return
			KEY_ESCAPE, KEY_P:
				if state == ChoconesConfig.GameState.PLAYING or state == ChoconesConfig.GameState.PAUSED:
					_toggle_pause()
			KEY_F3:
				hud.debug_visible = not hud.debug_visible
			KEY_M:
				_toggle_mute()
			KEY_T:
				_cycle_weather()
			KEY_C, KEY_V:
				if state == ChoconesConfig.GameState.PLAYING:
					_cycle_camera()

		if state != ChoconesConfig.GameState.PLAYING or player == null or not is_instance_valid(player):
			return

		match kev.keycode:
			KEY_1:
				if player.try_fire_weapon():
					hud.trigger_reticle_fire()
			KEY_G:
				_trigger_player_ability(0)
			KEY_2, KEY_E:
				_trigger_player_ability(1)
			KEY_3, KEY_Q:
				_trigger_player_ability(2)
			KEY_4:
				if player.try_cast_arcane():
					hud.trigger_reticle_fire()
			KEY_5, KEY_F:
				player.start_healing()
			KEY_H:
				_trigger_universal_ability(-2)
			KEY_B:
				_trigger_universal_ability(-3)
			KEY_R:
				player.start_reload()
			KEY_TAB, KEY_Z:
				player.cycle_weapon(1)

	elif event is InputEventMouseButton and state == ChoconesConfig.GameState.PLAYING:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if player.try_fire_weapon():
					hud.trigger_reticle_fire()
			MOUSE_BUTTON_RIGHT:
				_trigger_player_ability(1)
			MOUSE_BUTTON_WHEEL_UP:
				if player != null and is_instance_valid(player):
					player.cycle_weapon(-1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if player != null and is_instance_valid(player):
					player.cycle_weapon(1)


func _process(delta: float) -> void:
	# Animate floating design props
	var t_sec: float = Time.get_ticks_msec() * 0.001
	for i in _floating_rocks.size():
		var r: Node3D = _floating_rocks[i]
		if is_instance_valid(r):
			r.position.y = 3.0 + sin(t_sec * 1.4 + float(i) * 2.0) * 0.45
			r.rotate_y(delta * 0.35)
	if _fire_tornado_node != null and is_instance_valid(_fire_tornado_node):
		_fire_tornado_node.rotate_y(delta * 3.8)
		if effects != null and randf() < delta * 22.0:
			effects.spawn_spark(_fire_tornado_node.global_position + Vector3(randf_range(-1.2, 1.2), randf_range(0.5, 4.5), randf_range(-1.2, 1.2)), 0.5, 3.6, Color("#f97316"))
	if _lightning_arc != null and is_instance_valid(_lightning_arc):
		_lightning_cd -= delta
		if _lightning_cd <= 0.0:
			_lightning_cd = 0.09
			var rock_p: Vector3 = _floating_rocks[0].global_position if not _floating_rocks.is_empty() and is_instance_valid(_floating_rocks[0]) else Vector3(-6.0, 4.6, -5.0)
			RefVisuals.update_lightning_arc(_lightning_arc, Vector3(-12.0, 0.6, -10.0), rock_p)
	_water_jet_clock -= delta
	if _water_jet_clock <= 0.0 and effects != null:
		_water_jet_clock = 0.08
		effects.spawn_spark(Vector3(12.0, 0.4, -10.0), 0.75, 5.2, Color("#60a5fa"))

	var paused: bool = (state == ChoconesConfig.GameState.PAUSED)
	weather.update_weather(delta, camera.global_position, state == ChoconesConfig.GameState.PLAYING)
	combat.update_all(delta, paused)
	effects.update_all(delta, paused)

	if not paused:
		world_props.update_regen(delta)
		world_props.set_wind(weather.wind_strength)
	if NetworkManager.is_online and NetworkManager.is_server:
		_network_snapshot_timer -= delta
		if _network_snapshot_timer <= 0.0:
			_network_snapshot_timer = 0.1
			NetworkManager.broadcast_match_state(
				state,
				round_num,
				round_timer,
				score,
				best_score,
				combo_mult,
				combo_timer,
				selected_difficulty
			)

	match state:
		ChoconesConfig.GameState.MENU, ChoconesConfig.GameState.OVER:
			_menu_orbit_angle += delta * 0.22
			var orbit_pos := Vector3(cos(_menu_orbit_angle) * 32.0, 15.0, sin(_menu_orbit_angle) * 32.0)
			camera.global_position = orbit_pos
			camera.look_at(Vector3(0.0, 1.5, 0.0), Vector3.UP)
			return

		ChoconesConfig.GameState.PAUSED:
			return

		ChoconesConfig.GameState.TRANSITION:
			transition_timer -= delta
			_update_camera(delta)
			if transition_timer <= 0.0:
				round_num += 1
				_start_round(false)
			return

		ChoconesConfig.GameState.PLAYING:
			_update_playing(delta)


func _update_playing(delta: float) -> void:
	if player != null and (not is_instance_valid(player) or not player.is_inside_tree()):
		player = null

	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo_mult = 1.0

	_update_camera(delta)

	if player != null and is_instance_valid(player) and player.alive:
		_update_mouse_aim()
		_update_player_controls(delta)
		var spd: float = Vector2(player.linear_velocity.x, player.linear_velocity.z).length()
		audio.update_engine(spd, player.boosting, true)
	else:
		audio.update_engine(0.0, false, false)

	var enemies_alive: int = 0
	for v in vehicles:
		if v != null and is_instance_valid(v):
			v.weather_traction = weather.traction_multiplier
			if v.alive and not v.is_player:
				enemies_alive += 1

	hud.update_hud(
		score, best_score, round_num, round_timer,
		enemies_alive, combo_mult, combo_timer > 0.0,
		boost_fuel, player, cam_mode,
		vehicles, combat.get_wall_positions(),
		weather.get_weather_name(), camera
	)
	var biome_name: String = ""
	if player != null and is_instance_valid(player) and player.is_inside_tree():
		biome_name = String(TerrainSetup.get_surface_at(player.global_position.x, player.global_position.z)["name"])
	hud.set_map_status(world_props.get_broken_count(), biome_name)
	if player != null and is_instance_valid(player) and player.is_inside_tree():
		hud.set_skill_level(player.skill_level, skill_xp, ChoconesConfig.XP_PER_LEVEL)

	if enemies_alive == 0 and state == ChoconesConfig.GameState.PLAYING:
		if NetworkManager.is_online and not NetworkManager.is_server:
			return
		state = ChoconesConfig.GameState.TRANSITION
		transition_timer = 2.4
		audio.play_round_clear()
		hud.show_banner("¡RONDA %d COMPLETADA!" % round_num, "Siguiente oleada en camino...", 2.2)


func _update_player_controls(delta: float) -> void:
	var throttle: float = hud.touch_throttle
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		throttle -= 0.75
	player.ctrl_throttle = clampf(throttle, -1.0, 1.0)

	var steer: float = hud.touch_steer
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer += 1.0
	player.ctrl_steer = clampf(steer, -1.0, 1.0)

	player.ctrl_handbrake = Input.is_key_pressed(KEY_SPACE)
	player.ctrl_brake = hud.touch_brake if hud.touch_brake > 0.0 else (1.0 if (Input.is_key_pressed(KEY_S) and player.linear_velocity.dot(-player.global_transform.basis.z) > 2.5) else 0.0)

	var want_boost: bool = Input.is_key_pressed(KEY_SHIFT) or hud.touch_boost
	if want_boost and boost_fuel > 2.0 and player.ctrl_throttle > 0.1:
		player.boosting = true
		boost_fuel = maxf(0.0, boost_fuel - ChoconesConfig.BOOST_DRAIN * delta)
	else:
		player.boosting = false
		boost_fuel = minf(100.0, boost_fuel + ChoconesConfig.BOOST_RECHARGE * delta)

	# Continuous fire if holding LMB or [1] with rapid-fire weapons (e.g. Gatling)
	player.fire_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_1)
	if player.fire_held:
		if player.try_fire_weapon():
			hud.trigger_reticle_fire()
	if NetworkManager.is_online and not NetworkManager.is_server:
		NetworkManager.send_input(
			NetworkManager.next_input_sequence(),
			player.ctrl_throttle,
			player.ctrl_steer,
			player.ctrl_brake,
			player.ctrl_handbrake,
			player.boosting,
			player.get_aim_position(),
			player.active_weapon
		)


func _update_mouse_aim() -> void:
	if camera == null or player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	var ray_origin: Vector3 = camera.project_ray_origin(get_viewport().get_mouse_position())
	var ray_direction: Vector3 = camera.project_ray_normal(get_viewport().get_mouse_position()).normalized()
	var muzzle_origin: Vector3 = combat.get_weapon_muzzle_position(player)
	player.aim_world_pos = _get_mouse_aim_point(ray_origin, ray_direction, muzzle_origin)
	player.has_mouse_aim = true


func _get_mouse_aim_point(ray_origin: Vector3, ray_direction: Vector3, muzzle_origin: Vector3) -> Vector3:
	var ray_length: float = ChoconesConfig.PROJECTILE_MAX_RANGE * 2.0
	var ray_query := PhysicsRayQueryParameters3D.create(
		ray_origin,
		ray_origin + ray_direction * ray_length,
		ChoconesConfig.COLLISION_MASK_VEHICLE,
		[player.get_rid()]
	)
	ray_query.collide_with_areas = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray_query)
	var aim_point: Vector3
	if not hit.is_empty():
		aim_point = hit["position"]
	else:
		var aim_plane_y: float = player.global_position.y + 0.95
		var plane_distance: float = INF
		if absf(ray_direction.y) > 0.001:
			plane_distance = (aim_plane_y - ray_origin.y) / ray_direction.y
		if plane_distance > 0.0 and plane_distance <= ray_length:
			aim_point = ray_origin + ray_direction * plane_distance
		else:
			aim_point = ray_origin + ray_direction * ray_length

	var shot_vector: Vector3 = aim_point - muzzle_origin
	if shot_vector.length_squared() < 0.001:
		shot_vector = ray_direction
	if shot_vector.length() > ChoconesConfig.PROJECTILE_MAX_RANGE:
		aim_point = muzzle_origin + shot_vector.normalized() * ChoconesConfig.PROJECTILE_MAX_RANGE
	return aim_point


func _update_camera(delta: float) -> void:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()

	var target_pos: Vector3
	var target_look: Vector3
	var target_fov: float = 62.0

	match cam_mode:
		ChoconesConfig.CameraMode.HOOD:
			var layout: Dictionary = ChoconesConfig.get_model_layout(player.model_index)
			var hy: float = float(layout.get("hood_y", 1.1)) + 0.45
			target_pos = player.global_position + Vector3(0.0, hy, 0.0) + fwd * 0.4
			target_look = target_pos + fwd * 18.0
			target_fov = 72.0
			camera.global_position = target_pos
			camera.look_at(target_look, Vector3.UP)
			camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 8.0))
			_apply_camera_shake(delta)
			return
		ChoconesConfig.CameraMode.ARENA:
			target_pos = player.global_position + Vector3(0.0, 22.0, 18.0)
			target_look = player.global_position + fwd * 3.0
			target_fov = 58.0
		_:
			var boost_off: float = 1.4 if player.boosting else 0.0
			target_pos = player.global_position - fwd * (9.2 + boost_off) + Vector3(0.0, 4.4, 0.0)
			var gh: float = _get_terrain_height(target_pos.x, target_pos.z)
			target_pos.y = maxf(target_pos.y, gh + 2.0)
			target_look = player.global_position + fwd * 6.0 + Vector3(0.0, 1.2, 0.0)
			target_fov = 68.0 if player.boosting else 62.0

	_cam_pos_smooth = _cam_pos_smooth.lerp(target_pos, minf(1.0, delta * 8.5))
	_cam_look_smooth = _cam_look_smooth.lerp(target_look, minf(1.0, delta * 11.0))
	camera.global_position = _cam_pos_smooth
	if _cam_pos_smooth.distance_squared_to(_cam_look_smooth) > 0.05:
		camera.look_at(_cam_look_smooth, Vector3.UP)
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 6.0))
	_apply_camera_shake(delta)


func request_camera_shake(strength: float) -> void:
	_camera_shake_strength = maxf(_camera_shake_strength, clampf(strength, 0.0, 1.0))
	_camera_shake_duration = maxf(_camera_shake_duration, 0.28)
	_camera_shake_time = maxf(_camera_shake_time, _camera_shake_duration)


func _apply_camera_shake(delta: float) -> void:
	if _camera_shake_time <= 0.0:
		return
	_camera_shake_time = maxf(0.0, _camera_shake_time - delta)
	var fade: float = _camera_shake_time / maxf(_camera_shake_duration, 0.001)
	var phase: float = (_camera_shake_duration - _camera_shake_time) * 55.0
	var offset := Vector3(sin(phase) * 0.07, sin(phase * 1.7) * 0.045, cos(phase * 0.9) * 0.03)
	camera.global_position += offset * _camera_shake_strength * fade
	if _camera_shake_time <= 0.0:
		_camera_shake_strength = 0.0


func _on_player_hit_confirmed() -> void:
	hud.trigger_reticle_fire()
	audio.play_point()


func _on_vehicle_damaged(vehicle: VehicleBody, amount: float, world_pos: Vector3) -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return
	if amount >= 3.0 and not vehicle.is_player:
		hud.spawn_float_text("-%d" % int(round(amount)), world_pos + Vector3(0.0, 1.6, 0.0), camera)


func _on_vehicle_destroyed(vehicle: VehicleBody, by_player: bool, world_pos: Vector3) -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return
	combat.spawn_explosion(world_pos, vehicle, 5.5, 18.0, 12.0, 0.6)
	effects.spawn_wreck(world_pos, vehicle.rotation.y)
	combat.clear_owner_refs(vehicle)
	vehicle.visible = false
	vehicle.freeze = true
	vehicle.collision_layer = 0
	vehicle.collision_mask = 0

	if vehicle.is_player:
		_trigger_game_over("VEHÍCULO DESTRUIDO")
		return

	if by_player:
		combo_timer = 4.5
		combo_mult = minf(5.0, combo_mult + 0.5)
		var pts: int = int(round(150.0 * combo_mult))
		score += pts
		if score > best_score:
			best_score = score
			_save_best()
		hud.spawn_float_text("+%d PTS" % pts, world_pos + Vector3(0.0, 2.2, 0.0), camera)
		audio.play_point()
		_grant_player_xp(ChoconesConfig.XP_PER_KILL)


func _grant_player_xp(amount: int) -> void:
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	player.add_ultimate_charge(25.0)
	skill_xp += amount
	while skill_xp >= ChoconesConfig.XP_PER_LEVEL and player.skill_level < ChoconesConfig.MAX_SKILL_LEVEL:
		skill_xp -= ChoconesConfig.XP_PER_LEVEL
		player.skill_level += 1
		player.ability_power = 1.0 + float(player.skill_level - 1) * ChoconesConfig.ABILITY_POWER_PER_LEVEL
		player.cd_multiplier = maxf(0.45, 1.0 - float(player.skill_level - 1) * ChoconesConfig.COOLDOWN_REDUCTION_PER_LEVEL)
		player.heal_percent(ChoconesConfig.SKILL_HEAL_ON_LEVEL * 100.0)
		hud.show_toast("¡NIVEL %d! Habilidades potenciadas" % player.skill_level, Color("#f472b6"))


func _on_vehicle_collision(a: VehicleBody, b: Node3D, contact_pos: Vector3, closing_speed: float) -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return
	if a == null or not is_instance_valid(a) or not a.alive:
		return

	if b is VehicleBody:
		var other := b as VehicleBody
		if not is_instance_valid(other) or not other.alive:
			return
		var id1: int = a.get_instance_id()
		var id2: int = other.get_instance_id()
		var pair_key: String = "%d_%d" % [mini(id1, id2), maxi(id1, id2)]
		var now: float = Time.get_ticks_msec() * 0.001
		if now - float(_pair_hit_cd.get(pair_key, -10.0)) < ChoconesConfig.HIT_COOLDOWN:
			return
		_pair_hit_cd[pair_key] = now
		_resolve_car_crash(a, other, contact_pos, closing_speed)
		_broadcast_vehicle_ability_states()
	else:
		if b.name == "OpenWorldTerrainCollision" or closing_speed < 5.5:
			return
		var scrape_dmg: float = clampf((closing_speed - 4.0) * 1.1, 1.5, 16.0)
		a.apply_damage(scrape_dmg, contact_pos, false)
		effects.burst_sparks(contact_pos, 6, 0.3, 4.5, Color("#fbbf24"))
		audio.play_impact(clampf(closing_speed / 20.0, 0.2, 0.8))


func _resolve_car_crash(a: VehicleBody, b: VehicleBody, contact_pos: Vector3, closing_speed: float) -> void:
	# Priority: Ultimate (comet) > Ram > Thorns reflection > Normal crash
	var handled_priority: bool = false

	for pair in [[a, b], [b, a]]:
		var atk: VehicleBody = pair[0]
		var def: VehicleBody = pair[1]
		if atk.has_status("comet"):
			handled_priority = true
			combat.spawn_explosion(contact_pos, atk, 10.0, 32.0 * atk.ability_power, 20.0, 0.8)

	for pair in [[a, b], [b, a]]:
		var atk: VehicleBody = pair[0]
		var def: VehicleBody = pair[1]
		if atk.has_status("ram"):
			handled_priority = true
			atk.status.erase("ram")
			atk.set_speed_mult(1.0)
			var crit_dmg: float = clampf(closing_speed * 2.4, 14.0, 34.0) * 3.0
			def.apply_damage(crit_dmg, contact_pos, atk.is_player, atk)
			if not def.has_status("armour"):
				var push_dir: Vector3 = (def.global_position - atk.global_position)
				push_dir.y = 0.0
				if push_dir.length_squared() < 0.01:
					push_dir = -atk.global_transform.basis.z
				def.linear_velocity += push_dir.normalized() * 25.0 + Vector3(0.0, 6.0, 0.0)
			combat.spawn_shockwave(contact_pos, Color("#f97316"), 0.8, 4.5, 0.32)
			effects.burst_sparks(contact_pos, 24, 0.55, 9.0, Color("#f97316"))
			hud.spawn_float_text("¡ARIETE CRÍTICO!", contact_pos + Vector3(0.0, 2.0, 0.0), camera)
			audio.play_impact(1.0)

	if handled_priority:
		return

	var total_mass: float = maxf(a.mass + b.mass, 1.0)
	var base_dmg: float = clampf(closing_speed * 2.2, 4.0, 38.0)
	var dmg_to_b: float = base_dmg * (a.mass / total_mass) * 2.0
	var dmg_to_a: float = base_dmg * (b.mass / total_mass) * 2.0

	if b.has_status("thorns"):
		a.apply_damage(dmg_to_b, contact_pos, b.is_player, b)
		effects.burst_sparks(contact_pos, 12, 0.4, 6.0, Color("#e2e8f0"))
	else:
		b.apply_damage(dmg_to_b, contact_pos, a.is_player, a)

	if a.has_status("thorns"):
		b.apply_damage(dmg_to_a, contact_pos, a.is_player, a)
		effects.burst_sparks(contact_pos, 12, 0.4, 6.0, Color("#e2e8f0"))
	else:
		a.apply_damage(dmg_to_a, contact_pos, b.is_player, b)

	effects.burst_sparks(contact_pos, 10, 0.35, 6.5, Color("#facc15"))
	audio.play_impact(clampf(closing_speed / 18.0, 0.25, 1.0))


func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_score = int(cfg.get_value("stats", "best_score", 0))


func _save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "best_score", best_score)
	cfg.save(SAVE_PATH)
