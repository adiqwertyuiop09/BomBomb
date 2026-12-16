class_name WakeUp
extends Node2D
## End of the intro: the survivor comes round on the arena floor. The moment he
## is on his feet play begins, while the camera glides out to the normal view.
## Runs on top of the real Stage 1, which main.gd holds still until `finished`.

signal finished

const POSES: Texture2D = preload("res://assets/intro/wake_poses.png")
const SHADER: Shader = preload("res://assets/shaders/wake_up.gdshader")
const POSE_COUNT: int = 6
## Standing pose is 160 px tall in the art and 63 px in the game.
const POSE_SCALE: float = 63.0 / 160.0
const FEET_OFFSET := Vector2(0.0, 18.0)

## The sound starts this long before his eyes first move.
const LEAD_IN: float = 1.0
## When each pose after the first begins; the last one is standing up.
const POSE_TIMES: Array[float] = [3.7, 4.9, 5.8, 6.5, 7.9]
const STAND_TIME: float = 7.9
## Just long enough to see him upright before play begins.
const END_TIME: float = STAND_TIME + 0.25
## The camera move from him to the whole arena. He can already be controlled.
const GLIDE_TIME: float = 0.8
const START_ZOOM: float = 5.0
const END_ZOOM: float = 4.5

## Eyelids as (time, how far open): shut, a slit, shut, half open, heavy, awake.
const EYELIDS: Array[Vector2] = [
	Vector2(0.0, 0.0), Vector2(0.7, 0.26), Vector2(1.1, 0.04), Vector2(1.45, 0.0), Vector2(1.75, 0.42),
	Vector2(2.2, 0.5), Vector2(2.6, 0.1), Vector2(2.85, 0.3), Vector2(3.6, 2.0),
]

## Set by the intro; main.gd reads it once when Stage 1 starts.
static var is_pending: bool = false

var _time: float = -LEAD_IN
var _is_done: bool = false
var _camera: Camera2D = null
var _player: Player = null
var _entities: Node2D = null
var _hud_root: CanvasItem = null
var _sprite := Sprite2D.new()
var _overlay_layer := CanvasLayer.new()
var _material := ShaderMaterial.new()
var _skip_layer := CanvasLayer.new()
var _glide_zoom: float = 1.0
var _glide_center := Vector2.ZERO
var _glide_eyes: float = 2.0
var _glide_blur: float = 0.0


func is_done() -> bool:
	return _is_done


func start(camera: Camera2D, player: Player, entities: Node2D, hud_root: CanvasItem) -> void:
	_camera = camera
	_player = player
	_entities = entities
	_hud_root = hud_root

	_player.is_input_locked = true
	_player.visual_sprite.visible = false
	_entities.process_mode = Node.PROCESS_MODE_DISABLED
	_hud_root.modulate.a = 0.0

	_sprite.texture = SkinCatalog.get_wake_texture(GameState.equipped_skin, POSES)
	_sprite.hframes = POSE_COUNT
	_sprite.offset = Vector2(0.0, -POSES.get_height() * 0.5)
	_sprite.z_index = 2
	add_child(_sprite)
	_sprite.global_position = _player.global_position + FEET_OFFSET

	# Above the arena and its vignette (5), below the HUD (10).
	_overlay_layer.layer = 6
	add_child(_overlay_layer)
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = SHADER
	overlay.material = _material
	_overlay_layer.add_child(overlay)

	_skip_layer.layer = 30
	add_child(_skip_layer)
	var skip_button := SkipButton.new()
	skip_button.skipped.connect(_finish)
	_skip_layer.add_child(skip_button)

	SfxManager.play_jingle("intro_wake")
	# Queued: the stage music starts when _finish() stops the intro music.
	SfxManager.play_music("stages")
	_apply()


func _process(delta: float) -> void:
	_time += delta
	if _time >= END_TIME:
		_finish()
	else:
		_apply()


## Hands control over at once, then glides from wherever waking up had got to.
func _finish() -> void:
	if _is_done:
		return
	_is_done = true
	set_process(false)
	_skip_layer.hide()
	SfxManager.stop_jingle()
	# Only the standing pose lines up with the game sprite well enough to blend.
	_sprite.visible = _time >= STAND_TIME
	_player.visual_sprite.visible = true
	_player.is_input_locked = false
	_entities.process_mode = Node.PROCESS_MODE_INHERIT
	finished.emit()

	_glide_zoom = _camera.zoom.x
	_glide_center = _camera.position + get_viewport_rect().size * 0.5 / _glide_zoom
	_glide_eyes = minf(_sample_eyes(maxf(_time, 0.0)), 1.8)
	_glide_blur = float(_material.get_shader_parameter("blur"))
	var glide: Tween = create_tween()
	glide.tween_method(_apply_glide, 0.0, 1.0, GLIDE_TIME)
	glide.tween_callback(queue_free)


