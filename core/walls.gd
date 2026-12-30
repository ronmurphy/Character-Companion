# Walls, doors and windows on a map (the user, 2026-12-10: "walls, doors, light sources ... a
# simple reveal room button"; mockups/shots/app/dm-tools.jpg 1). The DM draws them along the
# picture's walls (ui/dm_strip.gd: Box, Shape, Round; a door dragged along a wall splits it, the
# user's idea); they're kept with the map (rec.walls, rec.rooms) and sent to every screen. A wall,
# a window and a closed door stop a step; an open door doesn't. Only the DM's screen draws them.
# A wall: {"a": [c, r], "b": [c, r], "k": "wall" | "door" | "window", "open": bool, "room": id (a
# room's own)}, in squares: on grid corners, except a round room's (anywhere, to 0.01); a square's
# top-left corner is c, r.
# A room: {"id": "rm…", "pts": [[c, r], …] (its outline, in order), "shown": bool (revealed to
# the players, for the fog)}.
extends RefCounted

const KINDS := ["wall", "door", "window"]
const WALL_TEX_IDS := ["auto", "stone", "cavern", "tavern", "brick", "marble", "wood"]
const DOOR_TEX_IDS := ["oak", "iron", "rustic", "grate", "secret"]
const MOST_PTS := 512  # a room's corners at most (rooms merged from round ones have many)
const MANY_PTS := 200  # past this, the strip says how many (the user: "make the user aware of this")

static func of(rec: Dictionary) -> Array:
	return rec.get("walls", []) if rec.get("walls") is Array else []

static func wall_tex(rec: Dictionary) -> String:
	var v := str(rec.get("wall_tex", "auto"))
	return v if v in WALL_TEX_IDS else "auto"

static func door_tex(rec: Dictionary) -> String:
	var v := str(rec.get("door_tex", "oak"))
	return v if v in DOOR_TEX_IDS else "oak"

static func seg_tex(w: Dictionary) -> String:
	var v := str(w.get("tex", ""))
	if str(w.get("k", "wall")) == "door":
		return v if v in DOOR_TEX_IDS else ""
	return v if (v in WALL_TEX_IDS and v != "auto") else ""

static func room_wall_tex(room: Dictionary) -> String:
	var v := str(room.get("wall_tex", ""))
	return v if (v in WALL_TEX_IDS and v != "auto") else ""

static func is_grate_door(w: Dictionary, def_door_tex := "") -> bool:
	if str(w.get("k", "")) != "door":
		return false
	var dt := seg_tex(w)
	return (dt if dt != "" else def_door_tex) == "grate"

static func a_of(w: Dictionary) -> Vector2:
	return Vector2(float(w.a[0]), float(w.a[1]))

static func b_of(w: Dictionary) -> Vector2:
	return Vector2(float(w.b[0]), float(w.b[1]))

# A number as kept: to 0.01, whole ones as whole numbers (so the file stays tidy).
static func _n(x: float) -> Variant:
	var v := snappedf(x, 0.01)
	return int(roundf(v)) if is_equal_approx(v, roundf(v)) else v

static func make(a, b, kind := "wall") -> Dictionary:
	var pa := Vector2(a)
	var pb := Vector2(b)
	return {"a": [_n(pa.x), _n(pa.y)], "b": [_n(pb.x), _n(pb.y)], "k": kind if kind in KINDS else "wall", "open": false}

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
		var pa := Vector2(float(w.a[0]), float(w.a[1]))
		var pb := Vector2(float(w.b[0]), float(w.b[1]))
		if not (pa.is_finite() and pb.is_finite()) or absf(pa.x) + absf(pa.y) + absf(pb.x) + absf(pb.y) > 400000.0:
			continue
		var x := make(pa, pb, str(w.get("k", "wall")))
		x.open = w.get("open", false) == true
		_keep_lock(x, w)
		if w.get("room") is String and str(w.room) != "":
			x["room"] = str(w.room).left(24)
		var stex := seg_tex(w)
		if stex != "":
			x["tex"] = stex
			if str(x.get("k", "wall")) != "door" and w.get("solo", false) == true:
				x["solo"] = true
		if x.a != x.b:
			out.append(x)
	return out

# Whether a wall stops a step or a look (an open door doesn't).
static func shut(w: Dictionary) -> bool:
	return not (str(w.get("k", "wall")) == "door" and w.get("open", false) == true)

# A locked door (the DM's map menu on its knob; the user, 2026-12-10): a monster doesn't open it
# (doors_open). Kept only when true, so the file stays tidy.
static func locked(w: Dictionary) -> bool:
	return str(w.get("k", "wall")) == "door" and w.get("locked", false) == true

# A door's lock, kept as it goes over the network and through a cut: locked, the side a player
# locked it from (lock_side ±1: a bolt, unlocked from that side with no check; core/checks.gd), and
# its own DC (the DM's, for picking the lock, forcing it or bashing it; none: the check's own).
static func _keep_lock(x: Dictionary, w: Dictionary) -> void:
	if locked(w):
		x["locked"] = true
		if int(w.get("lock_side", 0)) in [-1, 1]:
			x["lock_side"] = int(w.lock_side)
	if str(x.get("k", "")) == "door" and (w.get("dc") is int or w.get("dc") is float):
		x["dc"] = clampi(int(w.dc), 1, 40)
	if str(x.get("k", "")) == "door" and w.get("found", false) == true:
		x["found"] = true

# A secret door that's shut (the DM's Secret look, its own or the map's): to a player it's wall. No outline, no
# card, no mark: the 3D view already hid it, the 2D map drew it in gold like any door (2026-12-27). Not one a player
# shut themselves ("found", core/checks.gd apply): they know where it is, and can open it again.
static func secret_shut(w: Dictionary, def_door_tex := "") -> bool:
	if str(w.get("k", "")) != "door" or not shut(w) or w.get("found", false) == true:
		return false
	var look := seg_tex(w)
	return (look if look != "" else def_door_tex) == "secret"

# The wall that piece i runs on into, in a straight line ({} none): a shut secret door looks like that one.
static func runs_on(walls: Array, i: int) -> Dictionary:
	var a := a_of(walls[i])
	var b := b_of(walls[i])
	var u := (b - a).normalized()
	for j in walls.size():
		if j == i or not (walls[j] is Dictionary) or str(walls[j].get("k", "wall")) != "wall":
			continue
		var xa := a_of(walls[j])
		var xb := b_of(walls[j])
		if absf(u.cross(xa - a)) <= 0.02 and absf(u.cross(xb - a)) <= 0.02 and minf(minf(xa.distance_to(a), xa.distance_to(b)), minf(xb.distance_to(a), xb.distance_to(b))) <= 0.02:
			return walls[j]
	return {}

# Which side of a door (or any wall) a point is on, in squares: 1 or -1 (0: on its line).
static func side_of(w: Dictionary, p: Vector2) -> int:
	var a := a_of(w)
	var cr := (b_of(w) - a).cross(p + HAIR - a)
	return 0 if absf(cr) < 0.0001 else (1 if cr > 0 else -1)

# Whether a creature in rect r (squares) stands beside a door: its middle near the door's line,
# side by side or at a corner of the doorway, not a square away.
static func beside(w: Dictionary, r: Rect2i) -> bool:
	var mid := Vector2(r.position) + Vector2(r.size) / 2.0
	var q := Geometry2D.get_closest_point_to_segment(mid, a_of(w), b_of(w))
	return mid.distance_to(q) <= r.size.x * 0.5 + 0.75

# Does a step from square `from` to `to` (a creature n squares on a side) cross a wall? The line
# between their middles; touching a wall's end counts, so nobody slips diagonally past a corner.
# A bigger body (Large 2, Huge 3, Gargantuan 4): each of its squares takes the same step, tested as
# a Medium creature's (a 2x2 or 4x4 body's middle sits on a grid line, right on a wall, and slid
# along it; a 3x3's middle line missed walls under the rest of it: Duet's code check, 2026-12-17),
# and it can't end with a wall running through it, unless it already stood over that wall.
static func blocks(walls: Array, from: Vector2i, to: Vector2i, n := 1, edges := false) -> bool:
	if walls.is_empty():
		return false
	if n <= 1:
		return line_blocked(walls, Vector2(from) + Vector2.ONE * 0.5, Vector2(to) + Vector2.ONE * 0.5, edges)
	var d := to - from
	for y in n:
		for x in n:
			var s := Vector2(from + Vector2i(x, y)) + Vector2.ONE * 0.5
			if line_blocked(walls, s, s + Vector2(d), edges):
				return true
	if _splits(walls, to, n, edges):
		for w in walls:
			if w is Dictionary and _splits([w], to, n, edges) and not _splits([w], from, n, edges):
				return true
	return false

# Whether a wall runs between two squares of a body n squares on a side, its top-left at `at`.
static func _splits(walls: Array, at: Vector2i, n: int, edges := false) -> bool:
	for y in n:
		for x in n:
			var c := Vector2(at + Vector2i(x, y)) + Vector2.ONE * 0.5
			if x + 1 < n and line_blocked(walls, c, c + Vector2.RIGHT, edges):
				return true
			if y + 1 < n and line_blocked(walls, c, c + Vector2.DOWN, edges):
				return true
	return false

# Whether the line between two points (in squares) crosses a wall, a window or a shut door (edges:
# an open door too).
static func line_blocked(walls: Array, p: Vector2, q: Vector2, edges := false) -> bool:
	var lo := Vector2(minf(p.x, q.x), minf(p.y, q.y)) - Vector2.ONE * 0.005
	var hi := Vector2(maxf(p.x, q.x), maxf(p.y, q.y)) + Vector2.ONE * 0.005
	for w in walls:
		if not (w is Dictionary):
			continue
		var a := a_of(w)
		var b := b_of(w)
		# Far from the step: no need to look closer (a map can have hundreds of pieces).
		if maxf(a.x, b.x) < lo.x or minf(a.x, b.x) > hi.x or maxf(a.y, b.y) < lo.y or minf(a.y, b.y) > hi.y:
			continue
		if (edges or shut(w)) and _cross(p, q, a, b):
			return true
	return false

# A point lying right on a wall's line counts as on one side of it, always the same one (left of an upright wall,
# below a level one): everything is worked out from a hair that way. Walls through the middle of the squares have
# every middle beside them on their line: a step onto it, then one off the other side, crossed neither time, so
# everybody walked through and shot into both rooms from there (the user, 2026-12-25: "flat out ignore walls").
const HAIR := Vector2(-0.003, 0.002)

static func _cross(p0: Vector2, q0: Vector2, a: Vector2, b: Vector2) -> bool:
	var p := p0 + HAIR
	var v := q0 - p0
	var d1 := v.cross(a - p)
	var d2 := v.cross(b - p)
	var near := 0.004 * 0.004 * v.length_squared()
	if d1 * d1 <= near and d2 * d2 <= near:
		return false  # it runs along the wall, whose pieces join on the way: a passage as wide as the body
	if (d1 >= 0.0) != (d2 >= 0.0):
		var n := b - a
		if (n.cross(p - a) >= 0.0) != (n.cross(p + v - a) >= 0.0):
			return true
	# Touching: an end of the wall on the step (a corner it can't slip past). Not one where the step starts or ends:
	# a door's frame, or a room's corner, in the middle of a square would shut that square.
	return (d1 * d1 <= near and _on(p, v, a)) or (d2 * d2 <= near and _on(p, v, b))

static func _on(p: Vector2, v: Vector2, x: Vector2) -> bool:
	var along := v.dot(x - p)
	return along > 0.0 and along < v.length_squared() and p.distance_squared_to(x) > 0.0004 and (p + v).distance_squared_to(x) > 0.0004

# Squares reachable from `from` in up to `steps` steps (any of 8 ways) without crossing a wall:
# {Vector2i: steps}. cols, rows: the grid (0: no edge). foot: what the ground costs (core/footing.gd): the steps are then
# squares of movement, a rough one more of them ("if a square costs extra movement, … you must have enough movement left
# to pay for entering it", SRD 5.1), and a closed one isn't entered.
static func reach(walls: Array, from: Vector2i, steps: int, cols := 0, rows := 0, n := 1, nogo := {}, foot := {}) -> Dictionary:
	return _spread(walls, from, steps, cols, rows, n, nogo, foot).got

# The search behind reach and walk, the cheapest squares first. What a square costs is the same from every side, so
# the first way found to it is a cheapest one. to: it stops when it gets there. {got: {square: cost}, prev: {square: the one before}}.
static func _spread(walls: Array, from: Vector2i, most: int, cols: int, rows: int, n: int, nogo: Dictionary, foot: Dictionary, to := Vector2i(-1, -1)) -> Dictionary:
	var plain := maxi(1, int(foot.get("a", 1)))
	var slow := maxi(plain, int(foot.get("b", 2)))
	var rough: Dictionary = foot.get("rough", {})
	var shut_sq: Dictionary = foot.get("shut", {})
	var got := {from: 0}
	var prev := {}
	var by := [[from]]  # by[c]: the squares that cost c
	var c := 0
	while c < by.size():
		for at in by[c]:
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var nx: Vector2i = at + Vector2i(dx, dy)
					if (dx == 0 and dy == 0) or got.has(nx) or nx.x < 0 or nx.y < 0:
						continue
					if (cols > 0 and nx.x + n > cols) or (rows > 0 and nx.y + n > rows):
						continue
					var cost := c + plain + (slow - plain) * slow_at(rough, nx, n)
					if cost > most or nogo_hits(nogo, nx, n) or nogo_hits(shut_sq, nx, n) or blocks(walls, at, nx, n):
						continue
					got[nx] = cost
					prev[nx] = at
					if nx == to:
						return {"got": got, "prev": prev}
					while by.size() <= cost:
						by.append([])
					by[cost].append(nx)
		c += 1
	return {"got": got, "prev": prev}

