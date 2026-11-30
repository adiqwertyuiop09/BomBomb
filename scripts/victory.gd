class_name VictoryOverlay
extends CanvasLayer

signal play_again_requested

@onready var rank_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/RankBadge/RankValue
@onready var time_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/TimeRow/TimeValue
@onready var level_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/LevelRow/LevelValue
@onready var coins_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/CoinsRow/CoinValueGroup/CoinsValue
@onready var play_again_button: Button = $Backdrop/CenterBox/Card/Margin/VBox/PlayAgainButton


func _ready() -> void:
	visible = false
	if play_again_button != null:
		play_again_button.pressed.connect(_on_play_again_pressed)


func show_victory(total_time_sec: float, final_level: int, coins_collected: int, remaining_hp: int) -> void:
	var rank_letter: String = calculate_rank(total_time_sec, remaining_hp)

	if rank_value_label != null:
		rank_value_label.text = "RANK  %s" % rank_letter
		if rank_value_label.label_settings != null:
			rank_value_label.label_settings.font_color = _color_for_rank(rank_letter)

	if time_value_label != null:
		var total_int: int = maxi(0, roundi(total_time_sec))
		var mins: int = floori(float(total_int) / 60.0)
		var secs: int = total_int % 60
		time_value_label.text = "%02d:%02d" % [mins, secs]

	if level_value_label != null:
		level_value_label.text = "LVL %d" % maxi(1, final_level)

	if coins_value_label != null:
		coins_value_label.text = str(maxi(0, coins_collected))

	visible = true
	if play_again_button != null:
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


static func _color_for_rank(rank_letter: String) -> Color:
	match rank_letter:
		"S":
			return Color("#ffe047")
		"A":
			return Color("#5cf2b2")
		"B":
			return Color("#6cc4ff")
		_:
			return Color("#cbd5e1")


func _on_play_again_pressed() -> void:
	visible = false
	GameState.reset_run()
	play_again_requested.emit()
