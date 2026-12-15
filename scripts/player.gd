class_name Player
extends CharacterBody2D

signal bomb_slot_changed(slot_index: int)
signal bomb_place_requested(world_position: Vector2, slot_index: int)
signal remote_trigger_requested
signal ultimate_requested(world_position: Vector2)
signal hp_changed(new_hp: int)
signal player_died

const SPAWN_GRACE_DURATION: float = 1.0
const UNLOCK_BANNER_BY_LEVEL: Dictionary = {
	2: "LEVEL UP! SPIKE BOMB!",
	3: "LEVEL UP! FROST BOMB!",
	4: "LEVEL UP! NAPALM BOMB!",
	5: "LEVEL UP! REMOTE C4!",
}

@export var move_speed: float = 200.0
@export var invulnerability_duration: float = 1.5
@export var corner_slide_threshold: float = 20.0
@export var corner_slide_step: float = 2.0

var active_bomb_slot: int = 0
var is_input_locked: bool = false
var _invulnerable_timer: float = 0.0
var _spawn_grace_timer: float = 0.0

@onready var visual_sprite: AnimatedSprite2D = $Sprite2D


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	move_speed = GameState.move_speed
	GameState.move_speed_changed.connect(_on_game_state_move_speed_changed)
	GameState.leveled_up.connect(_on_game_state_leveled_up)
	GameState.bomb_slot_depleted.connect(_on_bomb_slot_depleted)
	GameState.run_reset.connect(_on_run_reset)
	GameState.skin_changed.connect(_on_game_state_skin_changed)
	_apply_equipped_skin(GameState.equipped_skin)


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
	if _spawn_grace_timer > 0.0:
		_spawn_grace_timer = maxf(0.0, _spawn_grace_timer - delta)

	if is_input_locked or GameState.hp <= 0:
		velocity = Vector2.ZERO
		_update_animation(Vector2.ZERO)
		return

	_poll_action_inputs()

	var raw_input := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)

	_update_animation(raw_input)

	if raw_input.length_squared() < 0.001:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	var current_speed: float = GameState.move_speed
	move_speed = current_speed

	var move_dir: Vector2 = raw_input.normalized()

	move_dir = _apply_corner_slide(move_dir, current_speed, delta)
	velocity = move_dir * current_speed
	move_and_slide()


## Idle when there is no input; otherwise run toward the dominant input axis
## (horizontal wins ties, so diagonals show the side-run animation).
func _update_animation(input_dir: Vector2) -> void:
	if visual_sprite == null:
		return
	var anim_name: StringName = &"idle"
	if input_dir.length_squared() >= 0.001:
		if absf(input_dir.x) >= absf(input_dir.y):
			anim_name = &"run_right" if input_dir.x > 0.0 else &"run_left"
		else:
			anim_name = &"run_down" if input_dir.y > 0.0 else &"run_up"
	if visual_sprite.animation != anim_name or not visual_sprite.is_playing():
		visual_sprite.play(anim_name)


func prepare_for_stage(world_pos: Vector2) -> void:
	global_position = world_pos
	velocity = Vector2.ZERO
	is_input_locked = false
	_invulnerable_timer = 0.0
	_spawn_grace_timer = SPAWN_GRACE_DURATION
	move_speed = GameState.move_speed
	if not GameState.can_use_bomb_slot(active_bomb_slot + 1):
		active_bomb_slot = 0
		bomb_slot_changed.emit(0)
	if visual_sprite != null:
		visual_sprite.modulate = Color.WHITE
	_apply_equipped_skin(GameState.equipped_skin)


func take_damage(amount: int = 1) -> void:
	if is_input_locked or _invulnerable_timer > 0.0 or _spawn_grace_timer > 0.0 or GameState.hp <= 0:
		return
	GameState.hp = maxi(0, GameState.hp - maxi(1, amount))
	_invulnerable_timer = invulnerability_duration
	SfxManager.play("player_hurt")
	hp_changed.emit(GameState.hp)
	if GameState.hp <= 0:
		velocity = Vector2.ZERO
		if visual_sprite != null:
			visual_sprite.modulate = Color(0.65, 0.35, 0.35, 0.85)
		player_died.emit()


func apply_pickup(pickup_type_int: int) -> bool:
	match pickup_type_int as Pickup.Type:
		Pickup.Type.COIN:
			GameState.add_coins(10)
			return false
		Pickup.Type.BOMB_UP:
			if GameState.grant_bomb_up():
				return true
			_show_floating_popup("+%d COINS" % GameState.OVER_CAP_COIN_BONUS, Color("#ffd15c"))
			return false
		Pickup.Type.FLAME_UP:
			if GameState.grant_flame_up():
				return true
			_show_floating_popup("+%d COINS" % GameState.OVER_CAP_COIN_BONUS, Color("#ffd15c"))
			return false
		Pickup.Type.SPEED_BOOTS:
			if GameState.grant_speed_boots():
				return true
			_show_floating_popup("+%d COINS" % GameState.OVER_CAP_COIN_BONUS, Color("#ffd15c"))
			return false
	return false


