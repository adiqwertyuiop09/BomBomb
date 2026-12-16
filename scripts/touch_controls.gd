class_name TouchControls
extends CanvasLayer
## Multi-touch gameplay overlay for mobile web and touchscreens.
## Combines a KISS-style Virtual Joystick (tracked by finger touch index) with
## TouchScreenButton action pads (BOMB, DET C4/ULT, SWAP, PAUSE) so steering
## with the left thumb never interferes with tapping actions on the right.

const BOMB_SHORT_NAMES: Array[String] = [
	"CLASSIC",
	"SPIKE",
	"FROST",
	"NAPALM",
	"C4",
]

const MOVEMENT_ACTIONS: Array[StringName] = [
	&"move_up",
	&"move_down",
	&"move_left",
	&"move_right",
]

const JOYSTICK_DEFAULT_BASE_RADIUS: float = 74.0
const JOYSTICK_DEFAULT_KNOB_RADIUS: float = 30.0
const JOYSTICK_GRAB_PADDING: float = 14.0
const JOYSTICK_DEADZONE: float = 0.20
## sin(22.5 deg) splits the wheel into 8 symmetric cardinal + diagonal sectors
## for Bomberman grid movement and diagonal corner sliding.
const JOYSTICK_AXIS_THRESHOLD: float = 0.3827

const JOYSTICK_KNOB_IDLE_MODULATE := Color(1.0, 1.0, 1.0, 0.94)
const JOYSTICK_KNOB_ACTIVE_MODULATE := Color(1.18, 1.10, 0.78, 1.0)
const JOYSTICK_BASE_ACTIVE_MODULATE := Color(1.08, 1.08, 1.14, 1.0)

const BOMB_SIZE := Vector2i(104, 104)
const DET_ULT_SIZE := Vector2i(78, 78)
const SWAP_SIZE := Vector2i(84, 54)
const PAUSE_SIZE := Vector2i(88, 44)

const NORMAL_FILL := Color(0.08, 0.11, 0.16, 0.46)
const NORMAL_BORDER := Color(0.34, 0.44, 0.56, 0.72)
const NORMAL_HILITE := Color(0.66, 0.78, 0.90, 0.34)
const NORMAL_SHADOW := Color(0.02, 0.04, 0.06, 0.52)

const PRESSED_FILL := Color(0.28, 0.23, 0.09, 0.80)
const PRESSED_BORDER := Color(1.0, 0.8235, 0.2471, 0.96)
const PRESSED_HILITE := Color(1.0, 0.96, 0.76, 0.72)

const BOMB_NORMAL_FILL := Color(0.24, 0.10, 0.08, 0.54)
const BOMB_NORMAL_BORDER := Color(0.96, 0.60, 0.22, 0.86)
const BOMB_PRESSED_FILL := Color(0.46, 0.22, 0.08, 0.84)

const C4_FILL := Color(0.32, 0.07, 0.10, 0.66)
const C4_BORDER := Color(0.95, 0.28, 0.32, 0.94)

const ULT_READY_FILL := Color(0.32, 0.25, 0.06, 0.70)
const ULT_READY_BORDER := Color(1.0, 0.84, 0.22, 0.98)

const SWAP_ACTIVE_FILL := Color(0.08, 0.16, 0.22, 0.54)
const SWAP_ACTIVE_BORDER := Color(0.30, 0.78, 0.94, 0.82)

const NON_GAMEPLAY_OVERLAY_NAMES: Array[String] = [
	"PauseMenu",
	"SupplyShop",
	"GameOver",
	"Victory",
	"BloodScreen",
	"ContentWarning",
	"SkinShopPanel",
	"SettingsPanel",
	"TutorialPanel",
]

var _emulate_touch_from_mouse: bool = false
var _seen_native_touch: bool = false
var _cached_slot_index: int = 0
var _ult_pulse_time: float = 0.0
var _det_ult_visual_state: int = -1 # 0=idle, 1=c4_armed, 2=ult_ready
var _swap_usable_state: bool = false

# Independent multi-touch steering state for the left virtual joystick.
var _joystick_touch_index: int = -1
var _mouse_joystick_active: bool = false
var _joystick_pressed_actions: Dictionary = {
	&"move_up": false,
	&"move_down": false,
	&"move_left": false,
	&"move_right": false,
}

# Tracks dynamically dispatched actions so press/release stay paired and never stick.
var _held_swap_action: StringName = &""
var _held_det_ult_action: StringName = &""
var _native_pressed_buttons: Dictionary = {} # TouchScreenButton -> bool

# Desktop mouse-preview fallback when Touch Controls = ON and Emulate Touch From Mouse is OFF.
var _mouse_pressed_button: TouchScreenButton = null
var _mouse_held_action: StringName = &""

