extends Node2D

const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const PLAYER_START_TILE := Vector2i(1, 1)
const STAGE_TIME_SECONDS: int = 150
const SHOP_AFTER_STAGES: Array[int] = [2, 4, 6, 8]
const MAX_ACTIVE_MINIONS: int = 4
## Gore size of a boss next to a regular zombie.
const BOSS_GORE_SCALE: float = 1.6
## How long the blood on the screen is seen before Game Over covers it.
const DEATH_BLOOD_DELAY: float = 1.1

const BOMB_SCENE: PackedScene = preload("res://scenes/entities/bomb.tscn")
const EXPLOSION_SCENE: PackedScene = preload("res://scenes/entities/explosion.tscn")
const TEX_NUKE_BOMB: Texture2D = preload("res://assets/sprites/bomb_anim_nuke.png")
## Nuke reveal: the bomb falls onto the tile, then arms before the blast.
const NUKE_DROP_HEIGHT: float = 220.0
const NUKE_DROP_TIME: float = 0.35
const NUKE_ARM_TIME: float = 0.6
const ZOMBIE_SCENE: PackedScene = preload("res://scenes/entities/zombie.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/entities/boss.tscn")

const SHAMBLER_DATA: ZombieData = preload("res://resources/zombies/shambler.tres")
const SPRINTER_DATA: ZombieData = preload("res://resources/zombies/sprinter.tres")
const RIOT_BRUTE_DATA: ZombieData = preload("res://resources/zombies/riot_brute.tres")
const VOLATILE_DATA: ZombieData = preload("res://resources/zombies/volatile.tres")

var gore := GoreLayer.new()
var zombies_remaining: int = 0
var active_boss: Boss = null
var _summoned_minions: Array[Zombie] = []
var _planted_bombs: Dictionary = {}
var _active_bill_popups: Array[Node2D] = []
var _is_game_over: bool = false
var _game_over_tween: Tween = null
var _is_transitioning: bool = false
var _is_shop_open: bool = false
var _pending_next_stage: int = 1
var _active_wake_up: WakeUp = null
var _active_outro: Outro = null

var _shake_strength: float = 0.0
var _shake_duration: float = 0.0
var _shake_timer: float = 0.0
var _shake_rng := RandomNumberGenerator.new()

@onready var arena: Arena = $Arena
@onready var entities_root: Node2D = $Entities
@onready var player: Player = $Player
@onready var hud: HUD = $HUD
@onready var touch_controls: TouchControls = $TouchControls
@onready var game_over_overlay: GameOverOverlay = $GameOver
@onready var supply_shop: SupplyShop = $SupplyShop
@onready var victory_overlay: VictoryOverlay = $Victory
@onready var pause_menu: PauseMenu = $PauseMenu
@onready var world_camera: Camera2D = $WorldCamera
@onready var vignette: HorrorVignette = $HorrorVignette
@onready var blood_screen: BloodScreen = $BloodScreen


func _ready() -> void:
	get_tree().paused = false
	position = Vector2.ZERO
	if world_camera != null:
		world_camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
		world_camera.position = Vector2.ZERO
		world_camera.offset = Vector2.ZERO
		world_camera.enabled = true
	_shake_rng.randomize()

	# Above the floor tiles, below the portal, walls, pickups and entities.
	arena.add_child(gore)
	arena.move_child(gore, arena.floor_layer.get_index() + 1)

	if not SettingsManager.screen_shake_toggled.is_connected(_on_screen_shake_toggled):
		SettingsManager.screen_shake_toggled.connect(_on_screen_shake_toggled)

	if player != null:
		player.bomb_place_requested.connect(_on_player_bomb_place_requested)
		player.remote_trigger_requested.connect(_on_player_remote_trigger_requested)
		player.ultimate_requested.connect(_on_player_ultimate_requested)
		player.hp_changed.connect(_on_player_hp_changed)
		player.player_died.connect(_on_player_died)

	if player != null and hud != null:
		player.bomb_slot_changed.connect(_on_player_bomb_slot_changed)
		hud.bomb_slot_selected.connect(_on_hud_bomb_slot_selected)

	if hud != null:
		hud.stage_timer_expired.connect(_on_stage_timer_expired)

	if game_over_overlay != null:
		game_over_overlay.retry_stage_requested.connect(_on_retry_stage_requested)
		game_over_overlay.new_run_requested.connect(_on_new_run_requested)
		game_over_overlay.main_menu_requested.connect(_on_return_to_main_menu)

	if supply_shop != null:
		supply_shop.continue_pressed.connect(_on_supply_shop_continue)

	if victory_overlay != null:
		victory_overlay.play_again_requested.connect(_on_new_run_requested)
		victory_overlay.main_menu_requested.connect(_on_return_to_main_menu)

	if pause_menu != null:
		pause_menu.resumed.connect(_on_pause_menu_resumed)
		pause_menu.restart_stage_requested.connect(_on_retry_stage_requested)
		pause_menu.main_menu_requested.connect(_on_return_to_main_menu)

	if GameState.game_mode == GameState.GameMode.ENDLESS:
		start_stage(GameState.current_stage)
	elif GameState.has_saved_run() and GameState.load_run():
		if GameState.hp <= 0:
			GameState.hp = GameState.max_hp
		start_stage(GameState.current_stage)
	else:
		GameState.start_campaign_new_run()
		start_stage(1)

	if WakeUp.is_pending:
		WakeUp.is_pending = false
		_play_wake_up()


