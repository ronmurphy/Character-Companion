# Furniture and other objects the DM puts down on a map (the user's idea, 2026-12-21: "rendered textures for things like
# beds, bed rolls, chests, alters, etc, as objects or tokens that can be placed down in 2d and 3d"; "if a fire place,
# camp fire, etc is placed, it can place a light there"). Kept with the map and sent to every screen beside its lights:
#   rec.things = [{"id", "k": an ALL kind, "at": [c, r] its middle (squares), "turn": degrees clockwise, "scale": 1.5, "out": true}]
# scale: how big the DM made it (SIZES; none: as it comes). out: a fire that's been put out. A burning one lights the map (lights; ui/fx/map_shade.gd light_list), so nobody has to
# put a light down too. In this first version they're only seen: they don't block a walk or a line, give no cover, and a
# chest holds nothing. Pictures and models: art/things (tools/bake_things.gd), drawn by ui/fx/map_things.gd.
extends RefCounted

const Walls := preload("res://core/walls.gd")

# w, h: how many squares it takes, not turned (its front to the bottom of the map, a bed's head to the top).
# fire: where its flame is, in squares (across, up, to the front). looks: how many shapes it comes in (art), so a wood isn't
# one tree over and over. light: a fire's, when it isn't FIRE's. own: its model has its own flames, and a second one for when
# it's out (art), so the app draws none on it.
const ALL := {
	"campfire": {"name": "Campfire", "w": 1, "h": 1, "fire": [0.0, 0.30, 0.0]},
	"fireplace": {"name": "Fireplace", "w": 2, "h": 1, "fire": [0.0, 0.36, 0.05]},
	"bed": {"name": "Bed", "w": 1, "h": 2},
	"bedroll": {"name": "Bedroll", "w": 1, "h": 2},
	"chest": {"name": "Chest", "w": 1, "h": 1},
	"bookshelf": {"name": "Bookshelf", "w": 2, "h": 1},
	"table": {"name": "Table", "w": 2, "h": 1},
	"chair": {"name": "Chair", "w": 1, "h": 1},
	"altar": {"name": "Altar", "w": 2, "h": 1},
	"barrel": {"name": "Barrel", "w": 1, "h": 1},
	"crate": {"name": "Crate", "w": 1, "h": 1},
	# For a tavern (the user, 2026-12-31: "all we are missing is benches and round tables, bar stools, and a general counter
	# top that i could overlap"). joins: laid over each other, their faces never lie just on one another (map_things.gd stands).
	"roundtable": {"name": "Round table", "w": 2, "h": 2},
	"stool": {"name": "Bar stool", "w": 1, "h": 1},
	"bench": {"name": "Bench", "w": 2, "h": 1},
	"counter": {"name": "Counter", "w": 2, "h": 1, "joins": true},
	"tent": {"name": "Tent", "w": 2, "h": 2},
	"log": {"name": "Log", "w": 2, "h": 1},
	"cart": {"name": "Cart", "w": 2, "h": 3},
	"tree": {"name": "Tree", "w": 2, "h": 2, "looks": 3},
	"fir": {"name": "Fir", "w": 2, "h": 2, "looks": 2},
	"bush": {"name": "Bush", "w": 1, "h": 1, "looks": 2},
	# 2026-12-31: Panel Maker's own objects, and the pillar, coffin, well, cauldron and rack made with its kit.
	"throne": {"name": "Throne", "w": 1, "h": 1},
	"armor": {"name": "Suit of armor", "w": 1, "h": 1},
	"rack": {"name": "Weapon rack", "w": 1, "h": 1},
	"treasure": {"name": "Treasure", "w": 2, "h": 1},
	"cauldron": {"name": "Cauldron", "w": 1, "h": 1},
	"globe": {"name": "Globe", "w": 1, "h": 1},
	"telescope": {"name": "Telescope", "w": 1, "h": 1},
	"pillar": {"name": "Pillar", "w": 1, "h": 1},
	"coffin": {"name": "Stone coffin", "w": 1, "h": 2},
	"gravestone": {"name": "Gravestone", "w": 1, "h": 1},
	"well": {"name": "Well", "w": 1, "h": 1},
	"fountain": {"name": "Fountain", "w": 2, "h": 2},
	"stall": {"name": "Market stall", "w": 2, "h": 1},
	"signpost": {"name": "Signpost", "w": 1, "h": 1},
	"cannon": {"name": "Cannon", "w": 2, "h": 2},
	"wheel": {"name": "Ship's wheel", "w": 1, "h": 1},
	"snowman": {"name": "Snowman", "w": 1, "h": 1},
	"sled": {"name": "Sled", "w": 2, "h": 1},
	"candles": {"name": "Candle stand", "w": 1, "h": 1, "fire": [0.0, 1.05, 0.0], "light": "candle", "own": true},
	"pumpkin": {"name": "Pumpkin", "w": 1, "h": 1, "fire": [0.0, 0.3, 0.3], "light": "candle", "own": true},
}
# The order they're picked from (ui/map_furnish.gd).
const GROUPS := [["Indoors", ["bed", "table", "roundtable", "chair", "stool", "bench", "counter", "bookshelf", "chest", "barrel", "crate", "altar"]],
	["Outdoors", ["tent", "bedroll", "log", "cart", "tree", "fir", "bush"]],
	["Castle", ["throne", "armor", "rack", "treasure", "cauldron", "globe", "telescope", "pillar"]],
	["Town", ["well", "fountain", "stall", "signpost", "gravestone", "coffin", "cannon", "wheel"]],
	["Fires", ["fireplace", "campfire", "candles", "pumpkin"]], ["Winter", ["snowman", "sled"]]]
