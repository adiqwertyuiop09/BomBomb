class_name GameOverOverlay
extends CanvasLayer
## End-of-run overlay. Styling comes from res://resources/ui/bombomb_theme.tres.
## main.gd calls show_game_over() / hide_overlay() and listens for the
## retry_stage_requested / new_run_requested / main_menu_requested signals.

signal retry_stage_requested
signal new_run_requested
signal main_menu_requested

## Reason strings come from main.gd in upper case; show them as plain lines.
## Anything not listed is shown as passed in.
const REASON_TEXT: Dictionary = {
	"OUT OF HEARTS": "Out of hearts",
	"TIME EXPIRED (00:00)": "Out of time",
	"DEFEATED IN THE ARENA": "Defeated",
}

@onready var title_label: Label = $Root/Layout/Column/TitleLabel
@onready var reason_label: Label = $Root/Layout/Column/ReasonLabel
@onready var stage_value_label: Label = $Root/Layout/Column/Stats/StageStat/StageValue
@onready var coins_value_label: Label = $Root/Layout/Column/Stats/CoinsStat/CoinValueGroup/CoinsValue
@onready var retry_stage_button: Button = $Root/Layout/Column/ButtonsBox/RetryStageButton
@onready var new_run_button: Button = $Root/Layout/Column/ButtonsBox/NewRunButton
@onready var main_menu_button: Button = $Root/Layout/Column/ButtonsBox/MainMenuButton


func _ready() -> void:
	visible = false
	retry_stage_button.pressed.connect(_on_retry_stage_pressed)
	new_run_button.pressed.connect(_on_new_run_pressed)
	main_menu_button.pressed.connect(_on_main_menu_pressed)
	MenuFocus.follow_mouse(_menu_buttons())


func show_game_over(stage_reached: int, coins_earned: int, reason_text: String = "DEFEATED IN THE ARENA", is_victory: bool = false) -> void:
	title_label.text = "ARENA CLEARED" if is_victory else "GAME OVER"
	title_label.theme_type_variation = &"AccentTitleLabel" if is_victory else &"DangerTitleLabel"
	reason_label.text = str(REASON_TEXT.get(reason_text, reason_text))
	stage_value_label.text = str(maxi(1, stage_reached))
	coins_value_label.text = str(maxi(0, coins_earned))

	# After a win there is no stage to retry, so NEW RUN takes the lead.
	retry_stage_button.visible = not is_victory
	new_run_button.theme_type_variation = &"PrimaryButton" if is_victory else &""
	new_run_button.custom_minimum_size.y = 52.0 if is_victory else 44.0

	visible = true
	MenuFocus.chain(_menu_buttons())
	(new_run_button if is_victory else retry_stage_button).grab_focus()


func hide_overlay() -> void:
	visible = false


func _menu_buttons() -> Array:
	return [retry_stage_button, new_run_button, main_menu_button]


## Picking any option cuts the game over jingle instead of letting it play
## on into the next stage or the main menu.
func _stop_jingle() -> void:
	SfxManager.stop("game_over")


func _on_retry_stage_pressed() -> void:
	_stop_jingle()
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	retry_stage_requested.emit()


func _on_new_run_pressed() -> void:
	_stop_jingle()
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	GameState.reset_run()
	new_run_requested.emit()


func _on_main_menu_pressed() -> void:
	_stop_jingle()
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	main_menu_requested.emit()