## Last part of the intro. The stage waits until the survivor is on his feet.
func _play_wake_up() -> void:
	_is_transitioning = true
	if player != null:
		player.is_input_locked = true
		player.velocity = Vector2.ZERO
	hud.set_timer_active(false)
	var wake_up := WakeUp.new()
	_active_wake_up = wake_up
	add_child(wake_up)
	wake_up.finished.connect(_on_wake_up_finished)
	wake_up.start(world_camera, player, entities_root, hud.get_node("Overlay") as CanvasItem)
	_refresh_touch_controls()


func _on_wake_up_finished() -> void:
	_is_transitioning = false
	player.prepare_for_stage(arena.grid_to_world(PLAYER_START_TILE))
	hud.reset_stage_timer(STAGE_TIME_SECONDS)
	_refresh_touch_controls()


func is_gameplay_input_blocked() -> bool:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return true
	if WakeUp.is_pending or SceneFade.is_active():
		return true
	if _active_wake_up != null and is_instance_valid(_active_wake_up) and not _active_wake_up.is_done():
		return true
	if _active_outro != null and is_instance_valid(_active_outro) and not _active_outro.is_done():
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
		if _is_game_over or _is_transitioning or _is_shop_open:
			return
		if pause_menu != null and not pause_menu.visible:
			get_viewport().set_input_as_handled()
			SfxManager.play("ui_click")
			pause_menu.open_pause_menu()
			_refresh_touch_controls()


func _process(delta: float) -> void:
	if not _is_game_over and not _is_transitioning and not _is_shop_open:
		GameState.total_run_time += delta

	if _shake_timer > 0.0:
		if not SettingsManager.screen_shake_enabled:
			_shake_timer = 0.0
			_set_camera_shake_offset(Vector2.ZERO)
		else:
			_shake_timer = maxf(0.0, _shake_timer - delta)
			if _shake_timer <= 0.0:
				_set_camera_shake_offset(Vector2.ZERO)
			else:
				var decay: float = _shake_timer / maxf(0.01, _shake_duration)
				var mag: float = _shake_strength * decay
				_set_camera_shake_offset(Vector2(
					_shake_rng.randf_range(-mag, mag),
					_shake_rng.randf_range(-mag, mag)
				))


func start_stage(stage_num: int) -> void:
	get_tree().paused = false
	_is_game_over = false
	_is_transitioning = false
	_is_shop_open = false
	active_boss = null
	_summoned_minions.clear()
	_shake_timer = 0.0
	position = Vector2.ZERO
	_cleanup_active_cutscenes()
	if world_camera != null:
		world_camera.zoom = Vector2.ONE
		world_camera.position = Vector2.ZERO
	_set_camera_shake_offset(Vector2.ZERO)
	if entities_root != null:
		entities_root.process_mode = Node.PROCESS_MODE_INHERIT
	if player != null:
		player.set_physics_process(true)
		if player.visual_sprite != null:
			player.visual_sprite.visible = true
	if hud != null:
		var hud_overlay := hud.get_node_or_null("Overlay") as CanvasItem
		if hud_overlay != null:
			hud_overlay.modulate.a = 1.0
	GameState.current_stage = stage_num
	SfxManager.play_music("endless" if GameState.game_mode == GameState.GameMode.ENDLESS else "stages")

	_clear_dynamic_entities()
	if _game_over_tween != null:
		_game_over_tween.kill()
		_game_over_tween = null
	blood_screen.clear()

	if pause_menu != null:
		pause_menu.visible = false
	if game_over_overlay != null:
		game_over_overlay.hide_overlay()
	if supply_shop != null:
		supply_shop.close_shop()
	if victory_overlay != null:
		victory_overlay.hide_overlay()
	if hud != null:
		hud.hide_boss_bar()

	if arena != null:
		var is_endless: bool = (GameState.game_mode == GameState.GameMode.ENDLESS)
		var stage_brick_ratio: float = _brick_ratio_for_stage(stage_num)
		var spawn_portal: bool = true if is_endless else (stage_num < GameState.MAX_STAGE)
		arena.generate_arena(stage_brick_ratio, spawn_portal)
		if arena.exit_portal != null and not arena.exit_portal.portal_entered.is_connected(_on_exit_portal_entered):
			arena.exit_portal.portal_entered.connect(_on_exit_portal_entered)

	if player != null and arena != null:
		player.prepare_for_stage(arena.grid_to_world(PLAYER_START_TILE))

	_spawn_stage_encounter(stage_num)

	if hud != null:
		hud.sync_from_game_state()
		hud.set_zombie_count(zombies_remaining)
		hud.reset_stage_timer(STAGE_TIME_SECONDS)
		if GameState.game_mode == GameState.GameMode.ENDLESS:
			var cycle: int = floori(float(maxi(1, stage_num) - 1) / 10.0)
			if stage_num % 10 == 5:
				hud.show_wave_banner("FLOOR %d • BOSS WAVE" % stage_num, "JUGGERNAUT INCOMING")
			elif stage_num % 10 == 0:
				hud.show_wave_banner("FLOOR %d • BOSS WAVE" % stage_num, "ABOMINATION KING INCOMING")
			elif stage_num > 1 and stage_num % 10 == 1:
				hud.show_wave_banner("FLOOR %d • CYCLE %d" % [stage_num, cycle + 1], "ENEMIES EMPOWERED")
			else:
				hud.show_wave_banner("FLOOR %d" % stage_num)

	_refresh_touch_controls()


