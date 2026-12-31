# The light spells give where they lie on the map (the user, 2026-12-30: "should it light up its surroundings area, even a
# bit for fog of war, but not for the magical darkness?"): a Moonbeam, a Flaming Sphere, a Daylight at a spot, a Wall of
# Fire, a Prismatic Wall. Worked out on each device from what core/lying.gd says lies there, laid down for
# ui/fx/map_shade.gd light_list, so all that asks for the map's light has it: what's drawn, Explore's fog, fights in the dark.
# A Darkness stays black over it (core/veils.gd). What the rules end where the two meet, the DM is asked (clashes).
extends RefCounted

const Lying := preload("res://core/lying.gd")
const Veils := preload("res://core/veils.gd")
const Walls := preload("res://core/walls.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Shine := preload("res://core/shine.gd")

# Feet: bright, and its whole reach (SRD 5.1 and 5.2, the same). Moonbeam: "dim light fills the cylinder". The books give a
# Wall of Fire none: a Flaming Sphere's, and our campfire's. lv: the spell's own level.
const GIVES := {
	"Moonbeam": {"bright": 0, "dim": 5, "lv": 2},
	"Flaming Sphere": {"bright": 20, "dim": 40, "lv": 2},
	"Daylight": {"bright": 60, "dim": 120, "lv": 3},
	"Wall of Fire": {"bright": 20, "dim": 40, "lv": 4},
	"Prismatic Wall": {"bright": 100, "dim": 200, "lv": 9},
}

# Of one that lies there (core/lying.gd on), as MapShade.light_list has a light: in squares. A wall's stand along it, close
# enough for an even edge; each lights both its sides (Walls.sight_poly: a wall a light stands on doesn't stop it).
static func of(z: Dictionary, feet: float) -> Array:
	var g: Dictionary = GIVES.get(SrdSpells.called(str(z.n)), {})
	if g.is_empty():
		return []
	var ats := [z.mid]
	if z.get("wall", false):
		ats = []
		var sqs: Array = (z.sqs as Dictionary).keys()
		var gap := maxf(1.0, g.bright / feet * 0.5)
		for i in sqs.size():
			var at := Vector2(sqs[i]) + Vector2(0.5, 0.5)
			if i == sqs.size() - 1 or not ats.any(func(a): return a.distance_to(at) < gap):
				ats.append(at)
	return ats.map(func(at): return {"at": at, "bright": g.bright / feet, "dim": g.dim / feet, "spell": str(z.n)})

# A light cast where the DM drew a fog area: everyone sees only so far in one, lit or not, so the cast says why it stays
# dark there (the user, 2026-12-30: "it did the daylight animation but the room remained dark"). at: in squares.
static func fog_words(rec: Dictionary, at: Vector2) -> String:
	return "There's fog here: you only see %d ft, even in the light." % Walls.fog_see(rec) if Walls.areas_on(rec) and Walls.fog_area_at(rec, at) >= 0 else ""

# Lays down the lights of what lies on the table's map now (core/table_net.gd _spell_walls_tick). True when that changed them.
static func lay(net) -> bool:
	var id: int = net.get_instance_id()
	var rec: Dictionary = net.host_rec() if net.role != "" else {}
	var lights := []
	for z in Lying.on(net, rec, net.table_tokens()) if not rec.is_empty() else []:
		lights.append_array(of(z, maxf(1.0, float(net.grid_feet()))))
	var was: Dictionary = Walls.spell_lights.get(id, {})
	if lights.is_empty():
		return Walls.spell_lights.erase(id)
	Walls.spell_lights[id] = {"rec": rec, "lights": lights}
	return was.is_empty() or not is_same(was.rec, rec) or was.lights != lights  # (as core/spell_walls.gd lay)

# Where a Darkness and a spell's light meet, and what the rules end there: [{key, end: "light" | "dark", n: the spell that
# ends, whose, id: its line's, mon: the creature's token that cast it, dev: its caster's device, by: the other one's name,
# light and dark: which two (core/lying.gd on: id and by together; the Darkness's id), whose names glow: ui/clash_tags.gd;
# glow: a Light or a Continual Flame, by the map's light's id, or "held" (core/shine.gd)}].
# Darkness: "If any of this spell's area overlaps with an area of light created by a spell of 2nd level or lower, the spell
# that created the light is dispelled"; Daylight, the same for "darkness created by a spell of 3rd level or lower".
static func clashes(net) -> Array:
	var rec: Dictionary = net.host_rec() if net.role != "" else {}
	var darks: Array = Veils.of(rec).filter(func(v): return str(v.k) == "dark")
	if darks.is_empty():
		return []
	var toks: Array = net.table_tokens()
	var feet := maxf(1.0, float(net.grid_feet()))
	var walls := Walls.sight_walls(rec)
	var out := []
	var suns := []  # [its middle, whose, its key]
	for z in Lying.on(net, rec, toks):
		var n := SrdSpells.called(str(z.n))
		if not GIVES.has(n):
			continue
		if n == "Daylight":
			suns.append([z.mid, str(z.who), str(z.id) + str(z.by)])
			continue
		var e: Dictionary = net.log_entry(str(z.id)) if str(z.id) != "" else {}
		var s: Dictionary = e.stays if e.get("stays") is Dictionary else {}
		if maxi(int(s.get("lv", 0)), int(GIVES[n].lv)) > 2:
			continue
		for v in darks:
			if of(z, feet).any(func(l): return _meets(rec, toks, v, l.at, float(l.dim), walls)):
				out.append({"key": "%s%s>%s" % [z.id, z.by, v.id], "end": "light", "n": n, "whose": str(z.who), "id": str(z.id), "mon": str(z.by), "dev": str(e.get("dev", "")), "by": _its("Darkness", _who(v, toks)), "light": str(z.id) + str(z.by), "dark": str(v.id)})
				break
	for l in Walls.lights_of(rec):  # a Light or a Continual Flame, at a spot or on what somebody has (core/shine.gd)
		if not Shine.cast_one(l) or str(l.k) == "flame+":
			continue
		var at := Vector2(float(l.at[0]), float(l.at[1]))
		if str(l.get("on", "")) != "":
			var its: Array = toks.filter(func(tk): return tk is Dictionary and tk.has("c") and str(tk.get("id", "")) == str(l.on))
			if its.is_empty():
				continue
			at = Veils.mid(its[0])
		_dims(out, rec, toks, darks, walls, at, feet, {"n": Shine.NAMES[str(l.k)], "whose": str(l.get("who", "")), "dev": str(l.get("by", "")).get_slice("|", 0), "glow": str(l.id), "light": str(l.id)})
	for tk in toks:  # on something somebody holds
		if not (tk is Dictionary and tk.has("c")):
			continue
		var has := Walls.token_light(tk)
		if has == "daylight":
			suns.append([Veils.mid(tk), str(tk.get("name", "")), str(tk.get("id", ""))])
		elif has in ["light", "flame"]:
			_dims(out, rec, toks, darks, walls, Veils.mid(tk), feet, {"n": Shine.NAMES[has], "whose": str(tk.get("name", "")), "dev": str(tk.get("owner", "")), "glow": "held", "light": "%s %s" % [has, tk.get("id", "")]})
	for v in darks:
		if int(v.get("lv", 2)) > 3:
			continue
		for x in suns:
			if _meets(rec, toks, v, x[0], GIVES.Daylight.bright / feet, walls):
				out.append({"key": "%s>%s" % [v.id, x[2]], "end": "dark", "n": "Darkness", "whose": _who(v, toks), "id": str(v.id), "mon": str(v.get("mon", "")), "dev": str(v.get("by", "")), "by": _its("Daylight", x[1]), "light": x[2], "dark": str(v.id)})
				break
	return out

# One of them, put to the DM with the first Darkness its light reaches.
static func _dims(out: Array, rec: Dictionary, toks: Array, darks: Array, walls: Array, at: Vector2, feet: float, x: Dictionary) -> void:
	for v in darks:
		if _meets(rec, toks, v, at, Walls.LIGHTS.light[1] / feet, walls):
			out.append(x.merged({"key": "%s>%s" % [x.light, v.id], "end": "light", "id": "", "mon": "", "by": _its("Darkness", _who(v, toks)), "dark": str(v.id)}))
			return

static func _meets(rec: Dictionary, toks: Array, v: Dictionary, at: Vector2, r: float, walls: Array) -> bool:
	var near: Array = Veils.squares(rec, toks, v).keys().map(func(q): return Vector2(q) + Vector2(0.5, 0.5)).filter(func(p): return p.distance_to(at) <= r)
	if near.is_empty():
		return false
	var poly := Walls._poly_kept(walls, walls.hash(), at, r)
	return near.any(func(p): return Geometry2D.is_point_in_polygon(p, poly))

# For the DM: what meets, in words, and the button's.
static func said(c: Dictionary) -> Array:
	var its := _its(str(c.n), str(c.whose))
	its = its.left(1).to_upper() + its.substr(1)
	return ["%s meets %s, which ends magical darkness of level 3 or lower." % [its, c.by] if c.end == "dark" else "%s: its light meets %s, which ends light from spells of level 2 or lower." % [its, c.by], "End the " + str(c.n)]

static func _its(n: String, who: String) -> String:
	return "%s's %s" % [who, n] if who != "" and who != "The DM" else "the " + n

# For the DM: a creature by its own name, hidden or not (core/veils.gd title).
static func _who(v: Dictionary, toks: Array) -> String:
	var said := Veils.title(v, toks)
	return said.get_slice(" · ", 1) if " · " in said else ""
