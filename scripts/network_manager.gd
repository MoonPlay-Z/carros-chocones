extends Node

signal status_changed(message: String, connected: bool)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal session_closed

const DEFAULT_PORT: int = 8910
const MAX_CLIENTS: int = 8
const CHANNEL_COUNT: int = 3
const CONNECT_TIMEOUT_SECONDS: float = 15.0
const PEER_TIMEOUT_FACTOR: int = 32
const PEER_TIMEOUT_MIN_MS: int = 10000
const PEER_TIMEOUT_MAX_MS: int = 30000

var is_online: bool = false
var is_server: bool = false
var match_started: bool = false
var world_seed: int = 133742
var _peer: ENetMultiplayerPeer
var _connect_timer: Timer
var _shot_sequence: int = 0
var _input_sequence: int = 0


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	_connect_timer = Timer.new()
	_connect_timer.one_shot = true
	_connect_timer.wait_time = CONNECT_TIMEOUT_SECONDS
	_connect_timer.timeout.connect(_on_connect_timeout)
	add_child(_connect_timer)


func host_game(port: int = DEFAULT_PORT) -> Error:
	if is_online:
		return ERR_ALREADY_IN_USE
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER

	var new_peer := ENetMultiplayerPeer.new()
	var result: Error = new_peer.create_server(port, MAX_CLIENTS, CHANNEL_COUNT)
	if result != OK:
		status_changed.emit("No se pudo abrir el puerto %d (%s)." % [port, error_string(result)], false)
		return result

	_peer = new_peer
	multiplayer.multiplayer_peer = _peer
	is_online = true
	is_server = true
	match_started = false
	_shot_sequence = 0
	status_changed.emit("Servidor listo · puerto %d" % port, true)
	return OK


func join_game(address: String, port: int = DEFAULT_PORT) -> Error:
	if is_online:
		return ERR_ALREADY_IN_USE
	var host: String = address.strip_edges()
	if host.is_empty() or port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER

	var new_peer := ENetMultiplayerPeer.new()
	var result: Error = new_peer.create_client(host, port, CHANNEL_COUNT)
	if result != OK:
		status_changed.emit("No se pudo iniciar la conexión (%s)." % error_string(result), false)
		return result

	_peer = new_peer
	multiplayer.multiplayer_peer = _peer
	is_online = true
	is_server = false
	match_started = false
	_shot_sequence = 0
	_connect_timer.start()
	status_changed.emit("Conectando con %s:%d…" % [host, port], true)
	return OK


func disconnect_from_game() -> void:
	if not is_online:
		return
	_connect_timer.stop()
	if _peer != null:
		_peer.close()
	multiplayer.multiplayer_peer = null
	_peer = null
	is_online = false
	is_server = false
	match_started = false
	_shot_sequence = 0
	_input_sequence = 0
	session_closed.emit()
	status_changed.emit("Sin conexión · modo local", false)


func get_local_peer_id() -> int:
	return multiplayer.get_unique_id() if is_online else 1


func get_connected_peer_ids() -> PackedInt32Array:
	if not is_server or _peer == null:
		return PackedInt32Array()
	return multiplayer.get_peers()


func next_shot_sequence() -> int:
	_shot_sequence += 1
	return _shot_sequence


func next_input_sequence() -> int:
	_input_sequence += 1
	return _input_sequence


func request_start_match(seed_value: int, difficulty: String) -> void:
	if not is_server:
		return
	world_seed = seed_value
	match_started = true
	rpc("_rpc_match_started", world_seed, difficulty)


func send_match_started(peer_id: int, seed_value: int, difficulty: String) -> void:
	if is_server and peer_id != 1 and match_started:
		rpc_id(peer_id, "_rpc_match_started", seed_value, difficulty)


func send_input(sequence: int, throttle: float, steer: float, brake: float, handbrake: bool, boost: bool, aim: Vector3, weapon_index: int) -> void:
	if not is_online or is_server:
		return
	rpc_id(1, "_rpc_submit_input", sequence, throttle, steer, brake, handbrake, boost, aim, weapon_index)


func request_fire(sequence: int, weapon_index: int, aim_position: Vector3) -> void:
	if not is_online or is_server:
		return
	rpc_id(1, "_rpc_request_fire", sequence, Time.get_ticks_usec(), weapon_index, aim_position)


func request_ability(sequence: int, slot: int, aim_position: Vector3) -> void:
	if not is_online or is_server:
		return
	rpc_id(1, "_rpc_request_ability", sequence, Time.get_ticks_usec(), slot, aim_position)


func broadcast_shot(owner_id: int, sequence: int, weapon_index: int, origin: Vector3, direction: Vector3) -> void:
	if not is_server:
		return
	var manager := _get_game_manager()
	if manager != null:
		manager.receive_authoritative_shot(owner_id, sequence, weapon_index, origin, direction)
	rpc("_rpc_spawn_shot", owner_id, sequence, weapon_index, origin, direction)


