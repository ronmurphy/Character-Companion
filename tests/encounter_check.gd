# The DM's encounters (core/map_prep.gd, ui/enc_place.gd; my pick A of mockups/shots/app/
# encounter-options.jpg): + Encounter in + Token's "This map" makes one from the map's creatures
# (− n +), its area a tap in a room or a dragged box; kept, a dashed outline with its name on the
# DM's map; a tap on the name opens it; Bring them in puts each on a free square inside, at random,
# the big ones first, and says who didn't fit. Never in the table's messages; not on a player's.
# godot --headless --path . -s res://tests/encounter_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const MapPrep := preload("res://core/map_prep.gd")
const Walls := preload("res://core/walls.gd")
const EncPlace := preload("res://ui/enc_place.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _rng(seed_: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	return r

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	# ---- the list and its squares ----
	var room := Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(6, 5)))  # 4 × 3 squares
	var r0 := {"grid": {"across": 20, "down": 20}, "rooms": [room], "encounters": [
		{"id": "a", "name": "Ambush", "who": [{"key": "bandit", "ed": "", "n": 3}, {"key": "wolf", "n": 0}, {"key": "", "n": 2}], "room": room.id, "box": [1, 1, 0, 3]},
		{"id": "a", "name": "Double"}, "junk", {"name": "no id"}]}
	var list := MapPrep.encounters(r0)
	ok("cleaned: doubles, junk and nobody-in-it dropped", list.size() == 1 and list[0].who == [{"key": "bandit", "ed": "", "n": 3}] and list[0].box == [], list)
	ok("a room's squares: those whose middle is in it", MapPrep.squares(r0, list[0], 20, 20).size() == 12, MapPrep.squares(r0, list[0], 20, 20).size())
	var bx := {"who": [], "room": "", "box": [18, 18, 4, 4]}
	ok("a box's squares, on the grid only", MapPrep.squares(r0, bx, 20, 20).size() == 4)
	var gone := {"who": [], "room": "rmGone", "box": [0, 0, 2, 1]}
	ok("its room taken away: the box it had", MapPrep.squares(r0, gone, 20, 20).size() == 2)
	var one := func(_k, _e): return 1
	var at := MapPrep.spots(r0, list[0], 20, 20, {Vector2i(3, 3): true}, one, _rng(1))
	var in_room := at.all(func(s): return Walls.in_room(room, Vector2(s.c + 0.5, s.r + 0.5)))
	var apart := at.map(func(s): return Vector2i(s.c, s.r))
	ok("three bandits: inside the room, apart, not on the square taken", at.size() == 3 and in_room and not apart.has(Vector2i(3, 3)) and apart.size() == 3 and apart[0] != apart[1] and apart[1] != apart[2] and apart[0] != apart[2], at)
	ok("the same dice, the same squares", MapPrep.spots(r0, list[0], 20, 20, {Vector2i(3, 3): true}, one, _rng(1)) == at)
	var big := {"who": [{"key": "ogre", "ed": "", "n": 1}, {"key": "bandit", "ed": "", "n": 1}], "room": "", "box": [0, 0, 2, 2]}
	var sz := func(k, _e): return 2 if k == "ogre" else 1
	ok("a Large one first takes 2 × 2; then no room for the bandit", MapPrep.spots(r0, big, 20, 20, {}, sz, _rng(2)).map(func(s): return s.key) == ["ogre"])
	r0["nogo"] = [[0, 0]]
	ok("not on a no-go square: the ogre doesn't fit", MapPrep.spots(r0, big, 20, 20, {}, sz, _rng(2)).map(func(s): return s.key) == ["bandit"])

	# ---- on the DM's map ----
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("e.png"))
	var rec := {"map": out.path_join("e.png"), "grid": {"across": 20, "down": 20}, "tokens": [], "rooms": [room],
		"roster": [{"key": "bandit", "ed": ""}, {"key": "wolf", "ed": ""}]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var saves := [0]
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): saves[0] += 1
	root.add_child(mv)
	mv.size = Vector2(900, 900)
	for i in 4:
		await process_frame
	await mv._open_picker()
	var pk: Control = mv._picker
	var row: Control = pk.find_child("MapEncounters", true, false)
	ok("This map: the encounters' row, with + Encounter", row != null and row.visible and row.find_child("EncAdd", true, false) != null)
	tap(row.find_child("EncAdd", true, false))
	await process_frame
	var ed: Control = mv.find_child("EncEdit", true, false)
	ok("+ Encounter: the editor, with the map's two creatures", ed != null and ed.find_children("Who_*", "", true, false).size() == 2)
	(ed.find_child("EncName", true, false) as LineEdit).text = "Ambush"
	for w in ed.find_children("Who_*", "", true, false):
		for k in (3 if w.get_meta("key") == "bandit" else 1):
			tap(w.find_child("More", true, false))
	tap(ed.find_child("BtnSave", true, false))
	await process_frame
	var en: Dictionary = MapPrep.encounters(rec)[0] if MapPrep.encounters(rec).size() else {}
	ok("saved: Ambush, 3 bandits and a wolf, no place yet", str(en.get("name", "")) == "Ambush" and MapPrep.count(en) == 4 and MapPrep.squares(rec, en, 20, 20).is_empty(), en)
	var pl = mv.area_place
	ok("saved: its placer is up on the map", pl != null and pl.get_script() == EncPlace and pl.find_child("EncBar", true, false) != null)
	# A tap in the room.
	var mid: Vector2 = EncPlace._to_screen(mv, Vector2(4, 3.5))
	pl.press(mid)
	pl.release(mid)
	ok("a tap in the room: that room", str(pl.e.room) == str(room.id))
	tap(pl.find_child("BtnKeep", true, false))
	await process_frame
	en = MapPrep.encounters(rec)[0]
	ok("Keep: kept with its room, the placer gone, saved", str(en.room) == str(room.id) and mv.area_place == null and saves[0] >= 2, [en, saves[0]])
	var lr: Rect2 = EncPlace._label_rect(mv, rec, en)
	ok("its name on the DM's map: a tap there finds it", EncPlace.marker_at(mv, lr.get_center()) == str(en.id))
	mv._down(lr.get_center())
	mv._up(lr.get_center())
	pl = mv.area_place
	ok("a tap on its name opens it again", pl != null and pl.get_script() == EncPlace and str(pl.e.id) == str(en.id))
	# A token already in the room keeps its square.
	rec.tokens.append({"name": "Eri", "c": 3, "r": 3, "id": "eri"})
	var put: Array = pl.bring(_rng(7))
	var sqs := put.map(func(tk): return Vector2i(int(tk.c), int(tk.r)))
	ok("Bring them in: four tokens, 3 bandits and a wolf", put.size() == 4 and put.filter(func(tk): return tk.get("art") == "bandit").size() == 3 and put.any(func(tk): return tk.get("art") == "wolf"), put)
	ok("each inside the room, on a square of its own, not Eri's", sqs.all(func(q): return Walls.in_room(room, Vector2(q) + Vector2(0.5, 0.5))) and not sqs.has(Vector2i(3, 3)) and sqs.size() == 4 and {sqs[0]: 1, sqs[1]: 1, sqs[2]: 1, sqs[3]: 1}.size() == 4, sqs)
	ok("on the map, and the encounter marked brought in (its outline goes)", rec.tokens.size() == 5 and MapPrep.encounters(rec)[0].in and EncPlace.marker_at(mv, lr.get_center()) == "" and mv.area_place == null)
	tap(mv._note_node.find_child("NoteUndo", true, false))
	ok("Undo: the four go again, and it waits as it was (its outline back)", rec.tokens.size() == 1 and not MapPrep.encounters(rec)[0].in and EncPlace.marker_at(mv, lr.get_center()) == str(en.id), rec.tokens.size())
	put = EncPlace.start(mv, str(en.id)).bring(_rng(7))
	ok("and brought in again", rec.tokens.size() == 5 and MapPrep.encounters(rec)[0].in)
	# A box too small: who didn't fit is said.
	var e2 := MapPrep.new_encounter(rec)
	e2.who = [{"key": "bandit", "ed": "", "n": 3}]
	MapPrep.put_encounter(rec, e2)
	pl = EncPlace.start(mv, str(e2.id))
	var a: Vector2 = EncPlace._to_screen(mv, Vector2(10.5, 10.5))
	var b: Vector2 = EncPlace._to_screen(mv, Vector2(11.5, 10.5))
	pl.press(a)
	pl.drag(b)
	pl.release(b)
	ok("a drag: a box of 2 × 1 squares", pl.e.box == [10, 10, 2, 1] and str(pl.e.room) == "", pl.e.box)
	put = pl.bring(_rng(3))
	ok("three in a box of two: two brought in, the third said", put.size() == 2 and str(mv._note_node.find_children("", "Label", true, false)[0].text).contains("1 didn't fit"))
	# Remove, with Undo.
	EncPlace.edit(mv, str(e2.id))
	await process_frame
	tap(mv.find_child("EncEdit", true, false).find_child("BtnRemove", true, false))
	ok("Remove takes it off", MapPrep.encounter(rec, str(e2.id)).is_empty())
	mv._close_pop()
	mv.free()
	# A player's own map: no encounters' row.
	var me := {"identity": {"name": "Eri"}, "maps": [{"map": out.path_join("e.png"), "grid": {"across": 20, "down": 20}, "tokens": [], "encounters": rec.encounters}]}
	var pv = MapView.new().setup(me, Themes.get_theme("obsidian"))
	root.add_child(pv)
	await process_frame
	var pp: Control = pv._build_picker()
	pv.add_child(pp)
	pp.get_meta("mode").call(false, "")
	ok("a player's picker: no encounters", not (pp.find_child("MapEncounters", true, false) as Control).visible)
	pp.free()
	pv.free()
	# The table's messages (Antigravity's review, 2026-12-13: shared_record sent them along).
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "e.png"
	var peer := {"out": []}
	net._send_map_to(peer)
	var sent := _unqueue(peer.out)
	ok("the host's map to a player: no roster, no encounters", sent.get("t") == "map" and not sent.rec.has("roster") and not sent.rec.has("encounters") and sent.rec.has("tokens"), sent.get("rec", {}).keys())
	# A DM at someone else's table puts their map up: the host gets neither, and the DM's own copy
	# of the host's map ("table-e.png") gets them back.
	net.role = "guest"
	net._dm = net.device_id()
	net._tcp = StreamPeerTCP.new()
	net._out = []
	ok("the DM's map to the host", net.dm_share(rec))
	sent = _unqueue(net._out)
	ok("to the host: no roster, no encounters", sent.get("t") == "dm_map" and not sent.rec.has("roster") and not sent.rec.has("encounters"), sent.get("rec", {}).keys())
	var back: Dictionary = sent.rec.duplicate(true)
	back["file"] = "table-e.png"
	var pngb := FileAccess.get_file_as_bytes(out.path_join("e.png"))
	net._got_map({"rec": back, "data": Marshalls.raw_to_base64(pngb)})
	var tcopy: Dictionary = dm.maps[0]
	ok("the host's map back on the DM's device: its roster and encounters, as the DM made them", str(tcopy.get("map", "")).ends_with("table-e.png") and tcopy.get("roster") == rec.roster and tcopy.get("encounters") == rec.encounters, tcopy.keys())
	tcopy.encounters[0]["name"] = "Ambush, at the table"
	net._got_map({"rec": back, "data": ""})
	ok("sent again (someone joined): what the DM did with them stays", str(dm.maps[0].get("encounters", [{}])[0].get("name", "")) == "Ambush, at the table" and dm.maps.size() == 2, dm.maps.size())
	net._tcp = null
	net.free()
	quit(failed)

# A queued message back as a Dictionary (core/table_net.gd _queue).
func _unqueue(chunks: Array) -> Dictionary:
	var b := PackedByteArray()
	for c in chunks:
		b.append_array(c)
	var p = JSON.parse_string(b.get_string_from_utf8().strip_edges())
	return p if p is Dictionary else {}
