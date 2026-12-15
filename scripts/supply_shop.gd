class_name SupplyShop
extends CanvasLayer
## Between-stage shop. Styling comes from res://resources/ui/bombomb_theme.tres.
## main.gd calls open_shop() / close_shop() and listens for continue_pressed.
## Prices, caps and purchase effects are unchanged from the original shop.

signal continue_pressed

const COST_MEDKIT: int = 40
const COST_BOMB_UP: int = 50
const COST_FLAME_UP: int = 50
const COST_SPEED_BOOTS: int = 45
const COST_RESUPPLY: int = 35
const OPEN_INPUT_COOLDOWN_MS: int = 350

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
@onready var btn_bomb_up: Button = $Root/Center/Window/Body/ItemBombUp/BuyButton
@onready var btn_flame_up: Button = $Root/Center/Window/Body/ItemFlameUp/BuyButton
@onready var btn_speed: Button = $Root/Center/Window/Body/ItemSpeed/BuyButton
@onready var btn_resupply: Button = $Root/Center/Window/Body/ItemResupply/BuyButton


func _ready() -> void:
	visible = false
	btn_medkit.pressed.connect(_on_buy_medkit)
	btn_bomb_up.pressed.connect(_on_buy_bomb_up)
	btn_flame_up.pressed.connect(_on_buy_flame_up)
	btn_speed.pressed.connect(_on_buy_speed)
	btn_resupply.pressed.connect(_on_buy_resupply)
	continue_button.pressed.connect(_on_continue_pressed)
	MenuFocus.follow_mouse(_focus_order())
	MenuFocus.chain(_focus_order())

	GameState.coins_changed.connect(_on_state_changed_int)
	GameState.dollar_bills_changed.connect(_on_state_changed_int)
	GameState.hp_changed.connect(_on_state_changed_hp)
	GameState.bomb_stats_changed.connect(_on_state_changed_bombs)
	GameState.move_speed_changed.connect(_on_state_changed_float)
	GameState.ultimate_charge_changed.connect(_on_state_changed_float)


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
	refresh_shop_ui()
	visible = true
	# NEXT STAGE first, so mashing ENTER after a stage never spends coins.
	continue_button.grab_focus()


func close_shop() -> void:
	_is_closing = false
	visible = false


func _is_in_open_cooldown() -> bool:
	return Time.get_ticks_msec() - _opened_at_ms < OPEN_INPUT_COOLDOWN_MS


func refresh_shop_ui() -> void:
	coins_label.text = str(GameState.coins)
	bills_label.text = "+1 BILL EARNED  •  WALLET: %d" % GameState.dollar_bills

	var hp_full: bool = GameState.hp >= GameState.max_hp
	_set_price(btn_medkit, COST_MEDKIT, "FULL" if hp_full else "")

	var bombs_capped: bool = GameState.max_bombs >= GameState.MAX_BOMBS_CAP
	_set_price(btn_bomb_up, COST_BOMB_UP, "MAXED" if bombs_capped else "")

	var range_capped: bool = GameState.blast_range >= GameState.MAX_BLAST_RANGE_CAP
	_set_price(btn_flame_up, COST_FLAME_UP, "MAXED" if range_capped else "")

	var speed_capped: bool = GameState.move_speed >= GameState.MAX_MOVE_SPEED_CAP - 0.01
	_set_price(btn_speed, COST_SPEED_BOOTS, "MAXED" if speed_capped else "")

	var has_special_unlocked: bool = GameState.unlocked_bomb_slots.size() > 1
	var ult_full: bool = GameState.ultimate_charge >= 100.0 - 0.01
	var nothing_needed: bool = (not has_special_unlocked) and ult_full
	_set_price(btn_resupply, COST_RESUPPLY, "FULL" if nothing_needed else "")


## A price button shows the coin sprite and the cost. If the item can't be
## bought any more it shows the reason instead (FULL / MAXED) with no coin.
## Too expensive keeps the price visible but disabled (dimmed by the theme).
func _set_price(btn: Button, cost: int, blocked_text: String) -> void:
	if blocked_text.is_empty():
		btn.text = str(cost)
		btn.icon = TEX_COIN
		btn.disabled = GameState.coins < cost
	else:
		btn.text = blocked_text
		btn.icon = null
		btn.disabled = true


func _focus_order() -> Array:
	return [btn_medkit, btn_bomb_up, btn_flame_up, btn_speed, btn_resupply, continue_button]


func _on_buy_medkit() -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	if GameState.hp >= GameState.max_hp:
		return
	if GameState.spend_coins(COST_MEDKIT):
		SfxManager.play("shop_buy")
		GameState.hp = mini(GameState.max_hp, GameState.hp + 1)
		GameState.save_run(_next_checkpoint_stage)
		refresh_shop_ui()


func _on_buy_bomb_up() -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	if GameState.max_bombs >= GameState.MAX_BOMBS_CAP:
		return
	if GameState.spend_coins(COST_BOMB_UP):
		SfxManager.play("shop_buy")
		GameState.max_bombs += 1
		GameState.save_run(_next_checkpoint_stage)
		refresh_shop_ui()


func _on_buy_flame_up() -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	if GameState.blast_range >= GameState.MAX_BLAST_RANGE_CAP:
		return
	if GameState.spend_coins(COST_FLAME_UP):
		SfxManager.play("shop_buy")
		GameState.blast_range += 1
		GameState.save_run(_next_checkpoint_stage)
		refresh_shop_ui()


func _on_buy_speed() -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	if GameState.move_speed >= GameState.MAX_MOVE_SPEED_CAP - 0.01:
		return
	if GameState.spend_coins(COST_SPEED_BOOTS):
		SfxManager.play("shop_buy")
		GameState.move_speed = minf(GameState.MAX_MOVE_SPEED_CAP, GameState.move_speed + 25.0)
		GameState.save_run(_next_checkpoint_stage)
		refresh_shop_ui()


func _on_buy_resupply() -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	if GameState.spend_coins(COST_RESUPPLY):
		SfxManager.play("shop_buy")
		GameState.resupply_tactical(3, 50.0)
		GameState.save_run(_next_checkpoint_stage)
		refresh_shop_ui()


func _on_continue_pressed() -> void:
	if not visible or _is_closing or _is_in_open_cooldown():
		return
	_is_closing = true
	SfxManager.play("ui_click")
	visible = false
	continue_pressed.emit()


func _on_state_changed_int(_val: int) -> void:
	if visible:
		refresh_shop_ui()


func _on_state_changed_hp(_hp: int, _max_hp: int) -> void:
	if visible:
		refresh_shop_ui()


func _on_state_changed_bombs(_max_bombs: int, _blast_range: int) -> void:
	if visible:
		refresh_shop_ui()


func _on_state_changed_float(_val: float) -> void:
	if visible:
		refresh_shop_ui()
