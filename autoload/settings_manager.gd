extends Node

signal settings_changed
signal screen_shake_toggled(enabled: bool)
signal touch_controls_mode_changed(mode: int)

enum TouchControlsMode {
	AUTO = 0,
	ON = 1,
	OFF = 2,
}

const SETTINGS_PATH: String = "user://settings.cfg"
const DEFAULT_WINDOW_SIZE := Vector2i(1152, 648)

var _is_loading: bool = false
var _has_saved_window_rect: bool = false
var _saved_window_size: Vector2i = DEFAULT_WINDOW_SIZE
var _saved_window_pos: Vector2i = Vector2i.ZERO

var master_volume: float = 0.85:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if is_equal_approx(master_volume, clamped) and not _is_loading:
			return
		master_volume = clamped
		_apply_bus_volume("Master", master_volume)
		if not _is_loading:
			save_settings()
			settings_changed.emit()

var bgm_volume: float = 0.65:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if is_equal_approx(bgm_volume, clamped) and not _is_loading:
			return
		bgm_volume = clamped
		_apply_bus_volume("BGM", bgm_volume)
		if not _is_loading:
			save_settings()
			settings_changed.emit()

var sfx_volume: float = 0.85:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if is_equal_approx(sfx_volume, clamped) and not _is_loading:
			return
		sfx_volume = clamped
		_apply_bus_volume("SFX", sfx_volume)
		if not _is_loading:
			save_settings()
			settings_changed.emit()

var fullscreen: bool = false:
	set(value):
		var changed: bool = (fullscreen != value)
		fullscreen = value
		_apply_window_mode(fullscreen)
		if changed and not _is_loading:
			save_settings()
			settings_changed.emit()

var screen_shake_enabled: bool = true:
	set(value):
		if screen_shake_enabled == value and not _is_loading:
			return
		screen_shake_enabled = value
		screen_shake_toggled.emit(screen_shake_enabled)
		if not _is_loading:
			save_settings()
			settings_changed.emit()

var gore_effects_enabled: bool = true:
	set(value):
		if gore_effects_enabled == value and not _is_loading:
			return
		gore_effects_enabled = value
		if not _is_loading:
			save_settings()
			settings_changed.emit()

var touch_controls_mode: int = TouchControlsMode.AUTO:
	set(value):
		var normalized: int = clampi(value, TouchControlsMode.AUTO, TouchControlsMode.OFF)
		if touch_controls_mode == normalized and not _is_loading:
			return
		touch_controls_mode = normalized
		touch_controls_mode_changed.emit(touch_controls_mode)
		if not _is_loading:
			save_settings()
			settings_changed.emit()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	load_settings()


func set_master_volume(value: float) -> void:
	master_volume = value


func set_bgm_volume(value: float) -> void:
	bgm_volume = value


func set_sfx_volume(value: float) -> void:
	sfx_volume = value


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled


func set_screen_shake_enabled(enabled: bool) -> void:
	screen_shake_enabled = enabled


func set_gore_effects_enabled(enabled: bool) -> void:
	gore_effects_enabled = enabled


func set_touch_controls_mode(mode: int) -> void:
	touch_controls_mode = mode


func cycle_touch_controls_mode(step: int = 1) -> void:
	touch_controls_mode = wrapi(touch_controls_mode + step, 0, 3)


func get_touch_controls_mode_label(mode: int = -1) -> String:
	var target: int = touch_controls_mode if mode < 0 else mode
	match target:
		TouchControlsMode.ON:
			return "ON"
		TouchControlsMode.OFF:
			return "OFF"
		_:
			return "AUTO"


static func is_touch_device() -> bool:
	if (
		OS.has_feature("android")
		or OS.has_feature("ios")
		or OS.has_feature("web_android")
		or OS.has_feature("web_ios")
	):
		return true
	if OS.has_feature("web"):
		return DisplayServer.is_touchscreen_available()
	return false


func should_show_touch_controls() -> bool:
	match touch_controls_mode:
		TouchControlsMode.ON:
			return true
		TouchControlsMode.OFF:
			return false
		_:
			return is_touch_device()


