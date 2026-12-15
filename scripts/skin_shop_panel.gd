class_name SkinShopPanel
extends CanvasLayer
## Main Menu character-only skin shop modal.
## Styling comes from res://resources/ui/bombomb_theme.tres, matching
## TutorialPanel and SettingsPanel. Purchases use persistent GameState.dollar_bills
## and live-preview / live-update the TitleDiorama survivor runner.

signal closed

const TEX_BILL: Texture2D = preload("res://assets/sprites/icon_dollar_bill.png")
const GRID_COLUMNS: int = 2

var _cards: Array[PanelContainer] = []
var _card_panels: Dictionary = {}          # skin_id -> PanelContainer
var _card_portraits: Dictionary = {}       # skin_id -> TextureRect
var _card_portrait_frames: Dictionary = {} # skin_id -> PanelContainer
var _card_name_labels: Dictionary = {}     # skin_id -> Label
var _card_button_by_id: Dictionary = {}    # skin_id -> Button

var _focused_skin_id: String = ""
var _preview_anim_time: float = 0.0
var _title_diorama: TitleDiorama = null

var _card_normal_style: StyleBoxFlat
var _card_focused_style: StyleBoxFlat
var _card_affordable_style: StyleBoxFlat
var _card_affordable_focused_style: StyleBoxFlat
var _card_equipped_style: StyleBoxFlat
var _card_equipped_focused_style: StyleBoxFlat
var _portrait_frame_style: StyleBoxFlat
var _portrait_frame_focused_style: StyleBoxFlat
var _portrait_frame_affordable_style: StyleBoxFlat

@onready var bills_value_label: Label = $Root/Center/Window/Body/Header/BillsBadge/BillsValue
@onready var cards_grid: GridContainer = $Root/Center/Window/Body/CardsGrid
@onready var close_button: Button = $Root/Center/Window/Body/Footer/CloseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_build_card_styles()
	_build_skin_cards()

	close_button.pressed.connect(_on_close_pressed)
	close_button.focus_entered.connect(_on_close_button_focused)
	MenuFocus.follow_mouse(_focus_order())
	MenuFocus.chain(_focus_order())
	_wire_grid_focus()

	GameState.dollar_bills_changed.connect(_on_dollar_bills_changed)
	GameState.skin_changed.connect(_on_skin_changed)
	refresh_shop_ui()


func set_title_diorama(diorama: TitleDiorama) -> void:
	_title_diorama = diorama


func _process(delta: float) -> void:
	if not visible or _focused_skin_id.is_empty():
		return
	var portrait := _card_portraits.get(_focused_skin_id) as TextureRect
	if portrait == null:
		return
	var frames: SpriteFrames = SkinCatalog.get_sprite_frames(_focused_skin_id)
	if frames == null or not frames.has_animation(&"run_down"):
		return
	var frame_count: int = frames.get_frame_count(&"run_down")
	if frame_count <= 0:
		return
	var fps: float = maxf(1.0, frames.get_animation_speed(&"run_down"))
	_preview_anim_time += delta * fps
	var frame_idx: int = int(floor(_preview_anim_time)) % frame_count
	portrait.texture = frames.get_frame_texture(&"run_down", frame_idx)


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
	_focused_skin_id = ""
	_preview_anim_time = 0.0
	refresh_shop_ui()
	visible = true
	var initial_card := _card_panels.get(GameState.equipped_skin) as Control
	if initial_card != null:
		initial_card.grab_focus()
	elif not _cards.is_empty():
		_cards[0].grab_focus()
	else:
		close_button.grab_focus()


func close_panel() -> void:
	if not visible:
		return
	if not _focused_skin_id.is_empty():
		_reset_card_portrait(_focused_skin_id)
		_focused_skin_id = ""
	_preview_on_diorama(GameState.equipped_skin)
	visible = false
	closed.emit()


