# What a player has really seen of a map's walls, for their own copy of a game night (core/play_history.gd; the user's
# yes, 2026-12-27: "Only what was revealed on that player's screen: no unseen rooms, no secret doors, nothing of the
# DM's"). Every device gets all the walls (only the drawing hides them), so this is where a copy is kept honest.
#   A piece of wall counts once their own token had a side of it in sight, not under the fog and not in the dark: the
# player's screen has the same rules (ui/fx/map_shade.gd sees). It's kept as they last saw it: a door the DM opens
# behind their back stays shut in it until they look again, and a wall taken away stays until then too.
#   A room counts once all of its outline was seen from inside: its shape would tell of the corner they haven't seen.
#   A secret door is wall while it's shut (one with the wall it's in, so no gap or seam tells of it), and a plain door
# once they've seen it open. Locks and their DCs are never in it.
#   var s = SeenWalls.new()
#   s.look(rec, their token, their darkvision in feet)   when something may have changed (cheap when nothing did)
#   s.step(2000)                                          each frame while s.busy(): a phone does a big map bit by bit
#   Furniture (core/things.gd) counts once they saw any square of it, and is where they last saw it.
#   s.changed → s.out(): {walls, rooms, lights, things, light, fog, wall_tex, door_tex}
extends RefCounted

const Walls := preload("res://core/walls.gd")
const Things := preload("res://core/things.gd")
const MP := preload("res://core/map_photo.gd")
const Look := preload("res://core/look.gd")

const PIECE := 0.5  # squares: a wall is seen piece by piece
const BESIDE := 0.35  # how far beside a wall they must see (as MapShade.door_seen)
const FAR := 30.0  # squares (150 ft): how far they look; in the dark, their light and eyes say too

var changed := false  # there's more, or something looks different, since out() was last asked
var _walls := {}  # "a|b" → {w: the wall as last seen, n: its pieces, seen: a byte a piece}
var _rooms := {}  # room id → {h: its shape's hash, n, seen}
var _lights := {}  # where one was seen → the light
var _things := {}  # id → the piece of furniture as last seen
var _key := []  # what the last look was at
var _job := {}
var _rec := {}  # the map they look at (out: its rooms and its own look)
var _plain := []  # the walls as a player would take them (plain), each [its "a|b", the wall], of _plain_h
var _plain_h := 0
var _lamps := {}  # [from where, how far] → [its box, the light's reach], while the walls stay
var _still := []  # the walls as they were then, for the thread: the map may change meanwhile
var _fog: Image  # the rooms' fog, of _fog_key
var _fog_key := []

# The walls as they look to a player: a shut secret door is part of the wall it's in, a door has no lock.
static func plain(rec: Dictionary) -> Array:
	var look := Walls.door_tex(rec)
	var out := []
	var secret := []
	for w in Walls.of(rec):
		if not (w is Dictionary):
			continue
		var x := Walls.make(Walls.a_of(w), Walls.b_of(w), str(w.get("k", "wall")))
		x.open = w.get("open", false) == true
		for k in ["room", "tex", "solo"]:
			if w.has(k):
				x[k] = w[k]
		if Walls.secret_shut(w, look):
			x.k = "wall"
			x.erase("tex")
			x.erase("solo")
			secret.append(x)
		elif Walls.seg_tex(x) == "secret":
			x.erase("tex")  # open: a door like any other
		out.append(x)
	for x in secret:
		var i := out.find(x)
		if i < 0:
			continue
		var by := Walls.runs_on(out, i)
		if not by.is_empty():  # it looks like the wall it's in, and is one with it
			for k in ["room", "tex", "solo"]:
				if by.has(k):
					x[k] = by[k]
				else:
					x.erase(k)
			Walls._join(out, i)
	return out

func busy() -> bool:
	return not _job.is_empty()

