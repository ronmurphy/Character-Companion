# Which way everyone looks (the user's idea, 2026-12-27; 120° their pick, 2026-12-28:
# mockups/shots/app/vision-cone-options.jpg): a house rule, off until the DM turns it on ("look" in core/table_net.gd
# HOUSE_DEFAULT), for sneaking and exploring. The free rules have no facing: the DM says who notices whom, and in a
# fight "most creatures stay alert for signs of danger all around" (SRD 5.1 page 80), so it's never on in one.
#   An enemy: only the DM sees where it looks, and nothing happens by itself: ui/guard_look.gd draws it and asks.
#   A player (the user, 2026-12-28: "all players and enemies have the 120 vision"; B in that picture): their own map
# shows monsters only in front of them, and the rest of it in grey (ui/fx/map_shade.gd, `mine`). Explore's fog lifts
# only where they looked (core/walls.gd lift), and their own copy of the night keeps only that (core/seen_walls.gd).
#   Not one that sees all round (all_round): many heads, no eyes to turn, or the DM's word.
# A token keeps its way as "facing": whole degrees, 0 to the right, 90 down the map.
extends RefCounted

const Walls := preload("res://core/walls.gd")
const Opp := preload("res://core/opp.gd")
const Hide := preload("res://core/hide.gd")
const Sight := preload("res://core/sight.gd")
const Monsters := preload("res://core/monsters.gd")
const MapPrep := preload("res://core/map_prep.gd")
const Fight := preload("res://core/fight.gd")
const MP := preload("res://core/map_photo.gd")

const WIDE := 120.0
const FIRST := 90  # never walked nor turned yet: down the map

# Has this table the rule (net null: a DM at home, with no table running).
static func ruled(net) -> bool:
	return str(net.house_rule("look") if net != null else load("res://core/table_net.gd").saved_house_rule("look")) == "on"

# …and does it count now: not in a fight.
static func on(net) -> bool:
	return ruled(net) and (net == null or not net.in_fight())

# One that watches: a living monster, or an NPC the DM made hostile.
static func guard(rec: Dictionary, tk) -> bool:
	if not (tk is Dictionary) or not Opp.is_monster(tk) or (tk.has("hp") and int(tk.hp) <= 0):
		return false
	return str(tk.get("npc", "")) == "" or str(MapPrep.npc(rec, str(tk.npc)).get("mood", "hostile")) == "hostile"

# One the rule leaves alone, since it sees all round: by the DM's word ("round" on its token: ui/map_menu.gd), else one
# with more heads than one (a hydra, an ettin, a death dog), or that has no eyes to turn (blind past its blindsight, or
# it can't be blinded: an ooze). What one year's stat block says of it goes for the other's.
static func all_round(tk: Dictionary) -> bool:
	if tk.has("round"):
		return tk.round == true
	var st := Monsters.of(tk)
	if st.is_empty():
		return false
	var key := hash([tk.get("art"), st.get("senses"), st.get("traits"), st.get("cond_immune")])
	if not _round.has(key):
		_round[key] = [st, Monsters.stats(str(tk.get("art", "")), "2014"), Monsters.stats(str(tk.get("art", "")), "2024")].any(func(b):
			return int(Sight.of_block(b).get("only", 0)) > 0 or str(b.get("cond_immune", "")).to_lower().contains("blinded") \
				or (b.get("traits") is Array and b.traits.any(func(x): return x is Dictionary and (str(x.get("name", "")).ends_with("Heads") or str(x.get("name", "")).ends_with("Headed")))))
	return _round[key]
static var _round := {}  # that, by its stat block

# The way this device's player looks on this map, in degrees; -1: all round (no such rule, a fight, no token of theirs
# on it, or a map that isn't the table's).
static func mine(rec: Dictionary, me: Dictionary) -> int:
	if not me.has("c"):
		return -1
	var net = load("res://core/table_net.gd").running(Engine.get_main_loop())
	if net == null or net.role == "" or not on(net) or MP.map_file(rec) != net.shared_file or (net.role != "host" and not rec.has("table")):
		return -1
	return facing(me)

# Is this point in front of one at `at` who looks that way (deg -1: all round).
static func ahead(at: Vector2, deg: int, p: Vector2) -> bool:
	return deg < 0 or (p - at).dot(dir(deg)) >= cos(deg_to_rad(WIDE / 2.0)) * at.distance_to(p) - 0.001

