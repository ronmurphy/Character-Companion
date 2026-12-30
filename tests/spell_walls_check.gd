# The wall spells on the map (core/spell_walls.gd, ui/wall_place.gd): their squares, what stops a walk and what only warns,
# when each is over, drawing one, and the 3D wall. Through tests/all.sh (spell_walls). -- OUT_DIR
extends "res://tests/monster_zones_check.gd"

const Lying := preload("res://core/lying.gd")
const SW := preload("res://core/spell_walls.gd")
const Footing := preload("res://core/footing.gd")

func _sq(list: Array) -> Array:
	return list.map(func(q): return Vector2i(q[0], q[1]))

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var pic := out.path_join("floor.png")
	Image.create(640, 640, false, Image.FORMAT_RGB8).save_png(pic)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var toks := [{"id": "p1", "name": "Eri", "owner": "d1", "c": 2, "r": 8}, {"id": "p2", "name": "Holt", "me": true, "c": 2, "r": 5}, {"id": "o1", "name": "Orc", "art": "orc", "c": 9, "r": 7, "hp": 15, "hp_max": 15}]
	var rec := {"map": pic, "table": true, "grid": {"across": 20, "down": 20, "x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "feet": 5}, "walls": [], "tokens": toks}
	net.ch = {"id": "holt", "identity": {"name": "Holt"}, "state": {}, "maps": [rec]}
	net.shared_file = pic.get_file()
	net.role = "host"
	net.dm = "d9"
	rec = net.host_rec()
	# The squares.
	ok("a straight row", SW.row(Vector2i(2, 2), Vector2i(5, 2)) == _sq([[2, 2], [3, 2], [4, 2], [5, 2]]))
	var slant := SW.row(Vector2i(0, 0), Vector2i(4, 3))
	ok("a slanting one has no gap to slip through", range(1, slant.size()).all(func(i): return absi(slant[i].x - slant[i - 1].x) + absi(slant[i].y - slant[i - 1].y) == 1) and slant[-1] == Vector2i(4, 3), slant)
	var long := SW.path([Vector2i(0, 0), Vector2i(19, 0)], 12)
	ok("no longer than the spell: 60 ft", long.used == 12 and long.sqs.size() == 12 and long.ends[-1] == Vector2i(11, 0), long)
	var bent := SW.path([Vector2i(0, 0), Vector2i(4, 0), Vector2i(4, 4)], 20)
	ok("round a corner", bent.used == 9 and bent.sqs.size() == 9, bent)
	var rg := SW.ring(Vector2(10, 10), 20, 5)
	ok("a ring 20 ft across: closed, and hollow", rg.size() > 6 and not rg.has(Vector2i(9, 9)) and not rg.has(Vector2i(10, 10)) and Walls.reach([], Vector2i(9, 9), 12, 20, 20, 1, {}, {"shut": _as_set(rg)}).keys().all(func(q): return Vector2(q).distance_to(Vector2(9.5, 9.5)) < 2.0), rg)
	# On the map.
	var fire: Dictionary = SW.line(net, "Wall of Fire", "Eri", SW.row(Vector2i(5, 0), Vector2i(5, 11)), true, "2024")
	fire.dev = "d1"
	net.log_put(fire)
	var z: Array = Lying.on(net, rec, net.table_tokens())
	ok("a Wall of Fire lies there: its 12 squares", z.size() == 1 and z[0].n == "Wall of Fire" and z[0].sqs.size() == 12 and z[0].wall and z[0].box == Rect2i(5, 0, 1, 12), z)
	ok("a cast nobody drew leaves nothing", Lying.stays(net, "Wall of Fire", true, "2024").is_empty() and not Lying.stays(net, "Web", true, "2024").is_empty())
	var w := SW.meets(net, rec, Vector2i(4, 5), Vector2i(5, 5))
	ok("into it: a warning, not a stop", w.get("solid", true) == false and str(w.say).begins_with("That's in Eri's Wall of Fire"), w)
	w = SW.meets(net, rec, Vector2i(2, 5), Vector2i(8, 5))
	ok("through it: a warning", w.get("solid", true) == false and "goes through" in str(w.say), w)
	ok("beside it, or round its end: none", SW.meets(net, rec, Vector2i(2, 5), Vector2i(4, 5)).is_empty() and SW.meets(net, rec, Vector2i(4, 12), Vector2i(7, 12)).is_empty())
	ok("out of it again: none", SW.meets(net, rec, Vector2i(5, 5), Vector2i(7, 5)).is_empty())
	ok("a teleport over it: none; into it: one", SW.meets(net, rec, Vector2i(2, 5), Vector2i(8, 5), 1, true).is_empty() and SW.meets(net, rec, Vector2i(2, 5), Vector2i(5, 5), 1, true).size() == 2)
	ok("fire is no rough ground and shuts nothing", SW.ground(net, rec) == {"shut": {}, "rough": {}})
	ok("a monster's own walk goes round it", SW.shuns(net, rec).size() == 12)
	# Its caster's next concentration, or its end, takes it away.
	net.log_put({"id": fire.id, "over": true})
	ok("over: gone", Lying.on(net, rec, []).is_empty() and SW.on(net, rec).is_empty())
	var stone: Dictionary = SW.line(net, "Wall of Stone", "Eri", SW.row(Vector2i(5, 0), Vector2i(5, 19)), true, "2014")
	stone.dev = "d1"
	net.log_put(stone)
	w = SW.meets(net, rec, Vector2i(2, 5), Vector2i(8, 5))
	ok("a Wall of Stone: in the way", w.get("solid", false) and str(w.say) == "Eri's Wall of Stone is in the way.", w)
	ok("…not of one who flies over", SW.meets(net, rec, Vector2i(2, 5), Vector2i(8, 5), 1, false, true).is_empty())
	var foot := Footing.of(net, rec, net.table_token("p2"), net.table_tokens())
	var can := Walls.reach([], Vector2i(2, 5), 6, 20, 20, 1, {}, foot)
	ok("nobody's lit squares go past it", foot.get("shut", {}).size() >= 20 and not can.has(Vector2i(5, 5)) and not can.has(Vector2i(6, 5)) and can.has(Vector2i(4, 5)), can.size())
	net.log_put({"id": stone.id, "over": true})
	var bb: Dictionary = SW.line(net, "Blade Barrier", "Orc", SW.row(Vector2i(4, 0), Vector2i(4, 19)), true, "2024", {"mon": "o1"})
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "o1", "map": net.shared_file, "list": [{"id": "o1", "dev": "", "name": "Orc", "init": 9, "conds": [], "mconc": "Blade Barrier"}, {"id": "p2", "dev": net.my_id(), "name": "Holt", "init": 5, "conds": []}]}
	bb.stays = Lying.stays(net, "Blade Barrier", true, "2024", true).merged({"mon": "o1"})
	net.log_put(bb)
	ok("a monster's Blade Barrier: rough ground", SW.ground(net, rec).rough.size() == 20 and SW.ground(net, rec).shut.is_empty(), SW.ground(net, rec))
	net.fight.list[0].erase("mconc")
	ok("…till the monster loses it", SW.on(net, rec).is_empty())
	net.fight = {}
	var hand: Dictionary = SW.line(net, "Wall of Ice", "The DM", SW.row(Vector2i(6, 6), Vector2i(8, 6)), false, "2024", {"hand": true})
	hand.at = float(hand.at) - 99999.0
	net.log_put(hand)
	ok("the DM's own stands till they take it off", SW.on(net, rec).size() == 1 and SW.meets(net, rec, Vector2i(7, 5), Vector2i(7, 6)).get("say") == "the Wall of Ice is in the way.", SW.meets(net, rec, Vector2i(7, 5), Vector2i(7, 6)))
	net.make_dm(net.device_id())
	net.veil_off(str(hand.id))
	net.dm = "d9"
	ok("…with a tap", SW.on(net, rec).is_empty())
	# Drawing one.
	var th = load("res://ui/themes.gd").get_theme("obsidian")
	var got := []
	(func(): got.append(await load("res://ui/wall_place.gd").ask(self, th, net.ch, "Wall of Fire", 120, net.table_token("p2")))).call()
	for i in 4:
		await process_frame
	var p = root.find_child("WallPlace", true, false)
	ok("the drawing screen", p != null)
	if p != null:
		p.tap(Vector2i(6, 2), Vector2(6.5, 2.5))
		ok("one tap: its first square", p.squares() == [Vector2i(6, 2)])
		p.tap(Vector2i(6, 6), Vector2(6.5, 6.5))
		ok("the second: all of it", p.squares().size() == 5 and p._pic.lit.size() == 5)
		p.tap(Vector2i(9, 9), Vector2(9.5, 9.5))
		ok("a third starts a Wall of Fire again", p.squares() == [Vector2i(9, 9)])
		p.ring = true
		p.tap(Vector2i(9, 9), Vector2(9.9, 9.9))
		ok("a ring round where one taps", p.squares().size() == rg.size() and p.squares().has(Vector2i(8, 9)), p.squares())
		p._finish({"wall": p.squares()})
		await process_frame
		ok("…and that's the answer", got.size() == 1 and got[0].wall.size() == rg.size())
	ok("who stands in one", SW.who(net, SW.row(Vector2i(2, 4), Vector2i(2, 9))) == ["p1", "p2"], SW.who(net, SW.row(Vector2i(2, 4), Vector2i(2, 9))))
	# The 3D wall.
	var V3 = load("res://ui/map_view_3d.gd")
	var me: ArrayMesh = V3._wall_mesh({"sqs": [Vector2i(3, 3), Vector2i(4, 3)], "ink": Color.ORANGE, "body": Color.RED, "solid": false})
	ok("stood up: six outer sides for two squares, none between them", me.surface_get_array_len(0) == 6 * 6, me.surface_get_array_len(0))
	net.role = ""
	if ran != 30:
		print("FAIL %d checks ran, not 30: one crashed on the way" % ran)
		failed += 1
	print("spell_walls: %d failed" % failed)
	quit(1 if failed else 0)

static func _as_set(list: Array) -> Dictionary:
	var out := {}
	for q in list:
		out[q] = true
	return out
