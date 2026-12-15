class_name Pickup
extends Area2D

enum Type {
	COIN = 0,
	BOMB_UP = 1,
	FLAME_UP = 2,
	SPEED_BOOTS = 3,
}

signal collected(pickup_type: Type, collector: Node2D)

## 4-frame idle animations (32px frames side by side). The float/bob is drawn
## into the frames, so the sprite itself no longer moves in code.
const ANIM_FRAMES: int = 4
const ANIM_FPS: float = 1.0 / 0.12  # source GIFs use 120 ms per frame
const TEX_COIN: Texture2D = preload("res://assets/sprites/pickup_anim_coin.png")
const TEX_BOMB_UP: Texture2D = preload("res://assets/sprites/pickup_anim_bomb_up.png")
const TEX_FLAME_UP: Texture2D = preload("res://assets/sprites/pickup_anim_flame_up.png")
const TEX_SPEED_BOOTS: Texture2D = preload("res://assets/sprites/pickup_anim_speed_boots.png")

@export var pickup_type: Type = Type.COIN

var _anim_time: float = 0.0
var _collected: bool = false

@onready var visual_sprite: Sprite2D = $Sprite2D


func setup(type_value: Type, world_pos: Vector2) -> void:
	pickup_type = type_value
	global_position = world_pos
	_apply_visual()


func _ready() -> void:
	# Start each pickup on a random frame so nearby drops don't bob in lockstep.
	_anim_time = randf() * ANIM_FRAMES
	_apply_visual()
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if visual_sprite == null:
		return
	_anim_time += delta * ANIM_FPS
	visual_sprite.frame = int(_anim_time) % ANIM_FRAMES


func _apply_visual() -> void:
	if visual_sprite == null:
		return
	visual_sprite.hframes = ANIM_FRAMES
	visual_sprite.vframes = 1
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
		var applied_stat_upgrade: bool = bool(body.call("apply_pickup", int(pickup_type)))
		# Coins and over-cap stat bonuses play the coin pickup sound; active
		# stat upgrades play the shared power-up sound.
		if applied_stat_upgrade:
			SfxManager.play("powerup")
		else:
			SfxManager.play("coin_pickup")
		collected.emit(pickup_type, body)
		queue_free()
