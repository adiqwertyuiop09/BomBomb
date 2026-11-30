class_name Zombie
extends CharacterBody2D

signal died(zombie: Zombie)

const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.RIGHT,
]
const CHASE_SPEED_MULTIPLIER: float = 1.2
const FROST_TINT := Color(0.42, 0.96, 1.45, 1.0)

@export var zombie_data: ZombieData

var current_hp: int = 1
var _move_dir: Vector2i = Vector2i.LEFT
var _last_decision_cell := Vector2i(-999, -999)
var _damage_cooldown: float = 0.0
var _flash_timer: float = 0.0
var _freeze_timer: float = 0.0
var _is_dying: bool = false
var _is_chasing_los: bool = false
var _last_hit_frost: bool = false

var _arena: Arena = null
var _player_target: Node2D = null
var _planted_bombs: Dictionary = {}
var _rng := RandomNumberGenerator.new()

@onready var visual_sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var contact_hitbox: Area2D = $ContactHitbox


func setup(data: ZombieData, world_pos: Vector2, arena_ref: Arena, player_ref: Node2D, bombs_dict: Dictionary, bonus_hp: int = 0) -> void:
	zombie_data = data
	global_position = world_pos
	_arena = arena_ref
	_player_target = player_ref
	_planted_bombs = bombs_dict
	_apply_zombie_data(bonus_hp)


func _ready() -> void:
	_rng.randomize()
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	if current_hp <= 0:
		_apply_zombie_data(0)
	if contact_hitbox != null:
		contact_hitbox.body_entered.connect(_on_contact_body_entered)
	if _arena != null:
		var start_cell: Vector2i = _arena.world_to_grid(global_position)
		_move_dir = _choose_direction(start_cell, true)
		_last_decision_cell = start_cell


func _process(delta: float) -> void:
	if _damage_cooldown > 0.0:
		_damage_cooldown = maxf(0.0, _damage_cooldown - delta)

	if _is_dying:
		return

	if _freeze_timer > 0.0:
		_freeze_timer = maxf(0.0, _freeze_timer - delta)

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)

	if visual_sprite != null:
		if _flash_timer > 0.0:
			visual_sprite.modulate = Color(2.6, 2.6, 2.6, 1.0)
		elif _freeze_timer > 0.0:
			visual_sprite.modulate = FROST_TINT
		else:
			visual_sprite.modulate = Color.WHITE


func _physics_process(delta: float) -> void:
	if _is_dying:
		velocity = Vector2.ZERO
		return

	if _freeze_timer > 0.0:
		velocity = Vector2.ZERO
		return

	_check_player_contact()

	var base_speed: float = zombie_data.move_speed if zombie_data != null else 75.0
	var active_speed: float = base_speed

	if _arena != null:
		var current_cell: Vector2i = _arena.world_to_grid(global_position)
		var cell_center: Vector2 = _arena.grid_to_world(current_cell)
		var dist_to_center: float = global_position.distance_to(cell_center)

		if dist_to_center <= 4.5 and current_cell != _last_decision_cell:
			_last_decision_cell = current_cell
			_move_dir = _choose_direction(current_cell, false)

		if zombie_data != null and zombie_data.chases_player:
			var los_dir: Vector2i = _get_clear_los_to_player(current_cell)
			if los_dir != Vector2i.ZERO:
				_is_chasing_los = true
				if los_dir == _move_dir or dist_to_center <= 8.0:
					_move_dir = los_dir
			else:
				_is_chasing_los = false
		else:
			_is_chasing_los = false

		if _is_chasing_los:
			active_speed *= CHASE_SPEED_MULTIPLIER

		var probe_vec: Vector2 = Vector2(_move_dir) * maxf(active_speed * delta + 2.0, 4.0)
		if _move_dir == Vector2i.ZERO or test_move(global_transform, probe_vec):
			_move_dir = _choose_direction(current_cell, true)
			_last_decision_cell = current_cell

		if _move_dir.x != 0:
			global_position.y = move_toward(global_position.y, cell_center.y, active_speed * 1.6 * delta)
		elif _move_dir.y != 0:
			global_position.x = move_toward(global_position.x, cell_center.x, active_speed * 1.6 * delta)

	if visual_sprite != null and _move_dir.x != 0:
		visual_sprite.flip_h = _move_dir.x < 0

	velocity = Vector2(_move_dir) * active_speed
	move_and_slide()

	if get_slide_collision_count() > 0 and _arena != null:
		var cell_now: Vector2i = _arena.world_to_grid(global_position)
		_move_dir = _choose_direction(cell_now, true)


func apply_freeze(duration_sec: float = 3.0) -> void:
	if _is_dying:
		return
	_freeze_timer = maxf(_freeze_timer, duration_sec)
	velocity = Vector2.ZERO
	if visual_sprite != null and _flash_timer <= 0.0:
		visual_sprite.modulate = FROST_TINT