# A fire's light, a core/walls.gd LIGHTS kind. Neither year's free rules give a campfire's, so this is ours: a torch's
# (20 ft bright and 20 more dim), since a campfire is no dimmer than a torch.
const FIRE := "torch"
const MOST := 200  # on one map
# What the DM can make a piece (the user, 2026-12-27: "a object's size adjuster is a good idea"), so it covers the one drawn
# on the map's picture; the last ones for "a very large tree, like a world tree or a redwood". A fire lights as far at any size.
const SIZES := [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0]

# The list as it's kept, to change; {} or an old map: none.
static func of(rec: Dictionary) -> Array:
	return rec.get("things", []) if rec.get("things") is Array else []

# Only the well-formed ones, to draw and to light with.
static func good(rec: Dictionary) -> Array:
	return of(rec).filter(fits)

static func fits(x) -> bool:
	if not (x is Dictionary) or not ALL.has(str(x.get("k", ""))) or not (x.get("at") is Array) or (x.at as Array).size() != 2:
		return false
	for v in x.at + [x.get("turn", 0)]:
		if not (v is float or v is int) or not is_finite(float(v)) or absf(float(v)) > 100000.0:
			return false
	return true

# A list as it came over the network: only the well-formed, each with an id of its own, at most MOST.
static func clean(list) -> Array:
	var out := []
	var ids := {}
	for x in list if list is Array else []:
		if out.size() >= MOST:
			break
		if not fits(x):
			continue
		var one := make(str(x.k), at_of(x), float(x.get("turn", 0)))
		var id := str(x.get("id", "")).left(24)
		if id != "" and not ids.has(id):
			one.id = id
		ids[one.id] = true
		resize(one, big(x))
		if x.get("out", false) is bool and x.get("out", false) and ALL[one.k].has("fire"):
			one["out"] = true
		out.append(one)
	return out

