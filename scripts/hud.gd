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
const TOAST_TARGET_Y: float = 68.0
const TOAST_START_Y: float = 54.0
const BILL_TOAST_TARGET_Y: float = 54.0
const BILL_TOAST_START_Y: float = 42.0
const WAVE_BANNER_TARGET_Y: float = 108.0
const WAVE_BANNER_START_Y: float = 98.0
const STAT_PIP_EMPTY_COLOR: Color = Color("#262B34")
const STAT_BOMB_FILL_COLOR: Color = Color("#F4A236")
const STAT_RANGE_FILL_COLOR: Color = Color("#E85D4A")
const STAT_SPEED_FILL_COLOR: Color = Color("#4CC9F0")

@export var initial_stage_seconds: int = 150
@export var countdown_enabled: bool = true

var active_slot: int = 0
var _remaining_time: float = 150.0
var _expired_emitted: bool = false
var _ult_pulse_time: float = 0.0

var _slot_panels: Array[PanelContainer] = []
var _slot_key_labels: Array[Label] = []
var _slot_name_labels: Array[Label] = []
var _slot_icons: Array[TextureRect] = []

var _active_style: StyleBoxFlat
var _inactive_style: StyleBoxFlat
var _locked_style: StyleBoxFlat
var _slot_next_unlock_style: StyleBoxFlat
var _ult_idle_style: StyleBoxFlat
var _ult_ready_style: StyleBoxFlat

var _xp_hint_label: Label = null
var _unlock_toast: PanelContainer = null
var _toast_icon: TextureRect = null
var _toast_title: Label = null
var _toast_subtitle: Label = null
var _toast_tween: Tween = null
var _slot_pulse_tweens: Dictionary = {}
var _last_displayed_bills: int = -1
var _bills_pulse_tween: Tween = null
var _bill_toast_tween: Tween = null
var _wave_banner_tween: Tween = null
var _last_bomb_level: int = -1
var _last_range_level: int = -1
var _last_speed_level: int = -1
var _stat_row_tweens: Dictionary = {}

@onready var overlay: Control = $Overlay
@onready var survivor_icon: TextureRect = $Overlay/TopBar/TopRow/LeftGroup/PortraitFrame/SurvivorIcon
@onready var hearts_row: HBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/HeartsRow
@onready var level_box: VBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/LevelBox
@onready var level_label: Label = $Overlay/TopBar/TopRow/LeftGroup/LevelBox/LevelLabel
@onready var xp_bar: ProgressBar = $Overlay/TopBar/TopRow/LeftGroup/LevelBox/XPBar
@onready var bomb_row: HBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/BombRow
@onready var bomb_pip_bar: HBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/BombRow/PipBar
@onready var bomb_value_label: Label = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/BombRow/ValueLabel
@onready var range_row: HBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/RangeRow
@onready var range_pip_bar: HBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/RangeRow/PipBar
@onready var range_value_label: Label = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/RangeRow/ValueLabel
@onready var speed_row: HBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/SpeedRow
@onready var speed_pip_bar: HBoxContainer = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/SpeedRow/PipBar
@onready var speed_value_label: Label = $Overlay/TopBar/TopRow/LeftGroup/StatsPanel/StatsBox/SpeedRow/ValueLabel
@onready var stage_label: Label = $Overlay/TopBar/TopRow/CenterGroup/StageLabel
@onready var timer_label: Label = $Overlay/TopBar/TopRow/CenterGroup/TimerLabel
@onready var zombie_count_label: Label = $Overlay/TopBar/TopRow/RightGroup/ZombieBadge/ZombieCountLabel
@onready var coins_label: Label = $Overlay/TopBar/TopRow/RightGroup/CoinBadge/CoinsLabel
@onready var bills_badge: HBoxContainer = $Overlay/TopBar/TopRow/RightGroup/BillsBadge
@onready var bills_label: Label = $Overlay/TopBar/TopRow/RightGroup/BillsBadge/BillsLabel
@onready var slots_row: HBoxContainer = $Overlay/BottomHotbar/SlotsRow
@onready var ultimate_slot_panel: PanelContainer = $Overlay/BottomHotbar/SlotsRow/UltimateSlot
@onready var ult_nuke_icon: TextureRect = $Overlay/BottomHotbar/SlotsRow/UltimateSlot/SlotContent/NukeIcon
@onready var ult_key_label: Label = $Overlay/BottomHotbar/SlotsRow/UltimateSlot/SlotContent/TextCol/KeyLabel
@onready var ult_charge_bar: ProgressBar = $Overlay/BottomHotbar/SlotsRow/UltimateSlot/SlotContent/TextCol/ChargeBar
@onready var screen_flash: ColorRect = $Overlay/ScreenFlash
@onready var boss_bar_panel: PanelContainer = $Overlay/BossBarPanel
@onready var boss_name_label: Label = $Overlay/BossBarPanel/BossVBox/HeaderRow/BossNameLabel
@onready var boss_hp_label: Label = $Overlay/BossBarPanel/BossVBox/HeaderRow/BossHPLabel
var _boss_bar_tween: Tween = null
@onready var boss_hp_bar: ProgressBar = $Overlay/BossBarPanel/BossVBox/BossHPBar
@onready var bill_toast: PanelContainer = $BillToastLayer/BillToast
@onready var bill_toast_title: Label = $BillToastLayer/BillToast/Content/TextCol/TitleLabel
@onready var bill_toast_subtitle: Label = $BillToastLayer/BillToast/Content/TextCol/SubtitleLabel
@onready var wave_banner: PanelContainer = $Overlay/WaveBanner
@onready var wave_banner_title: Label = $Overlay/WaveBanner/BannerVBox/TitleLabel
@onready var wave_banner_subtitle: Label = $Overlay/WaveBanner/BannerVBox/SubtitleLabel