func broadcast_arcane(owner_id: int, sequence: int, origin: Vector3, direction: Vector3) -> void:
	if is_server:
		rpc("_rpc_spawn_arcane", owner_id, sequence, origin, direction)


func reject_shot(peer_id: int, sequence: int) -> void:
	if is_server and peer_id != 1:
		rpc_id(peer_id, "_rpc_fire_rejected", sequence)


func reject_ability(peer_id: int, sequence: int) -> void:
	if is_server and peer_id != 1:
		rpc_id(peer_id, "_rpc_ability_rejected", sequence)


func broadcast_explosion(position: Vector3, radius: float, shake: float) -> void:
	if not is_server:
		return
	rpc("_rpc_explosion", position, radius, shake)


func broadcast_wall(center: Vector3, direction: Vector3, lifetime: float) -> void:
	if is_server:
		rpc("_rpc_spawn_wall", center, direction, lifetime)


func broadcast_deployable(kind: String, position: Vector3, velocity: Vector3, lifetime: float) -> void:
	if is_server:
		rpc("_rpc_spawn_deployable", kind, position, velocity, lifetime)


func broadcast_terrain_crater(
		crater_id: int,
		position: Vector3,
		radius: float,
		depth: float,
		rim_height: float,
		regeneration_seconds: float
) -> void:
	if is_server:
		rpc("_rpc_terrain_crater", crater_id, position, radius, depth, rim_height, regeneration_seconds)


func broadcast_terrain_reset(crater_id: int) -> void:
	if is_server:
		rpc("_rpc_terrain_reset", crater_id)


func send_terrain_snapshot(peer_id: int, snapshot: Array[Dictionary]) -> void:
	if is_server and peer_id != 1:
		rpc_id(peer_id, "_rpc_terrain_snapshot", snapshot)


func broadcast_match_state(state: int, round_number: int, remaining_time: float, score_value: int, best_value: int, combo_value: float, combo_remaining: float, difficulty: String) -> void:
	if is_server:
		rpc(
			"_rpc_match_state",
			state,
			round_number,
			remaining_time,
			score_value,
			best_value,
			combo_value,
			combo_remaining,
			difficulty
		)


func broadcast_impact(position: Vector3, color: Color) -> void:
	if is_server:
		rpc("_rpc_impact", position, color)


func broadcast_vehicle_ability_state(peer_id: int, state: Dictionary) -> void:
	if is_server:
		rpc("_rpc_vehicle_ability_state", peer_id, state)


func broadcast_prop_state(network_id: int, hp: float, alive: bool, grow_t: float, base_color: Color) -> void:
	if is_server:
		rpc("_rpc_prop_state", network_id, hp, alive, grow_t, base_color)


func send_prop_state_to_peer(peer_id: int, network_id: int, hp: float, alive: bool, grow_t: float, base_color: Color) -> void:
	if is_server and peer_id != 1:
		rpc_id(peer_id, "_rpc_prop_state", network_id, hp, alive, grow_t, base_color)


func broadcast_modular_part_state(part: ModularEnvironmentPart3D, impact_direction: Vector3 = Vector3.ZERO) -> void:
	if not is_server or part == null or not is_instance_valid(part):
		return
	rpc(
		"_rpc_modular_part_state",
		part.network_id,
		part.hp,
		part.is_destroyed,
		part.is_supported,
		impact_direction,
		part.global_transform,
		part.linear_velocity,
		part.angular_velocity,
		part.regen_timer
	)


func send_modular_part_state_to_peer(peer_id: int, part: ModularEnvironmentPart3D) -> void:
	if not is_server or peer_id == 1 or part == null or not is_instance_valid(part):
		return
	rpc_id(
		peer_id,
		"_rpc_modular_part_state",
		part.network_id,
		part.hp,
		part.is_destroyed,
		part.is_supported,
		Vector3.ZERO,
		part.global_transform,
		part.linear_velocity,
		part.angular_velocity,
		part.regen_timer
	)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_match_started(seed_value: int, difficulty: String) -> void:
	world_seed = seed_value
	match_started = true
	var manager := _get_game_manager()
	if manager != null:
		manager.on_remote_match_started(seed_value, difficulty)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_submit_input(sequence: int, throttle: float, steer: float, brake: float, handbrake: bool, boost: bool, aim: Vector3, weapon_index: int) -> void:
	if not is_server:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var manager := _get_game_manager()
	if manager != null:
		manager.apply_remote_input(sender, sequence, throttle, steer, brake, handbrake, boost, aim, weapon_index)


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_fire(sequence: int, timestamp_usec: int, weapon_index: int, aim_position: Vector3) -> void:
	if not is_server:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var manager := _get_game_manager()
	if manager != null:
		manager.handle_remote_fire(sender, sequence, timestamp_usec, weapon_index, aim_position)


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_ability(sequence: int, timestamp_usec: int, slot: int, aim_position: Vector3) -> void:
	if not is_server:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var manager := _get_game_manager()
	if manager != null:
		manager.handle_remote_ability(sender, sequence, timestamp_usec, slot, aim_position)


