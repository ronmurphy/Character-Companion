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
const ALL := 231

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
	_many()
	_sizes()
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
	var got := Things.clean([_thing("a", "bed", 4.5, 5), "junk", {"k": "bed"}, _thing("b", "unicorn", 1, 1), {"id": "c", "k": "chest", "at": [1.5]},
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

# Many at once (the user, 2026-12-27: "drag to paint", "select an area and it does a random fill").
func _many() -> void:
	var rng := RandomNumberGenerator.new()
	var area := PackedVector2Array([Vector2(0, 0), Vector2(20, 0), Vector2(20, 12), Vector2(0, 12)])
	var wall := {"k": "wall", "a": [10, 0], "b": [10, 12]}
	var keep := [Rect2(4, 4, 1, 1), Rect2(14, 6, 2, 2)]
	var n := {}
	var wrong := {"token": 0, "piece": 0, "edge": 0, "wall": 0, "area": 0, "way": 0}
	for how in ["thin", "some", "thick"]:
		n[how] = 0
		for turn in 5:
			rng.seed = 100 + turn
			var rec := {"walls": [wall], "things": [_thing("cart", "cart", 6, 8)]}
			var l := Things.fill(rec, ["tree", "fir", "bush"], area, how, keep, 20, 12, rng)
			n[how] += l.size()
			for x in l:
				var s := Things.size_of(x.k)
				var me := Rect2(Things.at_of(x) - s / 2.0, s).grow(-0.06)
				wrong.token += int(keep.any(func(q): return me.intersects(q)))
				wrong.piece += int(me.intersects(Rect2(5, 6.5, 2, 3)))
				wrong.edge += int(not Rect2(0, 0, 20, 12).encloses(me))
				wrong.wall += int(me.position.x < 10 and me.end.x > 10)
				wrong.way += int(int(x.turn) % 90 != 0)
	ok("filled: no tree on a token", wrong.token == 0, wrong)
	ok("filled: none on another piece, over the edge or through a wall", wrong.piece + wrong.edge + wrong.wall + wrong.way == 0, wrong)
	ok("filled: thin, some and thick are more each time", n.thin > 0 and n.some > n.thin * 1.3 and n.thick > n.some * 1.3, n)
	rng.seed = 3
	var tri := PackedVector2Array([Vector2(2, 2), Vector2(12, 2), Vector2(2, 10)])
	var inner := Things.fill({}, ["bush"], tri, "thick", [], 20, 12, rng)
	ok("filled: only in the area drawn", inner.size() > 10 and inner.all(func(x): return Geometry2D.is_point_in_polygon(Things.at_of(x), tri)), inner.size())
	var mixed := Things.fill({}, ["bush", "tree"], area, "thick", [], 20, 12, rng)
	var bushes := mixed.filter(func(x): return x.k == "bush").size()
	ok("filled: a mixed wood isn't mostly bushes", bushes > 0 and bushes * 2 <= mixed.size() + 1, [bushes, mixed.size()])
	var strip := PackedVector2Array([Vector2(1, 1), Vector2(9, 1), Vector2(9, 1.4), Vector2(1, 1.4)])
	var lane := {"walls": [{"k": "wall", "a": [0, 0.6], "b": [12, 0.6]}, {"k": "wall", "a": [0, 1.9], "b": [12, 1.9]}]}
	var low := Things.fill(lane, ["bush", "tree"], strip, "thick", [], 20, 12, rng)
	ok("filled: a mixed wood in a strip too narrow for its trees: bushes", low.size() > 3 and low.all(func(x): return x.k == "bush"), low)
	lane = {"walls": [{"k": "wall", "a": [0, 1], "b": [12, 1]}, {"k": "wall", "a": [0, 2], "b": [12, 2]}]}
	low = Things.fill(lane, ["bush"], PackedVector2Array([Vector2(1, 1), Vector2(9, 1), Vector2(9, 2), Vector2(1, 2)]), "some", [], 20, 12, rng)
	ok("filled: a passage one square wide, its bushes in the middle of it", low.size() > 3 and low.all(func(x): return x.at[1] == 1.5), low)
	var maze := {"walls": []}
	for i in 300:
		maze.walls.append({"k": "wall", "a": [i % 24, i / 24 * 2], "b": [i % 24 + 1, i / 24 * 2]})
	var t0 := Time.get_ticks_msec()
	Things.fill(maze, ["tree", "bush"], PackedVector2Array([Vector2(0, 0), Vector2(24, 0), Vector2(24, 24), Vector2(0, 24)]), "thick", [], 24, 24, rng)
	t0 = Time.get_ticks_msec() - t0
	print("     a fill of 24 x 24 squares with 300 walls: %d ms" % t0)
	var barrels := Things.fill({}, ["barrel"], area, "some", keep, 20, 12, rng)
	var at := {}
	for x in barrels:
		at[x.at] = true
	ok("filled: barrels each on a square of its own", barrels.size() > 40 and at.size() == barrels.size() and barrels.all(func(x): return fposmod(float(x.at[0]), 1.0) == 0.5 and fposmod(float(x.at[1]), 1.0) == 0.5), barrels.size())
	var big := PackedVector2Array([Vector2(0, 0), Vector2(90, 0), Vector2(90, 90), Vector2(0, 90)])
	var full := {"things": Things.fill({}, ["bush"], big, "thick", [], 90, 90, rng)}
	ok("filled: not more than a map takes", full.things.size() == Things.MOST and Things.fill(full, ["bush"], big, "thick", [], 90, 90, rng).is_empty(), full.things.size())
	var rec2 := {"things": []}
	var x1 = Things.next(rec2, [], ["fir"], Vector2(5, 5), "some", keep, 20, 12, rng)
	ok("painted: none on a token beside the finger", x1 == null, x1)
	x1 = Things.next(rec2, [], ["fir"], Vector2(8, 5), "some", keep, 20, 12, rng)
	rec2.things.append(x1)
	ok("painted: the next one only once the finger is far enough", x1 != null and Things.next(rec2, rec2.things, ["fir"], Vector2(9, 5), "some", keep, 20, 12, rng) == null and Things.next(rec2, rec2.things, ["fir"], Vector2(10.5, 5), "some", keep, 20, 12, rng) != null)
	ok("painted: none once the map is full", Things.next(full, full.things, ["fir"], Vector2(95, 95), "some", [], 200, 200, rng) == null)
	var ring := PackedVector2Array(range(0, 200).map(func(i): return Vector2(8, 6) + Vector2.from_angle(TAU * i / 190.0) * (4.0 + 0.03 * (i % 3))))
	var lp := Walls.loop_pts(ring)
	ok("a loop drawn a little past its start: one area, few corners", lp.size() >= 8 and lp.size() <= 80 and absf(absf(Walls._area(lp)) - PI * 16.0) < 1.5, [lp.size(), Walls._area(lp)])
	var eight := PackedVector2Array([Vector2(0, 0), Vector2(8, 6), Vector2(8, 0), Vector2(0, 2)])
	ok("…one that crosses itself: its bigger side", Walls.loop_pts(eight).size() == 3 and Geometry2D.is_point_in_polygon(Vector2(7.5, 2.5), Walls.loop_pts(eight)), Walls.loop_pts(eight))
	ok("…a scratch is no area", Walls.loop_pts(PackedVector2Array([Vector2(1, 1), Vector2(3, 1), Vector2(5, 1.1)])).is_empty() and Walls.loop_pts(PackedVector2Array([Vector2(1, 1)])).is_empty())
	ok("the kinds' names, many", ["bookshelf", "bush", "fir"].map(func(k): return load("res://ui/map_many.gd").many_of(k)) == ["bookshelves", "bushes", "firs"])

# How big the DM made one (the user, 2026-12-27: "a object's size adjuster is a good idea").
func _sizes() -> void:
	var got := Things.clean([_thing("a", "chest", 4.5, 4.5).merged({"scale": 1.25}), _thing("b", "bed", 4.5, 5).merged({"scale": 99}), _thing("c", "bed", 4.5, 5).merged({"scale": "big"}),
		_thing("d", "bed", 4.5, 5).merged({"scale": NAN}), _thing("e", "bed", 4.5, 5).merged({"scale": 1}), _thing("f", "bed", 4.5, 5).merged({"scale": -2})])
	ok("18. a piece's size comes along: within the sizes there are, and none when it's no size", got.map(func(x): return x.get("scale")) == [1.25, 6.0, null, null, null, 0.5], got)
	ok("18. …through the table's own words and back: the same", Things.clean(JSON.parse_string(JSON.stringify(got))) == got)
	var x := _thing("a", "chest", 4.5, 4.5)
	var up := []
	for i in 10:
		Things.resize(x, Things.next_size(x, 1))
		up.append(Things.big(x))
	var down := []
	for i in 12:
		Things.resize(x, Things.next_size(x, -1))
		down.append(Things.big(x))
	ok("18. …step by step up to six times and down to half, no further", up == [1.25, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 6.0, 6.0] and down == [5.0, 4.0, 3.0, 2.5, 2.0, 1.5, 1.25, 1.0, 0.75, 0.5, 0.5, 0.5], [up, down])
	var bed := _thing("b", "bed", 4, 6.5, 90).merged({"scale": 1.5})
	ok("18. a bed half as big again, on its side: 3 squares by 1½", Things.takes(bed) == Vector2(1.5, 3) and Things.lies(bed) == Vector2(3, 1.5), Things.lies(bed))
	ok("18. …a tap finds all of it and nothing beside it", Things.covers(bed, Vector2(2.6, 7.2)) and not Things.covers(bed, Vector2(2.4, 6.5)) and not Things.covers(bed, Vector2(4, 7.3)))
	var m := Things.mids(bed)
	ok("18. …who sees any part of it sees it: a point in each of its squares", m.size() == 6 and m.all(func(p): return Things.covers(bed, p)), m)
	ok("18. …a small one: its middle", Things.mids(_thing("c", "chest", 4.5, 4.5).merged({"scale": 0.5})) == [Vector2(4.5, 4.5)])
	ok("18. on the squares: 1¼ on one square, 2 on two by two", Things.spot("chest", 0, Vector2(4.4, 4.6), true, 1.25) == Vector2(4.5, 4.5) and Things.spot("chest", 0, Vector2(4.6, 4.7), true, 2.0) == Vector2(5, 5), Things.spot("chest", 0, Vector2(4.6, 4.7), true, 2.0))
	ok("18. …a bed at 1¼ stays where it was", Things.spot("bed", 0, Vector2(4.5, 5), true, 1.25) == Vector2(4.5, 5), Things.spot("bed", 0, Vector2(4.5, 5), true, 1.25))
	ok("18. at the map's edge: all of it on the map", Things.inside("chest", 0, Vector2(0.5, 11.5), 20, 12, 2.0) == Vector2(1, 11))
	var rec := {"things": [_thing("a", "crate", 4, 4).merged({"scale": 2.0})]}
	ok("18. a copy of a big one stands clear of it", Things.beside(rec, rec.things[0], 20, 12) == Vector2(6, 4), Things.beside(rec, rec.things[0], 20, 12))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var near := Things.fill(rec, ["crate"], PackedVector2Array([Vector2(1, 1), Vector2(8, 1), Vector2(8, 8), Vector2(1, 8)]), "thick", [], 20, 12, rng)
	ok("18. an area filled round a big one: none of them in it", near.size() > 10 and near.all(func(o): return not Rect2(3, 3, 2, 2).grow(-0.05).intersects(Rect2(Things.at_of(o) - Vector2(0.5, 0.5), Vector2.ONE))), near.size())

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
	phone["rough"] = [[3, 3]]
	var old: Dictionary = sent.duplicate(true)
	for k in ["things", "rough"]:
		old.erase(k)
	guest._guest_message(old)
	ok("4. a host older than the furniture opens a door: it's all still there, the rough ground too", Things.of(phone).size() == 1 and phone.rough == [[3, 3]], phone)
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
		if Things.ALL[k].get("own", false):
			arts.append([k, k + "-out"])
	for a in arts:
		var s := Things.size_of(a[0])
		var k: String = a[1]
		var m := MapThings.mesh(k)
		if MapThings.picture(k) == null or MapThings.icon(a[0] if k.ends_with("-out") else k) == null or m == null or m.get_surface_count() != 1:
			bad.append(k)
			continue
		var b := m.get_aabb()
		if b.size.x > s.x + 0.1 or b.size.z > s.y + 0.1 or absf(b.position.y) > 0.05 or (m.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty():
			bad.append([k, b])
		if absf(MapThings.picture(k).get_width() / MapThings.PX - s.x) > 0.01:
			bad.append([k, MapThings.picture(k).get_size()])
	ok("7. every kind has its picture, its icon and its model: one piece, in colour, on the floor, within its squares", bad.is_empty() and Things.ALL.size() == 41 and arts.size() == 47, bad)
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
	var listed := []
	for g in Things.GROUPS:
		listed.append_array(g[1])
	ok("7. every kind can be picked, once", listed.size() == Things.ALL.size() and Things.ALL.keys().all(func(k): return listed.count(k) == 1), listed)
	# A candle stand and a pumpkin: a candle's light, and flames of their own.
	for k in ["candles", "pumpkin"]:
		var x := Things.make(k, Vector2(4.5, 4.5))
		var lit := Things.lights({"things": [x]})
		x["out"] = true
		ok("7. %s: lit as a candle; put out, no light and its other model" % k, lit == [{"at": [4.5, 4.5], "k": "candle"}] and Things.lights({"things": [x]}).is_empty() and Things.art(x) == k + "-out" and Things.clean([x])[0].get("out", false), [lit, Things.art(x)])
	# Counters laid over each other (a bar with a corner): their shared faces a hair apart, or they'd flicker.
	var by := func(at: Vector2, turn: float) -> Vector3: return MapThings.stands(Things.make("counter", at, turn)).origin - Vector3(at.x, 0, at.y)
	var corner := [0.0, 90.0, 180.0, 270.0].map(func(tn): return range(12).map(func(i): return by.call(Vector2(3 + i * 0.5, 4 + i), tn)))
	ok("7. …at a bar's corner one counter's top is over the other's", corner[0].all(func(o): return corner[1].all(func(p): return p.y - o.y > 0.002)), corner)
	ok("7. …along a bar each front is a hair from the next one's, and none more than that from where it's put", range(1, 7).all(func(d): return absf(corner[0][0].z - by.call(Vector2(3 + d * 0.5, 4), 0.0).z) > 0.0008) and corner.all(func(l): return l.all(func(o): return o.length() < 0.02)), corner[0])
	ok("7. …a table stands just where it's put", MapThings.stands(Things.make("table", Vector2(4, 4))).origin == Vector3(4, 0, 4))
	ok("7. …a counter is two squares long, end to end", is_equal_approx(MapThings.mesh("counter").get_aabb().size.x, 2.0) or absf(MapThings.mesh("counter").get_aabb().size.x - 2.0) < 0.005, MapThings.mesh("counter").get_aabb())
	ok("7. …a campfire is a torch's, and looks the same put out", Things.lights({"things": [Things.make("campfire", Vector2(4, 4))]})[0].k == "torch" and Things.art(Things.make("campfire", Vector2(4, 4)).merged({"out": true})) == "campfire")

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
	await _many_tool(mv, net)
	await _size_tool(mv, net)
	mv.set_view_mode("orbit")
	await frames(4)
	var v3 = mv._view3d
	ok("9. in 3D: a model each for the DM", v3._things_root.get_child_count() == 3, v3._things_root.get_child_count())
	var fire: Node3D = v3._things_root.get_child(0)
	ok("9. …where it stands", fire.position == Vector3(5.5, 0, 5.5) and is_equal_approx(v3._things_root.get_child(1).rotation.y, -PI / 2.0), fire.position)
	ok("9. …the fire with its flame and its light, in the lights' budget", fire.has_node("Fire") and fire.has_node("TorchOmni") and v3._torch_omni_entries.size() == 1, v3._torch_omni_entries)
	await _tool_3d(mv, v3)
	await _size_3d(mv, v3)
	await _bar_and_pad(mv)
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

# The finger along these points (squares). down: false: it's on the map already.
func _way(mv, pts: Array, up := true, down := true) -> void:
	var last: Vector2 = mv._sq_px(pts[0])
	if down:
		mv._down(last)
	for q in pts.slice(1):
		var p: Vector2 = mv._sq_px(q)
		for i in range(1, 5):
			var to := last.lerp(p, i / 4.0)
			mv._move(to, to - last)
			last = to
	if up:
		mv._up(last)
	await frames(2)

func _round(o: Vector2, r: Vector2) -> Array:
	return range(0, 24).map(func(i): return o + Vector2(cos(TAU * i / 24.0), sin(TAU * i / 24.0)) * r)

# Paint, Fill an area, several kinds and Clear (ui/map_many.gd; the user's pick, A, C and D together, 2026-12-27).
func _many_tool(mv, net) -> void:
	var rec: Dictionary = mv.current()
	var was: Array = Things.of(rec).duplicate(true)
	var base := was.size()
	load("res://ui/dm_strip.gd").toggle(mv)
	await frames(2)
	var st = mv.walls_edit
	var hit := func(nm: String):
		var c = st._fog_bar.find_child(nm, true, false)
		if c == null:
			ok("11. no button " + nm, false)
			return
		_press(c)
		await frames(2)
	st.pick("things")
	await frames(2)
	st.many._rng.seed = 11  # the same trees every run: one planted right on an area's edge failed it now and then
	ok("11. One to begin with: no Thin or Thick, no area to draw", st.many.how == "one" and st._fog_bar.find_child("Much_thin", true, false) == null and st._fog_bar.find_child("FillArea_loop", true, false) == null and not st.drags())
	await hit.call("How_paint")
	await hit.call("Piece_fir")
	ok("11. Paint, a fir picked: a finger's drag draws", st.many.kinds == ["fir"] and st.drags() and st._fog_bar.find_child("Much_thin", true, false) != null, st.many.kinds)
	await hit.call("Much_thick")
	var undos: int = st._undo.size()
	net.peers[99].out.clear()
	await _way(mv, [Vector2(1.5, 10), Vector2(9, 10), Vector2(17, 10)], false)
	var mid := Things.of(rec).size()
	ok("11. …they're there behind the finger, before it's up; the table hears nothing yet", mid > base + 5 and _last(net.peers[99].out) == null, mid - base)
	mv._up(mv._sq_px(Vector2(17, 10)))
	await frames(2)
	var new := Things.of(rec).slice(base)
	ok("11. …firs, all along the way", new.all(func(x): return x.k == "fir") and new.any(func(x): return x.at[0] < 4) and new.any(func(x): return x.at[0] > 14) and new.all(func(x): return absf(x.at[1] - 10) <= 1.2), new.map(func(x): return x.at))
	ok("11. …none over another by half", new.all(func(x): return new.all(func(o): return is_same(o, x) or Things.at_of(o).distance_to(Things.at_of(x)) >= 1.49)))
	ok("11. …the table hears it once, with all of them", _last(net.peers[99].out) != null and JSON.stringify(_last(net.peers[99].out)).contains(str(new.back().id)))
	ok("11. …the stroke is one step for Undo", st._undo.size() == undos + 1, st._undo.size() - undos)
	st.undo()
	ok("11. one Undo: the whole stroke gone", Things.of(rec).size() == base, Things.of(rec).size() - base)
	await _way(mv, [Vector2(8.5, 3.5), Vector2(8.5, 6.5)])
	ok("11. a stroke that starts on a piece paints, and leaves the piece where it was", _at(mv, "chest") == [8.5, 3.5, 90] and Furnish.of(mv) == null, _at(mv, "chest"))
	ok("11. …and nothing over the chest, the token or a wall", Things.of(rec).slice(base).all(func(x): return not Rect2(Things.at_of(x) - Vector2.ONE, Vector2(2, 2)).grow(-0.01).intersects(Rect2(8, 3, 1, 1)) and x.at[0] < 9.6))
	while Things.of(rec).size() > base:
		st.undo()
	# A second finger comes in the middle of a stroke: the map moves, what's painted stays, one Undo takes it.
	await _way(mv, [Vector2(1.5, 10), Vector2(9, 10)], false)
	st.cancel()
	await frames(2)
	ok("11. a second finger mid-stroke: what's painted stays, in one Undo", Things.of(rec).size() > base and not st.many.painting)
	st.undo()
	ok("11. …back", Things.of(rec).size() == base)
	mv._drag_token = -1
	# The map comes anew from the table in the middle of a stroke (this DM isn't the host): the stroke so far stays.
	net.peers[99].out.clear()
	await _way(mv, [Vector2(1.5, 10), Vector2(9, 10)], false)
	var some := Things.of(rec).slice(base).map(func(x): return x.id)
	rec["things"] = Things.clean(was)
	await _way(mv, [Vector2(9, 10), Vector2(17, 10)], false, false)
	rec["things"] = Things.clean(was)
	mv._up(mv._sq_px(Vector2(17, 10)))
	await frames(2)
	new = Things.of(rec).slice(base)
	ok("11. the map sent anew mid-stroke: the stroke's all there, once each", some.size() > 3 and new.size() > some.size() and some.all(func(id): return new.filter(func(x): return x.id == id).size() == 1), [some.size(), new.size()])
	ok("11. …the table hears of all of it", _last(net.peers[99].out) != null and new.all(func(x): return JSON.stringify(_last(net.peers[99].out)).contains(str(x.id))))
	await hit.call("Much_none")
	await _way(mv, [Vector2(1.5, 10), Vector2(9, 10)], false)
	rec["things"] = Things.clean(was + new)
	mv._up(mv._sq_px(Vector2(9, 10)))
	await frames(2)
	# (One painted a square off the finger's way is out of Clear's reach: by chance, now and then.)
	ok("11. …Clear too: what it took away stays away", Things.of(rec).size() < base + new.size() and Things.of(rec).slice(base).all(func(x): return x.at[0] > 8 or absf(x.at[1] - 10.0) > st.many.reach()), Things.of(rec).slice(base).map(func(x): return x.at))
	st.undo()
	st.undo()
	ok("11. …two Undos: as before", Things.of(rec) == was, Things.of(rec).size() - base)
	await hit.call("Much_thick")
	mv._drag_token = -1
	# A creature the DM hid: a tree goes there as anywhere, or the clearing would show it.
	rec.tokens.append({"id": "amb", "name": "Ambusher", "art": "goblin", "c": 12, "r": 9, "hide": true})
	var kept_off: Array = st.many.taken()
	rec.tokens[-1].erase("hide")
	ok("11. no room is kept for a hidden creature", kept_off.size() == st.many.taken().size() - 1 and not kept_off.has(Rect2(12, 9, 1, 1)), kept_off)
	rec.tokens.pop_back()
	# Furniture painted: on the squares, side by side when Thick.
	await hit.call("Piece_barrel")
	ok("11. a barrel ticked after a fir: alone, trees and furniture don't mix", st.many.kinds == ["barrel"], st.many.kinds)
	await _way(mv, [Vector2(1.5, 10.5), Vector2(8.5, 10.5)])
	ok("11. …painted Thick: one on each square of the way", Things.of(rec).slice(base).map(func(x): return x.at) == range(1, 9).map(func(c): return [c + 0.5, 10.5]), Things.of(rec).slice(base).map(func(x): return x.at))
	await hit.call("Much_none")
	await _way(mv, [Vector2(1.5, 10.5), Vector2(4.5, 10.5)])
	rec.things.append(_thing("mine", "chest", 6.5, 10.5))
	await _way(mv, [Vector2(5.8, 10.5), Vector2(6.6, 10.5)])
	ok("11. Clear, the barrel ticked: a chest under the finger stays", Things.of(rec).any(func(x): return x.id == "mine") and not Things.of(rec).slice(base).any(func(x): return x.k == "barrel" and x.at[0] == 6.5), Things.of(rec).slice(base).map(func(x): return [x.k, x.at]))
	st.undo()
	rec.things = Things.of(rec).filter(func(x): return x.id != "mine")
	ok("11. Clear, painted: those under the finger go", Things.of(rec).slice(base).map(func(x): return x.at[0]) == [5.5, 6.5, 7.5, 8.5], Things.of(rec).size() - base)
	st.undo()
	ok("11. …Undo: back", Things.of(rec).size() == base + 8)
	st.undo()
	await hit.call("Much_thick")
	await hit.call("Piece_cart")
	await _way(mv, [Vector2(1.5, 10.5), Vector2(18.5, 10.5)])
	await _way(mv, [Vector2(18.5, 10.5), Vector2(1.5, 10.5)])
	var mix := Things.of(rec).slice(base).map(func(x): return x.k)
	ok("11. a barrel and a cart painted: some of each", mix.count("barrel") > 1 and mix.count("cart") > 1, mix)
	while Things.of(rec).size() > base:
		st.undo()
	await hit.call("Piece_cart")
	# The no-go brush, with the map sent anew in the middle of it.
	st.pick("nogo")
	await _way(mv, [Vector2(3.5, 10.5), Vector2(6.5, 10.5)], false)
	rec["nogo"] = []
	await _way(mv, [Vector2(6.5, 10.5), Vector2(8.5, 10.5)], false, false)
	rec["nogo"] = []
	mv._up(mv._sq_px(Vector2(8.5, 10.5)))
	await frames(2)
	ok("11. the no-go brush, the map sent anew: all of the stroke", range(3, 9).all(func(c): return rec.nogo.has([c, 10])), rec.nogo)
	st.undo()
	ok("11. …Undo", rec.nogo.is_empty(), rec.nogo)
	st.pick("things")
	await frames(2)
	# Fill: a loop drawn round the area by finger, trees and bushes mixed.
	await hit.call("Much_thick")
	await hit.call("Piece_tree")
	await hit.call("Piece_bush")
	await hit.call("How_fill")
	ok("11. Fill: the tree and the bush ticked both, and the loop to draw with", st.many.kinds == ["tree", "bush"] and st.area_way() == "loop" and st._fog_bar.find_child("FillArea_shape", true, false) != null, [st.many.kinds, st.area_way()])
	undos = st._undo.size()
	await _way(mv, _round(Vector2(14, 5), Vector2(3.4, 2.8)))
	new = Things.of(rec).slice(base)
	var in_it := func(x): return ((Things.at_of(x) - Vector2(14, 5)) / Vector2(3.45, 2.85)).length() <= 1.0
	ok("11. …it fills the loop, both kinds, one Undo", new.size() > 4 and new.all(in_it) and new.any(func(x): return x.k == "tree") and new.any(func(x): return x.k == "bush") and st._undo.size() == undos + 1, new.map(func(x): return [x.k, x.at]))
	ok("11. …none over the bed in there", new.all(func(x): return not Rect2(Things.at_of(x) - Things.size_of(x.k) / 2.0, Things.size_of(x.k)).grow(-0.01).intersects(Rect2(14, 4, 1, 2))), [was, new.map(func(x): return [x.k, x.at])])
	var card = st.many.find_child("FillCard", true, false)
	ok("11. …its card: Again, Thinner, Thicker, Undo", card != null and ["Again", "Thinner", "Thicker", "Undo"].all(func(w): return card.find_child("Fill_" + w, true, false) != null))
	var ids := new.map(func(x): return x.id)
	# Two fingers to look at it: the first one lands, moves a little, the second comes. The card stays.
	await _way(mv, [Vector2(5, 10), Vector2(6, 10)], false)
	var faint: float = card.modulate.a
	st.cancel()
	await frames(2)
	ok("11. …two fingers move the map: the card's still there, faint while a finger draws", st.many.mine() and st.many.find_child("FillCard", true, false) == card and faint < 0.5 and card.modulate.a == 1.0, [faint, card.modulate.a])
	mv._drag_token = -1
	_press(card.find_child("Fill_Again", true, false))
	await frames(2)
	new = Things.of(rec).slice(base)
	ok("11. Again: others in their place, still one Undo", new.size() > 4 and new.all(func(x): return not ids.has(x.id)) and st._undo.size() == undos + 1 and new.all(in_it), new.size())
	var thick := new.size()
	for i in 2:
		_press(st.many.find_child("FillCard", true, false).find_child("Fill_Thinner", true, false))
		await frames(2)
	ok("11. Thinner, twice: fewer, and the bar says Thin", Things.of(rec).size() - base < thick and st.many.much == "thin", [Things.of(rec).size() - base, thick])
	_press(st.many.find_child("FillCard", true, false).find_child("Fill_Undo", true, false))
	await frames(2)
	ok("11. Undo on the card: the map as it was before the fill, the card gone", Things.of(rec) == was and st.many.find_child("FillCard", true, false) == null, Things.of(rec).size() - base)
	# The Fog tool's other ways, for furniture too.
	await hit.call("Much_thick")
	await hit.call("FillArea_box")
	await _way(mv, [Vector2(11, 3), Vector2(13.8, 7.4)])
	ok("11. Fill, a box dragged", Things.of(rec).size() > base and Things.of(rec).slice(base).all(func(x): return Rect2(11, 3, 3, 4).grow(0.011).has_point(Things.at_of(x))), Things.of(rec).slice(base))
	st._push()
	st.many.place()
	ok("11. something else done since: the card goes", st.many.last.is_empty())
	st.undo()
	st.undo()
	await hit.call("FillArea_shape")
	for q in [Vector2(11, 3), Vector2(14, 3), Vector2(11, 8)]:
		await _tap(mv, q)
	_press(st.find_child("CloseArea", true, false))
	await frames(2)
	ok("11. Fill, a shape tapped and closed: no walls, no fog", Things.of(rec).size() > base and Walls.of(rec).size() == 9 and Walls.fog_areas_of(rec).is_empty() and st.run.is_empty(), Things.of(rec).size() - base)
	var in_bed := func(r: Dictionary) -> bool: return Things.of(r).any(func(x): return x.id == was[2].id)
	await hit.call("Much_none")
	await hit.call("FillArea_round")
	var all_there := Things.of(rec).duplicate()
	await _way(mv, [Vector2(14, 5), Vector2(17.5, 5)])
	ok("11. Clear, a round area, the bed not ticked: it stays, the ticked ones go", in_bed.call(rec) and not Things.of(rec).any(func(x): return st.many.kinds.has(x.k) and Things.at_of(x).distance_to(Vector2(14, 5)) < 3.45), [st.many.kinds, Things.of(rec).map(func(x): return x.k)])
	st.undo()
	ok("11. …Undo: back", Things.of(rec) == all_there)
	await hit.call("ClearEvery")
	ok("11. …Everything: every picture ticked", st.many.ticked().size() == Things.ALL.size() and st.many.every)
	var there := Things.of(rec).duplicate()
	var in_ring := func(x): return Things.at_of(x).distance_to(Vector2(14, 5)) < 3.45
	await _way(mv, [Vector2(14, 5), Vector2(17.5, 5)])
	ok("11. Clear, a round area, Everything: all the furniture in it, the bed too, and no more", Things.of(rec).map(func(x): return x.id) == there.filter(func(x): return not in_ring.call(x)).map(func(x): return x.id) and in_ring.call(was[2]) and there.filter(in_ring).size() > 3, Things.of(rec).map(func(x): return x.at))
	st.undo()
	st.undo()
	ok("11. …two Undos: as at first", Things.of(rec) == was)
	# Clear ticks anything, a fire too; back to putting down, what goes together stays ticked.
	await hit.call("Much_none")
	if st.many.every:
		await hit.call("ClearEvery")
	await hit.call("Piece_tree")
	st.many.kinds = ["tree"]
	await hit.call("Piece_campfire")
	await hit.call("Piece_chest")
	ok("11. Clear: a tree, a fire and a chest ticked together", st.many.kinds == ["tree", "campfire", "chest"] and st.many.how == "fill", [st.many.kinds, st.many.how])
	await hit.call("Much_thick")
	ok("11. …back to Thick: only the tree", st.many.kinds == ["tree"], st.many.kinds)
	# The Light tool on a fire put down: out, and lit again; no torch beside it (the user looked for it there, 2026-12-27).
	st.pick("light")
	await frames(2)
	await _tap(mv, Vector2(5.5, 5.5))
	ok("11. the Light tool, a tap on the campfire: it's out, and no torch is put there", rec.things[0].get("out") == true and Walls.lights_of(rec).is_empty(), [rec.things[0], Walls.lights_of(rec)])
	await _tap(mv, Vector2(5.5, 5.5))
	ok("11. …again: it burns", Things.burns(rec.things[0]) and Walls.lights_of(rec).is_empty(), rec.things[0])
	st.undo()
	st.undo()
	ok("11. …two Undos: as at first", Things.of(rec) == was)
	st.pick("things")
	await frames(2)
	# Undo takes back its own step, and nothing that happened since.
	var door: Dictionary = Walls.of(rec).filter(func(w): return w.k == "door")[0]
	await hit.call("Much_thick")
	st.many.area(PackedVector2Array([Vector2(11, 3), Vector2(14, 3), Vector2(14, 7), Vector2(11, 7)]))
	door["open"] = true  # a player's
	rec["seen"] = {"v": 1}
	_press(st.many.find_child("FillCard", true, false).find_child("Fill_Undo", true, false))
	await frames(2)
	ok("11. Undo of a fill: the door a player opened since stays open, what Explore lifted stays lifted", Things.of(rec) == was and Walls.of(rec).any(func(w): return w.k == "door" and w.open) and rec.get("seen") == {"v": 1}, [Walls.of(rec).filter(func(w): return w.k == "door"), rec.get("seen")])
	rec["rooms"] = [{"id": "r1", "pts": [[2, 2], [10, 2], [10, 8], [2, 8]], "shown": false}]
	st._push()
	Walls.of(rec).append({"k": "wall", "a": [4, 4], "b": [6, 4]})
	rec.rooms.append({"id": "r2", "pts": [[4, 4], [6, 4], [6, 6]], "shown": false})
	st._saved()
	Walls.of(rec).filter(func(w): return w.k == "door")[0]["open"] = false  # shut again, and locked
	Walls.of(rec).filter(func(w): return w.k == "door")[0]["locked"] = true
	rec.rooms[0]["shown"] = true  # and walked into
	rec["seen"] = {"v": 2}
	st.undo()
	door = Walls.of(rec).filter(func(w): return w.k == "door")[0]
	ok("11. …of a wall and its room: those go; the door as it is now, the room revealed since still is", Walls.of(rec).size() == 9 and rec.rooms.size() == 1 and rec.rooms[0].shown and door.open == false and door.get("locked") == true and rec.get("seen") == {"v": 2}, [rec.rooms, door, rec.get("seen")])
	st._push()
	door = Walls.of(rec).filter(func(w): return w.k == "door")[0]
	door["open"] = true
	st._saved()
	st.undo()
	ok("11. …but a step that opened a door itself is taken back", Walls.of(rec).filter(func(w): return w.k == "door")[0].open == false)
	Walls.of(rec).filter(func(w): return w.k == "door")[0].erase("locked")
	rec["rooms"] = []
	rec.erase("seen")
	# A phone, sideways and upright: the card is in the bar, whose rows fit beside the strip.
	var size_was: Vector2 = mv.size
	for sz in [Vector2(800, 370), Vector2(380, 750)]:
		mv.size = sz
		await frames(2)
		st.fill()
		await frames(2)
		await hit.call("Much_thick")
		var rows_fit: bool = st._fog_bar.get_rect().end.x <= st._strip.position.x + 1.0
		st.many.area(PackedVector2Array([Vector2(11, 3), Vector2(14, 3), Vector2(14, 7), Vector2(11, 7)]))
		await frames(2)
		ok("11. a phone, %d wide: the rows beside the strip, the card in them" % sz.x, rows_fit and st.many.find_child("FillCard", true, false) == null and st._fog_bar.find_child("Fill_Again", true, false) != null and st._fog_bar.get_rect().end.x <= st._strip.position.x + 1.0, [st._fog_bar.get_rect(), st._strip.position, rows_fit])
		var left := Node.get_orphan_node_ids().size()
		for x in st.many.rows(600.0, true):  # one row, the card's
			x.free()
		ok("11. …the card in one row: nothing left behind", Node.get_orphan_node_ids().size() == left, Node.get_orphan_node_ids().size() - left)
		await hit.call("Fill_Undo")
		left = Node.get_orphan_node_ids().size()
		for x in st.many.rows(600.0, true):
			x.free()
		ok("11. …the tool's own in one row: nothing left behind", Node.get_orphan_node_ids().size() == left, Node.get_orphan_node_ids().size() - left)
		ok("11. …Undo there: the rows are back", Things.of(rec) == was and st._fog_bar.find_child("How_fill", true, false) != null)
	mv.size = size_was
	await frames(2)
	await hit.call("Piece_campfire")
	ok("11. a fire: One again, for each lights the map", st.many.how == "one" and st.thing == "campfire" and not st.drags())
	mv.current()["things"] = was
	load("res://ui/dm_strip.gd").toggle(mv)
	await frames(2)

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
	ok("11. …a tap: its card, with Size, Turn, Copy and Remove", _card(mv) != null and _card(mv).find_children("Thing_*", "", true, false).map(func(c): return str(c.name)) == ["Thing_Smaller", "Thing_Bigger", "Thing_Turn", "Thing_Copy", "Thing_Remove"])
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
	ok("12. C: a square held has one row for all of it, Insert here", mv._pop_node.find_child("Menu_Inserthere", true, false) != null and mv._pop_node.find_child("Menu_Addatokenhere", true, false) == null and mv._pop_node.find_children("Piece_*", "", true, false).is_empty())
	ok("12. …no row for a piece when none is there", mv._pop_node.find_child("Menu_Thing", true, false) == null)
	_press(mv._pop_node.find_child("Menu_Inserthere", true, false))
	await frames(4)
	var tabs: Array = mv._pop_node.find_child("PickerTabs", true, false).get_children().map(func(c): return str(c.name))
	ok("12. …it opens the + Token window: Tokens, Encounters, Pieces", tabs == ["Tab_tokens", "Tab_encounters", "Tab_pieces"], tabs)
	var bits: Control = mv._pop_node.find_child("PiecesTab", true, false)
	ok("12. …the pieces only on their tab", bits != null and not bits.is_visible_in_tree())
	_press(mv._pop_node.find_child("Tab_pieces", true, false))
	await frames(4)
	var shown := func() -> Array: return bits.find_children("Piece_*", "PanelContainer", true, false).filter(func(c): return c.is_visible_in_tree()).map(func(c): return str(c.name).trim_prefix("Piece_"))
	ok("12. …every piece there, once, with its name", shown.call().size() == Things.ALL.size() and bits.find_children("*", "Label", true, false).any(func(l): return l.text == "Suit of armor"), shown.call().size())
	ok("12. …and no monster, search or ••• of the tokens'", not mv._pop_node.find_child("KindChips", true, false).visible and not mv._pop_node.find_child("YearSwitch", true, false).is_visible_in_tree() and not mv._pop_node.find_child("PickerMore", true, false).visible)
	_press(bits.find_child("Group_Winter", true, false))
	await frames(2)
	ok("12. …a group's chip leaves its own", shown.call() == ["snowman", "sled"], shown.call())
	bits._find.text = "barr"
	bits.fill()
	await frames(2)
	ok("12. …a search in the wrong group says so", shown.call().is_empty() and bits.find_child("NoPiece", true, false) != null, shown.call())
	_press(bits.find_child("Group_All", true, false))
	await frames(2)
	ok("12. …and finds it in all of them", shown.call() == ["barrel"], shown.call())
	bits._find.text = ""
	bits.fill()
	await frames(2)
	_press(bits.find_child("Piece_crate", true, false))
	await frames(2)
	var crate: Dictionary = Things.of(rec).back()
	ok("12. …the one tapped goes on that square, with its card", crate.k == "crate" and crate.at == [6.5, 6.5] and _card(mv) != null, crate)
	Menu.open(mv, mv._sq_px(Vector2(6.4, 6.3)))
	await frames(2)
	ok("12. …held on a piece: a row to its card", mv._pop_node.find_child("Menu_Thing", true, false) != null)
	ok("12. …nothing to put out on a crate", mv._pop_node.find_child("Menu_Fire", true, false) == null)
	mv._close_pop()
	var said := []
	for i in 2:
		Menu.open(mv, mv._sq_px(Vector2(5.5, 5.5)))
		await frames(2)
		said.append_array(mv._pop_node.find_child("Menu_Fire", true, false).find_children("*", "Label", true, false).map(func(l): return l.text).slice(0, 1) if mv._pop_node.find_child("Menu_Fire", true, false) != null else ["none"])
		if said.back() != "none":
			_press(mv._pop_node.find_child("Menu_Fire", true, false))
		await frames(2)
		said.append(Things.burns(rec.things[0]))
		mv._close_pop()
	ok("12. a campfire held: put out from the menu, and lit again", said == ["Put out the campfire", false, "Light the campfire", true], said)
	Menu.open(mv, mv._sq_px(Vector2(10, 5)))
	await frames(2)
	ok("12. …on a door's own menu too", mv._pop_node.find_child("Menu_Inserthere", true, false) != null)
	mv._close_pop()
	Furnish.close(mv)
	# The bar's + Token: the same window, still on Pieces; the middle of the screen.
	await mv._add_token()
	await frames(4)
	ok("12. + Token opens on the tab used last", bits.is_visible_in_tree() and mv._place_at == null)
	var centre: Vector2 = mv.squares_at(mv.size / 2.0)
	var n_was: int = Things.of(rec).size()
	_press(bits.find_child("Piece_barrel", true, false))
	await frames(2)
	var brl: Dictionary = Things.of(rec).back()
	ok("12. …a piece from there goes in the middle of the screen, with its card", Things.of(rec).size() == n_was + 1 and brl.k == "barrel" and Things.at_of(brl).distance_to(centre) < 1.5 and _card(mv) != null, [brl, centre])
	Furnish.do_remove(mv, str(brl.id))
	Furnish.close(mv)
	# An encounter with no place yet, tapped from Insert here: it waits where the square was held.
	var Prep = load("res://core/map_prep.gd")
	var enc_was = rec.get("encounters")
	var en: Dictionary = Prep.new_encounter(rec)
	en.who = [{"key": "goblin", "ed": "2014", "n": 4}]
	Prep.put_encounter(rec, en)
	var held := Vector2i(6, 6)
	await mv.add_token_at(held)
	var pl = load("res://ui/enc_place.gd").start(mv, str(en.id))
	await frames(2)
	var cr: Vector2i = pl._cols_rows(rec)
	ok("12. an encounter from Insert here waits round the square held", pl != null and Prep.squares(rec, pl.e, cr.x, cr.y).has(held) and Prep.squares(rec, pl.e, cr.x, cr.y).size() >= 4 and mv._place_at == null, pl.e)
	pl._finish()
	await frames(2)
	pl = load("res://ui/enc_place.gd").start(mv, str(en.id))
	ok("12. …only then: opened another way it has no place, as before", str(pl.e.room) == "" and (pl.e.box as Array).is_empty(), pl.e)
	pl.e.box = [1, 1, 2, 2]
	pl._save()
	pl._finish()
	await frames(2)
	await mv.add_token_at(held)
	pl = load("res://ui/enc_place.gd").start(mv, str(en.id))
	ok("12. …and one that has a place keeps it", pl.e.box == [1, 1, 2, 2] and str(pl.e.room) == "", pl.e)
	pl._finish()
	await frames(2)
	if enc_was == null:
		rec.erase("encounters")
	else:
		rec["encounters"] = enc_was
	Furnish.close(mv)

	# A player: they only see it.
	mv.ch["kind"] = ""
	net.role = ""
	await _tap(mv, Vector2(8.5, 3.5))
	ok("13. a player's tap on a piece does nothing", Furnish.of(mv) == null)
	Menu.open(mv, mv._sq_px(Vector2(6.4, 5.3)))
	await frames(2)
	ok("13. …and their menu has no Insert here", mv._pop_node.find_child("Menu_Inserthere", true, false) == null and mv._pop_node.find_child("Menu_Thing", true, false) == null)
	mv._close_pop()
	mv.ch["kind"] = "dm"
	net.role = "host"
	mv._sel = -1
	rec.things = was
	mv._canvas.queue_redraw()
	await frames(2)

# − and + on a piece's card.
func _size_tool(mv, net) -> void:
	var rec: Dictionary = mv.current()
	var was: Array = Things.of(rec).duplicate(true)
	var Strip = load("res://ui/dm_strip.gd")
	Strip._pref_set("dm_snap", "1")
	await _tap(mv, Vector2(14.5, 5))
	var size_now := func() -> String: return str(_card(mv).find_child("ThingSize", true, false).text)
	ok("19. a piece's card says its size", size_now.call() == "100%", size_now.call())
	net.peers[99].out.clear()
	var at0: Vector2 = _card(mv).position
	_press(_card(mv).find_child("Thing_Bigger", true, false))
	await frames(2)
	ok("19. +: a size up, round its middle, and the card says so", Things.big(Furnish._find(mv, "bed")) == 1.25 and _at(mv, "bed") == [14.5, 5.0, 0] and size_now.call() == "125%", [_at(mv, "bed"), size_now.call()])
	var sent = _last(net.peers[99].out)
	ok("19. …the table is told", sent is Dictionary and Things.clean(sent.get("things")).any(func(x): return x.id == "bed" and Things.big(x) == 1.25), sent)
	for i in 4:
		_press(_card(mv).find_child("Thing_Bigger", true, false))
		await frames(2)
	ok("19. …on to three times", Things.big(Furnish._find(mv, "bed")) == 3.0 and size_now.call() == "300%", size_now.call())
	ok("19. …− and + stay where they were under the finger", _card(mv).position == at0, [_card(mv).position, at0])
	ok("19. …all of it on the map, and its knob over its head", Rect2(0, 0, 20, 12).encloses(Rect2(Things.at_of(Furnish._find(mv, "bed")) - Vector2(1.5, 3), Vector2(3, 6))) and Furnish.of(mv)._knob().y < mv._sq_px(Things.at_of(Furnish._find(mv, "bed")) - Vector2(0, 3)).y, _at(mv, "bed"))
	for i in 4:
		_press(_card(mv).find_child("Thing_Bigger", true, false))
		await frames(2)
	ok("19. …and to six (a world tree), no further, still on the map", Things.big(Furnish._find(mv, "bed")) == 6.0 and size_now.call() == "600%" and Rect2(0, 0, 20, 12).encloses(Rect2(Things.at_of(Furnish._find(mv, "bed")) - Vector2(3, 6), Vector2(6, 12))), [size_now.call(), _at(mv, "bed")])
	for i in 8:
		_press(_card(mv).find_child("Thing_Smaller", true, false))
		await frames(2)
	ok("19. …− back to its own size: where it was, and nothing left of it", _at(mv, "bed") == [14.5, 5.0, 0] and not Furnish._find(mv, "bed").has("scale"), Furnish._find(mv, "bed"))
	mv._off += Vector2(30, 0)
	Furnish.place(mv)
	ok("19. …the map moved: the card goes with its piece", absf(_card(mv).position.x - at0.x) > 1.0, [_card(mv).position, at0])
	mv._off -= Vector2(30, 0)

	# One laid between the squares (snap was off): it grows right there.
	Furnish._find(mv, "bed")["at"] = [14.7, 5.2]
	Furnish.select(mv, "bed")
	Furnish.do_size(mv, "bed", 1)
	ok("19. one between the squares grows where it is", Things.at_of(Furnish._find(mv, "bed")).is_equal_approx(Vector2(14.7, 5.2)) and Things.big(Furnish._find(mv, "bed")) == 1.25, _at(mv, "bed"))
	Furnish.do_copy(mv, "bed")
	ok("19. a copy is as big", Things.of(rec).back().k == "bed" and Things.big(Things.of(rec).back()) == 1.25, Things.of(rec).back())
	Furnish.do_remove(mv, str(Things.of(rec).back().id))
	Strip.toggle(mv)
	await frames(2)
	mv.walls_edit.pick("things")
	await frames(2)
	Furnish.select(mv, "bed")
	Furnish.do_size(mv, "bed", 1)
	mv.walls_edit.undo()
	ok("19. with the tool out: Undo takes one step back", Things.big(Furnish._find(mv, "bed")) == 1.25, Furnish._find(mv, "bed"))
	Strip.toggle(mv)
	Furnish.close(mv)
	rec.things = was
	mv._canvas.queue_redraw()
	await frames(2)

func _size_3d(mv, v3) -> void:
	var fire: Dictionary = mv.current()["things"][0]
	var reach: float = v3._things_root.get_child(0).get_node("TorchOmni").omni_range
	fire["scale"] = 2.0
	mv.current()["things"].append(_thing("tree", "tree", 5, 9).merged({"scale": 2.0}))
	v3.mark_dirty()
	await frames(3)
	var big: Node3D = v3._things_root.get_children().filter(func(n): return n is MeshInstance3D and n.position == Vector3(5, 0, 9))[0]
	var n: Node3D = v3._things_root.get_child(0)
	ok("20. in 3D: twice as big", big.scale.is_equal_approx(Vector3.ONE * 2) and n.scale.is_equal_approx(Vector3.ONE * 2), [big.scale, n.scale])
	var omni: OmniLight3D = n.get_node("TorchOmni")
	ok("20. …a big fire lights as far as a small one", omni.omni_range == reach and omni.global_basis.get_scale().is_equal_approx(Vector3.ONE) and Things.lights(mv.current()) == [{"at": fire.at, "k": Things.FIRE}], [omni.omni_range, omni.global_basis.get_scale()])
	mv.current()["things"].append(_thing("stand", "candles", 9.5, 9.5))
	v3.mark_dirty()
	await frames(3)
	var stand: Node3D = v3._things_root.get_children().filter(func(m): return m is MeshInstance3D and m.position == Vector3(9.5, 0, 9.5))[0]
	ok("20. …a candle stand has its own flames, and a small light", stand.find_child("Fire", true, false) == null and v3._things_root.get_child(0).find_child("Fire", true, false) != null and stand.get_node("TorchOmni").omni_range < reach, stand.get_children())
	mv.current()["things"].pop_back()
	v3.mark_dirty()
	await frames(3)
	var high: float = MapThings.top(mv.current()["things"].back())
	var tip: Vector2 = v3.world_to_screen(Vector3(5, high - 0.3, 9))
	ok("20. …a tap on a big tree's top is that tree", high > 3.0 and v3.pick_thing_at(tip) == 3, [high, v3.pick_thing_at(tip)])
	Furnish.select(mv, "tree")
	await frames(3)
	var ring: Node3D = v3._things_root.find_child("Ring", true, false) if v3._things_root.find_child("Ring", true, false) != null else v3._things_root.find_children("Ring", "", true, false)[0]
	ok("20. …its ring goes round all of it", ring.global_basis.get_scale().is_equal_approx(Vector3.ONE) and is_equal_approx((ring as MeshInstance3D).mesh.inner_radius, Vector2(4, 4).length() / 2.0), ring.global_basis.get_scale())
	Furnish.close(mv)
	fire.erase("scale")
	var alike := range(200).map(func(i): return "w%d" % i).filter(func(id): return Things.art(_thing(id, "tree", 0, 0)) == "tree")
	mv.current()["things"].resize(3)
	mv.current()["things"].append_array([_thing(alike[0], "tree", 2, 9), _thing(alike[1], "tree", 5, 9).merged({"scale": 1.5})])
	v3.mark_dirty()
	await frames(3)
	var wood: Array = v3._things_root.get_children().filter(func(c): return c is MultiMeshInstance3D)
	ok("20. …drawn as one with the others of its kind, at its own size", wood.size() == 1 and wood[0].multimesh.instance_count == 2 and mv.current()["things"].slice(3).map(func(x): return snappedf(MapThings.stands(x).basis.get_scale().x, 0.01)) == [1.0, 1.5], wood.size())
	mv.current()["things"].resize(3)
	v3.mark_dirty()
	await frames(3)

# The tool's bar keeps clear of the 3D view's own buttons: on Christmas it lay on "2D" (the user's screen, 2026-12-27).
func _bar_and_pad(mv) -> void:
	var open := is_instance_valid(mv.walls_edit)
	if not open:
		load("res://ui/dm_strip.gd").toggle(mv)
		await frames(3)
	var st = mv.walls_edit
	var size0: Vector2 = mv.size
	var was: String = st.tool
	if was != "things":
		st.pick("things")
		await frames(2)
	st.many.set_how("fill")  # (which goes to 2D)
	mv.set_view_mode("orbit")  # and back, to look at the wood
	await frames(4)
	for wh in [Vector2(1600, 980), Vector2(1280, 800), Vector2(420, 900)]:
		mv.size = wh
		await frames(4)
		st._place()
		mv._view3d._place_overlays()
		await frames(3)
		var bar := Rect2(st._fog_bar.position, st._fog_bar.size)
		var pad: Rect2 = mv.cam_pad_rect()
		ok("17. %d × %d in 3D: the furniture bar isn't on the view's buttons" % [wh.x, wh.y], pad.size.x > 0 and not bar.intersects(pad) and bar.position.y >= 0 and bar.end.y <= wh.y, [bar, pad])
	mv.size = size0
	st.many.set_how("one")
	if was != "things":
		st.pick("things")  # (off again)
	if not open:
		load("res://ui/dm_strip.gd").toggle(mv)
	mv.set_view_mode("orbit")
	await frames(3)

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
	var window := func() -> Array:
		var m: ShaderMaterial = MapThings.material("clear", true)
		var f = m.get_shader_parameter("figures")
		return [m.get_shader_parameter("figure_count"), f[0] if f != null and f.size() else null]
	var eri_at: Vector3 = v3._token_nodes.values().filter(func(e): return int(e.idx) == 0)[0].root.position
	ok("16. …only round the token: the rest of the tree stays solid", window.call()[0] == 1 and Vector2(window.call()[1].x, window.call()[1].z).is_equal_approx(Vector2(eri_at.x, eri_at.z)) and window.call()[1].w < 1.0, window.call())
	mv.current()["things"][3]["scale"] = 6.0
	v3.mark_dirty()
	await frames(3)
	ok("16. …of a world tree too: a window as small", v3._thin.has("near") and window.call()[0] == 1 and window.call()[1].w < 1.0, [v3._thin, window.call()])
	mv.current()["things"][3].erase("scale")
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
