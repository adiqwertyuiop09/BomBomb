class_name PauseMenu
extends CanvasLayer

signal resumed
signal restart_stage_requested
signal main_menu_requested

@onready var pause_card: PanelContainer = $Backdrop/CenterBox/PauseCard
@onready var title_label: Label = $Backdrop/CenterBox/PauseCard/Margin/MainVBox/TitleLabel
@onready var stage_label: Label = $Backdrop/CenterBox/PauseCard/Margin/MainVBox/StageSubtitle
@onready var resume_button: Button = $Backdrop/CenterBox/PauseCard/Margin/MainVBox/ButtonsBox/ResumeButton
@onready var tutorial_button: Button = $Backdrop/CenterBox/PauseCard/Margin/MainVBox/ButtonsBox/TutorialButton
@onready var settings_button: Button = $Backdrop/CenterBox/PauseCard/Margin/MainVBox/ButtonsBox/SettingsButton
@onready var restart_button: Button = $Backdrop/CenterBox/PauseCard/Margin/MainVBox/ButtonsBox/RestartStageButton
@onready var main_menu_button: Button = $Backdrop/CenterBox/PauseCard/Margin/MainVBox/ButtonsBox/MainMenuButton
@onready var tutorial_panel: TutorialPanel = $TutorialPanel
@onready var settings_panel: SettingsPanel = $SettingsPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_apply_styles()

	if resume_button != null:
		resume_button.pressed.connect(_on_resume_pressed)
	if tutorial_button != null:
		tutorial_button.pressed.connect(_on_tutorial_pressed)
	if settings_button != null:
		settings_button.pressed.connect(_on_settings_pressed)
	if restart_button != null:
		restart_button.pressed.connect(_on_restart_pressed)
	if main_menu_button != null:
		main_menu_button.pressed.connect(_on_main_menu_pressed)

	if tutorial_panel != null:
		tutorial_panel.closed.connect(_on_subpanel_closed.bind("tutorial"))
	if settings_panel != null:
		settings_panel.closed.connect(_on_subpanel_closed.bind("settings"))


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if is_subpanel_open():
		return
	if event.is_action_pressed("pause_game"):
		get_viewport().set_input_as_handled()
		_on_resume_pressed()


func is_subpanel_open() -> bool:
	var tut_open: bool = tutorial_panel != null and tutorial_panel.visible
	var set_open: bool = settings_panel != null and settings_panel.visible
	return tut_open or set_open


func open_pause_menu() -> void:
	if stage_label != null:
		stage_label.text = "STAGE %d  •  GAME PAUSED" % GameState.current_stage
	if tutorial_panel != null:
		tutorial_panel.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	visible = true
	get_tree().paused = true
	if resume_button != null:
		resume_button.grab_focus()


func close_pause_menu() -> void:
	if tutorial_panel != null:
		tutorial_panel.visible = false
	if settings_panel != null:
		settings_panel.visible = false
	visible = false
	get_tree().paused = false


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
	if GameState.hp > 0:
		GameState.save_run()
	close_pause_menu()
	main_menu_requested.emit()


func _on_subpanel_closed(which: String) -> void:
	if which == "tutorial" and tutorial_button != null:
		tutorial_button.grab_focus()
	elif which == "settings" and settings_button != null:
		settings_button.grab_focus()


func _apply_styles() -> void:
	if pause_card != null:
		var outer := _make_box(Color("#0d131d"), Color("#f5bd33"), 2, 8, 0, 0)
		outer.shadow_size = 18
		outer.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
		pause_card.add_theme_stylebox_override("panel", outer)

	if title_label != null:
		title_label.label_settings = _make_label_settings(30, Color("#ffd95a"))
	if stage_label != null:
		stage_label.label_settings = _make_label_settings(13, Color("#7de2ff"))

	_style_button(resume_button, true)
	_style_button(tutorial_button, false)
	_style_button(settings_button, false)
	_style_button(restart_button, false)
	_style_button(main_menu_button, false)


static func _style_button(btn: Button, primary: bool) -> void:
	if btn == null:
		return
	var norm: StyleBoxFlat = _make_box(
		Color("#1f3046") if primary else Color("#141d2a"),
		Color("#f5bd33") if primary else Color("#2f4057"),
		2 if primary else 1,
		6,
		16,
		8
	)
	var hov: StyleBoxFlat = _make_box(
		Color("#2a415e") if primary else Color("#1c293b"),
		Color("#ffe57f") if primary else Color("#567296"),
		2 if primary else 1,
		6,
		16,
		8
	)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_color_override("font_color", Color("#ffffff") if primary else Color("#dce6f5"))
	btn.add_theme_font_size_override("font_size", 15)


static func _make_box(bg: Color, border: Color, bw: int, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	return sb


static func _make_label_settings(sz: int, col: Color) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font_size = sz
	ls.font_color = col
	ls.outline_size = 2
	ls.outline_color = Color("#070b10")
	return ls