func _brick_ratio_for_stage(stage_num: int) -> float:
	var effective_stage: int = stage_num
	if GameState.game_mode == GameState.GameMode.ENDLESS:
		effective_stage = ((maxi(1, stage_num) - 1) % 10) + 1
	if effective_stage == 5:
		return 0.26
	if effective_stage == 10:
		return 0.20
	if effective_stage >= 6:
		return 0.46
	return 0.48


func _spawn_stage_encounter(stage_num: int) -> void:
	zombies_remaining = 0
	if arena == null:
		return

	var is_endless: bool = (GameState.game_mode == GameState.GameMode.ENDLESS)
	var cycle: int = floori(float(maxi(1, stage_num) - 1) / 10.0) if is_endless else 0
	var template_stage: int = ((maxi(1, stage_num) - 1) % 10) + 1 if is_endless else stage_num
	var zombie_bonus_hp: int = cycle if is_endless else 0
	var zombie_speed_mult: float = minf(1.45, 1.0 + float(cycle) * 0.08) if is_endless else 1.0

	var wave: Array[ZombieData] = _build_endless_wave(stage_num, cycle, template_stage) if is_endless else _build_stage_wave(stage_num)
	var container: Node = entities_root if entities_root != null else self
	var excluded_cells: Array[Vector2i] = []

	var should_spawn_boss: bool = (stage_num % 5 == 0) if is_endless else (stage_num in [5, 10])
	if should_spawn_boss and BOSS_SCENE != null:
		var boss_cell: Vector2i = arena.get_far_boss_spawn_cell()
		if arena.is_interior_cell(boss_cell):
			excluded_cells.append(boss_cell)
			var boss := BOSS_SCENE.instantiate() as Boss
			if boss != null:
				var is_king: bool = (stage_num % 10 == 0) if is_endless else (stage_num == 10)
				var kind: Boss.BossKind = Boss.BossKind.ABOMINATION_KING if is_king else Boss.BossKind.JUGGERNAUT
				var boss_bonus_hp: int = (cycle * 4) if is_endless else 0
				container.add_child(boss)
				boss.setup(kind, arena.grid_to_world(boss_cell), arena, player, _planted_bombs, boss_bonus_hp)
				boss.hp_updated.connect(_on_boss_hp_updated)
				boss.died.connect(_on_boss_died)
				boss.wounded.connect(_on_boss_wounded)
				boss.body_dropped.connect(gore.drop_corpse.bind(BOSS_GORE_SCALE))
				boss.summon_minions_requested.connect(_on_boss_summon_minions)
				boss.shockwave_requested.connect(_on_boss_shockwave_requested)
				active_boss = boss
				zombies_remaining += 1
				if hud != null:
					hud.show_boss_bar(boss.get_boss_display_name(), boss.current_hp, boss.max_hp)

	if not wave.is_empty():
		var raw_spawn_cells: Array[Vector2i] = arena.get_valid_zombie_spawn_cells(wave.size(), 5.0, excluded_cells)
		var spawn_cells: Array[Vector2i] = []
		for c in raw_spawn_cells:
			if c not in spawn_cells:
				spawn_cells.append(c)
		spawn_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return Vector2(a - PLAYER_START_TILE).length_squared() > Vector2(b - PLAYER_START_TILE).length_squared()
		)

		var ordered_wave: Array[ZombieData] = []
		for data in wave:
			if data != null and data.chases_player:
				ordered_wave.append(data)
		for data in wave:
			if data == null or not data.chases_player:
				ordered_wave.append(data)

		var used_cells: Array[Vector2i] = []
		used_cells.append_array(excluded_cells)
		used_cells.append_array(spawn_cells)

		var spawn_count: int = mini(ordered_wave.size(), spawn_cells.size())
		for i in range(spawn_count):
			var data: ZombieData = ordered_wave[i]
			var cell: Vector2i = spawn_cells[i]
			if data != null and data.chases_player and Vector2(cell - PLAYER_START_TILE).length() < 6.0:
				var far_replacement: Array[Vector2i] = arena.get_valid_zombie_spawn_cells(1, 6.0, used_cells)
				if not far_replacement.is_empty():
					cell = far_replacement[0]
					used_cells.append(cell)
			_spawn_single_zombie(data, cell, false, zombie_bonus_hp, zombie_speed_mult)

	arena.set_portal_unlocked(zombies_remaining <= 0)


func _spawn_single_zombie(
	data: ZombieData,
	cell: Vector2i,
	is_summoned_minion: bool,
	bonus_hp: int = 0,
	speed_mult: float = 1.0
) -> Zombie:
	if ZOMBIE_SCENE == null or arena == null:
		return null
	var zombie := ZOMBIE_SCENE.instantiate() as Zombie
	if zombie == null:
		return null
	var container: Node = entities_root if entities_root != null else self
	container.add_child(zombie)
	zombie.setup(data, arena.grid_to_world(cell), arena, player, _planted_bombs, bonus_hp, speed_mult)
	zombie.died.connect(_on_zombie_died)
	zombie.body_dropped.connect(gore.drop_corpse)
	zombie.volatile_detonated.connect(_on_volatile_detonated)
	zombies_remaining += 1
	if is_summoned_minion:
		_summoned_minions.append(zombie)
	return zombie


