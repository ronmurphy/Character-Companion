# How many frames the app draws while nobody touches it (the gauntlet's item 23: the phone's log said
# "CCFPS 140" for minutes; that counts the main loop's passes, not frames drawn). Opens the app (main.gd)
# on a character's sheet, waits for the splash to go, then counts Engine.get_frames_drawn() over a few
# seconds; with "map" the Map tab too. A window is needed (frames are only drawn with one):
#   ~/.config/plasmallm/tools/godot-offscreen.sh 1080x2340 env HOME=/tmp/x XDG_DATA_HOME=/tmp/x/.local/share godot --path app -s res://tests/idle_draw.gd -- SAMPLE [seconds]
extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _count(secs: float) -> float:
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	await create_timer(secs).timeout
	return (Engine.get_frames_drawn() - f0) * 1000.0 / maxf(1.0, Time.get_ticks_msec() - t0)

# What asks for frames: the processing nodes in the tree, by script.
func _busy() -> Dictionary:
	var out := {}
	for n in root.find_children("*", "", true, false):
		if n.is_processing() or n.is_physics_processing():
			var s = n.get_script()
			var k: String = s.resource_path.get_file() if s != null else n.get_class()
			out[k] = int(out.get(k, 0)) + 1
	return out

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var secs := float(args[1]) if args.size() > 1 else 5.0
	var ch: Dictionary = load("res://core/import_ddb.gd").convert(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	ch["display"] = {"theme": "obsidian"}
	var store = load("res://core/storage.gd").new()
	store.save(ch)
	var main = load("res://main.gd").new()
	root.add_child(main)
	await create_timer(0.5).timeout
	main.open_sheet(store.get_character(str(ch.id)))
	await create_timer(4.0).timeout  # the splash fades, the sheet settles
	print("IDLE low_processor_mode=%s" % OS.low_processor_usage_mode)
	print("IDLE sheet: %.1f frames drawn a second" % await _count(secs))
	print("IDLE processing: ", _busy())
	# The DM's map with a goblin on it (map_view.gd), idle too.
	var img := Image.create(1600, 1200, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	var mp := OS.get_environment("HOME").path_join("idle-map.png")
	img.save_png(mp)
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": mp, "grid": {"across": 32, "down": 24},
		"tokens": [{"id": "g1", "name": "Goblin", "art": "goblin", "c": 5, "r": 5, "hp": 7}]}]}
	var f := FileAccess.open(load("res://ui/dm_home.gd").PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(dm))
	f.close()
	main.show_dm()
	await create_timer(1.0).timeout
	var home: Node = main.screen
	home._open_map()
	await create_timer(4.0).timeout
	print("IDLE DM's map: %.1f frames drawn a second" % await _count(secs))
	print("IDLE processing: ", _busy())
	quit(0)
