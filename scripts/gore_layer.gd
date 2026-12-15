class_name GoreLayer
extends Node2D
## Floor-level gore: scorch marks, blood pools, fallen bodies and the particle
## burst on a kill. main.gd adds it to the arena between the floor and the
## walls, so it can never cover walls, the exit portal, pickups, bombs or
## anything alive. Purely visual: nothing here has collision or a group.

const MAX_CORPSES: int = 18
const MAX_POOLS: int = 35
const MAX_SCORCHES: int = 30
const MAX_BURSTS: int = 24

const CORPSE_TINT := Color(0.52, 0.22, 0.22, 1.0)
const CORPSE_HOLD: float = 4.0
const CORPSE_FADE: float = 0.8
const EARLY_FADE: float = 0.25
const SCORCH_HOLD: float = 6.0
const SCORCH_FADE: float = 4.0

const MIST_COLORS: Array[Color] = [Color("#8a0303"), Color("#b81414"), Color("#4a0000")]
const GIB_COLORS: Array[Color] = [Color("#d9ccaa"), Color("#a83232"), Color("#6e1414"), Color("#c9b78f")]
const POOL_COLORS: Array[Color] = [Color("#4a0000"), Color("#5c0505"), Color("#3a0000"), Color("#6b0808")]
const SCORCH_COLOR := Color(0.03, 0.025, 0.03, 0.34)
## Particles fly above the action, then drop to floor level once they land.
const AIRBORNE_Z: int = 4

var _corpses: Array[Node2D] = []
var _pools: Array[Node2D] = []
var _scorches: Array[Node2D] = []
var _bursts: Array[Node2D] = []
var _scorch_root := Node2D.new()
var _pool_root := Node2D.new()
var _corpse_root := Node2D.new()
var _burst_root := Node2D.new()
var _gib_texture: ImageTexture = null


func _ready() -> void:
	# Draw order: scorch marks, then blood, then bodies, then particles.
	for root: Node2D in [_scorch_root, _pool_root, _corpse_root, _burst_root]:
		add_child(root)
	_gib_texture = _make_gib_texture()
	SettingsManager.settings_changed.connect(_on_settings_changed)


## Turning Gore Effects off from the pause menu wipes what is on the floor.
func _on_settings_changed() -> void:
	if not SettingsManager.gore_effects_enabled:
		_clear([_corpses, _pools, _bursts])


## Blood mist and flying chunks. size is 1.0 for a zombie, larger for bosses.
func burst(world_pos: Vector2, size: float = 1.0) -> void:
	if not SettingsManager.gore_effects_enabled:
		return
	var holder := Node2D.new()
	_burst_root.add_child(holder)
	holder.global_position = world_pos
	holder.z_index = AIRBORNE_Z

	var mist: CPUParticles2D = _make_burst_particles(roundi(34.0 * size), MIST_COLORS)
	mist.emission_sphere_radius = 6.0 * size
	mist.initial_velocity_min = 90.0
	mist.initial_velocity_max = 270.0 * size
	mist.damping_min = 420.0
	mist.damping_max = 620.0
	mist.scale_amount_min = 2.0
	mist.scale_amount_max = 4.0
	holder.add_child(mist)

	var gibs: CPUParticles2D = _make_burst_particles(roundi(randi_range(4, 6) * size), GIB_COLORS)
	gibs.texture = _gib_texture
	gibs.emission_sphere_radius = 4.0 * size
	gibs.direction = Vector2.UP
	gibs.spread = 75.0
	gibs.initial_velocity_min = 90.0
	gibs.initial_velocity_max = 170.0
	gibs.gravity = Vector2(0.0, 420.0)
	gibs.angle_max = 360.0
	gibs.angular_velocity_min = -540.0
	gibs.angular_velocity_max = 540.0
	gibs.scale_amount_min = 1.0
	gibs.scale_amount_max = 1.5
	holder.add_child(gibs)

	mist.emitting = true
	gibs.emitting = true

	# Freezing the particles mid-life leaves them lying where they landed.
	var tw: Tween = holder.create_tween()
	tw.tween_interval(0.5)
	tw.tween_callback(func() -> void:
		mist.speed_scale = 0.0
		gibs.speed_scale = 0.0
		holder.z_index = 0)
	tw.tween_interval(2.2)
	tw.tween_property(holder, "modulate:a", 0.0, 0.8)
	tw.tween_callback(holder.queue_free)
	_track(_bursts, holder, MAX_BURSTS)