var _tex_det_idle: ImageTexture
var _tex_det_c4: ImageTexture
var _tex_det_ult: ImageTexture
var _tex_det_pressed: ImageTexture
var _tex_swap_dim: ImageTexture
var _tex_swap_active: ImageTexture
var _tex_swap_pressed: ImageTexture

var _action_buttons: Array[TouchScreenButton] = []
var _button_sizes: Dictionary = {} # TouchScreenButton -> Vector2

@onready var root_control: Control = $Root
@onready var virtual_joystick: Node2D = $Root/BottomLeftAnchor/VirtualJoystick
@onready var joystick_base: Sprite2D = $Root/BottomLeftAnchor/VirtualJoystick/JoystickBase
@onready var joystick_knob: Sprite2D = $Root/BottomLeftAnchor/VirtualJoystick/JoystickKnob

@onready var btn_bomb: TouchScreenButton = $Root/BottomRightAnchor/ActionCluster/BtnBomb
@onready var btn_bomb_label: Label = $Root/BottomRightAnchor/ActionCluster/BtnBomb/Label
@onready var btn_det_ult: TouchScreenButton = $Root/BottomRightAnchor/ActionCluster/BtnDetonateUlt
@onready var btn_det_ult_label: Label = $Root/BottomRightAnchor/ActionCluster/BtnDetonateUlt/Label
@onready var btn_det_ult_sub: Label = $Root/BottomRightAnchor/ActionCluster/BtnDetonateUlt/SubLabel
@onready var btn_swap: TouchScreenButton = $Root/BottomRightAnchor/ActionCluster/BtnSwap
@onready var btn_swap_label: Label = $Root/BottomRightAnchor/ActionCluster/BtnSwap/Label
@onready var btn_swap_sub: Label = $Root/BottomRightAnchor/ActionCluster/BtnSwap/SubLabel

@onready var btn_pause: TouchScreenButton = $Root/TopRightAnchor/BtnPause
@onready var btn_pause_label: Label = $Root/TopRightAnchor/BtnPause/Label


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_emulate_touch_from_mouse = bool(
		ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)
	)

	_action_buttons = [btn_bomb, btn_det_ult, btn_swap, btn_pause]
	_button_sizes = {
		btn_bomb: Vector2(BOMB_SIZE),
		btn_det_ult: Vector2(DET_ULT_SIZE),
		btn_swap: Vector2(SWAP_SIZE),
		btn_pause: Vector2(PAUSE_SIZE),
	}

	_configure_joystick()
	_build_pixel_textures()
	_configure_buttons()
	_connect_state_signals()
	_refresh_swap_visual()
	_refresh_detonate_ult_visual(0.0)
	_update_overlay_visibility()


func _exit_tree() -> void:
	_release_all_virtual_actions()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all_virtual_actions()


func _process(delta: float) -> void:
	_update_overlay_visibility()
	if not visible:
		return
	_refresh_detonate_ult_visual(delta)
	_refresh_swap_visual()


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		_seen_native_touch = true
		if _mouse_joystick_active:
			_reset_joystick()
		if _mouse_pressed_button != null:
			_release_mouse_preview_button()
		_handle_screen_touch(event as InputEventScreenTouch)
		return

	if event is InputEventScreenDrag:
		_seen_native_touch = true
		_handle_screen_drag(event as InputEventScreenDrag)
		return

	if _emulate_touch_from_mouse or _seen_native_touch:
		return

	# Allow desktop users who manually set Touch Controls = ON in Settings to test
	# both joystick dragging and action buttons with a mouse.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _is_point_in_joystick_zone(mb.position):
				_mouse_joystick_active = true
				_update_joystick_from_canvas_pos(mb.position)
				get_viewport().set_input_as_handled()
			else:
				var hit: TouchScreenButton = _find_button_at_canvas_pos(mb.position)
				if hit != null:
					_press_mouse_preview_button(hit)
					get_viewport().set_input_as_handled()
		else:
			if _mouse_joystick_active:
				_reset_joystick()
				get_viewport().set_input_as_handled()
			elif _mouse_pressed_button != null:
				_release_mouse_preview_button()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _mouse_joystick_active:
			if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
				_reset_joystick()
			else:
				_update_joystick_from_canvas_pos(mm.position)
				get_viewport().set_input_as_handled()
		elif _mouse_pressed_button != null:
			if not _is_point_inside_button(_mouse_pressed_button, mm.position):
				_release_mouse_preview_button()


## Re-evaluates visibility immediately (safe to call from main.gd or SettingsManager signals).
func refresh_visibility() -> void:
	_update_overlay_visibility()


