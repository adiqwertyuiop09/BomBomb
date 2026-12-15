class_name TitleDiorama
extends Node3D
## Animated 3D backdrop for the title screen.
##
## Rebuilds the arena in 3D from the real arena tiles, then runs an endless
## chase: the survivor laps the inner ring of the map dropping bombs while the
## zombies (and the Juggernaut) follow. Bricks get blown up and regrow, and
## random blasts go off in the background. Purely cosmetic: no physics, no
## GameState, nothing is saved.

const GRID_W: int = 17
const GRID_H: int = 11
const TILE_PX: int = 48
const PIXEL_SIZE: float = 1.0 / float(TILE_PX)  # 48 px == 1 world unit (1 tile)

const TEX_TILES: Texture2D = preload("res://assets/sprites/arena_tiles.png")
## Same 4-frame Classic bomb animation the game uses for placed bombs.
const TEX_BOMB: Texture2D = preload("res://assets/sprites/bomb_anim_classic.png")
const TEX_EXPL_CENTER: Texture2D = preload("res://assets/sprites/explosion_center.png")
const TEX_EXPL_BEAM: Texture2D = preload("res://assets/sprites/explosion_beam.png")
const TEX_EXPL_END: Texture2D = preload("res://assets/sprites/explosion_end.png")

const FRAMES_SHAMBLER: SpriteFrames = preload("res://resources/zombies/shambler_frames.tres")
const FRAMES_SPRINTER: SpriteFrames = preload("res://resources/zombies/sprinter_frames.tres")
const FRAMES_VOLATILE: SpriteFrames = preload("res://resources/zombies/volatile_frames.tres")
const FRAMES_BRUTE: SpriteFrames = preload("res://resources/zombies/riot_brute_frames.tres")
const FRAMES_JUGGERNAUT: SpriteFrames = preload("res://resources/bosses/juggernaut_frames.tres")

## Loop the chase runs around: odd rows/columns are always open corridors in
## the real arena layout, and this one sits in the middle of the shot.
const RING: Array[Vector2i] = [Vector2i(5, 5), Vector2i(11, 5), Vector2i(11, 7), Vector2i(5, 7)]
## Characters are drawn a bit larger than in-game so the chase reads at a distance.
const ACTOR_SCALE: float = 1.25

const LEAD_SPEED: float = 2.4          # tiles per second
const BOMB_INTERVAL: float = 3.2
const BOMB_FUSE: float = 2.0
const BLAST_RANGE: int = 2
const BRICK_REGROW_TIME: float = 7.0
const BRICK_FILL: float = 0.4
## Where the chase sits across the screen: 0.5 is dead centre, higher is
## further right. 0.66 centres it in the open area right of the menu column.
const CHASE_SCREEN_X: float = 0.66
## Camera-to-chase distance, used to work out how wide the view is there.
const CHASE_VIEW_DISTANCE: float = 10.7
const CAMERA_HEIGHT: float = 6.4
const CAMERA_BACK: float = 9.6
const CAMERA_LOOK_Z: float = 0.3

var _rng := RandomNumberGenerator.new()
var _time: float = 0.0
var _shake: float = 0.0

var _tile_tex: Array[Texture2D] = []    # 0 floor light, 1 floor dark, 2 border, 3 pillar, 4 brick
var _solid: Dictionary = {}             # Vector2i -> "wall" | "brick"
var _bricks: Dictionary = {}            # Vector2i -> MeshInstance3D
var _ring_cells: Dictionary = {}        # Vector2i -> true (kept clear for the chase)
var _path: PackedVector3Array = PackedVector3Array()
var _path_len: float = 0.0

var _lead_dist: float = 0.0
var _actors: Array[Dictionary] = []     # {sprite, shadow, gap, wobble, last_pos}
var _bomb_timer: float = 1.4
var _ambient_timer: float = 0.8

var _camera: Camera3D
var _brick_mesh: BoxMesh
var _brick_mat: StandardMaterial3D
var _shadow_tex: GradientTexture2D


func _ready() -> void:
	_rng.randomize()
	_slice_tiles()
	_build_environment()
	_build_arena()
	_build_path()
	_build_shadow_texture()
	_spawn_actors()
	_build_camera()
	if not GameState.skin_changed.is_connected(_on_skin_changed):
		GameState.skin_changed.connect(_on_skin_changed)


func _process(delta: float) -> void:
	_time += delta
	_update_chase(delta)
	_update_bombs(delta)
	_update_camera(delta)


# --- World -------------------------------------------------------------------

