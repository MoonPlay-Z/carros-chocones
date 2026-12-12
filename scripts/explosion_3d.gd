class_name Explosion3D
extends Node3D

@export var radius: float = 4.0
@export var damage: float = 18.0
@export var impulse: float = 12.0
@export var camera_shake: float = 0.45
@export_flags_3d_physics var collision_mask: int = ChoconesConfig.COLLISION_MASK_VEHICLE

var source_entity: Node = null
var effects: Node = null
var audio: Node = null
var world_props: Node = null

var _remaining_life: float = 0.48
var _detonated: bool = false


func configure(
		world_position: Vector3,
		source: Node,
		effect_manager: Node,
		audio_manager: Node,
		props: Node,
		blast_radius: float,
		blast_damage: float,
		blast_impulse: float,
		shake_strength: float = 0.45
) -> void:
	global_position = world_position
	source_entity = source
	effects = effect_manager
	audio = audio_manager
	world_props = props
	radius = maxf(blast_radius, 0.1)
	damage = maxf(blast_damage, 0.0)
	impulse = maxf(blast_impulse, 0.0)
	camera_shake = maxf(shake_strength, 0.0)


func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	if not NetworkManager.is_online or NetworkManager.is_server:
		_apply_area_effect()
		if NetworkManager.is_online:
			NetworkManager.broadcast_explosion(global_position, radius, camera_shake)

	if effects != null and effects.has_method("spawn_explosion"):
		effects.call("spawn_explosion", global_position)
	if audio != null and audio.has_method("play_explode"):
		audio.call("play_explode")
	_request_camera_shake()


func _apply_area_effect() -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return
	if damage <= 0.0 and impulse <= 0.0:
		return

	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	if source_entity is CollisionObject3D:
		query.exclude = [(source_entity as CollisionObject3D).get_rid()]

	var hits: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(query, 96)
	var affected: Dictionary = {}
	var source_is_player: bool = source_entity != null and "is_player" in source_entity and bool(source_entity.get("is_player"))
	var attacker: Node = source_entity if source_entity != null and source_entity.is_in_group("vehicles") else null

	for hit in hits:
		var target := hit.get("collider") as Node3D
		if target == null or not is_instance_valid(target):
			continue
		var target_id: int = target.get_instance_id()
		if affected.has(target_id) or _is_source_or_child(target):
			continue
		affected[target_id] = true

		var offset: Vector3 = target.global_position - global_position
		var distance: float = offset.length()
		var falloff: float = clampf(1.0 - distance / radius, 0.2, 1.0)
		var direction: Vector3 = offset / distance if distance > 0.001 else Vector3.UP
		if damage > 0.0:
			if target.has_method("damage_part"):
				target.call("damage_part", damage * falloff, global_position, direction, source_entity)
			elif target.has_method("apply_damage"):
				target.call("apply_damage", damage * falloff, global_position, source_is_player, attacker)

		if impulse > 0.0 and target is RigidBody3D and not (target as RigidBody3D).freeze:
			(target as RigidBody3D).apply_central_impulse(direction * impulse * falloff)

	if world_props != null and world_props.has_method("damage_at_point") and damage > 0.0:
		world_props.call("damage_at_point", global_position, radius, damage, Vector3.UP, false, source_entity, false)


func _is_source_or_child(target: Node) -> bool:
	if source_entity == null:
		return false
	return target == source_entity or source_entity.is_ancestor_of(target)


func _request_camera_shake() -> void:
	var manager := get_tree().get_first_node_in_group("game_manager")
	if manager == null or not manager.has_method("request_camera_shake"):
		return
	var player := manager.get("player") as Node3D
	if player == null:
		return
	var max_distance: float = maxf(radius * 4.0, 1.0)
	var distance_falloff: float = clampf(1.0 - player.global_position.distance_to(global_position) / max_distance, 0.0, 1.0)
	if distance_falloff > 0.0:
		manager.call("request_camera_shake", camera_shake * distance_falloff)


func _process(delta: float) -> void:
	_remaining_life -= delta
	if _remaining_life <= 0.0:
		queue_free()
