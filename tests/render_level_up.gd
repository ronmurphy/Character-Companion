# Renders the XP bar and the level-up (ui/xp_bar.gd, ui/level_up.gd) on an upright phone, for the
# pictures: the header, the XP window, the level-up's steps (a 2014 warlock), a 2024 fighter's feat.
# Needs a window: godot --path app -s res://tests/render_level_up.gd -- <D&D Beyond JSON> <out dir> [spec...]
# (through ~/.config/plasmallm/tools/godot-offscreen.sh while the screen is locked).
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const LevelUpUI := preload("res://ui/level_up.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _shot(vp: SubViewport, path: String) -> void:
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(path)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var only := args.slice(2)
	for spec in ["header", "ready", "window", "levelup", "levelup2", "fighter"]:
		if only.size() and not (spec in only):
			continue
		var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
		ch["display"] = {"theme": "obsidian", "pictureAsked": true}
		if spec in ["ready", "levelup", "levelup2"]:
			ch.identity["xp"] = 6620
			ch.identity["levelAsked"] = 5  # no pop-up of its own while rendering
		if spec == "fighter":
			ch.meta["rules"] = "2024"
			ch.classes = [{"name": "Fighter", "subclass": "Champion", "level": 3, "hitDie": 10, "hitDiceUsed": 0, "spellcasting": null}]
			ch.identity["xp"] = 2900
			ch.identity["levelAsked"] = 4
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh = Sheet.new().setup(ch)
		vp.add_child(sh)
		sh.size = Vector2(vp.size)
		for i in 4:
			await process_frame
		if spec == "window":
			sh.open_xp()
		elif spec in ["levelup", "levelup2"]:
			LevelUpUI.open_level(sh, 0)
			if spec == "levelup2":
				await process_frame
				var w: Node = sh.find_child("LevelUpWindow", true, false)
				var b: Control = w.find_child("HpAvg", true, false)
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					ev.global_position = b.get_global_rect().get_center()
					b.gui_input.emit(ev)
				await process_frame
				var sc: ScrollContainer = sh.find_child("LevelUpWindow", true, false).find_children("*", "ScrollContainer", true, false)[0]
				await process_frame
				sc.scroll_vertical = 100000
		elif spec == "fighter":
			LevelUpUI.open_level(sh, 0)
		await _shot(vp, args[1] + "/lu-%s.png" % spec)
		vp.queue_free()
		await process_frame
	quit()
