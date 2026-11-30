class_name Pickup
extends Area2D

enum Type {
	COIN = 0,
	BOMB_UP = 1,
	FLAME_UP = 2,
	SPEED_BOOTS = 3,
}

signal collected(pickup_type: Type, collector: Node2D)

const TEX_COIN: Texture2D = preload("res://assets/sprites/pickup_coin.png")
const TEX_BOMB_UP: Texture2D = preload("res://assets/sprites/pickup_bomb_up.png")
const TEX_FLAME_UP: Texture2D = preload("res://assets/sprites/pickup_flame_up.png")
const TEX_SPEED_BOOTS: Texture2D = preload("res://assets/sprites/pickup_speed_boots.png")

@export var pickup_type: Type = Type.COIN

var _bob_time: float = 0.0
var _collected: bool = false

@onready var visual_sprite: Sprite2D = $Sprite2D


func setup(type_value: Type, world_pos: Vector2) -> void:
	pickup_type = type_value
	global_position = world_pos
	_apply_visual()


func _ready() -> void:
	_apply_visual()
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_bob_time += delta * 5.0
	if visual_sprite != null:
		visual_sprite.position.y = sin(_bob_time) * 3.0


func _apply_visual() -> void:
	if visual_sprite == null:
		return
	match pickup_type:
		Type.COIN:
			visual_sprite.texture = TEX_COIN
		Type.BOMB_UP:
			visual_sprite.texture = TEX_BOMB_UP
		Type.FLAME_UP:
			visual_sprite.texture = TEX_FLAME_UP
		Type.SPEED_BOOTS:
			visual_sprite.texture = TEX_SPEED_BOOTS


func _on_body_entered(body: Node2D) -> void:
	if _collected or body == null:
		return
	if body.is_in_group("player") and body.has_method("apply_pickup"):
		_collected = true
		if pickup_type == Type.COIN:
			SfxManager.play("coin_pickup")
		else:
			SfxManager.play("powerup")
		body.call("apply_pickup", int(pickup_type))
		collected.emit(pickup_type, body)
		queue_free()
