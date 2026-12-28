# Renders the Spells tab from a D&D Beyond file to mockups/shots/app/spells-<state>.png, at 2x.
# Needs a window: godot --path app -s res://tests/render_spells.gd -- <D&D Beyond JSON or our .dndv.json> [theme] [spell to open]
# (OUT=<dir> for another folder than mockups/shots/app.)
# States: ready (the default view), book (every spell), open (a spell opened in place; in the
# spellbook view when it isn't prepared), cast (its roll), menu (the name menu), rituals (the Rituals view).
extends SceneTree

const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const Play := preload("res://core/play.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	# OUT=<dir>: somewhere else than the mock-ups (a test's own folder).
	var out_dir := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else ProjectSettings.globalize_path("res://").path_join("../mockups/shots/app/")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var theme: String = args[1] if args.size() > 1 else "obsidian"
	var open_name: String = args[2] if args.size() > 2 else "Fireball"
	seed(7)
	for state in ["ready", "book", "open", "cast", "menu", "rituals"]:
		# Our own file (a PDF import, say) as it is; D&D Beyond's JSON converted.
		var ch: Dictionary = JSON.parse_string(JSON.stringify(raw if raw is Dictionary and raw.get("format") == "dndv-character" else ImportDDB.convert(raw)))
		ch["display"] = {"theme": theme}
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh = Sheet.new()
		sh.tab = "Spells"
		sh.setup(ch)
		sh.size = Vector2(vp.size)
		vp.add_child(sh)
		await process_frame
		var idx := -1
		for i in ch.spells.size():
			if ch.spells[i].name == open_name:
				idx = i
		if state == "book" or (state in ["open", "cast"] and idx >= 0 and not ch.spells[idx].get("prepared", false)):
			sh._set_spell_view("book")
		if state in ["open", "cast"] and idx >= 0:
			sh._open_spell(idx)
		if state == "cast" and idx >= 0:
			sh._cast(idx, -1, Play.can_ritual(ch, idx) and not ch.spells[idx].get("prepared", false))
		if state == "rituals":
			sh._set_spell_view("rituals")
		if state == "menu":
			sh._menu()
		await process_frame
		if state in ["open", "cast"]:
			# Bring the opened card into view: it holds the only "More" label.
			var more = sh.scroll.find_children("*", "Label", true, false).filter(func(l): return l.text == "More")
			if more.size():
				await process_frame
				sh.scroll.ensure_control_visible(more[0])
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out_dir + "spells-%s.png" % state)
		print("saved ", state)
		vp.queue_free()
		await process_frame
	quit()
