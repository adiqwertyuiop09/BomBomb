class_name Explosion
extends Area2D

## Fireball animation (SpriteCook): 6 frames side by side. The first 4 are live
## fire and cover the damage window; the last 2 are dying embers.
const FIRE_FRAMES: int = 6
const TEX_FIRE: Texture2D = preload("res://assets/sprites/explosion_fire.png")
const TEX_FIRE_ARM: Texture2D = preload("res://assets/sprites/explosion_fire_arm.png")
const TEX_FROST: Texture2D = preload("res://assets/sprites/explosion_fire_frost.png")
const TEX_FROST_ARM: Texture2D = preload("res://assets/sprites/explosion_fire_arm_frost.png")
const TEX_BOSS: Texture2D = preload("res://assets/sprites/explosion_fire_boss.png")
const TEX_BOSS_ARM: Texture2D = preload("res://assets/sprites/explosion_fire_arm_boss.png")
const NAPALM_FIRE_SCENE: PackedScene = preload("res://scenes/entities/napalm_fire.tscn")

const HITBOX_SIZE := Vector2(38.0, 38.0)
const NUKE_HITBOX_SIZE := Vector2(44.0, 44.0)

@export var duration: float = 0.42
@export var active_damage_duration: float = 0.30

var bomb_type: int = GameState.BombType.CLASSIC
var _is_tactical_nuke: bool = false
var _suppress_ultimate_gain: bool = false
var _player_immune: bool = false
var _enemies_immune: bool = false
var _damage_amount: int = 1
var _elapsed: float = 0.0
var _base_tint := Color.WHITE
var _hit_ids: Dictionary = {}
var _tex_center: Texture2D = TEX_FIRE
var _tex_arm: Texture2D = TEX_FIRE_ARM
var _fire_sprites: Array[Sprite2D] = []

@onready var visuals_root: Node2D = $Visuals


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func execute_blast(
	origin_cell: Vector2i,
	blast_range: int,
	arena: Arena,
	planted_bombs: Dictionary,
	bomb_type_id: int = GameState.BombType.CLASSIC,
	entities_container: Node = null,
	suppress_ult_gain: bool = false
) -> void:
	if arena == null:
		return

	if not arena.is_cell_in_bounds(origin_cell) or arena.is_cell_indestructible(origin_cell):
		origin_cell = arena.get_nearest_walkable_cell(arena.grid_to_world(origin_cell))

	bomb_type = bomb_type_id
	_is_tactical_nuke = false
	_suppress_ultimate_gain = suppress_ult_gain
	_player_immune = false
	_enemies_immune = false
	_damage_amount = 1
	_hit_ids.clear()
	_base_tint = _tint_for_bomb_type(bomb_type)
	if bomb_type == GameState.BombType.FROST:
		_tex_center = TEX_FROST
		_tex_arm = TEX_FROST_ARM

	global_position = arena.grid_to_world(origin_cell)
	SfxManager.play("explosion")
	_add_flame_segment(Vector2.ZERO, Vector2i.ZERO, true, HITBOX_SIZE)

	var napalm_cells: Array[Vector2i] = []
	if bomb_type == GameState.BombType.NAPALM:
		napalm_cells.append(origin_cell)

	var pierces_bricks: bool = (bomb_type == GameState.BombType.SPIKE)

	var dirs: Array[Vector2i] = [
		Vector2i.RIGHT,
		Vector2i.DOWN,
		Vector2i.LEFT,
		Vector2i.UP,
	]

	var range_clamped: int = maxi(1, blast_range)
	for dir in dirs:

		for step in range(1, range_clamped + 1):
			var cell: Vector2i = origin_cell + dir * step
			if not arena.is_cell_in_bounds(cell) or arena.is_cell_indestructible(cell):
				break

			var local_offset := Vector2(
				float(dir.x * step * Arena.TILE_SIZE),
				float(dir.y * step * Arena.TILE_SIZE)
			)

			if arena.is_cell_destructible(cell):
				var prev_suppress: bool = GameState.suppress_ultimate_gain
				if _suppress_ultimate_gain:
					GameState.suppress_ultimate_gain = true
				arena.destroy_brick_at(cell)
				if _suppress_ultimate_gain:
					GameState.suppress_ultimate_gain = prev_suppress
				if not pierces_bricks:
					_add_flame_segment(local_offset, dir, false, HITBOX_SIZE)
					if bomb_type == GameState.BombType.NAPALM:
						napalm_cells.append(cell)
					break

			if planted_bombs.has(cell):
				var other_bomb := planted_bombs[cell] as Bomb
				if other_bomb != null and is_instance_valid(other_bomb):
					if _suppress_ultimate_gain:
						other_bomb.set_meta("suppress_ultimate_gain", true)
					other_bomb.trigger_chain_detonation()

			_add_flame_segment(local_offset, dir, true, HITBOX_SIZE)
			if bomb_type == GameState.BombType.NAPALM:
				napalm_cells.append(cell)

	if bomb_type == GameState.BombType.NAPALM and NAPALM_FIRE_SCENE != null:
		var host: Node = entities_container if entities_container != null else get_parent()
		if host != null:
			for fire_cell in napalm_cells:
				var fire := NAPALM_FIRE_SCENE.instantiate() as NapalmFire
				if fire != null:
					host.add_child(fire)
					fire.global_position = arena.grid_to_world(fire_cell)


