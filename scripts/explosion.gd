class_name Explosion
extends Area2D

const TEX_CENTER: Texture2D = preload("res://assets/sprites/explosion_center.png")
const TEX_BEAM: Texture2D = preload("res://assets/sprites/explosion_beam.png")
const TEX_END: Texture2D = preload("res://assets/sprites/explosion_end.png")
const HITBOX_SIZE := Vector2(38.0, 38.0)

@export var duration: float = 0.42
@export var active_damage_duration: float = 0.30

var _elapsed: float = 0.0

@onready var visuals_root: Node2D = $Visuals


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func execute_blast(origin_cell: Vector2i, blast_range: int, arena: Arena, planted_bombs: Dictionary) -> void:
	if arena == null:
		return

	global_position = arena.grid_to_world(origin_cell)
	_add_flame_segment(Vector2.ZERO, TEX_CENTER, 0.0, true)

	var dirs: Array[Dictionary] = [
		{"vec": Vector2i.RIGHT, "rot": 0.0},
		{"vec": Vector2i.DOWN, "rot": PI * 0.5},
		{"vec": Vector2i.LEFT, "rot": PI},
		{"vec": Vector2i.UP, "rot": -PI * 0.5},
	]

	var range_clamped: int = maxi(1, blast_range)
	for entry in dirs:
		var dir: Vector2i = entry["vec"]
		var rot: float = float(entry["rot"])

		for step in range(1, range_clamped + 1):
			var cell: Vector2i = origin_cell + dir * step
			if not arena.is_cell_in_bounds(cell) or arena.is_cell_indestructible(cell):
				break

			var local_offset := Vector2(
				float(dir.x * step * Arena.TILE_SIZE),
				float(dir.y * step * Arena.TILE_SIZE)
			)

			if arena.is_cell_destructible(cell):
				_add_flame_segment(local_offset, TEX_END, rot, false)
				arena.destroy_brick_at(cell)
				break

			if planted_bombs.has(cell):
				var other_bomb := planted_bombs[cell] as Bomb
				if other_bomb != null and is_instance_valid(other_bomb):
					other_bomb.trigger_chain_detonation()

			var next_cell: Vector2i = cell + dir
			var is_tip: bool = (
				step == range_clamped
				or not arena.is_cell_in_bounds(next_cell)
				or arena.is_cell_indestructible(next_cell)
			)
			_add_flame_segment(local_offset, TEX_END if is_tip else TEX_BEAM, rot, true)


func _physics_process(_delta: float) -> void:
	if _elapsed <= active_damage_duration:
		for body in get_overlapping_bodies():
			_damage_body_if_applicable(body)


func _process(delta: float) -> void:
	_elapsed += delta
	if visuals_root != null:
		if _elapsed < 0.07:
			var t_in: float = _elapsed / 0.07
			var s: float = lerpf(0.78, 1.0, t_in)
			visuals_root.scale = Vector2(s, s)
		elif _elapsed < 0.26:
			visuals_root.scale = Vector2.ONE
			var flicker: float = 0.9 + 0.1 * sin(_elapsed * 55.0)
			visuals_root.modulate = Color(1.0, flicker, flicker * 0.95, 1.0)
		else:
			var fade: float = 1.0 - clampf((_elapsed - 0.26) / maxf(0.01, duration - 0.26), 0.0, 1.0)
			visuals_root.modulate = Color(1.0, 0.75, 0.55, fade)

	if _elapsed >= duration:
		queue_free()


func _add_flame_segment(local_offset: Vector2, tex: Texture2D, rot: float, include_hitbox: bool) -> void:
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.position = local_offset
	spr.rotation = rot
	if visuals_root != null:
		visuals_root.add_child(spr)
	else:
		add_child(spr)

	if include_hitbox:
		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = HITBOX_SIZE
		col.shape = rect
		col.position = local_offset
		col.set_deferred("disabled", false)
		add_child(col)


func _on_body_entered(body: Node2D) -> void:
	if _elapsed <= active_damage_duration:
		_damage_body_if_applicable(body)


func _damage_body_if_applicable(body: Node2D) -> void:
	if body == null:
		return
	if body.has_method("take_damage"):
		body.call("take_damage", 1)
