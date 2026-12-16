extends Node

signal stage_changed(current_stage: int)
signal coins_changed(coins: int)
signal hp_changed(hp: int, max_hp: int)
signal xp_changed(level: int, xp: int, xp_to_next_level: int)
signal leveled_up(new_level: int)
signal bomb_stats_changed(max_bombs: int, blast_range: int)
signal move_speed_changed(move_speed: float)
signal unlocked_bomb_slots_changed(slots: Array[int])
signal bomb_ammo_changed(slot_number: int, ammo: int)
signal bomb_slot_depleted(slot_number: int)
signal ultimate_charge_changed(charge: float)
signal skin_changed(skin_id: String)
signal dollar_bills_changed(amount: int)
signal run_reset

enum GameMode {
	CAMPAIGN,
	ENDLESS,
}

enum BombType {
	CLASSIC = 1,
	SPIKE = 2,
	FROST = 3,
	NAPALM = 4,
	REMOTE_C4 = 5,
}

const SAVE_PATH: String = "user://save.cfg"
const MAX_STAGE: int = 10
const DEFAULT_MAX_HP: int = 3
const BASE_XP_TO_NEXT: int = 100
const DEFAULT_MAX_BOMBS: int = 1
const DEFAULT_BLAST_RANGE: int = 2
const DEFAULT_MOVE_SPEED: float = 200.0

const MAX_BOMBS_CAP: int = 6
const MAX_BLAST_RANGE_CAP: int = 7
const MAX_MOVE_SPEED_CAP: float = 325.0
const OVER_CAP_COIN_BONUS: int = 15

const LEVEL_UNLOCK_TABLE: Dictionary = {
	2: {"slot": 2, "ammo": 5},
	3: {"slot": 3, "ammo": 4},
	4: {"slot": 4, "ammo": 3},
	5: {"slot": 5, "ammo": 3},
}

var game_mode: GameMode = GameMode.CAMPAIGN
var highest_stage_cleared: int = 0
var best_endless_floor: int = 0
var max_hp: int = DEFAULT_MAX_HP
var total_run_time: float = 0.0
var total_coins_collected: int = 0
var endless_bills_earned_this_run: int = 0
var campaign_bills_earned_this_run: int = 0
var endless_new_best_this_run: bool = false
var suppress_ultimate_gain: bool = false

var dollar_bills: int = 0:
	set(value):
		var clamped: int = maxi(0, value)
		if dollar_bills != clamped:
			dollar_bills = clamped
			dollar_bills_changed.emit(dollar_bills)

var campaign_juggernaut_bill_claimed: bool = false
var campaign_king_bill_claimed: bool = false
var owned_skins: Array[String] = [SkinCatalog.DEFAULT_SKIN_ID]
var equipped_skin: String = SkinCatalog.DEFAULT_SKIN_ID

var current_stage: int = 1:
	set(value):
		var clamped: int = clampi(value, 1, MAX_STAGE) if game_mode == GameMode.CAMPAIGN else maxi(1, value)
		if current_stage != clamped:
			current_stage = clamped
			stage_changed.emit(current_stage)

var coins: int = 0:
	set(value):
		var clamped: int = maxi(0, value)
		if coins != clamped:
			coins = clamped
			coins_changed.emit(coins)

var hp: int = DEFAULT_MAX_HP:
	set(value):
		var clamped: int = clampi(value, 0, max_hp)
		if hp != clamped:
			hp = clamped
			hp_changed.emit(hp, max_hp)

var level: int = 1
var xp: int = 0
var xp_to_next_level: int = BASE_XP_TO_NEXT

var max_bombs: int = DEFAULT_MAX_BOMBS:
	set(value):
		var clamped: int = clampi(value, 1, MAX_BOMBS_CAP)
		if max_bombs != clamped:
			max_bombs = clamped
			bomb_stats_changed.emit(max_bombs, blast_range)

var blast_range: int = DEFAULT_BLAST_RANGE:
	set(value):
		var clamped: int = clampi(value, 1, MAX_BLAST_RANGE_CAP)
		if blast_range != clamped:
			blast_range = clamped
			bomb_stats_changed.emit(max_bombs, blast_range)

var move_speed: float = DEFAULT_MOVE_SPEED:
	set(value):
		var clamped: float = clampf(value, 50.0, MAX_MOVE_SPEED_CAP)
		if not is_equal_approx(move_speed, clamped):
			move_speed = clamped
			move_speed_changed.emit(move_speed)

var unlocked_bomb_slots: Array[int] = [1]
var special_ammo: Dictionary = {
	2: 0,
	3: 0,
	4: 0,
	5: 0,
}
var bomb_ammo: Dictionary:
	get:
		return special_ammo
	set(value):
		special_ammo = value

