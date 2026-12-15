class_name SupplyShop
extends CanvasLayer
## Between-stage shop. Styling comes from res://resources/ui/bombomb_theme.tres.
## main.gd calls open_shop() / close_shop() and listens for continue_pressed.
## Offers Medkits and individual special bomb ammo packs (stat upgrades drop from bricks).

signal continue_pressed

const COST_MEDKIT: int = 40
const MAX_SPECIAL_AMMO_CAP: int = 15
const OPEN_INPUT_COOLDOWN_MS: int = 350

const BOMB_SHOP_CONFIG: Dictionary = {
	2: {"pack": 3, "cost": 35, "unlock_level": 2, "effect": "Piercing blast"},
	3: {"pack": 3, "cost": 45, "unlock_level": 3, "effect": "Chills & slows enemies"},
	4: {"pack": 2, "cost": 55, "unlock_level": 4, "effect": "Lingering fire zone"},
	5: {"pack": 2, "cost": 60, "unlock_level": 5, "effect": "Manual detonation"},
}

const TEX_COIN: Texture2D = preload("res://assets/sprites/icon_coin.png")

var _opened_at_ms: int = 0
var _is_closing: bool = false
var _next_checkpoint_stage: int = 1

@onready var header_label: Label = $Root/Center/Window/Body/Header/HeaderText/HeaderTitle
@onready var endless_status_row: HBoxContainer = $Root/Center/Window/Body/Header/HeaderText/EndlessStatusRow
@onready var bills_label: Label = $Root/Center/Window/Body/Header/HeaderText/EndlessStatusRow/BillsPill/PillRow/BillsLabel
@onready var boss_warning_label: Label = $Root/Center/Window/Body/Header/HeaderText/EndlessStatusRow/BossWarningLabel
@onready var coins_label: Label = $Root/Center/Window/Body/Header/CoinsBadge/CoinsValue
@onready var continue_button: Button = $Root/Center/Window/Body/Footer/ContinueButton

@onready var btn_medkit: Button = $Root/Center/Window/Body/ItemMedkit/BuyButton
@onready var btn_spike: Button = $Root/Center/Window/Body/ItemSpike/BuyButton
@onready var btn_frost: Button = $Root/Center/Window/Body/ItemFrost/BuyButton
@onready var btn_napalm: Button = $Root/Center/Window/Body/ItemNapalm/BuyButton
@onready var btn_remote: Button = $Root/Center/Window/Body/ItemRemote/BuyButton

@onready var desc_spike: Label = $Root/Center/Window/Body/ItemSpike/DescLabel
@onready var desc_frost: Label = $Root/Center/Window/Body/ItemFrost/DescLabel
@onready var desc_napalm: Label = $Root/Center/Window/Body/ItemNapalm/DescLabel
@onready var desc_remote: Label = $Root/Center/Window/Body/ItemRemote/DescLabel


func _ready() -> void:
	visible = false
	btn_medkit.pressed.connect(_on_buy_medkit)
	btn_spike.pressed.connect(_buy_bomb_ammo.bind(2))
	btn_frost.pressed.connect(_buy_bomb_ammo.bind(3))
	btn_napalm.pressed.connect(_buy_bomb_ammo.bind(4))
	btn_remote.pressed.connect(_buy_bomb_ammo.bind(5))
	continue_button.pressed.connect(_on_continue_pressed)
	MenuFocus.follow_mouse(_focus_order())
	MenuFocus.chain(_focus_order())

	GameState.coins_changed.connect(_on_state_changed_int)
	GameState.dollar_bills_changed.connect(_on_state_changed_int)
	GameState.hp_changed.connect(_on_state_changed_hp)
	GameState.bomb_ammo_changed.connect(_on_bomb_ammo_changed)
	GameState.unlocked_bomb_slots_changed.connect(_on_unlocked_bomb_slots_changed)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _is_in_open_cooldown() and event.is_action_pressed("ui_accept", true):
		get_viewport().set_input_as_handled()


func open_shop(cleared_stage: int) -> void:
	_is_closing = false
	_opened_at_ms = Time.get_ticks_msec()
	var is_endless: bool = (GameState.game_mode == GameState.GameMode.ENDLESS)
	_next_checkpoint_stage = (cleared_stage + 1) if is_endless else mini(cleared_stage + 1, GameState.MAX_STAGE)
	header_label.text = ("FLOOR %d CLEARED" if is_endless else "STAGE %d CLEARED") % cleared_stage
	continue_button.text = "NEXT FLOOR" if is_endless else "NEXT STAGE"
	endless_status_row.visible = is_endless
	var next_is_boss: bool = is_endless and ((cleared_stage + 1) % 5 == 0)
	boss_warning_label.visible = next_is_boss
	if next_is_boss:
		boss_warning_label.text = "NEXT: BOSS ON FLOOR %d" % (cleared_stage + 1)
	_refresh_ui()
	visible = true
	# NEXT STAGE first, so mashing ENTER after a stage never spends coins.
	continue_button.grab_focus()