func _slice_tiles() -> void:
	var img: Image = TEX_TILES.get_image()
	if img.is_compressed():
		img.decompress()
	for i in range(5):
		var region: Image = img.get_region(Rect2i(i * TILE_PX, 0, TILE_PX, TILE_PX))
		_tile_tex.append(ImageTexture.create_from_image(region))


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#05070c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#6f86b8")
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 1.1
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color("#0b1020")
	env.fog_density = 0.035
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Cold moonlight from the upper left so walls read as solid blocks.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("#9fb4ff")
	moon.light_energy = 0.9
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	add_child(moon)

	# Warm rim from the far side, like fires burning out of frame.
	var rim := OmniLight3D.new()
	rim.light_color = Color("#ff7a3d")
	rim.light_energy = 2.2
	rim.omni_range = 14.0
	rim.position = Vector3(0.0, 3.0, -9.0)
	add_child(rim)


func _build_arena() -> void:
	# Floor: one plane carrying a baked checkerboard of the real floor tiles.
	var floor_img := Image.create(GRID_W * TILE_PX, GRID_H * TILE_PX, false, Image.FORMAT_RGBA8)
	var light_img: Image = _tile_tex[0].get_image()
	var dark_img: Image = _tile_tex[1].get_image()
	for y in range(GRID_H):
		for x in range(GRID_W):
			var src: Image = light_img if (x + y) % 2 == 0 else dark_img
			floor_img.blit_rect(src, Rect2i(0, 0, TILE_PX, TILE_PX), Vector2i(x * TILE_PX, y * TILE_PX))
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = ImageTexture.create_from_image(floor_img)
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	floor_mat.roughness = 0.95
	var plane := PlaneMesh.new()
	plane.size = Vector2(GRID_W, GRID_H)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = plane
	floor_node.material_override = floor_mat
	add_child(floor_node)

	# A dark skirt under the map so the edges don't float in the void.
	var skirt := MeshInstance3D.new()
	var skirt_mesh := BoxMesh.new()
	skirt_mesh.size = Vector3(GRID_W + 0.6, 1.4, GRID_H + 0.6)
	skirt.mesh = skirt_mesh
	var skirt_mat := StandardMaterial3D.new()
	skirt_mat.albedo_color = Color("#0d121b")
	skirt.material_override = skirt_mat
	skirt.position = Vector3(0.0, -0.71, 0.0)
	add_child(skirt)

	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3.ONE
	var border_mat := _make_block_material(_tile_tex[2])
	var pillar_mat := _make_block_material(_tile_tex[3])
	_brick_mesh = wall_mesh
	_brick_mat = _make_block_material(_tile_tex[4])

	for cell in _ring_cell_list():
		_ring_cells[cell] = true

	for y in range(GRID_H):
		for x in range(GRID_W):
			var cell := Vector2i(x, y)
			if x == 0 or y == 0 or x == GRID_W - 1 or y == GRID_H - 1:
				_add_block(cell, wall_mesh, border_mat)
				_solid[cell] = "wall"
			elif x % 2 == 0 and y % 2 == 0:
				_add_block(cell, wall_mesh, pillar_mat)
				_solid[cell] = "wall"
			elif not _ring_cells.has(cell) and _rng.randf() < BRICK_FILL:
				_spawn_brick(cell, false)


func _make_block_material(tex: Texture2D) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.85
	# BoxMesh packs its 6 faces into a 3x2 UV grid; this repeats the tile once per face.
	mat.uv1_scale = Vector3(3.0, 2.0, 1.0)
	return mat


