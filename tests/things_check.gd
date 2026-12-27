# Furniture on a map (core/things.gd, ui/fx/map_things.gd; the user's idea, 2026-12-21): kept with the map, sent to every
# screen, a fire lights the map, a player sees only what their token does, Undo, the night's file, and the 3D models.
# godot --headless --path . -s res://tests/things_check.gd -- OUTDIR
extends SceneTree

const Things := preload("res://core/things.gd")
const MapThings := preload("res://ui/fx/map_things.gd")
const Walls := preload("res://core/walls.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const SeenWalls := preload("res://core/seen_walls.gd")
const Net := preload("res://core/table_net.gd")
const MP := preload("res://core/map_photo.gd")
const K := preload("res://ui/kit.gd")
const Furnish := preload("res://ui/map_furnish.gd")
const ALL := 99

var ran := 0
var failed := 0
var dir := ""

func ok(what: String, cond: bool, got = "") -> void:
	ran += 1
	if not cond:
		failed += 1
	print(("ok   " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	OS.low_processor_usage_mode = false
	create_timer(60.0).timeout.connect(func():
		print("FAIL timed out in things_check")
		quit(2))
	var a := OS.get_cmdline_user_args()
	dir = a[0] if a.size() else OS.get_user_data_dir()
	_list()
	_places()
	_light()
	_table()
	_seen()
	_night()
	_art()
	await _on_the_map()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("things: %d failed" % failed)
	quit(1 if failed else 0)

func _thing(id: String, k: String, x: float, y: float, turn := 0) -> Dictionary:
	return {"id": id, "k": k, "at": [x, y], "turn": turn}

# Two rooms with a shut door between them: west (2,2)-(10,8), east (10,2)-(18,8), its door at (10,4)-(10,6). Dark.
func _map() -> Dictionary:
	var walls := []
	for w in [[[2, 2], [10, 2]], [[2, 8], [10, 8]], [[2, 2], [2, 8]], [[10, 2], [10, 4]], [[10, 6], [10, 8]], [[10, 2], [18, 2]], [[10, 8], [18, 8]], [[18, 2], [18, 8]]]:
		walls.append({"k": "wall", "a": w[0], "b": w[1]})
	walls.append({"k": "door", "a": [10, 4], "b": [10, 6], "open": false})
	return {"map": dir.path_join("things.png"), "light": "dark", "walls": walls, "rooms": [], "lights": [], "tokens": [],
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20.0, "h": 1.0 / 12.0, "across": 20, "down": 12, "feet": 5}}

func _list() -> void:
	var got := Things.clean([_thing("a", "bed", 4.5, 5), "junk", {"k": "bed"}, _thing("b", "throne", 1, 1), {"id": "c", "k": "chest", "at": [1.5]},
		{"id": "d", "k": "chest", "at": ["x", 1]}, {"id": "e", "k": "chest", "at": [NAN, 1]}, {"id": "f", "k": "chest", "at": [1.5, 1.5], "turn": "round"},
		_thing("a", "chest", 6.5, 3.5, 450), _thing("g", "campfire", 7.5, 5.5).merged({"out": true}), _thing("h", "chair", 3.5, 3.5, -90).merged({"out": true, "secret": "x"})])
	ok("1. a list from the table: only the well-formed", got.map(func(x): return x.k) == ["bed", "chest", "campfire", "chair"], got)
	ok("1. …each with an id of its own", got[0].id == "a" and got[1].id != "a" and got[1].id != "", got)
	ok("1. …its turn from 0 to 359", got.map(func(x): return x.turn) == [0, 90, 0, 270], got)
	ok("1. …only a fire can be out, and nothing else comes along", got[2].get("out") == true and not got[3].has("out") and not got[3].has("secret"), got)
	var many := []
	for i in 300:
		many.append(_thing("n%d" % i, "crate", 3.5, 3.5))
	ok("1. …at most 200", Things.clean(many).size() == 200)
	ok("1. nothing, or not a list: none", Things.clean(null) == [] and Things.of({}) == [] and Things.good({"things": "x"}) == [] and Things.good({"things": [3, {}]}) == [])
	ok("1. through the table's own words and back: the same", Things.clean(JSON.parse_string(JSON.stringify(got))) == got, Things.clean(JSON.parse_string(JSON.stringify(got))))

func _places() -> void:
	ok("2. a chest goes to the middle of the square tapped", Things.spot("chest", 0, Vector2(4.2, 6.9)) == Vector2(4.5, 6.5))
	ok("2. a bed on two whole squares", Things.spot("bed", 0, Vector2(4.4, 6.1)) == Vector2(4.5, 6), Things.spot("bed", 0, Vector2(4.4, 6.1)))
	ok("2. …turned a quarter, along the other way", Things.spot("bed", 90, Vector2(4.1, 6.4)) == Vector2(4, 6.5), Things.spot("bed", 90, Vector2(4.1, 6.4)))
	ok("2. snap off: right there", Things.spot("bed", 0, Vector2(4.41, 6.13), false) == Vector2(4.41, 6.13))
	var bed := _thing("a", "bed", 4, 6.5, 90)
	var m := Things.mids(bed)
	ok("2. its squares, as it's turned", m.size() == 2 and m.any(func(p): return p.distance_to(Vector2(3.5, 6.5)) < 0.01) and m.any(func(p): return p.distance_to(Vector2(4.5, 6.5)) < 0.01), m)
	var rec := {"things": [bed, _thing("b", "chest", 4.5, 6.5)]}
	ok("2. a tap finds the one on top, the one under it beside that, and none on the floor", [Things.under(rec, Vector2(4.6, 6.4)), Things.under(rec, Vector2(3.2, 6.4)), Things.under(rec, Vector2(3.5, 5.4))] == [1, 0, -1])

func _light() -> void:
	var rec := _map()
	rec["things"] = [_thing("a", "campfire", 5.5, 5.5), _thing("b", "bed", 3.5, 4)]
	var l := MapShade.light_list(rec, [], 5.0)
	ok("3. a campfire lights the map as a torch, 20 ft and 20 more; a bed doesn't", l.size() == 1 and l[0].at == Vector2(5.5, 5.5) and l[0].bright == 4.0 and l[0].dim == 8.0, l)
	ok("3. …and it isn't one of the Light tool's", Walls.lights_of(rec).is_empty())
	var img := Walls.light_image(Walls.sight_walls(rec), "dark", l, Vector2.ZERO, Vector2(20, 12))
	ok("3. …bright beside it, dark past the wall", Walls.light_at(img, Vector2.ZERO, Vector2(20, 12), Vector2(6.5, 5.5)) == Walls.BRIGHT and Walls.light_at(img, Vector2.ZERO, Vector2(20, 12), Vector2(12, 5)) == Walls.DARK)
	rec.things[0]["out"] = true
	ok("3. put out: no light", MapShade.light_list(rec, [], 5.0).is_empty())

func _table() -> void:
	var rec := _map()
	rec["things"] = [_thing("a", "campfire", 5.5, 5.5), _thing("b", "chest", 3.5, 3.5, 90)]
	var file := MP.map_file(rec)
	ok("4. a whole map brings them along, to the players too", MP.table_record(rec).things == rec.things)
	var net = Net.new()
	net.role = "host"
	net.shared_file = file
	net.ch = {"id": "dm", "kind": "dm", "maps": [rec]}
	net.peers = {7: {"state": "in", "device": "dev-b", "dv": 0, "out": []}}
	net.walls_changed(rec)
	var sent = _last(net.peers[7].out)
	ok("4. the host sends them with the walls", sent is Dictionary and sent.get("t") == "walls" and Things.clean(sent.get("things")) == rec.things, sent)
	var phone := _map()
	var guest = Net.new()
	guest.role = "guest"
	guest.shared_file = file
	guest.ch = {"id": "tam", "maps": [phone]}
	guest._guest_message(sent)
	ok("4. …and a player's screen has them", Things.of(phone) == rec.things, Things.of(phone))
	sent["things"] = [{"k": "bed"}, _thing("c", "bed", 4.5, 4)]
	guest._guest_message(sent)
	ok("4. …only the well-formed", Things.of(phone).size() == 1 and Things.of(phone)[0].id == "c")
	guest._dm = guest.device_id()
	guest._out.clear()
	guest.walls_changed(phone)
	var up = _last(guest._out)
	ok("4. a DM at someone else's table sends them to the host", up is Dictionary and up.get("t") == "dm_walls" and Things.clean(up.get("things")) == phone.things, up)
	net.dm = "dev-b"
	net._host_message(7, up)
	ok("4. …who keeps them", Things.of(rec) == phone.things, Things.of(rec))
	up.erase("things")
	net._host_message(7, up)
	ok("4. an older app there sends none: the host's stay", Things.of(rec) == phone.things, Things.of(rec))
	net.role = ""
	guest.role = ""
	net.free()
	guest.free()

func _last(out: Array):
	return JSON.parse_string((out.back() as PackedByteArray).get_string_from_utf8()) if out.size() else null

func _seen() -> void:
	var rec := _map()
	var me := {"id": "p", "name": "Eri", "me": true, "c": 3, "r": 4}
	rec.tokens = [me]
	rec["things"] = [_thing("fire", "campfire", 4.5, 6.5), _thing("chest", "chest", 9.5, 7.5), _thing("bed", "bed", 14.5, 5)]
	var tex := ImageTexture.create_from_image(Image.create(200, 120, false, Image.FORMAT_RGB8))
	var shade = MapShade.new()
	root.add_child(shade)
	var look := func(dm: bool, vision := 0) -> Array:
		shade.renew(rec, rec.tokens, tex, Vector2.ZERO, Vector2(20, 12), dm, {} if dm else me, vision)
		return rec.things.map(func(x): return shade.look_at_thing(x))
	ok("5. a player by the fire: it's clear, the chest at its edge dim, the bed in the next room not seen", look.call(false) == ["clear", "dim", ""], look.call(false))
	ok("5. the DM sees them all", look.call(true) == ["clear", "clear", "clear"])
	rec.things[0]["out"] = true
	ok("5. the fire out, no darkvision: only what's beside them", look.call(false) == ["", "", ""], look.call(false))
	ok("5. …with darkvision: in grey", look.call(false, 60) == ["grey", "grey", ""], look.call(false, 60))
	var pic: Texture2D = MapShade._mat(shade._light).get_shader_parameter("pic")
	ok("5. …and that grey is drawn from a picture with the furniture on it", pic is ViewportTexture and shade._under.all.things.size() == 3, pic)
	ok("5. the 3D floor's grey has none of it (they stand on it)", shade.under("floor", rec, tex) == tex)
	rec["rough"] = [[5, 5]]
	ok("5. …but the rough ground, which nobody in the dark saw before", shade.under("floor", rec, tex) is ViewportTexture and shade._under.floor.things.is_empty())
	rec["things"] = []
	rec.erase("rough")
	look.call(false, 60)
	ok("5. nothing on the map: the picture itself again", MapShade._mat(shade._light).get_shader_parameter("pic") == tex and not shade._under.has("all"))
	rec["things"] = [_thing("chest", "chest", 9.5, 7.5), _thing("bed", "bed", 14.5, 5)]
	rec["fog"] = true
	rec["explore"] = true
	Walls.lift(rec, [{"at": Vector2(8, 5), "eyes": 6.0}], [])
	ok("5. Explore: where they've been and can't see now, as remembered; where nobody was, not at all", look.call(false) == ["memo", ""], look.call(false))
	shade.queue_free()

func _night() -> void:
	var rec := _map()
	rec.light = "day"
	rec["things"] = [_thing("chest", "chest", 8.5, 7.5), _thing("bed", "bed", 14.5, 5)]
	var me := {"id": "p", "name": "Eri", "me": true, "c": 3, "r": 4}
	var s = SeenWalls.new()
	var ids := func() -> Array: return s.out().things.map(func(x): return [x.id, x.at[0]])
	s.look(rec, me)
	s.step()
	ok("6. a player's file of the night: the chest they saw, not the bed behind the door", ids.call() == [["chest", 8.5]], ids.call())
	rec.things[0]["at"] = [14.5, 7.5]
	me.c = 14
	me.r = 9
	s.look(rec, me)
	s.step()
	ok("6. moved while they weren't looking: still where they last saw it", ids.call() == [["chest", 8.5]], ids.call())
	me.c = 3
	me.r = 4
	s.look(rec, me)
	s.step()
	ok("6. back in the room: they see it's gone", ids.call() == [], ids.call())
	me.c = 12
	s.look(rec, me)
	s.step()
	ok("6. in the next room: the bed, and the chest where it is now", ids.call().size() == 2 and [["chest", 14.5], ["bed", 14.5]].all(func(x): return x in ids.call()), ids.call())

func _art() -> void:
	var bad := []
	var arts := []  # every shape of every kind
	for k in Things.ALL:
		for n in int(Things.ALL[k].get("looks", 1)):
			arts.append([k, k if n == 0 else "%s-%d" % [k, n + 1]])
	for a in arts:
		var s := Things.size_of(a[0])
		var k: String = a[1]
		var m := MapThings.mesh(k)
		if MapThings.picture(k) == null or MapThings.icon(k) == null or m == null or m.get_surface_count() != 1:
			bad.append(k)
			continue
		var b := m.get_aabb()
		if b.size.x > s.x + 0.1 or b.size.z > s.y + 0.1 or absf(b.position.y) > 0.05 or (m.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty():
			bad.append([k, b])
		if absf(MapThings.picture(k).get_width() / MapThings.PX - s.x) > 0.01:
			bad.append([k, MapThings.picture(k).get_size()])
	ok("7. every kind has its picture, its icon and its model: one piece, in colour, on the floor, within its squares", bad.is_empty() and Things.ALL.size() == 17 and arts.size() == 21, bad)
	var whole := arts.filter(func(a): return RenderingServer.mesh_get_surface(MapThings.mesh(a[1]).get_rid(), 0).get("lods", []).is_empty())
	ok("7. each model has coarser ones for when it's small on the screen", whole.is_empty(), whole)
	# A tree's shape comes from its id: every one of them turns up, and it's the same after a move and on the other screens.
	var seen := {}
	var same := true
	for i in 60:
		var x := Things.make(["tree", "fir", "bush"][i % 3], Vector2(4, 4))
		seen[Things.art(x)] = true
		var there: Dictionary = Things.clean(JSON.parse_string(JSON.stringify([x])))[0]
		there.at = [9.0, 9.0]
		same = same and Things.art(there) == Things.art(x)
	ok("7. trees, firs and bushes come in every shape, each piece's own on every screen", seen.size() == 7 and same, seen.keys())
	ok("7. …a bed is a bed", Things.art(Things.make("bed", Vector2(4, 4))) == "bed")

func _on_the_map() -> void:
	K.S = 1.0
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.42, 0.32))
	var rec := _map()
	img.save_png(rec.map)
	rec.merge({"table": true, "tokens": [{"id": "p1", "name": "Eri", "me": true, "owner": "dev-eri", "color": "#4fb36b", "c": 3, "r": 4, "hp": 24, "hp_max": 28}],
		"things": [_thing("fire", "campfire", 5.5, 5.5), _thing("chest", "chest", 8.5, 3.5, 90), _thing("bed", "bed", 14.5, 5)]}, true)
	var ch := {"id": "dm", "kind": "dm", "identity": {"name": "Morrow"}, "maps": [rec]}
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch
	net.shared_file = MP.map_file(rec)
	net.peers[99] = {"state": "in", "device": "dev-eri", "name": "Eri", "char": "", "out": []}
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 760)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await frames(4)
	ok("8. the map draws with them", mv._tex != null and mv._shade != null and mv._shade.visible)
	load("res://ui/dm_strip.gd").toggle(mv)
	await frames(2)
	var st = mv.walls_edit
	st._push()
	mv.current()["things"] = []
	st.undo()
	ok("8. the DM's Undo brings them back", Things.of(mv.current()).map(func(x): return x.id) == ["fire", "chest", "bed"], Things.of(mv.current()))
	load("res://ui/dm_strip.gd").toggle(mv)
	await _tool(mv, net)
	mv.set_view_mode("orbit")
	await frames(4)
	var v3 = mv._view3d
	ok("9. in 3D: a model each for the DM", v3._things_root.get_child_count() == 3, v3._things_root.get_child_count())
	var fire: Node3D = v3._things_root.get_child(0)
	ok("9. …where it stands", fire.position == Vector3(5.5, 0, 5.5) and is_equal_approx(v3._things_root.get_child(1).rotation.y, -PI / 2.0), fire.position)
	ok("9. …the fire with its flame and its light, in the lights' budget", fire.has_node("Fire") and fire.has_node("TorchOmni") and v3._torch_omni_entries.size() == 1, v3._torch_omni_entries)
	await _tool_3d(mv, v3)
	mv.current().walls[8]["open"] = true
	mv.current()["things"][0]["out"] = true
	await frames(3)
	v3._check_external_changes()
	await frames(3)
	ok("9. put out: no flame, no light", v3._things_root.get_child_count() == 3 and not v3._things_root.get_child(0).has_node("Fire") and v3._torch_omni_entries.is_empty(), v3._torch_omni_entries)
	mv.current()["things"][0].erase("out")
	mv.current().walls[8]["open"] = false
	v3.mark_dirty()
	await frames(3)
	v3._wall_sig = []
	v3.mark_dirty()
	await frames(3)
	ok("9. the walls built again: the fire keeps its light", v3._torch_omni_entries.size() == 1 and is_instance_valid(v3._torch_omni_entries[0].omni), v3._torch_omni_entries)
	ch["kind"] = ""
	net.role = ""
	v3.mark_dirty()
	await frames(4)
	var looks: Array = v3._things_root.get_children().map(func(n): return [n.position.x, n.material_override == MapThings.material("clear")])
	ok("9. a player's screen: the fire and the chest, not the bed in the next room", looks == [[5.5, true], [8.5, true]], looks)
	mv.current()["light"] = "day"
	v3.mark_dirty()
	await frames(4)
	ok("9. by daylight: it burns, but lights nothing", v3._things_root.get_child_count() == 3 and v3._things_root.get_child(0).has_node("Fire") and not v3._things_root.get_child(0).has_node("TorchOmni"), v3._things_root.get_child_count())