func refresh_shop_ui() -> void:
	if bills_value_label != null:
		bills_value_label.text = str(GameState.dollar_bills)

	for skin in SkinCatalog.get_all_skins():
		_refresh_card_visual(str(skin["id"]))


func _refresh_card_visual(skin_id: String) -> void:
	if skin_id.is_empty() or not SkinCatalog.has_skin(skin_id):
		return
	var cost: int = SkinCatalog.get_cost(skin_id)
	var is_owned: bool = GameState.is_skin_owned(skin_id)
	var is_equipped: bool = (GameState.equipped_skin == skin_id)
	var is_affordable_unowned: bool = (not is_owned) and (GameState.dollar_bills >= cost)
	var is_focused: bool = (_focused_skin_id == skin_id)

	var panel := _card_panels.get(skin_id) as PanelContainer
	if panel != null:
		var chosen_style: StyleBoxFlat = _card_normal_style
		if is_equipped:
			chosen_style = _card_equipped_focused_style if is_focused else _card_equipped_style
		elif is_affordable_unowned:
			chosen_style = _card_affordable_focused_style if is_focused else _card_affordable_style
		elif is_focused:
			chosen_style = _card_focused_style
		panel.add_theme_stylebox_override("panel", chosen_style)

	var portrait_frame := _card_portrait_frames.get(skin_id) as PanelContainer
	if portrait_frame != null:
		if is_focused:
			portrait_frame.add_theme_stylebox_override("panel", _portrait_frame_focused_style)
		elif is_affordable_unowned:
			portrait_frame.add_theme_stylebox_override("panel", _portrait_frame_affordable_style)
		else:
			portrait_frame.add_theme_stylebox_override("panel", _portrait_frame_style)

	var name_lbl := _card_name_labels.get(skin_id) as Label
	if name_lbl != null:
		name_lbl.theme_type_variation = &"AccentHeadingLabel" if is_equipped else &"HeadingLabel"

	var btn := _card_button_by_id.get(skin_id) as Button
	if btn == null:
		return

	if is_equipped:
		btn.text = "EQUIPPED"
		btn.icon = null
		btn.disabled = true
		btn.add_theme_color_override("font_disabled_color", Color("#ffd23f"))
		btn.remove_theme_color_override("font_color")
		btn.remove_theme_color_override("font_hover_color")
	elif is_owned:
		btn.text = "EQUIP"
		btn.icon = null
		btn.disabled = false
		btn.remove_theme_color_override("font_disabled_color")
		btn.remove_theme_color_override("font_color")
		btn.remove_theme_color_override("font_hover_color")
	else:
		btn.text = "BUY %d" % cost
		btn.icon = TEX_BILL
		btn.disabled = not is_affordable_unowned
		btn.remove_theme_color_override("font_disabled_color")
		if is_affordable_unowned:
			btn.add_theme_color_override("font_color", Color("#5ee389"))
			btn.add_theme_color_override("font_hover_color", Color("#9bf7ba"))
		else:
			btn.remove_theme_color_override("font_color")
			btn.remove_theme_color_override("font_hover_color")


func _build_card_styles() -> void:
	_card_normal_style = _make_card_style(Color("#131820"), Color("#313741"), 1)
	_card_focused_style = _make_card_style(Color("#1d2532"), Color("#ffe484"), 2)
	_card_affordable_style = _make_card_style(Color("#112119"), Color("#38B764"), 2)
	_card_affordable_focused_style = _make_card_style(Color("#172e22"), Color("#5ee389"), 2)
	_card_equipped_style = _make_card_style(Color("#1b212b"), Color("#ffd23f"), 2)
	_card_equipped_focused_style = _make_card_style(Color("#242c38"), Color("#fff099"), 2)

	_portrait_frame_style = _make_portrait_style(Color("#0d1219"), Color("#2d3848"))
	_portrait_frame_focused_style = _make_portrait_style(Color("#141c26"), Color("#ffd23f"))
	_portrait_frame_affordable_style = _make_portrait_style(Color("#0d1b14"), Color("#38B764"))


