class_name Boss
extends CharacterBody2D

enum BossKind {
	JUGGERNAUT = 0,
	ABOMINATION_KING = 1,
}

enum JuggernautState {
	PATROL = 0,
	TELEGRAPH = 1,
	CHARGE = 2,
	STUNNED = 3,
}

signal hp_updated(boss_title: String, current_hp: int, max_hp: int)
signal died(boss: Boss)
## Health was lost but the boss lives. health_ratio is what is left, 0 to 1.
signal wounded(boss: Boss, damage: int, health_ratio: float)
## The death flash is over: main.gd leaves a corpse here, then this node frees.
signal body_dropped(sprite: AnimatedSprite2D)
signal summon_minions_requested(use_sprinter: bool, count: int)
signal shockwave_requested(center_cell: Vector2i, blast_range: int)

const BODY_RADIUS: float = 17.0
const HIT_INVULN_DURATION: float = 0.4
const BOSS_FREEZE_MAX: float = 1.5
const CHARGE_SPEED: float = 255.0
const CHARGE_ALIGN_SPEED: float = 260.0
const STUCK_CHECK_INTERVAL: float = 0.45
const STUCK_MIN_DISPLACEMENT: float = 2.0
const FROST_TINT := Color(0.45, 0.96, 1.45, 1.0)
const ENRAGED_TINT := Color(1.38, 0.52, 0.76, 1.0)

const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.RIGHT,
]

const JUGGERNAUT_FRAMES: SpriteFrames = preload("res://resources/bosses/juggernaut_frames.tres")
const KING_FRAMES: SpriteFrames = preload("res://resources/bosses/abomination_king_frames.tres")
## The Juggernaut's charge is ~3.7x its patrol speed; legs pump faster to match.
const CHARGE_ANIM_SPEED_SCALE: float = 1.8

@export var boss_kind: BossKind = BossKind.JUGGERNAUT

var max_hp: int = 8
var current_hp: int = 8
var _bonus_hp: int = 0
var xp_reward: int = 150
var coin_reward: int = 150

var _move_dir: Vector2i = Vector2i.LEFT
var _last_decision_cell := Vector2i(-999, -999)
var _damage_cooldown: float = 0.0
var _flash_timer: float = 0.0
var _freeze_timer: float = 0.0
var _is_dying: bool = false

var _stuck_timer: float = 0.0
var _stuck_anchor_pos: Vector2 = Vector2.ZERO

# Juggernaut state
var _jug_state: JuggernautState = JuggernautState.PATROL
var _jug_timer: float = 0.0
var _charge_cooldown: float = 2.2
var _charge_dir: Vector2i = Vector2i.RIGHT

# Abomination King state
var _is_enraged: bool = false
var _summon_timer: float = 4.5
var _shockwave_cooldown: float = 3.5
var _king_telegraph_timer: float = 0.0

var _arena: Arena = null
var _player_target: Node2D = null
var _planted_bombs: Dictionary = {}
var _rng := RandomNumberGenerator.new()

@onready var visual_sprite: AnimatedSprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var contact_hitbox: Area2D = $ContactHitbox


func setup(kind: BossKind, world_pos: Vector2, arena_ref: Arena, player_ref: Node2D, bombs_dict: Dictionary, bonus_hp: int = 0) -> void:
	boss_kind = kind
	_bonus_hp = maxi(0, bonus_hp)
	global_position = world_pos
	_stuck_anchor_pos = world_pos
	_stuck_timer = 0.0
	_arena = arena_ref
	_player_target = player_ref
	_planted_bombs = bombs_dict
	_configure_boss_stats()
	if _arena != null:
		var start_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		_move_dir = _choose_patrol_direction(start_cell, true)
		_last_decision_cell = start_cell
	hp_updated.emit(get_boss_display_name(), current_hp, max_hp)


