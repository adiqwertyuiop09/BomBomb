class_name ContentWarning
extends CanvasLayer
## 18+ notice over the main menu. Shown once each time the game is started,
## not when returning to the menu from a run.

signal accepted

static var _shown_this_session: bool = false

@onready var gore_toggle: CheckButton = $Root/Center/Column/GoreToggle
@onready var accept_button: Button = $Root/Center/Column/AcceptButton
@onready var quit_button: Button = $Root/Center/Column/QuitButton


func _ready() -> void:
	visible = not _shown_this_session
	if not visible:
		return
	gore_toggle.button_pressed = SettingsManager.gore_effects_enabled
	gore_toggle.toggled.connect(_on_gore_toggled)
	accept_button.pressed.connect(_on_accept_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	# A browser tab cannot be quit from inside the game.
	quit_button.visible = not OS.has_feature("web")

	var controls: Array = [gore_toggle, accept_button, quit_button]
	MenuFocus.follow_mouse(controls)
	MenuFocus.chain(controls)


func grab_initial_focus() -> void:
	accept_button.grab_focus()


func _on_gore_toggled(enabled: bool) -> void:
	SfxManager.play("ui_click")
	SettingsManager.set_gore_effects_enabled(enabled)


func _on_accept_pressed() -> void:
	SfxManager.play("ui_click")
	_shown_this_session = true
	visible = false
	accepted.emit()


func _on_quit_pressed() -> void:
	SfxManager.play("ui_click")
	get_tree().quit()
