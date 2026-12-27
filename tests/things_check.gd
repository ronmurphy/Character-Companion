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
const ALL := 47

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
	for k in Things.ALL:
		var m := MapThings.mesh(k)
		var s := Things.size_of(k)
		if MapThings.picture(k) == null or MapThings.icon(k) == null or m == null or m.get_surface_count() != 1:
			bad.append(k)
			continue
		var b := m.get_aabb()
		if b.size.x > s.x + 0.1 or b.size.z > s.y + 0.1 or absf(b.position.y) > 0.05 or (m.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty():
			bad.append([k, b])
		if absf(MapThings.picture(k).get_width() / MapThings.PX - s.x) > 0.01:
			bad.append([k, MapThings.picture(k).get_size()])
	ok("7. every kind has its picture, its icon and its model: one piece, in colour, on the floor, within its squares", bad.is_empty() and Things.ALL.size() == 15, bad)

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
	mv.set_view_mode("orbit")
	await frames(4)
	var v3 = mv._view3d
	ok("9. in 3D: a model each for the DM", v3._things_root.get_child_count() == 3, v3._things_root.get_child_count())
	var fire: Node3D = v3._things_root.get_child(0)
	ok("9. …where it stands", fire.position == Vector3(5.5, 0, 5.5) and is_equal_approx(v3._things_root.get_child(1).rotation.y, -PI / 2.0), fire.position)
	ok("9. …the fire with its flame and its light, in the lights' budget", fire.has_node("Fire") and fire.has_node("TorchOmni") and v3._torch_omni_entries.size() == 1, v3._torch_omni_entries)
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
