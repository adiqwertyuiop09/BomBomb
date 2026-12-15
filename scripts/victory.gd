class_name VictoryOverlay
extends CanvasLayer
## Campaign-complete overlay. Styling comes from res://resources/ui/bombomb_theme.tres;
## the rank letter uses the TitleLogo style, the screen's one display element.
## main.gd calls show_victory() / hide_overlay() and listens for
## play_again_requested / main_menu_requested.

signal play_again_requested
signal main_menu_requested

@onready var subtitle_label: Label = $Root/Layout/Column/SubtitleLabel
@onready var rank_value_label: TitleLogo = $Root/Layout/Column/Results/RankStat/RankValue
@onready var time_value_label: Label = $Root/Layout/Column/Results/TimeStat/TimeValue
@onready var level_value_label: Label = $Root/Layout/Column/Results/LevelStat/LevelValue
@onready var coins_value_label: Label = $Root/Layout/Column/Results/CoinsStat/CoinValueGroup/CoinsValue
@onready var bonus_badge: Label = $Root/Layout/Column/BillsStat/HeaderRow/BonusBadge
@onready var bills_value_label: Label = $Root/Layout/Column/BillsStat/ValueRow/BillsValue
@onready var wallet_label: Label = $Root/Layout/Column/BillsStat/ValueRow/WalletLabel
@onready var play_again_button: Button = $Root/Layout/Column/ButtonsBox/PlayAgainButton
@onready var main_menu_button: Button = $Root/Layout/Column/ButtonsBox/MainMenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	play_again_button.pressed.connect(_on_play_again_pressed)
	main_menu_button.pressed.connect(_on_main_menu_pressed)
	MenuFocus.follow_mouse(_menu_buttons())


func show_victory(total_time_sec: float, final_level: int, coins_collected: int, remaining_hp: int) -> void:
	subtitle_label.text = "All %d stages cleared" % GameState.MAX_STAGE
	rank_value_label.text = calculate_rank(total_time_sec, remaining_hp)

	var total_int: int = maxi(0, roundi(total_time_sec))
	var mins: int = floori(float(total_int) / 60.0)
	var secs: int = total_int % 60
	time_value_label.text = "%02d:%02d" % [mins, secs]
	level_value_label.text = str(maxi(1, final_level))
	coins_value_label.text = str(maxi(0, coins_collected))

	var earned: int = maxi(0, GameState.campaign_bills_earned_this_run)
	var wallet: int = maxi(0, GameState.dollar_bills)
	bonus_badge.visible = earned > 0
	bills_value_label.text = ("+%d" % earned) if earned > 0 else ("%d" % wallet)
	wallet_label.visible = earned > 0
	if earned > 0:
		wallet_label.text = "(WALLET %d)" % wallet

	visible = true
	MenuFocus.chain(_menu_buttons())
	play_again_button.grab_focus()


func hide_overlay() -> void:
	visible = false


static func calculate_rank(total_time_sec: float, remaining_hp: int) -> String:
	if (total_time_sec <= 600.0 and remaining_hp >= 3) or (total_time_sec <= 480.0 and remaining_hp >= 2):
		return "S"
	if (total_time_sec <= 900.0 and remaining_hp >= 2) or (total_time_sec <= 1100.0 and remaining_hp >= 3):
		return "A"
	if total_time_sec <= 1260.0 or remaining_hp >= 2:
		return "B"
	return "C"


func _menu_buttons() -> Array:
	return [play_again_button, main_menu_button]


func _on_play_again_pressed() -> void:
	SfxManager.stop_jingle()
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	GameState.reset_run()
	play_again_requested.emit()


func _on_main_menu_pressed() -> void:
	SfxManager.stop_jingle()
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	main_menu_requested.emit()
