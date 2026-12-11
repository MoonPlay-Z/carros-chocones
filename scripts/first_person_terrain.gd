extends Node3D

## Terrain3D first-person mobile preset.
## Godot + Terrain3D cull per renderable/terrain-segment AABB against camera frustum.
## Nothing outside Camera3D FOV/frustum is rendered; occlusion culling is enabled too.

@export var render_distance_mobile: float = 120.0
@export var mesh_size_mobile: int = 24
@export var mesh_lods_mobile: int = 5
@export var render_layer: int = 1
@export var disable_shadows_for_mobile: bool = true

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Player/Camera3D
@onready var terrain: Terrain3D = $Terrain3D

func _ready() -> void:
	_configure_first_person_mobile()


func _configure_first_person_mobile() -> void:
	# First-person camera: only rendering what this camera can see.
	camera.current = true
	camera.fov = 75.0
	camera.near = 0.1
	camera.far = render_distance_mobile
	camera.cull_mask = render_layer
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.doppler_tracking = Camera3D.DOPPLER_TRACKING_DISABLED

	# Hook camera + clipmap tracking to player.
	terrain.set_camera(camera)
	terrain.clipmap_target = player
	terrain.collision_target = player
	terrain.render_layers = render_layer

	# Mobile-oriented Terrain3D mesh budget.
	terrain.mesh_size = mesh_size_mobile
	terrain.mesh_lods = mesh_lods_mobile
	terrain.tessellation_level = 0
	terrain.vertex_spacing = 1.0
	terrain.ocean_enabled = false

	# Keep bounding volumes tight; do not inflate FOV culling.
	terrain.cull_margin = 0.0
	terrain.render_layers = render_layer

	if disable_shadows_for_mobile:
		terrain.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF

	terrain.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	# Mobile material budget.
	var material: Terrain3DMaterial = terrain.material
	if material != null:
		material.max_regions = 128
		material.world_background = Terrain3DMaterial.NONE
		material.texture_filtering = Terrain3DMaterial.LINEAR
		material.auto_shader_enabled = false
		material.dual_scaling_enabled = false
		material.macro_variation_enabled = false
		material.projection_enabled = false
		material.shader_override_enabled = true

	# Godot uses per-instance AABB frustum culling; occlusion removes hidden content.
	get_viewport().use_occlusion_culling = true