func _configure_joystick() -> void:
	if joystick_base != null:
		joystick_base.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		joystick_base.position = Vector2.ZERO
		joystick_base.modulate = Color.WHITE
	if joystick_knob != null:
		joystick_knob.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		joystick_knob.position = Vector2.ZERO
		joystick_knob.modulate = JOYSTICK_KNOB_IDLE_MODULATE


func _configure_buttons() -> void:
	for btn in _action_buttons:
		btn.visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		btn.pressed.connect(_on_any_button_pressed.bind(btn))
		btn.released.connect(_on_any_button_released.bind(btn))

	# Direct InputMap binding for bomb placement.
	btn_bomb.action = "place_bomb"

	# Script-dispatched actions prevent stuck states and re-entrant TouchScreenButton hides.
	btn_det_ult.action = ""
	btn_swap.action = ""
	btn_pause.action = ""
	btn_det_ult.pressed.connect(_on_detonate_ult_pressed)
	btn_det_ult.released.connect(_on_detonate_ult_released)
	btn_swap.pressed.connect(_on_swap_pressed)
	btn_swap.released.connect(_on_swap_released)
	btn_pause.pressed.connect(_on_pause_pressed)


func _connect_state_signals() -> void:
	if not SettingsManager.touch_controls_mode_changed.is_connected(_on_touch_mode_changed):
		SettingsManager.touch_controls_mode_changed.connect(_on_touch_mode_changed)
	if not GameState.unlocked_bomb_slots_changed.is_connected(_on_bomb_inventory_changed_slots):
		GameState.unlocked_bomb_slots_changed.connect(_on_bomb_inventory_changed_slots)
	if not GameState.bomb_ammo_changed.is_connected(_on_bomb_ammo_changed):
		GameState.bomb_ammo_changed.connect(_on_bomb_ammo_changed)
	if not GameState.bomb_slot_depleted.is_connected(_on_bomb_slot_depleted):
		GameState.bomb_slot_depleted.connect(_on_bomb_slot_depleted)
	if not GameState.run_reset.is_connected(_on_run_reset):
		GameState.run_reset.connect(_on_run_reset)

	var parent_node: Node = get_parent()
	if parent_node != null:
		var hud_node: Node = parent_node.get_node_or_null("HUD")
		if hud_node != null and hud_node.has_signal("bomb_slot_selected"):
			if not hud_node.is_connected("bomb_slot_selected", _on_active_slot_changed):
				hud_node.connect("bomb_slot_selected", _on_active_slot_changed)
		var player_node: Node = parent_node.get_node_or_null("Player")
		if player_node != null and player_node.has_signal("bomb_slot_changed"):
			if not player_node.is_connected("bomb_slot_changed", _on_active_slot_changed):
				player_node.connect("bomb_slot_changed", _on_active_slot_changed)


func _update_overlay_visibility() -> void:
	var should_show: bool = SettingsManager.should_show_touch_controls() and _is_gameplay_active()
	if visible != should_show or (root_control != null and root_control.visible != should_show):
		if not should_show:
			_release_all_virtual_actions()
		if root_control != null:
			root_control.visible = should_show
		visible = should_show


func _is_gameplay_active() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null or tree.paused:
		return false

	# Stay hidden while a scene transition fade or pending wake-up intro is active.
	if WakeUp.is_pending or SceneFade.is_active():
		return false

	var scene_root: Node = get_parent()
	if scene_root == null or scene_root == tree.root:
		scene_root = tree.current_scene
	if scene_root == null:
		return false

	# Hide on Title Screen / Intro Cutscene or any scene without an active Player.
	if scene_root is MainMenu or scene_root is IntroCutscene:
		return false
	if scene_root.has_method("is_gameplay_input_blocked") and bool(scene_root.call("is_gameplay_input_blocked")):
		return false

	# Belt-and-suspenders check for dynamically spawned WakeUp / Outro cutscene nodes.
	for child in scene_root.get_children():
		if child is WakeUp and not (child as WakeUp).is_done():
			return false
		if child is Outro and not (child as Outro).is_done():
			return false

	var player_node := scene_root.get_node_or_null("Player") as Player
	if player_node == null:
		return false
	if player_node.is_input_locked or GameState.hp <= 0:
		return false

	# Hide automatically whenever any modal/menu/shop/end screen is visible.
	for overlay_name in NON_GAMEPLAY_OVERLAY_NAMES:
		var overlay_node: Node = scene_root.get_node_or_null(overlay_name)
		if overlay_node != null and _is_node_visible(overlay_node):
			return false

	return true


static func _is_node_visible(node: Node) -> bool:
	if node is CanvasLayer:
		return (node as CanvasLayer).visible
	if node is CanvasItem:
		return (node as CanvasItem).visible
	return false