func _add_block(cell: Vector2i, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var block := MeshInstance3D.new()
	block.mesh = mesh
	block.material_override = mat
	block.position = cell_to_world(cell) + Vector3(0.0, 0.5, 0.0)
	add_child(block)
	return block


func _spawn_brick(cell: Vector2i, animate: bool) -> void:
	var block := _add_block(cell, _brick_mesh, _brick_mat)
	_bricks[cell] = block
	_solid[cell] = "brick"
	if animate:
		block.scale = Vector3(1.0, 0.01, 1.0)
		block.position.y = 0.0
		var tw := block.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(block, "scale", Vector3.ONE, 0.45)
		tw.tween_property(block, "position:y", 0.5, 0.45)


func _destroy_brick(cell: Vector2i) -> void:
	var block: MeshInstance3D = _bricks.get(cell)
	if block == null:
		return
	_bricks.erase(cell)
	_solid.erase(cell)
	var tw := block.create_tween().set_parallel(true)
	tw.tween_property(block, "scale", Vector3(1.25, 0.05, 1.25), 0.22)
	tw.tween_property(block, "position:y", 0.02, 0.22)
	tw.chain().tween_callback(block.queue_free)
	get_tree().create_timer(BRICK_REGROW_TIME + _rng.randf() * 3.0).timeout.connect(_regrow_brick.bind(cell))


func _regrow_brick(cell: Vector2i) -> void:
	if is_inside_tree() and not _solid.has(cell):
		_spawn_brick(cell, true)


static func _ring_cell_list() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for i in range(RING.size()):
		var a: Vector2i = RING[i]
		var b: Vector2i = RING[(i + 1) % RING.size()]
		var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
		var c := a
		while c != b:
			cells.append(c)
			c += step
	return cells


static func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(float(cell.x) - float(GRID_W - 1) * 0.5, 0.0, float(cell.y) - float(GRID_H - 1) * 0.5)


# --- Chase -------------------------------------------------------------------

func _build_path() -> void:
	for cell in RING:
		_path.append(cell_to_world(cell))
	for i in range(_path.size()):
		_path_len += _path[i].distance_to(_path[(i + 1) % _path.size()])


func _point_on_path(dist: float) -> Vector3:
	var d: float = fposmod(dist, _path_len)
	for i in range(_path.size()):
		var a: Vector3 = _path[i]
		var b: Vector3 = _path[(i + 1) % _path.size()]
		var seg: float = a.distance_to(b)
		if d <= seg:
			return a.lerp(b, d / seg)
		d -= seg
	return _path[0]


func _build_shadow_texture() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.0, 0.0, 0.0, 0.55))
	grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	_shadow_tex = GradientTexture2D.new()
	_shadow_tex.gradient = grad
	_shadow_tex.fill = GradientTexture2D.FILL_RADIAL
	_shadow_tex.fill_from = Vector2(0.5, 0.5)
	_shadow_tex.fill_to = Vector2(1.0, 0.5)
	_shadow_tex.width = 64
	_shadow_tex.height = 64


func _spawn_actors() -> void:
	# gap = how far behind the survivor (in tiles) each pursuer runs.
	_add_actor(SkinCatalog.get_sprite_frames(GameState.equipped_skin), 0.0, 0.0)
	_add_actor(FRAMES_SPRINTER, 1.5, 0.35)
	_add_actor(FRAMES_SHAMBLER, 2.7, 0.15)
	_add_actor(FRAMES_VOLATILE, 3.8, 0.2)
	_add_actor(FRAMES_BRUTE, 5.0, 0.1)
	_add_actor(FRAMES_JUGGERNAUT, 6.6, 0.05)
	_lead_dist = 5.5  # start near the end of the far row so everyone is on screen


func preview_skin(skin_id: String) -> void:
	_apply_survivor_skin(skin_id)


func _on_skin_changed(skin_id: String) -> void:
	_apply_survivor_skin(skin_id)


func _apply_survivor_skin(skin_id: String) -> void:
	if _actors.is_empty():
		return
	var sprite := _actors[0].get("sprite") as AnimatedSprite3D
	if sprite == null or not is_instance_valid(sprite):
		return
	var frames: SpriteFrames = SkinCatalog.get_sprite_frames(skin_id)
	var prev_anim: StringName = sprite.animation
	var prev_frame: int = sprite.frame
	var prev_progress: float = sprite.frame_progress
	sprite.sprite_frames = frames
	var frame_tex: Texture2D = frames.get_frame_texture(&"idle", 0)
	var frame_h: float = float(frame_tex.get_height()) if frame_tex != null else 64.0
	sprite.offset = Vector2(0.0, frame_h * 0.5)
	var target_anim: StringName = prev_anim if frames.has_animation(prev_anim) else &"idle"
	sprite.play(target_anim)
	if prev_anim == target_anim and prev_frame < frames.get_frame_count(target_anim):
		sprite.set_frame_and_progress(prev_frame, prev_progress)


func _add_actor(frames: SpriteFrames, gap: float, wobble: float) -> void:
	var sprite := AnimatedSprite3D.new()
	sprite.sprite_frames = frames
	sprite.pixel_size = PIXEL_SIZE * ACTOR_SCALE
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var frame_tex: Texture2D = frames.get_frame_texture(&"idle", 0)
	var frame_h: float = float(frame_tex.get_height()) if frame_tex != null else 64.0
	sprite.offset = Vector2(0.0, frame_h * 0.5)  # feet on the floor
	sprite.play(&"idle")
	add_child(sprite)

	var shadow := Sprite3D.new()
	shadow.texture = _shadow_tex
	shadow.axis = Vector3.AXIS_Y
	shadow.pixel_size = 0.95 / 64.0
	shadow.position.y = 0.01
	add_child(shadow)

	_actors.append({"sprite": sprite, "shadow": shadow, "gap": gap, "wobble": wobble, "last_pos": Vector3.ZERO, "seeded": false})