func _build_endless_wave(floor_num: int, cycle: int, template_stage: int) -> Array[ZombieData]:
	var wave: Array[ZombieData] = []
	if floor_num % 5 == 0:
		# Odd boss floors (5, 15, 25...) spawn Juggernaut + scaling escorts;
		# even boss floors (10, 20, 30...) spawn Abomination King (who summons minions).
		if floor_num % 10 == 5:
			var escort_count: int = 2 + mini(4, cycle * 2)
			for i in range(escort_count):
				wave.append(SPRINTER_DATA if (i >= 2 and i % 2 == 0) else SHAMBLER_DATA)
		return wave

	wave = _build_stage_wave(template_stage)
	if cycle > 0:
		_append_many(wave, SPRINTER_DATA, cycle)
		for i in range(cycle):
			wave.append(RIOT_BRUTE_DATA if i % 2 == 0 else VOLATILE_DATA)
	return wave


func _build_stage_wave(stage_num: int) -> Array[ZombieData]:
	var wave: Array[ZombieData] = []
	match stage_num:
		1:
			_append_many(wave, SHAMBLER_DATA, 3)
		2:
			_append_many(wave, SHAMBLER_DATA, 5)
		3:
			_append_many(wave, SHAMBLER_DATA, 4)
			_append_many(wave, SPRINTER_DATA, 2)
		4:
			_append_many(wave, SHAMBLER_DATA, 4)
			_append_many(wave, SPRINTER_DATA, 3)
		5:
			_append_many(wave, SHAMBLER_DATA, 2)
		6:
			_append_many(wave, SHAMBLER_DATA, 3)
			_append_many(wave, SPRINTER_DATA, 3)
			_append_many(wave, RIOT_BRUTE_DATA, 2)
		7:
			_append_many(wave, SPRINTER_DATA, 3)
			_append_many(wave, RIOT_BRUTE_DATA, 3)
			_append_many(wave, VOLATILE_DATA, 1)
		8:
			_append_many(wave, SPRINTER_DATA, 3)
			_append_many(wave, RIOT_BRUTE_DATA, 2)
			_append_many(wave, VOLATILE_DATA, 3)
		9:
			_append_many(wave, SPRINTER_DATA, 4)
			_append_many(wave, RIOT_BRUTE_DATA, 3)
			_append_many(wave, VOLATILE_DATA, 3)
		10:
			pass
		_:
			_append_many(wave, SPRINTER_DATA, 4)
			_append_many(wave, RIOT_BRUTE_DATA, 3)
	return wave


static func _append_many(target: Array[ZombieData], data: ZombieData, count: int) -> void:
	for _i in range(count):
		target.append(data)


func _on_boss_hp_updated(boss_title: String, current_hp: int, max_hp: int) -> void:
	if hud != null:
		hud.update_boss_bar(boss_title, current_hp, max_hp)


## Fires on the same hit that lowers the health bar, so blood and bar always agree.
func _on_boss_wounded(boss: Boss, damage: int, health_ratio: float) -> void:
	gore.boss_hit(boss, damage, health_ratio)
	if hud != null:
		hud.flash_boss_bar()


func _on_boss_summon_minions(use_sprinter: bool, count: int) -> void:
	if _is_game_over or _is_transitioning or _is_shop_open or arena == null:
		return

	_prune_summoned_minions()
	var slots_available: int = MAX_ACTIVE_MINIONS - _summoned_minions.size()
	if slots_available <= 0:
		return

	var to_spawn: int = mini(count, slots_available)
	var preferred_cells: Array[Vector2i] = []
	var fallback_cells: Array[Vector2i] = []
	var player_cell: Vector2i = arena.get_nearest_walkable_cell(player.global_position) if player != null else PLAYER_START_TILE

	var occupied_cells: Dictionary = {}
	if active_boss != null and is_instance_valid(active_boss):
		occupied_cells[arena.get_nearest_walkable_cell(active_boss.global_position)] = true
	if entities_root != null:
		for child in entities_root.get_children():
			if child is Zombie and is_instance_valid(child) and not (child as Zombie)._is_dying:
				occupied_cells[arena.get_nearest_walkable_cell((child as Node2D).global_position)] = true

	for y in range(1, Arena.GRID_HEIGHT - 1):
		for x in range(1, Arena.GRID_WIDTH - 1):
			var c := Vector2i(x, y)
			if arena.is_cell_solid(c) or _planted_bombs.has(c) or occupied_cells.has(c):
				continue
			var dist: float = Vector2(c - player_cell).length()
			if dist >= 4.0:
				preferred_cells.append(c)
			elif dist >= 3.0:
				fallback_cells.append(c)

	var candidate_cells: Array[Vector2i] = preferred_cells if not preferred_cells.is_empty() else fallback_cells
	if candidate_cells.is_empty():
		return

	var data_to_use: ZombieData = SPRINTER_DATA if use_sprinter else SHAMBLER_DATA
	var is_endless: bool = (GameState.game_mode == GameState.GameMode.ENDLESS)
	var cycle: int = floori(float(maxi(1, GameState.current_stage) - 1) / 10.0) if is_endless else 0
	var minion_bonus_hp: int = cycle if is_endless else 0
	var minion_speed_mult: float = minf(1.45, 1.0 + float(cycle) * 0.08) if is_endless else 1.0
	for _i in range(to_spawn):
		var pick_idx: int = _shake_rng.randi_range(0, candidate_cells.size() - 1)
		var chosen_cell: Vector2i = candidate_cells[pick_idx]
		candidate_cells.remove_at(pick_idx)
		_spawn_single_zombie(data_to_use, chosen_cell, true, minion_bonus_hp, minion_speed_mult)
		if candidate_cells.is_empty():
			break

	if hud != null:
		hud.set_zombie_count(zombies_remaining)
	if arena != null:
		arena.set_portal_unlocked(false)


