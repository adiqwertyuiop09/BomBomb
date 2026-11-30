class_name VictoryOverlay
extends CanvasLayer

signal play_again_requested
signal main_menu_requested

@onready var rank_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/RankBadge/RankValue
@onready var time_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/TimeRow/TimeValue
@onready var level_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/LevelRow/LevelValue
@onready var coins_value_label: Label = $Backdrop/CenterBox/Card/Margin/VBox/StatsBox/CoinsRow/CoinValueGroup/CoinsValue
@onready var play_again_button: Button = $Backdrop/CenterBox/Card/Margin/VBox/ButtonsRow/PlayAgainButton
@onready var main_menu_button: Button = $Backdrop/CenterBox/Card/Margin/VBox/ButtonsRow/MainMenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_style_buttons()
	if play_again_button != null:
		play_again_button.pressed.connect(_on_play_again_pressed)
	if main_menu_button != null:
		main_menu_button.pressed.connect(_on_main_menu_pressed)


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
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	GameState.reset_run()
	play_again_requested.emit()


func _on_main_menu_pressed() -> void:
	SfxManager.play("ui_click")
	visible = false
	get_tree().paused = false
	main_menu_requested.emit()


func _style_buttons() -> void:
	if play_again_button != null:
		var p_norm := _make_box(Color(0.149, 0.235, 0.329, 1.0), Color(0.961, 0.741, 0.2, 1.0), 2)
		var p_hov := _make_box(Color(0.204, 0.314, 0.439, 1.0), Color(1.0, 0.878, 0.49, 1.0), 2)
		play_again_button.add_theme_stylebox_override("normal", p_norm)
		play_again_button.add_theme_stylebox_override("hover", p_hov)
		play_again_button.add_theme_stylebox_override("focus", p_hov)
		play_again_button.add_theme_color_override("font_color", Color("#ffffff"))

	if main_menu_button != null:
		var m_norm := _make_box(Color(0.106, 0.141, 0.2, 1.0), Color(0.278, 0.365, 0.478, 1.0), 1)
		var m_hov := _make_box(Color(0.149, 0.2, 0.278, 1.0), Color(0.412, 0.529, 0.678, 1.0), 1)
		main_menu_button.add_theme_stylebox_override("normal", m_norm)
		main_menu_button.add_theme_stylebox_override("hover", m_hov)
		main_menu_button.add_theme_stylebox_override("focus", m_hov)
		main_menu_button.add_theme_color_override("font_color", Color("#dce6f5"))


static func _make_box(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb
