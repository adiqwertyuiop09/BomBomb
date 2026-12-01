class_name MainMenu
extends Control
## Retro arcade title screen. The 3D chase backdrop lives in TitleDiorama
## (inside DioramaView); this script only drives the overlay UI.

const MAIN_GAME_SCENE: String = "res://scenes/main.tscn"

const COLOR_GOLD := Color("#ffd23f")
const COLOR_RED := Color("#ff4d4d")
const COLOR_CYAN := Color("#7de2ff")
const COLOR_TEXT := Color("#c9d6ea")
const COLOR_DIM := Color("#6f7f99")
const COLOR_INK := Color("#05070c")

var _blink_time: float = 0.0
var _button_labels: Dictionary = {}  # Button -> base text (without cursor)

@onready var menu_card: PanelContainer = $MenuAnchor/MenuCard
@onready var title_logo: TitleLogo = $TitleBox/TitleLogo
@onready var subtitle_label: Label = $TitleBox/SubtitleLabel
@onready var one_up_label: Label = $TopBar/OneUpBox/OneUpLabel
@onready var one_up_value: Label = $TopBar/OneUpBox/OneUpValue
@onready var hi_stage_title: Label = $TopBar/HiStageBox/HiStageTitle
@onready var best_stage_label: Label = $TopBar/HiStageBox/BestStageLabel
@onready var credit_label: Label = $TopBar/CreditBox/CreditLabel
@onready var credit_value: Label = $TopBar/CreditBox/CreditValue
@onready var footer_label: Label = $FooterLabel
@onready var continue_button: Button = $MenuAnchor/MenuCard/ButtonsBox/ContinueButton
@onready var new_game_button: Button = $MenuAnchor/MenuCard/ButtonsBox/NewGameButton
@onready var tutorial_button: Button = $MenuAnchor/MenuCard/ButtonsBox/TutorialButton
@onready var settings_button: Button = $MenuAnchor/MenuCard/ButtonsBox/SettingsButton
@onready var quit_button: Button = $MenuAnchor/MenuCard/ButtonsBox/QuitButton
@onready var tutorial_panel: TutorialPanel = $TutorialPanel
@onready var settings_panel: SettingsPanel = $SettingsPanel


func _ready() -> void:
	get_tree().paused = false
	_apply_styles()

	if continue_button != null:
		continue_button.pressed.connect(_on_continue_pressed)
	if new_game_button != null:
		new_game_button.pressed.connect(_on_new_game_pressed)
	if tutorial_button != null:
		tutorial_button.pressed.connect(_on_tutorial_pressed)
	if settings_button != null:
		settings_button.pressed.connect(_on_settings_pressed)
	if quit_button != null:
		quit_button.pressed.connect(_on_quit_pressed)

	if tutorial_panel != null:
		tutorial_panel.closed.connect(_on_subpanel_closed.bind("tutorial"))
	if settings_panel != null:
		settings_panel.closed.connect(_on_subpanel_closed.bind("settings"))

	refresh_menu_state()


func _process(delta: float) -> void:
	_blink_time += delta
	# Arcade attract-mode blinking: 1UP flashes, the cursor on the focused item pulses.
	var blink_on: bool = fmod(_blink_time, 0.9) < 0.6
	if one_up_label != null:
		one_up_label.modulate.a = 1.0 if blink_on else 0.0
	_refresh_cursor(blink_on)


func refresh_menu_state() -> void:
	if best_stage_label != null:
		best_stage_label.text = "%02d / %02d" % [GameState.highest_stage_cleared, GameState.MAX_STAGE]

	var has_save: bool = GameState.has_saved_run()
	if continue_button != null:
		continue_button.visible = has_save
		continue_button.disabled = not has_save
		if has_save:
			_button_labels[continue_button] = "CONTINUE  STAGE %02d" % GameState.get_saved_stage()

	if has_save and continue_button != null:
		continue_button.grab_focus()
	elif new_game_button != null:
		new_game_button.grab_focus()
	_refresh_cursor(true)


func _on_continue_pressed() -> void:
	SfxManager.play("ui_click")
	if GameState.load_run():
		if GameState.hp <= 0:
			GameState.hp = GameState.max_hp
			GameState.save_run()
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_GAME_SCENE)


