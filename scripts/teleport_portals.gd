class_name TeleportPortals
extends Node3D

const PORTAL_RADIUS: float = 2.8
const PORTAL_EXIT_OFFSET: float = 4.2
const TELEPORT_COOLDOWN: float = 1.6

var terrain: Terrain3D
var _gates: Array[Dictionary] = []
var _cooldowns: Dictionary = {}


func setup(visual_parent: Node3D, terrain_node: Terrain3D) -> void:
	terrain = terrain_node
	if visual_parent == null:
		push_error("TeleportPortals requires a visual parent.")
		return
	var gate_data: Array[Dictionary] = [
		{"position": Vector3(13.5, 0.0, -9.0), "yaw": -0.6},
		{"position": Vector3(-145.0, 0.0, 145.0), "yaw": 2.2},
	]
	for gate_index in gate_data.size():
		var data: Dictionary = gate_data[gate_index]
		var position: Vector3 = data["position"]
		if terrain != null and terrain.data != null:
			var ground_height: float = terrain.data.get_height(position)
			if not is_nan(ground_height):
				position.y = ground_height
		var yaw: float = float(data["yaw"])
		var visual := RefVisuals.build_arcane_portal(
			visual_parent,
			position + Vector3.UP * 2.2,
			yaw
		)
		var trigger := Area3D.new()
		trigger.name = "TeleportGate%d" % gate_index
		trigger.collision_layer = 0
		trigger.collision_mask = ChoconesConfig.COLLISION_LAYER_WORLD
		trigger.monitoring = true
		trigger.monitorable = false
		var shape_node := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = PORTAL_RADIUS
		shape_node.shape = sphere
		trigger.add_child(shape_node)
		add_child(trigger)
		trigger.global_position = position + Vector3.UP * 1.1
		trigger.body_entered.connect(_on_body_entered.bind(gate_index))
		_gates.append({
			"position": position,
			"yaw": yaw,
			"visual": visual,
		})


func _process(delta: float) -> void:
	var expired: Array[int] = []
	for vehicle_id in _cooldowns:
		_cooldowns[vehicle_id] = float(_cooldowns[vehicle_id]) - delta
		if float(_cooldowns[vehicle_id]) <= 0.0:
			expired.append(int(vehicle_id))
	for vehicle_id in expired:
		_cooldowns.erase(vehicle_id)
	for gate in _gates:
		var visual: Node3D = gate["visual"]
		if is_instance_valid(visual) and visual.get_child_count() > 0:
			(visual.get_child(0) as Node3D).rotate_y(delta * 2.0)


func _on_body_entered(body: Node3D, gate_index: int) -> void:
	if not body is VehicleBody:
		return
	if NetworkManager.is_online and not NetworkManager.is_server:
		return
	var vehicle := body as VehicleBody
	if not vehicle.alive or gate_index < 0 or gate_index >= _gates.size():
		return
	var vehicle_id: int = vehicle.get_instance_id()
	if _cooldowns.has(vehicle_id):
		return
	var exit_index: int = 1 - gate_index
	var entry: Dictionary = _gates[gate_index]
	var exit: Dictionary = _gates[exit_index]
	var entry_basis := Basis(Vector3.UP, float(entry["yaw"]))
	var exit_basis := Basis(Vector3.UP, float(exit["yaw"]))
	var exit_forward: Vector3 = exit_basis * Vector3.FORWARD
	var relative_basis: Basis = entry_basis.inverse() * vehicle.global_transform.basis
	vehicle.global_transform = Transform3D(
		exit_basis * relative_basis,
		exit["position"] + exit_forward * PORTAL_EXIT_OFFSET + Vector3.UP * 0.75
	)
	vehicle.linear_velocity = exit_basis * entry_basis.inverse() * vehicle.linear_velocity
	vehicle.angular_velocity = Vector3.ZERO
	vehicle.reset_physics_interpolation()
	_cooldowns[vehicle_id] = TELEPORT_COOLDOWN
	if NetworkManager.is_online:
		NetworkManager.broadcast_impact(vehicle.global_position, Color("#c084fc"))
	var manager := get_tree().get_first_node_in_group("game_manager") as GameManager
	if manager != null and manager.combat != null:
		manager.combat.spawn_shockwave(exit["position"], Color("#c084fc"), 0.7, 2.2, 0.25)
