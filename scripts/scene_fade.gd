class_name SceneFade
extends CanvasLayer
## Changes scene behind a fade to black, so one never cuts straight to the next.

const DEFAULT_TIME: float = 0.35

static var _is_active: bool = false

var _cover := ColorRect.new()


static func is_active() -> bool:
	return _is_active


## Does nothing if a change is already under way, so double presses are safe.
static func change_to(tree: SceneTree, scene_path: String, out_time: float = DEFAULT_TIME, in_time: float = DEFAULT_TIME) -> void:
	if _is_active:
		return
	_is_active = true
	var fade := SceneFade.new()
	tree.root.add_child(fade)
	fade._run(scene_path, out_time, in_time)


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cover.color = Color(0.0, 0.0, 0.0, 0.0)
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_cover)


## Nothing underneath should react while the screen is going dark.
func _input(_event: InputEvent) -> void:
	if _cover.mouse_filter == Control.MOUSE_FILTER_STOP:
		get_viewport().set_input_as_handled()


func _run(scene_path: String, out_time: float, in_time: float) -> void:
	if out_time > 0.0:
		var fade_out: Tween = create_tween()
		fade_out.tween_property(_cover, "color:a", 1.0, out_time)
		await fade_out.finished
	_cover.color.a = 1.0
	get_tree().change_scene_to_file(scene_path)
	await get_tree().scene_changed
	# Two frames, so the new scene has drawn (and any loading hitch has passed).
	await get_tree().process_frame
	await get_tree().process_frame
	_is_active = false
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if in_time > 0.0:
		var fade_in: Tween = create_tween()
		fade_in.tween_property(_cover, "color:a", 0.0, in_time)
		await fade_in.finished
	queue_free()