func _on_boss_shockwave_requested(center_cell: Vector2i, blast_range: int) -> void:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	if arena == null or EXPLOSION_SCENE == null:
		return

	var shock := EXPLOSION_SCENE.instantiate() as Explosion
	if shock == null:
		return
	var container: Node = entities_root if entities_root != null else self
	container.add_child(shock)
	shock.execute_boss_shockwave(center_cell, blast_range, arena, _planted_bombs)
	_trigger_screen_shake(5.0, 0.22)


func _on_boss_died(boss: Boss) -> void:
	gore.burst(boss.global_position, BOSS_GORE_SCALE)
	_trigger_screen_shake(6.0, 0.25)
	if hud != null:
		hud.hide_boss_bar()
	if active_boss == boss:
		active_boss = null

	var popup_pos: Vector2 = boss.global_position if boss != null else (player.global_position if player != null else Vector2(576.0, 324.0))

	if GameState.game_mode == GameState.GameMode.ENDLESS:
		GameState.add_dollar_bills(3, true)
		SfxManager.play("bill_gain")
		if hud != null:
			hud.show_bill_gain_toast(3, "BOSS BOUNTY")
		_show_bills_popup(popup_pos, "+3 BILLS!")
		zombies_remaining = maxi(0, zombies_remaining - 1)
		if hud != null:
			hud.set_zombie_count(zombies_remaining)
		if zombies_remaining == 0 and arena != null:
			arena.set_portal_unlocked(true)
		return

	# Campaign mode one-time boss bill milestones.
	if boss != null and boss.boss_kind == Boss.BossKind.JUGGERNAUT:
		if not GameState.campaign_juggernaut_bill_claimed:
			GameState.campaign_juggernaut_bill_claimed = true
			GameState.add_dollar_bills(3, false)
			SfxManager.play("bill_gain")
			if hud != null:
				hud.show_bill_gain_toast(3, "FIRST BOSS MILESTONE")
			_show_bills_popup(popup_pos, "+3 BILLS!")

	# Defeating the Stage 10 Abomination King wins the entire campaign!
	if boss != null and boss.boss_kind == Boss.BossKind.ABOMINATION_KING:
		if not GameState.campaign_king_bill_claimed:
			GameState.campaign_king_bill_claimed = true
			GameState.add_dollar_bills(7, false)
			SfxManager.play("bill_gain")
			if hud != null:
				hud.show_bill_gain_toast(7, "FINAL BOSS MILESTONE")
		_handle_campaign_victory(boss)
		return

	zombies_remaining = maxi(0, zombies_remaining - 1)
	if hud != null:
		hud.set_zombie_count(zombies_remaining)
	if zombies_remaining == 0 and arena != null:
		arena.set_portal_unlocked(true)


func _show_bills_popup(world_pos: Vector2, text: String) -> void:
	var holder := Node2D.new()
	holder.global_position = world_pos + Vector2(0.0, -28.0)
	holder.z_index = 16

	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = Vector2(-90.0, -12.0)
	lbl.custom_minimum_size = Vector2(180.0, 24.0)

	var settings := LabelSettings.new()
	settings.font_size = 16
	settings.font_color = Color("#7de08f")
	settings.outline_size = 3
	settings.outline_color = Color("#090d12")
	lbl.label_settings = settings

	holder.add_child(lbl)
	add_child(holder)
	_active_bill_popups.append(holder)

	holder.scale = Vector2(0.75, 0.75)
	var pop_tw: Tween = holder.create_tween()
	pop_tw.tween_property(holder, "scale", Vector2(1.18, 1.18), 0.14)
	pop_tw.tween_property(holder, "scale", Vector2.ONE, 0.10)

	var move_tw: Tween = holder.create_tween()
	move_tw.set_parallel(true)
	move_tw.tween_property(holder, "position:y", holder.position.y - 38.0, 1.35)
	move_tw.tween_property(holder, "modulate:a", 0.0, 0.45).set_delay(0.90)
	move_tw.chain().tween_callback(_free_bill_popup.bind(holder))


func _free_bill_popup(popup: Node2D) -> void:
	_active_bill_popups.erase(popup)
	if popup != null and is_instance_valid(popup):
		popup.queue_free()


func _handle_campaign_victory(defeated_boss: Boss = null) -> void:
	if _is_game_over:
		return
	_is_game_over = true
	_is_transitioning = true
	zombies_remaining = 0
	position = Vector2.ZERO
	_shake_timer = 0.0
	_set_camera_shake_offset(Vector2.ZERO)
	_summoned_minions.clear()
	_planted_bombs.clear()

	if pause_menu != null and pause_menu.visible:
		pause_menu.close_pause_menu()

	if hud != null:
		hud.set_zombie_count(0)
		hud.set_timer_active(false)
		hud.hide_boss_bar()
		hud.trigger_white_flash()

	if player != null:
		player.is_input_locked = true
		player.velocity = Vector2.ZERO

	# Immediately hide all remaining summoned minions, zombies, bombs, & hazards.
	# Victory is often triggered from inside a physics callback (boss killed by an
	# explosion Area2D, player entering the exit portal), so the bodies must NOT be
	# removed from the tree synchronously here. queue_free() defers the actual
	# removal to the end of the frame, which is always safe.
	if entities_root != null:
		var children_snapshot: Array[Node] = entities_root.get_children()
		for child in children_snapshot:
			if child == defeated_boss:
				continue
			if child is Bomb:
				(child as Bomb)._has_exploded = true
			if child is CanvasItem:
				(child as CanvasItem).hide()
			child.queue_free()

	# Saved before the outro, so closing the game during it cannot lose the win.
	GameState.record_stage_cleared(GameState.MAX_STAGE)
	GameState.clear_active_run_checkpoint()
	_refresh_touch_controls()

	var outro := Outro.new()
	_active_outro = outro
	add_child(outro)
	outro.finished.connect(_show_victory)
	outro.start(world_camera, player, arena, hud.get_node("Overlay") as CanvasItem)