# --- Virtual Joystick (Multi-Touch Steering & Movement Mapping) --------------

func _handle_screen_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		if _joystick_touch_index == -1 and _is_point_in_joystick_zone(touch.position):
			_joystick_touch_index = touch.index
			_update_joystick_from_canvas_pos(touch.position)
			get_viewport().set_input_as_handled()
	else:
		if touch.index == _joystick_touch_index:
			_reset_joystick()
			get_viewport().set_input_as_handled()


func _handle_screen_drag(drag: InputEventScreenDrag) -> void:
	if drag.index == _joystick_touch_index:
		_update_joystick_from_canvas_pos(drag.position)
		get_viewport().set_input_as_handled()


func _get_joystick_base_radius() -> float:
	if joystick_base != null and joystick_base.texture != null:
		return joystick_base.texture.get_size().x * 0.5
	return JOYSTICK_DEFAULT_BASE_RADIUS


func _get_joystick_knob_radius() -> float:
	if joystick_knob != null and joystick_knob.texture != null:
		return joystick_knob.texture.get_size().x * 0.5
	return JOYSTICK_DEFAULT_KNOB_RADIUS


func _get_joystick_max_radius() -> float:
	return maxf(16.0, _get_joystick_base_radius() - _get_joystick_knob_radius())


func _is_point_in_joystick_zone(canvas_pos: Vector2) -> bool:
	if virtual_joystick == null or not virtual_joystick.is_visible_in_tree():
		return false
	var local_pos: Vector2 = virtual_joystick.get_global_transform_with_canvas().affine_inverse() * canvas_pos
	var grab_radius: float = _get_joystick_base_radius() + JOYSTICK_GRAB_PADDING
	return local_pos.length_squared() <= grab_radius * grab_radius


func _update_joystick_from_canvas_pos(canvas_pos: Vector2) -> void:
	if virtual_joystick == null or joystick_knob == null:
		return
	var max_radius: float = _get_joystick_max_radius()
	var local_offset: Vector2 = virtual_joystick.get_global_transform_with_canvas().affine_inverse() * canvas_pos
	var clamped_offset: Vector2 = local_offset.limit_length(max_radius)
	joystick_knob.position = clamped_offset

	var stick_vec: Vector2 = clamped_offset / max_radius
	var is_past_deadzone: bool = stick_vec.length() >= JOYSTICK_DEADZONE

	joystick_knob.modulate = JOYSTICK_KNOB_ACTIVE_MODULATE if is_past_deadzone else JOYSTICK_KNOB_IDLE_MODULATE
	if joystick_base != null:
		joystick_base.modulate = JOYSTICK_BASE_ACTIVE_MODULATE if is_past_deadzone else Color.WHITE

	if not is_past_deadzone:
		_apply_movement_vector(Vector2.ZERO)
		return

	_apply_movement_vector(stick_vec.normalized())


func _apply_movement_vector(dir: Vector2) -> void:
	_set_movement_action(&"move_left", dir.x <= -JOYSTICK_AXIS_THRESHOLD)
	_set_movement_action(&"move_right", dir.x >= JOYSTICK_AXIS_THRESHOLD)
	_set_movement_action(&"move_up", dir.y <= -JOYSTICK_AXIS_THRESHOLD)
	_set_movement_action(&"move_down", dir.y >= JOYSTICK_AXIS_THRESHOLD)


func _set_movement_action(action_name: StringName, should_press: bool) -> void:
	var was_pressed: bool = bool(_joystick_pressed_actions.get(action_name, false))
	if should_press == was_pressed:
		return
	_joystick_pressed_actions[action_name] = should_press
	if not InputMap.has_action(action_name):
		return
	if should_press:
		Input.action_press(action_name)
	else:
		Input.action_release(action_name)


func _reset_joystick(force_release_all: bool = false) -> void:
	_joystick_touch_index = -1
	_mouse_joystick_active = false
	if joystick_knob != null:
		joystick_knob.position = Vector2.ZERO
		joystick_knob.modulate = JOYSTICK_KNOB_IDLE_MODULATE
	if joystick_base != null:
		joystick_base.modulate = Color.WHITE
	for action_name in MOVEMENT_ACTIONS:
		var was_pressed: bool = bool(_joystick_pressed_actions.get(action_name, false))
		_joystick_pressed_actions[action_name] = false
		if (was_pressed or force_release_all) and InputMap.has_action(action_name):
			Input.action_release(action_name)


# --- State Signal Handlers ---------------------------------------------------

func _on_touch_mode_changed(_mode: int) -> void:
	_update_overlay_visibility()


func _on_bomb_inventory_changed_slots(_slots: Array[int]) -> void:
	_refresh_swap_visual()


