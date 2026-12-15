class_name PauseMenu
extends CanvasLayer
## In-game pause overlay. Styling comes from res://resources/ui/bombomb_theme.tres.
## main.gd drives it through open_pause_menu() / close_pause_menu() and the
## resumed / restart_stage_requested / main_menu_requested signals.

signal resumed
signal restart_stage_requested
signal main_menu_requested

@onready var stage_label: Label = $Root/Layout/Column/StageLabel
@onready var resume_button: Button = $Root/Layout/Column/ButtonsBox/ResumeButton
@onready var tutorial_button: Button = $Root/Layout/Column/ButtonsBox/TutorialButton
@onready var settings_button: Button = $Root/Layout/Column/ButtonsBox/SettingsButton
@onready var restart_button: Button = $Root/Layout/Column/ButtonsBox/RestartStageButton
@onready var main_menu_button: Button = $Root/Layout/Column/ButtonsBox/MainMenuButton
@onready var tutorial_panel: TutorialPanel = $TutorialPanel
@onready var settings_panel: SettingsPanel = $SettingsPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	resume_button.pressed.connect(_on_resume_pressed)
	tutorial_button.pressed.connect(_on_tutorial_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	main_menu_button.pressed.connect(_on_main_menu_pressed)
	MenuFocus.follow_mouse(_menu_buttons())

	if tutorial_panel != null:
		tutorial_panel.closed.connect(_on_subpanel_closed.bind("tutorial"))
	if settings_panel != null:
		settings_panel.closed.connect(_on_subpanel_closed.bind("settings"))


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if is_subpanel_open():
		return
	# ESC (pause_game) or controller B (ui_cancel) resumes.
	if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_resume_pressed()


func is_subpanel_open() -> bool:
	var tut_open: bool = tutorial_panel != null and tutorial_panel.visible
	var set_open: bool = settings_panel != null and settings_panel.visible
	return tut_open or set_open


func open_pause_menu() -> void:
	var is_endless: bool = (GameState.game_mode == GameState.GameMode.ENDLESS)
	stage_label.text = ("FLOOR %d" if is_endless else "STAGE %d") % GameState.current_stage
	restart_button.text = "RESTART RUN" if is_endless else "RESTART STAGE"
	if tutorial_panel != null:
		tutorial_panel.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	visible = true
	get_tree().paused = true
	MenuFocus.chain(_menu_buttons())
	resume_button.grab_focus()


func close_pause_menu() -> void:
	if tutorial_panel != null:
		tutorial_panel.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	visible = false
	get_tree().paused = false


func _menu_buttons() -> Array:
	return [resume_button, tutorial_button, settings_button, restart_button, main_menu_button]


func _on_resume_pressed() -> void:
	SfxManager.play("ui_click")
	close_pause_menu()
	resumed.emit()


func _on_tutorial_pressed() -> void:
	SfxManager.play("ui_click")
	if tutorial_panel != null:
		tutorial_panel.open_panel(0)


func _on_settings_pressed() -> void:
	SfxManager.play("ui_click")
	if settings_panel != null:
		settings_panel.open_panel()


func _on_restart_pressed() -> void:
	SfxManager.play("ui_click")
	close_pause_menu()
	restart_stage_requested.emit()


func _on_main_menu_pressed() -> void:
	SfxManager.play("ui_click")
	if GameState.game_mode == GameState.GameMode.CAMPAIGN and GameState.hp > 0:
		GameState.save_run()
	close_pause_menu()
	main_menu_requested.emit()


func _on_subpanel_closed(which: String) -> void:
	if which == "tutorial":
		tutorial_button.grab_focus()
	elif which == "settings":
		settings_button.grab_focus()