func _ready() -> void:
	_rng.randomize()
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	_stuck_anchor_pos = global_position
	_configure_boss_stats()
	if contact_hitbox != null:
		contact_hitbox.body_entered.connect(_on_contact_body_entered)
	if _arena != null:
		var start_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		_move_dir = _choose_patrol_direction(start_cell, true)
		_last_decision_cell = start_cell
	hp_updated.emit(get_boss_display_name(), current_hp, max_hp)


func get_boss_display_name() -> String:
	if boss_kind == BossKind.ABOMINATION_KING:
		return "ABOMINATION KING — ENRAGED" if _is_enraged else "ABOMINATION KING"
	return "THE JUGGERNAUT"


func is_enraged() -> bool:
	return _is_enraged


func is_frozen() -> bool:
	return _freeze_timer > 0.0


func is_stunned() -> bool:
	return boss_kind == BossKind.JUGGERNAUT and _jug_state == JuggernautState.STUNNED


func apply_freeze(duration_sec: float = 3.0) -> void:
	if _is_dying:
		return
	var resisted: float = minf(duration_sec, BOSS_FREEZE_MAX)
	_freeze_timer = maxf(_freeze_timer, resisted)
	velocity = Vector2.ZERO
	_stuck_timer = 0.0


func take_damage(amount: int = 1, is_frost: bool = false) -> void:
	if _is_dying or _damage_cooldown > 0.0:
		return
	_damage_cooldown = HIT_INVULN_DURATION
	var hp_before: int = current_hp
	current_hp = maxi(0, current_hp - maxi(1, amount))
	_flash_timer = 0.14
	SfxManager.play("zombie_hit", 0.5, 0.85)

	if boss_kind == BossKind.ABOMINATION_KING and not _is_enraged and current_hp > 0 and current_hp <= maxi(1, floori(float(max_hp) * 0.5)):
		_enter_enraged_phase()

	hp_updated.emit(get_boss_display_name(), current_hp, max_hp)

	if current_hp <= 0:
		_die()
		return
	wounded.emit(self, hp_before - current_hp, float(current_hp) / float(max_hp))
	if is_frost:
		apply_freeze(BOSS_FREEZE_MAX)


func _process(delta: float) -> void:
	if _damage_cooldown > 0.0:
		_damage_cooldown = maxf(0.0, _damage_cooldown - delta)

	if _is_dying:
		return

	if _freeze_timer > 0.0:
		_freeze_timer = maxf(0.0, _freeze_timer - delta)

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)

	_update_visual_feedback()
	_update_boss_animation()


func _physics_process(delta: float) -> void:
	# Pause stuck timer during dying or freeze stationary states
	if _is_dying or _freeze_timer > 0.0:
		velocity = Vector2.ZERO
		_reset_stuck_watchdog()
		return

	_check_player_contact()

	if boss_kind == BossKind.JUGGERNAUT:
		_tick_juggernaut(delta)
	else:
		_tick_abomination_king(delta)


