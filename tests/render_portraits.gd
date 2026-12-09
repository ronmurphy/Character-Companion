# Portrait design options as pictures: the list and the sheet's header in each style.
# Needs a window: godot --path app -s res://tests/render_portraits.gd -- <portrait folder> <character files>...
# The portrait folder holds <character id>.img files (kept outside the project).
# Renders mockups/shots/app/portrait-<option>-{list,sheet}.png at 2x.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Roster := preload("res://ui/roster.gd")
const Sheet := preload("res://ui/sheet.gd")
const Portraits := preload("res://core/portraits.gd")

const OPTIONS := {"a": ["ring", 1.0], "b": ["square", 1.0], "c": ["ring", 1.35], "now": ["ring", 1.0]}

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := ProjectSettings.globalize_path("res://").path_join("../mockups/shots/app/")
	var tmp := OS.get_cache_dir().path_join("dndv-portraits-%d" % Time.get_ticks_usec())
	var st = load("res://core/storage.gd").new(tmp)
	var first := ""
	for path in args.slice(1):
		var ch: Dictionary = Roster.read_character_file(path).character
		st.save(ch)
		if first == "":
			first = ch.id
	for opt in OPTIONS:
		K.portrait_style = OPTIONS[opt][0]
		K.portrait_scale = OPTIONS[opt][1]
		Portraits.dir = args[0] if opt != "now" else tmp.path_join("none")
		Portraits._cache.clear()
		for what in ["list", "sheet"]:
			var vp := SubViewport.new()
			vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(vp)
			var c: Control = Roster.new().setup(st) if what == "list" else Sheet.new().setup(st.get_character(first))
			c.size = Vector2(vp.size)
			vp.add_child(c)
			for i in 8:
				await process_frame
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(out_dir + "portrait-%s-%s.png" % [opt, what])
			vp.queue_free()
			await process_frame
		print("saved ", opt)
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	quit()
