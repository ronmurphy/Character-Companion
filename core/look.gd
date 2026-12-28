# Which way a monster looks (the user's idea, 2026-12-27; 120° their pick, 2026-12-28:
# mockups/shots/app/vision-cone-options.jpg): a house rule, off until the DM turns it on ("look" in core/table_net.gd
# HOUSE_DEFAULT), for sneaking past guards. The free rules have no facing: the DM says who notices whom, and in a
# fight "most creatures stay alert for signs of danger all around" (SRD 5.1 page 80), so it's never on in one.
# Only the DM sees it, and nothing happens by itself: ui/guard_look.gd draws it and asks.
# A monster's token keeps its way as "facing": whole degrees, 0 to the right, 90 down the map.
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

# Could this one see that player's token: its middle in the cone, light enough for its eyes (the dark, its darkvision),
# not Invisible (unless it sees that), and not hidden with a Stealth total over its passive Perception.
# hid: that total, 0 when not hiding.
static func sees(rec: Dictionary, toks: Array, g: Dictionary, p: Dictionary, poly: PackedVector2Array, hid := 0, invisible := false) -> bool:
	if poly.size() < 3 or not Geometry2D.is_point_in_polygon(mid(p) + Walls.HAIR, poly):
		return false
	if hid > 0 and Hide.from(hid, g):
		return false
	var ft := Fight.squares_between(Vector2i(mid(g).floor()), Vector2i(mid(p).floor())) * maxi(1, int(MP.feet(rec)))
	var eyes := Sight.of_block(Monsters.of(g))
	if invisible and hid <= 0 and not Sight.sees_unseen(eyes, ft):
		return false
	return Sight.unseen(eyes, Sight.light_at(rec, toks, p, true), ft) == ""

# What a Stealth check must reach for none of these to notice: over the best passive Perception (as Hide.from).
static func dc(guards: Array) -> int:
	return guards.reduce(func(n, g): return maxi(n, Hide.passive(g)), 0) + 1

# "Eri", "Eri and Holt", "Eri, Holt and Sela".
static func names(list: Array) -> String:
	return str(list[0]) if list.size() == 1 else ("" if list.is_empty() else ", ".join(list.slice(0, -1)) + " and " + str(list[-1]))