# Looks round from their token (me; {} or not on the map: nothing is seen). vision: their darkvision in feet;
# way: which way they look, when that's all they see (core/look.gd mine).
func look(rec: Dictionary, me: Dictionary, vision := 0, way := -1) -> void:
	if busy() or not me.has("c") or (Walls.of(rec).is_empty() and Walls.lights_of(rec).is_empty() and Things.of(rec).is_empty() and _walls.is_empty() and _things.is_empty()):
		return
	_rec = rec
	var Shade = load("res://ui/fx/map_shade.gd")
	var toks: Array = rec.get("tokens", []) if rec.get("tokens") is Array else []
	var feet := maxf(1.0, float(MP.feet(rec)))
	var base := Walls.place(rec)
	var dark := base == "dark"
	var lights: Array = Shade.light_list(rec, toks, feet) if dark else []
	var walls := Walls.sight_walls(rec)
	var wh := walls.hash()
	var at: Vector2 = Shade.mid(me)
	var sn = rec.get("seen")
	var fogged := Walls.fog_on(rec)
	var key := [wh, Walls.door_tex(rec), Walls.wall_tex(rec), at, base, lights.hash(), Walls.lights_of(rec).hash(), Things.of(rec).hash(), Walls.rooms_of(rec).hash(), fogged, Walls.explore_on(rec),
		str(sn.get("d", "")).hash() if sn is Dictionary else 0, Walls.fog_areas_of(rec).hash(), vision if dark else 0, Walls.dv_mode(rec), way]
	if key == _key:
		return
	_key = key
	var ph := hash([wh, Walls.door_tex(rec)])
	if ph != _plain_h:
		_plain_h = ph
		_plain = plain(rec).map(func(w): return ["%s|%s" % [w.a, w.b], w])
		_still = walls.duplicate(true)
		_lamps = {}
	var span := Walls.grid_span(rec)
	var lit := []  # in the dark: where a light falls, or their eyes reach: [from where, how far]
	if dark:
		for l in lights:
			lit.append([Walls.eye(walls, l.at) if l.get("held", false) else l.at, float(l.dim)])
		for s in Shade.seers_for(Walls.dv_mode(rec), lights, me, vision, feet):
			lit.append([s.at if s.get("lamp", false) else Walls.eye(walls, s.at), float(s.range)])
		lit = lit.filter(func(l): return at.distance_to(l[0]) < FAR + l[1])
	# Their line of sight and those on a thread of its own: 0.3 s at once on a laptop for a dark map of 100 rooms.
	var los := []
	var asks := [[Walls.eye(walls, at), minf((span[1] - span[0]).length() + 4.0, FAR)]] + lit.filter(func(l): return not _lamps.has(l))
	var task := WorkerThreadPool.add_task(_reaches.bind(_still, asks, los))
	var cells := {}
	var areas := []
	if Walls.explore_on(rec):
		_fog = null
		_fog_key = []
		cells = Walls.seen_cells(rec)
		areas = Walls.fog_areas_of(rec)
	elif fogged:
		var fk := [Walls.rooms_of(rec).hash(), span]
		if fk != _fog_key:
			_fog_key = fk
			_fog = Walls.fog_image(rec, span[0], span[1], 4)
	else:
		_fog = null
		_fog_key = []
	_job = {"at": at, "way": way, "task": task, "asks": asks, "got": los, "los": PackedVector2Array(), "box": Rect2(), "lit": lit, "dark": dark, "explore": Walls.explore_on(rec), "cells": cells, "areas": areas, "span": span,
		"walls": _plain, "rooms": Walls.rooms_of(rec).duplicate(true), "lights": Walls.lights_of(rec).duplicate(true), "things": Things.good(rec).duplicate(true), "i": 0, "left": _walls.keys(), "stage": -1, "now": {}}

static func _reaches(walls: Array, asks: Array, out_: Array) -> void:
	for q in asks:
		out_.append(Walls.sight_poly(walls, q[0], q[1]))

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and int(_job.get("stage", 0)) < 0:
		WorkerThreadPool.wait_for_task_completion(_job.task)

static func _box(p: PackedVector2Array) -> Rect2:
	if p.is_empty():
		return Rect2()
	var r := Rect2(p[0], Vector2.ZERO)
	for v in p:
		r = r.expand(v)
	return r

# Goes on with a look for about this long (microseconds; 0: to its end).
func step(us := 0) -> void:
	var t0 := Time.get_ticks_usec()
	while busy():
		var j := _job
		if int(j.stage) < 0:
			if us > 0 and not WorkerThreadPool.is_task_completed(j.task):
				return
			WorkerThreadPool.wait_for_task_completion(j.task)
			j.los = j.got[0]
			j.box = _box(j.los)
			for k in range(1, j.asks.size()):
				_lamps[j.asks[k]] = [_box(j.got[k]), j.got[k]]
			j.lit = (j.lit as Array).map(func(l): return _lamps[l])
			if _lamps.size() > 300:
				_lamps = {}  # (a torch carried all over the map)
			j.stage = 0
		var list: Array = [j.walls, j.left, j.rooms, [0]][j.stage]
		if j.i >= list.size():
			j.i = 0
			j.stage += 1
			if j.stage > 3:
				_job = {}
			continue
		match int(j.stage):
			0: _wall(list[j.i][0], list[j.i][1])
			1: _gone(str(list[j.i]))
			2:
				if not _room(list[j.i], t0 + us if us > 0 else 0):
					return
			3:
				_all_lights()
				_all_things()
		j.i += 1
		if us > 0 and Time.get_ticks_usec() - t0 >= us:
			return

