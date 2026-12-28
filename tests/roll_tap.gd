# For a check that rolls but isn't about the roll box (ui/roll_box.gd; tests/roll_box_check.gd taps it for real):
# its Roll is pressed as it comes up, as a player would.
#   load("res://tests/roll_tap.gd").on(self)  # self: the SceneTree; once, first thing
static func on(tree: SceneTree) -> void:
	tree.node_added.connect(func(n: Node):
		var s = n.get_script()
		if s != null and s.resource_path == "res://ui/roll_box.gd":
			if OS.has_environment("CC_ROLL_TAP_LOG"):  # which checks need it
				var f := FileAccess.open(OS.get_environment("CC_ROLL_TAP_LOG").path_join(tree.get_script().resource_path.get_file()), FileAccess.WRITE)
				f.store_string("1")
			n._answer(true))