func _on_bomb_ammo_changed(_slot_num: int, _ammo: int) -> void:
	_refresh_swap_visual()


func _on_bomb_slot_depleted(slot_num: int) -> void:
	if _cached_slot_index + 1 == slot_num:
		_cached_slot_index = 0
	_refresh_swap_visual()


func _on_run_reset() -> void:
	_cached_slot_index = 0
	_refresh_swap_visual()


func _on_active_slot_changed(slot_index: int) -> void:
	_cached_slot_index = clampi(slot_index, 0, BOMB_SHORT_NAMES.size() - 1)
	_refresh_swap_visual()


func _on_any_button_pressed(btn: TouchScreenButton) -> void:
	if not visible:
		return
	_native_pressed_buttons[btn] = true
	_apply_button_press_feedback(btn, true)


func _on_any_button_released(btn: TouchScreenButton) -> void:
	_native_pressed_buttons.erase(btn)
	_apply_button_press_feedback(btn, false)


func _apply_button_press_feedback(btn: TouchScreenButton, is_pressed: bool) -> void:
	if btn == btn_bomb and btn_bomb_label != null:
		btn_bomb_label.modulate = Color(1.0, 0.92, 0.55, 1.0) if is_pressed else Color.WHITE
	elif btn == btn_det_ult and btn_det_ult_label != null:
		btn_det_ult_label.modulate = Color(1.0, 0.94, 0.62, 1.0) if is_pressed else Color.WHITE
	elif btn == btn_swap and btn_swap_label != null:
		btn_swap_label.modulate = Color(1.0, 0.94, 0.62, 1.0) if is_pressed else Color.WHITE
	elif btn == btn_pause and btn_pause_label != null:
		btn_pause_label.modulate = Color(1.0, 0.92, 0.55, 1.0) if is_pressed else Color.WHITE


# --- Dynamic Action Dispatch (SWAP, DETONATE / ULT & PAUSE) ------------------

func _on_detonate_ult_pressed() -> void:
	if not visible:
		return
	var action_name: StringName = _resolve_detonate_ult_action()
	if _held_det_ult_action != &"":
		_dispatch_input_action(_held_det_ult_action, false)
	_held_det_ult_action = action_name
	_dispatch_input_action(_held_det_ult_action, true)


func _on_detonate_ult_released() -> void:
	if _held_det_ult_action != &"":
		var released_action: StringName = _held_det_ult_action
		_held_det_ult_action = &""
		_dispatch_input_action(released_action, false)


func _resolve_detonate_ult_action() -> StringName:
	# Prioritize Remote C4 detonation when C4 is armed so the player never
	# accidentally burns a 100% Nuke while trying to detonate planted C4.
	if _has_planted_remote_c4():
		return &"trigger_remote"
	if GameState.ultimate_charge >= 100.0 - 0.01:
		return &"use_ultimate"
	if GameState.is_bomb_slot_unlocked(GameState.BombType.REMOTE_C4):
		return &"trigger_remote"
	return &"use_ultimate"


func _on_swap_pressed() -> void:
	if not visible:
		return
	var next_slot_num: int = _get_next_usable_bomb_slot_number()
	if next_slot_num < 1:
		return
	var action_name := StringName("bomb_slot_%d" % next_slot_num)
	if _held_swap_action != &"":
		_dispatch_input_action(_held_swap_action, false)
	_held_swap_action = action_name
	_cached_slot_index = next_slot_num - 1
	_dispatch_input_action(_held_swap_action, true)
	_refresh_swap_visual()


func _on_swap_released() -> void:
	if _held_swap_action != &"":
		var released_action: StringName = _held_swap_action
		_held_swap_action = &""
		_dispatch_input_action(released_action, false)


func _on_pause_pressed() -> void:
	if not visible:
		return
	call_deferred("_trigger_pause_action")


func _trigger_pause_action() -> void:
	if not visible:
		return
	_dispatch_input_action(&"pause_game", true)
	_dispatch_input_action(&"pause_game", false)


func _get_current_slot_index() -> int:
	var parent_node: Node = get_parent()
	if parent_node != null:
		var player_node := parent_node.get_node_or_null("Player") as Player
		if player_node != null:
			_cached_slot_index = clampi(player_node.active_bomb_slot, 0, BOMB_SHORT_NAMES.size() - 1)
	return _cached_slot_index


func _get_usable_bomb_slots() -> Array[int]:
	var usable: Array[int] = []
	for slot_num in range(1, BOMB_SHORT_NAMES.size() + 1):
		if GameState.can_use_bomb_slot(slot_num):
			usable.append(slot_num)
	if usable.is_empty():
		usable.append(1)
	return usable