static func make(k: String, at: Vector2, turn := 0.0) -> Dictionary:
	return {"id": "t%08x" % randi(), "k": k, "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01)], "turn": roundi(fposmod(turn, 360.0)) % 360}

# How big it was made: 1 as it comes (and for anything that's no size).
static func big(x: Dictionary) -> float:
	var v = x.get("scale", 1.0)
	return clampf(float(v), SIZES[0], SIZES.back()) if (v is float or v is int) and is_finite(float(v)) else 1.0

static func resize(x: Dictionary, to: float) -> void:
	if is_equal_approx(to, 1.0):
		x.erase("scale")
	else:
		x["scale"] = snappedf(to, 0.01)

# The next size up (1) or down (-1); the same at the end.
static func next_size(x: Dictionary, way: int) -> float:
	var now := big(x)
	var on := SIZES.filter(func(s): return s > now + 0.001 if way > 0 else s < now - 0.001)
	return now if on.is_empty() else float(on[0] if way > 0 else on.back())

static func at_of(x: Dictionary) -> Vector2:
	return Vector2(float(x.at[0]), float(x.at[1]))

static func turn_of(x: Dictionary) -> float:
	return deg_to_rad(float(x.get("turn", 0)))

static func name_of(x: Dictionary) -> String:
	return str(ALL.get(str(x.get("k", "")), {}).get("name", "Object"))

# Its picture's and its model's name in art/things: tree, tree-2, tree-3. Its id says which, so it's the same on every screen
# and stays when it's moved.
static func art(x: Dictionary) -> String:
	var k := str(x.k)
	if ALL[k].get("own", false) and x.get("out", false) == true:
		return k + "-out"
	var n := posmod(str(x.get("id", "")).hash(), int(ALL[k].get("looks", 1)))
	return k if n == 0 else "%s-%d" % [k, n + 1]

static func size_of(k: String) -> Vector2:
	return Vector2(ALL[k].w, ALL[k].h)

# This one's: as big as it was made; and as it lies (sides).
static func takes(x: Dictionary) -> Vector2:
	return size_of(str(x.k)) * big(x)

static func lies(x: Dictionary) -> Vector2:
	return sides(str(x.k), float(x.get("turn", 0)), big(x))

static func burns(x: Dictionary) -> bool:
	return ALL.get(str(x.get("k", "")), {}).has("fire") and x.get("out", false) != true

# Its light when it burns, a core/walls.gd LIGHTS kind.
static func light_of(k: String) -> String:
	return str(ALL[k].get("light", FIRE))

# The light of the fires that burn, as core/walls.gd lights_of has the lights put down.
static func lights(rec: Dictionary) -> Array:
	var out := []
	for x in of(rec):
		if fits(x) and burns(x):
			out.append({"at": x.at, "k": light_of(str(x.k))})
	return out

# How many squares across and down as it lies: turned a quarter, its sides swap; at a slant, what it reaches over (to half a square).
# by: how big it was made.
static func sides(k: String, turn: float, by := 1.0) -> Vector2:
	var s := size_of(k) * by
	if square_on(turn):
		return Vector2(s.y, s.x) if posmod(roundi(turn / 90.0), 2) == 1 else s
	var a := deg_to_rad(turn)
	return (Vector2(absf(cos(a)) * s.x + absf(sin(a)) * s.y, absf(sin(a)) * s.x + absf(cos(a)) * s.y) * 2.0).ceil() / 2.0

static func square_on(turn: float) -> bool:
	return posmod(roundi(turn), 90) == 0

# Where it goes for a point: with snap its squares on the map's squares (at a slant they can't be: its middle on a corner, an
# edge's middle or a square's), else there. One of another size: as the nearest number of whole squares (2½: 2, so a size
# up from its own it stays where it is).
static func spot(k: String, turn: float, p: Vector2, snap := true, by := 1.0) -> Vector2:
	if not snap:
		return p
	if not square_on(turn):
		return (p * 2.0).round() / 2.0
	var s := (sides(k, turn, by) - Vector2(0.01, 0.01)).round().max(Vector2.ONE)
	return (p - s / 2.0).round() + s / 2.0

# The same, moved in from the map's edge until all of it is on the map (one with no grid's size: as it is).
static func inside(k: String, turn: float, p: Vector2, across: int, down: int, by := 1.0) -> Vector2:
	if across <= 0 or down <= 0:
		return p
	var h := sides(k, turn, by) / 2.0
	var m := Vector2(across, down) / 2.0
	return p.clamp(h.min(m), (m * 2.0 - h).max(m))

# Where a copy of it goes: beside it, clear of the other pieces, on the map and not past a wall; null when there's no such place near.
static func beside(rec: Dictionary, x: Dictionary, across: int, down: int) -> Variant:
	var k := str(x.k)
	var turn := float(x.get("turn", 0))
	var s := lies(x)
	for n in range(1, 4):
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var at: Vector2 = at_of(x) + d * s * n
			if not inside(k, turn, at, across, down, big(x)).is_equal_approx(at) or Walls.line_blocked(Walls.of(rec), at_of(x), at):
				continue
			var room := Rect2(at - s / 2.0, s).grow(-0.05)
			if not good(rec).any(func(o): return room.intersects(Rect2(at_of(o) - lies(o) / 2.0, lies(o)).grow(-0.05))):
				return at
	return null

# ---------- many at once: painted with the finger, or an area filled (ui/map_many.gd) ----------

# How far apart their middles are, in their own widths. Under 1, a wood's crowns touch.
const APART := {"thin": 1.7, "some": 1.1, "thick": 0.75}
# What stands on the squares (barrels, crates) has no crowns to overlap: how many of the free places are taken instead.
const TAKEN := {"thin": 0.2, "some": 0.45, "thick": 0.8}
const FREE := {"thin": 2, "some": 1, "thick": 0}  # painted: the squares left between two

# Trees and bushes: anywhere and any way round. The others stand on the squares, turned as they're put down one by one.
static func grows(k: String) -> bool:
	return ALL[k].has("looks")

# The area's pieces, by chance: none over another piece, a token (keep: Rect2s in squares) or the map's edge, no wall
# through one. pts: the area. Not more than the map still takes (MOST).
static func fill(rec: Dictionary, kinds: Array, pts: PackedVector2Array, how: String, keep: Array, across: int, down: int, rng: RandomNumberGenerator, turns := {}) -> Array:
	var out := []
	var room := MOST - of(rec).size()
	if kinds.is_empty() or pts.size() < 3 or room <= 0:
		return out
	var box := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		box = box.expand(p)
	var there := good(rec)  # and the new ones, as they come
	var near := _by_square(Walls.of(rec))
	if kinds.all(grows):
		# Points thrown at it until many in a row find no place: as many as fit, evenly but not in rows. The big ones first,
		# then no more small ones than those, or a mixed wood would be nearly all bushes (where no big one fits: as many as fit).
		var big := 0.0
		for k in kinds:
			big = maxf(big, size_of(str(k)).x)
		for small in [false, true]:
			var some := []
			for k in kinds:
				if (size_of(str(k)).x < big) == small:
					some.append(str(k))
			var most := mini(room, out.size() * 2) if small and out.size() else room
			var missed := 0
			while some.size() and missed < 200 and out.size() < most:
				var k := str(some[rng.randi() % some.size()])
				var at := box.position + Vector2(rng.randf(), rng.randf()) * box.size
				var one = _grown(near, there, k, at, 90.0 * (rng.randi() % 4), how, keep, across, down) if Geometry2D.is_point_in_polygon(at, pts) else null
				if one == null or not Geometry2D.is_point_in_polygon(at_of(one), pts):
					missed += 1
				else:
					missed = 0
					out.append(one)
					there.append(one)
		return out
	var spots := []
	for r in range(floori(box.position.y), ceili(box.end.y)):
		for c in range(floori(box.position.x), ceili(box.end.x)):
			spots.append(Vector2(c, r))
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var was = spots[i]
		spots[i] = spots[j]
		spots[j] = was
	for s in spots:
		if out.size() >= room:
			break
		var k := str(kinds[rng.randi() % kinds.size()])
		var turn := float(turns.get(k, 0)) if not grows(k) else 90.0 * (rng.randi() % 4)
		var at: Vector2 = s + sides(k, turn) / 2.0
		var over := Rect2(s, sides(k, turn)).grow(-0.1)
		var inside_it := [over.position, over.end, Vector2(over.position.x, over.end.y), Vector2(over.end.x, over.position.y)].all(func(p): return Geometry2D.is_point_in_polygon(p, pts))
		if not inside_it or rng.randf() > TAKEN[how]:
			continue
		var one = _one(_near(near, over), there, k, at, turn, how, keep, across, down)
		if one != null:
			out.append(one)
			there.append(one)
	return out

# The walls by the squares they run through, and those near a piece: a fill asks hundreds of times, on a map of hundreds of walls.
static func _by_square(walls: Array) -> Dictionary:
	var out := {}
	for w in walls:
		if not (w is Dictionary):
			continue
		var a := Walls.a_of(w)
		var b := Walls.b_of(w)
		for r in range(floori(minf(a.y, b.y) - 0.01), floori(maxf(a.y, b.y) + 0.01) + 1):
			for c in range(floori(minf(a.x, b.x) - 0.01), floori(maxf(a.x, b.x) + 0.01) + 1):
				out.get_or_add(Vector2i(c, r), []).append(w)
	return out

static func _near(by: Dictionary, box: Rect2) -> Array:
	var out := []
	for r in range(floori(box.position.y), floori(box.end.y) + 1):
		for c in range(floori(box.position.x), floori(box.end.x) + 1):
			out.append_array(by.get(Vector2i(c, r), []))
	return out

# The next one of a stroke, where the finger is now (there: the pieces so far, good()'s); null: too near another, or no room.
static func next(rec: Dictionary, there: Array, kinds: Array, at: Vector2, how: String, keep: Array, across: int, down: int, rng: RandomNumberGenerator, turns := {}) -> Variant:
	if kinds.is_empty() or of(rec).size() >= MOST:
		return null
	var k := str(kinds[rng.randi() % kinds.size()])
	if grows(k):
		return _grown(_by_square(Walls.of(rec)), there, k, at, 90.0 * (rng.randi() % 4), how, keep, across, down)
	var turn := float(turns.get(k, 0))
	var mid := spot(k, turn, at)
	var near := Rect2(mid, Vector2.ZERO).grow_individual(FREE[how], FREE[how], FREE[how], FREE[how])
	near = Rect2(near.position - sides(k, turn) / 2.0, near.size + sides(k, turn)).grow(-0.05)
	if FREE[how] and there.any(func(o): return not grows(str(o.k)) and near.intersects(Rect2(at_of(o) - lies(o) / 2.0, lies(o)).grow(-0.05))):
		return null
	return _one(Walls.of(rec), there, k, mid, turn, how, keep, across, down)

# A tree or a bush there; in a passage just as wide as it is, in the middle of that: its only place, never found by chance.
static func _grown(by: Dictionary, there: Array, k: String, at: Vector2, turn: float, how: String, keep: Array, across: int, down: int) -> Variant:
	var s := size_of(k)
	var walls := _near(by, Rect2(at - s / 2.0, s).grow(0.5)) if by.size() else []
	if walls.is_empty() or not _in_wall(walls, Rect2(at - s / 2.0, s).grow(-0.02)):
		return _one([], there, k, at, turn, how, keep, across, down)
	var one = null
	var mid := (at - s / 2.0).round() + s / 2.0
	for to in [[Vector2(mid.x, at.y), Vector2.RIGHT], [Vector2(at.x, mid.y), Vector2.DOWN]]:
		var box := Rect2(to[0] - s / 2.0, s).grow(-0.02)
		if [-0.1, 0.1].all(func(d): return _in_wall(walls, Rect2(box.position + to[1] * d, box.size))):
			one = _one(walls, there, k, to[0], turn, how, keep, across, down)
			if one != null:
				return one
	return null

static func _in_wall(walls: Array, box: Rect2) -> bool:
	return Walls.line_blocked(walls, box.position, box.end, true) or Walls.line_blocked(walls, Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), true)

