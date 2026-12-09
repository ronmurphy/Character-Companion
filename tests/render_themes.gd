# Renders a character's Sheet and Spells tabs in each theme named, on an upright phone at 2x, to
# <out dir>/<theme>-sheet.png, -spells.png and -art.png (the background alone): for trying a new theme (2026-12-08: a player's purples and
# three more). Needs a window:
#   godot --path app -s res://tests/render_themes.gd -- <D&D Beyond JSON> <out dir> <theme id>...
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var base: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(JSON.parse_string(FileAccess.get_file_as_string(a[0])))))
	for id in a.slice(2):
		for tab in ["Sheet", "Spells", "Art"]:
			var ch: Dictionary = base.duplicate(true)
			ch["display"] = {"theme": id}
			var vp := SubViewport.new()
			vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(vp)
			if tab == "Art":
				# The background alone: the art the cards cover on a phone.
				var bg := K.background(load("res://ui/themes.gd").get_theme(id))
				vp.add_child(bg)
				bg.size = Vector2(vp.size)
			else:
				var sh = Sheet.new().setup(ch)
				vp.add_child(sh)
				sh.size = Vector2(vp.size)
				sh.tab = tab
				sh.rebuild()
			for i in 10:
				await process_frame
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(a[1].path_join("%s-%s.png" % [id, tab.to_lower()]))
			vp.queue_free()
			await process_frame
	quit()
