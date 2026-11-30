class_name GameOverOverlay
extends CanvasLayer

signal retry_stage_requested
signal new_run_requested
signal main_menu_requested

@onready var title_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/TitleLabel
@onready var reason_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/ReasonLabel
@onready var stage_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/StageRow/StageValue
@onready var coins_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/CoinsRow/CoinValueGroup/CoinsValue
@onready var retry_stage_button: Button = $Backdrop/CenterBox/Card/Margin/VBox/ButtonsRow/RetryStageButton
@onready var new_run_button: Button = $Backdrop/CenterBox/Card/Margin/VBox/ButtonsRow/NewRunButton
@onready var main_menu_button: Button = $Backdrop/CenterBox/Card/Margin/VBox/ButtonsRow/MainMenuButton


func _ready() -> void:
	visible = false
	_style_main_menu_button()
	if retry_stage_button != null:
		retry_stage_button.pressed.connect(_on_retry_stage_pressed)
	if new_run_button != null:
		new_run_button.pressed.connect(_on_new_run_pressed)
	if main_menu_button != null:
		main_menu_button.pressed.connect(_on_main_menu_pressed)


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

	if main_menu_button != null:
		main_menu_button.text = "Main Menu"

	visible = true
	if not is_victory and retry_stage_button != null:
		retry_stage_button.grab_focus()
	elif new_run_button != null:
		new_run_button.grab_focus()


func hide_overlay() -> void:
	visible = false


func _on_retry_stage_pressed() -> void:
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	retry_stage_requested.emit()


func _on_new_run_pressed() -> void:
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	GameState.reset_run()
	new_run_requested.emit()


func _on_main_menu_pressed() -> void:
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	main_menu_requested.emit()


func _style_main_menu_button() -> void:
	if main_menu_button == null:
		return
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.106, 0.141, 0.2, 1.0)
	norm.border_color = Color(0.278, 0.365, 0.478, 1.0)
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(6)
	norm.content_margin_left = 12.0
	norm.content_margin_right = 12.0
	norm.content_margin_top = 8.0
	norm.content_margin_bottom = 8.0

	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(0.149, 0.2, 0.278, 1.0)
	hov.border_color = Color(0.412, 0.529, 0.678, 1.0)
	hov.set_border_width_all(1)
	hov.set_corner_radius_all(6)
	hov.content_margin_left = 12.0
	hov.content_margin_right = 12.0
	hov.content_margin_top = 8.0
	hov.content_margin_bottom = 8.0

	main_menu_button.add_theme_stylebox_override("normal", norm)
	main_menu_button.add_theme_stylebox_override("hover", hov)
	main_menu_button.add_theme_stylebox_override("focus", hov)