func show_boss_bar(boss_title: String, current_hp: int, max_hp: int) -> void:
	update_boss_bar(boss_title, current_hp, max_hp)
	if boss_bar_panel != null:
		boss_bar_panel.visible = true


func update_boss_bar(boss_title: String, current_hp: int, max_hp: int) -> void:
	var safe_max: int = maxi(1, max_hp)
	var safe_cur: int = clampi(current_hp, 0, safe_max)
	if boss_name_label != null:
		boss_name_label.text = boss_title
	if boss_hp_label != null:
		boss_hp_label.text = "%d / %d" % [safe_cur, safe_max]
	if boss_hp_bar != null:
		boss_hp_bar.max_value = float(safe_max)
		boss_hp_bar.value = float(safe_cur)
	if boss_bar_panel != null and safe_cur <= 0:
		boss_bar_panel.visible = false


## Red flash on the health bar when the boss bleeds. Colour only, no layout change.
func flash_boss_bar() -> void:
	if boss_hp_bar == null:
		return
	if _boss_bar_tween != null:
		_boss_bar_tween.kill()
	boss_hp_bar.modulate = Color(2.2, 0.5, 0.5, 1.0)
	_boss_bar_tween = boss_hp_bar.create_tween()
	_boss_bar_tween.tween_property(boss_hp_bar, "modulate", Color.WHITE, 0.45)


func hide_boss_bar() -> void:
	if boss_bar_panel != null:
		boss_bar_panel.visible = false


func _ready() -> void:
	_build_slot_styles()
	_cache_slot_nodes()
	_build_xp_hint_label()
	_build_unlock_toast()

	if ult_key_label != null:
		ult_key_label.add_theme_font_size_override("font_size", 11)

	GameState.stage_changed.connect(set_stage)
	GameState.coins_changed.connect(update_coins)
	GameState.hp_changed.connect(_on_game_state_hp_changed)
	GameState.xp_changed.connect(_on_game_state_xp_changed)
	GameState.leveled_up.connect(_on_game_state_leveled_up)
	GameState.bomb_stats_changed.connect(update_bomb_stats)
	GameState.move_speed_changed.connect(update_move_speed)
	GameState.unlocked_bomb_slots_changed.connect(_on_unlocked_slots_changed)
	GameState.bomb_ammo_changed.connect(_on_bomb_ammo_changed)
	GameState.bomb_slot_depleted.connect(_on_bomb_slot_depleted)
	GameState.ultimate_charge_changed.connect(update_ultimate_charge)
	GameState.skin_changed.connect(update_survivor_portrait)
	GameState.dollar_bills_changed.connect(update_dollar_bills)
	GameState.run_reset.connect(_on_run_reset)

	sync_from_game_state()
	select_bomb_slot(0)
	reset_stage_timer(initial_stage_seconds)


