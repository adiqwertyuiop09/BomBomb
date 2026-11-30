class_name NapalmFire
extends Area2D

@export var burn_duration: float = 3.0

var _elapsed: float = 0.0

@onready var visual_sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(_delta: float) -> void:
	if _elapsed >= burn_duration:
		return
	for body in get_overlapping_bodies():
		_burn_body(body)


func _process(delta: float) -> void:
	_elapsed += delta
	if visual_sprite != null:
		var flicker: float = 0.92 + 0.10 * sin(_elapsed * 22.0)
		visual_sprite.scale = Vector2(flicker, 2.0 - flicker)
		var alpha: float = 1.0
		if _elapsed > burn_duration - 0.45:
			alpha = clampf((burn_duration - _elapsed) / 0.45, 0.0, 1.0)
		visual_sprite.modulate = Color(1.0, lerpf(0.82, 1.0, 0.5 + 0.5 * sin(_elapsed * 17.0)), 0.75, alpha)

	if _elapsed >= burn_duration:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if _elapsed < burn_duration:
		_burn_body(body)


func _burn_body(body: Node2D) -> void:
	if body != null and body.is_in_group("zombies") and body.has_method("take_damage"):
		body.call("take_damage", 1)
