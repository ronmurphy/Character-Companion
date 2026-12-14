# The phone's Back, in one place (main.gd adds one): it closes what's open, and never the app at a
# table. Seen on the tablet 2026-12-14: the turn order's menu (Make it their turn, Earlier…) was
# open mid-fight and Back closed the whole app, since only some windows claimed Back for themselves.
#   1. A window that answers Back itself (cc_modal: the pickers, the HP pad, the tour; cc_back_self:
#      the Map screen) does, as before.
#   2. Else the top pop-up closes (cc_back: the turn order's and the map's cards, with their own
#      close in the "cc_back" meta; cc_popup: the sheet's questions), and the app stays.
#   3. Else, at a table (hosting or joined) or in a fight, nothing: an edge swipe on a phone is Back,
#      and a player shouldn't drop out mid-turn by one.
#   4. Else the app closes, as Android's Back does.
extends Node

const TableNet := preload("res://core/table_net.gd")

# For a pop-up: Back closes it with `close` (which tidies its owner) instead of the app.
static func claim(pop: Node, close: Callable) -> void:
	pop.add_to_group("cc_back")
	pop.set_meta("cc_back", close)

# The pop-up drawn on top (latest in the tree), or null.
static func top(tree: SceneTree) -> Node:
	var best: Node = null
	for n in tree.get_nodes_in_group("cc_back") + tree.get_nodes_in_group("cc_popup"):
		if n.is_queued_for_deletion() or (n is CanvasItem and not n.is_visible_in_tree()):
			continue
		if best == null or n.is_greater_than(best):
			best = n
	return best

# Closes the top pop-up; false when none is open.
static func close_top(tree: SceneTree) -> bool:
	var n := top(tree)
	if n == null:
		return false
	var close = n.get_meta("cc_back") if n.has_meta("cc_back") else null
	if close is Callable and close.is_valid():
		close.call()
	else:
		n.queue_free()
	return true

# At a table, or in a fight on this device: Back doesn't close the app.
static func at_table(tree: SceneTree) -> bool:
	var net = TableNet.running(tree)
	return net != null and (str(net.role) != "" or net.in_fight())

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_inside_tree():
		return
	var tree := get_tree()
	# Queued ones too: one that has just closed itself on this same Back has answered it.
	if not tree.get_nodes_in_group("cc_modal").is_empty() or not tree.get_nodes_in_group("cc_back_self").is_empty():
		return
	if close_top(tree) or at_table(tree):
		_keep_app(tree)

# The engine looks at quit_on_go_back once this notification is through (ui/tour.gd): off for this
# Back only, given back after.
func _keep_app(tree: SceneTree) -> void:
	if tree.quit_on_go_back:
		tree.quit_on_go_back = false
		(func():
			# Not under a window opened since: it has kept "off" to give back when it closes.
			if is_instance_valid(tree) and not tree.quit_on_go_back and tree.get_nodes_in_group("cc_modal").is_empty():
				tree.quit_on_go_back = true).call_deferred()
