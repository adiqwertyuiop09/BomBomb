class_name SkipButton
extends Button
## The one SKIP button for every cutscene, in the bottom right corner. Works by
## click, tap, Enter and Escape. It takes no focus: Space drops bombs, so a press
## meant for the game must not skip a scene.

signal skipped

const UI_THEME: Theme = preload("res://resources/ui/bombomb_theme.tres")


func _init() -> void:
	theme = UI_THEME
	text = "SKIP  >"
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(124.0, 52.0)
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -156.0
	offset_top = -80.0
	offset_right = -32.0
	offset_bottom = -28.0
	pressed.connect(_skip)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var key := event as InputEventKey
	var is_enter: bool = key != null and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER]
	if is_enter or event.is_action_pressed("pause_game"):
		get_viewport().set_input_as_handled()
		_skip()


func _skip() -> void:
	SfxManager.play("ui_click")
	skipped.emit()
