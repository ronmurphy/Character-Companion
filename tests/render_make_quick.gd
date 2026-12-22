# Pictures of the quick character's pages (ui/make_quick.gd), at 2x. Needs a window:
# godot-offscreen.sh 1200x1900 env HOME=/tmp/x XDG_DATA_HOME=/tmp/x/.local/share godot --path app \
#   -s res://tests/render_make_quick.gd -- OUT_DIR [name...]
extends SceneTree
const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const Make := preload("res://ui/make_quick.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	seed(7)
	for spec in ["pick", "help", "fits", "meet", "meet-wizard", "kits", "skills", "scores", "points", "background", "pick-2024", "pick-small", "pick-wide", "meet-wide", "help-wide"]:
		if args.size() > 1 and not (spec in args.slice(1)):
			continue
		var sz := Vector2i(412, 915)
		if spec.ends_with("small"):
			sz = Vector2i(360, 640)
		elif spec.ends_with("wide"):
			sz = Vector2i(1280, 800)
		var vp := SubViewport.new()
		vp.size = sz * 2
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var mq: Control = Make.new().setup(Themes.get_theme("obsidian"), "2024" if spec.contains("2024") else "2014")
		vp.add_child(mq)
		mq.size = Vector2(vp.size)
		if spec.begins_with("help"):
			mq.wishes = {"animals": 1}
			mq.words = "I want to be a friend to the animals"
			mq.page = "help"
		elif spec == "fits":
			mq.words = "I want to be a friend to the animals"
			mq._show_fits()
		elif spec == "meet-wizard":
			mq._class_picked("Wizard")
			mq.c.level = 5
			mq.page = "meet"
		elif spec != "pick" and not spec.begins_with("pick"):
			if spec == "kits":
				mq._class_picked("Fighter")
			mq.page = "meet"
		mq.show_page()
		for i in 4:
			await process_frame
		match spec:
			"kits": mq._kit_win()
			"skills": mq._skills_win()
			"scores": mq._scores_win()
			"points": mq._scores_win("points", mq.hero.made.scores)
			"background": mq._background_win()
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[0] + "/mq-" + spec + ".png")
		vp.queue_free()
	quit()
