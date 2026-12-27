# What a player's copy of a game night keeps of the walls (core/seen_walls.gd; the user's yes, 2026-12-27: "Only what
# was revealed on that player's screen: no unseen rooms, no secret doors, nothing of the DM's. With a check that proves
# it"): the last part here asks a second way (Walls.line_blocked) whether each piece kept was ever in sight. And a shut
# secret door on a player's own map: no outline, no card (ui/fx/map_shade.gd, ui/door_card.gd).
# godot --headless --path . -s res://tests/seen_walls_check.gd
extends SceneTree

const Walls := preload("res://core/walls.gd")
const SeenWalls := preload("res://core/seen_walls.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const DoorCard := preload("res://ui/door_card.gd")
const Checks := preload("res://core/checks.gd")
const ALL := 52

var ran := 0
var failed := 0

func ok(what: String, cond: bool, got = "") -> void:
	ran += 1
	if not cond:
		failed += 1
	print(("ok   " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))

func _initialize() -> void:
	_rooms()
	_doors()
	_secret()
	_fog_and_dark()
	_later()
	_proof()
	await _own_map()
	_in_3d()
	_cave()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("seen_walls: %d failed" % failed)
	quit(1 if failed else 0)

# Three rooms: A (2,2)-(8,8); B on its right to x 14, a door between them at (8,5); C below A to y 12, behind a
# secret door at (4,8). ids: rmA, rmB, rmC.
func _map() -> Dictionary:
	var rec := {"map": "m.png", "grid": {"across": 30, "down": 20, "x": 0.0, "y": 0.0, "w": 1.0 / 30.0, "h": 1.0 / 20.0, "feet": 5}, "walls": [], "rooms": [], "tokens": []}
	for x in [["rmA", Vector2(2, 2), Vector2(8, 8)], ["rmB", Vector2(8, 2), Vector2(14, 8)], ["rmC", Vector2(2, 8), Vector2(8, 12)]]:
		var r := Walls.new_room(Walls.box_pts(x[1], x[2]))
		r.id = x[0]
		rec.rooms.append(r)
		Walls.outline(rec.walls, Walls.pts_of(r), x[0])
	_put(rec, Vector2(8, 5), Vector2(8, 6), {})
	_put(rec, Vector2(4, 8), Vector2(5, 8), {"tex": "secret", "locked": true, "dc": 17, "lock_side": 1})
	return rec

# A door cut into the wall that runs from a to b.
func _put(rec: Dictionary, a: Vector2, b: Vector2, more: Dictionary) -> void:
	for w in rec.walls:
		var wa := Walls.a_of(w)
		var wb := Walls.b_of(w)
		if str(w.k) != "wall" or Geometry2D.get_closest_point_to_segment(a, wa, wb).distance_to(a) > 0.01 or Geometry2D.get_closest_point_to_segment(b, wa, wb).distance_to(b) > 0.01:
			continue
		if wa.distance_to(a) > wa.distance_to(b):
			var x := a
			a = b
			b = x
		var room := str(w.get("room", ""))
		rec.walls.erase(w)
		for p in [[wa, a, "wall"], [a, b, "door"], [b, wb, "wall"]]:
			if (p[0] as Vector2).distance_to(p[1]) > 0.01:
				var n := Walls.make(p[0], p[1], p[2])
				if room != "":
					n["room"] = room
				rec.walls.append(n.merged(more) if p[2] == "door" else n)
		return

func _door(rec: Dictionary, a: Vector2) -> Dictionary:
	for w in rec.walls:
		if str(w.k) == "door" and (Walls.a_of(w).is_equal_approx(a) or Walls.b_of(w).is_equal_approx(a)):
			return w
	return {}

func _me(c: int, r: int) -> Dictionary:
	return {"id": "e", "name": "Eri", "me": true, "c": c, "r": r}

func _look(s, rec: Dictionary, c: int, r: int, dv := 0) -> Dictionary:
	s.look(rec, _me(c, r), dv)
	s.step()
	return s.out()

# Whether any wall kept runs over this point.
func _has(o: Dictionary, p: Vector2, k := "") -> bool:
	return o.walls.any(func(w): return (k == "" or str(w.k) == k) and Geometry2D.get_closest_point_to_segment(p, Walls.a_of(w), Walls.b_of(w)).distance_to(p) < 0.02)

func _ids(o: Dictionary) -> Array:
	return o.rooms.map(func(r): return r.id)

func _rooms() -> void:
	var rec := _map()
	var s = SeenWalls.new()
	ok("nothing before they look", s.out().get("walls", []).is_empty() and not s.changed)
	s.look(rec, {"id": "e", "me": true})
	ok("no token on the map: nothing", not s.busy() and s.out().walls.is_empty())
	var o := _look(s, rec, 4, 4)
	ok("in room A: its four walls", [Vector2(2, 5), Vector2(5, 2), Vector2(8, 3), Vector2(5.5, 8)].all(func(p): return _has(o, p)), o.walls)
	ok("…none of B's or C's own", not [Vector2(14, 5), Vector2(11, 2), Vector2(11, 8), Vector2(2, 10), Vector2(5, 12), Vector2(8, 10)].any(func(p): return _has(o, p)), o.walls)
	ok("…the room itself, and only that one", _ids(o) == ["rmA"] and not JSON.stringify(o).contains("rmB") and not JSON.stringify(o).contains("rmC"), _ids(o))
	ok("…the shut door as a door", _has(o, Vector2(8, 5.5), "door"))
	s.changed = false
	s.look(rec, _me(4, 4), 0)
	ok("standing still: no work", not s.busy() and not s.changed)
	# An L: from its foot the far arm isn't seen, so its outline isn't told.
	var l := {"map": "l.png", "grid": rec.grid, "walls": [], "rooms": [], "tokens": []}
	var pts := PackedVector2Array([Vector2(2, 2), Vector2(4, 2), Vector2(4, 10), Vector2(14, 10), Vector2(14, 12), Vector2(2, 12)])
	l.rooms.append(Walls.new_room(pts))
	Walls.outline(l.walls, pts, str(l.rooms[0].id))
	var s2 = SeenWalls.new()
	o = _look(s2, l, 12, 10)
	ok("an L from the end of one arm: its walls there, not its shape", o.rooms.is_empty() and _has(o, Vector2(14, 11)) and not _has(o, Vector2(3, 2)) and not o.walls.any(func(w): return w.has("room")), o)
	o = _look(s2, l, 2, 3)
	ok("…both arms seen: the room", o.rooms.size() == 1 and o.rooms[0].pts == l.rooms[0].pts and o.rooms[0].shown == true, o.rooms)

func _doors() -> void:
	var rec := _map()
	var s = SeenWalls.new()
	_look(s, rec, 4, 5)
	_door(rec, Vector2(8, 5))["open"] = true
	var o := _look(s, rec, 4, 5)
	ok("the door opens before them: open, and what's straight through it", _has(o, Vector2(8, 5.5), "door") and o.walls.any(func(w): return w.k == "door" and w.open) and _has(o, Vector2(14, 5.5)), o.walls)
	ok("…but not B's corners, nor B as a room", not _has(o, Vector2(9, 2)) and _ids(o) == ["rmA"], [_ids(o), o.walls])
	o = _look(s, rec, 3, 10)  # (put down in C by the DM)
	ok("in C now: C too", _ids(o) == ["rmA", "rmC"], _ids(o))
	_door(rec, Vector2(8, 5))["open"] = false
	o = _look(s, rec, 4, 10)
	ok("the door shut where they can't see it: still open to them", o.walls.any(func(w): return w.k == "door" and w.open), o.walls)
	o = _look(s, rec, 4, 5)
	ok("…till they look again", not o.walls.any(func(w): return w.open) and _has(o, Vector2(8, 5.5), "door"), o.walls)
	ok("no lock, no DC", not JSON.stringify(o).contains("lock") and not JSON.stringify(o).contains("dc\""), o)

func _secret() -> void:
	var rec := _map()
	var s = SeenWalls.new()
	var o := _look(s, rec, 4, 4)
	var on: Array = o.walls.filter(func(w): return absf(Walls.a_of(w).y - 8.0) < 0.01 and absf(Walls.b_of(w).y - 8.0) < 0.01)
	ok("the wall with the secret door: one plain piece, end to end", on.size() == 1 and on[0].k == "wall" and Walls.a_of(on[0]).distance_to(Walls.b_of(on[0])) == 6.0 and not on[0].open, on)
	ok("…and the word isn't in it", not JSON.stringify(o).contains("secret"))
	var brick := _map()
	for w in brick.walls:
		if str(w.k) == "wall":
			w["tex"] = "brick"
	var bo := _look(SeenWalls.new(), brick, 4, 4)
	ok("a brick wall: brick all along, the secret door's piece too", bo.walls.filter(func(w): return absf(Walls.a_of(w).y - 8.0) < 0.01 and absf(Walls.b_of(w).y - 8.0) < 0.01).map(func(w): return w.get("tex")) == ["brick"], bo.walls)
	_door(rec, Vector2(4, 8))["open"] = true
	o = _look(s, rec, 4, 4)
	ok("opened before them: a door, still without the word", _has(o, Vector2(4.5, 8), "door") and not JSON.stringify(o).contains("secret"), o.walls)
	_door(rec, Vector2(4, 8))["open"] = false
	o = _look(s, rec, 4, 4)
	ok("shut again: wall", not _has(o, Vector2(4.5, 8), "door") and _has(o, Vector2(4.5, 8), "wall"), o.walls)
	# The map's own door look is Secret: every door that has none of its own.
	var all := _map()
	all["door_tex"] = "secret"
	o = _look(SeenWalls.new(), all, 4, 4)
	ok("the map's doors all secret: none told", not o.walls.any(func(w): return w.k == "door") and not JSON.stringify(o).contains("secret"), o)

func _fog_and_dark() -> void:
	var rec := _map()
	rec["fog"] = true
	var s = SeenWalls.new()
	var o := _look(s, rec, 4, 4)
	ok("under the DM's fog: nothing", o.walls.is_empty() and o.rooms.is_empty(), o)
	Walls.reveal(rec, 0, true)
	o = _look(s, rec, 4, 4)
	ok("the room revealed: its walls", _ids(o) == ["rmA"] and o.walls.size() > 0, o)
	Walls.reveal(rec, 1, true)
	o = _look(s, rec, 4, 4)
	ok("another revealed, that they have no sight of: not yet", _ids(o) == ["rmA"] and not _has(o, Vector2(14, 5)), o)
	# Explore: only where the party's look has lifted it.
	var ex := _map().merged({"fog": true, "explore": true})
	var s2 = SeenWalls.new()
	ok("Explore, nothing lifted: nothing", _look(s2, ex, 4, 4).walls.is_empty())
	Walls.lift(ex, [{"at": Vector2(4.5, 4.5), "eyes": 1.5}], [])
	o = _look(s2, ex, 4, 4)
	ok("…lifted: the room", _ids(o) == ["rmA"], o)
	# The dark.
	var dk := _map().merged({"light": "dark"})
	o = _look(SeenWalls.new(), dk, 5, 5)
	ok("in the dark, no light, no darkvision: nothing 2 squares off", o.walls.is_empty(), o.walls)
	o = _look(SeenWalls.new(), dk, 2, 5)
	ok("…a wall at their elbow", _has(o, Vector2(2, 5.5)) and not _has(o, Vector2(8, 3)) and o.rooms.is_empty(), o.walls)
	ok("darkvision 60 ft: the room", _ids(_look(SeenWalls.new(), dk, 5, 5, 60)) == ["rmA"])
	dk.tokens = [_me(5, 5).merged({"light": "torch"})]
	ok("a torch in their hand: the room", _ids(_look(SeenWalls.new(), dk, 5, 5)) == ["rmA"])
	dk.tokens = []
	dk["lights"] = [{"at": [11.5, 4.5], "k": "torch"}, {"at": [3.5, 3.5], "k": "candle"}]
	o = _look(SeenWalls.new(), dk, 5, 5)
	ok("a candle in the room, a torch in the next: the candle's told, not the torch", o.lights == [{"at": [3.5, 3.5], "k": "candle"}], o.lights)

func _later() -> void:
	var rec := _map()
	var s = SeenWalls.new()
	_look(s, rec, 4, 4)
	var gone: Array = rec.walls.filter(func(w): return absf(Walls.a_of(w).x - 2.0) < 0.01 and absf(Walls.b_of(w).x - 2.0) < 0.01 and Walls.a_of(w).y <= 8.0 and Walls.b_of(w).y <= 8.0)
	for w in gone:
		rec.walls.erase(w)
	var o := _look(s, rec, 11, 4)
	ok("a wall the DM takes away behind their back: still there to them", gone.size() > 0 and _has(o, Vector2(2, 5)), gone)
	o = _look(s, rec, 4, 4)
	ok("…till they look", not _has(o, Vector2(2, 5)), o.walls)
	# Bit by bit, as on a phone: the same as in one go.
	var a = SeenWalls.new()
	a.look(rec, _me(4, 4))
	var n := 0
	var t0 := Time.get_ticks_msec()
	while a.busy() and Time.get_ticks_msec() - t0 < 10000:
		a.step(1)
		n += 1
	ok("a look bit by bit: the same", n > 5 and a.out() == _look(SeenWalls.new(), rec, 4, 4), n)

# Rooms and doors by chance, a token put down here and there: asked another way, each piece kept has a side that
# was in line with one of those places, and each room kept had a token in it.
func _proof() -> void:
	seed(20261227)
	var pieces := 0
	var bad := []
	var missed := 0
	var told := 0
	for m in 12:
		var rec := {"map": "p.png", "grid": {"across": 30, "down": 20, "x": 0.0, "y": 0.0, "w": 1.0 / 30.0, "h": 1.0 / 20.0, "feet": 5}, "walls": [], "rooms": [], "tokens": []}
		for gx in 5:
			for gy in 3:
				if randf() < 0.8:
					var o := Vector2(gx * 6, gy * 6)
					var r := Walls.new_room(Walls.box_pts(o + Vector2(randi() % 2, randi() % 2), o + Vector2(5 + randi() % 2, 5 + randi() % 2)), rec.rooms)
					rec.rooms.append(r)
					Walls.outline(rec.walls, Walls.pts_of(r), str(r.id))
		for w in rec.walls.duplicate():
			var a := Walls.a_of(w)
			var b := Walls.b_of(w)
			if a.distance_to(b) >= 3.0 and randf() < 0.45:
				var u := (b - a).normalized()
				_put(rec, a + u, a + u * 2.0, {"open": randf() < 0.6} if randf() < 0.6 else {"tex": "secret"})
		var s = SeenWalls.new()
		var stood := []
		for k in 4:
			var c := randi() % 29
			var r := randi() % 18
			stood.append(Vector2(c + 0.5, r + 0.5))
			_look(s, rec, c, r)
		var o: Dictionary = s.out()
		var in_sight := func(p: Vector2) -> bool: return stood.any(func(q): return not Walls.line_blocked(rec.walls, q, p))
		for w in o.walls:
			var a := Walls.a_of(w)
			var b := Walls.b_of(w)
			var n := maxi(1, roundi(a.distance_to(b) / 0.5))
			var nrm := (b - a).normalized().orthogonal() * 0.35
			for i in n:
				var q := a.lerp(b, (i + 0.5) / n)
				pieces += 1
				# (a hair's give at a shadow's edge: any of a few points close by)
				if not [Vector2.ZERO, Vector2(0.03, 0), Vector2(-0.03, 0), Vector2(0, 0.03), Vector2(0, -0.03)].any(func(d): return in_sight.call(q + nrm + d) or in_sight.call(q - nrm + d)):
					bad.append([m, w])
		for r in o.rooms:
			told += 1
			if not stood.any(func(q): return Walls.in_room(r, q)) and not Walls.pts_of(r).size() > 4:
				# A box can be seen whole from outside only through a door as wide as it: none here.
				bad.append([m, r.id])
		if JSON.stringify(o).contains("secret"):
			bad.append([m, "secret"])
		# And nothing left out: a wall right beside where they stood.
		for w in SeenWalls.plain(rec):
			var q := (Walls.a_of(w) + Walls.b_of(w)) / 2.0
			if stood.any(func(p): return p.distance_to(q) < 1.2 and not Walls.line_blocked(rec.walls, p, q + (p - q).normalized() * 0.35)) and not _has(o, q):
				missed += 1
	ok("%d pieces of 12 maps by chance: each was in sight of somewhere they stood" % pieces, pieces > 300 and bad.is_empty(), bad.slice(0, 4))
	ok("%d rooms told, each with them in it" % told, told > 5, told)
	ok("nothing beside them left out", missed == 0, missed)

# On the player's own map, flat: a shut secret door has no outline and a tap there opens nothing (it had both).
func _own_map() -> void:
	var rec := _map()
	var pts := [[]]
	var cv := Control.new()
	root.add_child(cv)
	var look := [""]
	cv.draw.connect(func(): MapShade.draw_doors(cv, rec.walls, func(q: Vector2) -> Vector2:
		pts[0].append(q)
		return q * 10.0, Color.GOLD, null, look[0]))
	var drawn := func() -> Array:
		pts[0] = []
		cv.queue_redraw()
		await process_frame
		await process_frame
		return [pts[0].any(func(q): return absf(q.y - 8.0) < 0.3), pts[0].any(func(q): return absf(q.x - 8.0) < 0.3)]
	var got: Array = await drawn.call()
	ok("the plain door outlined, the shut secret one not", got == [false, true], got)
	_door(rec, Vector2(4, 8))["open"] = true
	got = await drawn.call()
	ok("…open: outlined too", got == [true, true], got)
	_door(rec, Vector2(4, 8))["open"] = false
	look[0] = "secret"
	got = await drawn.call()
	ok("the map's own look Secret: none", got == [false, false], got)
	cv.queue_free()
	var mv := FakeMap.new()
	mv.rec = rec
	ok("a tap on the plain door finds it, on the secret one nothing", DoorCard.door_near(mv, Vector2(8, 5.5)) >= 0 and DoorCard.door_near(mv, Vector2(4.5, 8)) == -1, [DoorCard.door_near(mv, Vector2(8, 5.5)), DoorCard.door_near(mv, Vector2(4.5, 8))])
	rec["door_tex"] = "secret"
	ok("…the map's own look Secret: nothing", DoorCard.door_near(mv, Vector2(8, 5.5)) == -1)
	# One they've found, and shut themselves: still a door to them (it was wall for good; the review, 2026-12-27).
	rec.erase("door_tex")
	var d := _door(rec, Vector2(4, 8))
	Checks.apply(d, "open")
	Checks.apply(d, "shut", 0, true)
	ok("a player shuts the secret door they found: a tap finds it again", DoorCard.door_near(mv, Vector2(4.5, 8)) >= 0, d)
	ok("…it's a door in their copy, without the word", _has(_look(SeenWalls.new(), rec, 4, 4), Vector2(4.5, 8), "door") and not JSON.stringify(_look(SeenWalls.new(), rec, 4, 4)).contains("secret"))
	ok("…kept over the network, a plain wall's isn't", Walls.clean([d])[0].get("found", false) == true and not Walls.clean([{"k": "wall", "a": [0, 0], "b": [1, 0], "found": true}])[0].has("found"))
	d.erase("found")
	Checks.apply(d, "open")
	Checks.apply(d, "shut")
	ok("…the DM shuts it: wall to them, as before", DoorCard.door_near(mv, Vector2(4.5, 8)) == -1, d)

# In 3D a shut secret door has the look of the wall it's in, whatever that is (it drew plain stone there).
func _in_3d() -> void:
	var v3 = load("res://ui/map_view_3d.gd").new()
	var face := func(rec: Dictionary, w: Dictionary) -> Array:
		var rooms := {}
		for r in rec.rooms:
			if Walls.room_wall_tex(r) != "":
				rooms[str(r.id)] = Walls.room_wall_tex(r)
		var a := Walls.a_of(w)
		var b := Walls.b_of(w)
		return v3._resolve_wall_faces(rec, w, a, b, (b - a).normalized().orthogonal(), 1.0, rooms, false, null).map(func(l): return [l[0], l[1], l[2]])
	for kind in ["", "brick", "room", "map"]:
		var rec := _map()
		match kind:
			"brick":
				for w in rec.walls:
					if str(w.k) == "wall":
						w["tex"] = "brick"
			"room":
				for r in rec.rooms:
					r["wall_tex"] = "tavern"
			"map":
				rec["wall_tex"] = "marble"
		var d := _door(rec, Vector2(4, 8))
		var by := Walls.runs_on(rec.walls, rec.walls.find(d))
		ok("3D, %s: the secret door looks like the wall it's in" % (kind if kind != "" else "no look of its own"), not by.is_empty() and face.call(rec, d) == face.call(rec, by), [face.call(rec, d), face.call(rec, by)])
	v3.free()

# A cave of many corners is looked at a little a frame, and comes to the same.
func _cave() -> void:
	var pts := []
	for i in 400:
		var a := TAU * i / 400.0
		pts.append(Vector2(15, 10) + Vector2.from_angle(a) * (7.0 + 0.8 * sin(a * 9.0)))
	var rec := {"map": "p.png", "grid": {"across": 30, "down": 20, "x": 0.0, "y": 0.0, "w": 1.0 / 30.0, "h": 1.0 / 20.0, "feet": 5}, "walls": [], "rooms": [], "tokens": []}
	rec.rooms.append(Walls.new_room(PackedVector2Array(pts), []))
	Walls.outline(rec.walls, Walls.pts_of(rec.rooms[0]), str(rec.rooms[0].id))
	var at_once := func() -> Dictionary: return _look(SeenWalls.new(), rec, 15, 10)
	var by_bits := func() -> Array:
		var s = SeenWalls.new()
		s.look(rec, _me(15, 10), 0)
		var n := 0
		while s.busy() and n < 20000:
			s.step(1)
			n += 1
			if n % 50 == 0:
				OS.delay_msec(1)
		return [n, s.out()]
	var o: Dictionary = at_once.call()
	var got: Array = by_bits.call()
	ok("a cave of 400 corners, a bit at a time: the same as at once, in many steps", got[0] > 500 and got[1] == o and o.rooms.size() == 1, [got[0], o.rooms.size()])
	rec.walls.append(Walls.make(Vector2(18, 8), Vector2(18, 12), "wall"))
	o = at_once.call()
	got = by_bits.call()
	ok("…with a part of it behind a wall: its shape isn't told, at once or bit by bit", o.rooms.is_empty() and got[1].rooms.is_empty() and got[1].walls.size() == o.walls.size(), [o.rooms.size(), got[1].rooms.size(), o.walls.size(), got[1].walls.size()])

class FakeMap:
	var rec := {}
	var _shade = null
	func current() -> Dictionary: return rec
	func squares_at(p: Vector2) -> Vector2: return p
