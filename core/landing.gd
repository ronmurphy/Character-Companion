# Where a teleport that needs sight may go: "up to 30 feet to an unoccupied space (that) you can see" (Misty Step, SRD 5.1
# page 166, SRD 5.2.1 page 150: the same). The user, 2027-01-01: "ok so I misty stepped around a corner down the hallway.
# so misty step needs to evaluate line of sight". A player's token goes only to a square it sees; the DM is only told.
# Dimension Door needs no sight ("to" in data/in_app.json), so it has none of this (core/table_net.gd start_jump).
# Seen as the map draws it: past no wall or shut door (a window, a grate and an open door let it through), by the light
# there and the looker's darkvision (core/sight.gd), through no Darkness or Fog Cloud, and not in the players' fog.
extends RefCounted

const Walls := preload("res://core/walls.gd")
const MP := preload("res://core/map_photo.gd")
const Sight := preload("res://core/sight.gd")
const Veils := preload("res://core/veils.gd")

static var _kept := []  # [what it was worked out from, the squares]: the map asks at every redraw

# {square: true}: where tk's top left square may be after a teleport of ft feet, its whole space seen. Whoever stands there
# isn't looked at here (the drop is). eyes: core/sight.gd's; how: {dm: the DM's monster, so the players' fog is nothing to
# it; dark: the map's light and the magical darkness count (Sight.on); blind: it's Blinded}.
static func squares(rec: Dictionary, toks: Array, tk: Dictionary, ft: int, eyes: Dictionary, how := {}) -> Dictionary:
	var feet := maxi(1, int(MP.feet(rec)))
	var at := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
	var mid := Veils.mid(tk)
	var side := maxi(1, roundi((mid.x - at.x) * 2.0))
	var n := ft / feet
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var across := int(g.get("across", 0))
	var down := int(g.get("down", 0))
	var lo := Vector2i(maxi(0, at.x - n), maxi(0, at.y - n))
	var hi := Vector2i(mini(across - side, at.x + n) if across > 0 else at.x + n, mini(down - side, at.y + n) if down > 0 else at.y + n)
	if hi.x < lo.x or hi.y < lo.y:
		return {}
	var from := Vector2(lo) - Vector2.ONE
	var to := Vector2(hi) + Vector2.ONE * (side + 1)
	var walls := Walls.sight_walls(rec)
	var dark: bool = how.get("dark", false) == true
	var fog: bool = how.get("dm", false) != true and Walls.fog_on(rec)
	var base := Walls.place(rec)
	var lights := []
	if dark and base != "day":
		lights = load("res://ui/fx/map_shade.gd").light_list(rec, toks, float(feet), how.get("dm", false) == true)
		# Only the lights that reach here, as Sight.light_at: with 200 of them a token's step took 0.3 s (the review, 2027-01-01).
		lights = lights.filter(func(l): return l.at.distance_to(l.at.clamp(from, to)) <= maxf(float(l.bright), float(l.dim)) + 1.0)
	var veils: Array = Veils.of(rec) if dark else []
	var seen = rec.get("seen")
	var key := [at, side, n, across, down, walls.hash(), base, lights.hash(), dark, eyes, how.get("blind", false), veils.hash(), veils.map(func(v): return Veils.at_of(v, toks)),
		[Walls.rooms_of(rec).hash(), str(seen.get("d", "")) if seen is Dictionary else "", Walls.fog_areas_of(rec).hash()] if fog else []]
	if _kept.size() and _kept[0] == key:
		return _kept[1]
	var view: Image = null if walls.is_empty() else Walls.sight_image(walls, [{"at": mid, "range": (to - from).length() + 1.0}], from, to)
	var light: Image = Walls.light_image(walls, base, lights, from, to) if dark else null
	var mist: Image = Walls.fog_image(rec, from, to) if fog else null
	var past := {"dark": maxi(int(eyes.get("devil", 0)), maxi(int(eyes.get("truesight", 0)), int(eyes.get("blindsight", 0)))), "fog": int(eyes.get("blindsight", 0))}
	var sees := {}
	for x in range(lo.x, hi.x + side):
		for y in range(lo.y, hi.y + side):
			var p := Vector2(x, y) + Vector2.ONE / 2.0
			var far := maxi(maxi(at.x - x, x - at.x - side + 1), maxi(at.y - y, y - at.y - side + 1)) * feet  # from its nearest square
			if how.get("blind", false) == true and far > int(eyes.get("blindsight", 0)):
				continue
			if not Walls.in_view(view, from, to, p) or not Walls.fog_seen(mist, from, to, p):
				continue
			if dark and (Sight.unseen(eyes, Walls.light_at(light, from, to, p), far) != "" or Veils.between(rec, toks, mid, p, past, far) != ""):
				continue
			sees[Vector2i(x, y)] = true
	var out := {}
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			var all := true
			for k in side * side:
				all = all and sees.has(Vector2i(x + k % side, y + k / side))
			if all and Vector2i(x, y) != at:
				out[Vector2i(x, y)] = true
	_kept = [key, out]
	return out

# A player's own, on this device (net.ch's sheet, worked out).
static func mine(net, rec: Dictionary, toks: Array, tk: Dictionary, ft: int, computed: Dictionary) -> Dictionary:
	return squares(rec, toks, tk, ft, Sight.of_sheet(net.ch, computed), {"dark": Sight.on(net), "blind": load("res://core/play.gd").has_condition(net.ch, "Blinded")})

# A monster's, on the DM's map.
static func monster(net, rec: Dictionary, toks: Array, tk: Dictionary, ft: int) -> Dictionary:
	var e: Dictionary = load("res://core/fight.gd").entry(net.fight, str(tk.get("id", ""))) if net != null and net.fight is Dictionary else {}
	return squares(rec, toks, tk, ft, Sight.of_tok(net, tk), {"dm": true, "dark": Sight.on(net), "blind": (e.get("conds", []) as Array).any(func(c): return str(c.get("n", "")) == "Blinded")})

# What a player reads who picked a square they don't see. Beside it there's always a way on: to walk there, or let it go.
static func said(what: String) -> String:
	return "You can't see that square: %s only takes you where you can see." % what