func _tick_juggernaut(delta: float) -> void:
	if _arena == null:
		return

	match _jug_state:
		JuggernautState.PATROL:
			_charge_cooldown = maxf(0.0, _charge_cooldown - delta)
			if _charge_cooldown <= 0.0:
				var charge_candidate: Vector2i = _find_juggernaut_charge_dir()
				if charge_candidate != Vector2i.ZERO:
					_charge_dir = charge_candidate
					_jug_state = JuggernautState.TELEGRAPH
					_jug_timer = 0.6
					velocity = Vector2.ZERO
					_reset_stuck_watchdog()
					SfxManager.play("boss_telegraph")
					return
				_charge_cooldown = 1.0
			_move_along_corridors(68.0, delta)

		JuggernautState.TELEGRAPH:
			# Intentional stationary state — keep stuck timer paused
			velocity = Vector2.ZERO
			_reset_stuck_watchdog()
			_jug_timer -= delta
			if _jug_timer <= 0.0:
				_jug_state = JuggernautState.CHARGE

		JuggernautState.CHARGE:
			_rescue_if_embedded_in_solid()
			var current_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
			var cell_center: Vector2 = _arena.grid_to_world(current_cell)

			# Pre-slide soft brick smash with frame-spike step buffer
			var ahead_cell: Vector2i = current_cell + _charge_dir
			var smash_reach: float = float(Arena.TILE_SIZE) + CHARGE_SPEED * delta + 4.0
			if _arena.is_cell_destructible(ahead_cell) and global_position.distance_to(_arena.grid_to_world(ahead_cell)) <= smash_reach:
				_arena.destroy_brick_at(ahead_cell)

			# FPS-safe velocity-based lane alignment (no direct global_position mutation)
			var safe_delta: float = maxf(delta, 0.0001)
			if _charge_dir.x != 0:
				var perp_vy: float = clampf((cell_center.y - global_position.y) / safe_delta, -CHARGE_ALIGN_SPEED, CHARGE_ALIGN_SPEED)
				velocity = Vector2(float(_charge_dir.x) * CHARGE_SPEED, perp_vy)
			elif _charge_dir.y != 0:
				var perp_vx: float = clampf((cell_center.x - global_position.x) / safe_delta, -CHARGE_ALIGN_SPEED, CHARGE_ALIGN_SPEED)
				velocity = Vector2(perp_vx, float(_charge_dir.y) * CHARGE_SPEED)

			move_and_slide()

			if _arena.is_world_outside_interior_bounds(global_position, BODY_RADIUS):
				global_position = _arena.clamp_world_to_interior_bounds(global_position, BODY_RADIUS)

			# If a frame spike grazed a soft brick, smash it rather than falsely stunning
			var post_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
			var post_ahead: Vector2i = post_cell + _charge_dir
			if _arena.is_cell_destructible(post_ahead) and global_position.distance_to(_arena.grid_to_world(post_ahead)) <= smash_reach:
				_arena.destroy_brick_at(post_ahead)
			elif _has_blocking_slide_collision(_charge_dir) or test_move(global_transform, Vector2(_charge_dir) * 4.0, null, 0.08, true):
				_jug_state = JuggernautState.STUNNED
				_jug_timer = 1.5
				velocity = Vector2.ZERO
				_reset_stuck_watchdog()
			else:
				_tick_stuck_watchdog(delta, _charge_dir)

		JuggernautState.STUNNED:
			# Intentional stationary state — keep stuck timer paused
			velocity = Vector2.ZERO
			_reset_stuck_watchdog()
			_jug_timer -= delta
			if _jug_timer <= 0.0:
				_jug_state = JuggernautState.PATROL
				_charge_cooldown = 2.6
				var cell_after: Vector2i = _arena.get_nearest_walkable_cell(global_position)
				_move_dir = _choose_patrol_direction(cell_after, true)
				_last_decision_cell = cell_after


func _tick_abomination_king(delta: float) -> void:
	if _arena == null:
		return

	# Periodic minion summoning (Phase 1: 2 Shamblers / 10s; Phase 2: 1 Sprinter / 8s)
	_summon_timer -= delta
	if _summon_timer <= 0.0:
		if _is_enraged:
			_summon_timer = 8.0
			summon_minions_requested.emit(true, 1)
		else:
			_summon_timer = 10.0
			summon_minions_requested.emit(false, 2)

	# Phase 2 Shockwave telegraph & 3-tile cross hazard every 6 seconds
	if _is_enraged:
		if _king_telegraph_timer > 0.0:
			# Intentional stationary cast pause — keep stuck timer paused
			velocity = Vector2.ZERO
			_reset_stuck_watchdog()
			_king_telegraph_timer -= delta
			if _king_telegraph_timer <= 0.0:
				var boss_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
				shockwave_requested.emit(boss_cell, 3)
			return

		_shockwave_cooldown -= delta
		if _shockwave_cooldown <= 0.0:
			_shockwave_cooldown = 6.0
			_king_telegraph_timer = 0.65
			velocity = Vector2.ZERO
			_reset_stuck_watchdog()
			SfxManager.play("boss_telegraph")
			return

	var move_spd: float = 116.0 if _is_enraged else 82.0
	_move_along_corridors(move_spd, delta)


