class_name IntroCutscene
extends Control
## Story intro, played every time NEW GAME is pressed on the title screen. When the video ends
## the survivor wakes up inside the real arena (see wake_up.gd). Skipping goes
## straight to Stage 1.

const MAIN_GAME_SCENE: String = "res://scenes/main.tscn"
## If the video cannot play or freezes this long, carry on without it.
const STALL_LIMIT: float = 6.0

var _is_leaving: bool = false
var _last_position: float = -1.0
var _stalled_for: float = 0.0

@onready var video: VideoStreamPlayer = $Video
@onready var skip_button: SkipButton = $SkipButton


func _ready() -> void:
	SfxManager.stop_music()
	video.finished.connect(_leave.bind(true))
	skip_button.skipped.connect(_leave.bind(false))
	video.play()


func _process(delta: float) -> void:
	if is_equal_approx(video.stream_position, _last_position):
		_stalled_for += delta
		if _stalled_for >= STALL_LIMIT:
			_leave(true)
	else:
		_stalled_for = 0.0
		_last_position = video.stream_position


func _leave(show_wake_up: bool) -> void:
	if _is_leaving:
		return
	_is_leaving = true
	set_process(false)
	skip_button.hide()
	WakeUp.is_pending = show_wake_up
	if show_wake_up:
		# The video ends on black and waking up starts on black.
		SceneFade.change_to(get_tree(), MAIN_GAME_SCENE, 0.0, 0.0)
	else:
		create_tween().tween_property(video, "volume_db", -50.0, SceneFade.DEFAULT_TIME)
		SceneFade.change_to(get_tree(), MAIN_GAME_SCENE)
