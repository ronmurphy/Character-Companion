# Area spells (the user's pick, 2026-12-07: A in mockups/shots/app/area-spell-options.png): the
# shape and size come from the spell on the sheet (D&D Beyond's range.aoeType / aoeValue, kept by
# core/import_ddb.gd), and from what the spell itself says when the sheet has none (the user:
# "check what the spell itself says, it may be in the player sheet itself").
extends RefCounted

const U := preload("res://core/util.gd")
const Walls := preload("res://core/walls.gd")

# {shape: "sphere" | "cone" | "cube" | "line", size: feet (a sphere's radius, a cone's or line's
# length, a cube's side), width: a line's width, range: feet from the caster (0: from the caster,
# as a cone), from_self: the area starts at the caster}, or {} when the spell has no area.
# Call Lightning's area is its bolt's (both years: "each creature within 5 feet of that point"), not the
# cloud's 60 feet, which D&D Beyond's data and the words' first radius both give (Duet, 2026-12-23).
const BY_NAME := {"Call Lightning": {"shape": "sphere", "size": 5}}

# 2024's Call Lightning: the cloud is "above yourself", 60 ft round, and stays where it was cast; each bolt goes to a point
# under it (the owner, 2027-01-02: straight overhead, and a word when it's past that, never a refusal). spec.cloud: its
# middle, {x, y} in squares. Counted straight, as an area's squares are and as the ring is drawn. "": under it, or no cloud.
const CLOUD_FT := 60
const CLOUD_RING := Color(0.72, 0.55, 1.0, 0.8)

static func cloud_words(spec: Dictionary, a: Dictionary, sq_feet: int) -> String:
	if not (spec.get("cloud") is Dictionary) or a.is_empty():
		return ""
	var off := _corner(middle(a, sq_feet)).distance_to(cloud_at(spec)) * sq_feet
	return "" if off <= CLOUD_FT + 0.01 else "Outside your storm cloud: %d ft from where you cast it (%d ft)" % [ceili(off - 0.01), CLOUD_FT]

static func cloud_at(spec: Dictionary) -> Vector2:
	return Vector2(float(spec.cloud.x), float(spec.cloud.y))

# lv: the level it's cast at, for a radius that grows with it (Confusion, Fog Cloud).
static func of_spell(sp: Dictionary, lv := 0) -> Dictionary:
	if BY_NAME.has(str(sp.get("name", ""))):
		var own: Dictionary = BY_NAME[str(sp.name)].duplicate()
		own.merge({"range": _range_feet(sp), "from_self": false})
		return own
	var rg = sp.get("range")
	var desc := str(sp.get("description", ""))
	var out := {}
	if rg is Dictionary and str(U.orv(rg.get("aoeType"), "")) != "" and int(U.num(rg.get("aoeValue"))) > 0:
		var kind := str(rg.aoeType).to_lower()
		var shape: String = {"sphere": "sphere", "cylinder": "sphere", "emanation": "sphere", "radius": "sphere", "cone": "cone", "cube": "cube", "square": "cube", "line": "line"}.get(kind, "")
		if shape != "":
			out = {"shape": shape, "size": int(U.num(rg.aoeValue)), "range": int(U.num(rg.get("feet"))),
				"from_self": str(U.orv(rg.get("origin"), "")).to_lower() == "self"}
	# A line's length from its words when the data's is shorter (2024's Lightning Bolt: 5, its words
	# "a 100-foot-long, 5-foot-wide Line").
	if str(out.get("shape", "")) == "line":
		var t := _from_text(desc)
		if str(t.get("shape", "")) == "line" and int(t.size) > int(out.size):
			out.size = int(t.size)
	if out.is_empty():
		out = _from_text(desc)
		if not out.is_empty():
			out["range"] = _range_feet(sp)
			out["from_self"] = out.shape in ["cone", "line"] and out.range <= 0
	if out.is_empty():
		return {}
	if out.shape == "sphere" and int(out.size) <= 5 and "5-foot-diameter sphere" in desc.to_lower():
		out.merge({"shape": "cube", "size": 5, "flat": true}, true)  # a Flaming Sphere: one square, not the four round a crossing
	if out.shape == "sphere" and lv > 0:
		var up := RegEx.create_from_string("(?i)radius[^.]*increases by (\\d+) feet for each (?:spell )?slot level above (\\d+)").search(desc)
		if up != null:
			out.size = int(out.size) + int(up.get_string(1)) * maxi(0, lv - int(up.get_string(2)))
	if out.shape == "line":
		var w := RegEx.create_from_string("(\\d+)(?: feet|-foot)[- ]wide").search(desc)
		out["width"] = int(w.get_string(1)) if w != null else 5
	return out

