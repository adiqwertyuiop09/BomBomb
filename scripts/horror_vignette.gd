class_name HorrorVignette
extends CanvasLayer
## Dark screen edges over the arena, drawn under the HUD (layer 10).

const HURT_PULSE_TIME: float = 0.45

var _material: ShaderMaterial = null
var _tween: Tween = null

@onready var _overlay: ColorRect = $Overlay


func _ready() -> void:
	_material = _overlay.material as ShaderMaterial


func pulse_hurt() -> void:
	if _tween != null:
		_tween.kill()
	_set_hurt(1.0)
	_tween = create_tween()
	_tween.tween_method(_set_hurt, 1.0, 0.0, HURT_PULSE_TIME)


func _set_hurt(value: float) -> void:
	_material.set_shader_parameter("hurt", value)
