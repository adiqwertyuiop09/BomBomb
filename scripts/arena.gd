class_name Arena
extends Node2D

signal brick_destroyed(cell: Vector2i)
signal pickup_spawned(pickup: Pickup, cell: Vector2i)
signal portal_spawned(portal: ExitPortal, cell: Vector2i)

const GRID_WIDTH: int = 17
const GRID_HEIGHT: int = 11
const TILE_SIZE: int = 48
const SOURCE_ID: int = 0

const ATLAS_FLOOR_LIGHT := Vector2i(0, 0)
const ATLAS_FLOOR_DARK := Vector2i(1, 0)
const ATLAS_BORDER_WALL := Vector2i(2, 0)
const ATLAS_PILLAR := Vector2i(3, 0)
const ATLAS_CRACKED_BRICK := Vector2i(4, 0)

const PICKUP_SCENE: PackedScene = preload("res://scenes/entities/pickup.tscn")
const EXIT_PORTAL_SCENE: PackedScene = preload("res://scenes/entities/exit_portal.tscn")

const PLAYER_START_CELL := Vector2i(1, 1)
const SAFE_SPAWN_CELLS: Array[Vector2i] = [
	Vector2i(1, 1),
	Vector2i(2, 1),
	Vector2i(1, 2),
]

@export_range(0.0, 1.0, 0.05) var brick_fill_ratio: float = 0.48
@export var randomize_on_ready: bool = true
@export var fixed_seed: int = 0

@export_group("Drop Chances")
@export_range(0.0, 1.0, 0.01) var coin_drop_chance: float = 0.35
@export_range(0.0, 1.0, 0.01) var bomb_up_drop_chance: float = 0.10
@export_range(0.0, 1.0, 0.01) var flame_up_drop_chance: float = 0.10
@export_range(0.0, 1.0, 0.01) var speed_boots_drop_chance: float = 0.08

var exit_portal: ExitPortal = null
var portal_cell := Vector2i(-1, -1)
var _drop_rng := RandomNumberGenerator.new()

@onready var floor_layer: TileMapLayer = $FloorLayer
@onready var portal_container: Node2D = $PortalContainer
@onready var tile_map_layer: TileMapLayer = $TileMapLayer
@onready var pickups_container: Node2D = $Pickups
@onready var player_spawn: Marker2D = $PlayerSpawn


func _ready() -> void:
	if fixed_seed != 0:
		_drop_rng.seed = fixed_seed + 997
	else:
		_drop_rng.randomize()

	_ensure_tileset_physics()
	if randomize_on_ready and get_parent() == get_tree().root:
		generate_arena()


func generate_arena(custom_brick_ratio: float = -1.0, spawn_exit_portal: bool = true) -> void:
	if tile_map_layer == null:
		return

	var effective_ratio: float = brick_fill_ratio if custom_brick_ratio < 0.0 else clampf(custom_brick_ratio, 0.0, 0.85)

	var rng := RandomNumberGenerator.new()
	if fixed_seed != 0:
		rng.seed = fixed_seed
	else:
		rng.randomize()

	if floor_layer != null:
		floor_layer.clear()
	tile_map_layer.clear()
	clear_pickups()
	_clear_portal()

	var brick_cells: Array[Vector2i] = []
	var far_brick_cells: Array[Vector2i] = []
	var far_open_cells: Array[Vector2i] = []

	for y in range(GRID_HEIGHT):
		for x in range(GRID_WIDTH):
			var cell := Vector2i(x, y)
			if floor_layer != null:
				floor_layer.set_cell(cell, SOURCE_ID, _floor_atlas_for_cell(cell))

			if is_outer_border_cell(cell):
				tile_map_layer.set_cell(cell, SOURCE_ID, ATLAS_BORDER_WALL)
			elif _is_interior_pillar(cell):
				tile_map_layer.set_cell(cell, SOURCE_ID, ATLAS_PILLAR)
			elif cell in SAFE_SPAWN_CELLS:
				continue
			elif rng.randf() < effective_ratio:
				tile_map_layer.set_cell(cell, SOURCE_ID, ATLAS_CRACKED_BRICK)
				brick_cells.append(cell)
				if _tile_distance_from_spawn(cell) >= 5.0:
					far_brick_cells.append(cell)
			else:
				if _tile_distance_from_spawn(cell) >= 5.0:
					far_open_cells.append(cell)

	while far_open_cells.size() < 16 and far_brick_cells.size() > 4:
		var idx: int = rng.randi_range(0, far_brick_cells.size() - 1)
		var freed_cell: Vector2i = far_brick_cells[idx]
		far_brick_cells.remove_at(idx)
		brick_cells.erase(freed_cell)
		tile_map_layer.erase_cell(freed_cell)
		far_open_cells.append(freed_cell)

	if spawn_exit_portal:
		if far_brick_cells.is_empty():
			var fallback_cell := Vector2i(6, 1)
			tile_map_layer.set_cell(fallback_cell, SOURCE_ID, ATLAS_CRACKED_BRICK)
			far_brick_cells.append(fallback_cell)
			brick_cells.append(fallback_cell)

		portal_cell = far_brick_cells[rng.randi_range(0, far_brick_cells.size() - 1)]
		_spawn_hidden_portal(portal_cell)


