class_name TutorialPanel
extends CanvasLayer

signal closed

const TEX_BOMB_CLASSIC: Texture2D = preload("res://assets/sprites/bomb_classic.png")
const TEX_BOMB_SPIKE: Texture2D = preload("res://assets/sprites/bomb_spike.png")
const TEX_BOMB_FROST: Texture2D = preload("res://assets/sprites/bomb_frost.png")
const TEX_BOMB_NAPALM: Texture2D = preload("res://assets/sprites/bomb_napalm.png")
const TEX_BOMB_REMOTE: Texture2D = preload("res://assets/sprites/bomb_remote.png")
const TEX_NUKE: Texture2D = preload("res://assets/sprites/icon_nuke.png")
const TEX_PICKUP_BOMB: Texture2D = preload("res://assets/sprites/pickup_bomb_up.png")
const TEX_SHOP_RESUPPLY: Texture2D = preload("res://assets/sprites/shop_resupply.png")
const TEX_PORTAL: Texture2D = preload("res://assets/sprites/exit_portal.png")
const TEX_SHAMBLER: Texture2D = preload("res://assets/sprites/zombie_shambler.png")
const TEX_SPRINTER: Texture2D = preload("res://assets/sprites/zombie_sprinter.png")
const TEX_BRUTE: Texture2D = preload("res://assets/sprites/zombie_brute.png")
const TEX_VOLATILE: Texture2D = preload("res://assets/sprites/zombie_volatile.png")
const TEX_JUGGERNAUT: Texture2D = preload("res://assets/sprites/boss_juggernaut.png")
const TEX_ABOMINATION: Texture2D = preload("res://assets/sprites/boss_abomination_king.png")

var active_tab: int = 0
var _tab_buttons: Array[Button] = []
var _tab_pages: Array[Control] = []
var _tab_active_style: StyleBoxFlat
var _tab_idle_style: StyleBoxFlat
var _card_style: StyleBoxFlat
var _keycap_style: StyleBoxFlat

@onready var modal_card: PanelContainer = $Backdrop/CenterBox/ModalCard
@onready var title_label: Label = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/HeaderRow/TitleLabel
@onready var tab_btn_1: Button = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/TabBarRow/TabObjectiveBtn
@onready var tab_btn_2: Button = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/TabBarRow/TabArsenalBtn
@onready var tab_btn_3: Button = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/TabBarRow/TabThreatsBtn
@onready var body_panel: PanelContainer = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/BodyPanel
@onready var tab_page_1: VBoxContainer = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/BodyPanel/BodyMargin/Tab1Objective
@onready var tab_page_2: VBoxContainer = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/BodyPanel/BodyMargin/Tab2Arsenal
@onready var tab_page_3: VBoxContainer = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/BodyPanel/BodyMargin/Tab3Threats
@onready var close_button: Button = $Backdrop/CenterBox/ModalCard/Margin/MainVBox/FooterRow/CloseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_init_styles()
	_apply_chrome_styles()

	_tab_buttons = [tab_btn_1, tab_btn_2, tab_btn_3]
	_tab_pages = [tab_page_1, tab_page_2, tab_page_3]

	for i in range(_tab_buttons.size()):
		var btn: Button = _tab_buttons[i]
		if btn != null:
			var idx: int = i
			btn.pressed.connect(func() -> void:
				SfxManager.play("ui_click")
				select_tab(idx)
			)

	if close_button != null:
		close_button.pressed.connect(_on_close_pressed)

	_populate_tab_1()
	_populate_tab_2()
	_populate_tab_3()
	select_tab(0)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause_game"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()


func open_panel(initial_tab: int = 0) -> void:
	select_tab(clampi(initial_tab, 0, 2))
	visible = true
	if close_button != null:
		close_button.grab_focus()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func select_tab(tab_index: int) -> void:
	active_tab = clampi(tab_index, 0, 2)
	for i in range(_tab_pages.size()):
		if _tab_pages[i] != null:
			_tab_pages[i].visible = (i == active_tab)
	for i in range(_tab_buttons.size()):
		var btn: Button = _tab_buttons[i]
		if btn != null:
			var is_sel: bool = (i == active_tab)
			btn.add_theme_stylebox_override("normal", _tab_active_style if is_sel else _tab_idle_style)
			btn.add_theme_stylebox_override("hover", _tab_active_style if is_sel else _tab_idle_style)
			btn.add_theme_stylebox_override("focus", _tab_active_style if is_sel else _tab_idle_style)
			btn.add_theme_color_override("font_color", Color("#ffd95a") if is_sel else Color("#93a4bc"))


func _on_close_pressed() -> void:
	SfxManager.play("ui_click")
	close_panel()