# Steps from one square to another around the walls (a walk, for the turn's feet): the straight
# count when there are none; -1 when the walls shut it off (none within three times as far).
static func walk_steps(walls: Array, from: Vector2i, to: Vector2i, cols := 0, rows := 0, n := 1, nogo := {}) -> int:
	return int(walk(walls, from, to, cols, rows, n, nogo).get("steps", -1))

# The cheapest walk there: {steps, rough (how many of them are rough), cost (in squares of movement)}, {} when it's
# shut off. foot: as reach. way: filled with its squares after `from`, when it had to look for one (walk_path).
static func walk(walls: Array, from: Vector2i, to: Vector2i, cols := 0, rows := 0, n := 1, nogo := {}, foot := {}, way := []) -> Dictionary:
	var plain := maxi(1, int(foot.get("a", 1)))
	var straight := maxi(absi(to.x - from.x), absi(to.y - from.y))
	var rough: Dictionary = foot.get("rough", {})
	if straight == 0 or (walls.is_empty() and nogo.is_empty() and rough.is_empty() and (foot.get("shut", {}) as Dictionary).is_empty()):
		return {"steps": straight, "rough": 0, "cost": straight * plain}
	var most := (straight * 3 + 4) * (plain if rough.is_empty() else maxi(plain, int(foot.get("b", 2))) * 2)
	var s := _spread(walls, from, most, cols, rows, n, nogo, foot, to)
	if not s.got.has(to):
		return {}
	var out := {"steps": 0, "rough": 0, "cost": int(s.got[to])}
	var at := to
	while at != from:
		way.push_front(at)
		out.steps += 1
		out.rough += slow_at(rough, at, n)
		at = s.prev[at]
	return out

# The squares of that walk, after `from`: straight, diagonal first, when that costs no more; else the way round it counts.
# [] when it's shut off.
static func walk_path(walls: Array, from: Vector2i, to: Vector2i, cols := 0, rows := 0, n := 1, nogo := {}, foot := {}) -> Array:
	var way := []
	var w := walk(walls, from, to, cols, rows, n, nogo, foot, way)
	if w.is_empty():
		return []
	var path := []
	var at := from
	var open := true
	while at != to:
		var nx := at + Vector2i(signi(to.x - at.x), signi(to.y - at.y))
		open = open and not (nogo_hits(nogo, nx, n) or nogo_hits(foot.get("shut", {}), nx, n) or blocks(walls, at, nx, n))
		path.append(nx)
		at = nx
	if open and path_cost(path, n, foot) <= int(w.cost):
		return path
	return way

# What a path (the squares stepped onto) costs, in squares of movement. foot: as reach.
static func path_cost(path: Array, n := 1, foot := {}) -> int:
	var out := 0
	for q in path:
		out += maxi(1, int(foot.get("b", 2))) if nogo_hits(foot.get("rough", {}), q, n) else maxi(1, int(foot.get("a", 1)))
	return out

# The walls with every door open but a locked one (copies; the list given stays as it is): a
# monster's walk goes through a shut door, opening it on its way (the user, 2026-12-10: "check through a door and to
# use it / walk through"); the map tool's areas (the drawing, not the moment).
# all: a locked one too (a monster that bashes it; core/checks.gd).
static func doors_open(walls: Array, all := false) -> Array:
	var out := []
	for w in walls:
		if w is Dictionary:
			var x: Dictionary = w.duplicate()
			if str(x.get("k", "wall")) == "door" and (all or not locked(x)):
				x["open"] = true
			out.append(x)
	return out

# The shut doors a step crosses (from `from` to `to`, a creature n squares on a side): their
# indices in walls.
static func doors_on(walls: Array, from: Vector2i, to: Vector2i, n := 1) -> Array:
	var out := []
	for k in walls.size():
		var w = walls[k]
		if w is Dictionary and str(w.get("k", "wall")) == "door" and shut(w) and blocks([w], from, to, n):
			out.append(k)
	return out

# Where a creature in rect `a` reaches one in rect `b` (reach: squares, 1 = side by side) with
# nothing in between: a square of each, within reach, the line between their middles crossing no
# wall, window or shut door (the user, 2026-12-10: bandits attacked Eri from "the other side of the
# wall"). [a's square, b's square], or [] when every way is walled off or too far.
static func reach_line(walls: Array, a: Rect2i, b: Rect2i, reach: int) -> Array:
	walls = clear_of(walls, [a, b])
	var best := []
	var best_d := 1 << 30
	for ay in range(a.position.y, a.end.y):
		for ax in range(a.position.x, a.end.x):
			for by in range(b.position.y, b.end.y):
				for bx in range(b.position.x, b.end.x):
					var p := Vector2i(ax, ay)
					var q := Vector2i(bx, by)
					var d := maxi(absi(p.x - q.x), absi(p.y - q.y))
					if d > reach or d >= best_d or blocks(walls, p, q):
						continue
					best = [p, q]
					best_d = d
	return best

# Whether anything of rect b is seen from rect a: 5e's cover on a grid, a line from a corner of
# your space to a corner of theirs; behind a wall (total cover) only when every line is blocked (the
# user, 2026-12-10: a monster just round a corner isn't hidden). The corners are pulled in a little,
# so one lying on a wall doesn't see along it. windows: a window lets it through (a ranged attack or
# a spell; a melee reach doesn't go through one).
static func sees(walls: Array, a: Rect2i, b: Rect2i, windows := false) -> bool:
	if walls.is_empty():
		return true
	return sees_past(look_ends(clear_of(walls, [a, b]), windows), a, b)

# The walls that stop a look, as pairs of ends: worked out once, then sees_past for square after square.
static func look_ends(walls: Array, windows := false) -> PackedVector2Array:
	var ends := PackedVector2Array()
	for w in walls:
		if w is Dictionary and shut(w) and (not windows or stops_light(w)):
			ends.append(a_of(w))
			ends.append(b_of(w))
	return ends

static func sees_past(ends: PackedVector2Array, a: Rect2i, b: Rect2i) -> bool:
	# Only the walls between the two: a dungeon has hundreds.
	var lo := Vector2(mini(a.position.x, b.position.x), mini(a.position.y, b.position.y))
	var hi := Vector2(maxi(a.end.x, b.end.x), maxi(a.end.y, b.end.y))
	var near := PackedVector2Array()
	for i in range(0, ends.size(), 2):
		var wa := ends[i]
		var wb := ends[i + 1]
		if (wa.x < lo.x and wb.x < lo.x) or (wa.x > hi.x and wb.x > hi.x) or (wa.y < lo.y and wb.y < lo.y) or (wa.y > hi.y and wb.y > hi.y):
			continue
		near.append(wa)
		near.append(wb)
	if near.is_empty():
		return true
	var qs := _own(near, b)
	for p in _own(near, a):
		for q in qs:
			if not _cut(near, p, q):
				return true
	return false

static func _cut(ends: PackedVector2Array, p: Vector2, q: Vector2) -> bool:
	for i in range(0, ends.size(), 2):
		if _cross(p, q, ends[i], ends[i + 1]):
			return true
	return false

# The points of a space on its middle's side of the walls: a wall through a square leaves the rest of it in the
# next room, and nobody looks out of there, or is hit there.
static func _own(ends: PackedVector2Array, r: Rect2i) -> PackedVector2Array:
	var pts := _look_pts(r)
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size()):
		if not _cut(ends, pts[0], pts[i]):
			out.append(pts[i])
	return out

# Whether a spell can start at a point (a corner of the grid) from a's space: a clear line to it, "a clear path to the
# target" in both years. A point on a wall is on the near side of it. windows: as sees.
static func sees_point(walls: Array, a: Rect2i, at: Vector2, windows := false) -> bool:
	return sees_spot(look_ends(walls, windows), a, at)

static func sees_spot(ends: PackedVector2Array, a: Rect2i, at: Vector2) -> bool:
	var to := _off(ends, Vector2(a.position) + Vector2(a.size) / 2.0, at)
	for p in _own(ends, a):
		if not _cut(ends, p, to):
			return true
	return false

# A point lying on a wall, a little off it, to the side of mid (the caster's middle). Any other: as it is.
static func _off(ends: PackedVector2Array, mid: Vector2, at: Vector2) -> Vector2:
	mid += HAIR
	var out := at
	for i in range(0, ends.size(), 2):
		if Geometry2D.get_closest_point_to_segment(out, ends[i], ends[i + 1]).distance_to(out) < 0.05:
			var n := (ends[i + 1] - ends[i]).orthogonal().normalized()
			out += n * (0.1 if n.dot(mid - ends[i]) >= 0.0 else -0.1)
	return out

# Where a spell aimed at `at` from a's space starts: there, or "on the near side of that obstruction" (both years)
# when a wall stops every line to it.
static func near_side(walls: Array, a: Rect2i, at: Vector2, windows := false) -> Vector2:
	if walls.is_empty():
		return at
	var ends := look_ends(walls, windows)
	var mid := Vector2(a.position) + Vector2(a.size) / 2.0
	if sees_spot(ends, a, at):
		return _off(ends, mid, at)
	var best := at
	for i in range(0, ends.size(), 2):
		if not _cross(mid, at, ends[i], ends[i + 1]):
			continue  # (one she stands on the line of is behind her)
		var x = Geometry2D.segment_intersects_segment(mid + HAIR, at + HAIR, ends[i], ends[i + 1])
		if x is Vector2 and (x as Vector2).distance_to(mid) < best.distance_to(mid):
			best = x
	return best + (mid - best).limit_length(0.1)

static func _look_pts(r: Rect2i) -> PackedVector2Array:
	var lo := Vector2(r.position) + Vector2.ONE * 0.1
	var hi := Vector2(r.end) - Vector2.ONE * 0.1
	return PackedVector2Array([Vector2(r.position) + Vector2(r.size) / 2.0, lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)])

static func in_reach(walls: Array, a: Rect2i, b: Rect2i, reach: int) -> bool:
	if walls.is_empty():
		var dx := maxi(0, maxi(b.position.x - (a.end.x - 1), a.position.x - (b.end.x - 1)))
		var dy := maxi(0, maxi(b.position.y - (a.end.y - 1), a.position.y - (b.end.y - 1)))
		return maxi(dx, dy) <= reach
	return not reach_line(walls, a, b, reach).is_empty()

# The walls sorted into the squares they touch, so a search looks only at those near a step (a big
# map has hundreds of pieces: round rooms): {Vector2i: [wall…]}. cols / rows: the grid (0: no edge).
static func by_square(walls: Array, cols := 0, rows := 0) -> Dictionary:
	var by := {}
	for w in walls:
		if not (w is Dictionary):
			continue
		var a := a_of(w)
		var b := b_of(w)
		var x0 := floori(minf(a.x, b.x) - 0.01)
		var x1 := floori(maxf(a.x, b.x) + 0.01)
		var y0 := floori(minf(a.y, b.y) - 0.01)
		var y1 := floori(maxf(a.y, b.y) + 0.01)
		if cols > 0:
			x0 = maxi(-1, x0)
			x1 = mini(cols, x1)
		if rows > 0:
			y0 = maxi(-1, y0)
			y1 = mini(rows, y1)
		for cx in range(x0, x1 + 1):
			for cy in range(y0, y1 + 1):
				var k := Vector2i(cx, cy)
				if not by.has(k):
					by[k] = []
				by[k].append(w)
	return by

# blocks, looking only at the walls near the step (by_square): the squares both ends cover.
static func blocks_by(by: Dictionary, from: Vector2i, to: Vector2i, n := 1) -> bool:
	if by.is_empty():
		return false
	var near := []  # a wall in two of the squares is looked at twice: no harm
	for cy in range(mini(from.y, to.y), maxi(from.y, to.y) + n):
		for cx in range(mini(from.x, to.x), maxi(from.x, to.x) + n):
			near.append_array(by.get(Vector2i(cx, cy), []))
	return near.size() > 0 and blocks(near, from, to, n)

# The map cut into areas a walk can't cross between (any of 8 ways, as reach): {square: area
# number}, every square of the grid. open_doors: a door counts as a way through, shut or not (the
# map's drawing, not the moment). The walls are sorted into the squares they touch first, so a big
# map stays quick.
static func areas(walls: Array, cols: int, rows: int, open_doors := true) -> Dictionary:
	var ws := doors_open(walls) if open_doors else walls.filter(func(w): return w is Dictionary)
	var by := by_square(ws, cols, rows)
	var out := {}
	var n := 0
	for y in rows:
		for x in cols:
			var seed := Vector2i(x, y)
			if out.has(seed):
				continue
			out[seed] = n
			var q := [seed]
			var head := 0
			while head < q.size():
				var at: Vector2i = q[head]
				head += 1
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						var nx := at + Vector2i(dx, dy)
						if (dx == 0 and dy == 0) or out.has(nx) or nx.x < 0 or nx.y < 0 or nx.x >= cols or nx.y >= rows:
							continue
						if blocks_by(by, at, nx):
							continue
						out[nx] = n
						q.append(nx)
			n += 1
	return out

# ---------- no-go squares (the user, 2026-12-10: the bandits "wanting to jump in the river to get
# to eri"; "an 'invisible block' that basically say 'look, you can't go this way, pathfind some
# other way'") ----------
# Squares a monster's walk goes round: Move, a melee attack's walk-in, its blue squares on its
# turn. The DM puts them down and takes them away; the players never see them. rec["nogo"]: [[c, r]…].
const NOGO_MOST := 20000

static func nogo_of(rec: Dictionary) -> Dictionary:
	var out := {}
	if rec.get("nogo") is Array:
		for q in rec.nogo:
			if q is Array and q.size() >= 2:
				out[Vector2i(int(q[0]), int(q[1]))] = true
	return out