func _show_victory() -> void:
	SfxManager.play_jingle("level_complete")

	# Pause gameplay before displaying victory.tscn
	get_tree().paused = true

	if victory_overlay != null:
		victory_overlay.show_victory(
			GameState.total_run_time,
			GameState.level,
			GameState.total_coins_collected,
			GameState.hp
		)
	_refresh_touch_controls()


func _on_zombie_died(zombie: Zombie) -> void:
	gore.burst(zombie.global_position)
	_trigger_screen_shake(3.0, 0.1)
	_summoned_minions.erase(zombie)
	zombies_remaining = maxi(0, zombies_remaining - 1)
	if hud != null:
		hud.set_zombie_count(zombies_remaining)
	if zombies_remaining == 0 and arena != null and active_boss == null:
		arena.set_portal_unlocked(true)


func _on_volatile_detonated(cell: Vector2i) -> void:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	if arena == null or EXPLOSION_SCENE == null:
		return

	var explosion := EXPLOSION_SCENE.instantiate() as Explosion
	if explosion == null:
		return
	var container: Node = entities_root if entities_root != null else self
	container.add_child(explosion)
	explosion.execute_blast(cell, 1, arena, _planted_bombs, GameState.BombType.CLASSIC, container)
	gore.add_scorch(arena.grid_to_world(cell))
	_trigger_screen_shake(3.2, 0.16)


func _prune_summoned_minions() -> void:
	var valid_list: Array[Zombie] = []
	for m in _summoned_minions:
		if m != null and is_instance_valid(m) and not m._is_dying:
			valid_list.append(m)
	_summoned_minions = valid_list


func _on_exit_portal_entered() -> void:
	if _is_game_over or _is_transitioning or _is_shop_open or zombies_remaining > 0:
		return
	_is_transitioning = true
	if player != null:
		player.is_input_locked = true
		player.velocity = Vector2.ZERO
	_refresh_touch_controls()
	if hud != null:
		hud.set_timer_active(false)

	var cleared_stage: int = GameState.current_stage
	if GameState.game_mode == GameState.GameMode.ENDLESS:
		GameState.add_dollar_bills(1, true)
		SfxManager.play("bill_gain")
		if hud != null:
			hud.show_bill_gain_toast(1, "FLOOR %d CLEARED" % cleared_stage)
		GameState.record_endless_floor_cleared(cleared_stage)
		var next_floor: int = cleared_stage + 1
		if cleared_stage % 2 == 0 and supply_shop != null:
			_pending_next_stage = next_floor
			call_deferred("_open_supply_shop_deferred", cleared_stage)
		else:
			call_deferred("start_stage", next_floor)
		return

	GameState.record_stage_cleared(cleared_stage)

	if cleared_stage >= GameState.MAX_STAGE:
		_handle_campaign_victory()
		return

	var next_stage: int = cleared_stage + 1
	GameState.save_run(next_stage)

	if cleared_stage in SHOP_AFTER_STAGES and supply_shop != null:
		_pending_next_stage = next_stage
		call_deferred("_open_supply_shop_deferred", cleared_stage)
	else:
		call_deferred("start_stage", next_stage)


func _open_supply_shop_deferred(cleared_stage: int) -> void:
	_is_shop_open = true
	if hud != null:
		hud.set_timer_active(false)
		hud.hide_boss_bar()
	if player != null:
		player.is_input_locked = true
		player.velocity = Vector2.ZERO
	_clear_dynamic_entities()
	if supply_shop != null:
		supply_shop.open_shop(cleared_stage)
	_refresh_touch_controls()


func _on_supply_shop_continue() -> void:
	if not _is_shop_open:
		return
	_is_shop_open = false
	GameState.current_stage = _pending_next_stage
	if GameState.game_mode == GameState.GameMode.CAMPAIGN:
		GameState.save_run()
	start_stage(_pending_next_stage)


func _on_player_bomb_place_requested(world_pos: Vector2, slot_index: int) -> void:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	if arena == null or player == null or BOMB_SCENE == null:
		return

	_prune_invalid_bombs()
	if _planted_bombs.size() >= GameState.max_bombs:
		return

	var cell: Vector2i = arena.world_to_grid(world_pos)
	if not arena.is_cell_in_bounds(cell) or arena.is_cell_solid(cell):
		return
	if _planted_bombs.has(cell):
		return

	var chosen_slot: int = clampi(slot_index + 1, 1, 5)
	if not GameState.can_use_bomb_slot(chosen_slot):
		chosen_slot = GameState.BombType.CLASSIC
		player.active_bomb_slot = 0
		if hud != null:
			hud.select_bomb_slot(0)

	if not GameState.consume_bomb_ammo(chosen_slot):
		return

	var bomb := BOMB_SCENE.instantiate() as Bomb
	if bomb == null:
		return

	var container: Node = entities_root if entities_root != null else self
	container.add_child(bomb)
	bomb.setup(cell, arena.grid_to_world(cell), GameState.blast_range, player, chosen_slot)
	_planted_bombs[cell] = bomb
	bomb.detonated.connect(_on_bomb_detonated)


