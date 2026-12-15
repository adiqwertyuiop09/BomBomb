class_name TutorialPanel
extends CanvasLayer
## Tutorial overlay shared by the main menu and the pause menu.
## Three tabs of sprite + keycap callouts; all styling comes from
## res://resources/ui/bombomb_theme.tres. Every number here mirrors the
## gameplay code (bomb.gd, explosion.gd, game_state.gd, main.gd, boss.gd).

signal closed

const TEX_TILES: Texture2D = preload("res://assets/sprites/arena_tiles.png")
const TEX_PORTAL: Texture2D = preload("res://assets/sprites/exit_portal.png")
const TEX_HEART: Texture2D = preload("res://assets/sprites/icon_heart.png")
const TEX_BOMB_CLASSIC: Texture2D = preload("res://assets/sprites/bomb_classic.png")
const TEX_BOMB_SPIKE: Texture2D = preload("res://assets/sprites/bomb_spike.png")
const TEX_BOMB_FROST: Texture2D = preload("res://assets/sprites/bomb_frost.png")
const TEX_BOMB_NAPALM: Texture2D = preload("res://assets/sprites/bomb_napalm.png")
const TEX_BOMB_REMOTE: Texture2D = preload("res://assets/sprites/bomb_remote.png")
const TEX_NUKE: Texture2D = preload("res://assets/sprites/icon_nuke.png")
const TEX_COIN: Texture2D = preload("res://assets/sprites/pickup_coin.png")
const TEX_BOMB_UP: Texture2D = preload("res://assets/sprites/pickup_bomb_up.png")
const TEX_FLAME_UP: Texture2D = preload("res://assets/sprites/pickup_flame_up.png")
const TEX_SPEED: Texture2D = preload("res://assets/sprites/pickup_speed_boots.png")
const TEX_SHAMBLER: Texture2D = preload("res://assets/sprites/zombie_shambler.png")
const TEX_SPRINTER: Texture2D = preload("res://assets/sprites/zombie_sprinter.png")
const TEX_VOLATILE: Texture2D = preload("res://assets/sprites/zombie_volatile.png")
const TEX_BRUTE: Texture2D = preload("res://assets/sprites/zombie_brute.png")
const TEX_JUGGERNAUT: Texture2D = preload("res://assets/sprites/boss_juggernaut.png")
const TEX_KING: Texture2D = preload("res://assets/sprites/boss_abomination_king.png")

const BRICK_REGION := Rect2(192, 0, 48, 48)  # cracked brick in arena_tiles.png

const CONTROLS: Array = [
	["W A S D", "Move"],
	["SPACE", "Drop bomb"],
	["1 - 5", "Switch bomb"],
	["E", "Detonate C4"],
	["R", "Fire nuke"],
	["ESC", "Pause"],
]

const BOMBS: Array = [
	{"tex": TEX_BOMB_CLASSIC, "name": "Classic", "key": "1", "note": "Stops at the first brick", "unlock": "Unlimited"},
	{"tex": TEX_BOMB_SPIKE, "name": "Spike", "key": "2", "note": "Blasts through bricks", "unlock": "Level 2"},
	{"tex": TEX_BOMB_FROST, "name": "Frost", "key": "3", "note": "Freezes zombies for 3s", "unlock": "Level 3"},
	{"tex": TEX_BOMB_NAPALM, "name": "Napalm", "key": "4", "note": "Leaves fire for 3s", "unlock": "Level 4"},
	{"tex": TEX_BOMB_REMOTE, "name": "Remote C4", "key": "5", "note": "No fuse, press E to blow", "unlock": "Level 5"},
	{"tex": TEX_NUKE, "name": "Nuke", "key": "R", "note": "5x5 blast, never hurts you", "unlock": "Full charge"},
]

const PICKUPS: Array = [
	[TEX_COIN, "+10 coins"],
	[TEX_BOMB_UP, "+1 bomb"],
	[TEX_FLAME_UP, "+1 range"],
	[TEX_SPEED, "+25 speed"],
]

const ENEMIES: Array = [
	{"tex": TEX_SHAMBLER, "name": "Shambler", "hp": 1, "note": "Slow, wanders the lanes", "tag": ""},
	{"tex": TEX_SPRINTER, "name": "Sprinter", "hp": 1, "note": "Rushes you on sight", "tag": ""},
	{"tex": TEX_VOLATILE, "name": "Volatile", "hp": 1, "note": "Explodes when killed", "tag": ""},
	{"tex": TEX_BRUTE, "name": "Riot Brute", "hp": 3, "note": "Slow and armored", "tag": ""},
	{"tex": TEX_JUGGERNAUT, "name": "Juggernaut", "hp": 8, "note": "Charges lanes, walls stun it", "tag": "STAGE 5"},
	{"tex": TEX_KING, "name": "Abomination King", "hp": 14, "note": "Summons zombies, shockwaves at half HP", "tag": "STAGE 10"},
]