static func clean_nogo(list) -> Array:
	var out := []
	var seen := {}
	if not (list is Array):
		return out
	for q in list:
		if not (q is Array) or q.size() < 2 or not (typeof(q[0]) in [TYPE_INT, TYPE_FLOAT]) or not (typeof(q[1]) in [TYPE_INT, TYPE_FLOAT]):
			continue
		var v := Vector2i(int(q[0]), int(q[1]))
		if v.x < 0 or v.y < 0 or seen.has(v):
			continue
		seen[v] = true
		out.append([v.x, v.y])
		if out.size() >= NOGO_MOST:
			break
	return out

# Rough ground (the user's pick A, 2026-12-25: a brush beside No-go): each square costs double (core/footing.gd). The
# DM paints it; everyone sees it. rec["rough"]: [[c, r]…], kept as the no-go squares are.
static func rough_of(rec: Dictionary) -> Dictionary:
	return nogo_of({"nogo": rec.get("rough")})

# Whether a token n squares wide standing at `at` would cover a no-go square.
static func nogo_hits(nogo: Dictionary, at: Vector2i, n := 1) -> bool:
	if nogo.is_empty():
		return false
	for dx in n:
		for dy in n:
			if nogo.has(at + Vector2i(dx, dy)):
				return true
	return false

# How many squares of movement more a token n squares wide pays there: 0, 1 on rough ground, 3 in a Wall of Thorns (its
# value in rough, where it has one).
static func slow_at(rough: Dictionary, at: Vector2i, n := 1) -> int:
	var out := 0
	if not rough.is_empty():
		for dx in n:
			for dy in n:
				if rough.has(at + Vector2i(dx, dy)):
					var v = rough[at + Vector2i(dx, dy)]
					out = maxi(out, v if v is int else 1)
	return out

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

# "14 walls · 1 door (closed) · 2 rooms": what the DM's strip says about the map.
static func summary(walls: Array, rooms := []) -> String:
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
	if rooms.size() > 0:
		parts.append("%d room%s" % [rooms.size(), "" if rooms.size() == 1 else "s"])
	if n.door > 0:
		parts.append("%d door%s (%s)" % [n.door, "" if n.door == 1 else "s", "%d open" % open if open else "closed"])
	if n.window > 0:
		parts.append("%d window%s" % [n.window, "" if n.window == 1 else "s"])
	return " · ".join(parts)

# ---------- drawing: adding walls, rooms, doors ----------

# Adds a wall from a to b, leaving out the stretches already walled (so a box drawn over a wall
# with a door in it keeps the door). Returns the pieces added.
static func add(walls: Array, a: Vector2, b: Vector2, kind := "wall", room := "", tex := "") -> Array:
	var ab := b - a
	var L := ab.length()
	if L < 0.05:
		return []
	var u := ab / L
	var taken := []  # [s0, s1] along the new wall, already walled
	for w in walls:
		if not (w is Dictionary):
			continue
		var wa := a_of(w)
		var wb := b_of(w)
		if absf(u.cross(wa - a)) > 0.02 or absf(u.cross(wb - a)) > 0.02:
			continue  # not on the same line
		var s0 := u.dot(wa - a)
		var s1 := u.dot(wb - a)
		var lo := minf(s0, s1)
		var hi := maxf(s0, s1)
		if hi > 0.02 and lo < L - 0.02:
			taken.append([maxf(lo, 0.0), minf(hi, L)])
	taken.sort_custom(func(x, y): return x[0] < y[0])
	var out := []
	var at := 0.0
	for t in taken:
		if t[0] > at + 0.05:
			out.append([at, t[0]])
		at = maxf(at, t[1])
	if L > at + 0.05:
		out.append([at, L])
	var added := []
	for seg in out:
		var w := make(a + u * seg[0], a + u * seg[1], kind)
		if room != "":
			w["room"] = room
		if tex != "" and seg_tex({"k": kind, "tex": tex}) != "":
			w["tex"] = tex
		walls.append(w)
		added.append(w)
	return added

static func rooms_of(rec: Dictionary) -> Array:
	return rec.get("rooms", []) if rec.get("rooms") is Array else []

static func pts_of(room: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in room.get("pts", []):
		if p is Array and p.size() == 2:
			out.append(Vector2(float(p[0]), float(p[1])))
	return out

# taken: the map's rooms, so a new room's tag is its own (two made in the same second had a 1-in-1000
# chance of the same one, and then their walls counted as both rooms': tests/walls_check.gd). Without
# it too: the tag's last digits count up (random until 2026-12-25, when fight_resume_check met two alike).
static var _room_n := randi() % 1000

static func new_room(pts: PackedVector2Array, taken: Array = []) -> Dictionary:
	var ids := {}
	for r in taken:
		if r is Dictionary:
			ids[str(r.get("id", ""))] = true
	_room_n = (_room_n + 1) % 1000
	var id := "rm%d%03d" % [Time.get_unix_time_from_system(), _room_n]
	while ids.has(id):
		id += str(randi() % 10)
	return {"id": id, "pts": _list_of(pts), "shown": false}

static func _list_of(pts: PackedVector2Array) -> Array:
	var list := []
	for p in pts:
		list.append([_n(p.x), _n(p.y)])
	return list

# A room's holes: a yard left inside rooms merged round it (it stays outside the room, for the
# fog: the user, 2026-12-10, "a room inside of a room, wanting it to be a seperate fog of war
# reveal").
static func holes_of(room: Dictionary) -> Array:
	var out := []
	if room.get("holes") is Array:
		for h in room.holes:
			if h is Array:
				var pts := PackedVector2Array()
				for p in h:
					if p is Array and p.size() == 2 and (p[0] is float or p[0] is int) and (p[1] is float or p[1] is int):
						pts.append(Vector2(float(p[0]), float(p[1])))
				if pts.size() >= 3 and pts.size() == (h as Array).size():
					out.append(pts)
	return out

# Whether a point is in a room (not in a hole of it).
static func in_room(room: Dictionary, p: Vector2) -> bool:
	var pts := pts_of(room)
	if pts.size() < 3 or not Geometry2D.is_point_in_polygon(p, pts):
		return false
	for h in holes_of(room):
		if Geometry2D.is_point_in_polygon(p, h):
			return false
	return true

# Rooms as they came over the network: only well-formed ones (at most 300, MOST_PTS corners each).
static func clean_rooms(list) -> Array:
	var out := []
	if not (list is Array):
		return out
	for r in list:
		if out.size() >= 300:
			break
		if not (r is Dictionary) or not (r.get("pts") is Array) or (r.pts as Array).size() < 3 or (r.pts as Array).size() > MOST_PTS:
			continue
		var pts := PackedVector2Array()
		for p in r.pts:
			if p is Array and p.size() == 2 and (p[0] is float or p[0] is int) and (p[1] is float or p[1] is int):
				pts.append(Vector2(float(p[0]), float(p[1])))
		if pts.size() != (r.pts as Array).size() or not Vector2(pts[0]).is_finite():
			continue
		var x := new_room(pts)
		x.id = str(r.get("id", x.id)).left(24)
		x.shown = r.get("shown", false) == true
		var hs := holes_of(r)
		if hs.size() and hs.size() <= 16:
			x["holes"] = hs.filter(func(h): return h.size() <= MOST_PTS).map(func(h): return _list_of(h))
		var rtex := room_wall_tex(r)
		if rtex != "":
			x["wall_tex"] = rtex
		out.append(x)
	return out

# A box's corners, in order (none when it has no width or height).
static func box_pts(a, b) -> PackedVector2Array:
	var p := Vector2(a)
	var q := Vector2(b)
	if absf(p.x - q.x) < 0.05 or absf(p.y - q.y) < 0.05:
		return PackedVector2Array()
	return PackedVector2Array([p, Vector2(q.x, p.y), q, Vector2(p.x, q.y)])

# A round room's outline: short pieces round a circle (about 3/4 of a square each).
static func ring_pts(o: Vector2, rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if rad < 0.5:
		return out
	var n := clampi(roundi(TAU * rad / 0.75), 12, 64)
	for i in n:
		var a := TAU * i / n - PI / 2.0
		out.append(o + Vector2(cos(a), sin(a)) * rad)
	return out

# An area drawn round with the finger (the user, 2026-12-27), its end joined to its start: crossings and wobbles taken out, at
# most `most` corners. Empty when it's under a square in all.
static func loop_pts(way: PackedVector2Array, most := 80) -> PackedVector2Array:
	var best := PackedVector2Array()
	if way.size() < 3:
		return best
	for part in Geometry2D.merge_polygons(way, PackedVector2Array()):  # one that crosses itself comes apart: the biggest
		if absf(_area(part)) > absf(_area(best)):
			best = part
	if absf(_area(best)) < 1.0:
		return PackedVector2Array()
	var off := 0.08  # how far a corner may be from the line without it (squares)
	var out := _fewer(best, off)
	while out.size() > most:
		off *= 1.5
		out = _fewer(best, off)
	for i in out.size():
		out[i] = out[i].snapped(Vector2(0.05, 0.05))
	return out if out.size() >= 3 else PackedVector2Array()

# An outline with only the corners it needs (Douglas and Peucker's way).
static func _fewer(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	var line := pts.duplicate()
	line.append(pts[0])
	var keep := {0: true}
	var todo := [[0, line.size() - 1]]
	while todo.size():
		var s: Array = todo.pop_back()
		var far := off
		var at := -1
		for i in range(s[0] + 1, s[1]):
			var d := line[i].distance_to(Geometry2D.get_closest_point_to_segment(line[i], line[s[0]], line[s[1]]))
			if d > far:
				far = d
				at = i
		if at > 0:
			keep[at] = true
			todo.append([s[0], at])
			todo.append([at, s[1]])
	var out := PackedVector2Array()
	for i in pts.size():
		if keep.has(i):
			out.append(pts[i])
	return out

# A room's walls, all the way round (the stretches already walled are left as they are).
static func outline(walls: Array, pts: PackedVector2Array, room_id: String, tex := "") -> void:
	for i in pts.size():
		add(walls, pts[i], pts[(i + 1) % pts.size()], "wall", room_id, tex)

# Where a room's Reveal button sits: its middle, unless that's close to a wall, outside it (an L)
# or in a hole or a room inside it: then the roomiest spot, the one furthest from every wall (so
# the big room's button doesn't sit on the closet's in it).
static func middle(pts: PackedVector2Array, holes := []) -> Vector2:
	if pts.size() < 3:
		return pts[0] if pts.size() else Vector2.ZERO
	var area := 0.0
	var c := Vector2.ZERO
	for i in pts.size():
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[(i + 1) % pts.size()]
		var k := p.cross(q)
		area += k
		c += (p + q) * k
	if absf(area) < 0.0001:
		return pts[0]
	c /= 3.0 * area
	var outlines: Array = [pts]
	outlines.append_array(holes)
	# How far a point is from the nearest wall (-1 outside the room's own area).
	var room := func(q: Vector2) -> float:
		if not Geometry2D.is_point_in_polygon(q, pts):
			return -1.0
		for h in holes:
			if Geometry2D.is_point_in_polygon(q, h):
				return -1.0
		var d := INF
		for o in outlines:
			var n: int = o.size()
			for e in n:
				d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, o[e], o[(e + 1) % n])))
		return d
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var step := clampf(sqrt(absf(area) / 2.0) / 16.0, 0.25, 2.0)
	var best := c
	var best_d := -1.0
	var y := lo.y + step / 2.0
	while y < hi.y:
		var x := lo.x + step / 2.0
		while x < hi.x:
			var m := Vector2(x, y)
			var d: float = room.call(m)
			if d > best_d + 0.05 or (d > best_d - 0.05 and d > 0 and m.distance_to(c) < best.distance_to(c)):
				if d > best_d:
					best_d = d
				best = m
			x += step
		y += step
	var dc: float = room.call(c)
	if dc >= 0.8 * best_d and dc > 0:
		return c
	return best if best_d > 0 else c

# The room a point (in squares) is in: its index, or -1 (the smallest, when rooms overlap).
static func room_at(rooms: Array, p: Vector2) -> int:
	var best := -1
	var best_a := INF
	for i in rooms.size():
		var pts := pts_of(rooms[i]) if rooms[i] is Dictionary else PackedVector2Array()
		if pts.size() >= 3 and in_room(rooms[i], p):
			var a := absf(_area(pts))
			if a < best_a:
				best_a = a
				best = i
	return best

