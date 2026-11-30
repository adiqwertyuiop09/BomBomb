extends Node2D

const PLAYER_START_TILE := Vector2i(1, 1)
const BOMB_SCENE: PackedScene = preload("res://scenes/entities/bomb.tscn")
const EXPLOSION_SCENE: PackedScene = preload("res://scenes/entities/explosion.tscn")

var _planted_bombs: Dictionary = {}

@onready var arena: Arena = $Arena
@onready var entities_root: Node2D = $Entities
@onready var player: Player = $Player
@onready var hud: HUD = $HUD


func _ready() -> void:
	if arena != null and player != null:
		player.global_position = arena.grid_to_world(PLAYER_START_TILE)
		player.bomb_place_requested.connect(_on_player_bomb_place_requested)
		player.player_died.connect(_on_player_died)

	if player != null and hud != null:
		player.bomb_slot_changed.connect(_on_player_bomb_slot_changed)
		hud.bomb_slot_selected.connect(_on_hud_bomb_slot_selected)
		player.hp_changed.connect(hud.set_hp)
		player.coins_changed.connect(hud.update_coins)
		player.bomb_stats_changed.connect(hud.update_bomb_stats)

		hud.set_hp(player.current_hp)
		hud.set_level_and_xp(1, 35.0)
		hud.set_stage(1)
		hud.set_timer_seconds(150)
		hud.set_zombie_count(0)
		hud.update_coins(player.coins)
		hud.update_bomb_stats(player.max_bombs, player.blast_range)


func _on_player_bomb_place_requested(world_pos: Vector2, _slot_index: int) -> void:
	if arena == null or player == null or BOMB_SCENE == null:
		return

	_prune_invalid_bombs()
	if _planted_bombs.size() >= player.max_bombs:
		return

	var cell: Vector2i = arena.world_to_grid(world_pos)
	if not arena.is_cell_in_bounds(cell) or arena.is_cell_solid(cell):
		return
	if _planted_bombs.has(cell):
		return

	var bomb := BOMB_SCENE.instantiate() as Bomb
	if bomb == null:
		return

	var container: Node = entities_root if entities_root != null else self
	container.add_child(bomb)
	bomb.setup(cell, arena.grid_to_world(cell), player.blast_range, player)
	_planted_bombs[cell] = bomb
	bomb.detonated.connect(_on_bomb_detonated)


func _on_bomb_detonated(bomb: Bomb, cell: Vector2i, _world_pos: Vector2, range_tiles: int) -> void:
	if _planted_bombs.get(cell) == bomb:
		_planted_bombs.erase(cell)

	if arena == null or EXPLOSION_SCENE == null:
		return

	var explosion := EXPLOSION_SCENE.instantiate() as Explosion
	if explosion == null:
		return

	var container: Node = entities_root if entities_root != null else self
	container.add_child(explosion)
	explosion.execute_blast(cell, range_tiles, arena, _planted_bombs)


func _prune_invalid_bombs() -> void:
	var stale_cells: Array[Vector2i] = []
	for key in _planted_bombs.keys():
		var b: Variant = _planted_bombs[key]
		if b == null or not is_instance_valid(b):
			stale_cells.append(key as Vector2i)
	for cell in stale_cells:
		_planted_bombs.erase(cell)


func _on_player_died() -> void:
	await get_tree().create_timer(1.0).timeout
	if player != null and is_instance_valid(player) and arena != null:
		player.respawn_at(arena.grid_to_world(PLAYER_START_TILE))


func _on_player_bomb_slot_changed(slot_index: int) -> void:
	if hud != null and hud.active_slot != slot_index:
		hud.select_bomb_slot(slot_index)


func _on_hud_bomb_slot_selected(slot_index: int) -> void:
	if player != null and player.active_bomb_slot != slot_index:
		player.active_bomb_slot = slot_index
