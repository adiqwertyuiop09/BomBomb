class_name GameOverOverlay
extends CanvasLayer

signal retry_stage_requested
signal new_run_requested

@onready var title_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/TitleLabel
@onready var reason_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/ReasonLabel
@onready var stage_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/StageRow/StageValue
@onready var coins_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/CoinsRow/CoinValueGroup/CoinsValue
@onready var retry_stage_button: Button = $Backdrop/CenterBox/Card/Margin/VBox/ButtonsRow/RetryStageButton
@onready var new_run_button: Button = $Backdrop/CenterBox/Card/Margin/VBox/ButtonsRow/NewRunButton


func _ready() -> void:
	visible = false
	if retry_stage_button != null:
		retry_stage_button.pressed.connect(_on_retry_stage_pressed)
	if new_run_button != null:
		new_run_button.pressed.connect(_on_new_run_pressed)


func show_game_over(stage_reached: int, coins_earned: int, reason_text: String = "DEFEATED IN THE ARENA", is_victory: bool = false) -> void:
	if title_label != null:
		title_label.text = "ARENA CLEARED!" if is_victory else "GAME OVER"
		if title_label.label_settings != null:
			title_label.label_settings.font_color = Color("#ffd15c") if is_victory else Color("#ff4d5e")

	if reason_label != null:
		reason_label.text = reason_text

	if stage_value_label != null:
		stage_value_label.text = "Stage %d" % maxi(1, stage_reached)

	if coins_value_label != null:
		coins_value_label.text = str(maxi(0, coins_earned))

	if retry_stage_button != null:
		retry_stage_button.visible = not is_victory
		retry_stage_button.text = "Retry Stage"

	if new_run_button != null:
		new_run_button.text = "New Run"

	visible = true
	if not is_victory and retry_stage_button != null:
		retry_stage_button.grab_focus()
	elif new_run_button != null:
		new_run_button.grab_focus()


func hide_overlay() -> void:
	visible = false


func _on_retry_stage_pressed() -> void:
	visible = false
	retry_stage_requested.emit()


func _on_new_run_pressed() -> void:
	visible = false
	GameState.reset_run()
	new_run_requested.emit()