func _process(delta: float) -> void:
	for i in range(BOMB_NAMES.size()):
		if Input.is_action_just_pressed("bomb_slot_%d" % (i + 1)):
			if active_slot != i and GameState.can_use_bomb_slot(i + 1):
				SfxManager.play("ui_click")
				select_bomb_slot(i)
			break

	_animate_ultimate_slot(delta)

	if not countdown_enabled or _remaining_time <= 0.0:
		return

	var prev_whole: int = ceili(_remaining_time)
	_remaining_time = maxf(0.0, _remaining_time - delta)
	var next_whole: int = ceili(_remaining_time)
	if next_whole != prev_whole:
		set_timer_seconds(next_whole)
	if _remaining_time <= 0.0 and not _expired_emitted:
		_expired_emitted = true
		set_timer_seconds(0)
		stage_timer_expired.emit()


func sync_from_game_state() -> void:
	_clear_unlock_feedback()
	set_stage(GameState.current_stage)
	set_hp(GameState.hp)
	set_level_and_xp(GameState.level, GameState.get_xp_percent())
	update_xp(GameState.xp, GameState.xp_to_next_level)
	update_coins(GameState.coins)
	update_dollar_bills(GameState.dollar_bills)
	update_bomb_stats(GameState.max_bombs, GameState.blast_range)
	update_move_speed(GameState.move_speed)
	update_ultimate_charge(GameState.ultimate_charge)
	update_survivor_portrait(GameState.equipped_skin)
	_refresh_slot_highlights()


func reset_stage_timer(seconds: int = 150) -> void:
	_remaining_time = float(maxi(1, seconds))
	_expired_emitted = false
	countdown_enabled = true
	set_timer_seconds(seconds)


func set_timer_active(active: bool) -> void:
	countdown_enabled = active


func select_bomb_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= BOMB_NAMES.size():
		return
	if not GameState.can_use_bomb_slot(slot_index + 1):
		slot_index = 0
	active_slot = slot_index
	_refresh_slot_highlights()
	bomb_slot_selected.emit(active_slot)


func update_ultimate_charge(charge: float) -> void:
	var clamped: float = clampf(charge, 0.0, 100.0)
	if ult_charge_bar != null:
		ult_charge_bar.value = clamped
	var is_ult_ready: bool = clamped >= 100.0 - 0.01
	if ult_key_label != null:
		ult_key_label.text = "[R] READY!" if is_ult_ready else "[R] %d%%" % floori(clamped)
		ult_key_label.add_theme_color_override("font_color", Color("#ffe45e") if is_ult_ready else Color("#93a4bc"))
	if ultimate_slot_panel != null:
		ultimate_slot_panel.add_theme_stylebox_override("panel", _ult_ready_style if is_ult_ready else _ult_idle_style)
		if not is_ult_ready:
			ultimate_slot_panel.modulate = Color.WHITE
	if ult_nuke_icon != null and not is_ult_ready:
		ult_nuke_icon.modulate = Color(0.75, 0.8, 0.88, 0.85)


func trigger_white_flash() -> void:
	if screen_flash == null:
		return
	screen_flash.color = Color(1.0, 0.98, 0.88, 0.68)
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(screen_flash, "color:a", 0.0, 0.30)


func update_survivor_portrait(skin_id: String = GameState.equipped_skin) -> void:
	if survivor_icon != null:
		survivor_icon.texture = SkinCatalog.get_portrait_texture(skin_id)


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


func update_xp(xp: int, xp_to_next: int) -> void:
	if _xp_hint_label == null:
		return
	var safe_xp: int = maxi(0, xp)
	var safe_next: int = maxi(1, xp_to_next)
	var next_slot: int = _get_next_locked_slot()
	if next_slot >= 2 and next_slot <= BOMB_NAMES.size():
		_xp_hint_label.text = "%d/%d XP → [%d] %s" % [safe_xp, safe_next, next_slot, BOMB_NAMES[next_slot - 1]]
	else:
		_xp_hint_label.text = "%d/%d XP" % [safe_xp, safe_next]


func set_stage(stage_num: int) -> void:
	if stage_label != null:
		var prefix: String = "FLOOR" if GameState.game_mode == GameState.GameMode.ENDLESS else "STAGE"
		stage_label.text = "%s %d" % [prefix, stage_num]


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