var active_tab: int = 0
var _tab_buttons: Array[Button] = []
var _pages: Array[Control] = []

@onready var tab_basics: Button = $Root/Center/Window/Body/Header/TabBasics
@onready var tab_bombs: Button = $Root/Center/Window/Body/Header/TabBombs
@onready var tab_enemies: Button = $Root/Center/Window/Body/Header/TabEnemies
@onready var pages_box: MarginContainer = $Root/Center/Window/Body/Pages
@onready var page_basics: VBoxContainer = $Root/Center/Window/Body/Pages/PageBasics
@onready var page_bombs: VBoxContainer = $Root/Center/Window/Body/Pages/PageBombs
@onready var page_enemies: VBoxContainer = $Root/Center/Window/Body/Pages/PageEnemies
@onready var close_button: Button = $Root/Center/Window/Body/Footer/CloseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_tab_buttons = [tab_basics, tab_bombs, tab_enemies]
	_pages = [page_basics, page_bombs, page_enemies]
	for i in range(_tab_buttons.size()):
		_tab_buttons[i].pressed.connect(_on_tab_pressed.bind(i))
	close_button.pressed.connect(_on_close_pressed)
	MenuFocus.follow_mouse([close_button])

	_build_basics()
	_build_bombs()
	_build_enemies()
	_lock_page_height.call_deferred()
	select_tab(0)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Left/right (arrows, A/D, d-pad) switch tabs from anywhere in the panel.
	if event.is_action_pressed("ui_left") or event.is_action_pressed("move_left"):
		_step_tab(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("move_right"):
		_step_tab(1)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()


func open_panel(initial_tab: int = 0) -> void:
	select_tab(clampi(initial_tab, 0, _tab_buttons.size() - 1))
	visible = true
	_tab_buttons[active_tab].grab_focus()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func select_tab(tab_index: int) -> void:
	active_tab = clampi(tab_index, 0, _tab_buttons.size() - 1)
	for i in range(_pages.size()):
		_pages[i].visible = (i == active_tab)
	_tab_buttons[active_tab].set_pressed_no_signal(true)
	for i in range(_tab_buttons.size()):
		if i != active_tab:
			_tab_buttons[i].set_pressed_no_signal(false)
	_wire_focus()


func _step_tab(direction: int) -> void:
	var had_tab_focus: bool = _tab_buttons.any(func(b: Button) -> bool: return b.has_focus())
	select_tab(wrapi(active_tab + direction, 0, _tab_buttons.size()))
	SfxManager.play("ui_click", 0.5, 1.2)
	if had_tab_focus:
		_tab_buttons[active_tab].grab_focus()


## Tabs form a row; BACK sits below and returns to whichever tab is open.
func _wire_focus() -> void:
	MenuFocus.chain(_tab_buttons, true)
	var active: Button = _tab_buttons[active_tab]
	for b in _tab_buttons:
		b.focus_neighbor_bottom = b.get_path_to(close_button)
	close_button.focus_neighbor_top = close_button.get_path_to(active)
	close_button.focus_neighbor_bottom = close_button.get_path_to(active)
	close_button.focus_neighbor_left = close_button.get_path_to(close_button)
	close_button.focus_neighbor_right = close_button.get_path_to(close_button)


## Keeps the window the same size on every tab so it doesn't jump around.
func _lock_page_height() -> void:
	var tallest: float = 0.0
	for p in _pages:
		tallest = maxf(tallest, p.get_combined_minimum_size().y)
	pages_box.custom_minimum_size.y = tallest


func _on_tab_pressed(index: int) -> void:
	SfxManager.play("ui_click")
	select_tab(index)


func _on_close_pressed() -> void:
	SfxManager.play("ui_click")
	close_panel()


# --- Pages -------------------------------------------------------------------

func _build_basics() -> void:
	var brick := AtlasTexture.new()
	brick.atlas = TEX_TILES
	brick.region = BRICK_REGION

	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 0)
	page_basics.add_child(steps)
	var step_data: Array = [
		[brick, "Break bricks", "Hides coins and the portal"],
		[TEX_SHAMBLER, "Clear every zombie", "Unlocks the portal"],
		[TEX_PORTAL, "Enter the portal", "Saves and moves on"],
	]
	for i in range(step_data.size()):
		if i > 0:
			var arrow := _label(">", &"HeadingLabel")
			arrow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			arrow.custom_minimum_size.y = 56.0
			arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			arrow.self_modulate.a = 0.4
			steps.add_child(arrow)
		var step := VBoxContainer.new()
		step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		step.add_theme_constant_override("separation", 4)
		steps.add_child(step)
		var icon := _icon(step_data[i][0], 56.0)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		step.add_child(icon)
		var caption := _label(step_data[i][1], &"HeadingLabel")
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		step.add_child(caption)
		var sub := _label(step_data[i][2], &"HintLabel")
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		step.add_child(sub)

	page_basics.add_child(_rule())
	page_basics.add_child(_label("CONTROLS", &"HintLabel"))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 48)
	grid.add_theme_constant_override("v_separation", 10)
	page_basics.add_child(grid)
	for c in CONTROLS:
		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 12)
		cell.add_child(_keycap(c[0], 88.0))
		cell.add_child(_label(c[1]))
		grid.add_child(cell)

	page_basics.add_child(_rule())
	var warn := HBoxContainer.new()
	warn.add_theme_constant_override("separation", 10)
	warn.add_child(_icon(TEX_HEART, 20.0))
	warn.add_child(_label("Your own blasts cost you a heart.", &"DangerLabel"))
	page_basics.add_child(warn)


