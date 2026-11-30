class_name Arena
extends Node2D

signal brick_destroyed(cell: Vector2i)
signal pickup_spawned(pickup: Pickup, cell: Vector2i)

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

const SAFE_SPAWN_CELLS: Array[Vector2i] = [
	Vector2i(1, 1),
	Vector2i(2, 1),
	Vector2i(1, 2),
]

@export_range(0.0, 1.0, 0.05) var brick_fill_ratio: float = 0.55
@export var randomize_on_ready: bool = true
@export var fixed_seed: int = 0

@export_group("Drop Chances")
@export_range(0.0, 1.0, 0.01) var coin_drop_chance: float = 0.35
@export_range(0.0, 1.0, 0.01) var bomb_up_drop_chance: float = 0.10
@export_range(0.0, 1.0, 0.01) var flame_up_drop_chance: float = 0.10
@export_range(0.0, 1.0, 0.01) var speed_boots_drop_chance: float = 0.08

var _drop_rng := RandomNumberGenerator.new()

@onready var floor_layer: TileMapLayer = $FloorLayer
@onready var tile_map_layer: TileMapLayer = $TileMapLayer
@onready var pickups_container: Node2D = $Pickups
@onready var player_spawn: Marker2D = $PlayerSpawn


func _ready() -> void:
	if fixed_seed != 0:
		_drop_rng.seed = fixed_seed + 997
	else:
		_drop_rng.randomize()

	_ensure_tileset_physics()
	if randomize_on_ready:
		generate_arena()


func generate_arena() -> void:
	if tile_map_layer == null:
		return

	var rng := RandomNumberGenerator.new()
	if fixed_seed != 0:
		rng.seed = fixed_seed
	else:
		rng.randomize()

	if floor_layer != null:
		floor_layer.clear()
	tile_map_layer.clear()

	if pickups_container != null:
		for child in pickups_container.get_children():
			child.queue_free()

	for y in range(GRID_HEIGHT):
		for x in range(GRID_WIDTH):
			var cell := Vector2i(x, y)
			if floor_layer != null:
				floor_layer.set_cell(cell, SOURCE_ID, _floor_atlas_for_cell(cell))

			if _is_outer_border(cell):
				tile_map_layer.set_cell(cell, SOURCE_ID, ATLAS_BORDER_WALL)
			elif _is_interior_pillar(cell):
				tile_map_layer.set_cell(cell, SOURCE_ID, ATLAS_PILLAR)
			elif cell in SAFE_SPAWN_CELLS:
				continue
			elif rng.randf() < brick_fill_ratio:
				tile_map_layer.set_cell(cell, SOURCE_ID, ATLAS_CRACKED_BRICK)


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
	return grid_to_world(Vector2i(1, 1))


func is_cell_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID_WIDTH and cell.y >= 0 and cell.y < GRID_HEIGHT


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
	brick_destroyed.emit(cell)
	_roll_and_spawn_drop(cell)
	return true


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


func _is_outer_border(cell: Vector2i) -> bool:
	return cell.x == 0 or cell.x == GRID_WIDTH - 1 or cell.y == 0 or cell.y == GRID_HEIGHT - 1


func _is_interior_pillar(cell: Vector2i) -> bool:
	if _is_outer_border(cell):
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