# ---------- the DM's tool (ui/map_furnish.gd), by presses on the map ----------

func _at(mv, id: String) -> Array:
	var x: Dictionary = Furnish._find(mv, id)
	return [] if x.is_empty() else [float(x.at[0]), float(x.at[1]), int(x.turn)]

func _tap(mv, sq: Vector2) -> void:
	mv._down(mv._sq_px(sq))
	mv._up(mv._sq_px(sq))
	await frames(2)

func _pull(mv, a: Vector2, b: Vector2) -> void:  # screen points
	mv._down(a)
	mv._move(a.lerp(b, 0.5), (b - a) / 2.0)
	mv._move(b, (b - a) / 2.0)
	mv._up(b)
	await frames(2)

func _press(c: Control) -> void:  # a button
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _card(mv) -> Control:
	return Furnish.of(mv)._card if Furnish.of(mv) != null and is_instance_valid(Furnish.of(mv)._card) else null

func _tool(mv, net) -> void:
	var Strip = load("res://ui/dm_strip.gd")
	var rec: Dictionary = mv.current()
	var was: Array = Things.of(rec).duplicate(true)
	var rooms: Array = rec.rooms.duplicate(true)
	Furnish.turns.clear()
	Strip._pref_set("dm_snap", "1")
	Strip.toggle(mv)
	await frames(2)
	var st = mv.walls_edit
	st.pick("things")
	await frames(2)
	ok("10. A: the Furniture tool shows a picture of every piece", st._fog_bar.find_children("Piece_*", "", true, false).size() == Things.ALL.size())
	_press(st._fog_bar.find_child("Piece_table", true, false))
	await frames(2)
	net.peers[99].out.clear()
	await _tap(mv, Vector2(6.2, 3.4))
	var put: Dictionary = Things.of(rec).back()
	ok("10. …the piece picked goes where the map is tapped, on the squares", put.k == "table" and put.at == [6.0, 3.5] and Things.of(rec).size() == 4, put)
	var sent = _last(net.peers[99].out)
	ok("10. …the table is told", sent is Dictionary and JSON.stringify(sent).contains(str(put.id)), sent)
	ok("10. …ringed, with no card in the way of the next one", Furnish.picked(mv) == put.id and _card(mv) == null)
	await _tap(mv, Vector2(6.2, 3.4))
	ok("10. …a tap on it: its card, not a second one", _card(mv) != null and Things.of(rec).size() == 4)
	await _pull(mv, mv._sq_px(Vector2(5.4, 3.5)), mv._sq_px(Vector2(5.4, 6.5)))
	ok("10. …dragged: it moves by as much as the finger", _at(mv, put.id) == [6.0, 6.5, 0], _at(mv, put.id))
	st.undo()
	ok("10. …one Undo: back", _at(mv, put.id) == [6.0, 3.5, 0], _at(mv, put.id))
	mv._down(mv._sq_px(Vector2(5.4, 3.5)))
	mv._move(mv._sq_px(Vector2(5.4, 6.5)), Vector2(0, 90))
	var steps: int = st._undo.size()
	Furnish.of(mv).cancel()
	mv._drag_thing = false
	ok("10. …a second finger: it goes back, and Undo has nothing of it", _at(mv, put.id) == [6.0, 3.5, 0] and st._undo.size() == steps - 1, _at(mv, put.id))
	await _pull(mv, mv._sq_px(Vector2(14.5, 5)), mv._sq_px(Vector2(16.5, 5)))
	ok("10. …with the tool out, one that wasn't tapped is dragged too", _at(mv, "bed") == [16.5, 5.0, 0], _at(mv, "bed"))
	st.undo()
	await _tap(mv, Vector2(19.9, 11.9))
	ok("10. …near the map's edge: all of it on the map", Things.of(rec).back().at == [19.0, 11.5], Things.of(rec).back())
	st.undo()
	st.undo()
	ok("10. …Undo takes the ones put down away", Things.of(rec).size() == 3 and Furnish.of(mv) != null, Things.of(rec))
	Furnish.place(mv)
	ok("10. …and the ring with them", Furnish.of(mv) == null)
	rec.rooms = [{"id": "r1", "pts": [[2, 2], [10, 2], [10, 8], [2, 8]], "name": "West"}]
	st.pick("erase")
	await _tap(mv, Vector2(8.5, 3.5))
	ok("10. Erase takes the piece, not the room it stands in", _at(mv, "chest").is_empty() and rec.rooms.size() == 1 and Things.of(rec).size() == 2, rec.rooms.size())
	st.undo()
	rec.rooms = rooms
	Strip.toggle(mv)
	await frames(2)

	# No tool out.
	var off: Vector2 = mv._off
	await _pull(mv, mv._sq_px(Vector2(14.5, 5)), mv._sq_px(Vector2(14.5, 5)) + Vector2(40, 0))
	ok("11. no tool: a drag that starts on a piece moves the map", _at(mv, "bed") == [14.5, 5.0, 0] and mv._off != off, _at(mv, "bed"))
	await _tap(mv, Vector2(14.5, 5))
	ok("11. …a tap: its card, with Turn, Copy and Remove", _card(mv) != null and _card(mv).find_children("Thing_*", "", true, false).map(func(c): return str(c.name)) == ["Thing_Turn", "Thing_Copy", "Thing_Remove"])
	var knob: Vector2 = Furnish.of(mv)._knob()
	var mid: Vector2 = mv._sq_px(Vector2(14.5, 5))
	ok("11. …its knob is over its head", is_equal_approx(knob.x, mid.x) and knob.y < mid.y, [knob, mid])
	await _pull(mv, knob, mid + Vector2(200, 4))
	ok("11. …the knob dragged to the right: a quarter, on the squares", _at(mv, "bed") == [15.0, 5.5, 90], _at(mv, "bed"))
	for i in 3:
		_press(_card(mv).find_child("Thing_Turn", true, false))
		await frames(1)
	ok("11. …three more quarters: where it was", _at(mv, "bed") == [14.5, 5.0, 0], _at(mv, "bed"))
	await _pull(mv, Furnish.of(mv)._knob(), mid + Vector2(200, -200))
	ok("11. …at a slant: it stays there", _at(mv, "bed") == [14.5, 5.0, 45], _at(mv, "bed"))
	Furnish.do_turn(mv, "bed")
	Furnish.do_turn(mv, "bed")
	Furnish.do_turn(mv, "bed")
	ok("11. …Turn goes on to the next quarters", int(_at(mv, "bed")[2]) % 90 == 0, _at(mv, "bed"))
	rec.things[Furnish._index(rec, "bed")] = _thing("bed", "bed", 14.5, 5)
	await _tap(mv, Vector2(18.9, 10.5))
	ok("11. …a tap beside it: the card shuts", Furnish.of(mv) == null)
	await _tap(mv, Vector2(5.5, 5.5))
	ok("11. a campfire's card says how far it lights", _card(mv) != null and JSON.stringify(_card(mv).find_children("*", "Label", true, false).map(func(l): return l.text)).contains("20/40 ft"))
	_press(_card(mv).find_child("Thing_Putout", true, false))
	await frames(2)
	ok("11. …Put out: no light, and the card says Light it", Things.lights(rec).is_empty() and _card(mv).find_child("Thing_Lightit", true, false) != null, rec.things[0])
	_press(_card(mv).find_child("Thing_Lightit", true, false))
	await frames(2)
	ok("11. …Light it: it burns again", Things.lights(rec).size() == 1)
	await _tap(mv, Vector2(8.5, 3.5))
	_press(_card(mv).find_child("Thing_Copy", true, false))
	await frames(2)
	var two: Dictionary = Things.of(rec).back()
	ok("11. Copy: beside it, turned as it is", two.k == "chest" and two.at == [9.5, 3.5] and int(two.turn) == 90 and Furnish.picked(mv) == two.id, two)
	_press(_card(mv).find_child("Thing_Copy", true, false))
	await frames(2)
	ok("11. …the next one not through the wall, nor on the first", Things.of(rec).back().at == [9.5, 4.5], Things.of(rec).back())
	_press(mv._note_node.find_child("NoteUndo", true, false))
	await frames(2)
	ok("11. …its note's Undo takes that one away", Things.of(rec).size() == 4 and Furnish.of(mv) == null, Things.of(rec).size())
	Furnish.do_remove(mv, two.id)
	Furnish.do_remove(mv, "chest")
	ok("11. Remove", _at(mv, "chest").is_empty())
	Furnish.put(mv, "barrel", Vector2(3.5, 6.5))
	var barrel: String = Furnish.picked(mv)
	Furnish.do_remove(mv, barrel)
	Furnish.do_light(mv, "fire")
	_press(mv._note_node.find_child("NoteUndo", true, false))
	ok("11. …Undo brings that one back, and leaves what came after it", _at(mv, barrel) == [3.5, 6.5, 0] and rec.things[0].get("out") == true, rec.things)
	mv._sel = 0
	await _tap(mv, Vector2(5.5, 5.5))
	ok("11. with a token's card open, a tap on a piece only closes that", mv._sel < 0 and Furnish.of(mv) == null)
	rec.things = []
	for i in Things.MOST:
		rec.things.append(_thing("m%d" % i, "crate", 3.5, 3.5))
	Furnish.put(mv, "barrel", Vector2(6.5, 6.5))
	ok("11. no more than %d on a map" % Things.MOST, rec.things.size() == Things.MOST)
	rec.things = was.duplicate(true)

	# C: hold a square.
	var Menu = load("res://ui/map_menu.gd")
	Furnish.turns.clear()
	Menu.open(mv, mv._sq_px(Vector2(6.4, 6.3)))
	await frames(2)
	ok("12. C: a square held has Put here, with every piece and its name", mv._pop_node.find_child("PutHere", true, false) != null and mv._pop_node.find_children("Piece_*", "", true, false).size() == Things.ALL.size())
	ok("12. …no row for a piece when none is there", mv._pop_node.find_child("Menu_Thing", true, false) == null)
	_press(mv._pop_node.find_child("Piece_crate", true, false))
	await frames(2)
	var crate: Dictionary = Things.of(rec).back()
	ok("12. …the one tapped goes on that square, with its card", crate.k == "crate" and crate.at == [6.5, 6.5] and _card(mv) != null, crate)
	Menu.open(mv, mv._sq_px(Vector2(6.4, 6.3)))
	await frames(2)
	ok("12. …held on a piece: a row to its card", mv._pop_node.find_child("Menu_Thing", true, false) != null)
	mv._close_pop()
	Menu.open(mv, mv._sq_px(Vector2(10, 5)))
	await frames(2)
	ok("12. …not on a door's own menu", mv._pop_node.find_child("PutHere", true, false) == null)
	mv._close_pop()
	Furnish.close(mv)

	# A player: they only see it.
	mv.ch["kind"] = ""
	net.role = ""
	await _tap(mv, Vector2(8.5, 3.5))
	ok("13. a player's tap on a piece does nothing", Furnish.of(mv) == null)
	Menu.open(mv, mv._sq_px(Vector2(6.4, 5.3)))
	await frames(2)
	ok("13. …and their menu has no Put here", mv._pop_node.find_child("PutHere", true, false) == null and mv._pop_node.find_child("Menu_Thing", true, false) == null)
	mv._close_pop()
	mv.ch["kind"] = "dm"
	net.role = "host"
	mv._sel = -1
	rec.things = was
	mv._canvas.queue_redraw()
	await frames(2)