func get_valid_zombie_spawn_cells(
	count: int,
	min_tile_distance: float = 5.0,
	excluded_cells: Array[Vector2i] = []
) -> Array[Vector2i]:
	var non_los_candidates: Array[Vector2i] = []
	var los_candidates: Array[Vector2i] = []
	for y in range(1, GRID_HEIGHT - 1):
		for x in range(1, GRID_WIDTH - 1):
			var cell := Vector2i(x, y)
			if cell in SAFE_SPAWN_CELLS or cell in excluded_cells or is_cell_solid(cell):
				continue
			if _tile_distance_from_spawn(cell) < min_tile_distance:
				continue
			if _has_clear_corridor_to_spawn(cell):
				los_candidates.append(cell)
			else:
				non_los_candidates.append(cell)

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_shuffle_cells(non_los_candidates, rng)
	_shuffle_cells(los_candidates, rng)

	var ordered_candidates: Array[Vector2i] = []
	ordered_candidates.append_array(non_los_candidates)
	ordered_candidates.append_array(los_candidates)

	var chosen: Array[Vector2i] = []
	if ordered_candidates.is_empty():
		return chosen

	for idx in range(count):
		chosen.append(ordered_candidates[idx % ordered_candidates.size()])
	return chosen


func get_far_boss_spawn_cell(min_tile_distance: float = 8.0) -> Vector2i:
	var far_non_los: Array[Vector2i] = []
	var far_any: Array[Vector2i] = []
	var all_valid: Array[Vector2i] = []

	for y in range(1, GRID_HEIGHT - 1):
		for x in range(1, GRID_WIDTH - 1):
			var cell := Vector2i(x, y)
			if cell in SAFE_SPAWN_CELLS or is_cell_solid(cell):
				continue
			all_valid.append(cell)
			if _tile_distance_from_spawn(cell) >= min_tile_distance:
				far_any.append(cell)
				if not _has_clear_corridor_to_spawn(cell):
					far_non_los.append(cell)

	if all_valid.is_empty():
		return Vector2i(-1, -1)

	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var tier: Array[Vector2i] = far_non_los if not far_non_los.is_empty() else far_any
	if tier.is_empty():
		all_valid.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return _tile_distance_from_spawn(a) > _tile_distance_from_spawn(b)
		)
		return all_valid[0]

	_shuffle_cells(tier, rng)
	tier.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _tile_distance_from_spawn(a) > _tile_distance_from_spawn(b)
	)
	var top_count: int = mini(3, tier.size())
	return tier[rng.randi_range(0, top_count - 1)]


func clear_pickups() -> void:
	if pickups_container == null:
		return
	for child in pickups_container.get_children():
		child.queue_free()


func set_portal_unlocked(unlocked: bool) -> void:
	if exit_portal != null and is_instance_valid(exit_portal):
		exit_portal.set_unlocked(unlocked)


func grid_to_local(cell: Vector2i) -> Vector2:
	if tile_map_layer != null:
		return tile_map_layer.map_to_local(cell)
	return Vector2(
		float(cell.x * TILE_SIZE) + float(TILE_SIZE) * 0.5,
		float(cell.y * TILE_SIZE) + float(TILE_SIZE) * 0.5
	)


func grid_to_world(cell: Vector2i) -> Vector2:
	return to_global(grid_to_local(cell))


func world_to_grid(world_pos: Vector2) -> Vector2i:
	var local_pos: Vector2 = to_local(world_pos)
	if tile_map_layer != null:
		return tile_map_layer.local_to_map(local_pos)
	return Vector2i(
		floori(local_pos.x / float(TILE_SIZE)),
		floori(local_pos.y / float(TILE_SIZE))
	)