func update_dollar_bills(amount: int) -> void:
	var safe_amount: int = maxi(0, amount)
	var is_endless: bool = (GameState.game_mode == GameState.GameMode.ENDLESS)
	if bills_badge != null:
		bills_badge.visible = is_endless
	if bills_label != null:
		if is_endless and GameState.endless_bills_earned_this_run > 0:
			bills_label.text = "%d (+%d)" % [GameState.dollar_bills, GameState.endless_bills_earned_this_run]
		else:
			bills_label.text = "%d" % GameState.dollar_bills
	if _last_displayed_bills >= 0 and safe_amount > _last_displayed_bills:
		_pulse_bills_badge()
	_last_displayed_bills = safe_amount


func _pulse_bills_badge() -> void:
	if bills_badge == null or not bills_badge.visible:
		return
	if _bills_pulse_tween != null and _bills_pulse_tween.is_valid():
		_bills_pulse_tween.kill()
	var badge_size: Vector2 = bills_badge.size if bills_badge.size.x > 0.0 else bills_badge.get_combined_minimum_size()
	bills_badge.pivot_offset = badge_size * 0.5
	bills_badge.scale = Vector2.ONE
	bills_badge.modulate = Color.WHITE
	var tw: Tween = bills_badge.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(bills_badge, "scale", Vector2(1.16, 1.16), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(bills_badge, "modulate", Color(0.85, 1.85, 1.15, 1.0), 0.14)
	tw.tween_property(bills_badge, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(bills_badge, "modulate", Color.WHITE, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_bills_pulse_tween = tw


func show_bill_gain_toast(amount: int, subtitle: String = "") -> void:
	if bill_toast == null or amount <= 0:
		return
	if bill_toast_title != null:
		bill_toast_title.text = "+1 BILL!" if amount == 1 else "+%d BILLS!" % amount
	if bill_toast_subtitle != null:
		bill_toast_subtitle.text = subtitle
		bill_toast_subtitle.visible = not subtitle.is_empty()

	if _bill_toast_tween != null and _bill_toast_tween.is_valid():
		_bill_toast_tween.kill()

	bill_toast.offset_left = -20.0
	bill_toast.offset_right = -20.0
	bill_toast.offset_top = BILL_TOAST_START_Y
	bill_toast.offset_bottom = BILL_TOAST_START_Y
	bill_toast.modulate.a = 0.0
	bill_toast.visible = true

	var tw: Tween = bill_toast.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(bill_toast, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(bill_toast, "offset_top", BILL_TOAST_TARGET_Y, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(bill_toast, "offset_bottom", BILL_TOAST_TARGET_Y, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.0)
	tw.tween_property(bill_toast, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(bill_toast.hide)
	_bill_toast_tween = tw


func show_wave_banner(title: String, subtitle: String = "") -> void:
	if wave_banner == null or title.is_empty():
		return
	if wave_banner_title != null:
		wave_banner_title.text = title
	if wave_banner_subtitle != null:
		wave_banner_subtitle.text = subtitle
		wave_banner_subtitle.visible = not subtitle.is_empty()

	var style := wave_banner.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		if title.contains("BOSS"):
			style.border_color = Color("#e64855")
		elif title.contains("CYCLE"):
			style.border_color = Color("#4cc9f0")
		else:
			style.border_color = Color("#f5bd33")

	if _wave_banner_tween != null and _wave_banner_tween.is_valid():
		_wave_banner_tween.kill()

	wave_banner.offset_left = 0.0
	wave_banner.offset_right = 0.0
	wave_banner.offset_top = WAVE_BANNER_START_Y
	wave_banner.offset_bottom = WAVE_BANNER_START_Y
	wave_banner.modulate.a = 0.0
	wave_banner.visible = true

	var tw: Tween = wave_banner.create_tween()
	tw.tween_property(wave_banner, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(wave_banner, "offset_top", WAVE_BANNER_TARGET_Y, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(wave_banner, "offset_bottom", WAVE_BANNER_TARGET_Y, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.63)
	tw.tween_property(wave_banner, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(wave_banner.hide)
	_wave_banner_tween = tw


func update_bomb_stats(max_bombs: int = 1, blast_range: int = 2) -> void:
	var bomb_level: int = clampi(max_bombs, 1, 6)
	var range_level: int = clampi(blast_range, 1, 7)
	_apply_stat_row(bomb_pip_bar, bomb_value_label, bomb_level, 6, STAT_BOMB_FILL_COLOR)
	_apply_stat_row(range_pip_bar, range_value_label, range_level, 7, STAT_RANGE_FILL_COLOR)
	if _last_bomb_level >= 0 and bomb_level > _last_bomb_level:
		_flash_stat_row("bomb", bomb_row, STAT_BOMB_FILL_COLOR)
	if _last_range_level >= 0 and range_level > _last_range_level:
		_flash_stat_row("range", range_row, STAT_RANGE_FILL_COLOR)
	_last_bomb_level = bomb_level
	_last_range_level = range_level


func update_move_speed(move_speed: float = GameState.DEFAULT_MOVE_SPEED) -> void:
	var speed_level: int = clampi(roundi((move_speed - 200.0) / 25.0) + 1, 1, 6)
	_apply_stat_row(speed_pip_bar, speed_value_label, speed_level, 6, STAT_SPEED_FILL_COLOR)
	if _last_speed_level >= 0 and speed_level > _last_speed_level:
		_flash_stat_row("speed", speed_row, STAT_SPEED_FILL_COLOR)
	_last_speed_level = speed_level


func _apply_stat_row(pip_bar: HBoxContainer, value_label: Label, filled_count: int, total_pips: int, fill_color: Color) -> void:
	if pip_bar != null:
		var count: int = pip_bar.get_child_count()
		for i in range(count):
			var pip := pip_bar.get_child(i) as ColorRect
			if pip != null:
				pip.color = fill_color if i < filled_count else STAT_PIP_EMPTY_COLOR
	if value_label != null:
		value_label.text = "%d/%d" % [filled_count, total_pips]


func _flash_stat_row(row_key: String, row: Control, accent_color: Color) -> void:
	if row == null:
		return
	var prev: Variant = _stat_row_tweens.get(row_key, null)
	if prev is Tween and (prev as Tween).is_valid():
		(prev as Tween).kill()
	var hdr_flash := Color(
		1.0 + accent_color.r * 0.95,
		1.0 + accent_color.g * 0.95,
		1.0 + accent_color.b * 0.95,
		1.0
	)
	row.modulate = Color.WHITE
	var tw: Tween = row.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(row, "modulate", hdr_flash, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(row, "modulate", Color.WHITE, 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_stat_row_tweens[row_key] = tw


func _animate_ultimate_slot(delta: float) -> void:
	if ultimate_slot_panel == null:
		return
	if GameState.ultimate_charge >= 100.0 - 0.01:
		_ult_pulse_time += delta * 8.0
		var wave: float = 0.5 + 0.5 * sin(_ult_pulse_time)
		ultimate_slot_panel.modulate = Color.WHITE.lerp(Color(1.32, 1.24, 0.78, 1.0), wave)
		if ult_nuke_icon != null:
			ult_nuke_icon.modulate = Color.WHITE.lerp(Color(1.35, 1.3, 0.85, 1.0), wave)


func _on_game_state_hp_changed(new_hp: int, _max_hp: int) -> void:
	set_hp(new_hp)


func _on_game_state_xp_changed(level: int, xp: int, xp_to_next: int) -> void:
	set_level_and_xp(level, GameState.get_xp_percent())
	update_xp(xp, xp_to_next)


func _on_game_state_leveled_up(new_level: int) -> void:
	set_level_and_xp(new_level, GameState.get_xp_percent())
	update_xp(GameState.xp, GameState.xp_to_next_level)
	_refresh_slot_highlights()
	if level_label != null:
		var tw: Tween = create_tween()
		tw.tween_property(level_label, "modulate", Color(1.5, 1.4, 0.7, 1.0), 0.12)
		tw.tween_property(level_label, "modulate", Color.WHITE, 0.35)
	if GameState.LEVEL_UNLOCK_TABLE.has(new_level):
		var info: Dictionary = GameState.LEVEL_UNLOCK_TABLE[new_level]
		var unlocked_slot: int = int(info.get("slot", -1))
		var starter_ammo: int = int(info.get("ammo", 0))
		_show_unlock_toast(unlocked_slot, starter_ammo)
		_pulse_unlocked_slot(unlocked_slot)


func _on_unlocked_slots_changed(_slots: Array[int]) -> void:
	update_xp(GameState.xp, GameState.xp_to_next_level)
	_refresh_slot_highlights()


func _on_bomb_ammo_changed(_slot_num: int, _ammo: int) -> void:
	_refresh_slot_highlights()


func _on_bomb_slot_depleted(slot_num: int) -> void:
	if active_slot + 1 == slot_num:
		select_bomb_slot(0)
	else:
		_refresh_slot_highlights()


func _on_run_reset() -> void:
	_last_displayed_bills = -1
	_last_bomb_level = -1
	_last_range_level = -1
	_last_speed_level = -1
	select_bomb_slot(0)
	sync_from_game_state()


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

	_locked_style = StyleBoxFlat.new()
	_locked_style.bg_color = Color("#10151e")
	_locked_style.border_color = Color("#1d2633")
	_locked_style.set_border_width_all(1)
	_locked_style.set_corner_radius_all(5)
	_locked_style.content_margin_left = 8.0
	_locked_style.content_margin_right = 8.0
	_locked_style.content_margin_top = 4.0
	_locked_style.content_margin_bottom = 4.0

	_slot_next_unlock_style = StyleBoxFlat.new()
	_slot_next_unlock_style.bg_color = Color("#131c28")
	_slot_next_unlock_style.border_color = Color("#2d6b78")
	_slot_next_unlock_style.set_border_width_all(1)
	_slot_next_unlock_style.set_corner_radius_all(5)
	_slot_next_unlock_style.content_margin_left = 8.0
	_slot_next_unlock_style.content_margin_right = 8.0
	_slot_next_unlock_style.content_margin_top = 4.0
	_slot_next_unlock_style.content_margin_bottom = 4.0

	_ult_idle_style = StyleBoxFlat.new()
	_ult_idle_style.bg_color = Color("#192230")
	_ult_idle_style.border_color = Color("#3d4f68")
	_ult_idle_style.set_border_width_all(1)
	_ult_idle_style.set_corner_radius_all(5)
	_ult_idle_style.content_margin_left = 8.0
	_ult_idle_style.content_margin_right = 8.0
	_ult_idle_style.content_margin_top = 4.0
	_ult_idle_style.content_margin_bottom = 4.0

	_ult_ready_style = StyleBoxFlat.new()
	_ult_ready_style.bg_color = Color("#36301b")
	_ult_ready_style.border_color = Color("#ffd230")
	_ult_ready_style.set_border_width_all(2)
	_ult_ready_style.set_corner_radius_all(5)
	_ult_ready_style.content_margin_left = 8.0
	_ult_ready_style.content_margin_right = 8.0
	_ult_ready_style.content_margin_top = 4.0
	_ult_ready_style.content_margin_bottom = 4.0


func _cache_slot_nodes() -> void:
	_slot_panels.clear()
	_slot_key_labels.clear()
	_slot_name_labels.clear()
	_slot_icons.clear()
	if slots_row == null:
		return

	var limit: int = mini(BOMB_NAMES.size(), slots_row.get_child_count())
	for i in range(limit):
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


func _build_xp_hint_label() -> void:
	if level_box == null:
		return
	level_box.add_theme_constant_override("separation", 1)
	_xp_hint_label = Label.new()
	_xp_hint_label.name = "XPHintLabel"
	_xp_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var settings := LabelSettings.new()
	settings.font_size = 10
	settings.font_color = Color("#93a4bc")
	settings.outline_size = 1
	settings.outline_color = Color("#0b0f14")
	_xp_hint_label.label_settings = settings

	level_box.add_child(_xp_hint_label)


func _build_unlock_toast() -> void:
	if overlay == null:
		return
	_unlock_toast = PanelContainer.new()
	_unlock_toast.name = "UnlockToast"
	_unlock_toast.visible = false
	_unlock_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unlock_toast.anchor_left = 0.5
	_unlock_toast.anchor_right = 0.5
	_unlock_toast.anchor_top = 0.0
	_unlock_toast.anchor_bottom = 0.0
	_unlock_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_unlock_toast.grow_vertical = Control.GROW_DIRECTION_END
	_unlock_toast.offset_left = 0.0
	_unlock_toast.offset_right = 0.0
	_unlock_toast.offset_top = TOAST_TARGET_Y
	_unlock_toast.offset_bottom = TOAST_TARGET_Y

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#141b24")
	panel_style.border_color = Color("#f5bd33")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(6)
	panel_style.content_margin_left = 14.0
	panel_style.content_margin_top = 8.0
	panel_style.content_margin_right = 14.0
	panel_style.content_margin_bottom = 8.0
	_unlock_toast.add_theme_stylebox_override("panel", panel_style)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 10)
	_unlock_toast.add_child(hbox)

	_toast_icon = TextureRect.new()
	_toast_icon.custom_minimum_size = Vector2(28, 28)
	_toast_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_toast_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_toast_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_toast_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_toast_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_toast_icon)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.add_theme_constant_override("separation", 1)
	hbox.add_child(text_col)

	_toast_title = Label.new()
	_toast_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_settings := LabelSettings.new()
	title_settings.font_size = 14
	title_settings.font_color = Color("#ffd15c")
	title_settings.outline_size = 2
	title_settings.outline_color = Color("#0b0f14")
	_toast_title.label_settings = title_settings
	text_col.add_child(_toast_title)

	_toast_subtitle = Label.new()
	_toast_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub_settings := LabelSettings.new()
	sub_settings.font_size = 11
	sub_settings.font_color = Color("#e2e8f0")
	sub_settings.outline_size = 1
	sub_settings.outline_color = Color("#0b0f14")
	_toast_subtitle.label_settings = sub_settings
	text_col.add_child(_toast_subtitle)

	overlay.add_child(_unlock_toast)


func _show_unlock_toast(slot_num: int, starter_ammo: int) -> void:
	if _unlock_toast == null or slot_num < 2 or slot_num > BOMB_NAMES.size():
		return
	var slot_idx: int = slot_num - 1
	if _toast_icon != null and slot_idx < _slot_icons.size() and _slot_icons[slot_idx] != null:
		_toast_icon.texture = _slot_icons[slot_idx].texture

	var upper_name: String = BOMB_NAMES[slot_idx].to_upper()
	if _toast_title != null:
		if slot_num == GameState.BombType.REMOTE_C4:
			_toast_title.text = "UNLOCKED [%d] %s!" % [slot_num, upper_name]
		else:
			_toast_title.text = "UNLOCKED [%d] %s BOMB!" % [slot_num, upper_name]
	if _toast_subtitle != null:
		_toast_subtitle.text = "+%d AMMO • PRESS [%d] TO EQUIP" % [starter_ammo, slot_num]

	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()

	_unlock_toast.offset_left = 0.0
	_unlock_toast.offset_right = 0.0
	_unlock_toast.offset_top = TOAST_START_Y
	_unlock_toast.offset_bottom = TOAST_START_Y
	_unlock_toast.modulate.a = 0.0
	_unlock_toast.visible = true

	var tw: Tween = create_tween()
	tw.tween_property(_unlock_toast, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_unlock_toast, "offset_top", TOAST_TARGET_Y, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_unlock_toast, "offset_bottom", TOAST_TARGET_Y, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.6)
	tw.tween_property(_unlock_toast, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_unlock_toast.hide)
	_toast_tween = tw


func _pulse_unlocked_slot(slot_num: int) -> void:
	var slot_idx: int = slot_num - 1
	if slot_idx < 0 or slot_idx >= _slot_panels.size():
		return
	var panel: PanelContainer = _slot_panels[slot_idx]
	if panel == null:
		return

	var prev: Variant = _slot_pulse_tweens.get(slot_idx, null)
	if prev is Tween and (prev as Tween).is_valid():
		(prev as Tween).kill()

	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2.ONE
	panel.modulate = Color.WHITE

	var tw: Tween = create_tween()
	tw.tween_property(panel, "scale", Vector2(1.12, 1.12), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(panel, "modulate", Color(1.45, 1.32, 0.75, 1.0), 0.16)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(panel, "modulate", Color.WHITE, 1.04).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_slot_pulse_tweens[slot_idx] = tw


func _clear_unlock_feedback() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null
	if _unlock_toast != null:
		_unlock_toast.visible = false
		_unlock_toast.modulate.a = 0.0

	if _wave_banner_tween != null and _wave_banner_tween.is_valid():
		_wave_banner_tween.kill()
	_wave_banner_tween = null
	if wave_banner != null:
		wave_banner.visible = false
		wave_banner.modulate.a = 0.0

	for tw in _slot_pulse_tweens.values():
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
	_slot_pulse_tweens.clear()
	for panel in _slot_panels:
		if panel != null:
			panel.scale = Vector2.ONE
			panel.modulate = Color.WHITE


func _get_unlock_level_for_slot(slot_num: int) -> int:
	for lvl in GameState.LEVEL_UNLOCK_TABLE.keys():
		var info: Dictionary = GameState.LEVEL_UNLOCK_TABLE[lvl]
		if int(info.get("slot", -1)) == slot_num:
			return int(lvl)
	return slot_num


func _get_next_locked_slot() -> int:
	var best_slot: int = -1
	var best_level: int = 999999
	for lvl in GameState.LEVEL_UNLOCK_TABLE.keys():
		var info: Dictionary = GameState.LEVEL_UNLOCK_TABLE[lvl]
		var slot_num: int = int(info.get("slot", -1))
		if slot_num >= 2 and slot_num <= BOMB_NAMES.size() and not GameState.is_bomb_slot_unlocked(slot_num):
			if int(lvl) < best_level:
				best_level = int(lvl)
				best_slot = slot_num
	return best_slot


func _refresh_slot_highlights() -> void:
	var next_locked_slot: int = _get_next_locked_slot()
	for i in range(_slot_panels.size()):
		var slot_num: int = i + 1
		var is_unlocked: bool = GameState.is_bomb_slot_unlocked(slot_num)
		var is_next_unlock: bool = (not is_unlocked and slot_num == next_locked_slot)
		var ammo: int = GameState.get_bomb_ammo(slot_num)
		var is_selected: bool = (i == active_slot and is_unlocked)
		var panel: PanelContainer = _slot_panels[i]

		if not is_unlocked:
			panel.add_theme_stylebox_override("panel", _slot_next_unlock_style if is_next_unlock else _locked_style)
		elif is_selected:
			panel.add_theme_stylebox_override("panel", _active_style)
		else:
			panel.add_theme_stylebox_override("panel", _inactive_style)

		if _slot_key_labels[i] != null:
			if slot_num == 1:
				_slot_key_labels[i].text = "[1] ∞"
			elif not is_unlocked:
				_slot_key_labels[i].text = "[%d] LVL %d" % [slot_num, _get_unlock_level_for_slot(slot_num)]
			else:
				_slot_key_labels[i].text = "[%d] x%d" % [slot_num, ammo]

			if is_next_unlock:
				_slot_key_labels[i].add_theme_color_override("font_color", Color("#7ef0ff"))
			elif not is_unlocked:
				_slot_key_labels[i].add_theme_color_override("font_color", Color("#475569"))
			elif slot_num > 1 and ammo <= 0:
				_slot_key_labels[i].add_theme_color_override("font_color", Color("#d96666"))
			elif is_selected:
				_slot_key_labels[i].add_theme_color_override("font_color", Color("#ffd15c"))
			else:
				_slot_key_labels[i].add_theme_color_override("font_color", Color("#7f93ad"))

		if _slot_name_labels[i] != null:
			if is_next_unlock:
				_slot_name_labels[i].add_theme_color_override("font_color", Color("#93a4bc"))
			elif not is_unlocked:
				_slot_name_labels[i].add_theme_color_override("font_color", Color("#475569"))
			elif slot_num > 1 and ammo <= 0:
				_slot_name_labels[i].add_theme_color_override("font_color", Color("#64748b"))
			elif is_selected:
				_slot_name_labels[i].add_theme_color_override("font_color", Color("#ffffff"))
			else:
				_slot_name_labels[i].add_theme_color_override("font_color", Color("#93a4bc"))

		if _slot_icons[i] != null:
			if is_next_unlock:
				_slot_icons[i].modulate = Color(0.55, 0.62, 0.72, 0.75)
			elif not is_unlocked:
				_slot_icons[i].modulate = Color(0.32, 0.35, 0.42, 0.45)
			elif slot_num > 1 and ammo <= 0:
				_slot_icons[i].modulate = Color(0.5, 0.52, 0.58, 0.65)
			elif is_selected:
				_slot_icons[i].modulate = Color.WHITE
			else:
				_slot_icons[i].modulate = Color(0.78, 0.82, 0.9, 0.92)