func _init_styles() -> void:
	_tab_active_style = _make_box(Color("#1f2d40"), Color("#f5bd33"), 2, 6, 14, 7)
	_tab_idle_style = _make_box(Color("#121924"), Color("#2a384c"), 1, 6, 14, 7)
	_card_style = _make_box(Color("#131c28"), Color("#28374b"), 1, 6, 10, 8)
	_keycap_style = _make_box(Color("#1e2b3d"), Color("#647c9c"), 1, 4, 8, 4)


func _apply_chrome_styles() -> void:
	if modal_card != null:
		var outer := _make_box(Color("#0d131d"), Color("#f5bd33"), 2, 8, 0, 0)
		outer.shadow_size = 18
		outer.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
		modal_card.add_theme_stylebox_override("panel", outer)

	if title_label != null:
		title_label.label_settings = _make_label_settings(24, Color("#ffd95a"))

	if body_panel != null:
		body_panel.add_theme_stylebox_override("panel", _make_box(Color("#0a0f17"), Color("#223042"), 1, 6, 0, 0))

	if close_button != null:
		var btn_norm := _make_box(Color("#1f3046"), Color("#f5bd33"), 2, 6, 22, 8)
		var btn_hov := _make_box(Color("#2a415e"), Color("#ffe57f"), 2, 6, 22, 8)
		close_button.add_theme_stylebox_override("normal", btn_norm)
		close_button.add_theme_stylebox_override("hover", btn_hov)
		close_button.add_theme_stylebox_override("focus", btn_hov)
		close_button.add_theme_color_override("font_color", Color("#ffffff"))


func _populate_tab_1() -> void:
	if tab_page_1 == null or tab_page_1.get_child_count() > 0:
		return

	var loop_header := Label.new()
	loop_header.text = "CORE SURVIVAL LOOP (10 STAGES)"
	loop_header.label_settings = _make_label_settings(14, Color("#7de2ff"))
	tab_page_1.add_child(loop_header)

	var steps_row := HBoxContainer.new()
	steps_row.add_theme_constant_override("separation", 10)
	tab_page_1.add_child(steps_row)

	steps_row.add_child(_build_step_card(
		TEX_BOMB_CLASSIC,
		"1. BREAK BRICKS",
		"Blast cracked walls to uncover Coins, Powerups, and the hidden Exit Portal."
	))
	steps_row.add_child(_build_step_card(
		TEX_SHAMBLER,
		"2. CLEAR ZOMBIES",
		"Eliminate all zombies in the arena (plus Bosses on Stages 5 & 10) to unlock the Exit."
	))
	steps_row.add_child(_build_step_card(
		TEX_PORTAL,
		"3. ENTER PORTAL",
		"Step into the active Portal to auto-save your run and fight through Stage 10!"
	))

	var ctrl_header := Label.new()
	ctrl_header.text = "CONTROLS & KEYBINDS"
	ctrl_header.label_settings = _make_label_settings(14, Color("#ffd95a"))
	tab_page_1.add_child(ctrl_header)

	var key_grid := GridContainer.new()
	key_grid.columns = 2
	key_grid.add_theme_constant_override("h_separation", 12)
	key_grid.add_theme_constant_override("v_separation", 8)
	tab_page_1.add_child(key_grid)

	var bindings: Array[Dictionary] = [
		{"key": "WASD / ARROWS", "desc": "Move Survivor through arena lanes"},
		{"key": "SPACE", "desc": "Plant active bomb on current grid tile"},
		{"key": "1 - 5", "desc": "Switch Bomb Slot (unlocked by leveling up)"},
		{"key": "E", "desc": "Detonate all planted Remote C4 charges"},
		{"key": "R", "desc": "Unleash Tactical Nuke (at 100% Ultimate)"},
		{"key": "ESC", "desc": "Pause Game / Close active overlay"},
	]
	for b in bindings:
		key_grid.add_child(_build_keycap_row(str(b["key"]), str(b["desc"])))


