class_name Player
extends CharacterBody2D

signal bomb_slot_changed(slot_index: int)
signal bomb_place_requested(world_position: Vector2, slot_index: int)
signal remote_trigger_requested
signal hp_changed(new_hp: int)
signal coins_changed(new_coins: int)
signal bomb_stats_changed(max_bombs_count: int, blast_range_tiles: int)
signal player_died

@export var move_speed: float = 200.0
@export var max_bombs: int = 1
@export var blast_range: int = 2
@export var max_hp: int = 3
@export var invulnerability_duration: float = 1.5
@export var corner_slide_threshold: float = 20.0
@export var corner_slide_step: float = 2.0

var current_hp: int = 3
var coins: int = 0
var active_bomb_slot: int = 0
var _invulnerable_timer: float = 0.0

@onready var visual_sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	current_hp = max_hp


func _process(delta: float) -> void:
	if _invulnerable_timer > 0.0:
		_invulnerable_timer = maxf(0.0, _invulnerable_timer - delta)
		if visual_sprite != null:
			if _invulnerable_timer <= 0.0:
				visual_sprite.modulate = Color.WHITE
			else:
				var blink_visible: bool = sin(_invulnerable_timer * TAU * 6.0) >= 0.0
				visual_sprite.modulate = Color.WHITE if blink_visible else Color(1.0, 0.55, 0.55, 0.25)


func _physics_process(delta: float) -> void:
	if current_hp <= 0:
		velocity = Vector2.ZERO
		return

	_poll_action_inputs()

	var raw_input := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)

	if raw_input.length_squared() < 0.001:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	var move_dir: Vector2 = raw_input.normalized()
	if visual_sprite != null and not is_zero_approx(raw_input.x):
		visual_sprite.flip_h = raw_input.x < 0.0

	move_dir = _apply_corner_slide(move_dir, delta)
	velocity = move_dir * move_speed
	move_and_slide()


func take_damage(amount: int = 1) -> void:
	if _invulnerable_timer > 0.0 or current_hp <= 0:
		return
	current_hp = maxi(0, current_hp - maxi(1, amount))
	_invulnerable_timer = invulnerability_duration
	hp_changed.emit(current_hp)
	if current_hp <= 0:
		player_died.emit()


func apply_pickup(pickup_type_int: int) -> void:
	match pickup_type_int as Pickup.Type:
		Pickup.Type.COIN:
			coins += 10
			coins_changed.emit(coins)
		Pickup.Type.BOMB_UP:
			max_bombs += 1
			bomb_stats_changed.emit(max_bombs, blast_range)
		Pickup.Type.FLAME_UP:
			blast_range += 1
			bomb_stats_changed.emit(max_bombs, blast_range)
		Pickup.Type.SPEED_BOOTS:
			move_speed += 25.0


func respawn_at(world_pos: Vector2) -> void:
	global_position = world_pos
	velocity = Vector2.ZERO
	current_hp = max_hp
	_invulnerable_timer = invulnerability_duration
	hp_changed.emit(current_hp)


func _poll_action_inputs() -> void:
	for i in range(5):
		if Input.is_action_just_pressed("bomb_slot_%d" % (i + 1)):
			active_bomb_slot = i
			bomb_slot_changed.emit(active_bomb_slot)
			break

	if Input.is_action_just_pressed("place_bomb"):
		bomb_place_requested.emit(global_position, active_bomb_slot)

	if Input.is_action_just_pressed("trigger_remote"):
		remote_trigger_requested.emit()


func _apply_corner_slide(desired_dir: Vector2, delta: float) -> Vector2:
	var is_horizontal: bool = not is_zero_approx(desired_dir.x) and is_zero_approx(desired_dir.y)
	var is_vertical: bool = not is_zero_approx(desired_dir.y) and is_zero_approx(desired_dir.x)
	if not is_horizontal and not is_vertical:
		return desired_dir

	var cardinal := Vector2(signf(desired_dir.x), signf(desired_dir.y))
	var probe_dist: float = maxf(move_speed * delta, 4.0)
	if not test_move(global_transform, cardinal * probe_dist):
		return cardinal

	var perp_a: Vector2 = Vector2(0.0, -1.0) if is_horizontal else Vector2(-1.0, 0.0)
	var perp_b: Vector2 = -perp_a

	var offset: float = corner_slide_step
	while offset <= corner_slide_threshold:
		var can_nudge_a: bool = (
			not test_move(global_transform, perp_a * corner_slide_step)
			and not test_move(global_transform.translated(perp_a * offset), cardinal * probe_dist)
		)
		var can_nudge_b: bool = (
			not test_move(global_transform, perp_b * corner_slide_step)
			and not test_move(global_transform.translated(perp_b * offset), cardinal * probe_dist)
		)

		if can_nudge_a and not can_nudge_b:
			return (perp_a + cardinal * 0.25).normalized()
		if can_nudge_b and not can_nudge_a:
			return (perp_b + cardinal * 0.25).normalized()
		if can_nudge_a and can_nudge_b:
			return (perp_a + cardinal * 0.25).normalized()

		offset += corner_slide_step

	return cardinal
