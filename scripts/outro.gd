class_name Outro
extends Node2D
## Story outro after Stage 10. It opens in the real arena: the lights fail, a
## door opens somewhere and the survivor runs for it. The video takes over in
## the dark and ends on black, which then lifts off the Victory screen.

## The screen is fully black: main.gd puts the Victory screen up underneath.
signal finished

const VIDEO: VideoStream = preload("res://assets/outro/outro.ogv")
## Detailed art for the close-up, drawn to match the intro's waking-up poses.
const RUN_SIDE: Texture2D = preload("res://assets/outro/run_side.png")
const RUN_FRONT: Texture2D = preload("res://assets/outro/run_front.png")
const RUN_BACK: Texture2D = preload("res://assets/outro/run_back.png")
const RUN_FRAMES: int = 8
## Where the face ends in each frame, for the skin colours.
const SIDE_FACES: Array[int] = [58, 55, 47, 45, 54, 54, 48, 44]
const FRONT_FACES: Array[int] = [60, 55, 49, 49, 53, 49, 47, 47]
const BACK_FACES: Array[int] = [43, 39, 31, 33, 41, 41, 31, 32]
const SHADER: Shader = preload("res://assets/shaders/wake_up.gdshader")

const ARENA_TIME: float = 7.0
const CLOSE_ZOOM: float = 4.6
const RUN_AT: float = 4.35
## The detailed art fades in over the game sprite while the camera closes in.
const DETAIL_AT: float = 1.5
const DETAIL_FADE: float = 0.4
const RUN_START_SPEED: float = 62.0
const RUN_ACCELERATION: float = 60.0
const DARK_AT: float = 6.0
const MAX_LAG := Vector2(62.0, 14.0)
const FADE_TIME: float = 0.35
const REVEAL_TIME: float = 0.7
## If the video cannot play or freezes this long, go on to the Victory screen.
const STALL_LIMIT: float = 6.0

const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var _time: float = 0.0
var _is_video: bool = false
var _is_done: bool = false
var _last_position: float = -1.0
var _stalled_for: float = 0.0
var _camera: Camera2D = null
var _player: Player = null
var _hud_root: CanvasItem = null
var _start_pos := Vector2.ZERO
var _run_from := Vector2.ZERO
var _run_dir := Vector2i.RIGHT
var _run_length: float = 0.0
var _stand_sprite := Sprite2D.new()
var _run_sprite := Sprite2D.new()
var _material := ShaderMaterial.new()
var _overlay_layer := CanvasLayer.new()
var _eyes := Node2D.new()
var _screen_layer := CanvasLayer.new()
## Hides the arena until the video has decoded its first picture.
var _backdrop := ColorRect.new()
var _video := VideoStreamPlayer.new()
var _cover := ColorRect.new()
var _skip_button := SkipButton.new()


func is_done() -> bool:
	return _is_done


func start(camera: Camera2D, player: Player, arena: Arena, hud_root: CanvasItem) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_camera = camera
	_player = player
	_hud_root = hud_root
	_start_pos = player.global_position
	_choose_exit(arena)

	_player.is_input_locked = true
	_player.velocity = Vector2.ZERO
	# Its physics step would keep putting the idle pose back while he runs.
	_player.set_physics_process(false)
	_player.visual_sprite.play(&"idle")

	_add_detailed_sprites()

	# Above the arena and its vignette (5), below the HUD (10).
	_overlay_layer.layer = 6
	add_child(_overlay_layer)
	var dark := ColorRect.new()
	_fill(dark)
	_material.shader = SHADER
	_material.set_shader_parameter("eyes_open", 2.0)
	dark.material = _material
	_overlay_layer.add_child(dark)
	_overlay_layer.add_child(_eyes)
	_eyes.draw.connect(_draw_eyes)

	# Above everything else in the game, Victory screen (22) included.
	_screen_layer.layer = 28
	add_child(_screen_layer)
	_fill(_backdrop)
	_backdrop.color = Color.BLACK
	_backdrop.hide()
	_screen_layer.add_child(_backdrop)
	_fill(_video)
	_video.stream = VIDEO
	_video.expand = true
	_video.bus = &"BGM"
	_video.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_video.hide()
	_video.finished.connect(_end.bind(true))
	_screen_layer.add_child(_video)
	_fill(_cover)
	_cover.color = Color(0.0, 0.0, 0.0, 0.0)
	_screen_layer.add_child(_cover)
	_skip_button.skipped.connect(_end.bind(false))
	_screen_layer.add_child(_skip_button)

	SfxManager.play_jingle("outro_start")
	_apply_arena()


