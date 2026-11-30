extends Node2D

const PLAYER_START_TILE := Vector2i(1, 1)
const STAGE_TIME_SECONDS: int = 150
const SHOP_AFTER_STAGES: Array[int] = [2, 4, 6, 8]

const BOMB_SCENE: PackedScene = preload("res://scenes/entities/bomb.tscn")
const EXPLOSION_SCENE: PackedScene = preload("res://scenes/entities/explosion.tscn")
const ZOMBIE_SCENE: PackedScene = preload("res://scenes/entities/zombie.tscn")

const SHAMBLER_DATA: ZombieData = preload("res://resources/zombies/shambler.tres")
const SPRINTER_DATA: ZombieData = preload("res://resources/zombies/sprinter.tres")

var zombies_remaining: int = 0
var _planted_bombs: Dictionary = {}
var _is_game_over: bool = false
var _is_transitioning: bool = false
var _is_shop_open: bool = false
var _pending_next_stage: int = 1

var _shake_strength: float = 0.0
var _shake_duration: float = 0.0
var _shake_timer: float = 0.0
var _shake_rng := RandomNumberGenerator.new()

@onready var arena: Arena = $Arena
@onready var entities_root: Node2D = $Entities
@onready var player: Player = $Player
@onready var hud: HUD = $HUD
@onready var game_over_overlay: GameOverOverlay = $GameOver
@onready var supply_shop: SupplyShop = $SupplyShop


func _ready() -> void:
	_shake_rng.randomize()

	if player != null:
		player.bomb_place_requested.connect(_on_player_bomb_place_requested)
		player.remote_trigger_requested.connect(_on_player_remote_trigger_requested)
		player.ultimate_requested.connect(_on_player_ultimate_requested)
		player.player_died.connect(_on_player_died)

	if player != null and hud != null:
		player.bomb_slot_changed.connect(_on_player_bomb_slot_changed)
		hud.bomb_slot_selected.connect(_on_hud_bomb_slot_selected)

	if hud != null:
		hud.stage_timer_expired.connect(_on_stage_timer_expired)

	if game_over_overlay != null:
		game_over_overlay.retry_stage_requested.connect(_on_retry_stage_requested)
		game_over_overlay.new_run_requested.connect(_on_new_run_requested)

	if supply_shop != null:
		supply_shop.continue_pressed.connect(_on_supply_shop_continue)

	if GameState.has_saved_run() and GameState.load_run():
		if GameState.hp <= 0:
			GameState.hp = GameState.max_hp
		start_stage(GameState.current_stage)
	else:
		GameState.reset_run()
		start_stage(1)