static func _area(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in pts.size():
		s += pts[i].cross(pts[(i + 1) % pts.size()])
	return s / 2.0

# A room and its own walls go (a door the DM made in them too).
static func remove_room(rec: Dictionary, i: int) -> void:
	var rooms := rooms_of(rec)
	if i < 0 or i >= rooms.size():
		return
	var id := str(rooms[i].get("id", ""))
	rooms.remove_at(i)
	var walls := of(rec)
	for j in range(walls.size() - 1, -1, -1):
		if walls[j] is Dictionary and str(walls[j].get("room", "")) == id and id != "":
			walls.remove_at(j)

# A door (or window) along the finger's path, in squares (one point: a tap). The wall it runs
# along splits at the door frame, on whole squares (the user, 2026-12-10: "the wall it's in is
# split and connected to other walls it's connected to, stopping the walls at the door frame");
# a tap makes a door one square wide; a tap on a door of that kind turns it back into wall. A
# round room's short pieces become doors whole. True when something changed.
static func put_door(walls: Array, path: PackedVector2Array, kind := "door", snap := true, tex := "") -> bool:
	if path.is_empty():
		return false
	var tol := 0.4
	var span := 0.0
	for p in path:
		span = maxf(span, p.distance_to(path[0]))
	var tap := span < 0.3
	var hits := {}  # wall index: [t0, t1], the stretch along it the finger went
	for i in walls.size():
		var w = walls[i]
		if not (w is Dictionary):
			continue
		var a := a_of(w)
		var ab := b_of(w) - a
		var l2 := ab.length_squared()
		if l2 <= 0.0:
			continue
		for p in path:
			var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
			if p.distance_to(a + ab * t) <= tol:
				hits[i] = [minf(hits[i][0], t), maxf(hits[i][1], t)] if hits.has(i) else [t, t]
	if hits.is_empty():
		return false
	if tap:
		var best := -1
		var best_d := INF
		for i in hits:
			var w: Dictionary = walls[i]
			var d := path[0].distance_to(Geometry2D.get_closest_point_to_segment(path[0], a_of(w), b_of(w)))
			if d < best_d:
				best_d = d
				best = i
		hits = {best: hits[best]}
		if str(walls[best].get("k", "wall")) == kind:
			walls[best].k = "wall"
			walls[best].open = false
			walls[best].erase("tex")
			for nb in walls:
				if nb != walls[best] and nb is Dictionary and str(nb.get("k", "wall")) == "wall" and str(nb.get("room", "")) == str(walls[best].get("room", "")) and seg_tex(nb) != "":
					if a_of(nb).distance_to(a_of(walls[best])) < 0.03 or b_of(nb).distance_to(a_of(walls[best])) < 0.03 or a_of(nb).distance_to(b_of(walls[best])) < 0.03 or b_of(nb).distance_to(b_of(walls[best])) < 0.03:
						walls[best]["tex"] = seg_tex(nb)
						break
			_join(walls, best)
			return true
	var made := []
	var order := hits.keys()
	order.sort()
	order.reverse()  # from the end, so removing one doesn't move the others
	for i in order:
		var w: Dictionary = walls[i]
		var a := a_of(w)
		var b := b_of(w)
		var L := a.distance_to(b)
		var u := (b - a) / L
		var s0: float
		var s1: float
		if L < 1.5:
			s0 = 0.0  # a short piece (a round room's): the whole of it
			s1 = L
		elif tap and not snap:
			s0 = clampf(hits[i][0] * L - 0.5, 0.0, maxf(0.0, L - 1.0))  # a square wide, round the tap
			s1 = minf(s0 + 1.0, L)
		elif tap:
			s0 = clampf(floorf(hits[i][0] * L), 0.0, maxf(0.0, ceilf(L) - 1.0))
			s1 = minf(s0 + 1.0, L)
		elif not snap:
			s0 = clampf(hits[i][0] * L, 0.0, L)  # where the finger went along it
			s1 = clampf(hits[i][1] * L, 0.0, L)
		else:
			s0 = roundf(hits[i][0] * L)
			s1 = roundf(hits[i][1] * L)
			if s1 <= s0:
				s0 = floorf(hits[i][0] * L)
				s1 = s0 + 1.0
			s0 = clampf(s0, 0.0, L)
			s1 = clampf(s1, 0.0, L)
		if s0 < 0.25:
			s0 = 0.0
		if L - s1 < 0.25:
			s1 = L
		if s1 - s0 < 0.25:
			continue
		var room := str(w.get("room", ""))
		var was := str(w.get("k", "wall"))
		var wtex := seg_tex(w)
		var wsolo: bool = w.get("solo", false) == true
		walls.remove_at(i)
		var pieces := []
		if s0 > 0.0:
			pieces.append([a, a + u * s0, was])  # the wall either side stays what it was
		pieces.append([a + u * s0, a + u * s1, kind])
		if s1 < L:
			pieces.append([a + u * s1, b, was])
		for pc in pieces:
			var x := make(pc[0], pc[1], pc[2])
			if room != "":
				x["room"] = room
			if pc[2] == was and wtex != "":
				x["tex"] = wtex
				if wsolo and str(pc[2]) != "door":
					x["solo"] = true
			elif pc[2] == kind and tex != "" and seg_tex({"k": kind, "tex": tex}) != "":
				x["tex"] = tex
			walls.append(x)
			if pc[2] == kind:
				made.append(x)
	# Doors side by side (a drag over two pieces of one wall) become one.
	for x in made:
		var j := walls.find(x)
		if j >= 0:
			_join(walls, j)
	return not made.is_empty()

# Joins a piece to the pieces it runs on into (same kind, same room, in a straight line), so a
# door turned back into wall is one wall again. Returns its index after.
static func _join(walls: Array, i: int) -> int:
	var again := true
	while again:
		again = false
		var w: Dictionary = walls[i]
		var a := a_of(w)
		var b := b_of(w)
		var u := (b - a).normalized()
		for j in walls.size():
			var x = walls[j]
			if j == i or not (x is Dictionary) or str(x.get("k", "wall")) != str(w.get("k", "wall")) or str(x.get("room", "")) != str(w.get("room", "")) or (x.get("open", false) == true) != (w.get("open", false) == true) or seg_tex(x) != seg_tex(w) or (x.get("solo", false) == true) != (w.get("solo", false) == true):
				continue
			var xa := a_of(x)
			var xb := b_of(x)
			if absf(u.cross(xa - a)) > 0.02 or absf(u.cross(xb - a)) > 0.02:
				continue
			var ends := [u.dot(a - a), u.dot(b - a), u.dot(xa - a), u.dot(xb - a)]
			var lo: float = ends.min()
			var hi: float = ends.max()
			# They touch end to end (or overlap): one piece from the far ends.
			if hi - lo > (b - a).length() + (xb - xa).length() + 0.02:
				continue
			w["a"] = make(a + u * lo, a, "wall").a
			w["b"] = make(a + u * hi, a, "wall").a
			walls.remove_at(j)
			i = walls.find(w)
			again = true
			break
	return i

# ---------- closed-in areas (however their walls were drawn) ----------

# The squares closed in by walls (doors and windows count, open or shut) around a square: {Vector2i:
# true}; none when the area runs off the map or is bigger than `most` squares (it isn't closed in).
static func region(walls: Array, from: Vector2i, cols: int, rows: int, most := 900) -> Dictionary:
	if from.x < 0 or from.y < 0 or from.x >= cols or from.y >= rows:
		return {}
	var got := {from: true}
	var q := [from]
	var head := 0
	while head < q.size():
		var at: Vector2i = q[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: Vector2i = at + d
			if got.has(nx) or blocks(walls, at, nx, 1, true):
				continue
			if nx.x < 0 or nx.y < 0 or nx.x >= cols or nx.y >= rows or got.size() >= most:
				return {}  # out to the map's edge, or too big: not a closed-in area
			got[nx] = true
			q.append(nx)
	return got

# The walls round an area: a piece with the area on one side of it and not the other, somewhere
# along it.
static func around(walls: Array, area: Dictionary) -> Array:
	var out := []
	for w in walls:
		if not (w is Dictionary):
			continue
		var a := a_of(w)
		var b := b_of(w)
		var L := a.distance_to(b)
		if L <= 0.0:
			continue
		var nrm := (b - a).orthogonal().normalized() * 0.35
		var steps := maxi(1, ceili(L / 0.5))
		for i in steps:
			var m := a.lerp(b, (i + 0.5) / steps)
			var s1 := Vector2i((m + nrm).floor())
			var s2 := Vector2i((m - nrm).floor())
			if area.has(s1) != area.has(s2):
				out.append(w)
				break
	return out

# ---------- merging rooms ----------
# The user, 2026-12-10: "a merge shape tool, the user selects overlapping areas from two different
# shapes that they want removed, and then the two shapes merge in to a polygonal room". The walls
# are cut exactly where they cross (not on whole squares), so a box's wall meets a round room's
# piece with no gap.

# The rooms a tap at p (in squares) merges: every room it's in (where rooms overlap), and every
# room with a side within `tol` of it (a tap on the wall between two rooms side by side).
static func merge_at(rooms: Array, p: Vector2, tol := 0.3) -> Array:
	var ids := []
	for r in rooms:
		if not (r is Dictionary):
			continue
		var pts := pts_of(r)
		if pts.size() < 3:
			continue
		var hit := in_room(r, p)
		if not hit:
			for i in pts.size():
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % pts.size()])) <= tol:
					hit = true
					break
		if hit and not (str(r.get("id", "")) in ids):
			ids.append(str(r.get("id", "")))
	# A room inside another stays its own (for its own Reveal): it isn't merged into it.
	var by_id := {}
	for r in rooms:
		if r is Dictionary:
			by_id[str(r.get("id", ""))] = pts_of(r)
	var keep := []
	for id in ids:
		var inner := false
		for o in ids:
			if o != id and _inside(by_id[id], by_id[o]):
				inner = true
				break
		if not inner:
			keep.append(id)
	return keep

# Whether outline q lies wholly in outline p (on its sides counts as in).
static func _inside(q: PackedVector2Array, p: PackedVector2Array) -> bool:
	if absf(_area(q)) >= absf(_area(p)):
		return false
	for v in q:
		if not Geometry2D.is_point_in_polygon(v, p) and not _on_sides([p], v):
			return false
	return true

# Merges the rooms with these ids into one (the first one's id, in its place): its outline goes
# round them all, and the walls inside it go (a door in them too); the walls and doors round the
# outside stay. "" when done, else why not (and nothing changed).
static func merge(rec: Dictionary, ids: Array) -> String:
	var rooms := rooms_of(rec)
	var polys: Array[PackedVector2Array] = []
	var old_holes := []  # each room's holes, beside its outline
	var first := -1
	var shown := true
	for i in rooms.size():
		if rooms[i] is Dictionary and str(rooms[i].get("id", "")) in ids:
			var pts := pts_of(rooms[i])
			if pts.size() >= 3:
				polys.append(pts)
				old_holes.append(holes_of(rooms[i]))
				shown = shown and rooms[i].get("shown", false) == true
				if first < 0:
					first = i
	if polys.size() < 2:
		return "Tap where two rooms overlap, or on the wall between two rooms."
	# The outline round them all: add the rooms one by one, each one that meets what's there.
	var outer: PackedVector2Array = polys[0]
	var left: Array = polys.slice(1)
	while not left.is_empty():
		var took := false
		for k in left.size():
			var got := _union(outer, left[k])
			if got.size():
				outer = got
				left.remove_at(k)
				took = true
				break
		if not took:
			return "Those rooms don't meet: they need to overlap or touch."
	if outer.size() > MOST_PTS:
		return "That room would have %d corners, more than a room can have (%d): merge fewer round rooms into it." % [outer.size(), MOST_PTS]
	# A yard the rooms go round stays out of the room: the outline less every room in it, and
	# the rooms' own holes less the other rooms.
	var holes := _less(outer, polys, -1)
	for k in old_holes.size():
		for h in old_holes[k]:
			holes.append_array(_less(h, polys, k))
	var inside := func(q: Vector2) -> bool:
		for pts in polys:
			if Geometry2D.is_point_in_polygon(q, pts):
				return true
		return false
	var lo := outer[0]
	var hi := outer[0]
	for q in outer:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var id := str(rooms[first].get("id", ""))
	var walls := of(rec)
	var out := []  # the walls after, in order
	var kept := []  # the pieces cut from a wall that stay (to join back up)
	for w in walls:
		if not (w is Dictionary):
			continue
		var a := a_of(w)
		var b := b_of(w)
		var mine := str(w.get("room", "")) in ids
		if minf(a.x, b.x) > hi.x + 0.1 or maxf(a.x, b.x) < lo.x - 0.1 or minf(a.y, b.y) > hi.y + 0.1 or maxf(a.y, b.y) < lo.y - 0.1:
			out.append(w)
			continue
		var ab := b - a
		var l2 := ab.length_squared()
		if l2 <= 0.0:
			continue
		# Where it crosses the rooms' sides, and where a room's corner sits on it.
		var ts := [0.0, 1.0]
		for pts in polys:
			for e in pts.size():
				var p: Vector2 = pts[e]
				var q: Vector2 = pts[(e + 1) % pts.size()]
				var x = Geometry2D.segment_intersects_segment(a, b, p, q)
				if x != null:
					ts.append(clampf((Vector2(x) - a).dot(ab) / l2, 0.0, 1.0))
				var t := (p - a).dot(ab) / l2
				if t > 0.0 and t < 1.0 and p.distance_to(a + ab * t) < 0.02:
					ts.append(t)
		ts.sort()
		var nrm := ab.orthogonal().normalized() * 0.05
		var runs := []  # [t0, t1] that stay
		var cut := false
		for j in ts.size() - 1:
			var t0: float = ts[j]
			var t1: float = ts[j + 1]
			if (t1 - t0) * sqrt(l2) < 0.01:
				continue
			var m := a + ab * ((t0 + t1) / 2.0)
			var on_side := mine or _on_sides(polys, m)
			if on_side and inside.call(m + nrm) and inside.call(m - nrm):
				cut = true  # inside the merged room: it goes
				continue
			if runs.size() and absf(runs[runs.size() - 1][1] - t0) < 0.0001:
				runs[runs.size() - 1][1] = t1
			else:
				runs.append([t0, t1])
		if not cut:
			if mine:
				w["room"] = id
			out.append(w)
			continue
		for r in runs:
			var x := make(a + ab * r[0], a + ab * r[1], str(w.get("k", "wall")))
			x.open = w.get("open", false) == true
			_keep_lock(x, w)
			var stex := seg_tex(w)
			if stex != "":
				x["tex"] = stex
				if str(x.get("k", "wall")) != "door" and w.get("solo", false) == true:
					x["solo"] = true
			if mine:
				x["room"] = id
			elif str(w.get("room", "")) != "":
				x["room"] = str(w.room)
			if x.a != x.b:
				out.append(x)
				kept.append(x)
	walls.clear()
	walls.append_array(out)
	for x in kept:
		var j := walls.find(x)
		if j >= 0:
			_join(walls, j)
	var first_tex := room_wall_tex(rooms[first]) if rooms[first] is Dictionary else ""
	var room := new_room(outer)
	room.id = id
	room.shown = shown
	if first_tex != "":
		room["wall_tex"] = first_tex
	if holes.size():
		room["holes"] = holes.slice(0, 16).map(func(h): return _list_of(h))
	rooms[first] = room
	for i in range(rooms.size() - 1, -1, -1):
		if i != first and rooms[i] is Dictionary and str(rooms[i].get("id", "")) in ids:
			rooms.remove_at(i)
	return ""

