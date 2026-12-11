# Renders the sheet's top and its name menu (tap the name), for the rules edition switch's
# pictures; locked and lockedmenu: at a table that plays 2024 for everyone (the note, the row): godot --path app -s res://tests/render_edition.gd -- <D&D Beyond JSON> <out dir>
# (through ~/.config/plasmallm/tools/godot-offscreen.sh while the screen is locked.)
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var obj = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var ch: Dictionary = obj if obj is Dictionary and obj.get("format") == "dndv-character" else JSON.parse_string(JSON.stringify(ImportDDB.convert(obj)))
	ch["display"] = {"theme": "obsidian"}
	var only := args.slice(2)
	for spec in ["sheet", "menu", "locked", "lockedmenu"]:
		if only.size() and not (spec in only):
			continue
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var c := ch.duplicate(true)
		var sh = Sheet.new().setup(c)
		vp.add_child(sh)
		sh.size = Vector2(vp.size)
		var net = load("res://core/table_net.gd").get_net(self)
		net.process_mode = Node.PROCESS_MODE_DISABLED
		net.ch = c
		net.role = "guest" if spec.begins_with("locked") else ""
		net.house = {"rules": "2024", "potion": "bonus"}
		net._sync_edition()
		if spec == "locked":
			var b = load("res://ui/table_banner.gd").new()
			vp.add_child(b)
		for k in 3:
			await process_frame
		if spec.ends_with("menu"):
			sh._menu()
		for i in 14:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/edition-%s.png" % spec)
		vp.queue_free()
		await process_frame
	quit()