var ultimate_charge: float = 0.0:
	set(value):
		var clamped: float = clampf(value, 0.0, 100.0)
		if not is_equal_approx(ultimate_charge, clamped):
			ultimate_charge = clamped
			ultimate_charge_changed.emit(ultimate_charge)


func _ready() -> void:
	_load_meta_only()


func reset_powerups(persist_to_checkpoint: bool = false) -> void:
	self.max_bombs = DEFAULT_MAX_BOMBS
	self.blast_range = DEFAULT_BLAST_RANGE
	self.move_speed = DEFAULT_MOVE_SPEED
	bomb_stats_changed.emit(max_bombs, blast_range)
	move_speed_changed.emit(move_speed)

	if persist_to_checkpoint and has_saved_run():
		var cfg := ConfigFile.new()
		if cfg.load(SAVE_PATH) == OK and cfg.has_section("checkpoint"):
			cfg.set_value("checkpoint", "max_bombs", DEFAULT_MAX_BOMBS)
			cfg.set_value("checkpoint", "blast_range", DEFAULT_BLAST_RANGE)
			cfg.set_value("checkpoint", "move_speed", DEFAULT_MOVE_SPEED)
			cfg.save(SAVE_PATH)


func reset_run() -> void:
	max_hp = DEFAULT_MAX_HP
	current_stage = 1
	coins = 0
	total_coins_collected = 0
	endless_bills_earned_this_run = 0
	campaign_bills_earned_this_run = 0
	endless_new_best_this_run = false
	total_run_time = 0.0
	hp = DEFAULT_MAX_HP
	level = 1
	xp = 0
	xp_to_next_level = BASE_XP_TO_NEXT
	reset_powerups(false)
	unlocked_bomb_slots = [1]
	special_ammo = {2: 0, 3: 0, 4: 0, 5: 0}
	ultimate_charge = 0.0

	clear_active_run_checkpoint()
	_emit_all_state_signals()
	run_reset.emit()


## Saved at once, so the menu always offers CONTINUE after a run has begun.
func start_campaign_new_run() -> void:
	game_mode = GameMode.CAMPAIGN
	reset_run()
	save_run()


func start_endless_run() -> void:
	game_mode = GameMode.ENDLESS
	max_hp = DEFAULT_MAX_HP
	current_stage = 1
	coins = 0
	total_coins_collected = 0
	total_run_time = 0.0
	hp = DEFAULT_MAX_HP
	level = 1
	xp = 0
	xp_to_next_level = BASE_XP_TO_NEXT
	reset_powerups(false)
	unlocked_bomb_slots = [1]
	special_ammo = {2: 0, 3: 0, 4: 0, 5: 0}
	ultimate_charge = 0.0
	endless_bills_earned_this_run = 0
	campaign_bills_earned_this_run = 0
	endless_new_best_this_run = false

	_emit_all_state_signals()
	run_reset.emit()


func clear_active_run_checkpoint() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	_write_meta_section(cfg)
	cfg.set_value("meta", "has_active_run", false)
	cfg.save(SAVE_PATH)


func save_run(stage_override: int = -1) -> void:
	if game_mode == GameMode.ENDLESS:
		return
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	_write_meta_section(cfg)
	cfg.set_value("meta", "has_active_run", true)

	var stage_to_save: int = clampi(stage_override, 1, MAX_STAGE) if stage_override > 0 else current_stage
	cfg.set_value("checkpoint", "current_stage", stage_to_save)
	cfg.set_value("checkpoint", "coins", coins)
	cfg.set_value("checkpoint", "total_coins_collected", total_coins_collected)
	cfg.set_value("checkpoint", "campaign_bills_earned_this_run", campaign_bills_earned_this_run)
	cfg.set_value("checkpoint", "total_run_time", total_run_time)
	cfg.set_value("checkpoint", "hp", hp)
	cfg.set_value("checkpoint", "max_hp", max_hp)
	cfg.set_value("checkpoint", "level", level)
	cfg.set_value("checkpoint", "xp", xp)
	cfg.set_value("checkpoint", "xp_to_next_level", xp_to_next_level)
	cfg.set_value("checkpoint", "max_bombs", max_bombs)
	cfg.set_value("checkpoint", "blast_range", blast_range)
	cfg.set_value("checkpoint", "move_speed", move_speed)
	cfg.set_value("checkpoint", "unlocked_bomb_slots", unlocked_bomb_slots.duplicate())
	cfg.set_value("checkpoint", "special_ammo", special_ammo.duplicate())
	cfg.set_value("checkpoint", "bomb_ammo", special_ammo.duplicate())
	cfg.set_value("checkpoint", "ultimate_charge", ultimate_charge)
	cfg.save(SAVE_PATH)