# "a 20-foot-radius sphere", "a 15-foot cone", "a 15-foot cube", "a line 100 feet long and 5 feet wide".
# Not light's reach ("sheds bright light in a 20-foot radius": Flaming Sphere, Fire Shield, Sunbeam;
# the review, 2026-12-09); a "5-foot-diameter sphere" is one square (Flaming Sphere 2024).
static func _from_text(desc: String) -> Dictionary:
	var d := desc.to_lower()
	for mr in RegEx.create_from_string("(\\d+)[- ]foot[- ]radius").search_all(d):
		if not d.substr(maxi(0, mr.get_start() - 11), mini(11, mr.get_start())).ends_with("light in a "):
			return {"shape": "sphere", "size": int(mr.get_string(1))}
	var m := RegEx.create_from_string("(\\d+)-foot-diameter sphere").search(d)
	if m != null:
		return {"shape": "sphere", "size": maxi(5, int(m.get_string(1)) / 2)}
	m = RegEx.create_from_string("spreading to a radius of (\\d+) feet").search(d)  # Storm of Vengeance's cloud
	if m != null:
		return {"shape": "sphere", "size": int(m.get_string(1))}
	m = RegEx.create_from_string("(\\d+)-foot cone").search(d)
	if m != null:
		return {"shape": "cone", "size": int(m.get_string(1))}
	m = RegEx.create_from_string("(\\d+)-foot cube").search(d)
	if m != null:
		return {"shape": "cube", "size": int(m.get_string(1))}
	m = RegEx.create_from_string("(\\d+)[- ]foot square").search(d)  # on the ground: Entangle, Black Tentacles (not Wall of Ice's "10-foot-square panels")
	if m != null:
		return {"shape": "cube", "size": int(m.get_string(1)), "flat": true}  # flat: called a square
	m = RegEx.create_from_string("line (?:of [a-z ]+ )?(\\d+) feet long|(\\d+)-foot-long,? (?:\\d+-foot-wide )?line").search(d)
	if m != null:
		return {"shape": "line", "size": int(m.get_string(1) if m.get_string(1) != "" else m.get_string(2))}
	return {}

static func _range_feet(sp: Dictionary) -> int:
	var rg = sp.get("range")
	if rg is Dictionary:
		if str(U.orv(rg.get("origin"), "")).to_lower() == "sight" and int(U.num(rg.get("feet"))) <= 0:
			return 5280  # as far as you see (2014 Storm of Vengeance), not "from you"
		return int(U.num(rg.get("feet")))
	var m := RegEx.create_from_string("(\\d+)\\s*(feet|ft)").search(str(rg).to_lower())
	return int(m.get_string(1)) if m != null else 0

# Is a square (its top-left corner at c, r) in a sphere centred on `origin` (in squares, on a grid
# corner), radius `feet`? The square counts when its middle is inside (the grid's usual rule).
static func square_in_sphere(c: int, r: int, origin: Vector2, feet: int, sq_feet: int) -> bool:
	var mid := Vector2(c + 0.5, r + 0.5)
	return mid.distance_to(_corner(origin)) * sq_feet <= float(feet) + 0.01

# A sphere's point a little off a wall on the grid's line (placed): its squares are counted from the grid's corner still,
# or it got to one more on the caster's side.
static func _corner(at: Vector2) -> Vector2:
	return at.round() if at.distance_to(at.round()) < 0.15 else at

# The tokens a sphere covers (any of a big token's squares counts): their indexes in `toks`.
# span: a Callable giving a token's squares on a side.
static func in_sphere(toks: Array, origin: Vector2, feet: int, sq_feet: int, span: Callable) -> Array:
	var out := []
	for i in toks.size():
		var tk = toks[i]
		if not (tk is Dictionary) or not tk.has("c"):
			continue
		var n: int = span.call(tk)
		var hit := false
		for dx in n:
			for dy in n:
				if square_in_sphere(int(tk.c) + dx, int(tk.r) + dy, origin, feet, sq_feet):
					hit = true
		if hit:
			out.append(i)
	return out