func _move_along_corridors(active_speed: float, delta: float) -> void:
	if _arena == null:
		return

	_rescue_if_embedded_in_solid()

	var current_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
	var cell_center: Vector2 = _arena.grid_to_world(current_cell)
	var dist_to_center: float = global_position.distance_to(cell_center)

	if dist_to_center <= 5.0 and current_cell != _last_decision_cell:
		_last_decision_cell = current_cell
		_move_dir = _choose_patrol_direction(current_cell, false)

	var probe_vec: Vector2 = Vector2(_move_dir) * maxf(active_speed * delta + 2.0, 4.0)
	if _move_dir == Vector2i.ZERO or test_move(global_transform, probe_vec, null, 0.08, true):
		_move_dir = _choose_patrol_direction(current_cell, true)
		_last_decision_cell = current_cell

	# FPS-safe velocity-based perpendicular lane alignment (no direct global_position mutation)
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

	move_and_slide()

	if _arena.is_world_outside_interior_bounds(global_position, BODY_RADIUS):
		global_position = _arena.clamp_world_to_interior_bounds(global_position, BODY_RADIUS)

	if _move_dir != Vector2i.ZERO and _has_blocking_slide_collision(_move_dir):
		var cell_now: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		_move_dir = _choose_patrol_direction(cell_now, true)
		_last_decision_cell = cell_now

	_tick_stuck_watchdog(delta, _move_dir)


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


func _reset_stuck_watchdog() -> void:
	_stuck_timer = 0.0
	_stuck_anchor_pos = global_position


func _tick_stuck_watchdog(delta: float, intended_dir: Vector2i) -> void:
	# Pause stuck timer if legitimately boxed in on all 4 sides
	if intended_dir == Vector2i.ZERO:
		_reset_stuck_watchdog()
		return

	if global_position.distance_to(_stuck_anchor_pos) >= STUCK_MIN_DISPLACEMENT:
		_reset_stuck_watchdog()
		return

	_stuck_timer += delta
	if _stuck_timer >= STUCK_CHECK_INTERVAL:
		_reset_stuck_watchdog()
		# Only nudge position if actually inside a solid tile or out of interior bounds;
		# never teleport past bombs/walls when standing on a walkable floor tile.
		_rescue_if_embedded_in_solid()
		var walkable_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)
		_last_decision_cell = Vector2i(-999, -999)
		if boss_kind == BossKind.JUGGERNAUT and _jug_state == JuggernautState.CHARGE:
			_jug_state = JuggernautState.STUNNED
			_jug_timer = 1.5
			velocity = Vector2.ZERO
		else:
			_move_dir = _choose_patrol_direction(walkable_cell, true)


func _has_blocking_slide_collision(dir: Vector2i) -> bool:
	var dir_vec := Vector2(dir)
	for i in range(get_slide_collision_count()):
		var col: KinematicCollision2D = get_slide_collision(i)
		if col != null and col.get_normal().dot(dir_vec) < -0.35:
			return true
	return false


