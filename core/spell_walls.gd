# The wall spells on the map till they end (the user, 2026-12-30: "In the 2d map, we just kind of use the no go type blocks
# (but they can go in to unless the wall actually stops movement) but the appropriate color", "a small 3d wall if we are
# using 3d maps", and whoever moves into one is warned). Its caster draws it (ui/wall_place.gd): its squares are in the
# cast's line in History ("wall"), and core/lying.gd says how long it stands. Drawn by ui/fx/veil_layer.gd and
# ui/map_view_3d.gd. A wall between two squares is the row of squares it's drawn on: the map's reading, not the book's.
#   KINDS: ft: how long at most, ring: how wide a ring (0: none), bend: it may turn corners (Stone's panels, Wind's "one continuous path"; Force and Ice are "a flat surface", or a dome: a ring),
#     dark: nobody sees through (Fire and Prismatic are "opaque", Thorns "blocks line of sight", and stone is stone; Force is
#     invisible, and no book says ice hides you), solid: nobody walks through, nor does a shot or an area, slow: difficult terrain (four: 4 feet for each foot), hot: so many feet of one side burn whoever ends a turn there, hurts: what it does to whoever goes in
extends RefCounted

const Area := preload("res://core/area.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Walls := preload("res://core/walls.gd")

# SRD 5.1 and 5.2, the same in both but for damage types. Wall of Stone: "10-foot-by-20-foot panels that are only 3 inches
# thick", ten of them.
const KINDS := {
	"Wall of Fire": {"ft": 60, "ring": 20, "dark": true, "hot": 10, "hurts": "it burns whoever goes in, or ends a turn there"},
	"Wall of Thorns": {"ft": 60, "ring": 20, "dark": true, "slow": true, "four": true, "hurts": "it cuts whoever goes in, or ends a turn there"},
	"Blade Barrier": {"ft": 100, "ring": 60, "slow": true, "hurts": "its blades cut whoever goes in"},
	"Wall of Ice": {"ft": 100, "ring": 20, "solid": true},
	"Wall of Stone": {"ft": 200, "ring": 0, "bend": true, "solid": true, "dark": true},
	"Wall of Force": {"ft": 100, "ring": 20, "solid": true},
	"Wind Wall": {"ft": 50, "ring": 0, "bend": true},
	"Prismatic Wall": {"ft": 90, "ring": 30, "dark": true, "hurts": "each of its layers asks a save of whoever goes through"},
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
		return {"n": str(e.name), "who": str(e.get("who", "")), "sqs": squares_of(e), "its": kind(str(e.name)), "id": str(e.id), "e": e})

# For core/footing.gd: the squares nobody walks through, and those that cost double.
static func ground(net, rec: Dictionary) -> Dictionary:
	var out := {"shut": {}, "rough": {}}
	for w in on(net, rec):
		if w.its.has("solid"):
			out.shut.merge(w.sqs)
		elif w.its.has("slow"):
			for q in w.sqs:
				out.rough[q] = maxi(int(out.rough.get(q, 0)), 3 if w.its.has("four") else 1)  # (core/walls.gd slow_at: how many squares more)
	return out

# The lines one is for whoever looks or shoots (core/walls.gd sight_walls): through the middles of its squares, and to the
# outer edge at its two ends, so there's no gap beside it in a corridor.
static func lines_of(sqs: Dictionary) -> Array:
	var out := []
	var put := func(a: Vector2, b: Vector2): out.append({"k": "wall", "sp": true, "a": [a.x, a.y], "b": [b.x, b.y]})
	var half := Vector2(0.5, 0.5)
	for d in [Vector2i.RIGHT, Vector2i.DOWN]:
		var side := Vector2i(d.y, d.x)
		for q in sqs:
			if sqs.has(q - d):
				continue
			var e: Vector2i = q
			while sqs.has(e + d):
				e += d
			var alone: bool = e == q and not sqs.has(q + side) and not sqs.has(q - side)
			if e == q and not alone:
				continue
			var a := Vector2(q) + half
			var b := Vector2(e) + half
			if not sqs.has(q + side) and not sqs.has(q - side):
				a -= Vector2(d) * 0.5
			if not sqs.has(e + side) and not sqs.has(e - side):
				b += Vector2(d) * 0.5
			put.call(a, b)
	return out

# Lays down the lines of those that stand on the table's map now (core/table_net.gd _spell_walls_tick). True when that changed them.
static func lay(net) -> bool:
	var id: int = net.get_instance_id()
	var rec: Dictionary = net.host_rec() if net.role != "" else {}
	var now := {"rec": rec, "look": [], "aim": [], "burst": [], "sqs": {}}
	for w in on(net, rec):
		var ls := lines_of(w.sqs)
		if w.its.has("dark"):
			now.look.append_array(ls)
		if w.its.has("dark") or w.its.has("solid"):
			now.aim.append_array(ls)
			now.sqs.merge(w.sqs)
		if w.its.has("solid"):
			now.burst.append_array(ls)
	var was: Dictionary = Walls.spell_lines.get(id, {})
	if now.aim.is_empty():
		return Walls.spell_lines.erase(id)
	Walls.spell_lines[id] = now
	return was.is_empty() or not is_same(was.rec, rec) or was.aim != now.aim or was.look != now.look  # (another copy of the map, sent again: it was drawn without them)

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
		# In it already, a step along inside is no "enters the wall" (2024's Thorns: "a space in the wall", so there it is).
		if Walls.nogo_hits(w.sqs, was, n) and not (SrdSpells.called(w.n) == "Wall of Thorns" and str((w.e.get("stays", {}) as Dictionary).get("ed", "")) == "2024"):
			continue
		if Walls.nogo_hits(w.sqs, to, n):
			return {"solid": false, "id": w.id, "say": "That's in %s: %s." % [called(w), w.its.hurts]}
		if over or Walls.nogo_hits(w.sqs, was, n):  # (out of it)
			continue
		var straight := Walls.walk_steps(map_walls, was, to, cols, rows, n, solid)
		var round_it := Walls.walk_steps(map_walls, was, to, cols, rows, n, solid.merged(w.sqs))
		if straight >= 0 and (round_it < 0 or round_it > straight):
			return {"solid": false, "id": w.id, "say": "That way goes through %s: %s." % [called(w), w.its.hurts]}
	return {}

static func called(w: Dictionary) -> String:
	return "%s's %s" % [w.who, w.n] if w.who != "" and w.who != "The DM" else "the " + w.n

# What it does to whoever goes in, or starts or ends a turn there: {ab, dc, dice, type, half}, {} for one that only stands
# there (and Prismatic's seven layers, the DM's). lv: the slot, 0 its own level; dc 0 (the DM's own hand): 15.
static func hurt(spell: String, ed: String, dc := 0, lv := 0) -> Dictionary:
	var save := {"ab": "dex", "dc": dc if dc > 0 else 15, "half": true}
	match SrdSpells.called(spell):
		"Wall of Fire":  # (SRD: only as it appears does it ask a save)
			return {"ab": "", "dc": 0, "dice": "%dd8" % (5 + maxi(0, lv - 4)), "type": "fire", "half": false}
		"Wall of Thorns":
			return save.merged({"dice": "%dd8" % (7 + maxi(0, lv - 6)), "type": "slashing"})
		"Blade Barrier":
			return save.merged({"dice": "6d10", "type": "force" if ed == "2024" else "slashing"})
	return {}

# Wall of Fire's hot squares: within so many feet of one side, beside the wall itself, not past its ends. a, b: the line's
# ends (the same: a ring round mid); far: the side away from a → b's left hand, or a ring's outside.
static func hot_of(sqs: Array, a: Vector2i, b: Vector2i, mid, far: bool, spell: String, feet: int) -> Array:
	var n := int(kind(spell).get("hot", 0)) / maxi(1, feet)
	var set := {}
	for q in sqs:
		set[q] = true
	var out := {}
	var along := Vector2(b - a)
	var in_ring := {}
	if mid != null:
		var todo := [Vector2i((mid as Vector2).floor())]
		while todo.size() and in_ring.size() < 2000:
			var q: Vector2i = todo.pop_back()
			if set.has(q) or in_ring.has(q):
				continue
			in_ring[q] = true
			todo.append_array([q + Vector2i.UP, q + Vector2i.DOWN, q + Vector2i.LEFT, q + Vector2i.RIGHT])
	for q in sqs if n > 0 else []:
		for y in range(-n, n + 1):
			for x in range(-n, n + 1):
				var at: Vector2i = q + Vector2i(x, y)
				if set.has(at) or at.x < 0 or at.y < 0:
					continue
				if mid != null:
					if in_ring.has(at) != far:
						out[at] = true
					continue
				var way := along if along != Vector2.ZERO else Vector2.DOWN
				var t := way.dot(Vector2(at - a)) / way.length()
				if t > -0.6 and t < along.length() + 0.6 and (way.cross(Vector2(at - a)) < 0.0) == far:
					out[at] = true
	return out.keys()

static var _hot := {}  # a line's id → [what it was worked out from, its squares]

# Its hot squares on this map: a real wall or a shut door keeps the heat out.
static func hot_squares(net, e: Dictionary) -> Dictionary:
	if not e.get("hot") is Array or (e.hot as Array).is_empty():
		return {}
	var walls := Walls.of(net.host_rec())
	var key := [(e.hot as Array).size(), e.hot[0], walls.hash()]
	var had: Array = _hot.get(str(e.id), [])
	if had.size() and had[0] == key:
		return had[1]
	var out := {}
	var wall := squares_of(e).keys()
	for q in Walls.clean_nogo(e.hot).slice(0, MOST * 2):
		var at := Vector2i(q[0], q[1])
		var by: Array = wall.filter(func(w): return maxi(absi(w.x - at.x), absi(w.y - at.y)) <= 3)
		if walls.is_empty() or by.any(func(w): return Walls.sees(walls, Rect2i(w, Vector2i.ONE), Rect2i(at, Vector2i.ONE), true)):
			out[at] = true
	if _hot.size() > 40:
		_hot.clear()
	_hot[str(e.id)] = [key, out]
	return out

# Those that hurt, as core/turn_due.gd's lines have a monster's lasting spells (core/monster_zones.gd on), with the
# squares they're on: {by, who, n, w: when, h: what, since, sqs, hot}. by: its caster, "wall:" and its line for the DM's own.
static func zones(net, rec: Dictionary) -> Array:
	var Zones = load("res://core/monster_zones.gd")
	var out := []
	for w in on(net, rec):
		var h: Dictionary = w.e.h if w.e.get("h") is Dictionary else {}
		var s: Dictionary = w.e.stays
		var rule: Dictionary = Zones.rule(SrdSpells.called(w.n), str(s.get("ed", "2014")))
		if h.is_empty() or rule.is_empty():
			continue
		var by := str(s.get("mon", ""))
		if by == "" and s.get("hand", false) != true:
			by = net.id_of_dev(str(w.e.get("dev", "")))
		out.append({"by": by if by != "" else "wall:" + w.id, "who": w.who if w.who != "The DM" else "", "n": SrdSpells.called(w.n), "w": rule, "since": str(s.get("turn", "")), "at": null, "sqs": w.sqs, "hot": hot_squares(net, w.e), "id": w.id,
			"hide_dc": w.e.get("hide_dc", false) == true, "h": {"y": str(s.get("ed", "2014")), "ab": str(h.get("ab", "")).left(3), "dc": clampi(int(h.get("dc", 0)), 0, 40), "dice": str(h.get("dice", "")).left(12), "type": str(h.get("type", "")).left(12), "half": h.get("half", false) == true, "conc": false}})
	return out

# Where a token stands to one of those: "in" the wall itself, "hot" beside its hot side, or "".
static func stands(z: Dictionary, tk: Dictionary) -> String:
	if not tk.has("c") or not z.has("sqs"):
		return ""
	var M = load("res://core/monsters.gd")
	var at := Vector2i(int(tk.c), int(tk.r))
	var n: int = M.squares(M.token_size(tk))
	return "in" if Walls.nogo_hits(z.sqs, at, n) else "hot" if Walls.nogo_hits(z.get("hot", {}), at, n) else ""

# Its line in History. more: a monster's {mon: its token}, the DM's own hand's {hand: true}; does: {h: hurt(), hot: hot_of()}.
static func line(net, spell: String, who: String, sqs: Array, conc: bool, ed: String, more := {}, does := {}) -> Dictionary:
	var hot := {"hot": (does.hot as Array).map(func(q): return [q.x, q.y])} if (does.get("hot", []) as Array).size() else {}
	if (does.get("h", {}) as Dictionary).size():
		hot.merge({"h": does.h, "hide_dc": net.is_dm() and load("res://ui/save_call.gd").hides_dc()})
	return hot.merged({"id": net.new_id(), "k": "area", "who": who, "name": spell, "dev": net.my_id(), "in": [], "in_ids": [], "safe": [], "fx": "", "dt": "", "shape": "wall", "feet": sqs.size() * net.grid_feet(),
		"wall": sqs.map(func(q): return [q.x, q.y]), "at": Time.get_unix_time_from_system(), "stays": load("res://core/lying.gd").stays(net, spell, conc, ed, true).merged(more)})