func _add_detailed_sprites() -> void:
	var poses: Texture2D = WakeUp.POSES
	var pose_width: float = float(poses.get_width()) / WakeUp.POSE_COUNT
	var standing := AtlasTexture.new()
	standing.atlas = poses
	standing.region = Rect2(pose_width * (WakeUp.POSE_COUNT - 1), 0.0, pose_width, poses.get_height())
	var standing_face: Array[int] = [SkinCatalog.WAKE_FACE_BOTTOM[-1]]
	_stand_sprite.texture = SkinCatalog.get_wake_texture(GameState.equipped_skin, standing, standing_face)

	var run: Texture2D = RUN_SIDE
	var faces: Array[int] = SIDE_FACES
	if _run_dir == Vector2i.DOWN:
		run = RUN_FRONT
		faces = FRONT_FACES
	elif _run_dir == Vector2i.UP:
		run = RUN_BACK
		faces = BACK_FACES
	_run_sprite.texture = SkinCatalog.get_wake_texture(GameState.equipped_skin, run, faces)
	_run_sprite.hframes = RUN_FRAMES
	_run_sprite.flip_h = _run_dir == Vector2i.LEFT

	for sprite: Sprite2D in [_stand_sprite, _run_sprite]:
		sprite.offset = Vector2(0.0, -sprite.texture.get_height() * 0.5)
		sprite.scale = Vector2.ONE * WakeUp.POSE_SCALE
		sprite.z_index = 2
		sprite.hide()
		add_child(sprite)


static func _fill(control: Control) -> void:
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if _is_done:
		return
	if not _is_video:
		_time += delta
		if _time >= ARENA_TIME:
			_start_video()
		else:
			_apply_arena()
		return
	if is_equal_approx(_video.stream_position, _last_position):
		_stalled_for += delta
		if _stalled_for >= STALL_LIMIT:
			_end(true)
	else:
		_stalled_for = 0.0
		_last_position = _video.stream_position


## Runs down an open lane, so he never goes through a wall. Sideways if there is
## room, as the close-up is wider than it is tall; otherwise whichever is longest.
func _choose_exit(arena: Arena) -> void:
	var cell: Vector2i = arena.get_nearest_walkable_cell(_start_pos)
	_run_from = arena.grid_to_world(cell)
	var longest: int = 0
	var best_score: int = 0
	for dir in DIRECTIONS:
		var open_cells: int = 0
		while not arena.is_cell_solid(cell + dir * (open_cells + 1)):
			open_cells += 1
		var score: int = open_cells + (100 if dir.y == 0 and open_cells >= 3 else 0)
		if open_cells > 0 and score > best_score:
			best_score = score
			longest = open_cells
			_run_dir = dir
	_run_length = float(longest * Arena.TILE_SIZE)


