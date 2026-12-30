# Darkness, Fog Cloud and Silence on the map (the user's picks, 2026-12-28: mockups/shots/app/dark-spells-options.jpg, A on
# the players' screens, see-through on the DM's).
# The map keeps them (rec.veils), since all that works out who sees whom has the map in hand. Only the host puts them
# there, from the cast's line in History (core/table_net.gd _veil_line), and sends them with the walls; they go when the
# line is over (the caster's concentration), undone, or cleared (the DM took it off the map).
#   dark: "A creature with darkvision can't see through this darkness"; truesight and Devil's Sight do (SRD 5.1 and 5.2).
#   fog: "heavily obscured": only blindsight gets through it.
#   hush: hides nobody. "Any creature or object entirely inside the sphere is immune to thunder damage, and creatures are
#     deafened while entirely inside it. Casting a spell that includes a verbal component is impossible there."
# One: {id: the line's, k, ft: its radius, at: [c, r] in squares, from: [c, r] where it was cast from, by: the caster's
# device, who, round: it spreads round corners, on: the token it's carried by, so it's where that token is, mon: the creature
# that cast it, conc: in a fight, so it goes with that one's concentration there, lv: the slot's level (none: its own)}.
extends RefCounted

const Area := preload("res://core/area.gd")
const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")
const MP := preload("res://core/map_photo.gd")

const SPELLS := {"Darkness": "dark", "Fog Cloud": "fog", "Silence": "hush"}
const NAMES := {"dark": "Darkness", "fog": "Fog Cloud", "hush": "Silence"}
const MOST := 12
const FAR := 100000
# Past this radius its squares are found by walking round the walls, whatever the year: a line to each of a big fog's
# hundreds of squares held a phone up.
const LINES_FT := 60

static func kind(spell: String) -> String:
	return str(SPELLS.get(load("res://core/srd_spells.gd").called(spell), ""))

static func of(rec: Dictionary) -> Array:
	return rec.get("veils", []) if rec.get("veils") is Array else []

static func _num(v) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))

static func _spot(v) -> bool:
	return v is Array and v.size() == 2 and _num(v[0]) and _num(v[1]) and absf(float(v[0])) < 10000.0 and absf(float(v[1])) < 10000.0

# As they came over the network: only well-formed ones, each once.
static func clean(list) -> Array:
	var out := []
	var ids := {}
	for v in list if list is Array else []:
		if out.size() >= MOST:
			break
		if not (v is Dictionary) or not NAMES.has(str(v.get("k", ""))) or not _spot(v.get("at")) or not _num(v.get("ft")) or str(v.get("id", "")) == "" or ids.has(str(v.id)):
			continue
		ids[str(v.id)] = true
		var one := {"id": str(v.id).left(80), "k": str(v.k), "ft": clampi(int(v.ft), 5, 200), "at": [float(v.at[0]), float(v.at[1])], "by": str(v.get("by", "")).left(80), "who": str(v.get("who", "")).left(60), "round": v.get("round", false) == true}
		if _spot(v.get("from")):
			one["from"] = [float(v.from[0]), float(v.from[1])]
		for x in ["on", "mon"]:
			if str(v.get(x, "")) != "":
				one[x] = str(v[x]).left(80)
		if v.get("conc", false) == true:
			one["conc"] = true
		if _num(v.get("lv")) and int(v.lv) > 0:
			one["lv"] = clampi(int(v.lv), 1, 9)
		out.append(one)
	return out

# The one a cast's line in History puts on the map ({}: none).
static func from_line(e: Dictionary) -> Dictionary:
	if not (e.get("veil") is Dictionary) or not e.has("c") or not e.has("r"):
		return {}
	var v := {"id": str(e.get("id", "")), "k": str(e.veil.get("k", "")), "ft": e.get("feet", 0), "at": [e.c, e.r], "by": str(e.get("dev", "")), "who": str(e.get("who", "")), "round": e.veil.get("round", false) == true, "on": str(e.veil.get("on", "")), "mon": str(e.veil.get("mon", "")), "conc": e.veil.get("conc", false) == true, "lv": e.veil.get("lv")}
	if e.has("fc") and e.has("fr"):
		v["from"] = [e.fc, e.fr]
	var l := clean([v])
	return l[0] if l.size() else {}