func close_shop() -> void:
	_is_closing = false
	visible = false


func refresh_shop_ui() -> void:
	_refresh_ui()


func _is_in_open_cooldown() -> bool:
	return Time.get_ticks_msec() - _opened_at_ms < OPEN_INPUT_COOLDOWN_MS


func _refresh_ui() -> void:
	coins_label.text = str(GameState.coins)
	bills_label.text = "+1 BILL EARNED  •  WALLET: %d" % GameState.dollar_bills

	var hp_full: bool = GameState.hp >= GameState.max_hp
	_set_price(btn_medkit, COST_MEDKIT, hp_full, "FULL")

	var bomb_rows: Dictionary = {
		2: {"btn": btn_spike, "desc": desc_spike},
		3: {"btn": btn_frost, "desc": desc_frost},
		4: {"btn": btn_napalm, "desc": desc_napalm},
		5: {"btn": btn_remote, "desc": desc_remote},
	}
	for slot in [2, 3, 4, 5]:
		var cfg: Dictionary = BOMB_SHOP_CONFIG[slot]
		var pack: int = int(cfg["pack"])
		var cost: int = int(cfg["cost"])
		var unlock_level: int = int(cfg["unlock_level"])
		var effect: String = str(cfg["effect"])
		var row_nodes: Dictionary = bomb_rows[slot]
		var btn: Button = row_nodes["btn"]
		var desc_lbl: Label = row_nodes["desc"]

		if not GameState.is_bomb_slot_unlocked(slot):
			desc_lbl.text = "%s  •  Unlocks at LVL %d" % [effect, unlock_level]
			_set_price(btn, cost, true, "LVL %d" % unlock_level)
		else:
			var ammo: int = GameState.get_bomb_ammo(slot)
			desc_lbl.text = "+%d ammo (%s)  •  Stock: %d/%d" % [pack, effect, ammo, MAX_SPECIAL_AMMO_CAP]
			_set_price(btn, cost, ammo >= MAX_SPECIAL_AMMO_CAP, "MAXED")


## A price button shows the coin sprite and the cost. If the item can't be
## bought any more it shows the reason instead (FULL / MAXED / LVL N) with no coin.
## Too expensive keeps the price visible but disabled (dimmed by the theme).
func _set_price(btn: Button, cost: int, is_blocked: bool, blocked_text: String = "") -> void:
	if not is_blocked:
		btn.text = str(cost)
		btn.icon = TEX_COIN
		btn.disabled = GameState.coins < cost
	else:
		btn.text = blocked_text
		btn.icon = null
		btn.disabled = true


func _focus_order() -> Array:
	return [btn_medkit, btn_spike, btn_frost, btn_napalm, btn_remote, continue_button]


func _on_buy_medkit() -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	if GameState.hp >= GameState.max_hp:
		return
	if GameState.spend_coins(COST_MEDKIT):
		SfxManager.play("shop_buy")
		GameState.hp = mini(GameState.max_hp, GameState.hp + 1)
		GameState.save_run(_next_checkpoint_stage)
		_refresh_ui()


func _buy_bomb_ammo(slot: int) -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	if not BOMB_SHOP_CONFIG.has(slot) or not GameState.is_bomb_slot_unlocked(slot):
		return
	var ammo: int = GameState.get_bomb_ammo(slot)
	if ammo >= MAX_SPECIAL_AMMO_CAP:
		return
	var cfg: Dictionary = BOMB_SHOP_CONFIG[slot]
	var cost: int = int(cfg["cost"])
	var pack: int = int(cfg["pack"])
	if GameState.spend_coins(cost):
		GameState.add_bomb_ammo(slot, mini(pack, MAX_SPECIAL_AMMO_CAP - ammo))
		SfxManager.play("shop_buy")
		GameState.save_run(_next_checkpoint_stage)
		_refresh_ui()


func _on_continue_pressed() -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	_is_closing = true
	SfxManager.play("ui_click")
	visible = false
	continue_pressed.emit()


func _on_state_changed_int(_val: int) -> void:
	if visible:
		_refresh_ui()


func _on_state_changed_hp(_hp: int, _max_hp: int) -> void:
	if visible:
		_refresh_ui()


func _on_bomb_ammo_changed(_slot_number: int, _ammo: int) -> void:
	if visible:
		_refresh_ui()


func _on_unlocked_bomb_slots_changed(_slots: Array[int]) -> void:
	if visible:
		_refresh_ui()