func is_frozen() -> bool:
	return _freeze_timer > 0.0


func take_damage(amount: int = 1, is_frost: bool = false) -> void:
	if _is_dying or _damage_cooldown > 0.0:
		return
	_damage_cooldown = 0.35
	_last_hit_frost = is_frost
	current_hp -= maxi(1, amount)
	_flash_timer = 0.12
	if visual_sprite != null:
		visual_sprite.modulate = FROST_TINT if is_frost else Color(3.0, 3.0, 3.0, 1.0)

	if current_hp <= 0:
		_die()
	elif is_frost:
		apply_freeze(3.0)


func _die() -> void:
	if _is_dying:
		return
	_is_dying = true
	velocity = Vector2.ZERO
	if collision_shape != null:
		collision_shape.set_deferred("disabled", true)
	if contact_hitbox != null:
		contact_hitbox.set_deferred("monitoring", false)

	if zombie_data != null:
		GameState.add_coins(zombie_data.coin_reward)
		GameState.add_xp(zombie_data.xp_reward)
	GameState.add_ultimate_charge(15.0)

	died.emit(self)

	if visual_sprite != null:
		visual_sprite.modulate = FROST_TINT if _last_hit_frost else Color(3.2, 3.2, 3.2, 1.0)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(visual_sprite, "scale", Vector2(1.3, 1.3), 0.14)
		tw.tween_property(visual_sprite, "modulate:a", 0.0, 0.14)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()


func _apply_zombie_data(bonus_hp: int = 0) -> void:
	if zombie_data == null:
		return
	current_hp = maxi(1, zombie_data.max_hp + bonus_hp)
	if visual_sprite != null and zombie_data.texture != null:
		visual_sprite.texture = zombie_data.texture


func _choose_direction(cell: Vector2i, force_turn: bool) -> Vector2i:
	if _arena == null:
		return CARDINAL_DIRS[_rng.randi_range(0, CARDINAL_DIRS.size() - 1)]

	if zombie_data != null and zombie_data.chases_player:
		var los_dir: Vector2i = _get_clear_los_to_player(cell)
		if los_dir != Vector2i.ZERO and _is_cell_open(cell + los_dir):
			return los_dir

	var open_dirs: Array[Vector2i] = []
	for d in CARDINAL_DIRS:
		if _is_cell_open(cell + d):
			open_dirs.append(d)

	if open_dirs.is_empty():
		return Vector2i.ZERO

	if not force_turn and _move_dir in open_dirs:
		if open_dirs.size() <= 2 or _rng.randf() > 0.35:
			return _move_dir

	var non_reverse: Array[Vector2i] = []
	for d in open_dirs:
		if d != -_move_dir:
			non_reverse.append(d)

	var candidates: Array[Vector2i] = non_reverse if not non_reverse.is_empty() else open_dirs

	if zombie_data != null and zombie_data.chases_player and _player_target != null and is_instance_valid(_player_target):
		if _rng.randf() < 0.7:
			var best_dir: Vector2i = candidates[0]
			var best_dist: float = INF
			for d in candidates:
				var next_world: Vector2 = _arena.grid_to_world(cell + d)
				var dist: float = next_world.distance_squared_to(_player_target.global_position)
				if dist < best_dist:
					best_dist = dist
					best_dir = d
			return best_dir

	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func _get_clear_los_to_player(from_cell: Vector2i) -> Vector2i:
	if _arena == null or _player_target == null or not is_instance_valid(_player_target):
		return Vector2i.ZERO

	var player_cell: Vector2i = _arena.world_to_grid(_player_target.global_position)
	if player_cell == from_cell:
		return Vector2i.ZERO

	if player_cell.x != from_cell.x and player_cell.y != from_cell.y:
		return Vector2i.ZERO

	var step_dir := Vector2i(
		signi(player_cell.x - from_cell.x),
		signi(player_cell.y - from_cell.y)
	)
	var probe: Vector2i = from_cell + step_dir
	while probe != player_cell:
		if not _is_cell_open(probe):
			return Vector2i.ZERO
		probe += step_dir

	return step_dir if _is_cell_open(from_cell + step_dir) else Vector2i.ZERO


func _is_cell_open(cell: Vector2i) -> bool:
	if _arena == null or not _arena.is_cell_in_bounds(cell):
		return false
	if _arena.is_cell_solid(cell):
		return false
	if _planted_bombs.has(cell):
		return false
	return true


func _check_player_contact() -> void:
	if _freeze_timer > 0.0 or contact_hitbox == null:
		return
	for body in contact_hitbox.get_overlapping_bodies():
		_damage_player_body(body)


func _on_contact_body_entered(body: Node2D) -> void:
	if not _is_dying and _freeze_timer <= 0.0:
		_damage_player_body(body)


func _damage_player_body(body: Node2D) -> void:
	if body != null and body.is_in_group("player") and body.has_method("take_damage"):
		body.call("take_damage", 1)
