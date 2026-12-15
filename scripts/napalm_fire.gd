class_name NapalmFire
extends Area2D

const BURN_COOLDOWN_SEC: float = 0.8
const BURN_COOLDOWN_MSEC: int = 800

const ANIM_FPS: float = 10.0

@export var burn_duration: float = 3.0

var _elapsed: float = 0.0
var _anim_offset: int = randi() % 6
var _target_cooldowns: Dictionary = {}

@onready var visual_sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	for key in _target_cooldowns.keys():
		var rem: float = float(_target_cooldowns[key]) - delta
		if rem <= 0.0:
			_target_cooldowns.erase(key)
		else:
			_target_cooldowns[key] = rem

	if _elapsed >= burn_duration:
		return
	for body in get_overlapping_bodies():
		_burn_body(body)


func _process(delta: float) -> void:
	_elapsed += delta
	if visual_sprite != null:
		visual_sprite.frame = (int(_elapsed * ANIM_FPS) + _anim_offset) % visual_sprite.hframes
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
	if body == null or not is_instance_valid(body):
		return
	if not (body.is_in_group("zombies") or body.is_in_group("bosses")):
		return
	if not body.has_method("take_damage"):
		return

	var id: int = body.get_instance_id()
	if float(_target_cooldowns.get(id, 0.0)) > 0.0:
		return

	var now_msec: int = Time.get_ticks_msec()
	var last_burn_msec: int = int(body.get_meta("last_napalm_burn_msec", -99999))
	if now_msec - last_burn_msec < BURN_COOLDOWN_MSEC:
		return

	_target_cooldowns[id] = BURN_COOLDOWN_SEC
	body.set_meta("last_napalm_burn_msec", now_msec)
	body.call("take_damage", 1)