# ---------- every shape (the user's pick A, 2026-12-08: cone, cube and line too) ----------
# An area on the grid, in squares: {shape, size (feet), width (a line's, feet), at (a sphere's
# middle on a grid corner; where a cone or line starts), dir (a cone's or line's way, a unit
# vector), box (a cube: Rect2 in squares), from (a cube's point of origin, when not the nearest)}. A square counts when its middle is inside, close to
# the rules' "at least half of the square"; a line's also when it crosses a quarter (LINE_SHARE).
static func covers(a: Dictionary, c: int, r: int, sq_feet: int) -> bool:
	var mid := Vector2(c + 0.5, r + 0.5)
	var reach := float(a.get("size", 0)) / sq_feet
	match str(a.get("shape", "")):
		"sphere":
			return mid.distance_to(_corner(a.at)) <= reach + 0.001
		"cube":
			return (a.box as Rect2).has_point(mid)
		"cone", "line":
			var v: Vector2 = mid - a.at
			var along: float = v.dot(a.dir)
			var across: float = absf(v.cross(a.dir))
			var inside: bool = along > 0.0 and along <= reach + 0.001
			if str(a.shape) == "cone":
				return inside and across <= along * 0.5 + 0.001  # a cone is as wide as it is far
			if inside and across <= float(a.get("width", 5)) / sq_feet * 0.5 + 0.001:
				return true
			return line_share(a, c, r, sq_feet) >= LINE_SHARE
	return false

# A line takes a square it crosses by at least a quarter, not only one whose middle it covers (the
# user's rule B, 2026-12-10: Eri's Lightning Bolt went past an armour a third of the way into its
# square), so what the map shows is what gets hit. Just over a quarter: a line laid along the
# diagonal touches its neighbours by exactly a quarter, at a corner, and stays one square wide.
const LINE_SHARE := 0.26

# How much of a square (its top-left corner at c, r) a line covers, 0 to 1.
static func line_share(a: Dictionary, c: int, r: int, sq_feet: int) -> float:
	var sq := PackedVector2Array([Vector2(c, r), Vector2(c + 1, r), Vector2(c + 1, r + 1), Vector2(c, r + 1)])
	var got := 0.0
	for p: PackedVector2Array in Geometry2D.intersect_polygons(sq, outline(a, sq_feet)):
		var s := 0.0
		for i in p.size():
			s += p[i].cross(p[(i + 1) % p.size()])
		got += absf(s) * 0.5
	return got

# The tokens an area covers (any of a big token's squares counts), but not `skip` (the caster of
# a cone, line or cube from themselves): their indexes in `toks`.
static func in_area(toks: Array, a: Dictionary, sq_feet: int, span: Callable, skip := -1) -> Array:
	var out := []
	for i in toks.size():
		var tk = toks[i]
		if i == skip or not (tk is Dictionary) or not tk.has("c"):
			continue
		var n: int = span.call(tk)
		var hit := false
		for dx in n:
			for dy in n:
				if covers(a, int(tk.c) + dx, int(tk.r) + dy, sq_feet) and open_to(a, int(tk.c) + dx, int(tk.r) + dy):
					hit = true
		if hit:
			out.append(i)
	return out

# In the area, and yet nobody a spell can hurt: a dead monster (a player at 0 is still hit, and so is a troll: fire stops
# its Regeneration, core/turn_due.gd clings), or a summoned weapon.
static func nobody(net, tk: Dictionary) -> bool:
	return (tk.has("of") and tk.get("steed", false) != true) or (str(tk.get("owner", "")) == "" and not tk.get("me", false) and tk.has("hp") and int(tk.hp) <= 0 \
		and not load("res://core/turn_due.gd").clings(net, str(tk.get("id", ""))))

# ---------- walls (both years: "If no unblocked straight line extends from the point of origin to a location within the
# area of effect, that location isn't included"; 2024 the same in its glossary) ----------
# What stops a line is what gives total cover (core/cover.gd): a wall or a shut door, not a window or a grate.

# 2014's Fireball, fogs and the like: "spreads around corners". 2024's words haven't got it, so they go straight.
static func goes_round(sp: Dictionary) -> bool:
	return str(U.orv(sp.get("description"), "")).to_lower().contains("spreads around corners")