# Two outlines as one, when they overlap or touch (else none). A hole left inside (a ring of
# rooms round a yard) isn't kept: the walls round it stay.
static func _union(p: PackedVector2Array, q: PackedVector2Array) -> PackedVector2Array:
	var got := Geometry2D.merge_polygons(p, q)
	var best := -1
	var best_a := 0.0
	for j in got.size():
		var ar := absf(_area(got[j]))
		if ar > best_a:
			best_a = ar
			best = j
	if best < 0:
		return PackedVector2Array()
	var cw := Geometry2D.is_polygon_clockwise(got[best])
	for j in got.size():
		if j != best and Geometry2D.is_polygon_clockwise(got[j]) == cw:
			return PackedVector2Array()  # two outlines: they don't meet
	return got[best]

# What's left of outline p after taking away every outline in polys (but number `own`): pieces of
# more than a twentieth of a square.
static func _less(p: PackedVector2Array, polys: Array, own: int) -> Array:
	var rest: Array = [p]
	for k in polys.size():
		if k == own:
			continue
		var next := []
		for piece in rest:
			var cw := Geometry2D.is_polygon_clockwise(piece)
			for g in Geometry2D.clip_polygons(piece, polys[k]):
				if Geometry2D.is_polygon_clockwise(g) == cw:
					next.append(g)
		rest = next
	return rest.filter(func(g): return absf(_area(g)) > 0.05)

# Whether a point is on one of these outlines' sides.
static func _on_sides(polys: Array, m: Vector2) -> bool:
	for pts in polys:
		for e in pts.size():
			if m.distance_to(Geometry2D.get_closest_point_to_segment(m, pts[e], pts[(e + 1) % pts.size()])) < 0.03:
				return true
	return false

# Walls with no room (drawn bit by bit, or before rooms): a tap in an area they close in (where two
# shapes overlap) takes away its walls to the closed-in areas beside it, cut where walls cross, so
# the shapes become one area (the user, 2026-12-10: "we can try this ... I kind of expect some edge
# cases"). Rooms' walls stay. How many pieces went.
static func merge_area(walls: Array, from: Vector2i, cols: int, rows: int) -> int:
	var area := region(walls, from, cols, rows)
	if area.is_empty():
		return 0
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for sq in area:
		lo = lo.min(Vector2(sq))
		hi = hi.max(Vector2(sq) + Vector2.ONE)
	lo -= Vector2.ONE
	hi += Vector2.ONE
	var far := []
	var near := []
	for w in walls:
		if not (w is Dictionary):
			continue
		var a := a_of(w)
		var b := b_of(w)
		if minf(a.x, b.x) > hi.x or maxf(a.x, b.x) < lo.x or minf(a.y, b.y) > hi.y or maxf(a.y, b.y) < lo.y:
			far.append(w)
		else:
			near.append(w)
	var cut := _cut_all(near)
	var all: Array = far + cut
	var closed := {}  # square: in a closed-in area or not
	var gone := {}  # index in `all`: it goes
	for k in cut.size():
		var w: Dictionary = cut[k]
		if str(w.get("room", "")) != "":
			continue
		var a := a_of(w)
		var b := b_of(w)
		var m := (a + b) / 2.0
		var nrm := (b - a).orthogonal().normalized() * 0.35
		var s1 := Vector2i((m + nrm).floor())
		var s2 := Vector2i((m - nrm).floor())
		if area.has(s1) == area.has(s2):
			continue
		var other := s2 if area.has(s1) else s1
		if not closed.has(other):
			var got := region(all, other, cols, rows)
			closed[other] = not got.is_empty()
			for sq in got:
				closed[sq] = true
		if closed[other]:
			gone[far.size() + k] = true
	if gone.is_empty():
		return 0
	walls.clear()
	for k in all.size():
		if not gone.has(k):
			walls.append(all[k])
	for w in cut:  # the pieces cut apart that stay join back up
		var j := walls.find(w)
		if j >= 0:
			_join(walls, j)
	return gone.size()

# Walls cut where they cross each other (and where another's end sits on them).
static func _cut_all(list: Array) -> Array:
	var out := []
	for i in list.size():
		var w: Dictionary = list[i]
		var a := a_of(w)
		var b := b_of(w)
		var ab := b - a
		var l2 := ab.length_squared()
		if l2 <= 0.0:
			continue
		var ts := [0.0, 1.0]
		for j in list.size():
			if j == i:
				continue
			var p := a_of(list[j])
			var q := b_of(list[j])
			var x = Geometry2D.segment_intersects_segment(a, b, p, q)
			if x != null:
				ts.append(clampf((Vector2(x) - a).dot(ab) / l2, 0.0, 1.0))
			for e in [p, q]:
				var t := (Vector2(e) - a).dot(ab) / l2
				if t > 0.0 and t < 1.0 and Vector2(e).distance_to(a + ab * t) < 0.02:
					ts.append(t)
		ts.sort()
		var L := sqrt(l2)
		for k in ts.size() - 1:
			if (ts[k + 1] - ts[k]) * L < 0.01:
				continue
			var x := make(a + ab * ts[k], a + ab * ts[k + 1], str(w.get("k", "wall")))
			x.open = w.get("open", false) == true
			_keep_lock(x, w)
			if str(w.get("room", "")) != "":
				x["room"] = str(w.room)
			if x.a != x.b:
				out.append(x)
	return out

# ---------- the ends of walls (the Handles tool, loose ends) ----------

# Every wall end, by place: {key: [[wall, "a" | "b"], ...]}, key the point to 0.02.
static func ends(walls: Array) -> Dictionary:
	var out := {}
	for w in walls:
		if not (w is Dictionary):
			continue
		for e in ["a", "b"]:
			var p: Vector2 = a_of(w) if e == "a" else b_of(w)
			var key := Vector2i((p * 50.0).round())
			if not out.has(key):
				out[key] = []
			out[key].append([w, e])
	return out

# The wall end nearest a point, within tol squares (Vector2(NAN, NAN) when none).
static func end_near(walls: Array, p: Vector2, tol: float, skip := []) -> Vector2:
	var best := Vector2(NAN, NAN)
	var best_d := tol
	for w in walls:
		if not (w is Dictionary) or skip.any(func(x): return is_same(x, w)):
			continue
		for q in [a_of(w), b_of(w)]:
			var d := p.distance_to(q)
			if d <= best_d:
				best_d = d
				best = q
	return best

# The loose ends: wall ends that meet no other wall (not another's end, not along another).
static func loose(walls: Array) -> Array:
	var out := []
	var by := ends(walls)
	for key in by:
		if by[key].size() > 1:
			continue
		var w: Dictionary = by[key][0][0]
		var p: Vector2 = a_of(w) if by[key][0][1] == "a" else b_of(w)
		var on := false
		for x in walls:
			if x is Dictionary and not is_same(x, w) and p.distance_to(Geometry2D.get_closest_point_to_segment(p, a_of(x), b_of(x))) < 0.03:
				on = true
				break
		if not on:
			out.append(p)
	return out

# ---------- rooms in rooms, and rooms left without walls ----------

# The rooms drawn wholly inside room i: its holes too (the user, 2026-12-10: "when a room shape ...
# is drawn in another room area, it gains its own room shape, and the previous, outer room sees
# that area as ... a hole"). Worked out each time, so moving or erasing the inner room counts.
static func inner_rooms(rooms: Array, i: int) -> Array:
	var out := []
	var p := pts_of(rooms[i]) if i >= 0 and i < rooms.size() and rooms[i] is Dictionary else PackedVector2Array()
	if p.size() < 3:
		return out
	for j in rooms.size():
		if j != i and rooms[j] is Dictionary:
			var q := pts_of(rooms[j])
			if q.size() >= 3 and _inside(q, p):
				out.append(j)
	return out

# Whether a point is in room i's own area: in it, not in a hole of it, not in a room inside it.
static func in_area(rooms: Array, i: int, p: Vector2) -> bool:
	if i < 0 or i >= rooms.size() or not (rooms[i] is Dictionary) or not in_room(rooms[i], p):
		return false
	for j in inner_rooms(rooms, i):
		if in_room(rooms[j], p):
			return false
	return true

# How much of an outline has a wall (door, window) along it: 0 to 1.
static func walled_share(walls: Array, pts: PackedVector2Array) -> float:
	var got := 0
	var n := 0
	for e in pts.size():
		var a: Vector2 = pts[e]
		var b: Vector2 = pts[(e + 1) % pts.size()]
		var k := maxi(1, ceili(a.distance_to(b) / 0.25))
		for i in k:
			var m := a.lerp(b, (i + 0.5) / k)
			n += 1
			for w in walls:
				if w is Dictionary and m.distance_to(Geometry2D.get_closest_point_to_segment(m, a_of(w), b_of(w))) < 0.05:
					got += 1
					break
	return float(got) / n if n else 0.0

# Rooms whose walls were mostly erased (less than half their outline walled) go too, so no tint
# is left where the walls were. A gap (an archway) keeps the room. How many went.
static func drop_open_rooms(rec: Dictionary) -> int:
	var rooms := rooms_of(rec)
	var walls := of(rec)
	var gone := 0
	for i in range(rooms.size() - 1, -1, -1):
		if rooms[i] is Dictionary and walled_share(walls, pts_of(rooms[i])) < 0.5:
			rooms.remove_at(i)
			gone += 1
	return gone

# ---------- fog of war (the user, 2026-12-10: "a simple reveal room button the dm can click on, I
# like how it is in your mock up, middle of the defined room") ----------
# rec.fog: the DM switched fog on for this map. A room's "shown": revealed to the players. Only the
# rooms are fogged (the user, 2026-12-10: "the outside of the map (bridges, water, cave, etc) only
# the rooms would normally be unseen"): a hidden room's own area is dark for the players (a room
# inside it has its own reveal; a yard in it is outside); where rooms overlap, a revealed one wins.
# The DM sees through the fog, dimmed.

static func fog_on(rec: Dictionary) -> bool:
	return rec.get("fog", false) == true

# The fog as a picture, k pixels a square, over the squares from `from` to `to` (floats): 255
# hidden, 0 seen. Rebuilt when the rooms change, not every frame.
static func fog_image(rec: Dictionary, from: Vector2, to: Vector2, k := 8) -> Image:
	if explore_on(rec):
		return _explore_image(rec, from, to)
	var size := (to - from).max(Vector2.ONE)
	k = clampi(mini(k, int(sqrt(1048576.0 / (size.x * size.y)))), 1, 16)
	var w := clampi(ceili(size.x * k), 1, 4096)
	var h := clampi(ceili(size.y * k), 1, 4096)
	var data := PackedByteArray()
	data.resize(w * h)
	data.fill(0)
	var rooms := rooms_of(rec)
	for pass_shown in [false, true]:  # the hidden rooms dark, then the revealed ones clear
		for i in rooms.size():
			if not (rooms[i] is Dictionary) or (rooms[i].get("shown", false) == true) != pass_shown:
				continue
			var own := pts_of(rooms[i])
			var polys := [own]
			polys.append_array(holes_of(rooms[i]))
			for j in inner_rooms(rooms, i):
				if not same_room(own, pts_of(rooms[j])):
					polys.append(pts_of(rooms[j]))
			data = _fill(data, w, h, polys, from, Vector2(w / size.x, h / size.y), 0 if pass_shown else 255)
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, data)