func _update_chase(delta: float) -> void:
	_lead_dist += LEAD_SPEED * delta
	for i in range(_actors.size()):
		var a: Dictionary = _actors[i]
		var sprite: AnimatedSprite3D = a["sprite"]
		# Pursuers surge and lag a little so the pack feels alive, never overlapping.
		var surge: float = sin(_time * (1.3 + 0.37 * float(i)) + float(i)) * float(a["wobble"])
		var pos: Vector3 = _point_on_path(_lead_dist - float(a["gap"]) + surge)
		sprite.position = pos
		(a["shadow"] as Sprite3D).position = Vector3(pos.x, 0.01, pos.z)

		var last: Vector3 = a["last_pos"]
		a["last_pos"] = pos
		if not a["seeded"]:
			a["seeded"] = true
			continue
		var move: Vector3 = pos - last
		var anim: StringName = &"idle"
		if move.length_squared() > 0.000001:
			# Camera looks down -Z: +X is screen-right, +Z is toward the viewer.
			if absf(move.x) >= absf(move.z):
				anim = &"run_right" if move.x > 0.0 else &"run_left"
			else:
				anim = &"run_down" if move.z > 0.0 else &"run_up"
		if sprite.animation != anim:
			sprite.play(anim)


# --- Bombs & explosions ------------------------------------------------------

func _update_bombs(delta: float) -> void:
	_bomb_timer -= delta
	if _bomb_timer <= 0.0:
		_bomb_timer = BOMB_INTERVAL + _rng.randf_range(-0.6, 0.6)
		_drop_bomb()

	_ambient_timer -= delta
	if _ambient_timer <= 0.0:
		_ambient_timer = _rng.randf_range(0.9, 2.2)
		_background_blast()


func _drop_bomb() -> void:
	var lead_pos: Vector3 = _point_on_path(_lead_dist)
	var cell := Vector2i(roundi(lead_pos.x + float(GRID_W - 1) * 0.5), roundi(lead_pos.z + float(GRID_H - 1) * 0.5))
	var bomb := Sprite3D.new()
	bomb.texture = TEX_BOMB
	bomb.hframes = 4
	bomb.pixel_size = PIXEL_SIZE * 0.8
	bomb.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	bomb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	bomb.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	# Body sits off-centre in the frame (spark to the upper right): shift it so
	# the bomb body is centred on the tile and rests on the floor.
	bomb.offset = Vector2(11.0, 39.0)
	bomb.position = cell_to_world(cell)
	add_child(bomb)
	var pulse := bomb.create_tween().set_loops()
	pulse.tween_property(bomb, "scale", Vector3(1.12, 0.9, 1.0), 0.18)
	pulse.tween_property(bomb, "scale", Vector3.ONE, 0.18)
	var fuse := bomb.create_tween().set_loops()
	fuse.tween_method(func(t: float) -> void: bomb.frame = int(t) % 4, 0.0, 4.0, 0.5)
	get_tree().create_timer(BOMB_FUSE).timeout.connect(_detonate.bind(bomb, cell))


func _detonate(bomb: Sprite3D, cell: Vector2i) -> void:
	if is_instance_valid(bomb):
		bomb.queue_free()
	if not is_inside_tree():
		return
	_explode_cross(cell, BLAST_RANGE, true)


func _background_blast() -> void:
	# Prefer blowing up a brick off the chase route; otherwise any open interior cell.
	var candidates: Array = _bricks.keys()
	var cell: Vector2i
	if not candidates.is_empty() and _rng.randf() < 0.7:
		cell = candidates[_rng.randi_range(0, candidates.size() - 1)]
	else:
		cell = Vector2i(_rng.randi_range(1, GRID_W - 2), _rng.randi_range(1, GRID_H - 2))
		if _solid.get(cell, "") == "wall":
			return
	_explode_cross(cell, _rng.randi_range(1, 2), false)