func has_saved_run() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	return bool(cfg.get_value("meta", "has_active_run", false))


func get_saved_stage() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return 1
	return clampi(int(cfg.get_value("checkpoint", "current_stage", 1)), 1, MAX_STAGE)


func load_run() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	_read_meta_section(cfg)
	if not bool(cfg.get_value("meta", "has_active_run", false)):
		return false

	game_mode = GameMode.CAMPAIGN
	max_hp = maxi(1, int(cfg.get_value("checkpoint", "max_hp", DEFAULT_MAX_HP)))
	current_stage = clampi(int(cfg.get_value("checkpoint", "current_stage", 1)), 1, MAX_STAGE)
	coins = maxi(0, int(cfg.get_value("checkpoint", "coins", 0)))
	total_coins_collected = maxi(coins, int(cfg.get_value("checkpoint", "total_coins_collected", coins)))
	endless_bills_earned_this_run = 0
	campaign_bills_earned_this_run = maxi(0, int(cfg.get_value("checkpoint", "campaign_bills_earned_this_run", 0)))
	endless_new_best_this_run = false
	total_run_time = maxf(0.0, float(cfg.get_value("checkpoint", "total_run_time", 0.0)))
	hp = clampi(int(cfg.get_value("checkpoint", "hp", max_hp)), 0, max_hp)
	level = maxi(1, int(cfg.get_value("checkpoint", "level", 1)))
	xp = maxi(0, int(cfg.get_value("checkpoint", "xp", 0)))
	xp_to_next_level = maxi(50, int(cfg.get_value("checkpoint", "xp_to_next_level", BASE_XP_TO_NEXT)))
	max_bombs = clampi(int(cfg.get_value("checkpoint", "max_bombs", DEFAULT_MAX_BOMBS)), 1, MAX_BOMBS_CAP)
	blast_range = clampi(int(cfg.get_value("checkpoint", "blast_range", DEFAULT_BLAST_RANGE)), 1, MAX_BLAST_RANGE_CAP)
	move_speed = clampf(float(cfg.get_value("checkpoint", "move_speed", DEFAULT_MOVE_SPEED)), 50.0, MAX_MOVE_SPEED_CAP)

	var saved_slots: Variant = cfg.get_value("checkpoint", "unlocked_bomb_slots", [1])
	unlocked_bomb_slots = [1]
	if saved_slots is Array:
		for s in saved_slots:
			var slot_int: int = int(s)
			if slot_int >= 1 and slot_int <= 5 and slot_int not in unlocked_bomb_slots:
				unlocked_bomb_slots.append(slot_int)
	unlocked_bomb_slots.sort()

	var saved_ammo: Variant = cfg.get_value("checkpoint", "special_ammo", null)
	if saved_ammo == null:
		saved_ammo = cfg.get_value("checkpoint", "bomb_ammo", {})
	special_ammo = {2: 0, 3: 0, 4: 0, 5: 0}
	if saved_ammo is Dictionary:
		for k in [2, 3, 4, 5]:
			if (saved_ammo as Dictionary).has(k):
				special_ammo[k] = maxi(0, int((saved_ammo as Dictionary)[k]))
			elif (saved_ammo as Dictionary).has(str(k)):
				special_ammo[k] = maxi(0, int((saved_ammo as Dictionary)[str(k)]))

	ultimate_charge = clampf(float(cfg.get_value("checkpoint", "ultimate_charge", 0.0)), 0.0, 100.0)
	_emit_all_state_signals()
	return true


func record_stage_cleared(stage_num: int) -> void:
	highest_stage_cleared = maxi(highest_stage_cleared, stage_num)


func add_coins(amount: int) -> void:
	if amount == 0:
		return
	if amount > 0:
		total_coins_collected += amount
	coins = maxi(0, coins + amount)


func spend_coins(cost: int) -> bool:
	if cost <= 0:
		return true
	if coins < cost:
		return false
	coins -= cost
	return true


func grant_bomb_up() -> bool:
	if max_bombs >= MAX_BOMBS_CAP:
		add_coins(OVER_CAP_COIN_BONUS)
		return false
	max_bombs += 1
	return true


func grant_flame_up() -> bool:
	if blast_range >= MAX_BLAST_RANGE_CAP:
		add_coins(OVER_CAP_COIN_BONUS)
		return false
	blast_range += 1
	return true