func _get_next_usable_bomb_slot_number() -> int:
	var usable: Array[int] = _get_usable_bomb_slots()
	if usable.size() <= 1:
		return usable[0]
	var current_slot_num: int = _get_current_slot_index() + 1
	for slot_num in usable:
		if slot_num > current_slot_num:
			return slot_num
	return usable[0]


func _has_planted_remote_c4() -> bool:
	var parent_node: Node = get_parent()
	if parent_node != null and parent_node.has_method("has_planted_remote_c4"):
		return bool(parent_node.call("has_planted_remote_c4"))
	return false


func _dispatch_input_action(action_name: StringName, is_pressed: bool) -> void:
	if action_name == &"" or not InputMap.has_action(action_name):
		return
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = is_pressed
	ev.strength = 1.0 if is_pressed else 0.0
	Input.parse_input_event(ev)


func _release_all_virtual_actions() -> void:
	_reset_joystick(true)
	if _held_swap_action != &"":
		var a1: StringName = _held_swap_action
		_held_swap_action = &""
		_dispatch_input_action(a1, false)
	if _held_det_ult_action != &"":
		var a2: StringName = _held_det_ult_action
		_held_det_ult_action = &""
		_dispatch_input_action(a2, false)
	if _mouse_pressed_button != null:
		_release_mouse_preview_button()
	for btn_var in _native_pressed_buttons.keys():
		var btn := btn_var as TouchScreenButton
		if btn != null:
			_apply_button_press_feedback(btn, false)
			if not btn.action.is_empty():
				_dispatch_input_action(StringName(btn.action), false)
	_native_pressed_buttons.clear()
	for btn in _action_buttons:
		_apply_button_press_feedback(btn, false)
		btn.modulate = Color.WHITE


# --- Live Button Readouts ----------------------------------------------------

func _refresh_swap_visual() -> void:
	if btn_swap == null:
		return
	var slot_idx: int = _get_current_slot_index()
	var usable: Array[int] = _get_usable_bomb_slots()
	var has_multiple: bool = usable.size() > 1

	if _swap_usable_state != has_multiple or btn_swap.texture_normal == null:
		_swap_usable_state = has_multiple
		if _tex_swap_active != null and _tex_swap_dim != null:
			btn_swap.texture_normal = _tex_swap_active if has_multiple else _tex_swap_dim

	if btn_swap_sub != null:
		var slot_num: int = slot_idx + 1
		var short_name: String = BOMB_SHORT_NAMES[slot_idx]
		if slot_num == 1:
			btn_swap_sub.text = short_name
		else:
			btn_swap_sub.text = "%s x%d" % [short_name, GameState.get_bomb_ammo(slot_num)]
		btn_swap_sub.modulate = Color("#ffd15c") if has_multiple else Color("#93a4bc")


func _refresh_detonate_ult_visual(delta: float) -> void:
	if btn_det_ult == null:
		return
	var has_c4: bool = _has_planted_remote_c4()
	var charge: float = clampf(GameState.ultimate_charge, 0.0, 100.0)
	var ult_ready: bool = charge >= 100.0 - 0.01

	var target_state: int = 0
	if has_c4:
		target_state = 1
	elif ult_ready:
		target_state = 2

	if _det_ult_visual_state != target_state:
		_det_ult_visual_state = target_state
		match target_state:
			1:
				btn_det_ult.texture_normal = _tex_det_c4
			2:
				btn_det_ult.texture_normal = _tex_det_ult
			_:
				btn_det_ult.texture_normal = _tex_det_idle

	if btn_det_ult_label != null and btn_det_ult_sub != null:
		if has_c4:
			btn_det_ult_label.text = "DET C4"
			btn_det_ult_sub.text = "NUKE 100%" if ult_ready else "ARMED"
			btn_det_ult_sub.modulate = Color("#ff8a8a")
		elif ult_ready:
			btn_det_ult_label.text = "NUKE!"
			btn_det_ult_sub.text = "READY"
			btn_det_ult_sub.modulate = Color("#ffe45e")
		else:
			var c4_unlocked: bool = GameState.is_bomb_slot_unlocked(GameState.BombType.REMOTE_C4)
			btn_det_ult_label.text = "C4/ULT" if c4_unlocked else "ULT"
			btn_det_ult_sub.text = "%d%%" % floori(charge)
			btn_det_ult_sub.modulate = Color("#93a4bc")

	if _mouse_pressed_button == btn_det_ult:
		return

	if target_state == 2:
		_ult_pulse_time += delta * 7.0
		var pulse: float = 0.5 + 0.5 * sin(_ult_pulse_time)
		btn_det_ult.modulate = Color.WHITE.lerp(Color(1.25, 1.18, 0.78, 1.0), pulse)
	elif target_state == 1:
		_ult_pulse_time += delta * 9.0
		var pulse: float = 0.5 + 0.5 * sin(_ult_pulse_time)
		btn_det_ult.modulate = Color.WHITE.lerp(Color(1.25, 0.85, 0.85, 1.0), pulse)
	else:
		btn_det_ult.modulate = Color.WHITE