func get_player_spawn_world_position() -> Vector2:
	if player_spawn != null:
		return player_spawn.global_position
	return grid_to_world(PLAYER_START_CELL)


func is_cell_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID_WIDTH and cell.y >= 0 and cell.y < GRID_HEIGHT


func is_interior_cell(cell: Vector2i) -> bool:
	return cell.x >= 1 and cell.x <= GRID_WIDTH - 2 and cell.y >= 1 and cell.y <= GRID_HEIGHT - 2


func is_world_outside_interior_bounds(world_pos: Vector2, body_radius: float = 16.0) -> bool:
	var local_pos: Vector2 = to_local(world_pos)
	var min_x: float = float(TILE_SIZE) + body_radius
	var max_x: float = float((GRID_WIDTH - 1) * TILE_SIZE) - body_radius
	var min_y: float = float(TILE_SIZE) + body_radius
	var max_y: float = float((GRID_HEIGHT - 1) * TILE_SIZE) - body_radius
	return (
		local_pos.x < min_x - 0.05
		or local_pos.x > max_x + 0.05
		or local_pos.y < min_y - 0.05
		or local_pos.y > max_y + 0.05
	)


func clamp_world_to_interior_bounds(world_pos: Vector2, body_radius: float = 16.0) -> Vector2:
	var local_pos: Vector2 = to_local(world_pos)
	var min_x: float = float(TILE_SIZE) + body_radius
	var max_x: float = float((GRID_WIDTH - 1) * TILE_SIZE) - body_radius
	var min_y: float = float(TILE_SIZE) + body_radius
	var max_y: float = float((GRID_HEIGHT - 1) * TILE_SIZE) - body_radius
	var clamped_local := Vector2(
		clampf(local_pos.x, min_x, max_x),
		clampf(local_pos.y, min_y, max_y)
	)
	return to_global(clamped_local)


func get_nearest_walkable_cell(world_pos: Vector2) -> Vector2i:
	var raw_cell: Vector2i = world_to_grid(world_pos)
	var clamped := Vector2i(
		clampi(raw_cell.x, 1, GRID_WIDTH - 2),
		clampi(raw_cell.y, 1, GRID_HEIGHT - 2)
	)
	if not is_cell_solid(clamped):
		return clamped

	var best_cell := PLAYER_START_CELL
	var best_dist: float = INF
	for y in range(1, GRID_HEIGHT - 1):
		for x in range(1, GRID_WIDTH - 1):
			var c := Vector2i(x, y)
			if is_cell_solid(c):
				continue
			var d: float = grid_to_world(c).distance_squared_to(world_pos)
			if d < best_dist:
				best_dist = d
				best_cell = c
	return best_cell


func is_outer_border_cell(cell: Vector2i) -> bool:
	return cell.x <= 0 or cell.x >= GRID_WIDTH - 1 or cell.y <= 0 or cell.y >= GRID_HEIGHT - 1


func is_cell_indestructible(cell: Vector2i) -> bool:
	if not is_cell_in_bounds(cell):
		return true
	if tile_map_layer == null or tile_map_layer.get_cell_source_id(cell) == -1:
		return false
	var atlas: Vector2i = tile_map_layer.get_cell_atlas_coords(cell)
	return atlas == ATLAS_BORDER_WALL or atlas == ATLAS_PILLAR


func is_cell_destructible(cell: Vector2i) -> bool:
	if tile_map_layer == null or not is_cell_in_bounds(cell):
		return false
	if tile_map_layer.get_cell_source_id(cell) == -1:
		return false
	return tile_map_layer.get_cell_atlas_coords(cell) == ATLAS_CRACKED_BRICK


func is_cell_solid(cell: Vector2i) -> bool:
	return is_cell_indestructible(cell) or is_cell_destructible(cell)


func destroy_brick_at(cell: Vector2i) -> bool:
	if not is_cell_destructible(cell):
		return false
	tile_map_layer.erase_cell(cell)
	GameState.add_ultimate_charge(3.0)
	brick_destroyed.emit(cell)
	if cell != portal_cell:
		_roll_and_spawn_drop(cell)
	return true


func _spawn_hidden_portal(cell: Vector2i) -> void:
	if EXIT_PORTAL_SCENE == null:
		return
	var portal := EXIT_PORTAL_SCENE.instantiate() as ExitPortal
	if portal == null:
		return
	var parent_node: Node = portal_container if portal_container != null else self
	parent_node.add_child(portal)
	portal.setup(cell, grid_to_world(cell), false)
	exit_portal = portal
	portal_spawned.emit(portal, cell)