func _process(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer <= 0.0:
			position = Vector2.ZERO
		else:
			var decay: float = _shake_timer / maxf(0.01, _shake_duration)
			var mag: float = _shake_strength * decay
			position = Vector2(
				_shake_rng.randf_range(-mag, mag),
				_shake_rng.randf_range(-mag, mag)
			)


func start_stage(stage_num: int) -> void:
	_is_game_over = false
	_is_transitioning = false
	_is_shop_open = false
	position = Vector2.ZERO
	GameState.current_stage = stage_num

	_clear_dynamic_entities()

	if game_over_overlay != null:
		game_over_overlay.hide_overlay()
	if supply_shop != null:
		supply_shop.close_shop()

	if arena != null:
		arena.generate_arena()
		if arena.exit_portal != null and not arena.exit_portal.portal_entered.is_connected(_on_exit_portal_entered):
			arena.exit_portal.portal_entered.connect(_on_exit_portal_entered)

	if player != null and arena != null:
		player.prepare_for_stage(arena.grid_to_world(PLAYER_START_TILE))

	_spawn_stage_zombies(stage_num)

	if hud != null:
		hud.sync_from_game_state()
		hud.set_zombie_count(zombies_remaining)
		hud.reset_stage_timer(STAGE_TIME_SECONDS)


func _spawn_stage_zombies(stage_num: int) -> void:
	zombies_remaining = 0
	if arena == null or ZOMBIE_SCENE == null:
		return

	var wave: Array[ZombieData] = _build_stage_wave(stage_num)
	var spawn_cells: Array[Vector2i] = arena.get_valid_zombie_spawn_cells(wave.size(), 4.0)
	var container: Node = entities_root if entities_root != null else self

	for i in range(mini(wave.size(), spawn_cells.size())):
		var zombie := ZOMBIE_SCENE.instantiate() as Zombie
		if zombie == null:
			continue
		var bonus_hp: int = 1 if (stage_num >= 5 and i % 2 == 0) else 0
		container.add_child(zombie)
		zombie.setup(wave[i], arena.grid_to_world(spawn_cells[i]), arena, player, _planted_bombs, bonus_hp)
		zombie.died.connect(_on_zombie_died)
		zombies_remaining += 1

	arena.set_portal_unlocked(zombies_remaining <= 0)


func _build_stage_wave(stage_num: int) -> Array[ZombieData]:
	var wave: Array[ZombieData] = []
	if stage_num <= 1:
		for _i in range(3):
			wave.append(SHAMBLER_DATA)
	elif stage_num == 2:
		for _i in range(5):
			wave.append(SHAMBLER_DATA)
	else:
		var total_count: int = 3 + stage_num
		var sprinter_count: int = mini(total_count - 2, maxi(2, stage_num - 1))
		var shambler_count: int = maxi(1, total_count - sprinter_count)
		for _i in range(shambler_count):
			wave.append(SHAMBLER_DATA)
		for _i in range(sprinter_count):
			wave.append(SPRINTER_DATA)
	return wave


func _on_zombie_died(_zombie: Zombie) -> void:
	zombies_remaining = maxi(0, zombies_remaining - 1)
	if hud != null:
		hud.set_zombie_count(zombies_remaining)
	if zombies_remaining == 0 and arena != null:
		arena.set_portal_unlocked(true)


func _on_exit_portal_entered() -> void:
	if _is_game_over or _is_transitioning or _is_shop_open or zombies_remaining > 0:
		return
	_is_transitioning = true

	var cleared_stage: int = GameState.current_stage
	GameState.record_stage_cleared(cleared_stage)

	if cleared_stage >= GameState.MAX_STAGE:
		var final_coins: int = GameState.coins
		GameState.save_run()
		_trigger_end_overlay("ALL 10 STAGES SURVIVED!", true, cleared_stage, final_coins)
		return

	var next_stage: int = cleared_stage + 1
	GameState.current_stage = next_stage
	GameState.save_run()

	if cleared_stage in SHOP_AFTER_STAGES and supply_shop != null:
		_pending_next_stage = next_stage
		call_deferred("_open_supply_shop_deferred", cleared_stage)
	else:
		call_deferred("start_stage", next_stage)


func _open_supply_shop_deferred(cleared_stage: int) -> void:
	_is_shop_open = true
	if hud != null:
		hud.set_timer_active(false)
	if player != null:
		player.is_input_locked = true
		player.velocity = Vector2.ZERO
	_clear_dynamic_entities()
	if supply_shop != null:
		supply_shop.open_shop(cleared_stage)


func _on_supply_shop_continue() -> void:
	_is_shop_open = false
	GameState.current_stage = _pending_next_stage
	GameState.save_run()
	start_stage(_pending_next_stage)


func _on_player_bomb_place_requested(world_pos: Vector2, slot_index: int) -> void:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	if arena == null or player == null or BOMB_SCENE == null:
		return

	_prune_invalid_bombs()
	if _planted_bombs.size() >= GameState.max_bombs:
		return

	var cell: Vector2i = arena.world_to_grid(world_pos)
	if not arena.is_cell_in_bounds(cell) or arena.is_cell_solid(cell):
		return
	if _planted_bombs.has(cell):
		return

	var chosen_slot: int = clampi(slot_index + 1, 1, 5)
	if not GameState.can_use_bomb_slot(chosen_slot):
		chosen_slot = GameState.BombType.CLASSIC
		player.active_bomb_slot = 0
		if hud != null:
			hud.select_bomb_slot(0)

	if not GameState.consume_bomb_ammo(chosen_slot):
		return

	var bomb := BOMB_SCENE.instantiate() as Bomb
	if bomb == null:
		return

	var container: Node = entities_root if entities_root != null else self
	container.add_child(bomb)
	bomb.setup(cell, arena.grid_to_world(cell), GameState.blast_range, player, chosen_slot)
	_planted_bombs[cell] = bomb
	bomb.detonated.connect(_on_bomb_detonated)


func _on_player_remote_trigger_requested() -> void:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	_prune_invalid_bombs()
	var c4_list: Array[Bomb] = []
	for key in _planted_bombs.keys():
		var b := _planted_bombs[key] as Bomb
		if b != null and is_instance_valid(b) and b.is_remote_c4():
			c4_list.append(b)
	for c4 in c4_list:
		if is_instance_valid(c4):
			c4.detonate()


func _on_player_ultimate_requested(_world_pos: Vector2) -> void:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	if arena == null or player == null or EXPLOSION_SCENE == null:
		return
	if not GameState.consume_ultimate():
		return

	var center_cell: Vector2i = arena.world_to_grid(player.global_position)
	var nuke := EXPLOSION_SCENE.instantiate() as Explosion
	if nuke == null:
		return

	var container: Node = entities_root if entities_root != null else self
	container.add_child(nuke)
	nuke.execute_tactical_nuke(center_cell, arena, _planted_bombs)

	if hud != null:
		hud.trigger_white_flash()
	_trigger_screen_shake(9.0, 0.35)


func _on_bomb_detonated(bomb: Bomb, cell: Vector2i, _world_pos: Vector2, range_tiles: int, bomb_type_id: int) -> void:
	if _planted_bombs.get(cell) == bomb:
		_planted_bombs.erase(cell)

	if _is_transitioning or _is_shop_open or arena == null or EXPLOSION_SCENE == null:
		return

	var explosion := EXPLOSION_SCENE.instantiate() as Explosion
	if explosion == null:
		return

	var container: Node = entities_root if entities_root != null else self
	container.add_child(explosion)
	explosion.execute_blast(cell, range_tiles, arena, _planted_bombs, bomb_type_id, container)


func _trigger_screen_shake(strength: float, duration_sec: float) -> void:
	_shake_strength = strength
	_shake_duration = duration_sec
	_shake_timer = duration_sec


func _clear_dynamic_entities() -> void:
	_planted_bombs.clear()
	if entities_root != null:
		for child in entities_root.get_children():
			if child is Bomb:
				(child as Bomb)._has_exploded = true
			child.queue_free()
	if arena != null:
		arena.clear_pickups()


func _prune_invalid_bombs() -> void:
	var stale_cells: Array[Vector2i] = []
	for key in _planted_bombs.keys():
		var b: Variant = _planted_bombs[key]
		if b == null or not is_instance_valid(b):
			stale_cells.append(key as Vector2i)
	for cell in stale_cells:
		_planted_bombs.erase(cell)


func _on_player_died() -> void:
	_trigger_end_overlay("OUT OF HEARTS", false, GameState.current_stage, GameState.coins)


func _on_stage_timer_expired() -> void:
	_trigger_end_overlay("TIME EXPIRED (00:00)", false, GameState.current_stage, GameState.coins)


func _trigger_end_overlay(reason: String, is_victory: bool, stage_reached: int, coins_earned: int) -> void:
	if _is_game_over:
		return
	_is_game_over = true
	position = Vector2.ZERO
	_shake_timer = 0.0

	if hud != null:
		hud.set_timer_active(false)
	if player != null:
		player.is_input_locked = true

	if entities_root != null:
		for child in entities_root.get_children():
			child.set_process(false)
			child.set_physics_process(false)

	if game_over_overlay != null:
		game_over_overlay.show_game_over(stage_reached, coins_earned, reason, is_victory)


func _on_retry_stage_requested() -> void:
	if GameState.has_saved_run() and GameState.load_run():
		GameState.hp = GameState.max_hp
		GameState.save_run()
		start_stage(GameState.current_stage)
	else:
		GameState.reset_run()
		start_stage(1)


func _on_new_run_requested() -> void:
	start_stage(1)


func _on_player_bomb_slot_changed(slot_index: int) -> void:
	if hud != null and hud.active_slot != slot_index:
		hud.select_bomb_slot(slot_index)


func _on_hud_bomb_slot_selected(slot_index: int) -> void:
	if player != null and player.active_bomb_slot != slot_index:
		player.active_bomb_slot = slot_index