func grant_speed_boots() -> bool:
	if move_speed >= MAX_MOVE_SPEED_CAP - 0.01:
		add_coins(OVER_CAP_COIN_BONUS)
		return false
	move_speed = minf(MAX_MOVE_SPEED_CAP, move_speed + 25.0)
	return true


func add_xp(amount: int) -> void:
	if amount <= 0:
		return
	xp += amount
	var did_level: bool = false
	var slots_before: int = unlocked_bomb_slots.size()
	while xp >= xp_to_next_level:
		xp -= xp_to_next_level
		level += 1
		xp_to_next_level = maxi(50, roundi(float(xp_to_next_level) * 1.35))
		_apply_level_unlocks(level)
		did_level = true
		leveled_up.emit(level)
	if did_level:
		# A level that unlocks a new bomb gets the unlock sound instead of the
		# plain level-up jingle, so the two never play over each other.
		if unlocked_bomb_slots.size() > slots_before:
			SfxManager.play("unlock")
		else:
			SfxManager.play("level_up")
	xp_changed.emit(level, xp, xp_to_next_level)


func get_xp_percent() -> float:
	return (float(xp) / float(maxi(1, xp_to_next_level))) * 100.0


func unlock_bomb_slot(slot_number: int, starter_ammo: int = 0) -> void:
	if slot_number < 1 or slot_number > 5:
		return
	var newly_unlocked: bool = false
	if slot_number not in unlocked_bomb_slots:
		unlocked_bomb_slots.append(slot_number)
		unlocked_bomb_slots.sort()
		newly_unlocked = true
		unlocked_bomb_slots_changed.emit(unlocked_bomb_slots)
	if slot_number >= 2 and starter_ammo > 0:
		add_bomb_ammo(slot_number, starter_ammo)
	elif newly_unlocked and slot_number >= 2:
		bomb_ammo_changed.emit(slot_number, get_bomb_ammo(slot_number))


func is_bomb_slot_unlocked(slot_number: int) -> bool:
	return slot_number in unlocked_bomb_slots


func get_bomb_ammo(slot_number: int) -> int:
	if slot_number <= 1:
		return -1
	return maxi(0, int(special_ammo.get(slot_number, 0)))


func add_bomb_ammo(slot_number: int, delta_ammo: int) -> void:
	if slot_number < 2 or slot_number > 5 or delta_ammo == 0:
		return
	var updated: int = maxi(0, get_bomb_ammo(slot_number) + delta_ammo)
	special_ammo[slot_number] = updated
	bomb_ammo_changed.emit(slot_number, updated)


func can_use_bomb_slot(slot_number: int) -> bool:
	if slot_number == 1:
		return true
	return is_bomb_slot_unlocked(slot_number) and get_bomb_ammo(slot_number) > 0


func consume_bomb_ammo(slot_number: int) -> bool:
	if slot_number == 1:
		return true
	if not can_use_bomb_slot(slot_number):
		return false
	var remaining: int = maxi(0, get_bomb_ammo(slot_number) - 1)
	special_ammo[slot_number] = remaining
	bomb_ammo_changed.emit(slot_number, remaining)
	if remaining == 0:
		bomb_slot_depleted.emit(slot_number)
	return true


func add_ultimate_charge(amount: float) -> void:
	if amount <= 0.0 or suppress_ultimate_gain:
		return
	ultimate_charge = clampf(ultimate_charge + amount, 0.0, 100.0)


func consume_ultimate() -> bool:
	if ultimate_charge < 100.0 - 0.001:
		return false
	ultimate_charge = 0.0
	return true


func resupply_tactical(ammo_per_slot: int = 3, ult_bonus: float = 50.0) -> void:
	for slot_num in unlocked_bomb_slots:
		if slot_num >= 2 and slot_num <= 5:
			add_bomb_ammo(slot_num, ammo_per_slot)
	add_ultimate_charge(ult_bonus)


func _apply_level_unlocks(new_level: int) -> void:
	if LEVEL_UNLOCK_TABLE.has(new_level):
		var info: Dictionary = LEVEL_UNLOCK_TABLE[new_level]
		unlock_bomb_slot(int(info["slot"]), int(info["ammo"]))


func add_dollar_bills(amount: int, count_toward_endless_run: bool = false) -> void:
	if amount <= 0:
		return
	if count_toward_endless_run:
		endless_bills_earned_this_run += amount
	elif game_mode == GameMode.CAMPAIGN:
		campaign_bills_earned_this_run += amount
	dollar_bills += amount
	save_meta()


func record_endless_floor_cleared(floor_num: int) -> void:
	var safe_floor: int = maxi(0, floor_num)
	if safe_floor > best_endless_floor:
		best_endless_floor = safe_floor
		endless_new_best_this_run = true
	save_meta()