## Leaves the sprite's current pose on the floor in a spreading pool of blood.
func drop_corpse(source: AnimatedSprite2D, size: float = 1.0) -> void:
	if not SettingsManager.gore_effects_enabled or source == null or source.sprite_frames == null:
		return
	var pos: Vector2 = source.get_parent().global_position
	_spawn_pool(pos, size)

	var corpse := Sprite2D.new()
	corpse.texture = source.sprite_frames.get_frame_texture(source.animation, source.frame)
	corpse.flip_h = source.flip_h
	corpse.modulate = CORPSE_TINT
	# Squashed across its width, so the body looks flat once it is on its side.
	corpse.scale = Vector2(0.8, 1.0)
	_corpse_root.add_child(corpse)
	corpse.global_position = pos

	var fall: Tween = corpse.create_tween()
	# The final boss dies as the Victory screen pauses the game; still fall over.
	fall.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fall.tween_property(corpse, "rotation_degrees", 90.0 if randf() < 0.5 else -90.0, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	var life: Tween = corpse.create_tween()
	life.tween_interval(CORPSE_HOLD)
	life.tween_property(corpse, "modulate:a", 0.0, CORPSE_FADE)
	life.tween_callback(corpse.queue_free)
	_track(_corpses, corpse, MAX_CORPSES)


## Not gore, so it ignores the Gore Effects setting.
func add_scorch(world_pos: Vector2, size: float = 1.0) -> void:
	var mark: Node2D = _make_blotch(_scorch_root, world_pos, 9, 15.0 * size, 18.0 * size, [SCORCH_COLOR])
	var tw: Tween = mark.create_tween()
	tw.tween_interval(SCORCH_HOLD)
	tw.tween_property(mark, "modulate:a", 0.0, SCORCH_FADE)
	tw.tween_callback(mark.queue_free)
	_track(_scorches, mark, MAX_SCORCHES)


func clear_all() -> void:
	_clear([_corpses, _pools, _scorches, _bursts])


func _clear(lists: Array) -> void:
	for list: Array[Node2D] in lists:
		for node in list:
			if is_instance_valid(node):
				node.queue_free()
		list.clear()


func _spawn_pool(world_pos: Vector2, size: float) -> void:
	var pool: Node2D = _make_blotch(_pool_root, world_pos, randi_range(4, 5), 15.0 * size, 22.0 * size, POOL_COLORS)
	pool.modulate.a = 0.88
	pool.scale = Vector2(0.3, 0.3)
	var tw: Tween = pool.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(pool, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_track(_pools, pool, MAX_POOLS)


## An irregular patch made of overlapping rectangles snapped to 2 px.
func _make_blotch(parent: Node2D, world_pos: Vector2, count: int, spread: float, rect_size: float, colors: Array) -> Node2D:
	var blotch := Node2D.new()
	parent.add_child(blotch)
	blotch.global_position = world_pos
	for i in range(count):
		var rect := ColorRect.new()
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.color = colors[randi() % colors.size()]
		rect.size = Vector2(
			snappedf(rect_size * randf_range(0.5, 1.5), 2.0),
			snappedf(rect_size * randf_range(0.3, 1.0), 2.0)
		)
		# The first rectangle sits in the middle so the rest always overlap it.
		var offset := Vector2.ZERO if i == 0 else Vector2(randf_range(-spread, spread), randf_range(-spread, spread) * 0.75)
		rect.position = (offset - rect.size * 0.5).snappedf(2.0)
		blotch.add_child(rect)
	return blotch


func _make_burst_particles(amount: int, colors: Array[Color]) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(1, amount)
	p.lifetime = 1.0
	p.local_coords = true
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	# Hard colour steps: each particle picks one exact shade.
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets := PackedFloat32Array()
	for i in range(colors.size()):
		offsets.append(float(i) / float(colors.size()))
	ramp.offsets = offsets
	ramp.colors = PackedColorArray(colors)
	p.color_initial_ramp = ramp
	return p


## Adds a node to a capped list, fading out the oldest once it is over the cap.
func _track(list: Array[Node2D], node: Node2D, cap: int) -> void:
	list.append(node)
	node.tree_exiting.connect(func() -> void: list.erase(node))
	while list.size() > cap:
		var oldest: Node2D = list.pop_front()
		var tw: Tween = oldest.create_tween()
		tw.tween_property(oldest, "modulate:a", 0.0, EARLY_FADE)
		tw.tween_callback(oldest.queue_free)


static func _make_gib_texture() -> ImageTexture:
	# 6x4 chunk: lit top edge, shaded underside, chipped corners.
	var img := Image.create(6, 4, false, Image.FORMAT_RGBA8)
	for y in range(4):
		for x in range(6):
			var is_corner: bool = (x == 0 and y == 0) or (x == 5 and y == 3) or (x == 5 and y == 0)
			var shade: float = 1.0 if y < 2 else 0.6
			img.set_pixel(x, y, Color(shade, shade, shade, 0.0 if is_corner else 1.0))
	return ImageTexture.create_from_image(img)


## Lethal hit: flat white, then crimson, 0.08 s in total, then on_done.
## Runs even while paused so a boss killed by the winning blow still finishes.
static func flash_dead(sprite: CanvasItem, on_done: Callable) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/death_flash.gdshader")
	mat.set_shader_parameter("flash_color", Color.WHITE)
	sprite.material = mat
	sprite.modulate = Color.WHITE
	var tw: Tween = sprite.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(0.04)
	tw.tween_callback(mat.set_shader_parameter.bind("flash_color", Color("#b81414")))
	tw.tween_interval(0.04)
	tw.tween_callback(on_done)
