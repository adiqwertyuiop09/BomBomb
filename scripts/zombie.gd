class_name Zombie
extends CharacterBody2D

signal died(zombie: Zombie)
signal volatile_detonated(grid_cell: Vector2i)
## The death flash is over: main.gd leaves a corpse here, then this node frees.
signal body_dropped(sprite: AnimatedSprite2D)

const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.RIGHT,
]
const BODY_RADIUS: float = 16.0
const CHASE_SPEED_MULTIPLIER: float = 1.2
const LOS_TURN_SNAP_DIST: float = 5.0
const STUCK_CHECK_INTERVAL: float = 0.45
const STUCK_MIN_DISPLACEMENT: float = 2.0
const FROST_TINT := Color(0.42, 0.96, 1.45, 1.0)
const VOLATILE_WARNING_DURATION: float = 0.35

@export var zombie_data: ZombieData

var current_hp: int = 1
var _max_hp: int = 1
var _speed_multiplier: float = 1.0
var _move_dir: Vector2i = Vector2i.LEFT
var _last_decision_cell := Vector2i(-999, -999)
var _damage_cooldown: float = 0.0
var _flash_timer: float = 0.0
var _freeze_timer: float = 0.0
var _volatile_warning_timer: float = -1.0
var _is_dying: bool = false
var _is_chasing_los: bool = false

var _stuck_timer: float = 0.0
var _stuck_anchor_pos: Vector2 = Vector2.ZERO

var _hp_bar_bg: ColorRect = null
var _hp_bar_fill: ColorRect = null

var _arena: Arena = null
var _player_target: Node2D = null
var _planted_bombs: Dictionary = {}
var _rng := RandomNumberGenerator.new()

@onready var visual_sprite: AnimatedSprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var contact_hitbox: Area2D = $ContactHitbox


func setup(data: ZombieData, world_pos: Vector2, arena_ref: Arena, player_ref: Node2D, bombs_dict: Dictionary, bonus_hp: int = 0, speed_mult: float = 1.0) -> void:
	zombie_data = data
	global_position = world_pos
	_stuck_anchor_pos = world_pos
	_stuck_timer = 0.0
	_arena = arena_ref
	_player_target = player_ref
	_planted_bombs = bombs_dict
	_speed_multiplier = maxf(0.1, speed_mult)
	_apply_zombie_data(bonus_hp)
	if _arena != null:
		var start_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		_move_dir = _choose_direction(start_cell, true)
		_last_decision_cell = start_cell


func _ready() -> void:
	_rng.randomize()
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	_stuck_anchor_pos = global_position
	if _max_hp <= 1 and zombie_data != null and zombie_data.max_hp > 1:
		_apply_zombie_data(0)
	else:
		_apply_visuals()
	_ensure_mini_hp_bar()
	if contact_hitbox != null:
		contact_hitbox.body_entered.connect(_on_contact_body_entered)
	if _arena != null:
		var start_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		_move_dir = _choose_direction(start_cell, true)
		_last_decision_cell = start_cell


func _process(delta: float) -> void:
	if _damage_cooldown > 0.0:
		_damage_cooldown = maxf(0.0, _damage_cooldown - delta)

	if _is_dying:
		if _volatile_warning_timer >= 0.0:
			_volatile_warning_timer -= delta
			if visual_sprite != null:
				var pulse: float = 0.5 + 0.5 * sin(_volatile_warning_timer * 58.0)
				var s: float = lerpf(1.02, 1.32, pulse)
				visual_sprite.scale = Vector2(s, s)
				visual_sprite.modulate = Color(3.0, 2.3, 0.7, 1.0) if pulse >= 0.5 else Color(2.6, 0.45, 0.3, 1.0)
			if _volatile_warning_timer <= 0.0:
				_volatile_warning_timer = -1.0
				if _arena != null:
					volatile_detonated.emit(_arena.get_nearest_walkable_cell(global_position))
				_drop_body()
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

	_update_animation()


