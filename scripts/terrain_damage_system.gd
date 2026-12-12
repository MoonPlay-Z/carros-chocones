class_name TerrainDamageSystem
extends Node

const MAP_SIZE: int = ChoconesConfig.TERRAIN_SIZE
const MAP_HALF: float = float(MAP_SIZE) * 0.5
const MAX_DEPTH: float = 1.6
const MAX_RAISE: float = 0.35
const REGEN_COLOR := Color(0.13, 0.09, 0.06, 1.0)

var terrain: Terrain3D
var collision_shape: HeightMapShape3D

var _base_heights: PackedFloat32Array = PackedFloat32Array()
var _current_heights: PackedFloat32Array = PackedFloat32Array()
var _craters: Dictionary = {}
var _surface_cells: Dictionary = {}
var _next_crater_id: int = 1


func setup(terrain_node: Terrain3D, height_shape: HeightMapShape3D) -> void:
	terrain = terrain_node
	collision_shape = height_shape
	if terrain == null or terrain.data == null or collision_shape == null:
		push_error("TerrainDamageSystem requires Terrain3D data and a HeightMapShape3D.")
		return
	_base_heights = collision_shape.map_data
	_current_heights = _base_heights.duplicate()


func apply_impact(
		world_position: Vector3,
		radius: float,
		depth: float,
		rim_height: float,
		regeneration_seconds: float
) -> int:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return -1
	var crater_id: int = _next_crater_id
	_next_crater_id += 1
	_apply_crater(crater_id, world_position, radius, depth, rim_height, regeneration_seconds)
	if NetworkManager.is_online:
		NetworkManager.broadcast_terrain_crater(crater_id, world_position, radius, depth, rim_height, regeneration_seconds)
	return crater_id


func apply_network_impact(
		crater_id: int,
		world_position: Vector3,
		radius: float,
		depth: float,
		rim_height: float,
		regeneration_seconds: float
) -> void:
	if NetworkManager.is_server:
		return
	_next_crater_id = maxi(_next_crater_id, crater_id + 1)
	if not _craters.has(crater_id):
		_apply_crater(crater_id, world_position, radius, depth, rim_height, regeneration_seconds)


func remove_network_impact(crater_id: int) -> void:
	if not NetworkManager.is_server:
		_remove_crater(crater_id)


func make_network_snapshot() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	for crater_id in _craters:
		var crater: Dictionary = _craters[crater_id]
		snapshot.append({
			"id": int(crater_id),
			"position": crater["position"],
			"radius": crater["radius"],
			"depth": crater["depth"],
			"rim_height": crater["rim_height"],
			"remaining": crater["remaining"],
		})
	return snapshot


func apply_network_snapshot(snapshot: Array) -> void:
	if NetworkManager.is_server:
		return
	reset_all()
	for item in snapshot:
		if not item is Dictionary:
			continue
		var crater: Dictionary = item
		apply_network_impact(
			int(crater.get("id", 0)),
			crater.get("position", Vector3.ZERO),
			float(crater.get("radius", 0.0)),
			float(crater.get("depth", 0.0)),
			float(crater.get("rim_height", 0.0)),
			float(crater.get("remaining", 0.0))
		)


func reset_all() -> void:
	if terrain == null or collision_shape == null:
		_craters.clear()
		_surface_cells.clear()
		return
	for cell_key in _surface_cells:
		var cell: Dictionary = _surface_cells[cell_key]
		_set_cell_height(cell_key, float(_base_heights[_height_index(cell_key)]))
		terrain.data.set_pixel(Terrain3DRegion.TYPE_COLOR, _world_position(cell_key), cell["base_color"])
	_current_heights = _base_heights.duplicate()
	collision_shape.map_data = _current_heights
	_craters.clear()
	_surface_cells.clear()
	terrain.data.update_maps(Terrain3DRegion.TYPE_HEIGHT, true, false)
	terrain.data.update_maps(Terrain3DRegion.TYPE_COLOR, true, false)


func _process(delta: float) -> void:
	if NetworkManager.is_online and not NetworkManager.is_server:
		return
	var expired: Array[int] = []
	for crater_id in _craters:
		var crater: Dictionary = _craters[crater_id]
		crater["remaining"] = float(crater["remaining"]) - delta
		if float(crater["remaining"]) <= 0.0:
			expired.append(int(crater_id))
	for crater_id in expired:
		_remove_crater(crater_id)
		if NetworkManager.is_online:
			NetworkManager.broadcast_terrain_reset(crater_id)