static func facing(tk: Dictionary) -> int:
	return posmod(int(tk.get("facing", FIRST)), 360)

static func dir(deg: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(deg))

static func mid(tk: Dictionary) -> Vector2:
	return load("res://ui/fx/map_shade.gd").mid(tk)

# The way it looks once it has walked from one place to another (middles, in squares): on in that direction; round a
# corner, the way of its last step. was: how it looked, when it hasn't moved.
static func walked(rec: Dictionary, from: Vector2, to: Vector2, n: int, was: int) -> int:
	if from.is_equal_approx(to):
		return was
	var walls := Walls.of(rec)
	var step := to - from
	if Walls.line_blocked(walls, from, to):
		var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
		var half := Vector2(n, n) / 2.0
		var way := Walls.walk_path(walls, Vector2i((from - half).round()), Vector2i((to - half).round()), int(g.get("across", 0)), int(g.get("down", 0)), n)
		if way.size() >= 2:
			step = Vector2(way[-1] - way[-2])
	return posmod(roundi(rad_to_deg(step.angle())), 360)

# What it has in front of it, to the walls: a polygon in squares, star-shaped round `at` (its first point).
static func cone(walls: Array, at: Vector2, deg: float, far: float) -> PackedVector2Array:
	var eye := Walls.eye(walls, at)
	return cut(eye, Walls.sight_poly(walls, eye, far), deg, far)

# …cut out of all it could see turning round (all: Walls.sight_poly from its eye), which stays the same as it turns.
static func cut(eye: Vector2, all: PackedVector2Array, deg: float, far: float) -> PackedVector2Array:
	if all.size() < 3:
		return PackedVector2Array()
	var from := deg - WIDE / 2.0
	var got := []  # [how far round from its right edge, the point]
	var round_ := PackedFloat32Array()
	for a in all:
		round_.append(fposmod(rad_to_deg((a - eye).angle()) - from, 360.0))
	for i in all.size():
		var j := (i + 1) % all.size()
		if round_[i] < WIDE:
			got.append([round_[i], all[i]])
		# The cone's two sides, where they cross the outline: between this point and the next.
		for edge in ([0.0] if round_[j] < round_[i] else []) + ([WIDE] if round_[i] < WIDE and (round_[j] >= WIDE or round_[j] < round_[i]) else []):
			var hit = Geometry2D.segment_intersects_segment(eye, eye + dir(from + edge) * far * 1.5, all[i], all[j])
			if hit is Vector2:
				got.append([edge, hit])
	got.sort_custom(func(x, y): return x[0] < y[0])
	var out := PackedVector2Array([eye])
	for g in got:
		if not out[-1].is_equal_approx(g[1]):
			out.append(g[1])
	return out

# What of its cone it really sees, to draw: {pts, idx: triangles, none over another; edge: what to draw a line round}.
# By day all of it. In the dark as far as its darkvision (in squares, as `sees` counts them), and past that what a light
# shows (lit: apart's pieces). One blind past its blindsight sees no further in any light. eye: where it looks from, for
# one that sees all round (poly hasn't got it).
static func seen(poly: PackedVector2Array, at: Vector2, eyes: Dictionary, feet: float, dark: bool, lit: Array, eye = null) -> Dictionary:
	var out := {"pts": PackedVector2Array(), "idx": PackedInt32Array(), "edge": []}
	if poly.size() < 3:
		return out
	var only := int(eyes.get("only", 0))
	if only <= 0 and (not dark or eyes.is_empty()):
		out.pts = poly if eye == null else PackedVector2Array([eye]) + poly
		for k in range(1, out.pts.size() - 1):  # a fan from its eye: a cone round a corner isn't one simple shape
			out.idx.append_array([0, k, k + 1])
		if eye != null:
			out.idx.append_array([0, poly.size(), 1])
		out.edge = [poly]
		return out
	var ft := only if only > 0 else int(eyes.dark)
	if ft >= feet:
		var c := at.floor() + Vector2.ONE * 0.5
		var h := Vector2.ONE * (floorf(ft / feet) + 0.5)
		out.edge = Geometry2D.intersect_polygons(poly, _box(Rect2(c - h, h * 2.0)))
	var pieces: Array = out.edge.duplicate()
	if only <= 0:
		var round_ := _bounds(poly)
		for l in lit:
			if not round_.intersects(l[1]):
				continue
			var rest: Array = Geometry2D.intersect_polygons(l[0], poly)
			for own in out.edge:
				rest = _all_but(rest, own)
			pieces.append_array(rest)
	for p in pieces:
		var n: int = out.pts.size()
		var tri := Geometry2D.triangulate_polygon(p)
		for k in tri.size():
			tri[k] += n
		out.pts.append_array(p)
		out.idx.append_array(tri)
	return out