func _physics_process(delta: float) -> void:
	# Pause stuck timer during intentional stationary states (dying / volatile warning / frozen)
	if _is_dying or _freeze_timer > 0.0:
		velocity = Vector2.ZERO
		_stuck_timer = 0.0
		_stuck_anchor_pos = global_position
		return

	_check_player_contact()

	var base_speed: float = (zombie_data.move_speed if zombie_data != null else 75.0) * _speed_multiplier
	var active_speed: float = base_speed

	if _arena != null:
		_rescue_if_embedded_in_solid()

		var current_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		var cell_center: Vector2 = _arena.grid_to_world(current_cell)
		var dist_to_center: float = global_position.distance_to(cell_center)

		if dist_to_center <= 4.5 and current_cell != _last_decision_cell:
			_last_decision_cell = current_cell
			_move_dir = _choose_direction(current_cell, false)

		if zombie_data != null and zombie_data.chases_player:
			var los_dir: Vector2i = _get_clear_los_to_player(current_cell)
			if los_dir != Vector2i.ZERO:
				_is_chasing_los = true
				if los_dir == _move_dir or dist_to_center <= LOS_TURN_SNAP_DIST:
					_move_dir = los_dir
			else:
				_is_chasing_los = false
		else:
			_is_chasing_los = false

		if _is_chasing_los:
			active_speed *= CHASE_SPEED_MULTIPLIER

		var probe_vec: Vector2 = Vector2(_move_dir) * maxf(active_speed * delta + 2.0, 4.0)
		if _move_dir == Vector2i.ZERO or test_move(global_transform, probe_vec, null, 0.08, true):
			_move_dir = _choose_direction(current_cell, true)
			_last_decision_cell = current_cell

		# FPS-safe velocity-based perpendicular lane alignment (never mutates global_position)
		var safe_delta: float = maxf(delta, 0.0001)
		var align_speed: float = active_speed * 1.6
		if _move_dir.x != 0:
			var perp_vy: float = clampf((cell_center.y - global_position.y) / safe_delta, -align_speed, align_speed)
			velocity = Vector2(float(_move_dir.x) * active_speed, perp_vy)
		elif _move_dir.y != 0:
			var perp_vx: float = clampf((cell_center.x - global_position.x) / safe_delta, -align_speed, align_speed)
			velocity = Vector2(perp_vx, float(_move_dir.y) * active_speed)
		else:
			velocity = Vector2.ZERO
	else:
		velocity = Vector2(_move_dir) * active_speed

	# Static-sprite zombies mirror for left; animated ones have their own left art.
	if visual_sprite != null and not _has_directional_anims() and _move_dir.x != 0:
		visual_sprite.flip_h = _move_dir.x < 0

	move_and_slide()

	if _arena != null:
		if _arena.is_world_outside_interior_bounds(global_position, BODY_RADIUS):
			global_position = _arena.clamp_world_to_interior_bounds(global_position, BODY_RADIUS)

		if _move_dir != Vector2i.ZERO and _has_blocking_slide_collision(_move_dir):
			var cell_now: Vector2i = _arena.get_nearest_walkable_cell(global_position)
			_move_dir = _choose_direction(cell_now, true)
			_last_decision_cell = cell_now

		_tick_stuck_watchdog(delta)


func _rescue_if_embedded_in_solid() -> void:
	if _arena == null:
		return
	var raw_cell: Vector2i = _arena.world_to_grid(global_position)
	if not _arena.is_interior_cell(raw_cell) or _arena.is_cell_solid(raw_cell):
		var safe_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		global_position = _arena.grid_to_world(safe_cell)
		_last_decision_cell = Vector2i(-999, -999)
	elif _arena.is_world_outside_interior_bounds(global_position, BODY_RADIUS):
		global_position = _arena.clamp_world_to_interior_bounds(global_position, BODY_RADIUS)