func load_settings() -> void:
	_is_loading = true
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.85)), 0.0, 1.0)
		bgm_volume = clampf(float(cfg.get_value("audio", "bgm_volume", 0.65)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
		fullscreen = bool(cfg.get_value("video", "fullscreen", false))
		screen_shake_enabled = bool(cfg.get_value("gameplay", "screen_shake_enabled", true))
		gore_effects_enabled = bool(cfg.get_value("gameplay", "gore_effects_enabled", true))
		touch_controls_mode = _parse_touch_controls_mode(cfg.get_value("controls", "touch_controls_mode", "auto"))
	else:
		master_volume = 0.85
		bgm_volume = 0.65
		sfx_volume = 0.85
		fullscreen = false
		screen_shake_enabled = true
		gore_effects_enabled = true
		touch_controls_mode = TouchControlsMode.AUTO
	apply_all()
	_is_loading = false
	save_settings()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "bgm_volume", bgm_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("gameplay", "screen_shake_enabled", screen_shake_enabled)
	cfg.set_value("gameplay", "gore_effects_enabled", gore_effects_enabled)
	cfg.set_value("controls", "touch_controls_mode", _touch_controls_mode_to_config(touch_controls_mode))
	cfg.save(SETTINGS_PATH)


static func _parse_touch_controls_mode(raw: Variant) -> int:
	if raw is int:
		return clampi(int(raw), TouchControlsMode.AUTO, TouchControlsMode.OFF)
	var text: String = str(raw).strip_edges().to_lower()
	match text:
		"on", "1":
			return TouchControlsMode.ON
		"off", "2":
			return TouchControlsMode.OFF
		_:
			return TouchControlsMode.AUTO


static func _touch_controls_mode_to_config(mode: int) -> String:
	match mode:
		TouchControlsMode.ON:
			return "on"
		TouchControlsMode.OFF:
			return "off"
		_:
			return "auto"


func apply_all() -> void:
	_ensure_audio_buses()
	_apply_bus_volume("Master", master_volume)
	_apply_bus_volume("BGM", bgm_volume)
	_apply_bus_volume("SFX", sfx_volume)
	_apply_window_mode(fullscreen)
	settings_changed.emit()


func _ensure_audio_buses() -> void:
	for bus_name in ["BGM", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _apply_bus_volume(bus_name: String, linear_val: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped: float = clampf(linear_val, 0.0, 1.0)
	if clamped <= 0.001:
		AudioServer.set_bus_mute(idx, true)
		AudioServer.set_bus_volume_db(idx, -80.0)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(clamped))


func _apply_window_mode(use_fullscreen: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var current_mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	var is_currently_fs: bool = (
		current_mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or current_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)
	if use_fullscreen and not is_currently_fs:
		if not _is_loading and current_mode == DisplayServer.WINDOW_MODE_WINDOWED:
			var win_size: Vector2i = DisplayServer.window_get_size()
			if win_size.x > 0 and win_size.y > 0:
				_saved_window_size = win_size
				_saved_window_pos = DisplayServer.window_get_position()
				_has_saved_window_rect = true
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not use_fullscreen and is_currently_fs:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		if _has_saved_window_rect:
			DisplayServer.window_set_size(_saved_window_size)
			DisplayServer.window_set_position(_saved_window_pos)
		else:
			_restore_centered_default_window()


func _restore_centered_default_window() -> void:
	var screen_idx: int = DisplayServer.window_get_current_screen()
	var usable_rect: Rect2i = DisplayServer.screen_get_usable_rect(screen_idx)
	var target_size: Vector2i = DEFAULT_WINDOW_SIZE
	if usable_rect.size.x > 0 and usable_rect.size.y > 0:
		target_size = Vector2i(
			mini(DEFAULT_WINDOW_SIZE.x, usable_rect.size.x),
			mini(DEFAULT_WINDOW_SIZE.y, usable_rect.size.y)
		)
		var centered_pos: Vector2i = usable_rect.position + (usable_rect.size - target_size) / 2
		DisplayServer.window_set_size(target_size)
		DisplayServer.window_set_position(centered_pos)
	else:
		DisplayServer.window_set_size(target_size)