func show_level_up_popup(new_level: int = 2) -> void:
	_show_floating_popup(str(UNLOCK_BANNER_BY_LEVEL.get(new_level, "LEVEL UP!")), Color("#ffe45e"))


func _show_floating_popup(text: String, font_color: Color) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var target_parent: Node = host.get_node_or_null("Entities")
	if target_parent == null:
		target_parent = host

	var holder := Node2D.new()
	holder.global_position = global_position + Vector2(0.0, -30.0)
	holder.z_index = 15

	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = Vector2(-110.0, -12.0)
	lbl.custom_minimum_size = Vector2(220.0, 24.0)

	var settings := LabelSettings.new()
	settings.font_size = 15
	settings.font_color = font_color
	settings.outline_size = 3
	settings.outline_color = Color("#090d12")
	lbl.label_settings = settings

	holder.add_child(lbl)
	target_parent.add_child(holder)

	holder.scale = Vector2(0.75, 0.75)
	var tw: Tween = holder.create_tween()
	tw.tween_property(holder, "scale", Vector2(1.15, 1.15), 0.14)
	tw.tween_property(holder, "scale", Vector2.ONE, 0.10)

	var move_tw: Tween = holder.create_tween()
	move_tw.set_parallel(true)
	move_tw.tween_property(holder, "position:y", holder.position.y - 34.0, 1.25)
	move_tw.tween_property(holder, "modulate:a", 0.0, 0.45).set_delay(0.80)
	move_tw.chain().tween_callback(holder.queue_free)


func _on_game_state_move_speed_changed(new_speed: float) -> void:
	move_speed = new_speed


func _on_game_state_leveled_up(new_level: int) -> void:
	show_level_up_popup(new_level)


func _on_bomb_slot_depleted(slot_number: int) -> void:
	if active_bomb_slot + 1 == slot_number:
		active_bomb_slot = 0
		bomb_slot_changed.emit(0)


func _on_run_reset() -> void:
	active_bomb_slot = 0
	bomb_slot_changed.emit(0)


func _apply_equipped_skin(skin_id: String = GameState.equipped_skin) -> void:
	if visual_sprite == null:
		return
	var frames: SpriteFrames = SkinCatalog.get_sprite_frames(skin_id)
	var prev_anim: StringName = visual_sprite.animation
	var prev_frame: int = visual_sprite.frame
	var prev_progress: float = visual_sprite.frame_progress
	visual_sprite.sprite_frames = frames
	var target_anim: StringName = prev_anim if frames.has_animation(prev_anim) else &"idle"
	visual_sprite.play(target_anim)
	if prev_anim == target_anim and prev_frame < frames.get_frame_count(target_anim):
		visual_sprite.set_frame_and_progress(prev_frame, prev_progress)


func _on_game_state_skin_changed(skin_id: String) -> void:
	_apply_equipped_skin(skin_id)


func _poll_action_inputs() -> void:
	for i in range(5):
		if Input.is_action_just_pressed("bomb_slot_%d" % (i + 1)):
			if GameState.can_use_bomb_slot(i + 1):
				active_bomb_slot = i
				bomb_slot_changed.emit(active_bomb_slot)
			break

	if Input.is_action_just_pressed("place_bomb"):
		if not GameState.can_use_bomb_slot(active_bomb_slot + 1):
			active_bomb_slot = 0
			bomb_slot_changed.emit(0)
		bomb_place_requested.emit(global_position, active_bomb_slot)

	if Input.is_action_just_pressed("trigger_remote"):
		remote_trigger_requested.emit()

	if Input.is_action_just_pressed("use_ultimate"):
		ultimate_requested.emit(global_position)


func _apply_corner_slide(desired_dir: Vector2, current_speed: float, delta: float) -> Vector2:
	var is_horizontal: bool = not is_zero_approx(desired_dir.x) and is_zero_approx(desired_dir.y)
	var is_vertical: bool = not is_zero_approx(desired_dir.y) and is_zero_approx(desired_dir.x)
	if not is_horizontal and not is_vertical:
		return desired_dir

	var cardinal := Vector2(signf(desired_dir.x), signf(desired_dir.y))
	var probe_dist: float = maxf(current_speed * delta, 4.0)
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
