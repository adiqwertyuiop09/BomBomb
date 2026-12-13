class_name Bomb
extends StaticBody2D

signal detonated(bomb: Bomb, cell: Vector2i, world_pos: Vector2, range_tiles: int, bomb_type_id: int)

const SOLID_LOCK_DISTANCE: float = 41.0
const CHAIN_DETONATION_DELAY: float = 0.06
const FOOTPRINT_QUERY_SIZE := Vector2(44.0, 44.0)
const ACTOR_COLLISION_MASK: int = 6 # Layer 2 (Player) | Layer 4 (Zombies & Bosses)

## Placed-bomb fuse animations: 4 frames side by side. Only the look of the
## placed bomb changes; explosions are still drawn by explosion.gd.
const ANIM_FRAMES: int = 4
const TEX_CLASSIC: Texture2D = preload("res://assets/sprites/bomb_anim_classic.png")
const TEX_SPIKE: Texture2D = preload("res://assets/sprites/bomb_anim_spike.png")
const TEX_FROST: Texture2D = preload("res://assets/sprites/bomb_anim_frost.png")
const TEX_NAPALM: Texture2D = preload("res://assets/sprites/bomb_anim_napalm.png")
const TEX_REMOTE: Texture2D = preload("res://assets/sprites/bomb_anim_remote.png")
## Sparks sit off to one side of each frame; these offsets put the bomb body
## itself on the tile centre (measured from the source art, in game pixels).
## Keys are GameState.BombType values (1 Classic, 2 Spike, 3 Frost, 4 Napalm, 5 Remote C4).
const BODY_OFFSET: Dictionary = {
	1: Vector2(11, -17),
	2: Vector2(10, -16),
	3: Vector2(1, 10),
	4: Vector2(14, -16),
	5: Vector2(7, -1),
}
## Fuse animation speed in frames per second: calm when placed, frantic at the end.
const ANIM_FPS_START: float = 6.0
const ANIM_FPS_END: float = 16.0

@export var fuse_duration: float = 2.5

var grid_cell: Vector2i = Vector2i.ZERO
var blast_range: int = 2
var bomb_type: int = GameState.BombType.CLASSIC

var _elapsed: float = 0.0
var _anim_time: float = 0.0
var _has_exploded: bool = false
var _chain_scheduled: bool = false
var _passthrough_bodies: Array[PhysicsBody2D] = []

@onready var visual_sprite: Sprite2D = $Sprite2D
@onready var pass_through_area: Area2D = $PassThroughArea


func setup(cell: Vector2i, world_pos: Vector2, range_tiles: int, placer: PhysicsBody2D, type_id: int = GameState.BombType.CLASSIC) -> void:
	grid_cell = cell
	global_position = world_pos
	blast_range = maxi(1, range_tiles)
	bomb_type = clampi(type_id, 1, 5)
	_apply_bomb_visual()

	if placer != null and is_instance_valid(placer):
		_grant_passthrough(placer)
		SfxManager.play("bomb_place")

	_register_initial_overlapping_bodies()


func _ready() -> void:
	_apply_bomb_visual()
	if pass_through_area != null:
		pass_through_area.body_exited.connect(_on_pass_through_body_exited)


func _physics_process(_delta: float) -> void:
	if _passthrough_bodies.is_empty():
		return
	_update_passthrough_exceptions()


func _process(delta: float) -> void:
	if _has_exploded:
		return

	_elapsed += delta

	# Remote C4 has NO automatic fuse timer — detonates on E or chain blast
	if bomb_type == GameState.BombType.REMOTE_C4:
		_advance_anim(delta, ANIM_FPS_START)
		if visual_sprite != null:
			var led_wave: float = 0.5 + 0.5 * sin(_elapsed * 7.0)
			var c4_scale: float = lerpf(0.98, 1.06, led_wave)
			visual_sprite.scale = Vector2(c4_scale, c4_scale)
			visual_sprite.modulate = Color.WHITE.lerp(Color(1.18, 0.85, 0.85, 1.0), led_wave * 0.5)
		return

	if visual_sprite != null:
		var progress: float = clampf(_elapsed / maxf(0.01, fuse_duration), 0.0, 1.0)
		_advance_anim(delta, lerpf(ANIM_FPS_START, ANIM_FPS_END, progress))
		var pulse_speed: float = lerpf(8.0, 24.0, progress)
		var wave: float = 0.5 + 0.5 * sin(_elapsed * pulse_speed)
		var scale_factor: float = 1.0 + wave * lerpf(0.08, 0.22, progress)
		visual_sprite.scale = Vector2(scale_factor, scale_factor)
		var flash_color: Color = _get_fuse_flash_color(progress)
		visual_sprite.modulate = Color.WHITE.lerp(flash_color, wave * (0.35 + 0.65 * progress))

	if _elapsed >= fuse_duration:
		detonate()


func is_remote_c4() -> bool:
	return bomb_type == GameState.BombType.REMOTE_C4


func has_passthrough_for(body: PhysicsBody2D) -> bool:
	return body != null and is_instance_valid(body) and body in _passthrough_bodies