func get_affordable_unowned_skin_count() -> int:
	var count: int = 0
	for skin in SkinCatalog.get_all_skins():
		var skin_id: String = str(skin["id"])
		var cost: int = int(skin["cost"])
		if not is_skin_owned(skin_id) and dollar_bills >= cost:
			count += 1
	return count


func is_skin_owned(skin_id: String) -> bool:
	return skin_id == SkinCatalog.DEFAULT_SKIN_ID or skin_id in owned_skins


func buy_skin(skin_id: String) -> bool:
	if not SkinCatalog.has_skin(skin_id) or is_skin_owned(skin_id):
		return false
	var cost: int = SkinCatalog.get_cost(skin_id)
	if dollar_bills < cost:
		return false
	if cost > 0:
		dollar_bills -= cost
	owned_skins.append(skin_id)
	equipped_skin = skin_id
	save_meta()
	skin_changed.emit(equipped_skin)
	return true


func equip_skin(skin_id: String) -> bool:
	if not SkinCatalog.has_skin(skin_id) or not is_skin_owned(skin_id):
		return false
	if equipped_skin == skin_id:
		return true
	equipped_skin = skin_id
	save_meta()
	skin_changed.emit(equipped_skin)
	return true


func save_meta() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	_write_meta_section(cfg)
	cfg.save(SAVE_PATH)


func _write_meta_section(cfg: ConfigFile) -> void:
	cfg.set_value("meta", "highest_stage_cleared", highest_stage_cleared)
	cfg.set_value("meta", "best_endless_floor", best_endless_floor)
	cfg.set_value("meta", "dollar_bills", dollar_bills)
	cfg.set_value("meta", "campaign_juggernaut_bill_claimed", campaign_juggernaut_bill_claimed)
	cfg.set_value("meta", "campaign_king_bill_claimed", campaign_king_bill_claimed)
	cfg.set_value("meta", "owned_skins", owned_skins.duplicate())
	cfg.set_value("meta", "equipped_skin", equipped_skin)


func _read_meta_section(cfg: ConfigFile) -> void:
	highest_stage_cleared = maxi(highest_stage_cleared, int(cfg.get_value("meta", "highest_stage_cleared", 0)))
	best_endless_floor = maxi(best_endless_floor, int(cfg.get_value("meta", "best_endless_floor", 0)))
	campaign_juggernaut_bill_claimed = campaign_juggernaut_bill_claimed or bool(cfg.get_value("meta", "campaign_juggernaut_bill_claimed", false))
	campaign_king_bill_claimed = campaign_king_bill_claimed or bool(cfg.get_value("meta", "campaign_king_bill_claimed", false))

	if cfg.has_section_key("meta", "dollar_bills"):
		dollar_bills = maxi(0, int(cfg.get_value("meta", "dollar_bills", dollar_bills)))
	elif cfg.has_section_key("meta", "meta_coins"):
		var legacy_meta_coins: int = maxi(0, int(cfg.get_value("meta", "meta_coins", 0)))
		dollar_bills = ceili(float(legacy_meta_coins) / 50.0)

	var saved_skins: Variant = cfg.get_value("meta", "owned_skins", [SkinCatalog.DEFAULT_SKIN_ID])
	var normalized_skins: Array[String] = [SkinCatalog.DEFAULT_SKIN_ID]
	if saved_skins is Array:
		for entry in saved_skins:
			var sid: String = str(entry)
			if SkinCatalog.has_skin(sid) and sid not in normalized_skins:
				normalized_skins.append(sid)
	owned_skins = normalized_skins

	var saved_equipped: String = str(cfg.get_value("meta", "equipped_skin", SkinCatalog.DEFAULT_SKIN_ID))
	equipped_skin = saved_equipped if is_skin_owned(saved_equipped) else SkinCatalog.DEFAULT_SKIN_ID


func _load_meta_only() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		_read_meta_section(cfg)


func _emit_all_state_signals() -> void:
	stage_changed.emit(current_stage)
	coins_changed.emit(coins)
	dollar_bills_changed.emit(dollar_bills)
	skin_changed.emit(equipped_skin)
	hp_changed.emit(hp, max_hp)
	xp_changed.emit(level, xp, xp_to_next_level)
	bomb_stats_changed.emit(max_bombs, blast_range)
	move_speed_changed.emit(move_speed)
	unlocked_bomb_slots_changed.emit(unlocked_bomb_slots)
	for slot_num in [2, 3, 4, 5]:
		bomb_ammo_changed.emit(slot_num, get_bomb_ammo(slot_num))
	ultimate_charge_changed.emit(ultimate_charge)
