class_name GoreLayer
extends Node2D
## Floor-level gore: scorch marks, blood pools, fallen bodies and the particle
## burst on a kill. main.gd adds it to the arena between the floor and the
## walls, so it can never cover walls, the exit portal, pickups, bombs or
## anything alive. Purely visual: nothing here has collision or a group.
## Art is from SpriteCook; asset IDs are in assets/sprites/gore/spritecook-assets.json.

const TEX_SPLAT: Texture2D = preload("res://assets/sprites/gore/blood_splat.png")
const TEX_DROPS: Texture2D = preload("res://assets/sprites/gore/blood_drops.png")
const TEX_GIBS: Texture2D = preload("res://assets/sprites/gore/gibs.png")
const TEX_SCORCH: Texture2D = preload("res://assets/sprites/gore/scorch.png")
const TEX_POOLS: Array[Texture2D] = [
	preload("res://assets/sprites/gore/blood_pool_1.png"),
	preload("res://assets/sprites/gore/blood_pool_2.png"),
	preload("res://assets/sprites/gore/blood_pool_3.png"),
]
const SPLAT_FRAMES: int = 6
const SPLAT_TIME: float = 0.36
## Slower on a boss hit, so the blood outlasts the blast that caused it.
const HIT_SPLAT_TIME: float = 0.75
const HIT_SPLAT_Z: int = 5
const DROP_FRAMES: int = 6
const GIB_FRAMES: int = 8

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

## Darkens pools so the body on top still stands out.
const POOL_TINT := Color(0.8, 0.75, 0.75, 0.92)
const SCORCH_TINT := Color(1.0, 1.0, 1.0, 0.75)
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


func _ready() -> void:
	# Draw order: scorch marks, then blood, then bodies, then particles.
	for root: Node2D in [_scorch_root, _pool_root, _corpse_root, _burst_root]:
		add_child(root)
	SettingsManager.settings_changed.connect(_on_settings_changed)


## Turning Gore Effects off from the pause menu wipes what is on the floor.
func _on_settings_changed() -> void:
	if not SettingsManager.gore_effects_enabled:
		_clear([_corpses, _pools, _bursts])


## Blood splat, flying droplets and chunks. size is 1.0 for a zombie, larger for bosses.
func burst(world_pos: Vector2, size: float = 1.0) -> void:
	if not SettingsManager.gore_effects_enabled:
		return
	var holder := Node2D.new()
	_burst_root.add_child(holder)
	holder.global_position = world_pos
	holder.z_index = AIRBORNE_Z

	_add_splat(holder, roundf(size), SPLAT_TIME)
	var drops: CPUParticles2D = _add_drops(holder, roundi(16.0 * size), 6.0 * size)

	var gibs: CPUParticles2D = _make_burst_particles(roundi(randi_range(4, 6) * size), TEX_GIBS, GIB_FRAMES)
	gibs.emission_sphere_radius = 4.0 * size
	gibs.direction = Vector2.UP
	gibs.spread = 75.0
	gibs.initial_velocity_min = 90.0
	gibs.initial_velocity_max = 170.0
	gibs.gravity = Vector2(0.0, 420.0)
	gibs.angle_max = 360.0
	gibs.angular_velocity_min = -540.0
	gibs.angular_velocity_max = 540.0
	holder.add_child(gibs)

	drops.emitting = true
	gibs.emitting = true

	# Freezing the particles mid-life leaves them lying where they landed.
	var tw: Tween = holder.create_tween()
	tw.tween_interval(0.5)
	tw.tween_callback(func() -> void:
		drops.speed_scale = 0.0
		gibs.speed_scale = 0.0
		holder.z_index = 0)
	tw.tween_interval(2.2)
	tw.tween_property(holder, "modulate:a", 0.0, 0.8)
	tw.tween_callback(holder.queue_free)
	_track(_bursts, holder, MAX_BURSTS)