# Two rooms that are almost one (a room drawn again over another, or its walls moved a little: the
# user, 2026-12-10, two Reveal buttons in one room): they overlap by most of the bigger one.
static func same_room(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if a.size() < 3 or b.size() < 3:
		return false
	var big := maxf(absf(_area(a)), absf(_area(b)))
	if big < 0.01:
		return false
	var got := Geometry2D.intersect_polygons(a, b)
	var top := -1
	for k in got.size():
		if top < 0 or absf(_area(got[k])) > absf(_area(got[top])):
			top = k
	var both := 0.0
	for k in got.size():  # a hole in the overlap (turning the other way) counts against it
		both += absf(_area(got[k])) * (1.0 if Geometry2D.is_polygon_clockwise(got[k]) == Geometry2D.is_polygon_clockwise(got[top]) else -1.0)
	return both >= 0.8 * big

# The rooms in groups of ones that are almost one (same_room): one Reveal button for each group.
static func room_groups(rooms: Array) -> Array:
	var groups := []
	var put := {}
	for i in rooms.size():
		if not (rooms[i] is Dictionary) or pts_of(rooms[i]).size() < 3 or put.has(i):
			continue
		var g := [i]
		put[i] = true
		for j in range(i + 1, rooms.size()):
			if not put.has(j) and rooms[j] is Dictionary and same_room(pts_of(rooms[i]), pts_of(rooms[j])):
				g.append(j)
				put[j] = true
		groups.append(g)
	return groups

# val under the polygons, pixel centres, even-odd (so a hole or a room inside stays as it was).
# Each edge visits only the rows it crosses, and each span is written 8 bytes at a time: asking every
# edge at every row (a light's outline has hundreds), and writing byte by byte, made a tablet's light
# picture ~20 ms a change (Christmas, 2026-12-19). The same bytes as that way (tests/walls_fill_check.gd).
static func _fill(data: PackedByteArray, w: int, h: int, polys: Array, from: Vector2, k: Vector2, val := 0) -> PackedByteArray:
	var rows := []  # rows[y]: the x where edges cross that row's centre
	rows.resize(h)
	var top := h
	var bot := -1
	for poly in polys:
		var n: int = poly.size()
		if n < 3:
			continue
		for e in n:
			var a: Vector2 = (Vector2(poly[e]) - from) * k
			var b: Vector2 = (Vector2(poly[(e + 1) % n]) - from) * k
			if a.y == b.y:
				continue
			# The rows whose centre (y + 0.5) the edge crosses: a margin of one each way, then the exact
			# test, so it's the same rows as testing them all.
			var y0 := maxi(0, ceili(minf(a.y, b.y) - 0.5) - 1)
			var y1 := mini(h - 1, ceili(maxf(a.y, b.y) - 0.5))
			for y in range(y0, y1 + 1):
				var yc := y + 0.5
				if (a.y > yc) != (b.y > yc):
					if rows[y] == null:
						rows[y] = []
					rows[y].append(a.x + (yc - a.y) * (b.x - a.x) / (b.y - a.y))
					top = mini(top, y)
					bot = maxi(bot, y)
	var b8 := PackedByteArray()
	b8.resize(8)
	b8.fill(val)
	var v8 := b8.decode_s64(0)  # val in all 8 bytes
	for y in range(top, bot + 1):
		if rows[y] == null:
			continue
		var xs := PackedFloat32Array(rows[y])  # 32-bit, as before: the same rounding at a span's ends
		xs.sort()
		for t in range(0, xs.size() - 1, 2):
			var x0 := maxi(0, ceili(xs[t] - 0.5))
			var x1 := mini(w - 1, floori(xs[t + 1] - 0.5))
			var i := y * w + x0
			var end := y * w + x1 + 1
			while i < end and (i & 7) != 0:
				data[i] = val
				i += 1
			while i + 8 <= end:
				data.encode_s64(i, v8)
				i += 8
			while i < end:
				data[i] = val
				i += 1
	return data

# Whether the players see a point (in squares), from a fog_image over from..to.
static func fog_seen(img: Image, from: Vector2, to: Vector2, p: Vector2) -> bool:
	if img == null:
		return true
	var q := (p - from) / (to - from).max(Vector2.ONE) * Vector2(img.get_size())
	if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
		return true  # off the map: no room there
	return img.get_pixel(int(q.x), int(q.y)).r < 0.5

# A room revealed to the players, or hidden again; or all of them at once (the Fog tool).
static func reveal(rec: Dictionary, i: int, on: bool) -> void:
	var rooms := rooms_of(rec)
	if i >= 0 and i < rooms.size() and rooms[i] is Dictionary:
		rooms[i]["shown"] = on

static func reveal_all(rec: Dictionary, on: bool) -> void:
	for r in rooms_of(rec):
		if r is Dictionary:
			r["shown"] = on

# ---------- Explore: a fog that lifts as the players see (Gabe, the DM, 2026-12-14: "a way to make
# the entire map a fog, and only the player's lights is seen, or in the case of dark vision, a small
# radius, like a fog of war, that is uncovered as the players move ... the dm would not need to
# 'erase' that fog"; the user's pick A of mockups/shots/app/explore-fog-options.jpg) ----------
# rec.explore, with the fog on: the whole map starts fogged (the rooms' reveals aren't used), and
# what any player's token sees lifts it for everyone, for good. What a token sees: its line of sight
# past the walls; in the dark only where a light falls or its darkvision (or night eyes) reaches.
# rec.seen: the lifted cells, SEEN_K to a square's side: {"c0", "r0" (the first cell's square), "w",
# "h" (cells), "d": base64 of the deflated bytes, 1 lifted}. The host lifts it (TableNet).

const SEEN_K := 2

static func explore_on(rec: Dictionary) -> bool:
	return fog_on(rec) and rec.get("explore", false) == true

# The map picture's edges in squares, from its grid: [from, to].
static func grid_span(rec: Dictionary) -> Array:
	var g = rec.get("grid", {})
	if not (g is Dictionary) or float(g.get("w", 0.0)) <= 0.0 or float(g.get("h", 0.0)) <= 0.0:
		return [Vector2.ZERO, Vector2(36, 24)]
	var sq := Vector2(float(g.w), float(g.h))
	var o := Vector2(float(g.get("x", 0.0)), float(g.get("y", 0.0)))
	return [-o / sq, (Vector2.ONE - o) / sq]

# The lifted cells: {"c0", "r0", "w", "h", "b": a byte a cell, 1 lifted}; none yet: {}.
static func seen_cells(rec: Dictionary) -> Dictionary:
	var s = rec.get("seen")
	if not (s is Dictionary):
		return {}
	var w := int(s.get("w", 0))
	var h := int(s.get("h", 0))
	if w <= 0 or h <= 0 or w * h > 4194304:
		return {}
	var raw := Marshalls.base64_to_raw(str(s.get("d", "")))
	var b := raw.decompress(w * h, FileAccess.COMPRESSION_DEFLATE) if raw.size() > 0 else PackedByteArray()
	if b.size() != w * h:
		return {}
	return {"c0": int(s.get("c0", 0)), "r0": int(s.get("r0", 0)), "w": w, "h": h, "b": b}

# A seen from the table, as kept: its own keys only, a sane size ({} none).
static func clean_seen(sn) -> Dictionary:
	if not (sn is Dictionary) or not sn.has("d"):
		return {}
	var d := str(sn.d)
	if d.length() > 2000000:
		return {}
	return {"c0": int(sn.get("c0", 0)), "r0": int(sn.get("r0", 0)), "w": clampi(int(sn.get("w", 0)), 0, 2048), "h": clampi(int(sn.get("h", 0)), 0, 2048), "d": d}

# How much of the map is lifted, 0..1 (the DM's bar, the agent's summary); with fog areas, how much
# of them.
static func seen_share(rec: Dictionary) -> float:
	var c := seen_cells(rec)
	if c.is_empty():
		return 0.0
	var n := 0
	if areas_on(rec):
		var inside := _areas_data(rec, int(c.w), int(c.h), Vector2(int(c.c0), int(c.r0)), Vector2(SEEN_K, SEEN_K))
		var all := 0
		for i in inside.size():
			if inside[i] != 0:
				all += 1
				n += 1 if c.b[i] != 0 else 0
		return float(n) / all if all > 0 else 0.0
	for v in c.b:
		n += 1 if v != 0 else 0
	return float(n) / c.b.size()

# The DM's "Cover it all again".
static func cover_all(rec: Dictionary) -> void:
	rec.erase("seen")

# Lifts the fog where these see now. seers: [{"at": Vector2 (squares: the token's middle), "eyes":
# how far it sees in the dark (squares: its darkvision, else night eyes)}]; lights: MapShade.
# light_list's ({"at", "bright", "dim"} in squares). True when more was lifted. A seer's "look": the way they look, in
# degrees, when that's all they see (core/look.gd); where they stand is lifted too.
static func lift(rec: Dictionary, seers: Array, lights: Array) -> bool:
	if seers.is_empty():
		return false
	var span := grid_span(rec)
	var c0 := floori(span[0].x)
	var r0 := floori(span[0].y)
	var w := clampi((ceili(span[1].x) - c0) * SEEN_K, 1, 2048)
	var h := clampi((ceili(span[1].y) - r0) * SEEN_K, 1, 2048)
	var old := seen_cells(rec)
	var b := PackedByteArray()
	var moved: bool = old.is_empty() or old.c0 != c0 or old.r0 != r0 or old.w != w or old.h != h
	if moved:
		b.resize(w * h)
		b.fill(0)
		if not old.is_empty():  # the grid moved: what was lifted stays lifted where it still falls
			for y in int(old.h):
				for x in int(old.w):
					var nx := x + (int(old.c0) - c0) * SEEN_K
					var ny := y + (int(old.r0) - r0) * SEEN_K
					if old.b[y * int(old.w) + x] != 0 and nx >= 0 and ny >= 0 and nx < w and ny < h:
						b[ny * w + nx] = 1
	else:
		b = old.b
	var from := Vector2(c0, r0)
	var to := from + Vector2(w, h) / SEEN_K
	var walls := sight_walls(rec)
	var wk := walls.hash()
	var light := light_image(walls, place(rec), lights, from, to, SEEN_K)  # null in daylight
	var lb := light.get_data() if light != null and light.get_width() == w and light.get_height() == h else PackedByteArray()
	var reach := (to - from).length() + 2.0
	var k := Vector2(SEEN_K, SEEN_K)
	# Fog areas: in one, only out to fog_see from a token (outside them it lifts as usual, which
	# only an older app at the table shows).
	var areas := areas_on(rec)
	var inside := _areas_data(rec, w, h, from, k) if areas else PackedByteArray()
	var Look = load("res://core/look.gd")
	var more := false
	for sr in seers:
		var at: Vector2 = sr.at
		var los := PackedByteArray()
		los.resize(w * h)
		los.fill(0)
		at = eye(walls, at)
		los = _fill(los, w, h, [_poly_kept(walls, wk, at, reach)], from, k, 255)
		var near := PackedByteArray()
		near.resize(w * h)
		near.fill(0)
		near = _fill(near, w, h, [_poly_kept(walls, wk, at, maxf(0.5, float(sr.get("eyes", 0.0))))], from, k, 255)
		var in_fog := PackedByteArray()
		if areas:
			in_fog.resize(w * h)
			in_fog.fill(0)
			in_fog = _fill(in_fog, w, h, [_poly_kept(walls, wk, at, fog_see_squares(rec))], from, k, 255)
		var dark := light != null and lb.is_empty()  # the dark, but its picture didn't fit: only the near part
		var deg := int(sr.get("look", -1))
		for i in w * h:
			if b[i] == 0 and (near[i] != 0 or (los[i] != 0 and not dark and (lb.is_empty() or lb[i] != DARK))):
				if areas and inside[i] != 0 and in_fog[i] == 0:
					continue  # in the fog, too far
				if deg >= 0:
					var p := from + Vector2(i % w + 0.5, i / w + 0.5) / SEEN_K
					if not Look.ahead(sr.at, deg, p) and p.distance_to(sr.at) > 0.8:
						continue  # behind them
				b[i] = 1
				more = true
	if more or (moved and not old.is_empty()):
		rec["seen"] = {"c0": c0, "r0": r0, "w": w, "h": h, "d": Marshalls.raw_to_base64(b.compress(FileAccess.COMPRESSION_DEFLATE))}
	return more

# Explore's fog picture, pixels a square: finer with fog areas (their slanted edges don't show steps).
static func _explore_k(rec: Dictionary) -> int:
	return SEEN_K * 4 if areas_on(rec) else SEEN_K * 2

# The fog as Explore has it, as fog_image: 255 still fogged, 0 lifted.
static func _explore_image(rec: Dictionary, from: Vector2, to: Vector2) -> Image:
	var p := _pic_size(from, to, _explore_k(rec))
	var data := PackedByteArray()
	if areas_on(rec):  # only the fog areas are fogged
		data = _areas_data(rec, p.w, p.h, from, p.k)
	else:
		data.resize(p.w * p.h)
		data.fill(255)
	var c := seen_cells(rec)
	if not c.is_empty():
		var cb: PackedByteArray = c.b
		var cw := int(c.w)
		for y in p.h:
			var cy := floori((from.y + (y + 0.5) / p.k.y - int(c.r0)) * SEEN_K)
			if cy < 0 or cy >= int(c.h):
				continue
			for x in p.w:
				var cx := floori((from.x + (x + 0.5) / p.k.x - int(c.c0)) * SEEN_K)
				if cx >= 0 and cx < cw and cb[cy * cw + cx] != 0:
					data[y * p.w + x] = 0
	var img := Image.create_from_data(p.w, p.h, false, Image.FORMAT_L8, data)
	if areas_on(rec) and p.w >= 8 and p.h >= 8:
		# Smoothed (a quarter the size and back): the lifted half squares and the area's slanted
		# edge as soft lines on the DM's tint and the players' grey, not blocks.
		img.resize(p.w / 4, p.h / 4, Image.INTERPOLATE_BILINEAR)
		img.resize(p.w, p.h, Image.INTERPOLATE_BILINEAR)
	return img

# ---------- fog areas (Gabe, the DM, 2026-12-14: a woods map where "a grove of trees has the fog";
# the user's pick A, 2026-12-15, mockups/shots/app/fog-area-options.jpg) ----------
# Explore's fog only where the DM drew it (Box, Shape or Round in the Fog tool): once a map has a
# fog area, the rest of it shows as usual. An area has no walls or doors: it never stops a walk or a
# light. Inside one, everyone sees only rec.fog_see feet, so it lifts bit by bit; where nobody sees
# now it's remembered in grey, with no monsters. rec.fog_areas: [{"id", "pts": [[x, y]…]}] (squares).
const FOG_SEES := [5, 10, 15, 30]
const FOG_AREAS_MOST := 40

static func fog_areas_of(rec: Dictionary) -> Array:
	return rec.get("fog_areas", []) if rec.get("fog_areas") is Array else []

# Explore's fog only in the areas: Explore on, and at least one drawn.
static func areas_on(rec: Dictionary) -> bool:
	return explore_on(rec) and not fog_areas_of(rec).is_empty()

# How far everyone sees in a fog area, in feet (the DM's SEE: 5, 10, 15 or 30).
static func fog_see(rec: Dictionary) -> int:
	var v = rec.get("fog_see", 15)
	var f := int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 15
	return f if f in FOG_SEES else 15

static func new_fog_area(pts: PackedVector2Array) -> Dictionary:
	return {"id": "fa%d%03d" % [Time.get_unix_time_from_system(), randi() % 1000], "pts": _list_of(pts)}

# Fog areas as they came over the network: checked as rooms are, at most FOG_AREAS_MOST.
static func clean_fog_areas(list) -> Array:
	var out := []
	for r in clean_rooms(list):
		if out.size() >= FOG_AREAS_MOST:
			break
		out.append({"id": str(r.id).left(24), "pts": r.pts})
	return out

# The fog area at a point: the smallest there (-1 none).
static func fog_area_at(rec: Dictionary, p: Vector2) -> int:
	return room_at(fog_areas_of(rec), p)

static func _grid_feet(rec: Dictionary) -> float:
	var g = rec.get("grid", {})
	var f := int(g.get("feet", 5)) if g is Dictionary and typeof(g.get("feet", 5)) in [TYPE_INT, TYPE_FLOAT] else 5
	return float(f if f >= 1 else 5)

# How far everyone sees in a fog area, in squares.
static func fog_see_squares(rec: Dictionary) -> float:
	return fog_see(rec) / _grid_feet(rec)

# 255 in a fog area, 0 elsewhere, over w × h pixels from `from` (squares), k pixels a square. Each
# area on its own (the fill is even-odd: two overlapping in one go would cancel).
static func _areas_data(rec: Dictionary, w: int, h: int, from: Vector2, k: Vector2) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(w * h)
	data.fill(0)
	for a in fog_areas_of(rec):
		if a is Dictionary:
			var pts := pts_of(a)
			if pts.size() >= 3:
				data = _fill(data, w, h, [pts], from, k, 255)
	return data

# Explore's memory for the light layer (ui/fx/light.gdshader memo; fog: this map's fog_image): 0
# where the party has been. With fog areas, only in them: elsewhere the map is as it is without
# Explore (black in the dark and past the walls, not remembered grey).
static func memo_image(rec: Dictionary, fog: Image, from: Vector2, to: Vector2) -> Image:
	if fog == null or not areas_on(rec):
		return fog
	var p := _pic_size(from, to, _explore_k(rec))
	if fog.get_width() != p.w or fog.get_height() != p.h:
		return fog
	var inside := _areas_data(rec, p.w, p.h, from, p.k)
	var d := fog.get_data()
	for i in d.size():
		if inside[i] == 0:
			d[i] = 255
	return Image.create_from_data(p.w, p.h, false, Image.FORMAT_L8, d)

# A player's line of sight (ui/fx/map_shade.gd los_for: 255 where their token sees, from..to, k
# pixels a square) with fog areas: in an area, only out to fog_see from `at` (the walls still stop
# it); by daylight, all of the map outside the areas (the woods show as usual; not open: as far as the walls).
static func fog_cut(img: Image, rec: Dictionary, at: Vector2, from: Vector2, to: Vector2, k := 8, open := true) -> void:
	if img == null or not areas_on(rec):
		return
	var p := _pic_size(from, to, k)
	if img.get_width() != p.w or img.get_height() != p.h:
		return
	var walls := of(rec)
	var inside := _areas_data(rec, p.w, p.h, from, p.k)
	var near := PackedByteArray()
	near.resize(p.w * p.h)
	near.fill(0)
	near = _fill(near, p.w, p.h, [_poly_kept(walls, walls.hash(), eye(walls, at), fog_see_squares(rec))], from, p.k, 255)
	var day := place(rec) == "day"
	var d := img.get_data()
	for i in d.size():
		if inside[i] != 0:
			if near[i] == 0:
				d[i] = 0
		elif day and open:
			d[i] = 255
	img.set_data(p.w, p.h, false, Image.FORMAT_L8, d)
	# Smoothed (half the size and back): a slanted area edge as a soft line, not a staircase.
	if p.w >= 4 and p.h >= 4:
		img.resize(p.w / 2, p.h / 2, Image.INTERPOLATE_BILINEAR)
		img.resize(p.w, p.h, Image.INTERPOLATE_BILINEAR)

# Room i's own area as plain polygons to fill: its outline less its holes and the rooms inside it.
# Each hole is cut with a hair-thin slit up out of the room, so no polygon left has a hole (a
# polygon with a hole can't be filled in one go). For the rooms' tint on the DM's screen.
static func area_polys(rooms: Array, i: int) -> Array:
	if i < 0 or i >= rooms.size() or not (rooms[i] is Dictionary):
		return []
	var outer := pts_of(rooms[i])
	if outer.size() < 3:
		return []
	var cuts: Array = holes_of(rooms[i])
	for j in inner_rooms(rooms, i):
		cuts.append(pts_of(rooms[j]))
	var polys: Array = [outer]
	if cuts.is_empty():
		return polys
	var top := INF
	for p in outer:
		top = minf(top, p.y)
	for h in cuts:
		var hi := 0
		for k in h.size():
			if h[k].y < h[hi].y:
				hi = k
		var q: Vector2 = h[hi]
		var slit := PackedVector2Array([q + Vector2(-0.003, 0.01), q + Vector2(-0.003, top - 1.0 - q.y), q + Vector2(0.003, top - 1.0 - q.y), q + Vector2(0.003, 0.01)])
		var cut: PackedVector2Array = h
		var best := 0.0
		for m in Geometry2D.merge_polygons(h, slit):
			if absf(_area(m)) > best:
				best = absf(_area(m))
				cut = m
		var next := []
		for p in polys:
			var got := Geometry2D.clip_polygons(p, cut)
			# Pieces left turn the same way as the biggest; a hole (none, with the slit) the other.
			var big := -1
			for k in got.size():
				if big < 0 or absf(_area(got[k])) > absf(_area(got[big])):
					big = k
			for k in got.size():
				if Geometry2D.is_polygon_clockwise(got[k]) == Geometry2D.is_polygon_clockwise(got[big]):
					next.append(got[k])
		polys = next
	return polys.filter(func(p): return p.size() >= 3 and absf(_area(p)) > 0.01)

# ---- Light (the user, 2026-12-10: "walls, doors, light sources"; mockups/shots/app/light-options.jpg
# B, and "a darkvision player ... should have that vision equivalent on their map ... a player that
# does not have dark vision (humans) won't have this, it will be black"). Light stops at walls and
# closed doors (a window and an open door let it through); the light is the same on every screen,
# darkvision is each player's own.

const DARK := 0  # light_image's levels
const GREY := 64  # dark, but seen with darkvision (in grey)
const DIM := 160
const BRIGHT := 255

# The lights a token can carry or the DM can put down, [bright, dim (the whole reach)] in feet:
# the free rules' (a torch: 20 ft bright and 20 ft more dim; a lamp 15 and 30 more; the Light
# cantrip, "spell", as a torch); a brazier is ours. "hood": a Hooded Lantern with its hood down. A Flame Tongue
# ablaze and a Sun Blade out (both years, GLOWS). What glows has a kind of its own: core/table_net.gd blade_light puts a
# kind in GLOWS out with its item, so as "lantern" it put out the lanterns of whoever had one (a review, 2026-12-29).
const LIGHTS := {"torch": [20, 40], "lantern": [30, 60], "candle": [5, 10], "brazier": [10, 20], "lamp": [15, 45], "spell": [20, 40], "light": [20, 40], "flame": [20, 40], "flame+": [20, 40], "hood": [0, 5], "daylight": [60, 120], "invocation": [0, 30], "flame tongue": [40, 80], "sun blade": [15, 30], "bright gem": [30, 60], "bright robe": [30, 60]}
const GLOWS := {"Flame Tongue": "flame tongue", "Sun Blade": "sun blade", "Gem of Brightness": "bright gem", "Robe of Scintillating Colors": "bright robe"}  # core/item_play.gd SWITCHES: lit while they're on
const PLACES := ["day", "dim", "dark"]  # the place's own light (rec.light): daylight, dim, dark

static func place(rec: Dictionary) -> String:
	var p := str(rec.get("light", "day"))
	return p if p in PLACES else "day"

# The lights put down on the map: [{"at": [c, r] (squares, a square's middle), "k": a LIGHTS kind}]. A Light or a Continual
# Flame a player cast there has more: {id, by, who, on: the token it goes with, "" none} (core/shine.gd).
static func lights_of(rec: Dictionary) -> Array:
	return rec.get("lights", []) if rec.get("lights") is Array else []

# A list as it came over the network: only well-formed lights, at most 200.
static func clean_lights(list) -> Array:
	var out := []
	if not (list is Array):
		return out
	for l in list:
		if out.size() >= 200:
			break
		if not (l is Dictionary) or not (l.get("at") is Array) or (l.at as Array).size() != 2 or not LIGHTS.has(str(l.get("k", ""))):
			continue
		var p := Vector2(float(l.at[0]), float(l.at[1]))
		if p.is_finite() and absf(p.x) + absf(p.y) < 100000.0:
			out.append({"at": [_n(p.x), _n(p.y)], "k": str(l.k)})
			if str(l.get("id", "")) != "":
				out[-1].merge({"id": str(l.id).left(24), "by": str(l.get("by", "")).left(120), "who": str(l.get("who", "")).left(40), "on": str(l.get("on", "")).left(40)})
				if (l.get("till") is int or l.get("till") is float) and l.till > 0:
					out[-1]["till"] = int(l.till)
	return out

# The Light or Continual Flame somebody put on what this token has (a LIGHTS kind), "" for none.
static func light_on_it(rec: Dictionary, tk: Dictionary) -> String:
	var id := str(tk.get("id", ""))
	for l in lights_of(rec):
		if id != "" and l is Dictionary and str(l.get("on", "")) == id and LIGHTS.has(str(l.get("k", ""))):
			return str(l.k)
	return ""

# The lights in a character's gear, for the player's Light button (the user, 2026-12-10: "the
# player's light source should be based on their carried gear"): [{"k": a LIGHTS kind, "name": as
# on the sheet, "n": how many (0 for a spell)}], the gear first, then the Light cantrip if known. A
# bullseye lantern's cone is drawn as a hooded lantern's circle; lamp oil isn't a light.
static func gear_lights(ch: Dictionary) -> Array:
	var out := []
	var at := {}
	var re := RegEx.create_from_string("(?i)\\b(lantern|torch|candle|lamp)(es|s)?\\b")
	for it in ch.get("items", []) if ch.get("items") is Array else []:
		if not (it is Dictionary) or it.get("isContainer", false):
			continue
		var name := str(it.get("name", "")).strip_edges()
		var m := re.search(name)
		if m == null or name.to_lower().contains("oil"):
			continue
		var q = it.get("quantity", 1)
		var n := int(q) if (q is int or q is float) else 1
		if n <= 0:
			continue
		var low := name.to_lower()
		if at.has(low):
			out[at[low]].n += n
		else:
			at[low] = out.size()
			out.append({"k": "invocation" if low.contains("candle of invocation") else m.get_string(1).to_lower(), "name": name, "n": n})
			if low.contains("lantern") and low.contains("hooded"):
				out.append({"k": "hood", "name": name + ", hood down", "n": 0})
	for sp in ch.get("spells", []) if ch.get("spells") is Array else []:
		if sp is Dictionary and str(sp.get("name", "")).strip_edges().to_lower() == "light":
			out.append({"k": "light", "name": "Light (cantrip)", "n": 0})
			break
	for sp in ch.get("spells", []) if ch.get("spells") is Array else []:
		if sp is Dictionary and str(sp.get("name", "")).strip_edges().to_lower() == "daylight":
			out.append({"k": "daylight", "name": "Daylight (cast)", "n": 0})
			break
	var fl = ch.state.get("flame") if ch.get("state") is Dictionary else null  # a Continual Flame on what they hold, covered now
	if fl is Dictionary and LIGHTS.has(str(fl.get("k", ""))):
		out.append({"k": str(fl.k), "name": "Continual Flame", "n": 0})
	# A Flame Tongue ablaze, a Sun Blade out; a Mace of Disruption shines while it's held (both years, as the cantrip).
	out.append_array(_glowing(ch))
	for it in ch.get("items", []) if ch.get("items") is Array else []:
		if it is Dictionary and str(it.get("name", "")).strip_edges().begins_with("Mace of Disruption") and it.get("equipped", false) == true \
				and (it.get("attuned", false) == true or it.get("requiresAttunement", false) != true):
			out.append({"k": "spell", "name": str(it.name), "n": 0})
			break
	# A paladin's Sacred Weapon while it's on: bright 20 ft, dim 20 ft more, as the cantrip's.
	var st = ch.get("state")
	for r in st.get("itemsOn", []) if st is Dictionary and st.get("itemsOn") is Array else []:
		if r is Dictionary and str(r.get("kind", "")) == "feature" and str(r.get("name", "")) == "Sacred Weapon":
			out.append({"k": "spell", "name": "Sacred Weapon (%s)" % str(r.get("weapon", "")), "n": 0})
		elif r is Dictionary and str(r.get("kind", "")) == "spell" and str(r.get("name", "")) == "Produce Flame":  # 2014: 10 ft and 10 more; 2024: 20 and 20
			out.append({"k": "spell" if str(r.get("year", "")) == "2024" else "brazier", "name": "Produce Flame", "n": 0})
	return out

# The light of a blade that's switched on now (a LIGHTS kind), "" for none; the one that reaches furthest.
static func glow_of(ch: Dictionary) -> String:
	var out := ""
	for w in _glowing(ch):
		if out == "" or int(LIGHTS[w.k][1]) > int(LIGHTS[out][1]):
			out = str(w.k)
	return out

static func _glowing(ch: Dictionary) -> Array:
	var out := []
	if not (ch.get("items") is Array):
		return out
	for w in load("res://core/item_play.gd").switches(ch):
		if w.on and GLOWS.has(str(w.fam)):
			out.append({"k": GLOWS[str(w.fam)], "name": str(w.name), "n": 0})
	return out

# A token's light ("" none), as kept: only a LIGHTS kind.
static func token_light(tk: Dictionary) -> String:
	var k := str(tk.get("light", ""))
	return k if LIGHTS.has(k) else ""

# Walls for light, line of sight and Explore: when the map's default door look is an iron
# portcullis ("grate"), doors without their own override let sight and light through too.
# On the table's map the wall spells that stand there count too (the user, 2026-12-30: "we have to stop seeing and shooting
# through walls"; core/spell_walls.gd): how, "look" what blocks a look, "aim" what stops a shot or a spell at somebody (an
# invisible Wall of Force too), "burst" what an area doesn't spread through (solid ones only: a Wall of Fire is no cover).
static func sight_walls(rec: Dictionary, how := "look") -> Array:
	var ws := of(rec)
	var more: Array = spell_on(rec).get(how, [])
	if door_tex(rec) != "grate":
		return ws + more if more.size() else ws
	var out := []
	for w in ws:
		if w is Dictionary and str(w.get("k", "")) == "door" and seg_tex(w) == "":
			var x: Dictionary = w.duplicate()
			x["tex"] = "grate"
			out.append(x)
		else:
			out.append(w)
	return out + more

static var spell_lines := {}  # by table (its instance id): {rec: the map they stand on, look, aim, burst: their lines, sqs: their squares} (core/spell_walls.gd lay)

static func spell_on(rec: Dictionary) -> Dictionary:
	for id in spell_lines:
		if is_same(spell_lines[id].rec, rec):
			return spell_lines[id]
	return {}

# What the spells change of who sees what on this map, for a key kept beside its own walls and lights.
static func spell_key(rec: Dictionary) -> Array:
	var out := [spell_on(rec).get("look", [])]
	for id in spell_lights:
		if is_same(spell_lights[id].rec, rec):
			out.append(spell_lights[id].lights)
	return out

# Whoever stands in a wall spell's squares is in the wall, not on one side of it: seen, hit and healed from both, and they
# see out of both (the review, 2026-12-30: a fighter west of an orc in a Wall of Fire reached it, one east of it didn't).
# The walls without the pieces of such a line (sp; always the last in the list) in these spaces; past them it stops a look as before.
static func clear_of(walls: Array, spaces: Array) -> Array:
	if walls.is_empty() or not (walls[-1] is Dictionary and walls[-1].has("sp")):
		return walls
	var out := []
	for w in walls:
		if not (w is Dictionary and w.has("sp")):
			out.append(w)
			continue
		var left := [[a_of(w), b_of(w)]]
		for r in spaces:
			var next := []
			for s in left:
				next.append_array(_cut_by(s[0], s[1], Rect2(r)))
			left = next
		for s in left:
			out.append({"k": "wall", "sp": true, "a": [s[0].x, s[0].y], "b": [s[1].x, s[1].y]})
	return out

# A level or upright line from a on to b, less what lies in r.
static func _cut_by(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var x := 0 if a.y == b.y else 1
	var y := 1 - x
	if a[y] <= r.position[y] or a[y] >= r.end[y] or b[x] <= r.position[x] or a[x] >= r.end[x]:
		return [[a, b]]
	var out := []
	if a[x] < r.position[x]:
		var to := b
		to[x] = r.position[x]
		out.append([a, to])
	if b[x] > r.end[x]:
		var from := a
		from[x] = r.end[x]
		out.append([from, b])
	return out

static var spell_lights := {}  # as spell_lines: {rec, lights: those of the spells that lie there} (core/spell_light.gd lay)

static func stops_light(w: Dictionary, def_door_tex := "") -> bool:
	return str(w.get("k", "wall")) != "window" and not is_grate_door(w, def_door_tex) and shut(w)

# Where somebody at `at` (a space's middle) looks from, for sight_poly: on a wall's line, in their own room only
# (HAIR). In a doorway whose frame ends there, a little into the opening: a hair from its end, the frame hid a wide
# piece of the room. A torch they carry shines from there too; one put down on a wall lights both sides of it.
static func eye(walls: Array, at: Vector2) -> Vector2:
	walls = clear_of(walls, [Rect2i(Vector2i(at.floor()), Vector2i.ONE)])
	var here := at + HAIR
	var go := Vector2.ZERO
	for w in walls:
		if not (w is Dictionary) or not stops_light(w):
			continue
		var a := a_of(w)
		var b := b_of(w)
		for p in [[a, b], [b, a]]:
			var way: Vector2 = (p[0] - p[1]).normalized()
			if at.distance_to(p[0]) < 0.01 and way.dot(HAIR) > 0.0:
				go += way
	if go == Vector2.ZERO:
		return here
	var to := here + go.limit_length(1.0) * 0.1
	for w in walls:  # (not out of a round room, past the next piece of its wall)
		if w is Dictionary and stops_light(w) and Geometry2D.segment_intersects_segment(here, to, a_of(w), b_of(w)) != null:
			return here
	return to

# Where light (or a look, from eye) from `at` reaches, out to `radius` squares: a ray cast against the walls
# that stop it, as a polygon (star-shaped round `at`). Rays evenly round the circle, and two either
# side of each wall end, so a shadow's edge is sharp. A ray is tried only against the walls lying its way (by_way): on a map
# with 400 pieces of wall each try against them all took 115 ms (2026-12-28).
const WAYS := 256

static func sight_poly(walls: Array, at: Vector2, radius: float, n := 128) -> PackedVector2Array:
	var out := PackedVector2Array()
	if radius <= 0.0 or not at.is_finite():
		return out
	walls = clear_of(walls, [Rect2i(Vector2i(at.floor()), Vector2i.ONE)])
	var segs := []
	var angles := PackedFloat32Array()
	for k in n:
		angles.append(TAU * k / n)
	var ends := {}
	for w in walls:
		if not (w is Dictionary) or not stops_light(w):
			continue
		var a := a_of(w)
		var b := b_of(w)
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) >= radius:
			continue
		segs.append([a, b])
		for p in [a, b]:
			var key := Vector2i(roundi(p.x * 100.0), roundi(p.y * 100.0))
			if ends.has(key) or p.distance_to(at) >= radius or p.distance_to(at) < 0.001:
				continue
			ends[key] = true
			var ang := fposmod((p - at).angle(), TAU)
			angles.append(fposmod(ang - 0.0005, TAU))
			angles.append(fposmod(ang + 0.0005, TAU))
	angles.sort()
	var by_way := _by_way(segs, at)
	for ang in angles:
		var far := at + Vector2.from_angle(ang) * radius
		var best := radius
		for s in by_way[posmod(int(ang / TAU * WAYS), WAYS)]:
			var hit: Variant = Geometry2D.segment_intersects_segment(at, far, s[0], s[1])
			if hit != null:
				var d: float = at.distance_to(hit)
				if d > 0.0001 and d < best:
					best = d
		out.append(at + Vector2.from_angle(ang) * best)
	return out

# The walls (segs: [[a, b]]) by the way they lie from `at`: WAYS slices of the circle, each with every wall that reaches into
# it or the slice beside it. One that all but touches `at` lies every way.
static func _by_way(segs: Array, at: Vector2) -> Array:
	var out := []
	for i in WAYS:
		out.append([])
	for s in segs:
		var from := 0
		var n := WAYS
		if Geometry2D.get_closest_point_to_segment(at, s[0], s[1]).distance_to(at) > 0.01:
			var a: float = (s[0] - at).angle()
			var turn: float = wrapf((s[1] - at).angle() - a, -PI, PI)  # the short way round: a straight wall never takes half the circle
			from = floori(minf(a, a + turn) / TAU * WAYS) - 1
			n = mini(WAYS, ceili(absf(turn) / TAU * WAYS) + 3)
		for i in n:
			out[posmod(from + i, WAYS)].append(s)
	return out

# The light as a picture over the squares from..to, k pixels a square (as fog_image): DARK, DIM
# or BRIGHT. base: the place's light ("day", "dim" or "dark"). lights: [{"at": Vector2, "bright":
# squares, "dim": squares (the whole reach), "held": by somebody}]. Daylight: null (all bright, nothing to draw).
static func light_image(walls: Array, base: String, lights: Array, from: Vector2, to: Vector2, k := 8) -> Image:
	if base != "dim" and base != "dark":
		return null
	var p := _pic_size(from, to, k)
	var data := PackedByteArray()
	data.resize(p.w * p.h)
	data.fill(DIM if base == "dim" else DARK)
	# Dim first, then bright, each polygon on its own (the fill is even-odd: two overlapping in one
	# go would cancel), so where lights overlap the brighter wins.
	var wk := walls.hash()
	var ats := lights.map(func(l): return eye(walls, l.at) if l.get("held", false) else l.at)
	if base == "dark":
		for i in lights.size():
			data = _fill(data, p.w, p.h, [_poly_kept(walls, wk, ats[i], float(lights[i].dim))], from, p.k, DIM)
	for i in lights.size():
		data = _fill(data, p.w, p.h, [_poly_kept(walls, wk, ats[i], float(lights[i].bright))], from, p.k, BRIGHT)
	return Image.create_from_data(p.w, p.h, false, Image.FORMAT_L8, data)

# A light's polygon, kept while the walls and the light stay where they are: a torch carried
# across the map works out only its own light again, not every light's (the review, 2026-12-10: a
# phone, a map of round rooms). wk: the walls' hash.
static var _polys := {}

static func _poly_kept(walls: Array, wk: int, at: Vector2, r: float) -> PackedVector2Array:
	var key := "%d|%.3f,%.3f|%.3f" % [wk, at.x, at.y, r]
	if _polys.has(key):
		return _polys[key]
	if _polys.size() > 300:
		_polys.clear()
	var poly := sight_poly(walls, at, r)
	_polys[key] = poly
	return poly

# Darkvision on this screen (a player's own token: "a player that does not have dark vision (humans)
# won't have this, it will be black"): 255 where it sees, round each seer out to its range and up to
# the walls. seers: [{"at": Vector2, "range": squares, "lamp": round a light put down, not a look}]. None: null.
static func sight_image(walls: Array, seers: Array, from: Vector2, to: Vector2, k := 8) -> Image:
	if seers.is_empty():
		return null
	var p := _pic_size(from, to, k)
	var data := PackedByteArray()
	data.resize(p.w * p.h)
	data.fill(0)
	var wk := walls.hash()
	for s in seers:
		data = _fill(data, p.w, p.h, [_poly_kept(walls, wk, s.at if s.get("lamp", false) else eye(walls, s.at), float(s.range))], from, p.k, 255)
	return Image.create_from_data(p.w, p.h, false, Image.FORMAT_L8, data)

# How darkvision shows on the player's own screen (the map's "dv"; the user, 2026-12-10: "10 feet
# (so 2x 5 foot blocks) from the edge they get the light grey view, past that it's black ... a
# player with darkvision should not be able to see an entire map in a faded black"; the pictures
# in mockups/shots/app/darkvision-options.jpg):
#   "rules" (D, the way unless the DM switches; the user, 2026-12-10: "let's do 1 + 3", a human black
#     past the light, darkvision D): the sheet's range (the rules: darkness as dim, dim as bright),
#     clear for 10 ft, then fading to nothing at the range's end.
#   "short" (C, the DM's switch): 10 ft round them and 10 ft past every light; dim light stays dim.
# No darkvision (a human): night eyes, 5 ft round them, very dark (the user: "give humans and other
# not darkvision players a 5 foot darkvision range around them, the grey fade, but it can be really
# dark, like 98%. i can go outside at midnight and let my eyes adjust").
const DV_MODES := ["rules", "short"]
const DV_NEAR := 10.0  # feet
const NIGHT_FT := 5.0  # night eyes' reach past the token's edge
const NIGHT_DARK := 0.90  # how dark night eyes' grey is (1: black; the user, from 98, 95 and 90: "90% is the right number")
const SEEN := 16  # a sight_image value from which a token there is seen (the faint end of D's fade too)

static func dv_mode(rec: Dictionary) -> String:
	var m := str(rec.get("dv", "rules"))
	return m if m in DV_MODES else "rules"

# Fades a sight_image round at (squares): as it is out to near, down to nothing at far.
static func fade_sight(img: Image, from: Vector2, to: Vector2, at: Vector2, near: float, far: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var size := (to - from).max(Vector2.ONE)
	var k := Vector2(w / size.x, h / size.y)
	var data := img.get_data()
	# Only round the seer: past far it's black already (the sight stops at the range).
	var x0 := clampi(int((at.x - far - from.x) * k.x), 0, w)
	var x1 := clampi(ceili((at.x + far - from.x) * k.x), 0, w)
	var y0 := clampi(int((at.y - far - from.y) * k.y), 0, h)
	var y1 := clampi(ceili((at.y + far - from.y) * k.y), 0, h)
	var span := maxf(0.01, far - near)
	for y in range(y0, y1):
		var py := from.y + (y + 0.5) / k.y
		for x in range(x0, x1):
			var i := y * w + x
			if data[i] == 0:
				continue
			var d := Vector2(from.x + (x + 0.5) / k.x, py).distance_to(at)
			if d > near:
				data[i] = int(data[i] * clampf(1.0 - (d - near) / span, 0.0, 1.0))
	img.set_data(w, h, false, Image.FORMAT_L8, data)

# A picture's size for the squares from..to, k pixels a square at most (at most about a million
# pixels): {w, h, k (pixels a square, across and down)}.
static func _pic_size(from: Vector2, to: Vector2, k: int) -> Dictionary:
	var size := (to - from).max(Vector2.ONE)
	k = clampi(mini(k, int(sqrt(1048576.0 / (size.x * size.y)))), 1, 16)
	var w := clampi(ceili(size.x * k), 1, 4096)
	var h := clampi(ceili(size.y * k), 1, 4096)
	return {"w": w, "h": h, "k": Vector2(w / size.x, h / size.y)}

# The light at a point (in squares), from a light_image (and sight_image) over from..to: BRIGHT,
# DIM, GREY (dark, but seen with darkvision) or DARK. Off the picture or no picture: BRIGHT.
static func light_at(img: Image, from: Vector2, to: Vector2, p: Vector2, sight: Image = null) -> int:
	var v := _px(img, from, to, p, BRIGHT)
	if v == DARK and _px(sight, from, to, p, 0) >= SEEN:
		return GREY
	return v

# Whether a point (squares) is in a line-of-sight picture (sight_image round one token, the walls
# stopping it). No picture: yes.
static func in_view(los: Image, from: Vector2, to: Vector2, p: Vector2) -> bool:
	return _px(los, from, to, p, 255) > 127

static func _px(img: Image, from: Vector2, to: Vector2, p: Vector2, none: int) -> int:
	if img == null:
		return none
	var q := (p - from) / (to - from).max(Vector2.ONE) * Vector2(img.get_size())
	if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
		return none
	return roundi(img.get_pixel(int(q.x), int(q.y)).r * 255.0)
