# The wall spells on the map (core/spell_walls.gd, ui/wall_place.gd): their squares, what stops a walk and what only warns,
# when each is over, drawing one, and the 3D wall. Through tests/all.sh (spell_walls). -- OUT_DIR
extends "res://tests/monster_zones_check.gd"

const Lying := preload("res://core/lying.gd")
const ALL_HERE := 74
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
	ok("a teleport over it: none; into it: one", SW.meets(net, rec, Vector2i(2, 5), Vector2i(8, 5), 1, true).is_empty() and SW.meets(net, rec, Vector2i(2, 5), Vector2i(5, 5), 1, true).get("solid", true) == false)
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
		# Force and Ice are "a flat surface", or a dome (the user, 2026-12-31): straight or a ring. Stone turns corners.
		for w2 in [["Wall of Force", false], ["Wall of Ice", false], ["Wall of Stone", true], ["Wind Wall", true]]:
			p.ring = false
			p.corners = []
			p.its = SW.kind(w2[0])
			for q in [Vector2i(2, 2), Vector2i(5, 2), Vector2i(5, 5)]:
				p.tap(q, Vector2(q) + Vector2(0.5, 0.5))
			ok("%s: %s" % [w2[0], "round a corner" if w2[1] else "straight, a third tap starts it again"], p.squares().size() == (7 if w2[1] else 1), p.squares())
		p.its = SW.kind("Wall of Force")
		ok("Wall of Force has its ring", int(p.its.ring) == 20 and int(SW.kind("Wall of Ice").ring) == 20)
		p.its = SW.kind("Wall of Fire")
		p.ring = true
		p._finish({"wall": p.squares()})
		await process_frame
		ok("…and that's the answer", got.size() == 1 and got[0].wall.size() == rg.size())
	ok("who stands in one", SW.who(net, SW.row(Vector2i(2, 4), Vector2i(2, 9))) == ["p1", "p2"], SW.who(net, SW.row(Vector2i(2, 4), Vector2i(2, 9))))
	self.net = net
	await _sees(rec)
	_in_it(rec)
	await _burns(rec)
	# The 3D wall.
	var V3 = load("res://ui/map_view_3d.gd")
	var me: ArrayMesh = V3._wall_mesh({"sqs": [Vector2i(3, 3), Vector2i(4, 3)], "ink": Color.ORANGE, "body": Color.RED, "solid": false})
	ok("stood up: six outer sides for two squares, none between them", me.surface_get_array_len(0) == 6 * 6, me.surface_get_array_len(0))
	net.role = ""
	if ran != ALL_HERE:
		print("FAIL %d checks ran, not %d: one crashed on the way" % [ran, ALL_HERE])
		failed += 1
	print("spell_walls: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- a look, a shot, a blast ----------

func _put_wall(n: String, sqs: Array, more := {}, does := {}) -> Dictionary:
	var e: Dictionary = SW.line(net, n, "The DM", sqs, false, "2024", {"hand": true}.merged(more, true), does)
	net.log_put(e)
	SW.lay(net)
	return e

func _gone(e: Dictionary) -> void:
	net.log_put({"id": e.id, "cleared": true})
	SW.lay(net)

func _sees(rec: Dictionary) -> void:
	var TP = load("res://ui/target_pick.gd")
	var a := {"id": "a", "c": 2, "r": 5}
	var b := {"id": "b", "c": 9, "r": 5}
	var way := func(how: String) -> bool: return not TP.walled(Walls.sight_walls(rec, how), a, b, true)
	SW.lay(net)
	ok("no wall: seen, shot at, in the blast", way.call("look") and way.call("aim") and way.call("burst"))
	var got := {}
	for n in SW.KINDS:
		var e := _put_wall(n, SW.row(Vector2i(5, 0), Vector2i(5, 19)))
		got[n] = [way.call("look"), way.call("aim"), way.call("burst")]
		_gone(e)
	ok("opaque ones hide, and stop a shot, but not a Fireball", ["Wall of Fire", "Wall of Thorns", "Prismatic Wall"].all(func(n): return got[n] == [false, false, true]), got)
	ok("stone stops all three", got["Wall of Stone"] == [false, false, false], got)
	ok("Force and Ice: seen through, not shot through", got["Wall of Force"] == [true, false, false] and got["Wall of Ice"] == [true, false, false], got)
	ok("blades and wind stop none", got["Blade Barrier"] == [true, true, true] and got["Wind Wall"] == [true, true, true], got)
	ok("gone: seen again", way.call("look") and way.call("aim") and Walls.spell_lines.is_empty())
	# In a corridor two squares wide: no gap at its ends; a diagonal one, and a ring, neither.
	var short := SW.lines_of(_as_set([Vector2i(5, 5), Vector2i(5, 6)]))
	ok("to its ends' outer edges", short.size() == 1 and short[0].a == [5.5, 5.0] and short[0].b == [5.5, 7.0], short)
	var slant := _put_wall("Wall of Fire", SW.row(Vector2i(2, 9), Vector2i(9, 2)))
	ok("a slanting one leaks nowhere", not Walls.sees(Walls.sight_walls(rec), Rect2i(4, 4, 1, 1), Rect2i(8, 8, 1, 1), true))
	_gone(slant)
	var rg := _put_wall("Wall of Fire", SW.ring(Vector2(10, 10), 20, 5))
	ok("nor a ring", not Walls.sees(Walls.sight_walls(rec), Rect2i(9, 9, 1, 1), Rect2i(16, 9, 1, 1), true) and Walls.sees(Walls.sight_walls(rec), Rect2i(9, 9, 1, 1), Rect2i(10, 10, 1, 1), true))
	_gone(rg)

	# Its own squares: the look stops in their middle, and they show all the same, from the side one stands on.
	var VL = load("res://ui/fx/veil_layer.gd")
	var q := {Vector2i(5, 5): true}
	ok("hidden behind it, but the wall itself shows", VL._mask(HalfSeen.new(), q, Rect2i(5, 5, 1, 1), true)[1] == 255 and VL._mask(HalfSeen.new(), q, Rect2i(5, 5, 1, 1))[1] == 0 and VL._mask(HalfSeen.new(), {Vector2i(6, 5): true}, Rect2i(6, 5, 1, 1), true)[1] == 0)

# Whoever stands in one is in it, not on one side of it (the review, 2026-12-30).
func _in_it(rec: Dictionary) -> void:
	var TP = load("res://ui/target_pick.gd")
	var Cover = load("res://core/cover.gd")
	var Shade = load("res://ui/fx/map_shade.gd")
	var had: Array = rec.tokens.duplicate(true)
	var orc := {"id": "o9", "name": "Orc", "art": "orc", "c": 5, "r": 5, "hp": 15, "hp_max": 15}
	var round_ := [[4, 5], [6, 5], [5, 4], [5, 6], [4, 4], [6, 4], [4, 6], [6, 6]]
	for n in ["Wall of Fire", "Wall of Thorns"]:
		for way in ["up", "along"]:
			var e := _put_wall(n, SW.row(Vector2i(5, 0), Vector2i(5, 11)) if way == "up" else SW.row(Vector2i(0, 5), Vector2i(11, 5)))
			var aim := Walls.sight_walls(rec, "aim")
			var bad := round_.filter(func(q):
				var me := {"id": "a", "c": q[0], "r": q[1]}
				return not TP.reaches(me, orc, 5, aim) or not TP.reaches(orc, me, 5, aim) or not Walls.in_reach(aim, Rect2i(q[0], q[1], 1, 1), Rect2i(5, 5, 1, 1), 1))
			ok("in a %s, %s: reached from all round, and reaching out" % [n, way], bad.is_empty(), bad)
			var sides := [[3, 5], [7, 5]] if way == "up" else [[5, 3], [5, 7]]
			ok("…shot at from both sides with no cover", sides.all(func(q): return Cover.between(rec, [], {"id": "a", "c": q[0], "r": q[1]}, orc).n == 0), sides.map(func(q): return Cover.between(rec, [], {"id": "a", "c": q[0], "r": q[1]}, orc)))
			_gone(e)
	var fire := _put_wall("Wall of Fire", SW.row(Vector2i(5, 0), Vector2i(5, 19)))
	ok("past them the wall stops a look as before", TP.walled(Walls.sight_walls(rec, "aim"), {"id": "a", "c": 3, "r": 5}, {"id": "b", "c": 7, "r": 5}, true))
	rec["light"] = "dim"
	var hid := func(me: Array, it: Array) -> bool:
		rec["tokens"] = [{"id": "p2", "name": "Holt", "me": true, "c": me[0], "r": me[1]}, orc.merged({"c": it[0], "r": it[1]}, true)]
		return Shade.hidden_ids(rec, false).has("o9")
	ok("a player sees one who stands in it, from both sides", [hid.call([2, 5], [5, 5]), hid.call([8, 5], [5, 5]), hid.call([8, 8], [5, 5])] == [false, false, false], [hid.call([2, 5], [5, 5]), hid.call([8, 5], [5, 5]), hid.call([8, 8], [5, 5])])
	ok("…and, standing in it, out of both; not through it", [hid.call([5, 5], [2, 5]), hid.call([5, 5], [8, 5]), hid.call([3, 5], [8, 5])] == [false, false, true], [hid.call([5, 5], [2, 5]), hid.call([5, 5], [8, 5]), hid.call([3, 5], [8, 5])])
	rec.erase("light")
	rec["tokens"] = had
	# A long reach stops at a solid one, as a player's does: a giant's, as somebody walks off on the other side.
	_gone(fire)
	var Opp = load("res://core/opp.gd")
	rec["tokens"] = [{"id": "p1", "name": "Eri", "owner": "d1", "c": 4, "r": 6}, {"id": "g1", "name": "Hill Giant", "art": "hill-giant", "c": 6, "r": 5, "hp": 105, "hp_max": 105}]
	var asks := func() -> bool: return not (Opp.leaving(net, rec, rec.tokens[0], Vector2i(4, 6), Vector2i(3, 6), {}).stop as Dictionary).is_empty()
	var free: bool = asks.call()
	var stone := _put_wall("Wall of Stone", SW.row(Vector2i(5, 0), Vector2i(5, 19)))
	ok("a giant's 10 ft reach: an opportunity attack, but not through a Wall of Stone", free and not asks.call(), [free, asks.call(), Opp.reach(net, rec.tokens[1], 5)])
	_gone(stone)
	rec["tokens"] = had
	fire = _put_wall("Wall of Fire", SW.row(Vector2i(5, 0), Vector2i(5, 19)))
	# The map sent again (a phone that woke): another record, that was drawn without them.
	var key := Walls.spell_key(rec).hash()
	ok("nothing new: no redraw", not SW.lay(net))
	var again: Dictionary = rec.duplicate(true)
	net.ch.maps = [again]
	ok("the map sent again: a redraw, with its lines", is_same(net.host_rec(), again) and SW.lay(net) and Walls.sight_walls(again).size() == Walls.of(again).size() + 1 and not SW.lay(net))
	net.ch.maps = [rec]
	SW.lay(net)
	_gone(fire)
	ok("the turn order's key goes by them", key != Walls.spell_key(rec).hash())

class HalfSeen extends RefCounted:
	var dm := false
	func _look_at(p: Vector2) -> int:
		return 0 if p.x < 5.45 else 4

# ---------- what it does ----------

func _burns(rec: Dictionary) -> void:
	var row := SW.row(Vector2i(5, 4), Vector2i(5, 9))
	var hot := SW.hot_of(row, row[0], row[-1], null, true, "Wall of Fire", 5)
	var other := SW.hot_of(row, row[0], row[-1], null, false, "Wall of Fire", 5)
	ok("its hot side: 10 ft of one side, not past its ends", hot.size() == 12 and other.size() == 12 and not hot.any(func(q): return q in other) and hot.all(func(q): return q.y >= 4 and q.y <= 9), [hot, other])
	var ring := SW.ring(Vector2(10, 10), 20, 5)
	var inner := SW.hot_of(ring, ring[0], ring[-1], Vector2(10, 10), false, "Wall of Fire", 5)
	var outer := SW.hot_of(ring, ring[0], ring[-1], Vector2(10, 10), true, "Wall of Fire", 5)
	ok("a ring's inside, or its outside", inner.has(Vector2i(9, 9)) and not outer.has(Vector2i(9, 9)) and outer.size() > ring.size(), [inner.size(), outer.size()])
	ok("only fire has one", SW.hot_of(row, row[0], row[-1], null, true, "Wall of Thorns", 5).is_empty())
	ok("its numbers, with a higher slot", SW.hurt("Wall of Fire", "2014", 15, 6).dice == "7d8" and SW.hurt("Wall of Thorns", "2024", 17, 6) == {"ab": "dex", "dc": 17, "half": true, "dice": "7d8", "type": "slashing"} and SW.hurt("Blade Barrier", "2024").type == "force" and SW.hurt("Wall of Stone", "2024").is_empty())
	# Thorns: 4 feet for each foot; rough ground still two.
	var th := _put_wall("Wall of Thorns", SW.row(Vector2i(5, 0), Vector2i(5, 19)), {}, {"h": SW.hurt("Wall of Thorns", "2024")})
	var foot := Footing.priced(Footing.of(net, rec, net.table_token("p2"), []), 1, 2)
	var w := Walls.walk([], Vector2i(4, 5), Vector2i(6, 5), 20, 20, 1, {}, foot)
	ok("into thorns and out: 4 squares of movement and 1", int(w.get("cost", 0)) == 5 and int(w.get("steps", 0)) == 2, w)
	ok("a square of rough ground is still 2", int(Walls.walk([], Vector2i(4, 5), Vector2i(5, 5), 20, 20, 1, {}, {"rough": {Vector2i(5, 5): true}, "a": 1, "b": 2}).cost) == 2)
	_gone(th)
	# No fight: a card with the two buttons, for whoever walked in.
	var WB = load("res://ui/wall_burn.gd")
	var fire := _put_wall("Wall of Fire", row, {}, {"h": SW.hurt("Wall of Fire", "2024"), "hot": hot})
	var mine: Dictionary = net.table_token("p2")
	var at := [mine.c, mine.r]
	mine.c = 5
	mine.r = 6
	mine["me"] = true
	var x: Dictionary = WB.row(net, str(fire.id), "p2")
	ok("a player's own, with no fight: 5d8 fire, no save", x.get("kind") == "harm" and x.get("bare") == true and x.h.dice == "5d8" and x.h.ab == "", x)
	WB.go(self, load("res://ui/themes.gd").get_theme("obsidian"), net, str(fire.id), "p2")
	await process_frame
	var card = root.find_child("WallBurn", true, false)
	ok("the card: Roll 5d8, I rolled, Not this time", card != null and ["BurnRoll", "BurnTyped", "BurnSkip"].all(func(n): return card.find_child(n, true, false) != null))
	if card != null:
		var n0: int = net.combat_log.size()
		await card._do(false)
		var e: Dictionary = net.combat_log[-1]
		ok("…rolled: a hit of 5 to 40 fire on their own sheet", net.combat_log.size() == n0 + 1 and e.k == "hit" and int(e.dmg) >= 5 and int(e.dmg) <= 40 and e.type == "fire", e)
	# In a fight, on their own turn: the same as a line on their bar.
	net.fight = {"on": true, "id": "f2", "round": 1, "cur": "p2", "map": net.shared_file, "list": [{"id": "p2", "dev": net.my_id(), "name": "Holt", "init": 9, "conds": []}, {"id": "o1", "dev": "", "name": "Orc", "init": 5, "conds": []}]}
	var TD = load("res://core/turn_due.gd")
	mine.c = 1
	mine.r = 1
	ok("far from it: no line", TD.rows(net).filter(func(r): return r.has("zone")).is_empty(), TD.rows(net))
	var h0: Vector2i = hot[0]
	mine.c = h0.x
	mine.r = h0.y
	var l: Array = TD.rows(net).filter(func(r): return r.has("zone"))
	ok("beside its hot side: a line, if their turn ends there", l.size() == 1 and l[0].text.begins_with("if you end your turn here, within 10 ft of its hot side") and l[0].me and l[0].at == "end", l)
	var c0: Vector2i = other[0]
	mine.c = c0.x
	mine.r = c0.y
	ok("beside the cold one: none", TD.rows(net).filter(func(r): return r.has("zone")).is_empty())
	mine.c = 5
	mine.r = 6
	l = TD.rows(net).filter(func(r): return r.has("zone"))
	ok("into it: a line now", l.size() == 1 and l[0].text.begins_with("you went into it: 5d8 fire"), l)
	var shows: Control = load("res://ui/turn_due.gd").lines(_tu(), l)
	ok("…with Roll and I rolled", shows != null and shows.find_child("DueRoll", true, false) != null and shows.find_child("DueTyped", true, false) != null)
	if shows != null:
		shows.free()
	net.fight = {}
	mine.c = at[0]
	mine.r = at[1]
	mine.erase("me")
	_gone(fire)

class Tu extends RefCounted:
	var net
	var t: Dictionary
	var _due_ticks := {}
	func _chip(text: String, fn: Callable, _main := false, _sz := 13) -> Control:
		var l := Label.new()
		l.text = text
		return l
	func tone_col(th: Dictionary, _k: String) -> Color:
		return th.accent
	func mark_dirty() -> void:
		pass

func _tu() -> Tu:
	var x := Tu.new()
	x.net = net
	x.t = load("res://ui/themes.gd").get_theme("obsidian")
	return x

static func _as_set(list: Array) -> Dictionary:
	var out := {}
	for q in list:
		out[q] = true
	return out