func _build_bombs() -> void:
	for i in range(BOMBS.size()):
		if i > 0:
			page_bombs.add_child(_rule())
		var b: Dictionary = BOMBS[i]
		var row := _row()
		row.add_child(_icon(b["tex"], 32.0, true))
		row.add_child(_sized(_label(b["name"]), 120.0))
		row.add_child(_keycap(b["key"], 36.0))
		var note := _label(b["note"], &"HintLabel")
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(note)
		var unlock := _label(b["unlock"], &"HintLabel")
		unlock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(_sized(unlock, 100.0))
		page_bombs.add_child(row)

	page_bombs.add_child(_rule())
	page_bombs.add_child(_label("PICKUPS", &"HintLabel"))
	var pickups := HBoxContainer.new()
	pickups.add_theme_constant_override("separation", 28)
	pickups.custom_minimum_size.y = 36.0
	for p in PICKUPS:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 8)
		item.add_child(_icon(p[0], 26.0))
		item.add_child(_label(p[1]))
		pickups.add_child(item)
	page_bombs.add_child(pickups)
	page_bombs.add_child(_label("Bombs 2 to 5 have limited ammo. Shop after stages 2, 4, 6 and 8.", &"HintLabel"))


func _build_enemies() -> void:
	for i in range(ENEMIES.size()):
		if i > 0:
			page_enemies.add_child(_rule())
		var e: Dictionary = ENEMIES[i]
		var row := _row()
		row.add_child(_icon(e["tex"], 40.0))

		var name_col := VBoxContainer.new()
		name_col.add_theme_constant_override("separation", 0)
		name_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_col.add_child(_label(e["name"]))
		if not str(e["tag"]).is_empty():
			name_col.add_child(_label(e["tag"], &"AccentLabel"))
		row.add_child(_sized(name_col, 170.0))

		var hp := HBoxContainer.new()
		hp.add_theme_constant_override("separation", 6)
		hp.add_child(_icon(TEX_HEART, 16.0))
		hp.add_child(_label(str(e["hp"])))
		row.add_child(_sized(hp, 56.0))

		var note := _label(e["note"], &"HintLabel")
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(note)
		page_enemies.add_child(row)


# --- Building blocks ---------------------------------------------------------

func _label(text: String, variation: StringName = &"") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _keycap(text: String, min_width: float) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.theme_type_variation = &"Keycap"
	cap.custom_minimum_size.x = min_width
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(text)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(l)
	return cap


## smooth suits art drawn larger than its slot, such as the bomb icons.
func _icon(tex: Texture2D, edge: float, smooth: bool = false) -> TextureRect:
	var r := TextureRect.new()
	r.texture = _trimmed(tex)
	r.custom_minimum_size = Vector2(edge, edge)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if smooth else CanvasItem.TEXTURE_FILTER_NEAREST
	return r


## Character sprites sit inside padded 48px frames; crop to the visible pixels
## so a zombie fills its icon slot the same way a bomb does.
func _trimmed(tex: Texture2D) -> Texture2D:
	if tex is AtlasTexture:
		return tex
	var img: Image = tex.get_image()
	if img == null:
		return tex
	if img.is_compressed():
		img.decompress()
	var used: Rect2i = img.get_used_rect()
	if used.size == img.get_size() or used.size.x == 0:
		return tex
	var cropped := AtlasTexture.new()
	cropped.atlas = tex
	cropped.region = Rect2(used)
	return cropped


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size.y = 40.0
	return row


func _rule() -> HSeparator:
	return HSeparator.new()


func _sized(c: Control, min_width: float) -> Control:
	c.custom_minimum_size.x = min_width
	return c