static func _make_card_style(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	var pad_h: float = 12.0 if border_w == 1 else 11.0
	var pad_v: float = 10.0 if border_w == 1 else 9.0
	s.content_margin_left = pad_h
	s.content_margin_top = pad_v
	s.content_margin_right = pad_h
	s.content_margin_bottom = pad_v
	s.anti_aliasing = false
	return s


static func _make_portrait_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.content_margin_left = 4.0
	s.content_margin_top = 4.0
	s.content_margin_right = 4.0
	s.content_margin_bottom = 4.0
	s.anti_aliasing = false
	return s


func _build_skin_cards() -> void:
	_cards.clear()
	_card_panels.clear()
	_card_portraits.clear()
	_card_portrait_frames.clear()
	_card_name_labels.clear()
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
		card.focus_mode = Control.FOCUS_ALL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.add_theme_stylebox_override("panel", _card_normal_style)
		card.focus_entered.connect(_on_card_focused.bind(skin_id))
		card.focus_exited.connect(_on_card_unfocused.bind(skin_id))
		card.gui_input.connect(_on_card_gui_input.bind(skin_id))

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var portrait_frame := PanelContainer.new()
		portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait_frame.add_theme_stylebox_override("panel", _portrait_frame_style)
		row.add_child(portrait_frame)

		var portrait := TextureRect.new()
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.custom_minimum_size = Vector2(60, 60)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		portrait.texture = SkinCatalog.get_portrait_texture(skin_id)
		portrait_frame.add_child(portrait)

		var info := VBoxContainer.new()
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)

		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.text = display_name
		name_lbl.theme_type_variation = &"HeadingLabel"
		name_lbl.add_theme_font_size_override("font_size", 18)
		info.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc_lbl.text = desc_text
		desc_lbl.theme_type_variation = &"HintLabel"
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.custom_minimum_size = Vector2(0, 32)
		info.add_child(desc_lbl)

		var action_btn := Button.new()
		action_btn.name = "ActionButton"
		action_btn.focus_mode = Control.FOCUS_NONE
		action_btn.custom_minimum_size = Vector2(0, 36)
		action_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		action_btn.add_theme_font_size_override("font_size", 16)
		action_btn.mouse_entered.connect(card.grab_focus)
		action_btn.pressed.connect(_on_skin_action_triggered.bind(skin_id))
		info.add_child(action_btn)

		cards_grid.add_child(card)
		_cards.append(card)
		_card_panels[skin_id] = card
		_card_portraits[skin_id] = portrait
		_card_portrait_frames[skin_id] = portrait_frame
		_card_name_labels[skin_id] = name_lbl
		_card_button_by_id[skin_id] = action_btn


func _focus_order() -> Array:
	var order: Array = []
	for card in _cards:
		order.append(card)
	order.append(close_button)
	return order


## Layer 2-column grid focus navigation on top of MenuFocus.chain so W/S moves
## vertically between rows, A/D swaps left/right columns, and focus never leaves
## the modal onto MainMenu buttons behind the scrim.
func _wire_grid_focus() -> void:
	var n: int = _cards.size()
	if n == 0:
		return
	for i in range(n):
		var card: PanelContainer = _cards[i]
		var row: int = floori(float(i) / float(GRID_COLUMNS))
		var col: int = i % GRID_COLUMNS

		var peer_idx: int = row * GRID_COLUMNS + (1 - col)
		if peer_idx < n:
			var peer: PanelContainer = _cards[peer_idx]
			card.focus_neighbor_left = card.get_path_to(peer)
			card.focus_neighbor_right = card.get_path_to(peer)
		else:
			card.focus_neighbor_left = card.get_path_to(card)
			card.focus_neighbor_right = card.get_path_to(card)

		var up_target: Control = close_button
		if i >= GRID_COLUMNS:
			up_target = _cards[i - GRID_COLUMNS]
		var down_target: Control = close_button
		if i + GRID_COLUMNS < n:
			down_target = _cards[i + GRID_COLUMNS]
		card.focus_neighbor_top = card.get_path_to(up_target)
		card.focus_neighbor_bottom = card.get_path_to(down_target)

	var last_card: PanelContainer = _cards[n - 1]
	close_button.focus_neighbor_top = close_button.get_path_to(last_card)
	close_button.focus_neighbor_bottom = close_button.get_path_to(_cards[0])
	close_button.focus_neighbor_left = close_button.get_path_to(close_button)
	close_button.focus_neighbor_right = close_button.get_path_to(close_button)