# Whether their token sees this point now.
func _sees(p: Vector2) -> bool:
	var j := _job
	if not (j.box as Rect2).has_point(p) or not Look.ahead(j.at, j.way, p) or not Geometry2D.is_point_in_polygon(p, j.los):
		return false
	if j.dark and not (j.lit as Array).any(func(l): return l[0].has_point(p) and Geometry2D.is_point_in_polygon(p, l[1])):
		return false
	if j.explore:
		if not (j.areas as Array).is_empty() and Walls.room_at(j.areas, p) < 0:
			return true
		var c: Dictionary = j.cells
		if c.is_empty():
			return false
		var x := floori((p.x - int(c.c0)) * Walls.SEEN_K)
		var y := floori((p.y - int(c.r0)) * Walls.SEEN_K)
		return x >= 0 and y >= 0 and x < int(c.w) and y < int(c.h) and c.b[y * int(c.w) + x] != 0
	return _fog == null or Walls.fog_seen(_fog, j.span[0], j.span[1], p)

func _piece_seen(a: Vector2, b: Vector2, i: int, n: int) -> bool:
	var m := a.lerp(b, (i + 0.5) / n)
	var nrm := (b - a).normalized().orthogonal() * BESIDE
	return _sees(m + nrm) or _sees(m - nrm)

static func _pieces(a: Vector2, b: Vector2) -> int:
	return maxi(1, ceili(a.distance_to(b) / PIECE - 0.001))

# Out of reach of their look: nothing of it to ask.
func _off(a: Vector2, b: Vector2) -> bool:
	return not (_job.box as Rect2).intersects(Rect2(a, Vector2.ZERO).expand(b).grow(BESIDE + 0.01))

func _wall(key: String, w: Dictionary) -> void:
	if _job.now.has(key):
		return  # drawn twice in the same place
	_job.now[key] = true
	var was: Dictionary = _walls.get(key, {})
	var same: bool = not was.is_empty() and was.w == w
	if same and was.get("full", false):
		return
	var a := Walls.a_of(w)
	var b := Walls.b_of(w)
	if _off(a, b):
		return
	var n := _pieces(a, b)
	var seen: PackedByteArray = was.seen if not was.is_empty() else PackedByteArray()
	if seen.size() != n:
		seen.resize(n)
		seen.fill(0)
	var more := false
	for i in n:
		if (seen[i] == 0 or not same) and _piece_seen(a, b, i, n):
			seen[i] = 1
			more = true
	if more:
		_walls[key] = {"w": w, "n": n, "seen": seen, "full": seen.count(0) == 0}
		changed = true

# A wall they remember that isn't there any more: forgotten where they can see that it's gone.
func _gone(key: String) -> void:
	if _job.now.has(key) or not _walls.has(key):
		return
	var was: Dictionary = _walls[key]
	var a := Walls.a_of(was.w)
	var b := Walls.b_of(was.w)
	if _off(a, b):
		return
	var seen: PackedByteArray = was.seen
	var less := false
	for i in seen.size():
		if seen[i] != 0 and _piece_seen(a, b, i, seen.size()):
			seen[i] = 0
			less = true
	if less:
		changed = true
		was.seen = seen
		was.full = false
		if seen.count(1) == 0:
			_walls.erase(key)

