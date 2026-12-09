# Renders tabs of a D&D Beyond character to <out dir>/<Tab>.png at 2x (Obsidian theme).
# Needs a window: godot --path app -s res://tests/render_tabs.gd -- <D&D Beyond JSON> <out dir> <Tab>...
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for spec in args.slice(2):
		var bits: PackedStringArray = spec.split(":")
		var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
		ch["display"] = {"theme": "obsidian"}
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh = Sheet.new()
		sh.tab = bits[0]

		sh.setup(ch)
		sh.size = Vector2(vp.size)
		vp.add_child(sh)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/%s.png" % spec.replace(":", "-"))
		vp.queue_free()
		await process_frame
	quit()