func trigger_chain_detonation() -> void:
	if _has_exploded or _chain_scheduled:
		return
	_chain_scheduled = true
	var tree := get_tree()
	if tree != null:
		tree.create_timer(CHAIN_DETONATION_DELAY).timeout.connect(_on_chain_timer_timeout)
	else:
		call_deferred("detonate")


func _on_chain_timer_timeout() -> void:
	if is_instance_valid(self) and not _has_exploded:
		detonate()


func detonate() -> void:
	if _has_exploded:
		return
	_has_exploded = true
	_clear_all_passthrough_exceptions()
	detonated.emit(self, grid_cell, global_position, blast_range, bomb_type)
	queue_free()


func _register_initial_overlapping_bodies() -> void:
	if not is_inside_tree():
		return

	# 1. Synchronous physics-server shape query for any Player/Zombie/Boss overlapping bomb footprint
	var world: World2D = get_world_2d()
	if world != null and world.direct_space_state != null:
		var query_shape := RectangleShape2D.new()
		query_shape.size = FOOTPRINT_QUERY_SIZE
		var params := PhysicsShapeQueryParameters2D.new()
		params.shape = query_shape
		params.transform = Transform2D(0.0, global_position)
		params.collision_mask = ACTOR_COLLISION_MASK
		params.collide_with_bodies = true
		params.collide_with_areas = false
		params.exclude = [get_rid()]
		var hits: Array[Dictionary] = world.direct_space_state.intersect_shape(params, 32)
		for hit in hits:
			var col_obj: Variant = hit.get("collider")
			if col_obj is PhysicsBody2D and is_instance_valid(col_obj):
				_grant_passthrough(col_obj as PhysicsBody2D)

	# 2. Synchronous live group footprint check (catches actors spawned/moved on this exact frame)
	var tree := get_tree()
	if tree != null:
		for group_name in ["player", "zombies", "bosses"]:
			for node in tree.get_nodes_in_group(group_name):
				if node != null and is_instance_valid(node) and node is PhysicsBody2D:
					var body := node as PhysicsBody2D
					var dx: float = absf(body.global_position.x - global_position.x)
					var dy: float = absf(body.global_position.y - global_position.y)
					if dx < SOLID_LOCK_DISTANCE and dy < SOLID_LOCK_DISTANCE:
						_grant_passthrough(body)


func _grant_passthrough(body: PhysicsBody2D) -> void:
	if body == null or not is_instance_valid(body) or body == self:
		return
	if body in _passthrough_bodies:
		return
	_passthrough_bodies.append(body)
	add_collision_exception_with(body)


func _update_passthrough_exceptions() -> void:
	for i in range(_passthrough_bodies.size() - 1, -1, -1):
		var body: PhysicsBody2D = _passthrough_bodies[i]
		if body == null or not is_instance_valid(body):
			_passthrough_bodies.remove_at(i)
			continue
		var dx: float = absf(body.global_position.x - global_position.x)
		var dy: float = absf(body.global_position.y - global_position.y)
		if dx >= SOLID_LOCK_DISTANCE or dy >= SOLID_LOCK_DISTANCE:
			remove_collision_exception_with(body)
			_passthrough_bodies.remove_at(i)


func _clear_all_passthrough_exceptions() -> void:
	for body in _passthrough_bodies:
		if body != null and is_instance_valid(body):
			remove_collision_exception_with(body)
	_passthrough_bodies.clear()


func _on_pass_through_body_exited(body: Node2D) -> void:
	if body == null or not is_instance_valid(body) or not (body is PhysicsBody2D):
		return
	var phys_body := body as PhysicsBody2D
	if phys_body not in _passthrough_bodies:
		return
	var dx: float = absf(phys_body.global_position.x - global_position.x)
	var dy: float = absf(phys_body.global_position.y - global_position.y)
	if dx >= SOLID_LOCK_DISTANCE or dy >= SOLID_LOCK_DISTANCE:
		remove_collision_exception_with(phys_body)
		_passthrough_bodies.erase(phys_body)


func _advance_anim(delta: float, fps: float) -> void:
	if visual_sprite == null:
		return
	_anim_time += delta * fps
	visual_sprite.frame = int(_anim_time) % ANIM_FRAMES


func _apply_bomb_visual() -> void:
	if visual_sprite == null:
		return
	visual_sprite.hframes = ANIM_FRAMES
	visual_sprite.vframes = 1
	visual_sprite.offset = BODY_OFFSET.get(bomb_type, BODY_OFFSET[1])
	match bomb_type:
		GameState.BombType.SPIKE:
			visual_sprite.texture = TEX_SPIKE
		GameState.BombType.FROST:
			visual_sprite.texture = TEX_FROST
		GameState.BombType.NAPALM:
			visual_sprite.texture = TEX_NAPALM
		GameState.BombType.REMOTE_C4:
			visual_sprite.texture = TEX_REMOTE
		_:
			visual_sprite.texture = TEX_CLASSIC


func _get_fuse_flash_color(progress: float) -> Color:
	if bomb_type == GameState.BombType.FROST:
		return Color(0.55, 0.95, 1.4, 1.0)
	if bomb_type == GameState.BombType.NAPALM:
		return Color(1.3, 0.55, 0.2, 1.0)
	return Color(1.0, lerpf(0.82, 0.32, progress), lerpf(0.75, 0.25, progress), 1.0)