func _apply_crater(
		crater_id: int,
		world_position: Vector3,
		radius: float,
		depth: float,
		rim_height: float,
		regeneration_seconds: float
) -> void:
	if terrain == null or terrain.data == null or collision_shape == null:
		return
	var safe_radius: float = clampf(radius, 1.0, 12.0)
	var safe_depth: float = clampf(depth, 0.02, MAX_DEPTH)
	var safe_rim: float = clampf(rim_height, 0.0, MAX_RAISE)
	var safe_lifetime: float = maxf(regeneration_seconds, 0.1)
	var center_x: int = roundi(world_position.x + MAP_HALF)
	var center_z: int = roundi(world_position.z + MAP_HALF)
	var cell_radius: int = ceili(safe_radius)
	var changed_cells: Array[Vector2i] = []
	var crater_cells: Dictionary = {}

	for z in range(center_z - cell_radius, center_z + cell_radius + 1):
		if z < 0 or z >= MAP_SIZE:
			continue
		for x in range(center_x - cell_radius, center_x + cell_radius + 1):
			if x < 0 or x >= MAP_SIZE:
				continue
			var key := Vector2i(x, z)
			var world_cell: Vector3 = _world_position(key)
			var distance_ratio: float = Vector2(
				world_cell.x - world_position.x,
				world_cell.z - world_position.z
			).length() / safe_radius
			if distance_ratio > 1.0:
				continue

			var bowl: float = -safe_depth * pow(1.0 - distance_ratio, 2.0)
			var rim_factor: float = smoothstep(0.68, 0.98, distance_ratio)
			var height_delta: float = bowl + safe_rim * rim_factor
			if absf(height_delta) < 0.001:
				continue
			crater_cells[key] = height_delta
			changed_cells.append(key)
			var cell: Dictionary = _surface_cells.get(key, {
				"base_color": terrain.data.get_pixel(Terrain3DRegion.TYPE_COLOR, world_cell),
				"contributions": {},
			})
			var contributions: Dictionary = cell["contributions"]
			contributions[crater_id] = height_delta
			cell["contributions"] = contributions
			_surface_cells[key] = cell

	_craters[crater_id] = {
		"position": world_position,
		"radius": safe_radius,
		"depth": safe_depth,
		"rim_height": safe_rim,
		"remaining": safe_lifetime,
		"cells": crater_cells,
	}
	_refresh_cells(changed_cells)


func _remove_crater(crater_id: int) -> void:
	if not _craters.has(crater_id):
		return
	var crater: Dictionary = _craters[crater_id]
	var changed_cells: Array[Vector2i] = []
	for cell_key in crater["cells"]:
		var key: Vector2i = cell_key
		if not _surface_cells.has(key):
			continue
		var cell: Dictionary = _surface_cells[key]
		var contributions: Dictionary = cell["contributions"]
		contributions.erase(crater_id)
		cell["contributions"] = contributions
		if contributions.is_empty():
			terrain.data.set_pixel(Terrain3DRegion.TYPE_COLOR, _world_position(key), cell["base_color"])
			_surface_cells.erase(key)
		else:
			_surface_cells[key] = cell
		changed_cells.append(key)
	_craters.erase(crater_id)
	_refresh_cells(changed_cells)


func _refresh_cells(changed_cells: Array[Vector2i]) -> void:
	if changed_cells.is_empty():
		return
	for key in changed_cells:
		var index: int = _height_index(key)
		var height: float = float(_base_heights[index])
		var cell: Dictionary = _surface_cells.get(key, {})
		if not cell.is_empty():
			var contributions: Dictionary = cell["contributions"]
			for delta in contributions.values():
				height += float(delta)
			height = clampf(height, float(_base_heights[index]) - MAX_DEPTH, float(_base_heights[index]) + MAX_RAISE)
			var original_color: Color = cell["base_color"]
			var color_amount: float = clampf(absf(height - float(_base_heights[index])) / MAX_DEPTH, 0.25, 0.82)
			terrain.data.set_pixel(
				Terrain3DRegion.TYPE_COLOR,
				_world_position(key),
				original_color.lerp(REGEN_COLOR, color_amount)
			)
		_current_heights[index] = height
		_set_cell_height(key, height)
	collision_shape.map_data = _current_heights
	terrain.data.update_maps(Terrain3DRegion.TYPE_HEIGHT, true, false)
	terrain.data.update_maps(Terrain3DRegion.TYPE_COLOR, true, false)


func _set_cell_height(key: Vector2i, height: float) -> void:
	terrain.data.set_height(_world_position(key), height)


func _world_position(key: Vector2i) -> Vector3:
	return Vector3(float(key.x) - MAP_HALF, 0.0, float(key.y) - MAP_HALF)


func _height_index(key: Vector2i) -> int:
	return key.y * MAP_SIZE + key.x