func execute_boss_shockwave(origin_cell: Vector2i, blast_range: int, arena: Arena, planted_bombs: Dictionary) -> void:
	if arena == null:
		return

	if not arena.is_cell_in_bounds(origin_cell) or arena.is_cell_indestructible(origin_cell):
		origin_cell = arena.get_nearest_walkable_cell(arena.grid_to_world(origin_cell))

	_is_tactical_nuke = false
	_suppress_ultimate_gain = false
	_player_immune = false
	_enemies_immune = true
	_damage_amount = 1
	_hit_ids.clear()
	_base_tint = Color.WHITE
	_tex_center = TEX_BOSS
	_tex_arm = TEX_BOSS_ARM

	global_position = arena.grid_to_world(origin_cell)
	SfxManager.play("explosion", -1.5, 0.85)
	_add_flame_segment(Vector2.ZERO, Vector2i.ZERO, true, HITBOX_SIZE)

	var dirs: Array[Vector2i] = [
		Vector2i.RIGHT,
		Vector2i.DOWN,
		Vector2i.LEFT,
		Vector2i.UP,
	]

	var range_clamped: int = maxi(1, blast_range)
	for dir in dirs:

		for step in range(1, range_clamped + 1):
			var cell: Vector2i = origin_cell + dir * step
			if not arena.is_cell_in_bounds(cell) or arena.is_cell_indestructible(cell):
				break

			var local_offset := Vector2(
				float(dir.x * step * Arena.TILE_SIZE),
				float(dir.y * step * Arena.TILE_SIZE)
			)

			if arena.is_cell_destructible(cell):
				arena.destroy_brick_at(cell)
				_add_flame_segment(local_offset, dir, false, HITBOX_SIZE)
				break

			if planted_bombs.has(cell):
				var other_bomb := planted_bombs[cell] as Bomb
				if other_bomb != null and is_instance_valid(other_bomb):
					other_bomb.trigger_chain_detonation()

			_add_flame_segment(local_offset, dir, true, HITBOX_SIZE)


func execute_tactical_nuke(origin_cell: Vector2i, arena: Arena, planted_bombs: Dictionary) -> void:
	if arena == null:
		return

	_is_tactical_nuke = true
	_suppress_ultimate_gain = true
	_player_immune = true
	_enemies_immune = false
	_damage_amount = 3
	_hit_ids.clear()
	duration = 0.55
	active_damage_duration = 0.38
	_base_tint = Color(1.25, 1.18, 0.85, 1.0)

	global_position = arena.grid_to_world(origin_cell)
	SfxManager.play("nuke")

	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var cell := origin_cell + Vector2i(dx, dy)
			if not arena.is_cell_in_bounds(cell) or arena.is_outer_border_cell(cell):
				continue

			if arena.is_cell_destructible(cell):
				var prev_suppress: bool = GameState.suppress_ultimate_gain
				GameState.suppress_ultimate_gain = true
				arena.destroy_brick_at(cell)
				GameState.suppress_ultimate_gain = prev_suppress

			if planted_bombs.has(cell):
				var other_bomb := planted_bombs[cell] as Bomb
				if other_bomb != null and is_instance_valid(other_bomb):
					other_bomb.set_meta("suppress_ultimate_gain", true)
					other_bomb.trigger_chain_detonation()

			if arena.is_cell_indestructible(cell):
				continue

			var local_offset := Vector2(
				float(dx * Arena.TILE_SIZE),
				float(dy * Arena.TILE_SIZE)
			)
			_add_flame_segment(local_offset, Vector2i.ZERO, true, NUKE_HITBOX_SIZE)


func _physics_process(_delta: float) -> void:
	if _elapsed <= active_damage_duration:
		for body in get_overlapping_bodies():
			_damage_body_if_applicable(body)


