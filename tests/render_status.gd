# Renders the status row and its sheets (phone size, 2x, Obsidian) for a D&D Beyond character.
# Needs a window: godot --path app -s res://tests/render_status.gd -- <D&D Beyond JSON> <out dir> <spec>...
# spec: row (Inspiration, Hex, Poisoned, advantage on the next roll) | menu (the Status sheet)
# | many (all 18) | cond (Poisoned's sheet) | roll (an attack with advantage) | conc (the check after 9 damage) | taps (three − taps, then the check) | empty (nothing on)
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const Play := preload("res://core/play.gd")
func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for spec in args.slice(2):
		var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
		ch["display"] = {"theme": "obsidian"}
		if spec != "empty":
			Play.set_inspiration(ch, true)
			Play.concentrate(ch, "Hex")
			Play.set_condition(ch, "Poisoned", true)
			Play.set_next_roll(ch, "adv")
		if spec == "rage":  # a barbarian raging: the chip, and the Status menu's Abilities in play
			ch.classes.append({"name": "Barbarian", "level": 3})
			ch.features.append({"name": "Rage", "description": ""})
			ch.features.append({"name": "Reckless Attack", "description": ""})
			ch.resources.append({"name": "Rage", "max": 3, "used": 0, "reset": "long"})
			load("res://core/effects.gd").set_on(ch, "Rage", true)
		if spec == "many":  # all 18 at once: two rows of 9
			for c in Play.CONDITIONS:
				Play.set_condition(ch, c, true)
			Play.set_exhaustion(ch, 2)
			Play.concentrate(ch, "Hex")  # Incapacitated ended it
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh = Sheet.new()
		sh.setup(ch)
		sh.size = Vector2(vp.size)
		vp.add_child(sh)
		for i in 4:
			await process_frame
		match spec:
			"menu", "rage": sh._status_menu()
			"cond": sh._cond_info("Poisoned")
			"roll":
				Play.set_condition(ch, "Poisoned", false)
				sh._roll_attack(sh.s.attacks[0])
			"conc":
				sh._conc_dmg = 9
				sh._conc_ask()
			"taps":  # three − taps, then the wait: the check must come up (the sheet rebuilds on each tap)
				for k in 3:
					sh._hp_step(-1)
					await process_frame
				await create_timer(3.0).timeout
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/status-%s.png" % spec)
		vp.queue_free()
		await process_frame
	quit()
