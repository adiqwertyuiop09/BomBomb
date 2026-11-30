class_name SupplyShop
extends CanvasLayer

signal continue_pressed

const COST_MEDKIT: int = 40
const COST_BOMB_UP: int = 50
const COST_FLAME_UP: int = 50
const COST_SPEED_BOOTS: int = 45
const COST_RESUPPLY: int = 35

@onready var header_label: Label = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/HeaderRow/HeaderTitle
@onready var coins_label: Label = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/HeaderRow/CoinsBadge/CoinsValue
@onready var cards_row: HBoxContainer = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/CardsRow
@onready var continue_button: Button = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/ContinueButton

@onready var btn_medkit: Button = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/CardsRow/CardMedkit/CardMargin/CardVBox/BuyButton
@onready var btn_bomb_up: Button = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/CardsRow/CardBombUp/CardMargin/CardVBox/BuyButton
@onready var btn_flame_up: Button = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/CardsRow/CardFlameUp/CardMargin/CardVBox/BuyButton
@onready var btn_speed: Button = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/CardsRow/CardSpeed/CardMargin/CardVBox/BuyButton
@onready var btn_resupply: Button = $Backdrop/CenterBox/ShopPanel/Margin/MainVBox/CardsRow/CardResupply/CardMargin/CardVBox/BuyButton


func _ready() -> void:
	visible = false
	if btn_medkit != null:
		btn_medkit.pressed.connect(_on_buy_medkit)
	if btn_bomb_up != null:
		btn_bomb_up.pressed.connect(_on_buy_bomb_up)
	if btn_flame_up != null:
		btn_flame_up.pressed.connect(_on_buy_flame_up)
	if btn_speed != null:
		btn_speed.pressed.connect(_on_buy_speed)
	if btn_resupply != null:
		btn_resupply.pressed.connect(_on_buy_resupply)
	if continue_button != null:
		continue_button.pressed.connect(_on_continue_pressed)

	GameState.coins_changed.connect(_on_state_changed_int)
	GameState.hp_changed.connect(_on_state_changed_hp)
	GameState.bomb_stats_changed.connect(_on_state_changed_bombs)
	GameState.move_speed_changed.connect(_on_state_changed_float)
	GameState.ultimate_charge_changed.connect(_on_state_changed_float)


func open_shop(cleared_stage: int) -> void:
	if header_label != null:
		header_label.text = "SUPPLY SHOP — STAGE %d CLEARED" % cleared_stage
	refresh_shop_ui()
	visible = true
	if continue_button != null:
		continue_button.grab_focus()


func close_shop() -> void:
	visible = false


func refresh_shop_ui() -> void:
	if coins_label != null:
		coins_label.text = str(GameState.coins)

	if btn_medkit != null:
		var hp_full: bool = GameState.hp >= GameState.max_hp
		btn_medkit.text = "FULL HP" if hp_full else "%d Coins" % COST_MEDKIT
		btn_medkit.disabled = hp_full or GameState.coins < COST_MEDKIT

	if btn_bomb_up != null:
		var bombs_capped: bool = GameState.max_bombs >= GameState.MAX_BOMBS_CAP
		btn_bomb_up.text = "MAXED (%d)" % GameState.MAX_BOMBS_CAP if bombs_capped else "%d Coins" % COST_BOMB_UP
		btn_bomb_up.disabled = bombs_capped or GameState.coins < COST_BOMB_UP

	if btn_flame_up != null:
		var range_capped: bool = GameState.blast_range >= GameState.MAX_BLAST_RANGE_CAP
		btn_flame_up.text = "MAXED (%d)" % GameState.MAX_BLAST_RANGE_CAP if range_capped else "%d Coins" % COST_FLAME_UP
		btn_flame_up.disabled = range_capped or GameState.coins < COST_FLAME_UP

	if btn_speed != null:
		var speed_capped: bool = GameState.move_speed >= GameState.MAX_MOVE_SPEED_CAP - 0.01
		btn_speed.text = "MAXED" if speed_capped else "%d Coins" % COST_SPEED_BOOTS
		btn_speed.disabled = speed_capped or GameState.coins < COST_SPEED_BOOTS

	if btn_resupply != null:
		var has_special_unlocked: bool = GameState.unlocked_bomb_slots.size() > 1
		var ult_full: bool = GameState.ultimate_charge >= 100.0 - 0.01
		var nothing_needed: bool = (not has_special_unlocked) and ult_full
		btn_resupply.text = "FULL" if nothing_needed else "%d Coins" % COST_RESUPPLY
		btn_resupply.disabled = nothing_needed or GameState.coins < COST_RESUPPLY


func _on_buy_medkit() -> void:
	if GameState.hp >= GameState.max_hp:
		return
	if GameState.spend_coins(COST_MEDKIT):
		SfxManager.play("shop_buy")
		GameState.hp = mini(GameState.max_hp, GameState.hp + 1)
		refresh_shop_ui()


func _on_buy_bomb_up() -> void:
	if GameState.max_bombs >= GameState.MAX_BOMBS_CAP:
		return
	if GameState.spend_coins(COST_BOMB_UP):
		SfxManager.play("shop_buy")
		GameState.max_bombs += 1
		refresh_shop_ui()


func _on_buy_flame_up() -> void:
	if GameState.blast_range >= GameState.MAX_BLAST_RANGE_CAP:
		return
	if GameState.spend_coins(COST_FLAME_UP):
		SfxManager.play("shop_buy")
		GameState.blast_range += 1
		refresh_shop_ui()


func _on_buy_speed() -> void:
	if GameState.move_speed >= GameState.MAX_MOVE_SPEED_CAP - 0.01:
		return
	if GameState.spend_coins(COST_SPEED_BOOTS):
		SfxManager.play("shop_buy")
		GameState.move_speed = minf(GameState.MAX_MOVE_SPEED_CAP, GameState.move_speed + 25.0)
		refresh_shop_ui()


func _on_buy_resupply() -> void:
	if GameState.spend_coins(COST_RESUPPLY):
		SfxManager.play("shop_buy")
		GameState.resupply_tactical(3, 50.0)
		refresh_shop_ui()


func _on_continue_pressed() -> void:
	SfxManager.play("ui_click")
	visible = false
	GameState.save_run()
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