# These shapes (lights' reaches) with nothing twice: [[a piece, its bounds]]. on_: such a list already, to add them to.
static func apart(shapes: Array, on_ := []) -> Array:
	var out := on_.duplicate()
	for s in shapes:
		if s.size() < 3:
			continue
		var b := _bounds(s)
		var rest := [s]
		for o in out:
			if b.intersects(o[1]):
				rest = _all_but(rest, o[0])
		out.append_array(rest.map(func(p): return [p, _bounds(p)]))
	return out

# What's left of these shapes without that one. One with a hole in it is cut in two through the hole.
static func _all_but(shapes: Array, gone: PackedVector2Array) -> Array:
	var out := []
	for s in shapes:
		var left: Array = Geometry2D.clip_polygons(s, gone)
		if left.any(func(p): return Geometry2D.is_polygon_clockwise(p)):
			var b := _bounds(s).grow(1.0)
			var x := _bounds(gone).get_center().x
			left = []
			for half in [Rect2(b.position, Vector2(x - b.position.x, b.size.y)), Rect2(Vector2(x, b.position.y), Vector2(b.end.x - x, b.size.y))]:
				for p in Geometry2D.intersect_polygons(s, _box(half)):
					left.append_array(Geometry2D.clip_polygons(p, gone))
		out.append_array(left.filter(func(p): return not Geometry2D.is_polygon_clockwise(p)))
	return out

static func _box(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

static func _bounds(p: PackedVector2Array) -> Rect2:
	var r := Rect2(p[0], Vector2.ZERO)
	for q in p:
		r = r.expand(q)
	return r

# Is any of that token in the cone: its middle, or a point near its edge (one who peeks round a corner; the user,
# 2026-12-28), but not one past a wall that runs through its square.
static func in_cone(poly: PackedVector2Array, walls: Array, p: Dictionary) -> bool:
	var m := mid(p)
	if Geometry2D.is_point_in_polygon(m + Walls.HAIR, poly):
		return true
	var r := (m.x - float(p.get("c", 0))) * 0.7
	for k in 8:
		var q := m + Vector2.from_angle(TAU * k / 8.0) * r
		if Geometry2D.is_point_in_polygon(q + Walls.HAIR, poly) and not Walls.line_blocked(walls, m, q):
			return true
	return false

# Could this one see that player's token: any of it in the cone, light enough for its eyes (the dark, its darkvision),
# not Invisible (unless it sees that), and not hidden with a Stealth total over its passive Perception.
# hid: that total, 0 when not hiding.
static func sees(rec: Dictionary, toks: Array, g: Dictionary, p: Dictionary, poly: PackedVector2Array, hid := 0, invisible := false) -> bool:
	if poly.size() < 3 or not in_cone(poly, Walls.of(rec), p):
		return false
	if hid > 0 and Hide.from(hid, g):
		return false
	var ft := Fight.squares_between(Vector2i(mid(g).floor()), Vector2i(mid(p).floor())) * maxi(1, int(MP.feet(rec)))
	var eyes := Sight.of_block(Monsters.of(g))
	if invisible and hid <= 0 and not Sight.sees_unseen(eyes, ft):
		return false
	return Sight.veiled(rec, toks, g, p, eyes, ft) == "" and Sight.unseen(eyes, Sight.light_at(rec, toks, p, true), ft) == ""

# What a Stealth check must reach for none of these to notice: over the best passive Perception (as Hide.from).
static func dc(guards: Array) -> int:
	return guards.reduce(func(n, g): return maxi(n, Hide.passive(g)), 0) + 1

# "Eri", "Eri and Holt", "Eri, Holt and Sela".
static func names(list: Array) -> String:
	return str(list[0]) if list.size() == 1 else ("" if list.is_empty() else ", ".join(list.slice(0, -1)) + " and " + str(list[-1]))