## Blood from a boss that was hurt but not killed. The splat rides on the boss;
## the spray and the pool left behind grow as its health bar empties.
func boss_hit(boss: Boss, damage: int, health_ratio: float) -> void:
	if not SettingsManager.gore_effects_enabled:
		return
	var wound: float = 1.0 - clampf(health_ratio, 0.0, 1.0)
	var chest := Vector2(0.0, boss.visual_sprite.offset.y * 0.5)

	var rider := Node2D.new()
	rider.position = chest
	rider.z_index = HIT_SPLAT_Z
	boss.add_child(rider)
	var splat: Sprite2D = _add_splat(rider, 2.0 if damage >= 3 else 1.0, HIT_SPLAT_TIME)
	splat.tree_exited.connect(rider.queue_free)
	# _bursts lets clear_all and the Gore Effects toggle remove it too.
	_track(_bursts, rider, MAX_BURSTS)

	var holder := Node2D.new()
	_burst_root.add_child(holder)
	holder.global_position = boss.global_position + chest
	holder.z_index = HIT_SPLAT_Z
	var drops: CPUParticles2D = _add_drops(holder, roundi(lerpf(10.0, 30.0, wound)) + damage * 3, 14.0)
	drops.emitting = true
	var tw: Tween = holder.create_tween()
	tw.tween_interval(0.5)
	tw.tween_callback(func() -> void:
		drops.speed_scale = 0.0
		holder.z_index = 0)
	tw.tween_interval(2.2)
	tw.tween_property(holder, "modulate:a", 0.0, 0.8)
	tw.tween_callback(holder.queue_free)
	_track(_bursts, holder, MAX_BURSTS)

	_spawn_pool(boss.global_position, lerpf(0.5, 1.0, wound))


func _add_splat(parent: Node2D, splat_scale: float, time: float) -> Sprite2D:
	var splat := Sprite2D.new()
	splat.texture = TEX_SPLAT
	splat.hframes = SPLAT_FRAMES
	splat.rotation = (randi() % 4) * PI * 0.5
	splat.scale = Vector2.ONE * splat_scale
	parent.add_child(splat)
	var tw: Tween = splat.create_tween()
	tw.tween_property(splat, "frame", SPLAT_FRAMES - 1, time)
	tw.tween_callback(splat.queue_free)
	return splat


func _add_drops(parent: Node2D, amount: int, radius: float) -> CPUParticles2D:
	var drops: CPUParticles2D = _make_burst_particles(amount, TEX_DROPS, DROP_FRAMES)
	drops.emission_sphere_radius = radius
	drops.initial_velocity_min = 110.0
	drops.initial_velocity_max = 290.0
	drops.damping_min = 420.0
	drops.damping_max = 620.0
	parent.add_child(drops)
	return drops


## Leaves the sprite's current pose on the floor in a spreading pool of blood.
func drop_corpse(source: AnimatedSprite2D, size: float = 1.0) -> void:
	if not SettingsManager.gore_effects_enabled or source == null or source.sprite_frames == null:
		return
	var pos: Vector2 = source.get_parent().global_position
	_spawn_pool(pos)
	if size > 1.0:
		_spawn_pool(pos + Vector2(-22.0, 6.0))
		_spawn_pool(pos + Vector2(22.0, -4.0))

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
	_spawn_scorch(world_pos)
	if size > 1.0:
		# Bigger blasts get a ring of extra marks rather than one stretched sprite.
		for i in range(8):
			var angle: float = TAU * float(i) / 8.0 + randf_range(-0.25, 0.25)
			_spawn_scorch(world_pos + Vector2.from_angle(angle) * randf_range(20.0, 26.0) * size)


func _spawn_scorch(world_pos: Vector2) -> void:
	var mark: Sprite2D = _make_decal(_scorch_root, TEX_SCORCH, world_pos, SCORCH_TINT)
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


func _spawn_pool(world_pos: Vector2, size: float = 1.0) -> void:
	var pool: Sprite2D = _make_decal(_pool_root, TEX_POOLS.pick_random(), world_pos, POOL_TINT)
	pool.scale = Vector2.ONE * 0.3 * size
	var tw: Tween = pool.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(pool, "scale", Vector2.ONE * size, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_track(_pools, pool, MAX_POOLS)


## A floor sprite, randomly mirrored so repeats are harder to spot.
func _make_decal(parent: Node2D, texture: Texture2D, world_pos: Vector2, tint: Color) -> Sprite2D:
	var decal := Sprite2D.new()
	decal.texture = texture
	decal.flip_h = randf() < 0.5
	decal.flip_v = randf() < 0.5
	decal.modulate = tint
	parent.add_child(decal)
	decal.global_position = world_pos.round()
	return decal


## Each particle shows one random frame from a horizontal strip.
func _make_burst_particles(amount: int, strip: Texture2D, frames: int) -> CPUParticles2D:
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
	p.texture = strip
	var mat := CanvasItemMaterial.new()
	mat.particles_animation = true
	mat.particles_anim_h_frames = frames
	mat.particles_anim_v_frames = 1
	p.material = mat
	p.anim_offset_max = 1.0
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
