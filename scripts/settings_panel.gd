class_name SettingsPanel
extends CanvasLayer

signal closed

var _syncing_ui: bool = false
var _last_sfx_preview_msec: int = -9999

@onready var settings_card: PanelContainer = $Backdrop/CenterBox/SettingsCard
@onready var title_label: Label = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/TitleLabel
@onready var master_title: Label = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/MasterRow/MasterTitle
@onready var master_slider: HSlider = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/MasterRow/MasterSlider
@onready var master_value: Label = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/MasterRow/MasterValue
@onready var bgm_title: Label = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/BgmRow/BgmTitle
@onready var bgm_slider: HSlider = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/BgmRow/BgmSlider
@onready var bgm_value: Label = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/BgmRow/BgmValue
@onready var sfx_title: Label = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/SfxRow/SfxTitle
@onready var sfx_slider: HSlider = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/SfxRow/SfxSlider
@onready var sfx_value: Label = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/SlidersBox/SfxRow/SfxValue
@onready var fullscreen_toggle: CheckButton = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/TogglesBox/FullscreenToggle
@onready var shake_toggle: CheckButton = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/TogglesBox/ShakeToggle
@onready var controls_panel: PanelContainer = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/ControlsPanel
@onready var controls_label: Label = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/ControlsPanel/ControlsLabel
@onready var close_button: Button = $Backdrop/CenterBox/SettingsCard/Margin/MainVBox/FooterRow/CloseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_apply_styles()

	if master_slider != null:
		master_slider.value_changed.connect(_on_master_changed)
	if bgm_slider != null:
		bgm_slider.value_changed.connect(_on_bgm_changed)
	if sfx_slider != null:
		sfx_slider.value_changed.connect(_on_sfx_changed)
	if fullscreen_toggle != null:
		fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	if shake_toggle != null:
		shake_toggle.toggled.connect(_on_shake_toggled)
	if close_button != null:
		close_button.pressed.connect(_on_close_pressed)

	sync_from_settings()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause_game"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()


func open_panel() -> void:
	sync_from_settings()
	visible = true
	if close_button != null:
		close_button.grab_focus()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func sync_from_settings() -> void:
	_syncing_ui = true
	if master_slider != null:
		master_slider.value = SettingsManager.master_volume
	if master_value != null:
		master_value.text = "%d%%" % roundi(SettingsManager.master_volume * 100.0)

	if bgm_slider != null:
		bgm_slider.value = SettingsManager.bgm_volume
	if bgm_value != null:
		bgm_value.text = "%d%%" % roundi(SettingsManager.bgm_volume * 100.0)

	if sfx_slider != null:
		sfx_slider.value = SettingsManager.sfx_volume
	if sfx_value != null:
		sfx_value.text = "%d%%" % roundi(SettingsManager.sfx_volume * 100.0)

	if fullscreen_toggle != null:
		fullscreen_toggle.button_pressed = SettingsManager.fullscreen
	if shake_toggle != null:
		shake_toggle.button_pressed = SettingsManager.screen_shake_enabled
	_syncing_ui = false


func _on_master_changed(val: float) -> void:
	if master_value != null:
		master_value.text = "%d%%" % roundi(val * 100.0)
	if _syncing_ui:
		return
	SettingsManager.set_master_volume(val)


func _on_bgm_changed(val: float) -> void:
	if bgm_value != null:
		bgm_value.text = "%d%%" % roundi(val * 100.0)
	if _syncing_ui:
		return
	SettingsManager.set_bgm_volume(val)


func _on_sfx_changed(val: float) -> void:
	if sfx_value != null:
		sfx_value.text = "%d%%" % roundi(val * 100.0)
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


func _apply_styles() -> void:
	if settings_card != null:
		var outer := _make_box(Color("#0d131d"), Color("#f5bd33"), 2, 8, 0, 0)
		outer.shadow_size = 18
		outer.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
		settings_card.add_theme_stylebox_override("panel", outer)

	if title_label != null:
		title_label.label_settings = _make_label_settings(24, Color("#ffd95a"))

	for lbl in [master_title, bgm_title, sfx_title]:
		if lbl != null:
			lbl.label_settings = _make_label_settings(14, Color("#d6e0ee"))

	for v_lbl in [master_value, bgm_value, sfx_value]:
		if v_lbl != null:
			v_lbl.label_settings = _make_label_settings(14, Color("#7de2ff"))

	for tog in [fullscreen_toggle, shake_toggle]:
		if tog != null:
			var tog_box := _make_box(Color("#131c28"), Color("#2c3d54"), 1, 6, 12, 6)
			var tog_hov := _make_box(Color("#1a2738"), Color("#4f688a"), 1, 6, 12, 6)
			tog.add_theme_stylebox_override("normal", tog_box)
			tog.add_theme_stylebox_override("pressed", tog_box)
			tog.add_theme_stylebox_override("hover", tog_hov)
			tog.add_theme_stylebox_override("hover_pressed", tog_hov)
			tog.add_theme_stylebox_override("focus", tog_hov)
			tog.add_theme_color_override("font_color", Color("#e2e8f0"))
			tog.add_theme_color_override("font_pressed_color", Color("#ffd95a"))
			tog.add_theme_color_override("font_hover_color", Color("#ffffff"))

	if controls_panel != null:
		controls_panel.add_theme_stylebox_override("panel", _make_box(Color("#101722"), Color("#253447"), 1, 6, 12, 10))
	if controls_label != null:
		controls_label.label_settings = _make_label_settings(12, Color("#a3b5cc"))

	if close_button != null:
		var btn_norm := _make_box(Color("#1f3046"), Color("#f5bd33"), 2, 6, 22, 8)
		var btn_hov := _make_box(Color("#2a415e"), Color("#ffe57f"), 2, 6, 22, 8)
		close_button.add_theme_stylebox_override("normal", btn_norm)
		close_button.add_theme_stylebox_override("hover", btn_hov)
		close_button.add_theme_stylebox_override("focus", btn_hov)
		close_button.add_theme_color_override("font_color", Color("#ffffff"))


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
