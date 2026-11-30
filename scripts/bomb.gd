class_name Bomb
extends StaticBody2D

signal detonated(bomb: Bomb, cell: Vector2i, world_pos: Vector2, range_tiles: int, bomb_type_id: int)

const SOLID_LOCK_DISTANCE: float = 40.0
const CHAIN_DETONATION_DELAY: float = 0.06

const TEX_CLASSIC: Texture2D = preload("res://assets/sprites/bomb_placed.png")
const TEX_SPIKE: Texture2D = preload("res://assets/sprites/bomb_placed_spike.png")
const TEX_FROST: Texture2D = preload("res://assets/sprites/bomb_placed_frost.png")
const TEX_NAPALM: Texture2D = preload("res://assets/sprites/bomb_placed_napalm.png")
const TEX_REMOTE: Texture2D = preload("res://assets/sprites/bomb_placed_remote.png")

@export var fuse_duration: float = 2.5

var grid_cell: Vector2i = Vector2i.ZERO
var blast_range: int = 2
var bomb_type: int = GameState.BombType.CLASSIC

var _elapsed: float = 0.0
var _has_exploded: bool = false
var _chain_scheduled: bool = false
var _owner_body: PhysicsBody2D = null
var _owner_cleared: bool = true

@onready var visual_sprite: Sprite2D = $Sprite2D
@onready var pass_through_area: Area2D = $PassThroughArea


func setup(cell: Vector2i, world_pos: Vector2, range_tiles: int, placer: PhysicsBody2D, type_id: int = GameState.BombType.CLASSIC) -> void:
	grid_cell = cell
	global_position = world_pos
	blast_range = maxi(1, range_tiles)
	bomb_type = clampi(type_id, 1, 5)
	_apply_bomb_visual()

	if placer != null:
		_owner_body = placer
		_owner_cleared = false
		add_collision_exception_with(placer)
		SfxManager.play("bomb_place")
	else:
		_owner_cleared = true


func _ready() -> void:
	_apply_bomb_visual()
	if pass_through_area != null:
		pass_through_area.body_exited.connect(_on_pass_through_body_exited)


func _physics_process(_delta: float) -> void:
	if _owner_cleared:
		return
	if _owner_body == null or not is_instance_valid(_owner_body):
		_owner_cleared = true
		return

	var dx: float = absf(_owner_body.global_position.x - global_position.x)
	var dy: float = absf(_owner_body.global_position.y - global_position.y)
	if dx >= SOLID_LOCK_DISTANCE or dy >= SOLID_LOCK_DISTANCE:
		_lock_solid_for_owner()


func _process(delta: float) -> void:
	if _has_exploded:
		return

	_elapsed += delta

	# Remote C4 has NO automatic fuse timer — detonates on E or chain blast
	if bomb_type == GameState.BombType.REMOTE_C4:
		if visual_sprite != null:
			var led_wave: float = 0.5 + 0.5 * sin(_elapsed * 7.0)
			var c4_scale: float = lerpf(0.98, 1.06, led_wave)
			visual_sprite.scale = Vector2(c4_scale, c4_scale)
			visual_sprite.modulate = Color.WHITE.lerp(Color(1.18, 0.85, 0.85, 1.0), led_wave * 0.5)
		return

	if visual_sprite != null:
		var progress: float = clampf(_elapsed / maxf(0.01, fuse_duration), 0.0, 1.0)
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
	if not _owner_cleared and _owner_body != null and is_instance_valid(_owner_body):
		remove_collision_exception_with(_owner_body)
		_owner_cleared = true
	detonated.emit(self, grid_cell, global_position, blast_range, bomb_type)
	queue_free()


func _apply_bomb_visual() -> void:
	if visual_sprite == null:
		return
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


func _on_pass_through_body_exited(body: Node2D) -> void:
	if not _owner_cleared and body == _owner_body and is_instance_valid(_owner_body):
		var dx: float = absf(_owner_body.global_position.x - global_position.x)
		var dy: float = absf(_owner_body.global_position.y - global_position.y)
		if dx >= SOLID_LOCK_DISTANCE - 2.0 or dy >= SOLID_LOCK_DISTANCE - 2.0:
			_lock_solid_for_owner()


func _lock_solid_for_owner() -> void:
	if _owner_cleared:
		return
	_owner_cleared = true
	if _owner_body != null and is_instance_valid(_owner_body):
		remove_collision_exception_with(_owner_body)
