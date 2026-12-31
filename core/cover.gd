# Cover (SRD 5.1 "Cover", SRD 5.2 "Cover" in the rules glossary; the same in both): half cover is +2 to
# AC and Dexterity saving throws, three-quarters +5. Only when the attack or effect comes from the
# other side of what covers them, and only the best one counts (never added together). A creature
# between them gives half cover, a friend or an enemy. Total cover can't be targeted at all: that's
# core/walls.gd sees, not this.
# How much of a target is hidden isn't said by the rules for a map, so this is our own measure: lines
# from the attacker's space (its middle or a corner, whichever sees best) to points all over the
# target's. At least half of them stopped is half cover, at least three-quarters is three-quarters. A
# line through a window counts as half stopped (they stand behind its sill), one through a portcullis
# as three-quarters.
# The app suggests it (the table's rule "cover", core/table_net.gd HOUSE_DEFAULT) and the DM changes it
# on the card with one tap (ui/dm_card.gd, ui/hit_card.gd): a table or a tree in the map's picture is
# something only they can see.
extends RefCounted

const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")

const STEPS := [0, 2, 5]
const WORDS := {0: "No cover", 2: "Half cover", 5: "Three-quarters cover"}
const SHORT := {0: "", 2: "half cover", 5: "3/4 cover"}
const SIZES := "TSMLHG"

# What the DM's tap goes to next: none, half, three-quarters, none.
static func next(n: int) -> int:
	return STEPS[(maxi(0, STEPS.find(n)) + 1) % STEPS.size()]

# "Half cover +2", for the chip.
static func chip_words(n: int) -> String:
	return "%s%s" % [WORDS.get(n, "No cover"), (" +%d" % n) if n > 0 else ""]

static func rect(tk: Dictionary) -> Rect2i:
	var n := Monsters.squares(Monsters.token_size(tk))
	return Rect2i(int(tk.get("c", 0)), int(tk.get("r", 0)), n, n)

# The target b's cover from the attacker a, both tokens on map rec: {n: 0, 2 or 5, why: "Grik is
# between them", by: "creature" | "wall"}. toks: the map's tokens; low: ids of those too low to hide
# anyone (prone, down: the caller knows the fight).
static func between(rec: Dictionary, toks: Array, a: Dictionary, b: Dictionary, low := [], how := "aim") -> Dictionary:
	var ra := rect(a)
	return from(rec, toks, _views(ra), ra, b, [str(a.get("id", ""))], low, how)

# From a point in squares (where a Fireball lands: the effect comes from there).
static func from_point(rec: Dictionary, toks: Array, at: Vector2, b: Dictionary, low := []) -> Dictionary:
	return from(rec, toks, [at], Rect2i(), b, [], low, "burst")

# how: the walls that count (core/walls.gd sight_walls): "aim" for an attack; "burst" for an area's save, which a Wall of
# Fire's flames don't stop (Duet's list, 2026-12-31, #5).
static func from(rec: Dictionary, toks: Array, views: Array, ra: Rect2i, b: Dictionary, skip: Array, low: Array, how := "aim") -> Dictionary:
	var rb := rect(b)
	var out := {"n": 0, "why": "", "by": ""}
	if ra.has_area() and ra.intersects(rb):
		return out  # in the same space (a rider and their mount)
	var w := _walls(Walls.clear_of(Walls.sight_walls(rec, how), [ra, rb] if ra.has_area() else [rb]), views, rb)
	if w > 0:
		out = {"n": w, "why": "a wall is partly between them", "by": "wall"}
	if int(out.n) >= 2:
		return out  # a creature gives half at most, and only the best counts
	var size_b := _size(b)
	for x in toks:
		if not (x is Dictionary) or is_same(x, b) or str(x.get("id", "")) == str(b.get("id", "")) or str(x.get("id", "")) in skip or not _hides(x, low):
			continue
		var rx := rect(x)
		if rx.intersects(rb) or (ra.has_area() and rx.intersects(ra)) or size_b - _size(x) >= 2:
			continue  # on it (a mount, a rider), or too small to hide half of it (a wolf before a giant)
		if _crowd(rx, views, rb):
			return {"n": 2, "why": "%s is between them" % (str(x.get("name", "")) if str(x.get("name", "")) != "" else "someone"), "by": "creature"}
	return out

# Whether this token stands there as a creature that can hide someone.
static func _hides(x: Dictionary, low: Array) -> bool:
	if x.has("of") and x.get("steed", false) != true:
		return false  # a summoned weapon is no creature
	if x.has("hp") and int(x.hp) <= 0:
		return false
	return not (str(x.get("ds", "")) in ["down", "stable", "dead"]) and not (str(x.get("id", "")) in low)