# until: the time (usec) to stop at, 0 to go on; false: not through it yet, the next step goes on (a cave of 500 corners
# took 76 ms at once on the laptop: the review, 2026-12-27).
func _room(room, until := 0) -> bool:
	if not (room is Dictionary):
		return true
	var id := str(room.get("id", ""))
	var h := hash([room.get("pts"), room.get("holes")])
	var was: Dictionary = _rooms.get(id, {})
	if was.is_empty() or was.h != h:
		was = {"h": h, "seen": {}, "n": 0, "full": false}
	if was.full:
		_rooms[id] = was
		return true
	var go: Array = _job.get("room_at", [0, 0, 0])  # the ring, its side and the piece to go on from
	_job.erase("room_at")
	var n: int = go[2]
	var some := false
	var rings: Array = [Walls.pts_of(room)] + Walls.holes_of(room)
	for q in range(go[0], rings.size()):
		var ring = rings[q]
		for e in range(go[1] if q == go[0] else 0, ring.size()):
			if some and until > 0 and Time.get_ticks_usec() >= until:
				_job["room_at"] = [q, e, n]
				_rooms[id] = was
				return false
			some = true
			var a: Vector2 = ring[e]
			var b: Vector2 = ring[(e + 1) % ring.size()]
			var k := _pieces(a, b)
			if a.distance_to(b) < 0.01:
				continue
			var nrm := (b - a).normalized().orthogonal()
			for i in k:
				if not was.seen.has(n):
					var m := a.lerp(b, (i + 0.5) / k)
					for d in [BESIDE, 0.1]:  # (a slip of a room, or the inside of a sharp corner)
						var ins: Array = [m + nrm * d, m - nrm * d].filter(func(p): return Walls.in_room(room, p))
						if ins.size():
							if _sees(ins[0]):
								was.seen[n] = true
							break
				n += 1
	was.n = n
	was.full = n > 0 and was.seen.size() == n
	_rooms[id] = was
	if was.full:
		changed = true
	return true

func _all_lights() -> void:
	var here := {}
	for l in _job.lights:
		if l is Dictionary and l.get("at") is Array:
			here[str(l.at)] = l
	for k in here.keys() + _lights.keys():
		var l: Dictionary = here[k] if here.has(k) else _lights[k]
		if (here.has(k) and _lights.get(k, {}) == l) or not _light_seen(Vector2(float(l.at[0]), float(l.at[1]))):
			continue
		if here.has(k):
			_lights[k] = l
		else:
			_lights.erase(k)
		changed = true

# (One on a wall's line is seen from either side of it.)
func _light_seen(at: Vector2) -> bool:
	return [Vector2.ZERO, Vector2(0.1, 0), Vector2(-0.1, 0), Vector2(0, 0.1), Vector2(0, -0.1)].any(func(o): return _sees(at + o))

# The furniture: new, moved or put out is only known once they see it there; gone, once they see its place without it.
func _all_things() -> void:
	var here := {}
	for x in _job.things:
		here[str(x.get("id", ""))] = x
	for id in here.keys() + _things.keys().filter(func(k): return not here.has(k)):
		var now: Dictionary = here.get(id, {})
		var was: Dictionary = _things.get(id, {})
		if now == was:
			continue
		if now.size() and Things.mids(now).any(_sees):
			_things[id] = now
			changed = true
		elif was.size() and Things.mids(was).any(_sees):
			_things.erase(id)
			changed = true

# All of it that they've seen, as the history's walls line has it.
func out() -> Dictionary:
	changed = false
	var rec := _rec
	var rooms := []
	var kept := {}
	for r in Walls.rooms_of(rec):
		if r is Dictionary and _rooms.get(str(r.get("id", "")), {}).get("full", false) and _rooms[str(r.id)].h == hash([r.get("pts"), r.get("holes")]):
			var x := {"id": str(r.id), "pts": r.pts, "shown": true}
			if r.has("holes"):
				x["holes"] = r.holes
			if Walls.room_wall_tex(r) != "":
				x["wall_tex"] = Walls.room_wall_tex(r)
			rooms.append(x)
			kept[x.id] = true
	var walls := []
	for key in _walls:
		var s: Dictionary = _walls[key]
		var a := Walls.a_of(s.w)
		var b := Walls.b_of(s.w)
		var from := -1
		for i in s.n + 1:
			var on: bool = i < s.n and s.seen[i] != 0
			if on and from < 0:
				from = i
			elif not on and from >= 0:
				var x: Dictionary = s.w.duplicate() if from == 0 and i == s.n else Walls.make(a.lerp(b, float(from) / s.n), a.lerp(b, float(i) / s.n), str(s.w.k))
				x.open = s.w.open
				x.erase("solo")
				x.erase("room")
				if s.w.has("tex"):
					x["tex"] = s.w.tex
				if kept.has(str(s.w.get("room", ""))):
					x["room"] = str(s.w.room)
				walls.append(x)
				from = -1
	var dt := Walls.door_tex(rec)
	return {"walls": walls, "rooms": rooms, "lights": _lights.values().duplicate(true), "things": _things.values().duplicate(true), "light": Walls.place(rec), "fog": Walls.fog_on(rec),
		"wall_tex": Walls.wall_tex(rec), "door_tex": "oak" if dt == "secret" else dt}