func _tick_stuck_watchdog(delta: float) -> void:
	# Pause watchdog if legitimately boxed in on all 4 sides (_move_dir == ZERO)
	if _move_dir == Vector2i.ZERO:
		_stuck_timer = 0.0
		_stuck_anchor_pos = global_position
		return

	if global_position.distance_to(_stuck_anchor_pos) >= STUCK_MIN_DISPLACEMENT:
		_stuck_anchor_pos = global_position
		_stuck_timer = 0.0
		return

	_stuck_timer += delta
	if _stuck_timer >= STUCK_CHECK_INTERVAL:
		_stuck_timer = 0.0
		_stuck_anchor_pos = global_position
		# Only nudge position if actually inside a solid tile or out of interior bounds;
		# never teleport past bombs/walls when standing on a walkable floor tile.
		_rescue_if_embedded_in_solid()
		var walkable_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		_last_decision_cell = Vector2i(-999, -999)
		_move_dir = _choose_direction(walkable_cell, true)


func _has_blocking_slide_collision(dir: Vector2i) -> bool:
	var dir_vec := Vector2(dir)
	for i in range(get_slide_collision_count()):
		var col: KinematicCollision2D = get_slide_collision(i)
		if col != null and col.get_normal().dot(dir_vec) < -0.35:
			return true
	return false


func apply_freeze(duration_sec: float = 3.0) -> void:
	if _is_dying:
		return
	_freeze_timer = maxf(_freeze_timer, duration_sec)
	velocity = Vector2.ZERO
	_stuck_timer = 0.0
	if visual_sprite != null and _flash_timer <= 0.0:
		visual_sprite.modulate = FROST_TINT


func is_frozen() -> bool:
	return _freeze_timer > 0.0


func has_visible_mini_hp_bar() -> bool:
	return _hp_bar_bg != null and _hp_bar_bg.visible


func take_damage(amount: int = 1, is_frost: bool = false) -> void:
	if _is_dying or _damage_cooldown > 0.0:
		return
	_damage_cooldown = 0.35
	current_hp = maxi(0, current_hp - maxi(1, amount))
	_flash_timer = 0.12
	SfxManager.play("zombie_hit")
	_refresh_mini_hp_bar()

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
	if _hp_bar_bg != null:
		_hp_bar_bg.visible = false
	if collision_shape != null:
		collision_shape.set_deferred("disabled", true)
	if contact_hitbox != null:
		contact_hitbox.set_deferred("monitoring", false)
		for shape in contact_hitbox.get_children():
			shape.set_deferred("disabled", true)
	remove_from_group("zombies")

	if zombie_data != null:
		GameState.add_coins(zombie_data.coin_reward)
		GameState.add_xp(zombie_data.xp_reward)
	GameState.add_ultimate_charge(15.0)

	died.emit(self)

	if zombie_data != null and zombie_data.explodes_on_death:
		_volatile_warning_timer = VOLATILE_WARNING_DURATION
		return

	if visual_sprite != null:
		visual_sprite.pause()
		GoreLayer.flash_dead(visual_sprite, _drop_body)
	else:
		queue_free()


func _drop_body() -> void:
	body_dropped.emit(visual_sprite)
	queue_free()


func _ensure_mini_hp_bar() -> void:
	if _max_hp <= 1 or _hp_bar_bg != null:
		return

	_hp_bar_bg = ColorRect.new()
	_hp_bar_bg.color = Color("#0b0f17")
	_hp_bar_bg.position = Vector2(-14.0, -22.0)
	_hp_bar_bg.size = Vector2(28.0, 5.0)
	_hp_bar_bg.visible = false
	_hp_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hp_bar_bg)

	_hp_bar_fill = ColorRect.new()
	_hp_bar_fill.color = Color("#ff4757")
	_hp_bar_fill.position = Vector2(1.0, 1.0)
	_hp_bar_fill.size = Vector2(26.0, 3.0)
	_hp_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar_bg.add_child(_hp_bar_fill)