static func _size(x: Dictionary) -> int:
	var i := SIZES.find(Monsters.token_size(x).left(1).to_upper())
	return i if i >= 0 else 2

# Where a creature in r looks from: its middle and its corners, pulled in a little as Walls.sees has them.
static func _views(r: Rect2i) -> Array:
	var lo := Vector2(r.position) + Vector2.ONE * 0.1
	var hi := Vector2(r.end) - Vector2.ONE * 0.1
	return [Vector2(r.position) + Vector2(r.size) / 2.0, lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)]

# Points all over a target's space, five a side.
static func _spots(r: Rect2i) -> Array:
	var out := []
	var lo := Vector2(r.position) + Vector2.ONE * 0.1
	var step := (Vector2(r.size) - Vector2.ONE * 0.2) / 4.0
	for i in 5:
		for j in 5:
			out.append(lo + Vector2(step.x * i, step.y * j))
	return out

# The walls' cover, from the best view: 0, 2 or 5.
static func _walls(walls: Array, views: Array, rb: Rect2i) -> int:
	# Only those near the lines: a big map has hundreds of pieces.
	var box := Rect2(rb)
	for v in views:
		box = box.expand(v)
	box = box.grow(0.01)
	var solid := []
	var bars := []
	var panes := []
	for w in walls:
		if not (w is Dictionary) or not Walls.shut(w):
			continue
		var p := Walls.a_of(w)
		if not box.intersects(Rect2(p, Vector2.ZERO).expand(Walls.b_of(w)).grow(0.01)):
			continue
		if Walls.stops_light(w):
			solid.append(w)
		elif str(w.get("k", "")) == "door":
			bars.append(w)
		else:
			panes.append(w)
	if solid.is_empty() and bars.is_empty() and panes.is_empty():
		return 0
	# Only what's on their own side of a wall that cuts their square (core/walls.gd _own).
	var mb := Vector2(rb.position) + Vector2(rb.size) / 2.0
	var spots := _spots(rb).filter(func(q): return not Walls.line_blocked(solid, mb, q))
	var best := 5
	for v in views:
		if v != views[0] and Walls.line_blocked(solid, views[0], v):
			continue
		var hard := 0
		var some := 0
		for q in spots:
			if Walls.line_blocked(solid, v, q) or Walls.line_blocked(bars, v, q):
				hard += 1
				some += 1
			elif Walls.line_blocked(panes, v, q):
				some += 1
		var n := 5 if hard * 4 >= spots.size() * 3 else (2 if some * 2 >= spots.size() else 0)
		best = mini(best, n)
		if best == 0:
			break
	return best

# Whether a creature in rx hides at least half of the target from every view: its body a circle in
# its space, not the whole square.
static func _crowd(rx: Rect2i, views: Array, rb: Rect2i) -> bool:
	var mid := Vector2(rx.position) + Vector2(rx.size) / 2.0
	var r := 0.4 * rx.size.x
	var spots := _spots(rb)
	for v in views:
		var hid := 0
		for q in spots:
			if Geometry2D.get_closest_point_to_segment(mid, v, q).distance_to(mid) < r:
				hid += 1
		if hid * 2 < spots.size():
			return false
	return true

# How much cover this character's attack or spell pays no heed to: 0, 2 (half) or 5 (three-quarters
# too). what: "spell" (a spell attack), "ranged" or "melee" (a weapon). From the words of their own
# features ("ignore half cover and three-quarters cover"), and a Wand of the War Mage in hand (half
# cover, spell attacks; both years).
static func ignores(ch: Dictionary, what: String) -> int:
	var n := 0
	if what == "spell" and not load("res://core/item_rules.gd").wearing(ch, "Wand of the War Mage").is_empty():
		n = 2
	for f in ch.get("features", []) if ch.get("features") is Array else []:
		if not (f is Dictionary):
			continue
		for part in str(f.get("description", "")).to_lower().split("."):
			if not (part.contains("ignore") and part.contains("cover")):
				continue
			var fits: bool = part.contains("spell") if what == "spell" else (what == "ranged" and not part.contains("spell"))
			if fits:
				n = maxi(n, 5 if part.contains("three-quarters") else (2 if part.contains("half") else 0))
	return n

# The same for a save, from the spell's own words (Sacred Flame, both years: "gains no benefit from
# cover for this saving throw", "from half cover or three-quarters cover for this save").
static func spell_ignores(sp: Dictionary) -> int:
	return 5 if RegEx.create_from_string("(?i)no benefit from (half |three-quarters )?cover").search(str(sp.get("description", ""))) != null else 0