func _clear_portal() -> void:
	exit_portal = null
	portal_cell = Vector2i(-1, -1)
	if portal_container != null:
		for child in portal_container.get_children():
			child.queue_free()


func _tile_distance_from_spawn(cell: Vector2i) -> float:
	return Vector2(cell - PLAYER_START_CELL).length()


func _has_clear_corridor_to_spawn(cell: Vector2i) -> bool:
	if cell.y == PLAYER_START_CELL.y:
		var start_x: int = mini(PLAYER_START_CELL.x, cell.x) + 1
		var end_x: int = maxi(PLAYER_START_CELL.x, cell.x)
		for x in range(start_x, end_x):
			if is_cell_solid(Vector2i(x, cell.y)):
				return false
		return true
	if cell.x == PLAYER_START_CELL.x:
		var start_y: int = mini(PLAYER_START_CELL.y, cell.y) + 1
		var end_y: int = maxi(PLAYER_START_CELL.y, cell.y)
		for y in range(start_y, end_y):
			if is_cell_solid(Vector2i(cell.x, y)):
				return false
		return true
	return false


func _shuffle_cells(cells: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(cells.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp


func _roll_and_spawn_drop(cell: Vector2i) -> void:
	var roll: float = _drop_rng.randf()
	var threshold: float = coin_drop_chance
	if roll < threshold:
		call_deferred("_spawn_pickup_deferred", int(Pickup.Type.COIN), cell)
		return

	threshold += bomb_up_drop_chance
	if roll < threshold:
		call_deferred("_spawn_pickup_deferred", int(Pickup.Type.BOMB_UP), cell)
		return

	threshold += flame_up_drop_chance
	if roll < threshold:
		call_deferred("_spawn_pickup_deferred", int(Pickup.Type.FLAME_UP), cell)
		return

	threshold += speed_boots_drop_chance
	if roll < threshold:
		call_deferred("_spawn_pickup_deferred", int(Pickup.Type.SPEED_BOOTS), cell)


func _spawn_pickup_deferred(pickup_type_int: int, cell: Vector2i) -> void:
	if PICKUP_SCENE == null:
		return
	var pickup := PICKUP_SCENE.instantiate() as Pickup
	if pickup == null:
		return
	var target_parent: Node = pickups_container if pickups_container != null else self
	target_parent.add_child(pickup)
	pickup.setup(pickup_type_int as Pickup.Type, grid_to_world(cell))
	pickup_spawned.emit(pickup, cell)


func _is_interior_pillar(cell: Vector2i) -> bool:
	if is_outer_border_cell(cell):
		return false
	return cell.x % 2 == 0 and cell.y % 2 == 0


func _floor_atlas_for_cell(cell: Vector2i) -> Vector2i:
	return ATLAS_FLOOR_LIGHT if (cell.x + cell.y) % 2 == 0 else ATLAS_FLOOR_DARK


func _ensure_tileset_physics() -> void:
	if tile_map_layer == null or tile_map_layer.tile_set == null:
		return
	var ts: TileSet = tile_map_layer.tile_set
	if ts.get_physics_layers_count() == 0:
		ts.add_physics_layer(0)
		ts.set_physics_layer_collision_layer(0, 1)
		ts.set_physics_layer_collision_mask(0, 1)

	if not ts.has_source(SOURCE_ID):
		return
	var src: TileSetSource = ts.get_source(SOURCE_ID)
	if not (src is TileSetAtlasSource):
		return
	var atlas_src: TileSetAtlasSource = src as TileSetAtlasSource
	var half: float = float(TILE_SIZE) * 0.5
	var square := PackedVector2Array([
		Vector2(-half, -half),
		Vector2(half, -half),
		Vector2(half, half),
		Vector2(-half, half),
	])
	for solid_coords in [ATLAS_BORDER_WALL, ATLAS_PILLAR, ATLAS_CRACKED_BRICK]:
		if atlas_src.has_tile(solid_coords):
			var tile_data: TileData = atlas_src.get_tile_data(solid_coords, 0)
			if tile_data != null and tile_data.get_collision_polygons_count(0) == 0:
				tile_data.add_collision_polygon(0)
				tile_data.set_collision_polygon_points(0, 0, square)
