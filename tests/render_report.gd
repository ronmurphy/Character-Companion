# Renders Report a problem (ui/report_sheet.gd) to OUT: report-gear (the list's gear menu) and
# report-sheet (the panel over the list), report-saved (the note after Save), list-wide (a tablet
# on its side: the DM card and Add in the grid). Needs a window (godot-offscreen.sh):
#   godot --path app -s res://tests/render_report.gd -- OUT CHARACTER_JSON
extends SceneTree

const K := preload("res://ui/kit.gd")
const Roster := preload("res://ui/roster.gd")
const ReportSheet := preload("res://ui/report_sheet.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	var st = load("res://core/storage.gd").new(out.path_join("chars"))
	var ch: Dictionary = Roster.read_character_file(a[1]).character
	st.save(ch)
	for shot in ["report-gear", "report-sheet", "report-saved", "list-wide"]:
		var vp := SubViewport.new()
		vp.size = Vector2i(int(1340 * K.S), int(800 * K.S)) if shot == "list-wide" else Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var c: Control = Roster.new().setup(st)
		c.size = Vector2(vp.size)
		vp.add_child(c)
		await process_frame
		if shot == "report-gear":
			c._gear_menu()
		elif shot != "list-wide":
			var r: Control = ReportSheet.new().setup(c.t, [ch])
			vp.add_child(r)
			r.size = Vector2(vp.size)
			if shot == "report-saved":
				await process_frame
				r._done("Report saved in Download:\nCharacterCompanion-report-tamsin-vale-20261207-190000.txt\nEmail or message it from the Files app.")
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join(shot + ".png"))
		print("saved ", shot)
		vp.queue_free()
		await process_frame
	quit()
