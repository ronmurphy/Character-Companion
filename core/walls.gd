# Walls, doors and windows on a map (the user, 2026-12-10: "walls, doors, light sources ... a
# simple reveal room button"; mockups/shots/app/dm-tools.jpg 1). The DM draws them along the
# picture's walls, corner to corner of the grid; they're kept with the map (rec.walls) and sent to
# every screen. A wall, a window and a closed door stop a step; an open door doesn't. Only the
# DM's screen draws them.
# A wall: {"a": [c, r], "b": [c, r], "k": "wall" | "door" | "window", "open": bool}, in squares,
# on grid corners (a square's top-left corner is c, r).
extends RefCounted

const KINDS := ["wall", "door", "window"]

static func of(rec: Dictionary) -> Array:
	return rec.get("walls", []) if rec.get("walls") is Array else []

static func a_of(w: Dictionary) -> Vector2:
	return Vector2(float(w.a[0]), float(w.a[1]))

static func b_of(w: Dictionary) -> Vector2:
	return Vector2(float(w.b[0]), float(w.b[1]))

static func make(a: Vector2i, b: Vector2i, kind := "wall") -> Dictionary:
	return {"a": [a.x, a.y], "b": [b.x, b.y], "k": kind if kind in KINDS else "wall", "open": false}

# A list as it came over the network: only well-formed walls, at most 2000.
static func clean(list) -> Array:
	var out := []
	if not (list is Array):
		return out
	for w in list:
		if out.size() >= 2000:
			break
		if not (w is Dictionary) or not (w.get("a") is Array) or not (w.get("b") is Array) or (w.a as Array).size() != 2 or (w.b as Array).size() != 2:
			continue
		var x := make(Vector2i(int(w.a[0]), int(w.a[1])), Vector2i(int(w.b[0]), int(w.b[1])), str(w.get("k", "wall")))
		x.open = w.get("open", false) == true
		if x.a != x.b:
			out.append(x)
	return out

# Whether a wall stops a step or a look (an open door doesn't).
static func shut(w: Dictionary) -> bool:
	return not (str(w.get("k", "wall")) == "door" and w.get("open", false) == true)

# Does a step from square `from` to `to` (a creature n squares on a side) cross a wall? The line
# between their middles; touching a wall's end counts, so nobody slips diagonally past a corner.
static func blocks(walls: Array, from: Vector2i, to: Vector2i, n := 1) -> bool:
	if walls.is_empty():
		return false
	var p := Vector2(from) + Vector2.ONE * (n * 0.5)
	var q := Vector2(to) + Vector2.ONE * (n * 0.5)
	for w in walls:
		if w is Dictionary and shut(w) and _cross(p, q, a_of(w), b_of(w)):
			return true
	return false

static func _cross(p: Vector2, q: Vector2, a: Vector2, b: Vector2) -> bool:
	var d1 := (q - p).cross(a - p)
	var d2 := (q - p).cross(b - p)
	var d3 := (b - a).cross(p - a)
	var d4 := (b - a).cross(q - a)
	var e := 0.0001
	if ((d1 > e and d2 < -e) or (d1 < -e and d2 > e)) and ((d3 > e and d4 < -e) or (d3 < -e and d4 > e)):
		return true
	# Touching: an end of the wall on the step (a corner it can't slip past).
	return (absf(d1) <= e and _on(p, q, a)) or (absf(d2) <= e and _on(p, q, b))

static func _on(p: Vector2, q: Vector2, x: Vector2) -> bool:
	return x.x >= minf(p.x, q.x) - 0.0001 and x.x <= maxf(p.x, q.x) + 0.0001 and x.y >= minf(p.y, q.y) - 0.0001 and x.y <= maxf(p.y, q.y) + 0.0001

# Squares reachable from `from` in up to `steps` steps (any of 8 ways) without crossing a wall:
# {Vector2i: steps}. cols, rows: the grid (0: no edge).
static func reach(walls: Array, from: Vector2i, steps: int, cols := 0, rows := 0, n := 1) -> Dictionary:
	var got := {from: 0}
	var q := [from]
	var head := 0
	while head < q.size():
		var at: Vector2i = q[head]
		head += 1
		if int(got[at]) >= steps:
			continue
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var nx := at + Vector2i(dx, dy)
				if (dx == 0 and dy == 0) or got.has(nx) or nx.x < 0 or nx.y < 0:
					continue
				if (cols > 0 and nx.x + n > cols) or (rows > 0 and nx.y + n > rows):
					continue
				if blocks(walls, at, nx, n):
					continue
				got[nx] = int(got[at]) + 1
				q.append(nx)
	return got

# Steps from one square to another around the walls (a walk, for the turn's feet): the straight
# count when there are none; -1 when the walls shut it off (none within three times as far).
static func walk_steps(walls: Array, from: Vector2i, to: Vector2i, cols := 0, rows := 0, n := 1) -> int:
	var straight := maxi(absi(to.x - from.x), absi(to.y - from.y))
	if walls.is_empty():
		return straight
	var got := reach(walls, from, straight * 3 + 4, cols, rows, n)
	return int(got.get(to, -1))

# The nearest grid corner to a point in squares.
static func corner(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x), roundi(p.y))

# The wall nearest a point (in squares), within `tol` squares: its index, or -1.
static func at_point(walls: Array, p: Vector2, tol := 0.3) -> int:
	var best := -1
	var best_d := tol
	for i in walls.size():
		var w = walls[i]
		if not (w is Dictionary):
			continue
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a_of(w), b_of(w)))
		if d <= best_d:
			best_d = d
			best = i
	return best

# "14 walls · 1 door (closed)": what the DM's panel says about the map.
static func summary(walls: Array) -> String:
	var n := {"wall": 0, "door": 0, "window": 0}
	var open := 0
	for w in walls:
		if w is Dictionary:
			var k := str(w.get("k", "wall"))
			n[k] = int(n.get(k, 0)) + 1
			if k == "door" and w.get("open", false) == true:
				open += 1
	if walls.is_empty():
		return "No walls yet"
	var parts := ["%d wall%s" % [n.wall, "" if n.wall == 1 else "s"]]
	if n.door > 0:
		parts.append("%d door%s (%s)" % [n.door, "" if n.door == 1 else "s", "%d open" % open if open else "closed"])
	if n.window > 0:
		parts.append("%d window%s" % [n.window, "" if n.window == 1 else "s"])
	return " · ".join(parts)