# The area a with the walls near it: a.walls, a.eye (where its lines start) and a.round (the squares a spell that
# goes round corners gets to). No wall near: a as it is, and all as without walls.
# mid: the caster's middle, in squares (null: not on the map). from_self: a cube that starts at the caster.
# known: the parts of those walls to count, for what a player is shown (ui/fx/map_shade.gd seen_part).
static func walled(a: Dictionary, walls: Array, sq_feet: int, mid = null, from_self := false, round := false, known := Callable()) -> Dictionary:
	if walls.is_empty() or a.is_empty():
		return a
	var reach := float(a.size) / sq_feet
	var box := Rect2(a.box) if str(a.shape) == "cube" else Rect2(a.at, Vector2.ZERO).grow(reach + 1.0)
	# Its point of origin often lies on a grid line, so on a wall: a little to the caster's side of it ("comes into
	# being on the near side"). A cube's is on a face (feet_from): one placed from afar goes from there inward.
	var eye: Vector2 = a.get("at", Vector2.ZERO)
	var to: Vector2 = mid if mid is Vector2 else eye
	if str(a.shape) == "cube":
		if not (mid is Vector2):
			to = box.get_center()
		eye = a.from if a.get("from") is Vector2 else to.clamp(box.position, box.end)
		if not from_self:
			to = box.get_center()
		eye += (to - eye).limit_length(0.1)
	if from_self and mid is Vector2:
		box = box.expand(mid)
	box = box.expand(eye).grow(0.01)
	var near := walls.filter(func(w): return w is Dictionary and Walls.stops_light(w) and box.intersects(Rect2(Walls.a_of(w), Vector2.ZERO).expand(Walls.b_of(w)).grow(0.01)))
	if known.is_valid():
		near = known.call(near)
	if near.is_empty():
		return a
	if mid is Vector2:
		eye = Walls._off(Walls.look_ends(near, true), mid, eye)
	if from_self and mid is Vector2:
		if Walls.line_blocked(near, mid, eye):
			eye = mid  # a wall between the caster and the edge of their space: it doesn't start past it
	return a.merged({"walls": near, "eye": eye, "round": _spread(near, eye, ceili(reach)) if round else {}})

# The squares it gets to round corners, from the nearest one whose middle has a clear line to where it starts: the
# square under that point can have its middle in the next room.
static func _spread(near: Array, eye: Vector2, steps: int) -> Dictionary:
	var c := Vector2i(eye.floor())
	var from := c
	var least := INF
	for y in range(-1, 2):
		for x in range(-1, 2):
			var m := Vector2(c + Vector2i(x, y)) + Vector2.ONE * 0.5
			if m.distance_to(eye) < least and not Walls.line_blocked(near, eye, m):
				least = m.distance_to(eye)
				from = c + Vector2i(x, y)
	return Walls.reach(near, from, steps) if least < INF else {}

# A sphere or a cube aimed from the caster's space r at a place past a wall: it starts on the near side of it (both
# years; short: true). On the wall itself: a little to the caster's side. known: as walled, for what a player is shown.
static func placed(a: Dictionary, walls: Array, r: Rect2i, known := Callable()) -> Dictionary:
	if walls.is_empty() or not str(a.get("shape", "")) in ["sphere", "cube"]:
		return a
	# Only the walls between the two: this runs at every move of the finger, and a dungeon has hundreds.
	var span := (Rect2(a.box) if str(a.shape) == "cube" else Rect2(a.at, Vector2.ZERO)).merge(Rect2(r)).grow(0.2)
	var ws := walls.filter(func(w): return w is Dictionary and span.intersects(Rect2(Walls.a_of(w), Vector2.ZERO).expand(Walls.b_of(w)).grow(0.01)))
	if known.is_valid():
		ws = known.call(ws)
	if str(a.shape) == "cube":
		return _cube_placed(a, ws, r)
	var at := Walls.near_side(ws, r, a.at, true)
	if at == a.at:
		return a
	return a.merged({"at": at}, true) if at.distance_to(a.at) < 0.3 else a.merged({"at": at, "short": true}, true)

