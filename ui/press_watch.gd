# Hears every press, wheel turn and Escape anywhere in the window, before any control has it, and
# hands it to `fn`: for something floating over everything that shuts when the DM goes elsewhere
# (the loot page's matches, ui/loot_page.gd: a button's press never reaches the page, nor does a
# tap on the map or the rail; Antigravity, batch 9).
extends Node

var fn: Callable

func _input(ev: InputEvent) -> void:
	if not fn.is_valid():
		return
	if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed) \
			or (ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE):
		fn.call(ev)
