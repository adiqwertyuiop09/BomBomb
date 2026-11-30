class_name HUD
extends CanvasLayer

signal bomb_slot_selected(slot_index: int)
signal stage_timer_expired

const BOMB_NAMES: Array[String] = [
	"Classic",
	"Spike",
	"Frost",
	"Napalm",
	"Remote C4",
]

@export var initial_stage_seconds: int = 150
@export var countdown_enabled: bool = true

var active_slot: int = 0
var _remaining_time: float = 150.0

var _slot_panels: Array[PanelContainer] = []
var _slot_key_labels: Array[Label] = []
var _slot_name_labels: Array[Label] = []
var _slot_icons: Array[TextureRect] = []
var _active_style: StyleBoxFlat
var _inactive_style: StyleBoxFlat

@onready var hearts_row: HBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/HeartsRow
@onready var level_label: Label = $Overlay/TopBar/TopRow/LeftGroup/LevelBox/LevelLabel
@onready var xp_bar: ProgressBar = $Overlay/TopBar/TopRow/LeftGroup/LevelBox/XPBar
@onready var bomb_stats_label: Label = $Overlay/TopBar/TopRow/LeftGroup/BombStatsLabel
@onready var stage_label: Label = $Overlay/TopBar/TopRow/CenterGroup/StageLabel
@onready var timer_label: Label = $Overlay/TopBar/TopRow/CenterGroup/TimerLabel
@onready var zombie_count_label: Label = $Overlay/TopBar/TopRow/RightGroup/ZombieBadge/ZombieCountLabel
@onready var coins_label: Label = $Overlay/TopBar/TopRow/RightGroup/CoinBadge/CoinsLabel
@onready var slots_row: HBoxContainer = $Overlay/BottomHotbar/SlotsRow


func _ready() -> void:
	_remaining_time = float(initial_stage_seconds)
	set_timer_seconds(initial_stage_seconds)
	_build_slot_styles()
	_cache_slot_nodes()
	select_bomb_slot(0)


func _process(delta: float) -> void:
	for i in range(BOMB_NAMES.size()):
		if Input.is_action_just_pressed("bomb_slot_%d" % (i + 1)):
			if active_slot != i:
				select_bomb_slot(i)
			break

	if not countdown_enabled or _remaining_time <= 0.0:
		return
	var prev_whole: int = ceili(_remaining_time)
	_remaining_time = maxf(0.0, _remaining_time - delta)
	var next_whole: int = ceili(_remaining_time)
	if next_whole != prev_whole:
		set_timer_seconds(next_whole)
		if _remaining_time <= 0.0:
			stage_timer_expired.emit()


func select_bomb_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= BOMB_NAMES.size():
		return
	active_slot = slot_index
	_refresh_slot_highlights()
	bomb_slot_selected.emit(active_slot)


func set_hp(current_hp: int) -> void:
	if hearts_row == null:
		return
	for i in range(hearts_row.get_child_count()):
		var heart := hearts_row.get_child(i) as CanvasItem
		if heart != null:
			heart.modulate = Color(1.0, 1.0, 1.0, 1.0) if i < current_hp else Color(0.25, 0.25, 0.3, 0.55)


func set_level_and_xp(level: int, xp_percent: float) -> void:
	if level_label != null:
		level_label.text = "LVL %d" % level
	if xp_bar != null:
		xp_bar.value = clampf(xp_percent, 0.0, 100.0)


func set_stage(stage_num: int) -> void:
	if stage_label != null:
		stage_label.text = "STAGE %d" % stage_num


func set_timer_seconds(total_seconds: int) -> void:
	if timer_label == null:
		return
	var clamped: int = maxi(0, total_seconds)
	var mins: int = floori(float(clamped) / 60.0)
	var secs: int = clamped % 60
	timer_label.text = "%02d:%02d" % [mins, secs]


func set_zombie_count(count: int) -> void:
	if zombie_count_label != null:
		zombie_count_label.text = "%02d" % maxi(0, count)


func update_coins(amount: int) -> void:
	if coins_label != null:
		coins_label.text = str(maxi(0, amount))


func update_bomb_stats(max_bombs: int = 1, blast_range: int = 2) -> void:
	if bomb_stats_label != null:
		bomb_stats_label.text = "BOMBS %d • RNG %d" % [maxi(1, max_bombs), maxi(1, blast_range)]


func _build_slot_styles() -> void:
	_active_style = StyleBoxFlat.new()
	_active_style.bg_color = Color("#263447")
	_active_style.border_color = Color("#f5bd33")
	_active_style.set_border_width_all(2)
	_active_style.set_corner_radius_all(5)
	_active_style.content_margin_left = 8.0
	_active_style.content_margin_right = 8.0
	_active_style.content_margin_top = 4.0
	_active_style.content_margin_bottom = 4.0

	_inactive_style = StyleBoxFlat.new()
	_inactive_style.bg_color = Color("#18202c")
	_inactive_style.border_color = Color("#2c384a")
	_inactive_style.set_border_width_all(1)
	_inactive_style.set_corner_radius_all(5)
	_inactive_style.content_margin_left = 8.0
	_inactive_style.content_margin_right = 8.0
	_inactive_style.content_margin_top = 4.0
	_inactive_style.content_margin_bottom = 4.0


func _cache_slot_nodes() -> void:
	_slot_panels.clear()
	_slot_key_labels.clear()
	_slot_name_labels.clear()
	_slot_icons.clear()
	if slots_row == null:
		return

	for i in range(slots_row.get_child_count()):
		var panel := slots_row.get_child(i) as PanelContainer
		if panel == null:
			continue
		_slot_panels.append(panel)
		var icon := panel.get_node_or_null("SlotContent/BombIcon") as TextureRect
		var key_lbl := panel.get_node_or_null("SlotContent/TextCol/KeyLabel") as Label
		var name_lbl := panel.get_node_or_null("SlotContent/TextCol/NameLabel") as Label
		if key_lbl != null:
			key_lbl.add_theme_font_size_override("font_size", 11)
		if name_lbl != null:
			name_lbl.add_theme_font_size_override("font_size", 12)
		_slot_icons.append(icon)
		_slot_key_labels.append(key_lbl)
		_slot_name_labels.append(name_lbl)


func _refresh_slot_highlights() -> void:
	for i in range(_slot_panels.size()):
		var is_selected: bool = (i == active_slot)
		var panel: PanelContainer = _slot_panels[i]
		panel.add_theme_stylebox_override("panel", _active_style if is_selected else _inactive_style)

		if _slot_key_labels[i] != null:
			_slot_key_labels[i].add_theme_color_override(
				"font_color",
				Color("#ffd15c") if is_selected else Color("#6e8098")
			)
		if _slot_name_labels[i] != null:
			_slot_name_labels[i].add_theme_color_override(
				"font_color",
				Color("#ffffff") if is_selected else Color("#93a4bc")
			)
		if _slot_icons[i] != null:
			_slot_icons[i].modulate = Color(1.0, 1.0, 1.0, 1.0) if is_selected else Color(0.75, 0.8, 0.88, 0.9)
