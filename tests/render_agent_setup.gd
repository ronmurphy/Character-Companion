# Pictures of the real character list with the agent gear, and the agent settings sheet.
#   godot-offscreen.sh 900x900 --path app -s res://tests/render_agent_setup.gd -- <out dir> list claude acp api
# Uses a scratch character folder; puts the agent settings back as they were afterwards.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Roster := preload("res://ui/roster.gd")
const Storage := preload("res://core/storage.gd")
const Prefs := preload("res://core/agent_prefs.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var keep := FileAccess.get_file_as_string(Prefs.PATH) if FileAccess.file_exists(Prefs.PATH) else ""
	var dir := "user://render-agent-setup"
	var store = Storage.new(dir)
	var ch = JSON.parse_string(FileAccess.get_file_as_string("res://samples/sample.dndv.json"))
	store.save(ch)
	for spec in args.slice(1):
		Prefs.set_values({"kind": {"list": "none"}.get(spec, spec), "provider": "anthropic", "model": "", "acp_command": "gemini --experimental-acp" if spec == "acp" else ""})
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var r = Roster.new().setup(store)
		vp.add_child(r)
		r.size = Vector2(vp.size)
		for i in 3:
			await process_frame
		if spec != "list":
			r.show_agent_setup()
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("setup-%s.png" % spec))
		vp.queue_free()
		await process_frame
	# Put things back.
	if keep != "":
		var f := FileAccess.open(Prefs.PATH, FileAccess.WRITE)
		f.store_string(keep)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.PATH))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(f)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	quit()
