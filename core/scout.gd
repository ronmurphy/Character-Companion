# What a party finding its own way through a map has seen, and where it looks next (core/adventure.gd, the
# test party's Explore). Squares and walls only, no screen or table in it, so friendly NPCs or a monster's
# patrol can use the same code later. It never looks at what they haven't seen: the rooms, the monsters and the
# secret doors behind a wall are the map's, not theirs.
extends RefCounted

const Walls := preload("res://core/walls.gd")
const Brain := preload("res://core/brain.gd")

const STEPS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
# How far they see (squares) by the place's own light (Walls.place): in the dark, a torch's 40 ft.
const SEES := {"day": 30.0, "dim": 16.0, "dark": 8.0}
# How near a monster they see must be for a fight to start (squares): farther off, neither side has noticed yet.
const MEETS := {"day": 20, "dim": 12, "dark": 8}
enum {FREE, DOOR, LOCK, WALL}  # what a step meets: nothing, a shut door she can open, a locked one, a wall

var cols := 0
var rows := 0
var known := {}  # square → true: seen
var stood := {}  # square → true: somebody stood there
var stuck := {}  # a door (door_key) → true: locked, and they couldn't get it open

var _looked := {}  # square → the walls it was last looked from with
var _walls := []  # as they are now
var _hash := 0
var _nogo := {}
var _now := {}  # by square (Walls.by_square): as they are now…
var _hers := {}  # …with the doors she can open open…
var _all := {}  # …with the locked ones open too; a secret one stays a wall
var _edges := {}  # square → what each of the 8 steps from it meets

func _init(c := 0, r := 0) -> void:
	cols = c
	rows = r

static func secret(w: Dictionary) -> bool:
	return Walls.seg_tex(w) == "secret" and Walls.shut(w)

# The walls with the shut doors she'd open on her way open (locked: the locked ones too). A secret one is a
# wall, because she can't see it.
static func opened(walls: Array, locked := false) -> Array:
	return walls.map(func(w):
		if not (w is Dictionary) or str(w.get("k", "")) != "door" or not Walls.shut(w) or (Walls.locked(w) and not locked) or secret(w):
			return w
		var x: Dictionary = w.duplicate()
		x["open"] = true
		return x)

static func door_key(w: Dictionary) -> String:
	return JSON.stringify([w.get("a"), w.get("b")])

# The walls as they are now: before each look and each choice. Only a change costs anything, and a door
# they opened only the squares beside it.
func walls(list: Array, nogo := {}) -> void:
	var h := list.hash()
	if h == _hash and nogo.size() == _nogo.size():
		return
	var gone := []  # the doors that changed, when that's all that did
	var same := list.size() == _walls.size() and nogo.size() == _nogo.size()
	if same:
		for i in list.size():
			if list[i] != _walls[i]:
				if list[i].get("a") != _walls[i].get("a") or list[i].get("b") != _walls[i].get("b"):
					same = false
					break
				gone.append(list[i])
	_hash = h
	_walls = list.duplicate(true)
	_nogo = nogo
	_now = Walls.by_square(_walls, cols, rows)
	_hers = Walls.by_square(opened(_walls), cols, rows)
	_all = Walls.by_square(opened(_walls, true), cols, rows)
	if not same:
		_edges.clear()
	for w in gone:
		var r := Rect2(Walls.a_of(w), Vector2.ZERO).expand(Walls.b_of(w)).grow(2.0)
		for y in range(floori(r.position.y), ceili(r.end.y) + 1):
			for x in range(floori(r.position.x), ceili(r.end.x) + 1):
				_edges.erase(Vector2i(x, y))

func _inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < cols and p.y < rows

# What each step from here meets.
func edges(p: Vector2i) -> PackedByteArray:
	if _edges.has(p):
		return _edges[p]
	var out := PackedByteArray()
	out.resize(8)
	for i in 8:
		var q: Vector2i = p + STEPS[i]
		if not _inside(q) or Walls.nogo_hits(_nogo, q, 1):
			out[i] = WALL
		elif not Walls.blocks_by(_now, p, q):
			out[i] = FREE
		elif not Walls.blocks_by(_hers, p, q):
			out[i] = DOOR
		elif not Walls.blocks_by(_all, p, q):
			out[i] = LOCK
		else:
			out[i] = WALL
	_edges[p] = out
	return out

# Somebody stands here and looks round. sight: the walls that stop a look (Walls.sight_walls); far: squares.
func look(at: Vector2i, sight: Array, far: float) -> void:
	stood[at] = true
	known[at] = true
	if int(_looked.get(at, 0)) == _hash:
		return
	_looked[at] = _hash
	var mid := Vector2(at) + Vector2(0.5, 0.5)
	var poly := Walls.sight_poly(sight, Walls.eye(sight, mid), far, 96)
	if poly.size() >= 3:
		for y in range(maxi(0, floori(mid.y - far)), mini(rows, ceili(mid.y + far))):
			for x in range(maxi(0, floori(mid.x - far)), mini(cols, ceili(mid.x + far))):
				var p := Vector2i(x, y)
				if not known.has(p) and Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly):
					known[p] = true
	# What's a step away she has seen, whatever a corner hides of it: so no square is gone to twice.
	var e := edges(at)
	for i in 8:
		if e[i] == FREE:
			known[at + STEPS[i]] = true

