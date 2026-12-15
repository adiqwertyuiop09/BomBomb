class_name BloodScreen
extends CanvasLayer
## Blood hitting the screen when the survivor dies. Sits above the HUD
## (layer 10) and below the Game Over overlay (layer 20).
## Art is from SpriteCook; its asset ID is in assets/sprites/gore/spritecook-assets.json.

## Seconds for every splat to land and every drip to finish running.
const SPLASH_TIME: float = 1.8

var _material: ShaderMaterial = null
var _tween: Tween = null

@onready var _overlay: TextureRect = $Overlay


func _ready() -> void:
	_material = _overlay.material as ShaderMaterial
	clear()


func splash() -> void:
	clear()
	visible = true
	_tween = create_tween()
	_tween.tween_method(_set_elapsed, 0.0, SPLASH_TIME, SPLASH_TIME)


func clear() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_set_elapsed(0.0)
	visible = false


func _set_elapsed(value: float) -> void:
	_material.set_shader_parameter("elapsed", value)