# The cast's line in History, from what ui/area_place.gd (or the phone held upright's picture) answered, or {on, area}.
# more: what else its `veil` says (mon, conc, lv).
static func line(net, sp: Dictionary, who: String, place: Dictionary, more := {}) -> Dictionary:
	var SpellFx = load("res://ui/fx/spell_fx.gd")
	var a: Dictionary = place.get("area", {}) if place.get("area") is Dictionary else {}
	var e := {"k": "area", "who": who, "name": str(sp.name), "in": [], "in_ids": [], "safe": [], "fx": SpellFx.pick(str(sp.name), "", "sphere"), "dt": SpellFx.tint(str(sp.name), ""), "at": Time.get_unix_time_from_system(),
		"dev": net.my_id(), "veil": {"k": kind(str(sp.name)), "map": net.shared_file, "round": Area.goes_round(sp), "on": str(place.get("on", ""))}.merged(more)}
	e.merge(Area.to_entry(a) if not a.is_empty() else {"shape": "sphere", "feet": int(place.feet), "c": float(place.origin.x), "r": float(place.origin.y)})
	if place.get("mid") is Vector2:
		e.merge({"mx": place.mid.x, "my": place.mid.y})
	if place.get("from") is Vector2:
		e.merge({"fc": place.from.x, "fr": place.from.y})
	return e

static func over(e: Dictionary) -> bool:
	return e.get("over", false) == true or e.get("undone", false) == true or e.get("cleared", false) == true

# On the map, or off it. True when that changed it.
static func put(rec: Dictionary, v: Dictionary) -> bool:
	if v.is_empty() or of(rec).any(func(x): return x is Dictionary and str(x.get("id", "")) == str(v.id)):
		return false
	rec["veils"] = (of(rec) + [v]).slice(-MOST)
	return true

static func drop(rec: Dictionary, gone: Callable) -> bool:
	var left := of(rec).filter(func(x): return x is Dictionary and not gone.call(x))
	if left.size() == of(rec).size():
		return false
	if left.is_empty():
		rec.erase("veils")
	else:
		rec["veils"] = left
	return true

# ---------- where one is ----------

static func mid(tk: Dictionary) -> Vector2:
	var n := Monsters.squares(Monsters.token_size(tk))
	return Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(n, n) / 2.0

# Its middle, in squares: the token's that carries it, else where it was put.
static func at_of(v: Dictionary, toks: Array) -> Vector2:
	if str(v.get("on", "")) != "":
		for tk in toks:
			if tk is Dictionary and tk.has("c") and str(tk.get("id", "")) == str(v.on):
				return mid(tk)
	return Vector2(float(v.at[0]), float(v.at[1]))

static var _kept := {}  # a veil's id → [what it was worked out from, its squares]

# The squares it fills, {square: true}: walls and shut doors stop it, as they do any area (core/area.gd).
static func squares(rec: Dictionary, toks: Array, v: Dictionary) -> Dictionary:
	var at := at_of(v, toks)
	var feet := maxi(1, int(MP.feet(rec)))
	var walls := Walls.sight_walls(rec, "burst")
	var key := [v.k, v.ft, at, v.get("round"), v.get("from"), feet, walls.hash(), v.get("sq", false)]
	var had: Array = _kept.get(str(v.id), [])
	if had.size() and had[0] == key:
		return had[1]
	var from = Vector2(float(v.from[0]), float(v.from[1])) if v.get("from") is Array and str(v.get("on", "")) == "" else null
	var side := maxi(1, roundi(2.0 * float(v.ft) / feet))  # (sq: a square, ft half its side: a Web on core/monster_zones.gd)
	var its := {"shape": "cube", "size": 2 * int(v.ft), "box": Rect2((at - Vector2(side, side) / 2.0).round(), Vector2(side, side))} if v.get("sq", false) == true else {"shape": "sphere", "size": int(v.ft), "at": at}
	var a := Area.walled(its, walls, feet, from, false, v.get("round", false) == true or int(v.ft) > LINES_FT)
	var far := int(v.ft) > LINES_FT and a.has("walls")
	var n := ceili(float(v.ft) / feet) + 1
	var out := {}
	for r in range(floori(at.y) - n, floori(at.y) + n + 1):
		for c in range(floori(at.x) - n, floori(at.x) + n + 1):
			if Area.covers(a, c, r, feet) and ((a.round as Dictionary).has(Vector2i(c, r)) if far else Area.open_to(a, c, r)):
				out[Vector2i(c, r)] = true
	if _kept.size() > MOST * 4:
		_kept.clear()
	_kept[str(v.id)] = [key, out]
	return out