# A cube, a square at a time nearer until the side it starts from is in a clear line. Where it's aimed, a corner of it
# will do (from): its point of origin is anywhere on a face, and through a door she may see only the far end of one.
static func _cube_placed(a: Dictionary, walls: Array, r: Rect2i) -> Dictionary:
	var box: Rect2 = a.box
	var mid := Vector2(r.position) + Vector2(r.size) / 2.0
	var way := mid - box.get_center()
	var n := maxi(1, ceili(maxf(absf(way.x), absf(way.y))))
	var ends := Walls.look_ends(walls, true)
	for k in n + 1:
		var b := Rect2(box.position + (way * k / n).round(), box.size)
		var face := mid.clamp(b.position, b.end)
		if Walls.sees_spot(ends, r, face + (b.get_center() - face).limit_length(0.1)):
			return a if k == 0 else a.merged({"box": b, "short": true}, true)
		if k == 0:
			var ps := [b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)]
			ps.sort_custom(func(p, q): return p.distance_squared_to(mid) < q.distance_squared_to(mid))
			for p: Vector2 in ps:
				if Walls.sees_spot(ends, r, p + (b.get_center() - p).limit_length(0.1)):
					return a.merged({"from": p}, true)
	return a

# Whether an area gets to a square past the walls: a line from its origin to the square's middle or a corner, as
# Walls.sees has them (someone just round a corner is in it, with cover).
static func open_to(a: Dictionary, c: int, r: int) -> bool:
	if not a.has("walls") or (a.round as Dictionary).has(Vector2i(c, r)):
		return true
	var pts := Walls._look_pts(Rect2i(c, r, 1, 1))
	for i in pts.size():
		# (A corner past a wall that cuts the square is in the next room: it's no part of who stands here.)
		if not Walls.line_blocked(a.walls, a.eye, pts[i]) and (i == 0 or not Walls.line_blocked(a.walls, pts[0], pts[i])):
			return true
	return false

# The squares to colour when walls stop part of an area; null when they don't (the whole shape is drawn). Not for
# one past DRAW_MOST feet (Storm of Vengeance): thousands of squares at each move of the finger.
const DRAW_MOST := 120

static func squares(a: Dictionary, sq_feet: int) -> Variant:
	if not a.has("walls") or int(a.size) > DRAW_MOST:
		return null
	var n := ceili(float(a.size) / sq_feet) + 1
	var box := Rect2i(a.box) if str(a.shape) == "cube" else Rect2i(Vector2i((a.at as Vector2).floor()), Vector2i.ONE).grow(n)
	var out := []
	var cut := false
	for r in range(box.position.y, box.end.y):
		for c in range(box.position.x, box.end.x):
			if covers(a, c, r, sq_feet):
				if open_to(a, c, r):
					out.append(Vector2i(c, r))
				else:
					cut = true
	return out if cut else null

# The line round those squares, as pairs of points: each side with no coloured square across it.
static func edges(sqs: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var on := {}
	for q in sqs:
		on[q] = true
	for q in sqs:
		var p := Vector2(q)
		for s in [[Vector2i.UP, p, p + Vector2.RIGHT], [Vector2i.DOWN, p + Vector2.DOWN, p + Vector2.ONE], [Vector2i.LEFT, p, p + Vector2.DOWN], [Vector2i.RIGHT, p + Vector2.RIGHT, p + Vector2.ONE]]:
			if not on.has(q + s[0]):
				out.append_array([s[1], s[2]])
	return out

# A cube that starts from the caster (Thunderwave): n × n squares touching the caster's token
# (s × s from c0), on the side nearest `want` (its wished top-left corner), never over it.
static func cube_beside(c0: Vector2i, s: int, n: int, want: Vector2) -> Rect2:
	var best := Rect2(Vector2(c0.x + s, c0.y), Vector2(n, n))
	var best_d := INF
	for x in range(c0.x - n, c0.x + s + 1):
		for y in range(c0.y - n, c0.y + s + 1):
			# A side against the caster (the caster is on one of its faces), not just a corner.
			var side_x := (x == c0.x - n or x == c0.x + s) and y > c0.y - n and y < c0.y + s
			var side_y := (y == c0.y - n or y == c0.y + s) and x > c0.x - n and x < c0.x + s
			if not (side_x or side_y):
				continue
			var d := Vector2(x, y).distance_to(want)
			if d < best_d:
				best_d = d
				best = Rect2(Vector2(x, y), Vector2(n, n))
	return best

# The outline to draw, in squares: a polygon (sphere: none, it's a circle).
static func outline(a: Dictionary, sq_feet: int) -> PackedVector2Array:
	var reach := float(a.get("size", 0)) / sq_feet
	match str(a.get("shape", "")):
		"cube":
			var b: Rect2 = a.box
			return PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)])
		"cone":
			var side: Vector2 = Vector2(-a.dir.y, a.dir.x) * reach * 0.5
			var far: Vector2 = a.at + a.dir * reach
			return PackedVector2Array([a.at, far + side, far - side])
		"line":
			var half: Vector2 = Vector2(-a.dir.y, a.dir.x) * float(a.get("width", 5)) / sq_feet * 0.5
			var end: Vector2 = a.at + a.dir * reach
			return PackedVector2Array([a.at + half, end + half, end - half, a.at - half])
	return PackedVector2Array()