func _process(delta: float) -> void:
	_elapsed += delta
	var fire_frame: int = mini(int(_elapsed / duration * FIRE_FRAMES), FIRE_FRAMES - 1)
	for spr in _fire_sprites:
		spr.frame = fire_frame
	if visuals_root != null:
		if _is_tactical_nuke and SettingsManager.screen_shake_enabled and _elapsed < 0.25:
			visuals_root.position = Vector2(sin(_elapsed * 90.0) * 1.5, cos(_elapsed * 75.0) * 1.5)
		else:
			visuals_root.position = Vector2.ZERO
		if _elapsed < 0.07:
			var t_in: float = _elapsed / 0.07
			var s: float = lerpf(0.78, 1.0, t_in)
			visuals_root.scale = Vector2(s, s)
			visuals_root.modulate = _base_tint
		elif _elapsed < duration * 0.8:
			visuals_root.scale = Vector2.ONE
			var flicker: float = 0.9 + 0.1 * sin(_elapsed * 55.0)
			visuals_root.modulate = Color(
				_base_tint.r * flicker,
				_base_tint.g * flicker,
				_base_tint.b,
				1.0
			)
		else:
			var fade_start: float = duration * 0.8
			var fade: float = 1.0 - clampf((_elapsed - fade_start) / maxf(0.01, duration - fade_start), 0.0, 1.0)
			visuals_root.modulate = Color(_base_tint.r, _base_tint.g * 0.85, _base_tint.b * 0.8, fade)

	if _elapsed >= duration:
		queue_free()


## One tile of blast. dir is the arm direction, or ZERO for a full-size fireball.
func _add_flame_segment(local_offset: Vector2, dir: Vector2i, include_hitbox: bool, box_size: Vector2) -> void:
	if dir == Vector2i.ZERO:
		_add_fire_sprite(_tex_center, local_offset, 1)
	else:
		# A second puff half a tile back joins this one to the previous tile.
		_add_fire_sprite(_tex_arm, local_offset - Vector2(dir) * Arena.TILE_SIZE * 0.5, 0)
		_add_fire_sprite(_tex_arm, local_offset, 0)

	if include_hitbox:
		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = box_size
		col.shape = rect
		col.position = local_offset
		col.set_deferred("disabled", false)
		add_child(col)


func _add_fire_sprite(tex: Texture2D, local_offset: Vector2, z: int) -> void:
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.hframes = FIRE_FRAMES
	spr.position = local_offset
	# Random quarter turns and flips stop the puffs looking copied.
	spr.rotation = float(randi() % 4) * PI * 0.5
	spr.flip_h = randf() < 0.5
	spr.z_index = z
	(visuals_root if visuals_root != null else self).add_child(spr)
	_fire_sprites.append(spr)


func _on_body_entered(body: Node2D) -> void:
	if _elapsed <= active_damage_duration:
		_damage_body_if_applicable(body)


func _damage_body_if_applicable(body: Node2D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if _player_immune and body.is_in_group("player"):
		return
	if _enemies_immune and (body.is_in_group("zombies") or body.is_in_group("bosses")):
		return

	var body_id: int = body.get_instance_id()
	if _hit_ids.has(body_id):
		return

	var is_frost_blast: bool = (bomb_type == GameState.BombType.FROST and not _is_tactical_nuke and not _enemies_immune)
	var suppress_ult: bool = _is_tactical_nuke or _suppress_ultimate_gain

	if body is Boss:
		_hit_ids[body_id] = true
		var boss := body as Boss
		if is_frost_blast:
			boss.apply_freeze(Boss.BOSS_FREEZE_MAX)
		var prev_suppress: bool = GameState.suppress_ultimate_gain
		if suppress_ult:
			GameState.suppress_ultimate_gain = true
		boss.take_damage(_damage_amount, is_frost_blast)
		if suppress_ult:
			GameState.suppress_ultimate_gain = prev_suppress
		return

	if body is Zombie:
		_hit_ids[body_id] = true
		var z := body as Zombie
		if is_frost_blast:
			z.apply_freeze(3.0)
		var prev_suppress: bool = GameState.suppress_ultimate_gain
		if suppress_ult:
			GameState.suppress_ultimate_gain = true
		z.take_damage(_damage_amount, is_frost_blast)
		if suppress_ult:
			GameState.suppress_ultimate_gain = prev_suppress
		return

	if body.has_method("take_damage"):
		_hit_ids[body_id] = true
		body.call("take_damage", _damage_amount)


static func _tint_for_bomb_type(type_id: int) -> Color:
	match type_id:
		GameState.BombType.SPIKE:
			return Color(1.22, 0.72, 0.76, 1.0)
		GameState.BombType.FROST:
			return Color.WHITE  # has its own blue art
		GameState.BombType.NAPALM:
			return Color(1.25, 0.78, 0.55, 1.0)
		GameState.BombType.REMOTE_C4:
			return Color(1.15, 0.95, 0.75, 1.0)
		_:
			return Color.WHITE