# Whether there's something new to see from this square: a step on is unknown. A pocket of one square, with
# nothing unknown round it, isn't worth a walk: it counts as seen.
func edge_of_known(p: Vector2i, kind := FREE) -> bool:
	var e := edges(p)
	for i in 8:
		if e[i] != kind or (kind != FREE and i >= 4):  # a door is gone through straight
			continue
		var q: Vector2i = p + STEPS[i]
		if known.has(q):
			continue
		if kind != FREE:
			return true
		var eq := edges(q)
		var more := false
		for j in 4:
			if eq[j] != WALL and not known.has(q + STEPS[j]):
				more = true
		if more:
			return true
		known[q] = true
	return false

# Where to next: {to, path [squares], kind (FREE, DOOR, LOCK), door (its index in the walls)}, {} when
# there's nothing left. from: whoever goes first. others: rects nobody can stop on; foes: nobody goes through.
# o: {look, door}: what an unseen corner and a shut door cost on top of the walk, by the leader's way (a
# locked one always comes last).
func next(from: Vector2i, others := [], foes := [], o := {}) -> Dictionary:
	var extra := {FREE: float(o.get("look", 0.0)), DOOR: float(o.get("door", 3.0)), LOCK: 1000.0}
	var d := {from: 0}
	var back := {}
	var q := [from]
	var head := 0
	var best := {}
	var best_v := INF
	var taken := {}
	for r in others:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				taken[Vector2i(x, y)] = true
	var shut := {}
	for r in foes:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				shut[Vector2i(x, y)] = true
	while head < q.size():
		var p: Vector2i = q[head]
		head += 1
		if float(d[p]) >= best_v:
			break
		if not taken.has(p) and not shut.has(p):
			for kind in [FREE, DOOR, LOCK]:
				var v: float = float(d[p]) + float(extra[kind])
				if v >= best_v or not edge_of_known(p, kind):
					continue
				var k := -1
				if kind != FREE:
					k = _door_by(p, kind)
					if k < 0:
						continue
				best_v = v
				best = {"to": p, "kind": kind, "door": k}
		var e := edges(p)
		for i in 8:
			if e[i] >= LOCK:
				continue
			var n: Vector2i = p + STEPS[i]
			if d.has(n) or not known.has(n) or shut.has(n):
				continue
			d[n] = int(d[p]) + 1
			back[n] = p
			q.append(n)
	if best.is_empty():
		return {}
	var path := []
	var at: Vector2i = best.to
	while at != from:
		path.push_front(at)
		at = back[at]
	best["path"] = path
	return best

# The way to somebody they've seen, over squares they know, to beside them: as next() gives it (a shut door
# between the two is opened from here), {} with no way (a river, a wall, a lock).
func way_to(from: Vector2i, r: Rect2i) -> Dictionary:
	var back := {from: from}
	var q := [from]
	var head := 0
	while head < q.size():
		var p: Vector2i = q[head]
		head += 1
		var e := edges(p)
		for i in 8:
			var n: Vector2i = p + STEPS[i]
			if e[i] >= LOCK or not known.has(n) or back.has(n):
				continue
			if not r.has_point(n):
				back[n] = p
				q.append(n)
				continue
			var out := {"to": p, "path": [], "kind": int(e[i]), "door": -1}
			if e[i] == DOOR:
				var ks := Walls.doors_on(_walls, p, n)
				out.door = ks[0] if ks.size() else -1
			while p != from:
				out.path.push_front(p)
				p = back[p]
			return out
	return {}

# The shut door beside this square with something unseen behind it, not one that beat them already.
func _door_by(p: Vector2i, kind: int) -> int:
	var e := edges(p)
	for i in 4:
		if e[i] != kind or known.has(p + STEPS[i]):
			continue
		for k in Walls.doors_on(_walls, p, p + STEPS[i]):
			if Walls.locked(_walls[k]) == (kind == LOCK) and not secret(_walls[k]) and not stuck.has(door_key(_walls[k])):
				return k
	return -1

# How much of what can be walked to from here they've seen, every door open, secret ones too: 0 to 1.
func share(from: Vector2i, list: Array) -> float:
	var open := list.filter(func(w): return w is Dictionary and str(w.get("k", "")) != "door")
	var by := Walls.by_square(open, cols, rows)
	var got := {from: true}
	var q := [from]
	var head := 0
	var n := 0
	while head < q.size():
		var p: Vector2i = q[head]
		head += 1
		n += 1 if known.has(p) else 0
		for i in 4:
			var x: Vector2i = p + STEPS[i]
			if got.has(x) or not _inside(x) or Walls.nogo_hits(_nogo, x, 1) or Walls.blocks_by(by, p, x):
				continue
			got[x] = true
			q.append(x)
	return float(n) / maxf(1.0, got.size())
