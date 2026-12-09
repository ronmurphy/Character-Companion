# Renders the character list with "Refresh from D&D Beyond" to mockups/shots/app/refresh-*.png, at 2x.
# Needs a window: godot --path app -s res://tests/render_refresh.gd -- <our-format or D&D Beyond JSON> ...
# refresh-list: the list.  refresh-changed: the first character refreshed after a made-up level-up.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Roster := preload("res://ui/roster.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://").path_join("../mockups/shots/app/")
	var tmp := OS.get_cache_dir().path_join("dndv-refresh-%d" % Time.get_ticks_usec())
	var st = load("res://core/storage.gd").new(tmp)
	var first := {}
	for path in OS.get_cmdline_user_args():
		var ch: Dictionary = Roster.read_character_file(path).character
		st.save(ch)
		if first.is_empty():
			first = ch
	for state in ["list", "changed"]:
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var r = Roster.new()
		r.setup(st)
		r.size = Vector2(vp.size)
		vp.add_child(r)
		await process_frame
		if state == "changed":
			var old: Dictionary = st.get_character(first.id)
			var new: Dictionary = old.duplicate(true)
			new.classes[0].level = int(new.classes[0].level) + 1
			new.items.append({"name": "Rope", "quantity": 1})
			r._update(old, new)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out_dir + "refresh-%s.png" % state)
		print("saved ", state)
		vp.queue_free()
		await process_frame
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	quit()
