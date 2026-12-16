class_name MainMenu
extends Control
## Title screen. The 3D chase backdrop lives in TitleDiorama (DioramaView);
## all styling comes from res://resources/ui/bombomb_theme.tres.

const MAIN_GAME_SCENE: String = "res://scenes/main.tscn"
const INTRO_SCENE: String = "res://scenes/ui/intro.tscn"

@onready var continue_button: Button = $Layout/LeftColumn/ButtonsBox/ContinueButton
@onready var new_game_button: Button = $Layout/LeftColumn/ButtonsBox/NewGameButton
@onready var endless_button: Button = $Layout/LeftColumn/ButtonsBox/EndlessButton
@onready var skins_button: Button = $Layout/LeftColumn/ButtonsBox/SkinsButton
@onready var tutorial_button: Button = $Layout/LeftColumn/ButtonsBox/TutorialButton
@onready var settings_button: Button = $Layout/LeftColumn/ButtonsBox/SettingsButton
@onready var quit_button: Button = $Layout/LeftColumn/ButtonsBox/QuitButton
@onready var best_stage_label: Label = $Layout/LeftColumn/BestStageLabel
@onready var title_diorama: TitleDiorama = $DioramaView/SubViewport/TitleDiorama
@onready var tutorial_panel: TutorialPanel = $TutorialPanel
@onready var settings_panel: SettingsPanel = $SettingsPanel
@onready var skin_shop_panel: SkinShopPanel = $SkinShopPanel
@onready var content_warning: ContentWarning = $ContentWarning


func _ready() -> void:
	get_tree().paused = false
	WakeUp.is_pending = false
	SfxManager.play_music("title")
	SfxManager.stop_jingle()

	continue_button.pressed.connect(_on_continue_pressed)
	new_game_button.pressed.connect(_on_new_game_pressed)
	endless_button.pressed.connect(_on_endless_pressed)
	skins_button.pressed.connect(_on_skins_pressed)
	tutorial_button.pressed.connect(_on_tutorial_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	MenuFocus.follow_mouse(_menu_buttons())

	if tutorial_panel != null:
		tutorial_panel.closed.connect(_on_subpanel_closed.bind("tutorial"))
	if settings_panel != null:
		settings_panel.closed.connect(_on_subpanel_closed.bind("settings"))
	if skin_shop_panel != null:
		skin_shop_panel.set_title_diorama(title_diorama)
		skin_shop_panel.closed.connect(_on_subpanel_closed.bind("skins"))

	if not GameState.dollar_bills_changed.is_connected(_on_dollar_bills_changed):
		GameState.dollar_bills_changed.connect(_on_dollar_bills_changed)
	if not GameState.skin_changed.is_connected(_on_skin_changed):
		GameState.skin_changed.connect(_on_skin_changed)

	refresh_menu_state()
	if content_warning.visible:
		content_warning.accepted.connect(refresh_menu_state)
		content_warning.grab_initial_focus()


func refresh_menu_state() -> void:
	_refresh_meta_indicators()

	# With a save, CONTINUE is the main action and NEW GAME steps down to a
	# regular button. Without one, PLAY is the main action.
	var has_save: bool = GameState.has_saved_run()
	continue_button.visible = has_save
	continue_button.disabled = not has_save
	if has_save:
		continue_button.text = "CONTINUE  STAGE %d" % GameState.get_saved_stage()
		new_game_button.text = "NEW GAME"
		new_game_button.theme_type_variation = &""
		new_game_button.custom_minimum_size.y = 44.0
	else:
		new_game_button.text = "PLAY"
		new_game_button.theme_type_variation = &"PrimaryButton"
		new_game_button.custom_minimum_size.y = 52.0

	MenuFocus.chain(_menu_buttons())
	(continue_button if has_save else new_game_button).grab_focus()


func _refresh_meta_indicators() -> void:
	best_stage_label.text = "BEST STAGE %d / 10   •   ENDLESS BEST %d   •   BILLS %d" % [
		GameState.highest_stage_cleared,
		GameState.best_endless_floor,
		GameState.dollar_bills,
	]
	var affordable_count: int = GameState.get_affordable_unowned_skin_count()
	skins_button.text = ("SKINS  (%d NEW)" % affordable_count) if affordable_count > 0 else "SKINS"


func _on_dollar_bills_changed(_amount: int) -> void:
	_refresh_meta_indicators()


func _on_skin_changed(_skin_id: String) -> void:
	_refresh_meta_indicators()


func _menu_buttons() -> Array:
	return [continue_button, new_game_button, endless_button, skins_button, tutorial_button, settings_button, quit_button]


func _on_continue_pressed() -> void:
	SfxManager.play("ui_click")
	GameState.game_mode = GameState.GameMode.CAMPAIGN
	if GameState.load_run():
		if GameState.hp <= 0:
			GameState.hp = GameState.max_hp
			GameState.save_run()
	get_tree().paused = false
	SceneFade.change_to(get_tree(), MAIN_GAME_SCENE)


func _on_new_game_pressed() -> void:
	SfxManager.play("ui_click")
	GameState.start_campaign_new_run()
	get_tree().paused = false
	# The intro opens on black, so it needs no fade in.
	SfxManager.fade_out_music(0.6)
	SceneFade.change_to(get_tree(), INTRO_SCENE, 0.6, 0.0)


func _on_endless_pressed() -> void:
	SfxManager.play("ui_click")
	GameState.start_endless_run()
	get_tree().paused = false
	SceneFade.change_to(get_tree(), MAIN_GAME_SCENE)


func _on_skins_pressed() -> void:
	SfxManager.play("ui_click")
	if skin_shop_panel != null:
		skin_shop_panel.open_panel()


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
	if which == "tutorial":
		tutorial_button.grab_focus()
	elif which == "settings":
		settings_button.grab_focus()
	elif which == "skins":
		_refresh_meta_indicators()
		skins_button.grab_focus()