func _find_juggernaut_charge_dir() -> Vector2i:
	if _arena == null:
		return Vector2i.ZERO

	var current_cell: Vector2i = _arena.get_nearest_walkable_cell(global_position)

	# Prefer charging toward player if aligned on an open row/column
	if _player_target != null and is_instance_valid(_player_target):
		var p_cell: Vector2i = _arena.get_nearest_walkable_cell(_player_target.global_position)
		if p_cell.x == current_cell.x and p_cell.y != current_cell.y:
			var dir_y := Vector2i(0, signi(p_cell.y - current_cell.y))
			if _lane_run_length(current_cell, dir_y) >= 2:
				return dir_y
		elif p_cell.y == current_cell.y and p_cell.x != current_cell.x:
			var dir_x := Vector2i(signi(p_cell.x - current_cell.x), 0)
			if _lane_run_length(current_cell, dir_x) >= 2:
				return dir_x

	# Otherwise pick any cardinal lane with >= 2 open/brick cells before hitting stone
	var valid_dirs: Array[Vector2i] = []
	for d in CARDINAL_DIRS:
		if _lane_run_length(current_cell, d) >= 2:
			valid_dirs.append(d)
	if valid_dirs.is_empty():
		return Vector2i.ZERO
	return valid_dirs[_rng.randi_range(0, valid_dirs.size() - 1)]


func _lane_run_length(origin: Vector2i, dir: Vector2i) -> int:
	var length: int = 0
	for step in range(1, 10):
		var c: Vector2i = origin + dir * step
		if not _arena.is_cell_in_bounds(c) or _arena.is_cell_indestructible(c) or _planted_bombs.has(c):
			break
		length += 1
	return length


func _choose_patrol_direction(cell: Vector2i, force_turn: bool) -> Vector2i:
	if _arena == null:
		return Vector2i.LEFT

	var open_dirs: Array[Vector2i] = []
	for d in CARDINAL_DIRS:
		var next_c: Vector2i = cell + d
		if _arena.is_cell_in_bounds(next_c) and not _arena.is_cell_solid(next_c) and not _planted_bombs.has(next_c):
			open_dirs.append(d)

	if open_dirs.is_empty():
		return Vector2i.ZERO

	if not force_turn and _move_dir in open_dirs and open_dirs.size() <= 2:
		return _move_dir

	var non_reverse: Array[Vector2i] = []
	for d in open_dirs:
		if d != -_move_dir:
			non_reverse.append(d)
	var candidates: Array[Vector2i] = non_reverse if not non_reverse.is_empty() else open_dirs

	if _player_target != null and is_instance_valid(_player_target) and _rng.randf() < 0.72:
		var best_dir: Vector2i = candidates[0]
		var best_dist: float = INF
		for d in candidates:
			var w: Vector2 = _arena.grid_to_world(cell + d)
			var dist: float = w.distance_squared_to(_player_target.global_position)
		# Find closest candidate to player
			if dist < best_dist:
				best_dist = dist
				best_dir = d
		return best_dir

	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func _enter_enraged_phase() -> void:
	_is_enraged = true
	_shockwave_cooldown = 2.0
	_summon_timer = minf(_summon_timer, 3.5)
	SfxManager.play("boss_telegraph", 1.0, 0.85)


func _configure_boss_stats() -> void:
	if boss_kind == BossKind.ABOMINATION_KING:
		max_hp = 14 + _bonus_hp
		current_hp = max_hp
		xp_reward = 300
		coin_reward = 250
		_is_enraged = false
		_summon_timer = 4.5
		_shockwave_cooldown = 3.5
	else:
		max_hp = 8 + _bonus_hp
		current_hp = max_hp
		xp_reward = 150
		coin_reward = 150
		_jug_state = JuggernautState.PATROL
		_charge_cooldown = 2.2

	if visual_sprite != null:
		visual_sprite.sprite_frames = KING_FRAMES if boss_kind == BossKind.ABOMINATION_KING else JUGGERNAUT_FRAMES
		# Bosses use different frame sizes (King > Juggernaut); lift each so
		# its feet sit on the bottom of the collision circle.
		var frame_tex: Texture2D = visual_sprite.sprite_frames.get_frame_texture(&"idle", 0)
		var frame_h: float = float(frame_tex.get_height()) if frame_tex != null else 0.0
		visual_sprite.offset = Vector2(0.0, minf(0.0, BODY_RADIUS - frame_h * 0.5))
		visual_sprite.flip_h = false
		visual_sprite.play(&"idle")