func _apply_arena() -> void:
	var t: float = _time
	var view: Vector2 = get_viewport_rect().size
	var running: float = maxf(t - RUN_AT, 0.0)
	var distance: float = minf(RUN_START_SPEED * running + RUN_ACCELERATION * 0.5 * running * running, _run_length)
	# He drifts onto the middle of the lane as he sets off.
	_player.global_position = _start_pos.lerp(_run_from, smoothstep(0.0, 0.4, running)) + Vector2(_run_dir) * distance
	var is_running: bool = running > 0.0 and distance < _run_length
	var detail: float = clampf((t - DETAIL_AT) / DETAIL_FADE, 0.0, 1.0)
	_player.visual_sprite.visible = detail < 1.0
	_stand_sprite.visible = detail > 0.0 and not is_running
	_stand_sprite.modulate.a = detail
	_stand_sprite.scale.y = WakeUp.POSE_SCALE * (1.0 + 0.012 * sin(t * 5.0))
	_stand_sprite.global_position = _player.global_position + WakeUp.FEET_OFFSET
	_run_sprite.visible = is_running
	_run_sprite.global_position = _stand_sprite.global_position
	# His legs speed up with him.
	_run_sprite.frame = int(10.0 * running + 1.5 * running * running) % RUN_FRAMES

	var closer: float = smoothstep(0.0, 1.0, (t - 1.1) / 2.3)
	var zoom: float = exp(log(CLOSE_ZOOM) * closer + 0.06 * maxf(t - 3.4, 0.0))
	# The camera trails him, but never lets him leave the picture.
	var lag: Vector2 = ((_player.global_position - _start_pos) * 0.45).clamp(-MAX_LAG, MAX_LAG)
	var target: Vector2 = _player.global_position - lag + Vector2(0.0, -8.0)
	var along: float = (1.0 - 1.0 / zoom) / (1.0 - 1.0 / CLOSE_ZOOM)
	var center: Vector2 = (view * 0.5).lerp(target, minf(along, 1.0))
	_camera.zoom = Vector2(zoom, zoom)
	_camera.position = center - view * 0.5 / zoom
	_camera.force_update_scroll()
	_hud_root.modulate.a = 1.0 - smoothstep(0.0, 1.0, (t - 0.7) / 0.9)

	var flicker: float = 1.0
	for blink: float in [2.0, 2.2, 3.05, 3.3]:
		if t > blink and t < blink + 0.08:
			flicker = 0.45
	var feet: Vector2 = (_player.global_position + Vector2(0.0, 18.0) - center) * zoom + view * 0.5
	_material.set_shader_parameter("lights", 1.0 - smoothstep(0.0, 1.0, (t - 1.4) / 1.5))
	_material.set_shader_parameter("flicker", flicker)
	_material.set_shader_parameter("spot_center", (feet + Vector2(0.0, -24.0 * zoom)) / view)
	_material.set_shader_parameter("spot_radius", Vector2(84.0, 60.0) * zoom / view)
	_material.set_shader_parameter("door_dir", Vector2(_run_dir))
	_material.set_shader_parameter("door_light", smoothstep(0.0, 1.0, (t - 3.5) / 1.3))
	_cover.color.a = smoothstep(0.0, 1.0, (t - DARK_AT) / (ARENA_TIME - DARK_AT))
	_eyes.queue_redraw()


## Pale eyes in the dark behind him, one pair after another.
func _draw_eyes() -> void:
	var view: Vector2 = get_viewport_rect().size
	var away := -Vector2(_run_dir)
	var side := Vector2(-away.y, away.x)
	for i in range(3):
		var alpha: float = clampf((_time - 3.9 - i * 0.35) / 0.1, 0.0, 1.0)
		if alpha <= 0.0:
			continue
		var spread: Vector2 = [Vector2(0.36, -0.22), Vector2(0.30, 0.27), Vector2(0.44, 0.06)][i]
		var head: Vector2 = view * 0.5 + (away * spread.x + side * spread.y) * view
		for x: float in [-13.0, 13.0]:
			_eyes.draw_circle(head + Vector2(x, 0.0), 11.0, Color(0.75, 0.8, 0.5, 0.2 * alpha))
			_eyes.draw_circle(head + Vector2(x, 0.0), 4.6, Color(0.95, 0.95, 0.8, alpha))


func _start_video() -> void:
	_is_video = true
	_backdrop.show()
	_cover.color.a = 0.0
	_video.show()
	_video.play()
	_restore_arena()


func _restore_arena() -> void:
	_overlay_layer.hide()
	_stand_sprite.hide()
	_run_sprite.hide()
	_player.visual_sprite.show()
	_camera.zoom = Vector2.ONE
	_camera.position = Vector2.ZERO
	_hud_root.modulate.a = 1.0
	_player.set_physics_process(true)


## Goes to black, swaps in the Victory screen, then lifts the black away.
func _end(is_black_already: bool) -> void:
	if _is_done:
		return
	_is_done = true
	_skip_button.hide()
	if not is_black_already:
		_cover.mouse_filter = Control.MOUSE_FILTER_STOP
		var fade_out: Tween = create_tween().set_parallel(true)
		fade_out.tween_property(_cover, "color:a", 1.0, FADE_TIME)
		fade_out.tween_property(_video, "volume_db", -50.0, FADE_TIME)
		await fade_out.finished
	_cover.color.a = 1.0
	_video.stop()
	_video.hide()
	_backdrop.hide()
	_restore_arena()
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit()
	var fade_in: Tween = create_tween()
	fade_in.tween_property(_cover, "color:a", 0.0, REVEAL_TIME)
	fade_in.tween_callback(queue_free)
