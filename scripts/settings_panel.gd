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
@onready var gore_toggle: CheckButton = $Root/Center/Window/Body/GoreToggle
@onready var touch_controls_button: Button = $Root/Center/Window/Body/TouchControlsButton
@onready var touch_controls_value: Label = $Root/Center/Window/Body/TouchControlsButton/ValueLabel
@onready var close_button: Button = $Root/Center/Window/Body/Footer/CloseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	master_slider.value_changed.connect(_on_master_changed)
	bgm_slider.value_changed.connect(_on_bgm_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	shake_toggle.toggled.connect(_on_shake_toggled)
	gore_toggle.toggled.connect(_on_gore_toggled)
	touch_controls_button.pressed.connect(_on_touch_controls_pressed)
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

	sync_from_settings(false)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var focused: Control = get_viewport().gui_get_focus_owner()
	var is_left: bool = event.is_action_pressed("ui_left", true) or event.is_action_pressed("move_left", true)
	var is_right: bool = event.is_action_pressed("ui_right", true) or event.is_action_pressed("move_right", true)
	if not is_left and not is_right:
		return

	# Keyboard/d-pad nudges a focused slider in 5% steps (arrows, A/D);
	# the slider itself keeps 1% steps so mouse dragging stays precise.
	if focused is HSlider and _sliders().has(focused):
		var slider: HSlider = focused
		var delta_step: float = -KEY_STEP if is_left else KEY_STEP
		slider.value = snappedf(slider.value + delta_step, KEY_STEP)
		get_viewport().set_input_as_handled()
	elif focused is CheckButton and _toggles().has(focused):
		if not event.is_echo():
			var toggle: CheckButton = focused
			toggle.button_pressed = not toggle.button_pressed
		get_viewport().set_input_as_handled()
	elif focused == touch_controls_button:
		if not event.is_echo():
			SfxManager.play("ui_click")
			SettingsManager.cycle_touch_controls_mode(-1 if is_left else 1)
			_sync_touch_controls_ui()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()


func open_panel() -> void:
	sync_from_settings(true)
	visible = true
	master_slider.grab_focus()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func sync_from_settings(sync_fullscreen_from_window: bool = false) -> void:
	_syncing_ui = true
	master_slider.value = SettingsManager.master_volume
	master_value.text = _percent(SettingsManager.master_volume)
	bgm_slider.value = SettingsManager.bgm_volume
	bgm_value.text = _percent(SettingsManager.bgm_volume)
	sfx_slider.value = SettingsManager.sfx_volume
	sfx_value.text = _percent(SettingsManager.sfx_volume)
	fullscreen_toggle.button_pressed = _get_live_fullscreen_state() if sync_fullscreen_from_window else SettingsManager.fullscreen
	shake_toggle.button_pressed = SettingsManager.screen_shake_enabled
	gore_toggle.button_pressed = SettingsManager.gore_effects_enabled
	_sync_touch_controls_ui()
	_syncing_ui = false


func _get_live_fullscreen_state() -> bool:
	if DisplayServer.get_name() == "headless":
		return SettingsManager.fullscreen
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_MINIMIZED:
		return SettingsManager.fullscreen
	return (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)


func _on_window_size_changed() -> void:
	if not visible:
		return
	_syncing_ui = true
	fullscreen_toggle.button_pressed = _get_live_fullscreen_state()
	_syncing_ui = false


func _sliders() -> Array:
	return [master_slider, bgm_slider, sfx_slider]


func _toggles() -> Array:
	return [fullscreen_toggle, shake_toggle, gore_toggle]


func _focus_order() -> Array:
	return [master_slider, bgm_slider, sfx_slider, fullscreen_toggle, shake_toggle, gore_toggle, touch_controls_button, close_button]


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


func _on_gore_toggled(enabled: bool) -> void:
	if _syncing_ui:
		return
	SfxManager.play("ui_click")
	SettingsManager.set_gore_effects_enabled(enabled)


func _on_touch_controls_pressed() -> void:
	if _syncing_ui:
		return
	SfxManager.play("ui_click")
	SettingsManager.cycle_touch_controls_mode(1)
	_sync_touch_controls_ui()


func _sync_touch_controls_ui() -> void:
	if touch_controls_value == null:
		return
	touch_controls_value.text = SettingsManager.get_touch_controls_mode_label()
	match SettingsManager.touch_controls_mode:
		SettingsManager.TouchControlsMode.ON:
			touch_controls_value.add_theme_color_override("font_color", Color("#ffd23f"))
		SettingsManager.TouchControlsMode.OFF:
			touch_controls_value.add_theme_color_override("font_color", Color("#8b95a5"))
		_:
			touch_controls_value.add_theme_color_override("font_color", Color("#7ef0ff"))


func _on_close_pressed() -> void:
	SfxManager.play("ui_click")
	close_panel()
