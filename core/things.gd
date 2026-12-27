# Furniture and other objects the DM puts down on a map (the user's idea, 2026-12-21: "rendered textures for things like
# beds, bed rolls, chests, alters, etc, as objects or tokens that can be placed down in 2d and 3d"; "if a fire place,
# camp fire, etc is placed, it can place a light there"). Kept with the map and sent to every screen beside its lights:
#   rec.things = [{"id", "k": an ALL kind, "at": [c, r] its middle (squares), "turn": degrees clockwise, "out": true}]
# out: a fire that's been put out. A burning one lights the map (lights; ui/fx/map_shade.gd light_list), so nobody has to
# put a light down too. In this first version they're only seen: they don't block a walk or a line, give no cover, and a
# chest holds nothing. Pictures and models: art/things (tools/bake_things.gd), drawn by ui/fx/map_things.gd.
extends RefCounted

# w, h: how many squares it takes, not turned (its front to the bottom of the map, a bed's head to the top).
# fire: where its flame is, in squares (across, up, to the front).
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
	"tent": {"name": "Tent", "w": 2, "h": 2},
	"log": {"name": "Log", "w": 2, "h": 1},
	"cart": {"name": "Cart", "w": 2, "h": 3},
	"tree": {"name": "Tree", "w": 2, "h": 2},
}
# A fire's light, a core/walls.gd LIGHTS kind. Neither year's free rules give a campfire's, so this is ours: a torch's
# (20 ft bright and 20 more dim), since a campfire is no dimmer than a torch.
const FIRE := "torch"
const MOST := 200  # on one map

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
		if x.get("out", false) is bool and x.get("out", false) and ALL[one.k].has("fire"):
			one["out"] = true
		out.append(one)
	return out

static func make(k: String, at: Vector2, turn := 0.0) -> Dictionary:
	return {"id": "t%08x" % randi(), "k": k, "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01)], "turn": roundi(fposmod(turn, 360.0)) % 360}

static func at_of(x: Dictionary) -> Vector2:
	return Vector2(float(x.at[0]), float(x.at[1]))

static func turn_of(x: Dictionary) -> float:
	return deg_to_rad(float(x.get("turn", 0)))

static func name_of(x: Dictionary) -> String:
	return str(ALL.get(str(x.get("k", "")), {}).get("name", "Object"))

static func size_of(k: String) -> Vector2:
	return Vector2(ALL[k].w, ALL[k].h)

static func burns(x: Dictionary) -> bool:
	return ALL.get(str(x.get("k", "")), {}).has("fire") and x.get("out", false) != true

# The light of the fires that burn, as core/walls.gd lights_of has the lights put down.
static func lights(rec: Dictionary) -> Array:
	var out := []
	for x in of(rec):
		if fits(x) and burns(x):
			out.append({"at": x.at, "k": FIRE})
	return out

# Where it goes for a point: with snap its squares on the map's squares (turned a quarter, its sides swap), else there.
static func spot(k: String, turn: float, p: Vector2, snap := true) -> Vector2:
	if not snap:
		return p
	var s := size_of(k)
	if posmod(roundi(turn / 90.0), 2) == 1:
		s = Vector2(s.y, s.x)
	return (p - s / 2.0).round() + s / 2.0

# The middles of its squares, as it's turned: what's asked for whether someone sees it.
static func mids(x: Dictionary) -> Array:
	var s := size_of(str(x.k))
	var out := []
	for r in int(s.y):
		for c in int(s.x):
			out.append(at_of(x) + (Vector2(c + 0.5, r + 0.5) - s / 2.0).rotated(turn_of(x)))
	return out

# The one under a point (squares), the last put down first; -1: none.
static func under(rec: Dictionary, p: Vector2) -> int:
	var list := of(rec)
	for i in range(list.size() - 1, -1, -1):
		if fits(list[i]):
			var q := (p - at_of(list[i])).rotated(-turn_of(list[i])).abs()
			var s := size_of(str(list[i].k)) / 2.0
			if q.x <= s.x and q.y <= s.y:
				return i
	return -1
