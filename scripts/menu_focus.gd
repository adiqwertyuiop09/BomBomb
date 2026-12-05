class_name MenuFocus
extends RefCounted
## Shared keyboard/controller focus wiring for menu screens.


## Links controls into a wrapping list. Vertical lists lock left/right so the
## cursor never leaves the list; horizontal rows lock up/down instead.
## Controls hidden themselves (visible = false) are skipped, so call it again
## after toggling one. It checks each control's own flag rather than
## is_visible_in_tree(), so it also works while the whole overlay is closed.
static func chain(controls: Array, horizontal: bool = false) -> void:
	var visible_controls: Array[Control] = []
	for c in controls:
		if c is Control and (c as Control).visible:
			visible_controls.append(c)
	var n: int = visible_controls.size()
	for i in range(n):
		var c: Control = visible_controls[i]
		var prev: NodePath = c.get_path_to(visible_controls[(i - 1 + n) % n])
		var next: NodePath = c.get_path_to(visible_controls[(i + 1) % n])
		var self_path: NodePath = c.get_path_to(c)
		c.focus_previous = prev
		c.focus_next = next
		if horizontal:
			c.focus_neighbor_left = prev
			c.focus_neighbor_right = next
			c.focus_neighbor_top = self_path
			c.focus_neighbor_bottom = self_path
		else:
			c.focus_neighbor_top = prev
			c.focus_neighbor_bottom = next
			c.focus_neighbor_left = self_path
			c.focus_neighbor_right = self_path


## Mouse and keyboard share one cursor: hovering a control focuses it, so the
## focus marker always sits on whatever the player is pointing at.
static func follow_mouse(controls: Array) -> void:
	for c in controls:
		if c is Control:
			var ctrl: Control = c
			if not ctrl.mouse_entered.is_connected(ctrl.grab_focus):
				ctrl.mouse_entered.connect(ctrl.grab_focus)