func _apply_glide(progress: float) -> void:
	var view: Vector2 = get_viewport_rect().size
	var k: float = smoothstep(0.0, 1.0, progress)
	# Even in log space, so the pull-back keeps one steady speed to the eye.
	var zoom: float = exp(lerpf(log(_glide_zoom), 0.0, k))
	# Whatever was mid-screen slides to its real place as the view widens.
	var along: float = (1.0 / zoom - 1.0 / _glide_zoom) / (1.0 - 1.0 / _glide_zoom)
	var center: Vector2 = _glide_center.lerp(view * 0.5, along)
	_camera.zoom = Vector2(zoom, zoom)
	_camera.position = center - view * 0.5 / zoom
	_camera.force_update_scroll()

	_sprite.global_position = _player.global_position + FEET_OFFSET
	_sprite.modulate.a = 1.0 - smoothstep(0.0, 0.3, progress)
	_hud_root.modulate.a = smoothstep(0.35, 1.0, progress)
	_material.set_shader_parameter("lights", k)
	_material.set_shader_parameter("blur", _glide_blur * (1.0 - smoothstep(0.0, 0.5, progress)))
	_material.set_shader_parameter("eyes_open", lerpf(_glide_eyes, 2.0, smoothstep(0.0, 0.4, progress)))
	var feet: Vector2 = (_sprite.global_position - center) * zoom + view * 0.5
	_material.set_shader_parameter("spot_center", (feet + Vector2(0.0, -24.0 * zoom)) / view)
	_material.set_shader_parameter("spot_radius", Vector2(88.0, 62.0) * zoom / view)


func _apply() -> void:
	var t: float = maxf(_time, 0.0)
	var view: Vector2 = get_viewport_rect().size
	if t >= STAND_TIME:
		_skip_layer.hide()

	# Creep out slightly while he comes round.
	var zoom: float = lerpf(START_ZOOM, END_ZOOM, t / END_TIME)
	var center: Vector2 = _player.global_position + Vector2(6.0, -8.0)
	_camera.zoom = Vector2(zoom, zoom)
	_camera.position = center - view * 0.5 / zoom
	_camera.force_update_scroll()

	_update_pose(t)

	var feet: Vector2 = (_sprite.global_position - center) * zoom + view * 0.5
	var flicker: float = 1.0 if t > 5.3 else 0.62
	for blink: float in [5.0, 5.14, 5.3, 6.9, 7.02]:
		if t > blink and t < blink + 0.07:
			flicker *= 0.25
	_material.set_shader_parameter("eyes_open", _sample_eyes(t))
	_material.set_shader_parameter("blur", remap(clampf(t, 0.0, 2.6), 0.0, 2.6, 13.0, 6.0) if t < 2.6 else remap(clampf(t, 2.6, 4.6), 2.6, 4.6, 6.0, 0.0))
	_material.set_shader_parameter("flicker", flicker)
	_material.set_shader_parameter("spot_center", (feet + Vector2(0.0, -24.0 * zoom)) / view)
	_material.set_shader_parameter("spot_radius", Vector2(88.0, 62.0) * zoom / view)


func _update_pose(t: float) -> void:
	var pose: int = 0
	for start_time: float in POSE_TIMES:
		if t >= start_time:
			pose += 1
	var since: float = t - (POSE_TIMES[pose - 1] if pose > 0 else 0.0)
	_sprite.frame = pose
	# A small overshoot on each change reads as effort.
	var settle: float = 0.07 * exp(-since * 8.0) * cos(since * 16.0) if pose > 0 else 0.0
	var breath: float = 0.018 * sin(t * 2.1) if pose == 0 else 0.012 * sin(t * 5.0)
	_sprite.scale = Vector2(1.0 + settle, 1.0 + settle + breath) * POSE_SCALE
	_sprite.rotation_degrees = 0.0
	if pose == 5:
		_sprite.rotation_degrees = sin(t * 2.6) * 3.2
	elif t > 2.6 and t < 2.85:
		_sprite.rotation_degrees = sin(t * 40.0) * 0.6
	# Arms shaking as he pushes himself up.
	var shake: float = sin(t * 47.0) * 0.25 if pose == 2 else 0.0
	_sprite.global_position = _player.global_position + FEET_OFFSET + Vector2(shake, 0.0)


func _sample_eyes(t: float) -> float:
	for i in range(EYELIDS.size() - 1):
		var a: Vector2 = EYELIDS[i]
		var b: Vector2 = EYELIDS[i + 1]
		if t <= b.x:
			return lerpf(a.y, b.y, clampf((t - a.x) / (b.x - a.x), 0.0, 1.0))
	return 2.0