func has_planted_remote_c4() -> bool:
	_prune_invalid_bombs()
	for key in _planted_bombs.keys():
		var b := _planted_bombs[key] as Bomb
		if b != null and is_instance_valid(b) and b.is_remote_c4():
			return true
	return false


func _on_player_remote_trigger_requested() -> void:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	_prune_invalid_bombs()
	var c4_list: Array[Bomb] = []
	for key in _planted_bombs.keys():
		var b := _planted_bombs[key] as Bomb
		if b != null and is_instance_valid(b) and b.is_remote_c4():
			c4_list.append(b)
	for c4 in c4_list:
		if is_instance_valid(c4):
			c4.detonate()


func _on_player_ultimate_requested(_world_pos: Vector2) -> void:
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	if arena == null or player == null or EXPLOSION_SCENE == null:
		return
	if not GameState.consume_ultimate():
		return

	var center_cell: Vector2i = arena.get_nearest_walkable_cell(player.global_position)
	_drop_nuke_bomb(center_cell)


## Shows the nuke bomb falling onto the target tile and arming before the
## (unchanged) tactical nuke explosion goes off. The bomb lives under
## entities_root, so a stage change clears it and cancels the blast.
func _drop_nuke_bomb(center_cell: Vector2i) -> void:
	var container: Node = entities_root if entities_root != null else self
	var target: Vector2 = arena.grid_to_world(center_cell)

	var marker := Sprite2D.new()
	marker.texture = TEX_NUKE_BOMB
	marker.hframes = Bomb.ANIM_FRAMES
	marker.z_index = 6
	container.add_child(marker)
	marker.global_position = target + Vector2(0.0, -NUKE_DROP_HEIGHT)
	SfxManager.play("bomb_place")

	var animate_fuse := func(t: float) -> void:
		marker.frame = int(t * 12.0) % Bomb.CALM_FRAMES
	var arm_glow := func(t: float) -> void:
		if t < NUKE_ARM_TIME * 0.4:
			marker.frame = int(t * 18.0) % Bomb.CALM_FRAMES
		else:
			marker.frame = Bomb.CALM_FRAMES + int(t * Bomb.CRITICAL_FPS) % 2
		var pulse: float = 0.5 + 0.5 * sin(t * 40.0)
		marker.modulate = Color.WHITE.lerp(Color(1.7, 1.35, 0.6, 1.0), pulse)
		var s: float = 1.0 + 0.12 * pulse
		marker.scale = Vector2(s, s)

	var tw := marker.create_tween()
	tw.tween_property(marker, "global_position", target, NUKE_DROP_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(animate_fuse, 0.0, NUKE_DROP_TIME, NUKE_DROP_TIME)
	tw.tween_callback(func() -> void: _trigger_screen_shake(3.0, 0.12))
	tw.tween_method(arm_glow, 0.0, NUKE_ARM_TIME, NUKE_ARM_TIME)
	tw.tween_callback(_detonate_nuke_bomb.bind(marker, center_cell))


func _detonate_nuke_bomb(marker: Node2D, center_cell: Vector2i) -> void:
	if not is_instance_valid(marker):
		return
	marker.queue_free()
	if _is_game_over or _is_transitioning or _is_shop_open or arena == null:
		return

	var nuke := EXPLOSION_SCENE.instantiate() as Explosion
	if nuke == null:
		return

	var container: Node = entities_root if entities_root != null else self
	container.add_child(nuke)
	nuke.execute_tactical_nuke(center_cell, arena, _planted_bombs)
	gore.add_scorch(arena.grid_to_world(center_cell), 3.0)

	if hud != null:
		hud.trigger_white_flash()
	_trigger_screen_shake(9.0, 0.35)


func _on_bomb_detonated(bomb: Bomb, cell: Vector2i, _world_pos: Vector2, range_tiles: int, bomb_type_id: int) -> void:
	if _planted_bombs.get(cell) == bomb:
		_planted_bombs.erase(cell)

	if _is_transitioning or _is_shop_open or arena == null or EXPLOSION_SCENE == null:
		return

	var explosion := EXPLOSION_SCENE.instantiate() as Explosion
	if explosion == null:
		return

	var container: Node = entities_root if entities_root != null else self
	container.add_child(explosion)
	var suppress_ult: bool = bomb != null and bool(bomb.get_meta("suppress_ultimate_gain", false))
	explosion.execute_blast(cell, range_tiles, arena, _planted_bombs, bomb_type_id, container, suppress_ult)
	gore.add_scorch(arena.grid_to_world(cell))
	if not _is_game_over:
		_trigger_screen_shake(2.2, 0.12)


func _trigger_screen_shake(strength: float, duration_sec: float) -> void:
	if not SettingsManager.screen_shake_enabled:
		_shake_timer = 0.0
		_shake_strength = 0.0
		_set_camera_shake_offset(Vector2.ZERO)
		return
	if _shake_timer > 0.0:
		var current_strength: float = _shake_strength * (_shake_timer / maxf(0.01, _shake_duration))
		_shake_strength = maxf(current_strength, strength)
		_shake_timer = maxf(_shake_timer, duration_sec)
		_shake_duration = maxf(0.01, _shake_timer)
	else:
		_shake_strength = strength
		_shake_duration = maxf(0.01, duration_sec)
		_shake_timer = duration_sec


func _on_screen_shake_toggled(enabled: bool) -> void:
	if not enabled:
		_shake_timer = 0.0
		_shake_strength = 0.0
		_set_camera_shake_offset(Vector2.ZERO)


func _set_camera_shake_offset(offset_vec: Vector2) -> void:
	position = Vector2.ZERO
	if world_camera != null:
		world_camera.offset = offset_vec


func _clear_dynamic_entities() -> void:
	gore.clear_all()
	_planted_bombs.clear()
	_summoned_minions.clear()
	active_boss = null
	for popup in _active_bill_popups:
		if popup != null and is_instance_valid(popup):
			popup.queue_free()
	_active_bill_popups.clear()
	if entities_root != null:
		for child in entities_root.get_children():
			if child is Bomb:
				(child as Bomb)._has_exploded = true
			child.set_process(false)
			child.set_physics_process(false)
			entities_root.remove_child(child)
			child.queue_free()
	if arena != null:
		if arena.pickups_container != null:
			for pickup in arena.pickups_container.get_children():
				pickup.set_process(false)
				pickup.set_physics_process(false)
				arena.pickups_container.remove_child(pickup)
				pickup.queue_free()
		arena.clear_pickups()


func _prune_invalid_bombs() -> void:
	var stale_cells: Array[Vector2i] = []
	for key in _planted_bombs.keys():
		var b: Variant = _planted_bombs[key]
		if b == null or not is_instance_valid(b):
			stale_cells.append(key as Vector2i)
	for cell in stale_cells:
		_planted_bombs.erase(cell)


func _on_player_hp_changed(_new_hp: int) -> void:
	vignette.pulse_hurt()
	if _is_game_over or _is_transitioning or _is_shop_open:
		return
	_trigger_screen_shake(4.0, 0.18)


func _on_player_died() -> void:
	_trigger_end_overlay("OUT OF HEARTS", false, GameState.current_stage, GameState.coins, true)


func _on_stage_timer_expired() -> void:
	_trigger_end_overlay("TIME EXPIRED (00:00)", false, GameState.current_stage, GameState.coins)


func _trigger_end_overlay(reason: String, is_victory: bool, stage_reached: int, coins_earned: int, survivor_killed: bool = false) -> void:
	if _is_game_over or (not is_victory and _is_transitioning):
		return
	_is_game_over = true
	var is_new_best: bool = false
	if GameState.game_mode == GameState.GameMode.ENDLESS:
		GameState.reset_powerups(false)
		var cleared_floors: int = maxi(0, GameState.current_stage - 1)
		var prev_best: int = GameState.best_endless_floor
		GameState.record_endless_floor_cleared(cleared_floors)
		is_new_best = (cleared_floors > prev_best) or GameState.endless_new_best_this_run
	elif not is_victory:
		GameState.reset_powerups(true)
	position = Vector2.ZERO
	_shake_timer = 0.0
	_set_camera_shake_offset(Vector2.ZERO)

	if pause_menu != null and pause_menu.visible:
		pause_menu.close_pause_menu()

	if hud != null:
		hud.set_timer_active(false)
	if player != null:
		player.is_input_locked = true
	_refresh_touch_controls()

	if entities_root != null:
		for child in entities_root.get_children():
			child.set_process(false)
			child.set_physics_process(false)

	SfxManager.play_jingle("level_complete" if is_victory else "game_over")

	if game_over_overlay == null:
		return
	var show_overlay: Callable = game_over_overlay.show_game_over.bind(stage_reached, coins_earned, reason, is_victory, is_new_best)
	if survivor_killed and SettingsManager.gore_effects_enabled:
		blood_screen.splash()
		_game_over_tween = create_tween()
		_game_over_tween.tween_interval(DEATH_BLOOD_DELAY)
		_game_over_tween.tween_callback(show_overlay)
	else:
		show_overlay.call()


func _on_retry_stage_requested() -> void:
	get_tree().paused = false
	if GameState.game_mode == GameState.GameMode.ENDLESS:
		GameState.start_endless_run()
		start_stage(1)
		return
	if GameState.has_saved_run() and GameState.load_run():
		GameState.hp = GameState.max_hp
		GameState.save_run()
		start_stage(GameState.current_stage)
	else:
		GameState.start_campaign_new_run()
		start_stage(1)


func _on_new_run_requested() -> void:
	get_tree().paused = false
	if GameState.game_mode == GameState.GameMode.ENDLESS:
		GameState.start_endless_run()
	else:
		GameState.save_run()
	start_stage(1)


func _on_return_to_main_menu() -> void:
	_is_transitioning = true
	if hud != null:
		hud.set_timer_active(false)
	if player != null:
		player.is_input_locked = true
		player.velocity = Vector2.ZERO
	if entities_root != null:
		entities_root.process_mode = Node.PROCESS_MODE_DISABLED
	_refresh_touch_controls()
	get_tree().paused = false
	SceneFade.change_to(get_tree(), MAIN_MENU_SCENE)


func _cleanup_active_cutscenes() -> void:
	if _active_wake_up != null and is_instance_valid(_active_wake_up):
		_active_wake_up.queue_free()
	_active_wake_up = null
	if _active_outro != null and is_instance_valid(_active_outro):
		_active_outro.queue_free()
	_active_outro = null


func _on_player_bomb_slot_changed(slot_index: int) -> void:
	if hud != null and hud.active_slot != slot_index:
		hud.select_bomb_slot(slot_index)


func _on_hud_bomb_slot_selected(slot_index: int) -> void:
	if player != null and player.active_bomb_slot != slot_index:
		player.active_bomb_slot = slot_index


func _on_pause_menu_resumed() -> void:
	_refresh_touch_controls()


func _refresh_touch_controls() -> void:
	if touch_controls != null:
		touch_controls.refresh_visibility()
