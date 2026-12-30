# The wall spells on the map till they end (the user, 2026-12-30: "In the 2d map, we just kind of use the no go type blocks
# (but they can go in to unless the wall actually stops movement) but the appropriate color", "a small 3d wall if we are
# using 3d maps", and whoever moves into one is warned). Its caster draws it (ui/wall_place.gd): its squares are in the
# cast's line in History ("wall"), and core/lying.gd says how long it stands. Drawn by ui/fx/veil_layer.gd and
# ui/map_view_3d.gd. A wall between two squares is the row of squares it's drawn on: the map's reading, not the book's.
#   KINDS: ft: how long at most, ring: how wide a ring (0: none), bend: it may turn corners ("panels", "one continuous path"),
#     solid: nobody walks through, slow: difficult terrain, hurts: what it does to whoever goes in
extends RefCounted

const Area := preload("res://core/area.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Walls := preload("res://core/walls.gd")

# SRD 5.1 and 5.2, the same in both but for damage types.
const KINDS := {
	"Wall of Fire": {"ft": 60, "ring": 20, "hurts": "it burns whoever goes in, or ends a turn there"},
	"Wall of Thorns": {"ft": 60, "ring": 20, "slow": true, "hurts": "it cuts whoever goes in, or ends a turn there"},
	"Blade Barrier": {"ft": 100, "ring": 60, "slow": true, "hurts": "its blades cut whoever goes in"},
	"Wall of Ice": {"ft": 100, "ring": 20, "bend": true, "solid": true},
	"Wall of Stone": {"ft": 100, "ring": 0, "bend": true, "solid": true},
	"Wall of Force": {"ft": 100, "ring": 20, "bend": true, "solid": true},
	"Wind Wall": {"ft": 50, "ring": 0, "bend": true},
	"Prismatic Wall": {"ft": 90, "ring": 30, "hurts": "each of its layers asks a save of whoever goes through"},
}
const MOST := 240

static func kind(spell: String) -> Dictionary:
	return KINDS.get(SrdSpells.called(spell), {})

static func has(spell: String) -> bool:
	return KINDS.has(SrdSpells.called(spell))

# The squares from a to b, side by side all the way, so nobody slips through a corner.
static func row(a: Vector2i, b: Vector2i) -> Array:
	var d := (b - a).abs()
	var s := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	var at := a
	var i := Vector2i.ZERO
	var out := [a]
	while i.x < d.x or i.y < d.y:
		if (1 + 2 * i.x) * d.y < (1 + 2 * i.y) * d.x:
			at.x += s.x
			i.x += 1
		else:
			at.y += s.y
			i.y += 1
		out.append(at)
	return out

# Through every corner tapped, cut where its length runs out: {sqs: [Vector2i], used: squares of its length, ends: the corners as they stand}.
static func path(corners: Array, most: int) -> Dictionary:
	var out := {"sqs": [], "used": 0, "ends": []}
	for c in corners:
		if out.ends.is_empty():
			out.merge({"sqs": [c], "used": 1, "ends": [c]}, true)
			continue
		var a: Vector2i = out.ends[-1]
		var d: Vector2i = c - a
		var n := maxi(absi(d.x), absi(d.y))
		var go := mini(n, most - int(out.used))
		if go <= 0:
			continue
		var b := a + Vector2i((Vector2(d) * go / n).round())
		for q in row(a, b):
			if not out.sqs.has(q):
				out.sqs.append(q)
		out.used += go
		out.ends.append(b)
	return out

# A ring so many feet wide round a crossing.
static func ring(mid: Vector2, wide: int, feet: int) -> Array:
	var n := ceili(wide * 0.5 / feet) + 1
	var full := {}
	for r in range(int(mid.y) - n, int(mid.y) + n):
		for c in range(int(mid.x) - n, int(mid.x) + n):
			if Area.square_in_sphere(c, r, mid, wide / 2, feet):
				full[Vector2i(c, r)] = true
	var out := {}
	var core := full.keys().filter(func(q): return [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT].all(func(d): return full.has(q + d)))
	for q in core:  # (every square touching its hollow, the corners too: nobody slips out)
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				if not core.has(q + Vector2i(x, y)):
					out[q + Vector2i(x, y)] = true
	return out.keys()

static func squares_of(e: Dictionary) -> Dictionary:
	var out := {}
	for q in Walls.clean_nogo(e.get("wall")).slice(0, MOST):
		out[Vector2i(q[0], q[1])] = true
	return out

# Whose token stands on those squares: their ids (ticked for the caster as it's cast).
static func who(net, sqs: Array) -> Array:
	var set := {}
	for q in sqs:
		set[q] = true
	var M = load("res://core/monsters.gd")
	return net.table_tokens().filter(func(tk): return tk is Dictionary and tk.has("c") and str(tk.get("id", "")) != "" and Walls.nogo_hits(set, Vector2i(int(tk.c), int(tk.r)), M.squares(M.token_size(tk)))).map(func(tk): return str(tk.id))

# The walls that stand on the table's map: [{n, who, sqs, its}].
static func on(net, rec: Dictionary) -> Array:
	if net == null or net.role == "" or rec.is_empty() or not is_same(rec, net.host_rec()):
		return []
	return load("res://core/lying.gd").lines(net).filter(func(e): return e.has("wall")).map(func(e):
		return {"n": str(e.name), "who": str(e.get("who", "")), "sqs": squares_of(e), "its": kind(str(e.name))})

# For core/footing.gd: the squares nobody walks through, and those that cost double.
static func ground(net, rec: Dictionary) -> Dictionary:
	var out := {"shut": {}, "rough": {}}
	for w in on(net, rec):
		if w.its.has("solid"):
			out.shut.merge(w.sqs)
		elif w.its.has("slow"):
			out.rough.merge(w.sqs)
	return out

# The DM's no-go squares, and those a monster won't walk into by itself.
static func shuns(net, rec: Dictionary) -> Dictionary:
	var out := Walls.nogo_of(rec)
	for w in on(net, rec):
		if w.its.has("hurts"):
			out.merge(w.sqs)
	return out

# What a walk from was to `to` meets, n squares on a side: {} or {solid, say}. It goes round when that's no longer.
# over: it teleports, only where it lands counts; flies: a solid wall is no wall (10 feet high).
static func meets(net, rec: Dictionary, was: Vector2i, to: Vector2i, n := 1, over := false, flies := false) -> Dictionary:
	var all := on(net, rec)
	if all.is_empty() or was == to:
		return {}
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var cols := int(g.get("across", 0))
	var rows := int(g.get("down", 0))
	var map_walls: Array = Walls.of(rec)
	var solid := {}
	for w in all:
		if w.its.has("solid") and not flies:
			solid.merge(w.sqs)
			if Walls.nogo_hits(w.sqs, to, n) or (not over and Walls.walk_steps(map_walls, was, to, cols, rows, n) >= 0 and Walls.walk_steps(map_walls, was, to, cols, rows, n, solid) < 0):
				return {"solid": true, "say": "%s is in the way." % called(w)}
	for w in all:
		if not w.its.has("hurts"):
			continue
		if Walls.nogo_hits(w.sqs, to, n):
			return {"solid": false, "say": "That's in %s: %s." % [called(w), w.its.hurts]}
		if over or Walls.nogo_hits(w.sqs, was, n):  # (out of it)
			continue
		var straight := Walls.walk_steps(map_walls, was, to, cols, rows, n, solid)
		var round_it := Walls.walk_steps(map_walls, was, to, cols, rows, n, solid.merged(w.sqs))
		if straight >= 0 and (round_it < 0 or round_it > straight):
			return {"solid": false, "say": "That way goes through %s: %s." % [called(w), w.its.hurts]}
	return {}

static func called(w: Dictionary) -> String:
	return "%s's %s" % [w.who, w.n] if w.who != "" and w.who != "The DM" else "the " + w.n

# Its line in History. more: a monster's {mon: its token}, the DM's own hand's {hand: true}.
static func line(net, spell: String, who: String, sqs: Array, conc: bool, ed: String, more := {}) -> Dictionary:
	return {"id": net.new_id(), "k": "area", "who": who, "name": spell, "dev": net.my_id(), "in": [], "in_ids": [], "safe": [], "fx": "", "dt": "", "shape": "wall", "feet": sqs.size() * net.grid_feet(),
		"wall": sqs.map(func(q): return [q.x, q.y]), "at": Time.get_unix_time_from_system(), "stays": load("res://core/lying.gd").stays(net, spell, conc, ed, true).merged(more)}