@rpc("authority", "call_remote", "unreliable", 2)
func _rpc_spawn_shot(owner_id: int, sequence: int, weapon_index: int, origin: Vector3, direction: Vector3) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.receive_authoritative_shot(owner_id, sequence, weapon_index, origin, direction)


@rpc("authority", "call_remote", "unreliable", 2)
func _rpc_spawn_arcane(owner_id: int, sequence: int, origin: Vector3, direction: Vector3) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.receive_authoritative_arcane(owner_id, sequence, origin, direction)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_fire_rejected(sequence: int) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.reject_predicted_shot(sequence)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_ability_rejected(sequence: int) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.reject_predicted_ability(sequence)


@rpc("authority", "call_remote", "unreliable", 2)
func _rpc_explosion(position: Vector3, radius: float, shake: float) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.render_network_explosion(position, radius, shake)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_spawn_wall(center: Vector3, direction: Vector3, lifetime: float) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.render_network_wall(center, direction, lifetime)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_spawn_deployable(kind: String, position: Vector3, velocity: Vector3, lifetime: float) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.render_network_deployable(kind, position, velocity, lifetime)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_terrain_crater(crater_id: int, position: Vector3, radius: float, depth: float, rim_height: float, regeneration_seconds: float) -> void:
	var manager := _get_game_manager()
	if manager != null and manager.terrain_damage != null:
		manager.terrain_damage.apply_network_impact(crater_id, position, radius, depth, rim_height, regeneration_seconds)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_terrain_reset(crater_id: int) -> void:
	var manager := _get_game_manager()
	if manager != null and manager.terrain_damage != null:
		manager.terrain_damage.remove_network_impact(crater_id)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_terrain_snapshot(snapshot: Array) -> void:
	var manager := _get_game_manager()
	if manager != null and manager.terrain_damage != null:
		manager.terrain_damage.apply_network_snapshot(snapshot)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _rpc_match_state(state: int, round_number: int, remaining_time: float, score_value: int, best_value: int, combo_value: float, combo_remaining: float, difficulty: String) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.apply_network_match_state(state, round_number, remaining_time, score_value, best_value, combo_value, combo_remaining, difficulty)


@rpc("authority", "call_remote", "unreliable", 2)
func _rpc_impact(position: Vector3, color: Color) -> void:
	var manager := _get_game_manager()
	if manager != null and manager.effects != null:
		manager.effects.spawn_impact(position, color)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_vehicle_ability_state(peer_id: int, state: Dictionary) -> void:
	var manager := _get_game_manager()
	if manager != null:
		manager.apply_network_vehicle_ability_state(peer_id, state)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_prop_state(network_id: int, hp: float, alive: bool, grow_t: float, base_color: Color) -> void:
	var manager := _get_game_manager()
	if manager != null and manager.world_props != null:
		manager.world_props.apply_network_prop_state(network_id, hp, alive, grow_t, base_color)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_modular_part_state(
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
	var manager := _get_game_manager()
	if manager != null and manager.world_props != null:
		manager.world_props.apply_network_modular_part_state(
			network_id,
			hp,
			destroyed,
			supported,
			impact_direction,
			world_transform,
			linear,
			angular,
			remaining_regen
		)


func _get_game_manager() -> GameManager:
	return get_tree().get_first_node_in_group("game_manager") as GameManager


func _on_peer_connected(peer_id: int) -> void:
	if not is_server:
		return
	var connected_peer := _peer.get_peer(peer_id)
	if connected_peer != null:
		connected_peer.set_timeout(PEER_TIMEOUT_FACTOR, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)
	peer_joined.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	peer_left.emit(peer_id)


func _on_connected_to_server() -> void:
	_connect_timer.stop()
	if _peer != null:
		var server_peer := _peer.get_peer(1)
		if server_peer != null:
			server_peer.set_timeout(PEER_TIMEOUT_FACTOR, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)
	status_changed.emit("Conectado al servidor · esperando al anfitrión", true)


func _on_connection_failed() -> void:
	_connect_timer.stop()
	_clear_failed_peer()
	status_changed.emit("Falló la conexión. Verifica la IP y el puerto UDP %d." % DEFAULT_PORT, false)


func _on_server_disconnected() -> void:
	_clear_failed_peer()
	session_closed.emit()
	status_changed.emit("Se perdió la conexión con el servidor.", false)


func _on_connect_timeout() -> void:
	if is_online and not is_server and _peer != null and _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		_clear_failed_peer()
		status_changed.emit("Tiempo de conexión agotado.", false)


func _clear_failed_peer() -> void:
	if _peer != null:
		_peer.close()
	multiplayer.multiplayer_peer = null
	_peer = null
	is_online = false
	is_server = false
	match_started = false
