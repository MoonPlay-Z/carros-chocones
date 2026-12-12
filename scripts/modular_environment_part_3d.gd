class_name ModularEnvironmentPart3D
extends RigidBody3D

signal part_damaged(world_position: Vector3, tint: Color)
signal part_destroyed(part: ModularEnvironmentPart3D, source_entity: Node, impact_direction: Vector3)

@export var max_hp: float = 40.0
@export var support_level: int = 0
@export var part_tint: Color = Color.WHITE

var hp: float = 40.0
var is_destroyed: bool = false
var is_supported: bool = true
var regen_timer: float = 0.0
var network_id: int = -1

var _initial_transform: Transform3D
var _collision_shape: CollisionShape3D
var _visual: MeshInstance3D
var _visual_scale: Vector3 = Vector3.ONE


func configure(
		mesh: Mesh,
		shape: Shape3D,
		material: Material,
		hit_points: float,
		p_support_level: int,
		local_visual_scale: Vector3 = Vector3.ONE,
		tint: Color = Color.WHITE
) -> void:
	max_hp = maxf(hit_points, 1.0)
	hp = max_hp
	support_level = maxi(p_support_level, 0)
	part_tint = tint
	_visual_scale = local_visual_scale

	_collision_shape = CollisionShape3D.new()
	_collision_shape.shape = shape
	add_child(_collision_shape)

	_visual = MeshInstance3D.new()
	_visual.mesh = mesh
	_visual.material_override = material
	_visual.scale = _visual_scale
	_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_visual)


func _ready() -> void:
	add_to_group("environment_part")
	collision_layer = ChoconesConfig.COLLISION_LAYER_ENVIRONMENT
	collision_mask = ChoconesConfig.COLLISION_MASK_VEHICLE
	gravity_scale = 1.0
	linear_damp = 1.4
	angular_damp = 2.0
	can_sleep = true
	freeze = true
	hp = max_hp
	_initial_transform = global_transform


func update_regen(delta: float) -> void:
	if regen_timer <= 0.0:
		return
	regen_timer = maxf(0.0, regen_timer - delta)
	if regen_timer <= 0.0:
		reset_part()


func damage_part(
		amount: float,
		hit_position: Vector3,
		impact_direction: Vector3,
		source_entity: Node = null
) -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return
	if amount <= 0.0 or is_destroyed:
		return

	hp = maxf(0.0, hp - amount)
	part_damaged.emit(hit_position, part_tint)
	if hp > 0.0:
		return

	is_destroyed = true
	is_supported = false
	regen_timer = ChoconesConfig.PROP_REGEN_TIME
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_collision_shape.set_deferred("disabled", true)
	visible = false
	part_destroyed.emit(self, source_entity, impact_direction)


func apply_network_state(
		new_hp: float,
		destroyed: bool,
		supported: bool,
		impact_direction: Vector3,
		world_transform: Transform3D,
		linear: Vector3,
		angular: Vector3,
		remaining_regen: float
) -> void:
	hp = clampf(new_hp, 0.0, max_hp)
	is_destroyed = destroyed
	is_supported = supported
	regen_timer = maxf(remaining_regen, 0.0)
	global_transform = world_transform
	linear_velocity = linear
	angular_velocity = angular
	freeze = destroyed or supported
	visible = not destroyed
	collision_layer = 0 if destroyed else ChoconesConfig.COLLISION_LAYER_ENVIRONMENT
	collision_mask = 0 if destroyed else ChoconesConfig.COLLISION_MASK_VEHICLE
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", destroyed)
	if _visual != null:
		_visual.scale = _visual_scale


func lose_support(impact_direction: Vector3) -> void:
	if is_destroyed or not is_supported:
		return

	is_supported = false
	regen_timer = ChoconesConfig.PROP_REGEN_TIME
	freeze = false
	sleeping = false
	var fall_direction := impact_direction
	fall_direction.y = 0.0
	if fall_direction.length_squared() < 0.01:
		fall_direction = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	linear_velocity = fall_direction.normalized() * 2.5 + Vector3.UP * 3.5
	angular_velocity = Vector3(randf_range(-2.2, 2.2), randf_range(-2.2, 2.2), randf_range(-2.2, 2.2))


func reset_part() -> void:
	regen_timer = 0.0
	is_destroyed = false
	is_supported = true
	hp = max_hp
	freeze = true
	sleeping = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _initial_transform
	collision_layer = ChoconesConfig.COLLISION_LAYER_ENVIRONMENT
	collision_mask = ChoconesConfig.COLLISION_MASK_VEHICLE
	_collision_shape.set_deferred("disabled", false)
	_visual.scale = _visual_scale
	visible = true