# walls: the map's, or those near it.
static func _one(walls: Array, there: Array, k: String, at: Vector2, turn: float, how: String, keep: Array, across: int, down: int) -> Variant:
	if across > 0 and down > 0 and not inside(k, turn, at, across, down).is_equal_approx(at):
		return null
	var s := sides(k, turn)
	var slack := 0.0 if grows(k) else -0.05  # on the squares, two side by side only touch
	var mine := Rect2(at - s / 2.0, s).grow(slack)
	if keep.any(func(q): return mine.intersects(q)):
		return null
	for o in there:
		var ko := str(o.k)
		if grows(k) and grows(ko):
			if at.distance_to(at_of(o)) < (size_of(k).x + takes(o).x) / 2.0 * APART[how]:
				return null
		else:
			var so := lies(o)
			if mine.intersects(Rect2(at_of(o) - so / 2.0, so).grow(slack)):
				return null
	if walls.size() and _in_wall(walls, mine.grow(-0.02) if grows(k) else mine):  # (one that grows may touch it)
		return null
	return make(k, at, turn)

# The middles of its squares, as it's turned: what's asked for whether someone sees it.
static func mids(x: Dictionary) -> Array:
	var s := takes(x)
	var n := (s - Vector2(0.01, 0.01)).ceil()  # (one and a quarter: two, side by side)
	var out := []
	for r in int(n.y):
		for c in int(n.x):
			out.append(at_of(x) + (Vector2(c + 0.5, r + 0.5) / n * s - s / 2.0).rotated(turn_of(x)))
	return out

# The one under a point (squares), the last put down first; -1: none.
static func under(rec: Dictionary, p: Vector2) -> int:
	var list := of(rec)
	for i in range(list.size() - 1, -1, -1):
		if fits(list[i]) and covers(list[i], p):
			return i
	return -1

static func covers(x: Dictionary, p: Vector2) -> bool:
	var q := (p - at_of(x)).rotated(-turn_of(x)).abs()
	var s := takes(x) / 2.0
	return q.x <= s.x and q.y <= s.y