# --- Desktop Mouse Preview Fallback (Action Buttons) -------------------------

func _find_button_at_canvas_pos(pos: Vector2) -> TouchScreenButton:
	for btn in _action_buttons:
		if _is_point_inside_button(btn, pos):
			return btn
	return null


func _is_point_inside_button(btn: TouchScreenButton, canvas_pos: Vector2) -> bool:
	if btn == null or not btn.is_visible_in_tree():
		return false
	var btn_size: Vector2 = _button_sizes.get(btn, Vector2(64.0, 64.0))
	var local_pos: Vector2 = btn.get_global_transform_with_canvas().affine_inverse() * canvas_pos
	if btn.shape is CircleShape2D:
		var radius: float = (btn.shape as CircleShape2D).radius
		var center: Vector2 = btn_size * 0.5
		return local_pos.distance_squared_to(center) <= radius * radius
	return Rect2(Vector2.ZERO, btn_size).has_point(local_pos)


func _press_mouse_preview_button(btn: TouchScreenButton) -> void:
	_release_mouse_preview_button()
	_mouse_pressed_button = btn
	_apply_button_press_feedback(btn, true)
	btn.modulate = Color(1.22, 1.15, 0.82, 1.0)
	if btn == btn_swap:
		_on_swap_pressed()
	elif btn == btn_det_ult:
		_on_detonate_ult_pressed()
	elif btn == btn_pause:
		_on_pause_pressed()
	elif not btn.action.is_empty():
		_mouse_held_action = StringName(btn.action)
		_dispatch_input_action(_mouse_held_action, true)


func _release_mouse_preview_button() -> void:
	if _mouse_pressed_button == null:
		return
	var btn: TouchScreenButton = _mouse_pressed_button
	_mouse_pressed_button = null
	_apply_button_press_feedback(btn, false)
	btn.modulate = Color.WHITE
	if btn == btn_swap:
		_on_swap_released()
	elif btn == btn_det_ult:
		_on_detonate_ult_released()
	elif _mouse_held_action != &"":
		var released: StringName = _mouse_held_action
		_mouse_held_action = &""
		_dispatch_input_action(released, false)


# --- Procedural Pixel-Art Textures for Action Pads (2x Crisp Pixel Scale) ----

func _build_pixel_textures() -> void:
	btn_bomb.texture_normal = _make_circle_pad_texture(BOMB_SIZE, BOMB_NORMAL_FILL, BOMB_NORMAL_BORDER, false, true)
	btn_bomb.texture_pressed = _make_circle_pad_texture(BOMB_SIZE, BOMB_PRESSED_FILL, PRESSED_BORDER, true, true)

	_tex_det_idle = _make_circle_pad_texture(DET_ULT_SIZE, NORMAL_FILL, NORMAL_BORDER, false, false)
	_tex_det_c4 = _make_circle_pad_texture(DET_ULT_SIZE, C4_FILL, C4_BORDER, false, false)
	_tex_det_ult = _make_circle_pad_texture(DET_ULT_SIZE, ULT_READY_FILL, ULT_READY_BORDER, false, false)
	_tex_det_pressed = _make_circle_pad_texture(DET_ULT_SIZE, PRESSED_FILL, PRESSED_BORDER, true, false)
	btn_det_ult.texture_normal = _tex_det_idle
	btn_det_ult.texture_pressed = _tex_det_pressed

	_tex_swap_dim = _make_rect_pad_texture(SWAP_SIZE, NORMAL_FILL, NORMAL_BORDER, false, false)
	_tex_swap_active = _make_rect_pad_texture(SWAP_SIZE, SWAP_ACTIVE_FILL, SWAP_ACTIVE_BORDER, false, false)
	_tex_swap_pressed = _make_rect_pad_texture(SWAP_SIZE, PRESSED_FILL, PRESSED_BORDER, true, false)
	btn_swap.texture_normal = _tex_swap_dim
	btn_swap.texture_pressed = _tex_swap_pressed

	btn_pause.texture_normal = _make_rect_pad_texture(PAUSE_SIZE, NORMAL_FILL, NORMAL_BORDER, false, true)
	btn_pause.texture_pressed = _make_rect_pad_texture(PAUSE_SIZE, PRESSED_FILL, PRESSED_BORDER, true, true)


