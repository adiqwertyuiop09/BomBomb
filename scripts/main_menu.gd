class_name MainMenu
extends Control

const MAIN_GAME_SCENE: String = "res://scenes/main.tscn"

const TEX_SURVIVOR: Texture2D = preload("res://assets/sprites/survivor.png")
const TEX_BOMB: Texture2D = preload("res://assets/sprites/bomb_placed.png")
const TEX_SHAMBLER: Texture2D = preload("res://assets/sprites/zombie_shambler.png")
const TEX_VOLATILE: Texture2D = preload("res://assets/sprites/zombie_volatile.png")
const TEX_JUGGERNAUT: Texture2D = preload("res://assets/sprites/boss_juggernaut.png")

var _title_pulse_time: float = 0.0

@onready var menu_card: PanelContainer = $CenterBox/MenuCard
@onready var sprite_banner: HBoxContainer = $CenterBox/MenuCard/Margin/MainVBox/SpriteBanner
@onready var title_label: Label = $CenterBox/MenuCard/Margin/MainVBox/TitleLabel
@onready var subtitle_label: Label = $CenterBox/MenuCard/Margin/MainVBox/SubtitleLabel
@onready var best_stage_badge: PanelContainer = $CenterBox/MenuCard/Margin/MainVBox/BestStageBadge
@onready var best_stage_label: Label = $CenterBox/MenuCard/Margin/MainVBox/BestStageBadge/BestStageLabel
@onready var continue_button: Button = $CenterBox/MenuCard/Margin/MainVBox/ButtonsBox/ContinueButton
@onready var new_game_button: Button = $CenterBox/MenuCard/Margin/MainVBox/ButtonsBox/NewGameButton
@onready var tutorial_button: Button = $CenterBox/MenuCard/Margin/MainVBox/ButtonsBox/TutorialButton
@onready var settings_button: Button = $CenterBox/MenuCard/Margin/MainVBox/ButtonsBox/SettingsButton
@onready var quit_button: Button = $CenterBox/MenuCard/Margin/MainVBox/ButtonsBox/QuitButton
@onready var tutorial_panel: TutorialPanel = $TutorialPanel
@onready var settings_panel: SettingsPanel = $SettingsPanel


func _ready() -> void:
	get_tree().paused = false
	_populate_sprite_banner()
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
	_title_pulse_time += delta * 2.6
	if title_label != null:
		var glow: float = 0.5 + 0.5 * sin(_title_pulse_time)
		title_label.modulate = Color.WHITE.lerp(Color(1.12, 1.08, 0.92, 1.0), glow)


func refresh_menu_state() -> void:
	if best_stage_label != null:
		best_stage_label.text = "BEST STAGE: %d / %d" % [GameState.highest_stage_cleared, GameState.MAX_STAGE]

	var has_save: bool = GameState.has_saved_run()
	if continue_button != null:
		continue_button.visible = has_save
		continue_button.disabled = not has_save
		if has_save:
			var saved_stage: int = GameState.get_saved_stage()
			continue_button.text = "Continue (Stage %d)" % saved_stage

	if has_save and continue_button != null:
		continue_button.grab_focus()
	elif new_game_button != null:
		new_game_button.grab_focus()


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


func _populate_sprite_banner() -> void:
	if sprite_banner == null or sprite_banner.get_child_count() > 0:
		return
	var icons: Array[Texture2D] = [TEX_SURVIVOR, TEX_BOMB, TEX_SHAMBLER, TEX_VOLATILE, TEX_JUGGERNAUT]
	for tex in icons:
		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(38, 38)
		icon_rect.texture = tex
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite_banner.add_child(icon_rect)


func _apply_styles() -> void:
	if menu_card != null:
		var card_sb := _make_box(Color("#0e1520"), Color("#f5bd33"), 2, 10, 0, 0)
		card_sb.shadow_size = 20
		card_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
		menu_card.add_theme_stylebox_override("panel", card_sb)

	if title_label != null:
		var tls := LabelSettings.new()
		tls.font_size = 50
		tls.font_color = Color("#ffd95a")
		tls.outline_size = 4
		tls.outline_color = Color("#06090e")
		title_label.label_settings = tls

	if subtitle_label != null:
		subtitle_label.label_settings = _make_label_settings(13, Color("#7de2ff"))

	if best_stage_badge != null:
		best_stage_badge.add_theme_stylebox_override("panel", _make_box(Color("#151f2e"), Color("#39506e"), 1, 6, 16, 5))
	if best_stage_label != null:
		best_stage_label.label_settings = _make_label_settings(13, Color("#ffe066"))

	_style_primary_button(continue_button, Color("#1b352a"), Color("#4ade80"), Color("#244738"), Color("#86efac"))
	_style_primary_button(new_game_button, Color("#1f3046"), Color("#f5bd33"), Color("#2a415e"), Color("#ffe57f"))
	_style_secondary_button(tutorial_button)
	_style_secondary_button(settings_button)
	_style_secondary_button(quit_button)


static func _style_primary_button(btn: Button, bg: Color, border: Color, hov_bg: Color, hov_border: Color) -> void:
	if btn == null:
		return
	var norm := _make_box(bg, border, 2, 6, 16, 8)
	var hov := _make_box(hov_bg, hov_border, 2, 6, 16, 8)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_color_override("font_color", Color("#ffffff"))
	btn.add_theme_font_size_override("font_size", 16)


static func _style_secondary_button(btn: Button) -> void:
	if btn == null:
		return
	var norm := _make_box(Color("#141d2a"), Color("#2f4057"), 1, 6, 16, 7)
	var hov := _make_box(Color("#1c293b"), Color("#567296"), 1, 6, 16, 7)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_color_override("font_color", Color("#dce6f5"))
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