func _on_new_game_pressed() -> void:
	SfxManager.play("ui_click")
	GameState.reset_run()
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_GAME_SCENE)


func _on_tutorial_pressed() -> void:
	SfxManager.play("ui_click")
	if tutorial_panel != null:
		tutorial_panel.open_panel(0)


func _on_settings_pressed() -> void:
	SfxManager.play("ui_click")
	if settings_panel != null:
		settings_panel.open_panel()


func _on_quit_pressed() -> void:
	SfxManager.play("ui_click")
	get_tree().quit()


func _on_subpanel_closed(which: String) -> void:
	if which == "tutorial" and tutorial_button != null:
		tutorial_button.grab_focus()
	elif which == "settings" and settings_button != null:
		settings_button.grab_focus()


# --- Cursor ------------------------------------------------------------------

func _menu_buttons() -> Array[Button]:
	return [continue_button, new_game_button, tutorial_button, settings_button, quit_button]


func _refresh_cursor(blink_on: bool) -> void:
	for btn in _menu_buttons():
		if btn == null:
			continue
		var base: String = _button_labels.get(btn, btn.text)
		var wanted: String = ("> %s <" if blink_on and btn.has_focus() else "  %s  ") % base
		if btn.text != wanted:
			btn.text = wanted


func _on_button_hovered(btn: Button) -> void:
	# Mouse and keyboard share one cursor, like an arcade cabinet menu.
	if not btn.has_focus():
		btn.grab_focus()
		SfxManager.play("ui_click", 0.35, 1.4)


# --- Styling -----------------------------------------------------------------

func _apply_styles() -> void:
	if menu_card != null:
		# Square-cornered "cabinet" frame: dark glass, gold border, chunky inner padding.
		var card_sb := _make_box(Color(0.02, 0.03, 0.06, 0.78), COLOR_GOLD, 3, 0, 18, 10)
		card_sb.shadow_size = 0
		card_sb.expand_margin_left = 0
		menu_card.add_theme_stylebox_override("panel", card_sb)

	for btn in _menu_buttons():
		_style_menu_button(btn)

	if subtitle_label != null:
		subtitle_label.label_settings = _make_label_settings(15, COLOR_CYAN, 4)

	if one_up_label != null:
		one_up_label.label_settings = _make_label_settings(18, COLOR_RED, 4)
	if one_up_value != null:
		one_up_value.label_settings = _make_label_settings(18, Color.WHITE, 4)
	if hi_stage_title != null:
		hi_stage_title.label_settings = _make_label_settings(18, COLOR_RED, 4)
	if best_stage_label != null:
		best_stage_label.label_settings = _make_label_settings(18, Color.WHITE, 4)
	if credit_label != null:
		credit_label.label_settings = _make_label_settings(18, COLOR_RED, 4)
	if credit_value != null:
		credit_value.label_settings = _make_label_settings(18, Color.WHITE, 4)
	if footer_label != null:
		footer_label.label_settings = _make_label_settings(13, COLOR_DIM, 3)


func _style_menu_button(btn: Button) -> void:
	if btn == null:
		return
	_button_labels[btn] = btn.text
	var empty := StyleBoxEmpty.new()
	var focus_bg := _make_box(Color(1.0, 0.82, 0.25, 0.10), Color(0, 0, 0, 0), 0, 0, 8, 4)
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("pressed", focus_bg)
	btn.add_theme_stylebox_override("hover", focus_bg)
	btn.add_theme_stylebox_override("focus", focus_bg)
	btn.add_theme_stylebox_override("disabled", empty)
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_hover_color", COLOR_GOLD)
	btn.add_theme_color_override("font_focus_color", COLOR_GOLD)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_outline_color", COLOR_INK)
	btn.add_theme_constant_override("outline_size", 6)
	btn.add_theme_font_size_override("font_size", 19)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_entered.connect(_on_button_hovered.bind(btn))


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


static func _make_label_settings(sz: int, col: Color, outline: int = 2) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font_size = sz
	ls.font_color = col
	ls.outline_size = outline
	ls.outline_color = COLOR_INK
	ls.shadow_size = 0
	ls.shadow_color = Color(0, 0, 0, 0.6)
	ls.shadow_offset = Vector2(2, 2)
	return ls
