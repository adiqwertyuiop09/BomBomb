class_name SettingsPanel
extends CanvasLayer
## Settings overlay shared by the main menu and the pause menu.
## Styling comes from res://resources/ui/bombomb_theme.tres; values are read
## from and written to the SettingsManager autoload.

signal closed

const KEY_STEP: float = 0.05

var _syncing_ui: bool = false
var _last_sfx_preview_msec: int = -9999

@onready var master_slider: HSlider = $Root/Center/Window/Body/MasterRow/MasterSlider
@onready var master_value: Label = $Root/Center/Window/Body/MasterRow/MasterValue
@onready var bgm_slider: HSlider = $Root/Center/Window/Body/BgmRow/BgmSlider
@onready var bgm_value: Label = $Root/Center/Window/Body/BgmRow/BgmValue
@onready var sfx_slider: HSlider = $Root/Center/Window/Body/SfxRow/SfxSlider
@onready var sfx_value: Label = $Root/Center/Window/Body/SfxRow/SfxValue
@onready var fullscreen_toggle: CheckButton = $Root/Center/Window/Body/FullscreenToggle
@onready var shake_toggle: CheckButton = $Root/Center/Window/Body/ShakeToggle
@onready var close_button: Button = $Root/Center/Window/Body/Footer/CloseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	master_slider.value_changed.connect(_on_master_changed)
	bgm_slider.value_changed.connect(_on_bgm_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	shake_toggle.toggled.connect(_on_shake_toggled)
	close_button.pressed.connect(_on_close_pressed)

	# A focused slider row gets the same marker as a focused button:
	# the accent bar on the left and an accent label.
	for slider in _sliders():
		slider.focus_entered.connect(_set_row_focus.bind(slider, true))
		slider.focus_exited.connect(_set_row_focus.bind(slider, false))
	MenuFocus.follow_mouse(_focus_order())
	MenuFocus.chain(_focus_order())
	# Fullscreen can also change outside this menu (OS shortcuts, window
	# snapping); keep the toggle honest whenever the window size changes.
	get_tree().root.size_changed.connect(_on_window_size_changed)

	sync_from_settings()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Keyboard/d-pad nudges a focused slider in 5% steps (arrows, A/D);
	# the slider itself keeps 1% steps so mouse dragging stays precise.
	var focused: Control = get_viewport().gui_get_focus_owner()
	if not (focused is HSlider and _sliders().has(focused)):
		return
	var slider: HSlider = focused
	if event.is_action_pressed("ui_left", true) or event.is_action_pressed("move_left", true):
		slider.value = snappedf(slider.value - KEY_STEP, KEY_STEP)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right", true) or event.is_action_pressed("move_right", true):
		slider.value = snappedf(slider.value + KEY_STEP, KEY_STEP)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()


func open_panel() -> void:
	sync_from_settings()
	visible = true
	master_slider.grab_focus()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func sync_from_settings() -> void:
	_sync_fullscreen_with_window()
	_syncing_ui = true
	master_slider.value = SettingsManager.master_volume
	master_value.text = _percent(SettingsManager.master_volume)
	bgm_slider.value = SettingsManager.bgm_volume
	bgm_value.text = _percent(SettingsManager.bgm_volume)
	sfx_slider.value = SettingsManager.sfx_volume
	sfx_value.text = _percent(SettingsManager.sfx_volume)
	fullscreen_toggle.button_pressed = SettingsManager.fullscreen
	shake_toggle.button_pressed = SettingsManager.screen_shake_enabled
	_syncing_ui = false


## If the window is (or isn't) fullscreen for a reason other than this menu,
## treat the real window as the truth: update the saved setting to match.
func _sync_fullscreen_with_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_MINIMIZED:
		return
	var actual_fs: bool = (mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	if actual_fs != SettingsManager.fullscreen:
		SettingsManager.set_fullscreen(actual_fs)


func _on_window_size_changed() -> void:
	if not visible:
		return
	_sync_fullscreen_with_window()
	_syncing_ui = true
	fullscreen_toggle.button_pressed = SettingsManager.fullscreen
	_syncing_ui = false


func _sliders() -> Array:
	return [master_slider, bgm_slider, sfx_slider]


func _focus_order() -> Array:
	return [master_slider, bgm_slider, sfx_slider, fullscreen_toggle, shake_toggle, close_button]


func _set_row_focus(slider: HSlider, focused: bool) -> void:
	var row: Node = slider.get_parent()
	(row.get_node("Bar") as CanvasItem).self_modulate.a = 1.0 if focused else 0.0
	(row.get_child(1) as Label).theme_type_variation = &"AccentLabel" if focused else &""


static func _percent(val: float) -> String:
	return "%d%%" % roundi(val * 100.0)


func _on_master_changed(val: float) -> void:
	master_value.text = _percent(val)
	if _syncing_ui:
		return
	SettingsManager.set_master_volume(val)


func _on_bgm_changed(val: float) -> void:
	bgm_value.text = _percent(val)
	if _syncing_ui:
		return
	SettingsManager.set_bgm_volume(val)


func _on_sfx_changed(val: float) -> void:
	sfx_value.text = _percent(val)
	if _syncing_ui:
		return
	SettingsManager.set_sfx_volume(val)
	var now_msec: int = Time.get_ticks_msec()
	if now_msec - _last_sfx_preview_msec >= 115:
		_last_sfx_preview_msec = now_msec
		SfxManager.play("ui_click")


func _on_fullscreen_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	SfxManager.play("ui_click")
	SettingsManager.set_fullscreen(enabled)


func _on_shake_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	SfxManager.play("ui_click")
	SettingsManager.set_screen_shake_enabled(enabled)


func _on_close_pressed() -> void:
	SfxManager.play("ui_click")
	close_panel()
