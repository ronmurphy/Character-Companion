# The phone's Back, in one place (main.gd adds one): it closes what's on top, and never the app at a
# table. Seen on the tablet 2026-12-14: the turn order's menu (Make it their turn, Earlier…) was
# open mid-fight and Back closed the whole app, since only some windows claimed Back for themselves.
#   1. A window that answers Back itself (cc_modal: the pickers, the HP pad, the tour; cc_back_self:
#      the Map screen, which closes the cards over it first) does, as before.
#   2. Else the top window that Back closes, closes (cc_back: the turn order's and the map's cards,
#      the roll pad, the table's questions…, each with its own close in the "cc_back" meta; cc_popup:
#      the sheet's questions), and the app stays. One that must be answered (hold: a save, an
#      opportunity attack) stays up, and so does the app.
#   3. Else, at a table (hosting or joined) or in a fight, nothing: an edge swipe on a phone is Back,
#      and a player shouldn't drop out mid-turn by one.
#   4. Else, on a character's sheet, back to the character list (the UI audit's #20, pick C,
#      2026-12-20: mockups/shots/app/ui-audit-20-back.jpg; the sheet's ‹ does the same). On the list,
#      the app closes, as Android's Back does: from the sheet, two Backs.
# Decided at each press: the engine reads quit_on_go_back once this notification is through
# (ui/tour.gd). Not set "off" and given back a frame later: a window opening in that same frame kept
# the wrong one, "on" under the Map screen or "off" for good (Antigravity's review, 2026-12-14).
extends Node

const TableNet := preload("res://core/table_net.gd")

# For a pop-up: Back closes it with `close` (which tidies its owner) instead of the app.
static func claim(pop: Node, close: Callable) -> void:
	pop.add_to_group("cc_back")
	pop.set_meta("cc_back", close)

# For a question that has to be answered (a save, an opportunity attack): Back leaves it up, and
# doesn't reach the windows under it either.
static func hold(pop: Node) -> void:
	claim(pop, func(): pass)

# The top window that Back closes (the latest in the tree), or null. With `above`, only ones over
# that window: the Map screen covers the sheet without hiding it, and a question left open on the
# sheet isn't the one on screen (Antigravity's review, 2026-12-14). One on a higher layer is over it wherever it is
# in the tree (the "Update first" card, made before the Map screen: Back closed the map under it, 2027-01-01).
# Over the others is by the layer it's drawn on, then by the tree: a layer made early in the evening
# (the notes by familiar) and shown again stays early in the tree (the review, 2026-12-25: Back on a
# letter's preview closed the window under it, with what the DM had typed).
static func top(tree: SceneTree, above: Node = null) -> Node:
	var best: Node = null
	var best_l := 0
	var over := _layer_of(above)
	for n in tree.get_nodes_in_group("cc_back") + tree.get_nodes_in_group("cc_popup"):
		if n.is_queued_for_deletion() or (n is CanvasItem and not n.is_visible_in_tree()):
			continue
		var l := _layer_of(n)
		if above != null and l <= over and not (l == over and n.is_greater_than(above)):
			continue
		if best == null or l > best_l or (l == best_l and n.is_greater_than(best)):
			best = n
			best_l = l
	return best

static func _layer_of(n: Node) -> int:
	while n != null:
		if n is CanvasLayer:
			return n.layer
		n = n.get_parent()
	return 0

# Closes the top window (see top()); false when none is open.
static func close_top(tree: SceneTree, above: Node = null) -> bool:
	var n := top(tree, above)
	if n == null:
		return false
	var close = n.get_meta("cc_back") if n.has_meta("cc_back") else null
	if close is Callable and close.is_valid():
		close.call()
	else:
		n.queue_free()
	return true

# For a screen with a place to go back to (a character's sheet: the list): step 4 calls `go`, a
# frame later (Back comes in a notification, and `go` frees the screen).
static func home(screen: Node, go: Callable) -> void:
	screen.add_to_group("cc_back_home")
	screen.set_meta("cc_back_home", go)

# Goes back from the screen on show (see home()); false when there's none.
static func go_home(tree: SceneTree) -> bool:
	for n in tree.get_nodes_in_group("cc_back_home"):
		if n.is_queued_for_deletion() or (n is CanvasItem and not n.is_visible_in_tree()) or not n.has_meta("cc_back_home"):
			continue
		var go = n.get_meta("cc_back_home")
		if go is Callable and go.is_valid():
			go.call_deferred()
			return true
	return false

# A window up that answers Back itself. Queued ones too: one that has just closed itself on this same
# Back has answered it. A tour stepped aside for a moment (takes_back) lets Back through.
static func modal_up(tree: SceneTree) -> bool:
	return tree.get_nodes_in_group("cc_modal").any(func(m): return not m.has_method("takes_back") or m.takes_back())

# At a table, or in a fight on this device: Back doesn't close the app.
static func at_table(tree: SceneTree) -> bool:
	var net = TableNet.running(tree)
	return net != null and (str(net.role) != "" or net.in_fight())

# Android 16 sends each Back twice in one frame (the emulator's log, 2026-12-14: the first closed
# "Take a rest", the second found nothing open and closed the app; the phone has Android 16): a
# handler takes the first only. true: this one's the first.
static func once(n: Object) -> bool:
	var f := Engine.get_process_frames()
	if n.get_meta("cc_back_frame", -1) == f:
		return false
	n.set_meta("cc_back_frame", f)
	return true

var _keep := false  # this frame's answer, for Android 16's second Back

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_inside_tree():
		return
	var tree := get_tree()
	if not once(self):
		tree.quit_on_go_back = not _keep
		return
	var keep := true
	if not modal_up(tree) and tree.get_nodes_in_group("cc_back_self").is_empty():
		keep = close_top(tree) or at_table(tree) or go_home(tree)
	_keep = keep
	tree.quit_on_go_back = not keep