func _populate_tab_2() -> void:
	if tab_page_2 == null or tab_page_2.get_child_count() > 0:
		return

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	tab_page_2.add_child(grid)

	var items: Array[Dictionary] = [
		{"tex": TEX_BOMB_CLASSIC, "title": "Classic Bomb [1] (∞)", "desc": "Standard cross-blast; breaks first brick hit per lane."},
		{"tex": TEX_BOMB_SPIKE, "title": "Spike Bomb [2] (Lv 2)", "desc": "Piercing blast that slices straight through multiple bricks."},
		{"tex": TEX_BOMB_FROST, "title": "Frost Bomb [3] (Lv 3)", "desc": "Deals 1 DMG and freezes zombies 3.0s (Bosses 1.5s)."},
		{"tex": TEX_BOMB_NAPALM, "title": "Napalm Bomb [4] (Lv 4)", "desc": "Leaves burning fire tiles for 3.0s that scorch enemies."},
		{"tex": TEX_BOMB_REMOTE, "title": "Remote C4 [5] (Lv 5)", "desc": "No fuse timer — press [E] anytime to trigger traps."},
		{"tex": TEX_NUKE, "title": "Tactical Nuke [R]", "desc": "At 100% charge, clears a 5×5 zone for 3 DMG (player-safe!)."},
		{"tex": TEX_PICKUP_BOMB, "title": "Arena Pickups", "desc": "Coins (+10), Bomb Up (+1), Flame Up (+1), Speed Boots (+25)."},
		{"tex": TEX_SHOP_RESUPPLY, "title": "Supply Shop (2, 4, 6, 8)", "desc": "Spend Coins on Medkits, Permanent Upgrades, & Ammo Resupply."},
	]
	for entry in items:
		grid.add_child(_build_info_card(entry["tex"] as Texture2D, str(entry["title"]), str(entry["desc"]), Color("#ffd95a")))


func _populate_tab_3() -> void:
	if tab_page_3 == null or tab_page_3.get_child_count() > 0:
		return

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	tab_page_3.add_child(grid)

	var threats: Array[Dictionary] = [
		{"tex": TEX_SHAMBLER, "title": "Shambler (1 HP)", "desc": "Slow corridor walker. Reliable early XP & Coin fodder."},
		{"tex": TEX_SPRINTER, "title": "Sprinter (1 HP)", "desc": "Fast hunter — accelerates toward you on clear sightlines!"},
		{"tex": TEX_BRUTE, "title": "Riot Brute (3 HP)", "desc": "Armored tank with overhead HP bar. Use Napalm or traps."},
		{"tex": TEX_VOLATILE, "title": "Volatile (1 HP)", "desc": "Flashes 0.35s on death then triggers a 1-tile cross blast!"},
		{"tex": TEX_JUGGERNAUT, "title": "Stage 5: The Juggernaut (8 HP)", "desc": "Flashes red then charges lanes; stone walls stun it 1.5s!"},
		{"tex": TEX_ABOMINATION, "title": "Stage 10: Abomination King (14 HP)", "desc": "Summons minions; at ≤7 HP enrages with 3-tile shockwaves!"},
	]
	for entry in threats:
		grid.add_child(_build_info_card(entry["tex"] as Texture2D, str(entry["title"]), str(entry["desc"]), Color("#ff7b89")))

	var warn_panel := PanelContainer.new()
	warn_panel.add_theme_stylebox_override("panel", _make_box(Color("#2a1218"), Color("#ff5263"), 2, 6, 12, 8))
	var warn_lbl := Label.new()
	warn_lbl.text = "SELF-BLAST WARNING: Your own bomb flames and Volatile death blasts deal 1 Heart of damage to you! Always step around corners before detonation."
	warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_lbl.label_settings = _make_label_settings(12, Color("#ffb8c0"))
	warn_panel.add_child(warn_lbl)
	tab_page_3.add_child(warn_panel)


func _build_step_card(tex: Texture2D, heading: String, body_text: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _card_style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(28, 28)
	icon.texture = tex
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_row.add_child(icon)

	var title_lbl := Label.new()
	title_lbl.text = heading
	title_lbl.label_settings = _make_label_settings(13, Color("#ffd95a"))
	top_row.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = body_text
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.label_settings = _make_label_settings(12, Color("#cbd5e1"))
	vbox.add_child(desc_lbl)

	return card


func _build_keycap_row(key_text: String, action_desc: String) -> PanelContainer:
	var row_card := PanelContainer.new()
	row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_card.add_theme_stylebox_override("panel", _card_style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	row_card.add_child(hbox)

	var cap := PanelContainer.new()
	cap.custom_minimum_size = Vector2(118, 28)
	cap.add_theme_stylebox_override("panel", _keycap_style)
	var cap_lbl := Label.new()
	cap_lbl.text = key_text
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap_lbl.label_settings = _make_label_settings(12, Color("#ffe47a"))
	cap.add_child(cap_lbl)
	hbox.add_child(cap)

	var desc := Label.new()
	desc.text = action_desc
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.label_settings = _make_label_settings(12, Color("#d6e0ee"))
	hbox.add_child(desc)

	return row_card


func _build_info_card(tex: Texture2D, heading: String, desc_text: String, title_col: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _card_style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(34, 34)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.texture = tex
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hbox.add_child(icon)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	hbox.add_child(col)

	var t_lbl := Label.new()
	t_lbl.text = heading
	t_lbl.label_settings = _make_label_settings(13, title_col)
	col.add_child(t_lbl)

	var d_lbl := Label.new()
	d_lbl.text = desc_text
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_lbl.label_settings = _make_label_settings(11, Color("#cbd5e1"))
	col.add_child(d_lbl)

	return card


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