# The area's middle, in squares: where a spell from afar lands (the bead flies there; its range).
static func middle(a: Dictionary, sq_feet: int) -> Vector2:
	match str(a.get("shape", "")):
		"cube":
			return (a.box as Rect2).get_center()
		"cone", "line":
			return a.at + a.dir * float(a.size) / sq_feet * 0.5
	return a.at

# An area as plain numbers, for the table's history (it travels as JSON), and back.
static func to_entry(a: Dictionary) -> Dictionary:
	var e := {"shape": str(a.shape), "feet": int(a.size)}
	match str(a.shape):
		"cone", "line":
			e.merge({"ax": a.at.x, "ay": a.at.y, "dx": a.dir.x, "dy": a.dir.y, "w": int(a.get("width", 5))})
		"cube":
			e.merge({"bx": a.box.position.x, "by": a.box.position.y, "bn": a.box.size.x})
			if a.get("from") is Vector2:
				e.merge({"ax": a.from.x, "ay": a.from.y})
		_:
			e.merge({"c": a.at.x, "r": a.at.y})
	return e

static func from_entry(e: Dictionary) -> Dictionary:
	var a := {"shape": str(e.get("shape", "sphere")), "size": int(e.get("feet", 20))}
	match a.shape:
		"cone", "line":
			a.merge({"at": Vector2(float(e.ax), float(e.ay)), "dir": Vector2(float(e.dx), float(e.dy)), "width": int(e.get("w", 5))})
		"cube":
			a["box"] = Rect2(Vector2(float(e.bx), float(e.by)), Vector2(float(e.bn), float(e.bn)))
			if e.has("ax") and e.has("ay"):
				a["from"] = Vector2(float(e.ax), float(e.ay))
		_:
			a["shape"] = "sphere"
			a["at"] = Vector2(float(e.get("c", 0)), float(e.get("r", 0)))
	return a

# How far an area's point of origin is from the caster's token, in feet, by the table's count (a
# diagonal step is one square, as the target picker counts; Duet's code check, 2026-12-17: Shatter
# 47 ft away said "67 ft away", measured straight to the area's middle): from the nearest of the
# caster's squares (n on a side) to the area's point, or for a cube to the nearest point of its box
# ("a cube's point of origin lies anywhere on a face of the cubic effect", SRD 5.1).
static func feet_from(tk: Dictionary, a: Dictionary, sq_feet: int, n := 1) -> int:
	var lo := Vector2(float(tk.c), float(tk.r)) + Vector2.ONE * 0.5  # its first square's middle
	var hi := lo + Vector2.ONE * float(maxi(1, n) - 1)  # its last square's middle
	var p: Vector2 = a.get("at", (lo + hi) * 0.5)
	if str(a.get("shape", "")) == "cube" and a.get("box") is Rect2:
		var box: Rect2 = a.box
		var mid := (lo + hi) * 0.5
		p = Vector2(clampf(mid.x, box.position.x, box.end.x), clampf(mid.y, box.position.y, box.end.y))
	var dx := maxf(0.0, maxf(lo.x - p.x, p.x - hi.x))
	var dy := maxf(0.0, maxf(lo.y - p.y, p.y - hi.y))
	return int(round(maxf(dx, dy) * sq_feet))

# Evocation wizards (Sculpt Spells, 2nd level): when casting an evocation spell, up to 1 + its
# level creatures are kept safe (no damage; the SRD's School of Evocation). 0: none.
static func sculpt_max(ch: Dictionary, sp: Dictionary, level: int) -> int:
	if str(U.orv(sp.get("school"), "")).to_lower() != "evocation":
		return 0
	for f in ch.get("features", []):
		if f is Dictionary and str(f.get("name", "")).to_lower() == "sculpt spells":
			return 1 + maxi(level, int(U.num(sp.get("level"))))
	return 0