# ---------- who sees through them ----------

# How far, in feet, somebody gets through each: {dark, fog}. senses: a sheet's ([{name, value}]).
static func through(senses, devil := 0) -> Dictionary:
	var out := {"dark": devil, "fog": 0}
	for s in senses if senses is Array else []:
		if s is Dictionary:
			_sense(out, str(s.get("name", "")).to_lower(), int(s.get("value", 0)) if _num(s.get("value")) else 0)
	return out

static func _sense(out: Dictionary, name: String, ft: int) -> void:
	if name in ["blindsight", "truesight"]:
		out.dark = maxi(out.dark, ft)
	if name == "blindsight":
		out.fog = maxi(out.fog, ft)

# A player's, from their sheet. computed: core/engine.gd compute's, when it's at hand.
static func of_sheet(ch: Dictionary, computed := {}) -> Dictionary:
	if ch.is_empty():
		return {"dark": 0, "fog": 0}
	var c: Dictionary = computed if not computed.is_empty() else load("res://core/engine.gd").compute(ch)
	return through(c.get("senses", []), load("res://core/sight.gd").DEVIL_FT if load("res://core/effects.gd").has_feature(ch, "Devil's Sight") else 0)

# What's in the way between two spots, in squares: "dark", "fog" or "". From inside one too: nobody sees out through it.
# eyes: {dark, fog}, how far the looker gets through each; ft: how far apart they are (-1: worked out here).
static func between(rec: Dictionary, toks: Array, a: Vector2, b: Vector2, eyes := {}, ft := -1) -> String:
	if of(rec).is_empty():
		return ""
	if ft < 0:
		ft = int(maxf(absf(a.x - b.x), absf(a.y - b.y)) * MP.feet(rec))
	for v in of(rec):
		if str(v.k) == "hush" or ft <= int(eyes.get(str(v.k), 0)):
			continue
		var sqs := squares(rec, toks, v)
		if sqs.has(Vector2i(a.floor())) or sqs.has(Vector2i(b.floor())):
			return str(v.k)
		# Between them: more than a corner of it (a quarter of a square) in the way.
		var n := ceili(a.distance_to(b) * 8.0)
		var got := 0
		for i in range(1, n):
			got += int(sqs.has(Vector2i(a.lerp(b, float(i) / n).floor())))
			if got > 2:
				return str(v.k)
	return ""

# The one a token stands in ("dark" before "fog"), by its middle, that these eyes don't get through; "" for none.
static func stands_in(rec: Dictionary, toks: Array, tk: Dictionary, eyes := {}) -> String:
	var got := ""
	for v in of(rec):
		if str(v.k) != "hush" and int(eyes.get(str(v.k), 0)) <= 0 and got != "dark" and squares(rec, toks, v).has(Vector2i(mid(tk).floor())):
			got = str(v.k)
	return got

# Entirely inside a Silence: every square it stands on.
static func hushed(rec: Dictionary, toks: Array, tk: Dictionary) -> bool:
	if not tk.has("c"):
		return false
	var n := Monsters.squares(Monsters.token_size(tk))
	for v in of(rec):
		if str(v.k) != "hush":
			continue
		var sqs := squares(rec, toks, v)
		var all := true
		for i in n * n:
			all = all and sqs.has(Vector2i(int(tk.c) + i % n, int(tk.r) + i / n))
		if all:
			return true
	return false

# In words, for why an attack has disadvantage: "in the Darkness", "in the fog".
static func said(why: String) -> String:
	return {"veil_dark": "in the magical darkness", "veil_fog": "in the fog", "dark": "in the dark", "far": "from that far"}.get(why, "")

# For the DM: "Darkness · Eri"; a creature by its own name, hidden or not.
static func title(v: Dictionary, toks := []) -> String:
	var who := str(v.get("who", ""))
	for tk in toks:
		if tk is Dictionary and str(v.get("mon", "")) != "" and str(tk.get("id", "")) == str(v.mon):
			who = str(tk.get("name", who))
	return str(NAMES[v.k]) + (" · " + who if who != "" else "")
