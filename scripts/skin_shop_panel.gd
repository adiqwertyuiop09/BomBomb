class_name SkinShopPanel
extends CanvasLayer
## Main Menu character-only skin shop modal.
## Styling comes from res://resources/ui/bombomb_theme.tres, matching
## TutorialPanel and SettingsPanel. Purchases use persistent GameState.dollar_bills
## and live-update the TitleDiorama survivor runner via GameState.skin_changed.

signal closed

const TEX_BILL: Texture2D = preload("res://assets/sprites/icon_dollar_bill.png")
const GRID_COLUMNS: int = 2

var _card_panels: Dictionary = {}       # skin_id -> PanelContainer
var _card_name_labels: Dictionary = {}  # skin_id -> Label
var _card_buttons: Array[Button] = []
var _card_button_by_id: Dictionary = {} # skin_id -> Button

var _card_normal_style: StyleBoxFlat
var _card_equipped_style: StyleBoxFlat
var _portrait_frame_style: StyleBoxFlat

@onready var coins_value_label: Label = $Root/Center/Window/Body/Header/CoinsBadge/CoinsValue
@onready var cards_grid: GridContainer = $Root/Center/Window/Body/CardsGrid
@onready var close_button: Button = $Root/Center/Window/Body/Footer/CloseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_build_card_styles()
	_build_skin_cards()

	close_button.pressed.connect(_on_close_pressed)
	MenuFocus.follow_mouse(_focus_order())
	MenuFocus.chain(_focus_order())
	_wire_grid_focus()

	GameState.dollar_bills_changed.connect(_on_dollar_bills_changed)
	GameState.skin_changed.connect(_on_skin_changed)
	refresh_shop_ui()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var is_left: bool = event.is_action_pressed("ui_left") or event.is_action_pressed("move_left")
	var is_right: bool = event.is_action_pressed("ui_right") or event.is_action_pressed("move_right")
	if not is_left and not is_right:
		return

	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused == null or not _focus_order().has(focused):
		return
	var target_path: NodePath = focused.focus_neighbor_left if is_left else focused.focus_neighbor_right
	if not target_path.is_empty():
		var target := focused.get_node_or_null(target_path) as Control
		if target != null and target != focused:
			target.grab_focus()
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()


func open_panel() -> void:
	refresh_shop_ui()
	visible = true
	var initial_btn := _card_button_by_id.get(GameState.equipped_skin) as Button
	if initial_btn != null:
		initial_btn.grab_focus()
	elif not _card_buttons.is_empty():
		_card_buttons[0].grab_focus()
	else:
		close_button.grab_focus()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func refresh_shop_ui() -> void:
	if coins_value_label != null:
		coins_value_label.text = str(GameState.dollar_bills)

	for skin in SkinCatalog.get_all_skins():
		var skin_id: String = str(skin["id"])
		var cost: int = int(skin["cost"])
		var is_owned: bool = GameState.is_skin_owned(skin_id)
		var is_equipped: bool = (GameState.equipped_skin == skin_id)

		var panel := _card_panels.get(skin_id) as PanelContainer
		if panel != null:
			panel.add_theme_stylebox_override("panel", _card_equipped_style if is_equipped else _card_normal_style)

		var name_lbl := _card_name_labels.get(skin_id) as Label
		if name_lbl != null:
			name_lbl.theme_type_variation = &"AccentHeadingLabel" if is_equipped else &"HeadingLabel"

		var btn := _card_button_by_id.get(skin_id) as Button
		if btn == null:
			continue

		if is_equipped:
			btn.text = "EQUIPPED"
			btn.icon = null
			btn.disabled = true
			btn.add_theme_color_override("font_disabled_color", Color("#ffd23f"))
		elif is_owned:
			btn.text = "EQUIP"
			btn.icon = null
			btn.disabled = false
			btn.remove_theme_color_override("font_disabled_color")
		else:
			btn.text = "BUY %d" % cost
			btn.icon = TEX_BILL
			btn.disabled = GameState.dollar_bills < cost
			btn.remove_theme_color_override("font_disabled_color")


func _build_card_styles() -> void:
	_card_normal_style = StyleBoxFlat.new()
	_card_normal_style.bg_color = Color("#131820")
	_card_normal_style.border_color = Color("#313741")
	_card_normal_style.set_border_width_all(1)
	_card_normal_style.content_margin_left = 12.0
	_card_normal_style.content_margin_top = 10.0
	_card_normal_style.content_margin_right = 12.0
	_card_normal_style.content_margin_bottom = 10.0
	_card_normal_style.anti_aliasing = false

	_card_equipped_style = StyleBoxFlat.new()
	_card_equipped_style.bg_color = Color("#1b212b")
	_card_equipped_style.border_color = Color("#ffd23f")
	_card_equipped_style.set_border_width_all(2)
	_card_equipped_style.content_margin_left = 11.0
	_card_equipped_style.content_margin_top = 9.0
	_card_equipped_style.content_margin_right = 11.0
	_card_equipped_style.content_margin_bottom = 9.0
	_card_equipped_style.anti_aliasing = false

	_portrait_frame_style = StyleBoxFlat.new()
	_portrait_frame_style.bg_color = Color("#0d1219")
	_portrait_frame_style.border_color = Color("#2d3848")
	_portrait_frame_style.set_border_width_all(1)
	_portrait_frame_style.content_margin_left = 6.0
	_portrait_frame_style.content_margin_top = 6.0
	_portrait_frame_style.content_margin_right = 6.0
	_portrait_frame_style.content_margin_bottom = 6.0
	_portrait_frame_style.anti_aliasing = false