func _tool_3d(mv, v3) -> void:
	var tap := func(sq: Vector2):
		v3._pointer_down(v3.sq_to_screen(sq))
		v3._pointer_up(v3.sq_to_screen(sq))
	mv._sel = -1
	tap.call(Vector2(14.5, 5))
	await frames(4)
	ok("14. in 3D: a tap on a piece opens its card, with a ring round it", _card(mv) != null and Furnish.picked(mv) == "bed" and v3._things_root.find_children("Ring", "", true, false).size() == 1, Furnish.picked(mv))
	var a: Vector2 = v3.sq_to_screen(Vector2(14.5, 5))
	var b: Vector2 = v3.sq_to_screen(Vector2(12.5, 6))
	v3._pointer_down(a)
	v3._pointer_move(b, b - a)
	v3._pointer_up(b)
	await frames(3)
	ok("14. …dragged: it moves", _at(mv, "bed") == [12.5, 6.0, 0], _at(mv, "bed"))
	tap.call(Vector2(17.5, 10.5))
	await frames(4)
	ok("14. …a tap beside it: the card and the ring go", Furnish.of(mv) == null and v3._things_root.find_children("Ring", "", true, false).is_empty())
	mv.current()["things"].append(_thing("tree", "tree", 5, 10))
	v3.mark_dirty()
	await frames(2)
	var top: Vector2 = v3.world_to_screen(Vector3(5, 1.6, 10))
	ok("14. …a tap on a tree's top is that tree, not the floor behind it", v3.pick_thing_at(top) == 3 and Things.under(mv.current(), v3.screen_to_floor(top)) != 3, [v3.pick_thing_at(top), v3.screen_to_floor(top)])
	mv.current()["things"].remove_at(3)
	var alike := range(100).map(func(i): return "w%d" % i).filter(func(id): return Things.art(_thing(id, "tree", 0, 0)) == "tree")
	for i in 6:
		mv.current()["things"].append(_thing(alike[i], "tree", 1 + i % 3 * 2, 9 + i / 3 * 2, i * 45))
	v3.mark_dirty()
	await frames(3)
	var wood: Array = v3._things_root.get_children().filter(func(n): return n is MultiMeshInstance3D)
	ok("15. a wood: its trees of one shape drawn as one, the rest by themselves", wood.size() == 1 and wood[0].multimesh.instance_count == 6 and v3._things_root.get_child_count() == 4, v3._things_root.get_child_count())
	Furnish.select(mv, alike[1])
	await frames(3)
	wood = v3._things_root.get_children().filter(func(n): return n is MultiMeshInstance3D)
	ok("15. …the one tapped comes out of it, with its ring", wood.size() == 1 and wood[0].multimesh.instance_count == 5 and v3._things_root.get_child_count() == 5, v3._things_root.get_child_count())
	Furnish.do_remove(mv, alike[1])
	await frames(3)
	ok("15. …and taken away, the others stay", Things.of(mv.current()).size() == 8 and v3._things_root.get_child_count() == 4, Things.of(mv.current()).size())
	var other: String = range(100).map(func(i): return "w%d" % i).filter(func(id): return Things.art(_thing(id, "tree", 0, 0)) == "tree-2")[0]
	mv.current()["things"].append(_thing(other, "tree", 3, 9))
	v3.mark_dirty()
	await frames(3)
	wood = v3._things_root.get_children().filter(func(n): return n is MultiMeshInstance3D)
	var lone: Array = v3._things_root.get_children().filter(func(n): return n is MeshInstance3D and n.mesh == MapThings.mesh("tree-2"))
	ok("15. …one of another shape among them is drawn as its own", wood.size() == 1 and wood[0].multimesh.instance_count == 5 and lone.size() == 1, [wood.size(), lone.size()])
	mv.current()["things"].resize(3)
	# A tree between the camera and Eri (3.5, 4.5), and one the other way.
	var to_eye := Vector2(v3._cam.global_position.x - 3.5, v3._cam.global_position.z - 4.5).normalized()
	for t in [["near", 1.2], ["far", -2.5]]:
		var at: Vector2 = Vector2(3.5, 4.5) + to_eye * t[1]
		mv.current()["things"].append(_thing(t[0], "tree", at.x, at.y))
	v3.mark_dirty()
	await frames(3)
	var thin := func() -> Array: return v3._things_root.get_children().filter(func(n): return n is MeshInstance3D and n.material_override == MapThings.material("clear", true))
	ok("16. a tree that hides a token is seen through, one behind it isn't", v3._thin.keys() == ["near"] and thin.call().size() == 1, v3._thin)
	var home: Array = [mv._tokens()[0].c, mv._tokens()[0].r]
	mv._tokens()[0].c = 16
	v3.mark_dirty()
	await frames(3)
	ok("16. …whole again when the token has gone", v3._thin.is_empty() and thin.call().is_empty(), v3._thin)
	mv._tokens()[0].c = home[0]
	v3._clear_token_nodes()
	v3._thin_things()
	ok("16. …and not for one this screen doesn't show", v3._thin.is_empty(), v3._thin)
	mv.current()["things"].resize(3)
	mv.current()["things"][2]["at"] = [14.5, 5.0]
	v3.mark_dirty()
	await frames(3)
