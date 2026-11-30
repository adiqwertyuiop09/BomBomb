class_name ExitPortal
extends Area2D

signal portal_entered

var grid_cell: Vector2i = Vector2i.ZERO
var is_unlocked: bool = false
var _triggered: bool = false
var _anim_time: float = 0.0

@onready var visual_sprite: Sprite2D = $Sprite2D


func setup(cell: Vector2i, world_pos: Vector2, unlocked_state: bool = false) -> void:
	grid_cell = cell
	global_position = world_pos
	_triggered = false
	set_unlocked(unlocked_state)


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_update_visual_immediately()


func set_unlocked(unlocked_value: bool) -> void:
	var was_unlocked: bool = is_unlocked
	is_unlocked = unlocked_value
	_update_visual_immediately()
	if not was_unlocked and is_unlocked and is_inside_tree():
		SfxManager.play("portal_unlock")


func _process(delta: float) -> void:
	_anim_time += delta
	if visual_sprite == null:
		return

	if is_unlocked:
		visual_sprite.rotation += delta * 2.4
		var pulse: float = 0.5 + 0.5 * sin(_anim_time * 6.5)
		var s: float = lerpf(1.0, 1.16, pulse)
		visual_sprite.scale = Vector2(s, s)
		visual_sprite.modulate = Color(
			lerpf(1.05, 1.45, pulse),
			lerpf(1.15, 1.55, pulse),
			lerpf(1.2, 1.6, pulse),
			1.0
		)
	else:
		visual_sprite.rotation += delta * 0.5
		visual_sprite.scale = Vector2.ONE
		visual_sprite.modulate = Color(0.42, 0.48, 0.58, 0.88)


func _physics_process(_delta: float) -> void:
	if not is_unlocked or _triggered:
		return
	for body in get_overlapping_bodies():
		_try_enter_portal(body)


func _on_body_entered(body: Node2D) -> void:
	if is_unlocked and not _triggered:
		_try_enter_portal(body)


func _try_enter_portal(body: Node2D) -> void:
	if _triggered or not is_unlocked or body == null:
		return
	if body.is_in_group("player"):
		_triggered = true
		portal_entered.emit()


func _update_visual_immediately() -> void:
	if visual_sprite == null:
		return
	if is_unlocked:
		visual_sprite.modulate = Color(1.3, 1.4, 1.5, 1.0)
	else:
		visual_sprite.modulate = Color(0.42, 0.48, 0.58, 0.88)
		visual_sprite.scale = Vector2.ONE
