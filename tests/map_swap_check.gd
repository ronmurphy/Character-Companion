# The DM's message on swapping maps (the user's pick A, 2026-12-29: mockups/shots/app/map-swap-message-options.jpg):
# opened from the Maps list, or Play tapped, while the players have another map: a note, with Show to the table.
#   godot --headless --path app -s res://tests/map_swap_check.gd -- DIR [OUT]
# With OUT and a window (godot-offscreen.sh), it saves map-swap.png and map-swap-phone.png.
extends SceneTree

const K := preload("res://ui/kit.gd")
const DmRail := preload("res://ui/dm_rail.gd")

var fails := 0
var net
var mv

func eq(what: String, got, want) -> void:
	if got == want:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL %s: got %s, want %s" % [what, got, want])

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

# The note up now, or "".
func said() -> String:
	var n = mv._note_node
	if not is_instance_valid(n) or n.is_queued_for_deletion():
		return ""
	return str(n.find_children("*", "Label", true, false)[0].text)

# A map picked in the Maps list, by its name: the row itself is tapped.
func pick(nm: String) -> void:
	mv._open_maps()
	await frames()
	var done := false
	for l in root.find_children("*", "Label", true, false):
		if str(l.text) != nm or l.is_queued_for_deletion():
			continue
		var c: Node = l
		while c != null and not done:
			if c is PanelContainer and c.gui_input.get_connections().size() > 0 and str(c.name) != "MapNote" and not mv._bar.is_ancestor_of(c):
				tap(c)
				done = true
			c = c.get_parent()
	if not done:
		eq("(the row %s is in the Maps list)" % nm, false, true)
	await frames()

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() else "/tmp"
	var out: String = args[1] if args.size() > 1 else ""
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(60.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.36, 0.3))
	var maps := []
	for nm in ["Tavern", "Cellar"]:
		img.save_png(dir.path_join(nm + ".png"))
		maps.append({"map": dir.path_join(nm + ".png"), "name": nm, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5}, "tokens": []})
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": maps}
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = dir
	net.ch = ch
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	mv = load("res://ui/map_view.gd").new().setup(ch, t)
	mv._hinted = true  # the menu's first-time hint is a note too
	mv._which = "Tavern.png"
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await frames(5)

	# 1. Off a table: any map, no word.
	await pick("Cellar")
	eq("off a table: the map opens, nothing said", [mv._which, said()], ["Cellar.png", ""])
	await pick("Tavern")

	# 2. Hosting, nobody in yet, then with players.
	net.role = "host"
	mv.refresh()
	await frames()
	eq("(the table is on Tavern)", net.shared_file, "Tavern.png")
	await pick("Cellar")
	eq("nobody in yet: the table's map is named", said(), "Only you see this map. The table is still on Tavern.")
	await pick("Tavern")
	eq("back on the table's map: the note goes at once", [mv._which, said()], ["Tavern.png", ""])
	net.peers = {1: _peer("d1", "Bee")}
	await pick("Cellar")
	eq("swapped: the players are still on Tavern", [said(), net.shared_file], ["Only you see this map. Your players are still on Tavern.", "Tavern.png"])
	mv.refresh()
	await frames()
	eq("a player's move draws the map again: the note stays", said() != "", true)
	if out != "":
		await _shot(vp, out, "map-swap.png")
	tap(mv._note_node.find_child("NoteUndo", true, false))
	await frames()
	eq("Show to the table: the players get it, the note goes", [net.shared_file, mv._peek, said()], ["Cellar.png", false, ""])

	# 3. Play, tapped on a map the players don't have.
	DmRail.set_mode("prep")
	await pick("Tavern")
	mv._note_node.free()
	mv._rebuild_bar()
	await frames()
	tap(mv._bar.find_child("RailSwitch", true, false))
	await frames()
	eq("Play tapped: said again", [DmRail.mode(net), said()], ["play", "Only you see this map. Your players are still on Cellar."])
	mv._note_node.free()
	tap(mv._bar.find_child("RailSwitch", true, false))
	await frames()
	eq("Prep tapped: nothing", [DmRail.mode(net), said()], ["prep", ""])
	mv.show_to_table()
	await frames()
	tap(mv._bar.find_child("RailSwitch", true, false))
	await frames()
	eq("Play on the players' own map: nothing", [DmRail.mode(net), said()], ["play", ""])

	# 4. The bar's own gold button, with the note up: it goes too.
	await pick("Cellar")
	eq("(the note is up)", said() != "", true)
	mv.show_to_table()
	await frames()
	eq("the bar's Show to the table: the note goes", said(), "")

	# 5. A map without a name, and one imported from a file.
	maps[1].erase("name")
	await pick("Tavern")
	eq("a map without a name: another map", said(), "Only you see this map. Your players are still on another map.")
	maps[1]["name"] = "Cellar"
	eq("an import's words come first", [mv.elsewhere_note("Imported the map: 20 × 12 squares. "), said()], [true, "Imported the map: 20 × 12 squares. Only you see this map. Your players are still on Cellar."])

	# 6. The DM at someone else's table; a player there never hears it; a host who isn't the DM.
	net.role = "guest"
	net.shared_file = "table-Cellar.png"
	net._dm = net.my_id()
	mv._peek = true
	eq("the DM at another's table: said, with the map's own name", [mv.elsewhere_note(), said()], [true, "Only you see this map. Your players are still on Cellar."])
	# Their own copy of the very map the players are on (the review, 2026-12-29: the note's lit Show to the table put the
	# table's monsters back as they were in the DM's copy, for good).
	maps.append({"map": dir.path_join("Tavern.png"), "name": "Cellar", "table": "Bee", "grid": maps[1].grid, "tokens": []})
	DirAccess.copy_absolute(dir.path_join("Cellar.png"), dir.path_join("table-Cellar.png"))
	maps[-1]["map"] = dir.path_join("table-Cellar.png")
	mv._which = "Cellar.png"
	var tcp := StreamPeerTCP.new()
	net._tcp = tcp
	net._out.clear()
	mv.elsewhere_note()
	eq("the DM's own copy of the players' map: said as it is", said(), "This is your own copy of this map. The players are on the table's copy, with all that's happened there.")
	mv.show_to_table()
	await frames()
	eq("Show to the table there: asked first, nothing sent", [said(), net._out.size()], ["The players are on this map already. Yours would put its monsters, doors and fog back as they are in your copy.", 0])
	tap(mv._note_node.find_child("NoteUndo", true, false))
	await frames()
	eq("…Replace theirs: sent", net._out.size() > 0, true)
	mv._which = "Cellar.png"
	mv._peek = true
	mv.elsewhere_note()
	tap(mv._note_node.find_child("NoteUndo", true, false))
	await frames()
	eq("Go to theirs: the table's copy opens", load("res://core/map_photo.gd").map_file(mv.current()), "table-Cellar.png")
	net._tcp = null
	net._out.clear()
	mv._which = "Tavern.png"
	mv._peek = true
	net._dm = "d1"
	eq("a player: never", mv.elsewhere_note(), false)
	net.role = "host"
	net.shared_file = "Cellar.png"
	net.dm = "d1"
	eq("a host who isn't the DM: the others", [mv.elsewhere_note(), said()], [true, "Only you see this map. The others are still on Cellar."])
	net.dm = ""
	if out != "":
		vp.size = Vector2i(412, 860)
		mv.size = Vector2(vp.size)
		mv.elsewhere_note()
		await _shot(vp, out, "map-swap-phone.png")
	print("map_swap: %d failed" % fails)
	quit(1 if fails else 0)

func _shot(vp: SubViewport, out: String, f: String) -> void:
	await create_timer(1.2).timeout
	RenderingServer.force_draw()
	vp.get_texture().get_image().save_png(out.path_join(f))