func _on_card_focused(skin_id: String) -> void:
	if not visible:
		return
	var prev_id: String = _focused_skin_id
	if not prev_id.is_empty() and prev_id != skin_id:
		_reset_card_portrait(prev_id)
	_focused_skin_id = skin_id
	_preview_anim_time = 0.0

	var portrait := _card_portraits.get(skin_id) as TextureRect
	var frames: SpriteFrames = SkinCatalog.get_sprite_frames(skin_id)
	if portrait != null and frames != null and frames.has_animation(&"run_down") and frames.get_frame_count(&"run_down") > 0:
		portrait.texture = frames.get_frame_texture(&"run_down", 0)

	if not prev_id.is_empty() and prev_id != skin_id:
		_refresh_card_visual(prev_id)
	_refresh_card_visual(skin_id)
	_preview_on_diorama(skin_id)


func _on_card_unfocused(skin_id: String) -> void:
	_reset_card_portrait(skin_id)
	if _focused_skin_id == skin_id:
		_focused_skin_id = ""
	_refresh_card_visual(skin_id)


func _on_close_button_focused() -> void:
	if not visible:
		return
	if not _focused_skin_id.is_empty():
		var prev_id: String = _focused_skin_id
		_focused_skin_id = ""
		_reset_card_portrait(prev_id)
		_refresh_card_visual(prev_id)
	_preview_on_diorama(GameState.equipped_skin)


func _on_card_gui_input(event: InputEvent, skin_id: String) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_on_skin_action_triggered(skin_id)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var card := _card_panels.get(skin_id) as Control
			if card != null:
				card.grab_focus()
			_on_skin_action_triggered(skin_id)
			get_viewport().set_input_as_handled()


func _on_skin_action_triggered(skin_id: String) -> void:
	if not visible:
		return
	if GameState.is_skin_owned(skin_id):
		if GameState.equipped_skin != skin_id and GameState.equip_skin(skin_id):
			SfxManager.play("ui_click")
	else:
		if GameState.buy_skin(skin_id):
			SfxManager.play("shop_buy")
	refresh_shop_ui()
	var card := _card_panels.get(skin_id) as Control
	if card != null:
		card.grab_focus()


func _reset_card_portrait(skin_id: String) -> void:
	var portrait := _card_portraits.get(skin_id) as TextureRect
	if portrait != null:
		portrait.texture = SkinCatalog.get_portrait_texture(skin_id)


func _resolve_title_diorama() -> TitleDiorama:
	if _title_diorama != null and is_instance_valid(_title_diorama):
		return _title_diorama
	var parent_node: Node = get_parent()
	if parent_node != null:
		_title_diorama = parent_node.get_node_or_null("DioramaView/SubViewport/TitleDiorama") as TitleDiorama
	return _title_diorama


func _preview_on_diorama(skin_id: String) -> void:
	var diorama: TitleDiorama = _resolve_title_diorama()
	if diorama != null:
		diorama.preview_skin(skin_id)


func _on_dollar_bills_changed(_amount: int) -> void:
	if visible:
		refresh_shop_ui()


func _on_skin_changed(_skin_id: String) -> void:
	if visible:
		refresh_shop_ui()


func _on_close_pressed() -> void:
	SfxManager.play("ui_click")
	close_panel()