func _explode_cross(origin: Vector2i, blast_range: int, big: bool) -> void:
	if _solid.get(origin, "") == "brick":
		_destroy_brick(origin)
	_spawn_flame(origin, TEX_EXPL_CENTER, 0.0, true)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		for step in range(1, blast_range + 1):
			var c: Vector2i = origin + dir * step
			var kind: String = _solid.get(c, "")
			if kind == "wall":
				break
			var tex: Texture2D = TEX_EXPL_END if step == blast_range or kind == "brick" else TEX_EXPL_BEAM
			_spawn_flame(c, tex, _dir_angle(dir), false)
			if kind == "brick":
				_destroy_brick(c)
				break

	var flash := OmniLight3D.new()
	flash.light_color = Color("#ffb347")
	flash.light_energy = 7.0 if big else 4.5
	flash.omni_range = 5.0 if big else 3.5
	flash.position = cell_to_world(origin) + Vector3(0.0, 0.9, 0.0)
	add_child(flash)
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_callback(flash.queue_free)

	_shake = maxf(_shake, 0.22 if big else 0.1)


func _dir_angle(dir: Vector2i) -> float:
	# Explosion art points right; rotate it to face along the blast.
	if dir == Vector2i.LEFT:
		return PI
	if dir == Vector2i.UP:
		return PI * 0.5
	if dir == Vector2i.DOWN:
		return -PI * 0.5
	return 0.0


func _spawn_flame(cell: Vector2i, tex: Texture2D, angle: float, upright_burst: bool) -> void:
	# Flat flame on the floor, matching the in-game top-down explosion.
	var flat := Sprite3D.new()
	flat.texture = tex
	flat.axis = Vector3.AXIS_Y
	flat.pixel_size = PIXEL_SIZE
	flat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	flat.modulate = Color(1.5, 1.3, 1.05, 1.0)  # slightly HDR so the glow pass blooms it
	flat.position = cell_to_world(cell) + Vector3(0.0, 0.03, 0.0)
	flat.rotation.y = angle
	add_child(flat)
	_fade_and_free(flat, 0.55, 1.0)

	# Plus a standing fireball at the centre so the blast has height in 3D.
	if upright_burst:
		var burst := Sprite3D.new()
		burst.texture = tex
		burst.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		burst.pixel_size = PIXEL_SIZE * 1.1
		burst.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		burst.modulate = Color(1.35, 1.15, 0.9, 1.0)
		burst.position = cell_to_world(cell) + Vector3(0.0, 0.55, 0.0)
		burst.scale = Vector3.ONE * 0.4
		add_child(burst)
		var grow := burst.create_tween()
		grow.tween_property(burst, "scale", Vector3.ONE, 0.18).set_ease(Tween.EASE_OUT)
		_fade_and_free(burst, 0.45, 1.1)


func _fade_and_free(node: Sprite3D, duration: float, end_scale: float) -> void:
	var tw := node.create_tween().set_parallel(true)
	tw.tween_property(node, "modulate:a", 0.0, duration).set_delay(duration * 0.35)
	tw.tween_property(node, "scale", Vector3.ONE * end_scale, duration)
	tw.chain().tween_callback(node.queue_free)


# --- Camera ------------------------------------------------------------------

func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.current = true
	add_child(_camera)


## Pans the camera sideways so the chase lands at CHASE_SCREEN_X on any
## aspect ratio (a 4:3 window sees less of the sides than 21:9).
func _camera_pan_x() -> float:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = view.x / maxf(view.y, 1.0)
	var half_width: float = CHASE_VIEW_DISTANCE * tan(deg_to_rad(_camera.fov * 0.5)) * aspect
	return -(CHASE_SCREEN_X - 0.5) * 2.0 * half_width


func _update_camera(delta: float) -> void:
	var pan: float = _camera_pan_x()
	var base := Transform3D(Basis(), Vector3(pan, CAMERA_HEIGHT, CAMERA_BACK)).looking_at(
		Vector3(pan, 0.0, CAMERA_LOOK_Z), Vector3.UP)

	# Slow orbit sway around the arena centre: enough to sell the 3D, small
	# enough that screen-left/right still match the sprites' run directions.
	var yaw: float = deg_to_rad(sin(_time * 0.16) * 9.0)
	var bob: float = sin(_time * 0.35) * 0.35
	var t: Transform3D = base
	t.origin.y += bob
	t = Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * t

	_shake = maxf(0.0, _shake - delta * 0.9)
	# Respect the player's Screen shake setting (Settings > Display).
	if _shake > 0.0 and SettingsManager.screen_shake_enabled:
		t.origin += Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), 0.0) * _shake * 0.35
	_camera.transform = t