func _refresh_mini_hp_bar() -> void:
	if _max_hp <= 1:
		return
	_ensure_mini_hp_bar()
	if _hp_bar_bg == null or _hp_bar_fill == null:
		return
	_hp_bar_bg.position.y = _get_hp_bar_y()

	if current_hp > 0 and current_hp < _max_hp:
		_hp_bar_bg.visible = true
		var ratio: float = clampf(float(current_hp) / float(_max_hp), 0.0, 1.0)
		_hp_bar_fill.size.x = 26.0 * ratio
		_hp_bar_fill.color = Color("#ffa502") if ratio > 0.4 else Color("#ff4757")
	else:
		_hp_bar_bg.visible = false


func _apply_zombie_data(bonus_hp: int = 0) -> void:
	if zombie_data == null:
		return
	_max_hp = maxi(1, zombie_data.max_hp + bonus_hp)
	current_hp = _max_hp
	_apply_visuals()
	_refresh_mini_hp_bar()


## Safe to call before or after _ready; _ready calls it again once
## visual_sprite exists so setup() order never matters.
func _apply_visuals() -> void:
	if zombie_data == null:
		return
	if visual_sprite != null:
		if zombie_data.sprite_frames != null:
			visual_sprite.sprite_frames = zombie_data.sprite_frames
			# Taller-than-tile art: stand the feet on the bottom of the collision circle.
			var frame_tex: Texture2D = zombie_data.sprite_frames.get_frame_texture(&"idle", 0)
			var frame_h: float = float(frame_tex.get_height()) if frame_tex != null else 0.0
			visual_sprite.offset = Vector2(0.0, minf(0.0, BODY_RADIUS - frame_h * 0.5))
			visual_sprite.flip_h = false
		elif zombie_data.texture != null:
			var frames := SpriteFrames.new()
			frames.rename_animation(&"default", &"idle")
			frames.add_frame(&"idle", zombie_data.texture)
			visual_sprite.sprite_frames = frames
			visual_sprite.offset = Vector2.ZERO
		visual_sprite.play(&"idle")


## Keeps the mini HP bar just above the sprite's head, never lower than the
## original -22 used by the small static zombies.
func _get_hp_bar_y() -> float:
	if visual_sprite == null or visual_sprite.sprite_frames == null:
		return -22.0
	var tex: Texture2D = visual_sprite.sprite_frames.get_frame_texture(&"idle", 0)
	if tex == null:
		return -22.0
	var sprite_top: float = visual_sprite.offset.y - float(tex.get_height()) * 0.5
	return minf(-22.0, sprite_top - 2.0)


func _has_directional_anims() -> bool:
	return zombie_data != null and zombie_data.sprite_frames != null


## Idle when standing still (boxed in / frozen), otherwise the run animation
## for the corridor direction. Only for zombies with directional sprite_frames.
func _update_animation() -> void:
	if visual_sprite == null or not _has_directional_anims():
		return
	if visual_sprite.sprite_frames != zombie_data.sprite_frames:
		return
	var anim_name: StringName = &"idle"
	if velocity.length_squared() > 1.0 and _move_dir != Vector2i.ZERO:
		if _move_dir.x > 0:
			anim_name = &"run_right"
		elif _move_dir.x < 0:
			anim_name = &"run_left"
		elif _move_dir.y > 0:
			anim_name = &"run_down"
		else:
			anim_name = &"run_up"
	if visual_sprite.animation != anim_name or not visual_sprite.is_playing():
		visual_sprite.play(anim_name)
	# Frost holds the current pose instead of idling in place.
	visual_sprite.speed_scale = 0.0 if _freeze_timer > 0.0 else 1.0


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

	var player_cell: Vector2i = _arena.get_nearest_walkable_cell(_player_target.global_position)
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