static func _make_circle_pad_texture(
	target_size: Vector2i,
	fill: Color,
	border: Color,
	is_pressed: bool,
	with_bomb_glyph: bool
) -> ImageTexture:
	var w: int = maxi(12, target_size.x >> 1)
	var h: int = maxi(12, target_size.y >> 1)
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	var outer_r: float = minf(cx, cy)
	var inner_r: float = outer_r - 1.5
	var ring_r: float = inner_r - 1.1
	var hilite: Color = PRESSED_HILITE if is_pressed else NORMAL_HILITE

	for y in range(h):
		for x in range(w):
			var dx: float = float(x) - cx
			var dy: float = float(y) - cy
			var dist: float = sqrt(dx * dx + dy * dy)
			if dist > outer_r:
				continue
			if dist >= inner_r:
				img.set_pixel(x, y, border)
			elif dist >= ring_r and (dx + dy) < 0.0:
				img.set_pixel(x, y, hilite)
			elif dist >= ring_r:
				img.set_pixel(x, y, NORMAL_SHADOW)
			else:
				img.set_pixel(x, y, fill)

	if with_bomb_glyph:
		_draw_mini_bomb_glyph(img, w >> 1, int(float(h) * 0.36), is_pressed)

	img.resize(target_size.x, target_size.y, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


static func _draw_mini_bomb_glyph(img: Image, cx: int, cy: int, is_pressed: bool) -> void:
	var body_color: Color = Color(1.0, 0.96, 0.82, 0.96) if is_pressed else Color(0.95, 0.92, 0.86, 0.84)
	var shine_color: Color = Color(1.0, 0.86, 0.35, 1.0)
	var spark_color: Color = Color(1.0, 0.82, 0.25, 1.0)
	# Round pixel bomb body (radius ~5 in half-res).
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var d2: int = dx * dx + dy * dy
			if d2 <= 24:
				var px: int = cx + dx
				var py: int = cy + dy
				if px >= 0 and px < img.get_width() and py >= 0 and py < img.get_height():
					img.set_pixel(px, py, body_color)
	# Cap & fuse + spark.
	for dx in range(-2, 3):
		img.set_pixel(cx + dx, cy - 6, body_color)
	img.set_pixel(cx + 1, cy - 7, body_color)
	img.set_pixel(cx + 2, cy - 8, body_color)
	img.set_pixel(cx + 3, cy - 9, spark_color)
	img.set_pixel(cx + 4, cy - 9, spark_color)
	img.set_pixel(cx + 3, cy - 10, Color(1.0, 0.45, 0.22, 1.0))
	# Specular dot.
	img.set_pixel(cx - 2, cy - 2, shine_color)
	img.set_pixel(cx - 1, cy - 2, shine_color)
	img.set_pixel(cx - 2, cy - 1, shine_color)


static func _make_rect_pad_texture(
	target_size: Vector2i,
	fill: Color,
	border: Color,
	is_pressed: bool,
	with_pause_bars: bool
) -> ImageTexture:
	var w: int = maxi(8, target_size.x >> 1)
	var h: int = maxi(8, target_size.y >> 1)
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var hilite: Color = PRESSED_HILITE if is_pressed else NORMAL_HILITE

	_draw_beveled_rect(img, w, h, fill, border, hilite, NORMAL_SHADOW)

	if with_pause_bars:
		var bar_color: Color = Color(1.0, 0.90, 0.38, 1.0) if is_pressed else Color(0.96, 0.97, 0.99, 0.90)
		var top_y: int = maxi(3, (h >> 1) - 4)
		var bot_y: int = mini(h - 4, (h >> 1) + 4)
		for y in range(top_y, bot_y + 1):
			img.set_pixel(6, y, bar_color)
			img.set_pixel(7, y, bar_color)
			img.set_pixel(10, y, bar_color)
			img.set_pixel(11, y, bar_color)

	img.resize(target_size.x, target_size.y, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


static func _draw_beveled_rect(
	img: Image,
	w: int,
	h: int,
	fill: Color,
	border: Color,
	hilite: Color,
	shadow: Color
) -> void:
	for y in range(h):
		for x in range(w):
			# Chamfered 1-pixel corners (2px after 2x resize).
			var is_corner: bool = (
				(x == 0 and (y == 0 or y == h - 1))
				or (x == w - 1 and (y == 0 or y == h - 1))
			)
			if is_corner:
				continue
			var is_border: bool = (
				x == 0 or x == w - 1 or y == 0 or y == h - 1
				or ((x == 1 or x == w - 2) and (y == 1 or y == h - 2))
			)
			if is_border:
				img.set_pixel(x, y, border)
			elif y == 1 or x == 1:
				img.set_pixel(x, y, hilite)
			elif y == h - 2 or x == w - 2:
				img.set_pixel(x, y, shadow)
			else:
				img.set_pixel(x, y, fill)
