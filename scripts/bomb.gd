class_name Bomb
extends StaticBody2D

signal detonated(bomb: Bomb, cell: Vector2i, world_pos: Vector2, range_tiles: int)

const SOLID_LOCK_DISTANCE: float = 40.0

@export var fuse_duration: float = 2.5

var grid_cell: Vector2i = Vector2i.ZERO
var blast_range: int = 2

var _elapsed: float = 0.0
var _detonated: bool = false
var _owner_body: PhysicsBody2D = null
var _owner_cleared: bool = true

@onready var visual_sprite: Sprite2D = $Sprite2D
@onready var pass_through_area: Area2D = $PassThroughArea


func setup(cell: Vector2i, world_pos: Vector2, range_tiles: int, placer: PhysicsBody2D) -> void:
	grid_cell = cell
	global_position = world_pos
	blast_range = maxi(1, range_tiles)
	if placer != null:
		_owner_body = placer
		_owner_cleared = false
		add_collision_exception_with(placer)
	else:
		_owner_cleared = true


func _ready() -> void:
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
	if _detonated:
		return

	_elapsed += delta
	if visual_sprite != null:
		var progress: float = clampf(_elapsed / maxf(0.01, fuse_duration), 0.0, 1.0)
		var pulse_speed: float = lerpf(8.0, 24.0, progress)
		var wave: float = 0.5 + 0.5 * sin(_elapsed * pulse_speed)
		var scale_factor: float = 1.0 + wave * lerpf(0.08, 0.22, progress)
		visual_sprite.scale = Vector2(scale_factor, scale_factor)
		var flash_color := Color(1.0, lerpf(0.82, 0.32, progress), lerpf(0.75, 0.25, progress), 1.0)
		visual_sprite.modulate = Color.WHITE.lerp(flash_color, wave * (0.35 + 0.65 * progress))

	if _elapsed >= fuse_duration:
		detonate()


func trigger_chain_detonation() -> void:
	if _detonated:
		return
	call_deferred("detonate")


func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	if not _owner_cleared and _owner_body != null and is_instance_valid(_owner_body):
		remove_collision_exception_with(_owner_body)
		_owner_cleared = true
	detonated.emit(self, grid_cell, global_position, blast_range)
	queue_free()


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