func _build_skin_cards() -> void:
	_card_panels.clear()
	_card_name_labels.clear()
	_card_buttons.clear()
	_card_button_by_id.clear()
	if cards_grid == null:
		return

	cards_grid.columns = GRID_COLUMNS
	for child in cards_grid.get_children():
		child.queue_free()

	for skin in SkinCatalog.get_all_skins():
		var skin_id: String = str(skin["id"])
		var display_name: String = str(skin["name"])
		var desc_text: String = str(skin["description"])

		var card := PanelContainer.new()
		card.name = "SkinCard_%s" % skin_id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _card_normal_style)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var portrait_frame := PanelContainer.new()
		portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait_frame.add_theme_stylebox_override("panel", _portrait_frame_style)
		row.add_child(portrait_frame)

		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(56, 56)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		portrait.texture = SkinCatalog.get_portrait_texture(skin_id)
		portrait_frame.add_child(portrait)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)

		var name_lbl := Label.new()
		name_lbl.text = display_name
		name_lbl.theme_type_variation = &"HeadingLabel"
		name_lbl.add_theme_font_size_override("font_size", 18)
		info.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = desc_text
		desc_lbl.theme_type_variation = &"HintLabel"
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.custom_minimum_size = Vector2(0, 32)
		info.add_child(desc_lbl)

		var action_btn := Button.new()
		action_btn.name = "ActionButton"
		action_btn.custom_minimum_size = Vector2(0, 36)
		action_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		action_btn.add_theme_font_size_override("font_size", 16)
		action_btn.pressed.connect(_on_skin_button_pressed.bind(skin_id))
		info.add_child(action_btn)

		cards_grid.add_child(card)
		_card_panels[skin_id] = card
		_card_name_labels[skin_id] = name_lbl
		_card_buttons.append(action_btn)
		_card_button_by_id[skin_id] = action_btn


func _focus_order() -> Array:
	var order: Array = []
	for btn in _card_buttons:
		order.append(btn)
	order.append(close_button)
	return order


## Layer 2-column grid focus navigation on top of MenuFocus.chain so W/S moves
## vertically between rows, A/D swaps left/right columns, and focus never leaves
## the modal onto MainMenu buttons behind the scrim.
func _wire_grid_focus() -> void:
	var n: int = _card_buttons.size()
	if n == 0:
		return
	for i in range(n):
		var btn: Button = _card_buttons[i]
		var row: int = floori(float(i) / float(GRID_COLUMNS))
		var col: int = i % GRID_COLUMNS

		var peer_idx: int = row * GRID_COLUMNS + (1 - col)
		if peer_idx < n:
			var peer: Button = _card_buttons[peer_idx]
			btn.focus_neighbor_left = btn.get_path_to(peer)
			btn.focus_neighbor_right = btn.get_path_to(peer)
		else:
			btn.focus_neighbor_left = btn.get_path_to(btn)
			btn.focus_neighbor_right = btn.get_path_to(btn)

		var up_target: Control = _card_buttons[i - GRID_COLUMNS] if i >= GRID_COLUMNS else close_button
		var down_target: Control = _card_buttons[i + GRID_COLUMNS] if i + GRID_COLUMNS < n else close_button
		btn.focus_neighbor_top = btn.get_path_to(up_target)
		btn.focus_neighbor_bottom = btn.get_path_to(down_target)

	var last_btn: Button = _card_buttons[n - 1]
	close_button.focus_neighbor_top = close_button.get_path_to(last_btn)
	close_button.focus_neighbor_bottom = close_button.get_path_to(_card_buttons[0])
	close_button.focus_neighbor_left = close_button.get_path_to(close_button)
	close_button.focus_neighbor_right = close_button.get_path_to(close_button)


func _on_skin_button_pressed(skin_id: String) -> void:
	if not visible:
		return
	if GameState.is_skin_owned(skin_id):
		if GameState.equipped_skin != skin_id and GameState.equip_skin(skin_id):
			SfxManager.play("ui_click")
	else:
		if GameState.buy_skin(skin_id):
			SfxManager.play("shop_buy")
	refresh_shop_ui()
	var btn := _card_button_by_id.get(skin_id) as Button
	if btn != null:
		btn.grab_focus()


func _on_dollar_bills_changed(_amount: int) -> void:
	if visible:
		refresh_shop_ui()


func _on_skin_changed(_skin_id: String) -> void:
	if visible:
		refresh_shop_ui()


func _on_close_pressed() -> void:
	SfxManager.play("ui_click")
	close_panel()
