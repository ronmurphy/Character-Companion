extends RefCounted
# Turning the phone (or a window resized past the line) makes the screen anew (main.gd _on_resize), and a roll that
# was waiting for an answer went with the old one: a failed save counted as "Keep", a use spent for nothing (the
# review, 2026-12-25). While anything is in this group the new screen waits, and comes once it's answered.

const GROUP := "cc_hold_turn"

# A window whose answer goes back to the screen under it: the turn waits while it's up.
static func by(n: Node) -> void:
	n.add_to_group(GROUP)

# A roll under way on this screen, its dice and questions: until what's returned is freed (let_go). It's a child of
# the screen, so it never outlives it.
static func start(screen: Node) -> Node:
	var h := Node.new()
	h.name = "HoldTurn"
	by(h)
	screen.add_child(h)
	return h

static func let_go(h) -> void:
	if is_instance_valid(h):
		h.queue_free()

static func on(tree: SceneTree) -> bool:
	return tree.get_nodes_in_group(GROUP).any(func(n): return not n.is_queued_for_deletion())