## Idle when standing still (casting, telegraphing, stunned, boxed in),
## otherwise the run animation for the direction the boss is travelling.
func _update_boss_animation() -> void:
	if visual_sprite == null or visual_sprite.sprite_frames == null:
		return
	var is_charging: bool = boss_kind == BossKind.JUGGERNAUT and _jug_state == JuggernautState.CHARGE
	var dir: Vector2i = _charge_dir if is_charging else _move_dir
	var anim_name: StringName = &"idle"
	if velocity.length_squared() > 1.0 and dir != Vector2i.ZERO:
		if dir.x > 0:
			anim_name = &"run_right"
		elif dir.x < 0:
			anim_name = &"run_left"
		elif dir.y > 0:
			anim_name = &"run_down"
		else:
			anim_name = &"run_up"
	if visual_sprite.animation != anim_name or not visual_sprite.is_playing():
		visual_sprite.play(anim_name)
	# Frost holds the current pose instead of idling in place.
	if _freeze_timer > 0.0:
		visual_sprite.speed_scale = 0.0
	elif is_charging:
		visual_sprite.speed_scale = CHARGE_ANIM_SPEED_SCALE
	else:
		visual_sprite.speed_scale = 1.0


func _update_visual_feedback() -> void:
	if visual_sprite == null:
		return

	visual_sprite.position = Vector2.ZERO
	if _flash_timer > 0.0:
		visual_sprite.modulate = Color(2.8, 2.8, 2.8, 1.0)
		return

	if _freeze_timer > 0.0:
		visual_sprite.modulate = FROST_TINT
		return

	if boss_kind == BossKind.JUGGERNAUT:
		if _jug_state == JuggernautState.TELEGRAPH:
			var flash: float = 0.5 + 0.5 * sin(_jug_timer * 38.0)
			visual_sprite.modulate = Color(lerpf(1.3, 2.3, flash), 0.38, 0.38, 1.0)
			visual_sprite.position.x = sin(_jug_timer * 60.0) * 2.5
		elif _jug_state == JuggernautState.STUNNED:
			var dizzy: float = 0.5 + 0.5 * sin(_jug_timer * 14.0)
			visual_sprite.modulate = Color(lerpf(0.62, 0.9, dizzy), lerpf(0.65, 0.9, dizzy), 1.05, 1.0)
		else:
			visual_sprite.modulate = Color.WHITE
	else:
		if _king_telegraph_timer > 0.0:
			var k_flash: float = 0.5 + 0.5 * sin(_king_telegraph_timer * 42.0)
			visual_sprite.modulate = Color(lerpf(1.4, 2.4, k_flash), lerpf(0.55, 1.1, k_flash), 1.35, 1.0)
			visual_sprite.position.x = sin(_king_telegraph_timer * 60.0) * 2.5
		elif _is_enraged:
			visual_sprite.modulate = ENRAGED_TINT
		else:
			visual_sprite.modulate = Color.WHITE


func _die() -> void:
	if _is_dying:
		return
	_is_dying = true
	velocity = Vector2.ZERO
	if collision_shape != null:
		collision_shape.set_deferred("disabled", true)
	if contact_hitbox != null:
		contact_hitbox.set_deferred("monitoring", false)
		for shape in contact_hitbox.get_children():
			shape.set_deferred("disabled", true)
	remove_from_group("bosses")

	GameState.add_coins(coin_reward)
	GameState.add_xp(xp_reward)
	GameState.add_ultimate_charge(30.0)

	died.emit(self)

	if visual_sprite != null:
		visual_sprite.position = Vector2.ZERO
		visual_sprite.pause()
		GoreLayer.flash_dead(visual_sprite, _drop_body)
	else:
		queue_free()


func _drop_body() -> void:
	body_dropped.emit(visual_sprite)
	queue_free()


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
