# The DM's lists for a map, kept in its record (ch.maps[i]) and never sent to the players (the map's
# messages name their fields: core/table_net.gd). The user's idea as a DM, 2026-12-13: "a custom
# roster for the dm.. choose a token from the token picker > custom roster with stats, then those
# are the enemy options for the game, for that map. it's just a way for the dm to not have to
# search over 200+ tokens for one specific one". Encounters, loot tables and NPC lists build on it.
#
# roster: [{"key": a creature's key (art/monsters, data/srd_monsters*.json, the DM's own),
#           "ed": "2014" / "2024" for a stat block of that year, "" for one the same in both}]
extends RefCounted

const Walls := preload("res://core/walls.gd")

static func roster(rec: Dictionary) -> Array:
	var out := []
	var seen := {}
	for e in rec.get("roster", []):
		if not (e is Dictionary) or str(e.get("key", "")) == "":
			continue
		var id := _id(str(e.key), str(e.get("ed", "")))
		if seen.has(id):
			continue
		seen[id] = true
		out.append({"key": str(e.key), "ed": str(e.get("ed", ""))})
	return out

static func in_roster(rec: Dictionary, key: String, ed: String) -> bool:
	var id := _id(key, ed)
	return roster(rec).any(func(e): return _id(e.key, e.ed) == id)

# Adds it, or takes it off when it's there; says whether it's on the list now.
static func flip(rec: Dictionary, key: String, ed: String) -> bool:
	var list := roster(rec)
	var id := _id(key, ed)
	var was := list.filter(func(e): return _id(e.key, e.ed) == id)
	if was.is_empty():
		list.append({"key": key, "ed": ed})
	else:
		list.erase(was[0])
	rec["roster"] = list
	return was.is_empty()

static func _id(key: String, ed: String) -> String:
	return key + "|" + ed

# ---------- encounters (the user's idea as a DM, 2026-12-13: "in this encounter this is 3 bandits
# and 1 pirate ... the monsters are randomly placed in that area, ready for interaction"; my pick A
# of mockups/shots/app/encounter-options.jpg) ----------
# encounters: [{"id": "en…", "name": "Ambush", "who": [{"key", "ed", "n"}], "room": a room's id
#   (core/walls.gd) or "", "box": [c, r, w, h] in squares or [], "in": true once brought in}]
# The area is the room when it's still there, else the box. Kept with the map; never sent.
const ENC_MOST := 40  # encounters on one map
const ENC_N_MOST := 20  # of one creature in one encounter

static func encounters(rec: Dictionary) -> Array:
	var out := []
	var seen := {}
	for e in rec.get("encounters", []) if rec.get("encounters") is Array else []:
		if not (e is Dictionary) or str(e.get("id", "")) == "" or seen.has(str(e.id)):
			continue
		seen[str(e.id)] = true
		var who := []
		for w in e.get("who", []) if e.get("who") is Array else []:
			if w is Dictionary and str(w.get("key", "")) != "" and int(w.get("n", 0)) > 0:
				who.append({"key": str(w.key), "ed": str(w.get("ed", "")), "n": mini(int(w.n), ENC_N_MOST)})
		var box := []
		if e.get("box") is Array and (e.box as Array).size() == 4:
			box = (e.box as Array).map(func(x): return int(x))
			if box[2] <= 0 or box[3] <= 0:
				box = []
		out.append({"id": str(e.id), "name": str(e.get("name", "")).left(40), "who": who, "room": str(e.get("room", "")),
			"box": box, "in": e.get("in", false) == true})
		if out.size() >= ENC_MOST:
			break
	return out

static func encounter(rec: Dictionary, id: String) -> Dictionary:
	for e in encounters(rec):
		if e.id == id:
			return e
	return {}

static func new_encounter(rec: Dictionary) -> Dictionary:
	var n := encounters(rec).size() + 1
	var names := encounters(rec).map(func(e): return e.name)
	while names.has("Encounter %d" % n):
		n += 1
	return {"id": "en%d%03d" % [Time.get_unix_time_from_system(), randi() % 1000], "name": "Encounter %d" % n, "who": [], "room": "", "box": [], "in": false}

# Saves it (in its place, or added at the end).
static func put_encounter(rec: Dictionary, e: Dictionary) -> void:
	var list := encounters(rec)
	var at := -1
	for i in list.size():
		if list[i].id == str(e.get("id", "")):
			at = i
	if at >= 0:
		list[at] = e
	else:
		list.append(e)
	rec["encounters"] = list
	rec["encounters"] = encounters(rec)

static func drop_encounter(rec: Dictionary, id: String) -> void:
	rec["encounters"] = encounters(rec).filter(func(e): return e.id != id)

static func count(e: Dictionary) -> int:
	var n := 0
	for w in e.get("who", []):
		n += int(w.n)
	return n

# "Bandit × 3, Pirate × 1"; name_of: key → its name.
static func who_line(e: Dictionary, name_of: Callable) -> String:
	return ", ".join(e.get("who", []).map(func(w): return "%s × %d" % [name_of.call(str(w.key)), int(w.n)]))

static func room_of(rec: Dictionary, e: Dictionary) -> Dictionary:
	if str(e.get("room", "")) == "":
		return {}
	for rm in Walls.rooms_of(rec):
		if rm is Dictionary and str(rm.get("id", "")) == str(e.room):
			return rm
	return {}

# The squares of its area: the room's (each square whose middle is in it), else the box's; on the
# grid (cols × rows) only. [] when it has none yet.
static func squares(rec: Dictionary, e: Dictionary, cols: int, rows: int) -> Array:
	var out := []
	var rm := room_of(rec, e)
	if not rm.is_empty():
		# Not in a room drawn inside it (Antigravity's review, 2026-12-13: Walls.in_area).
		var rooms: Array = Walls.rooms_of(rec)
		var ri := -1
		for j in rooms.size():
			if rooms[j] is Dictionary and str(rooms[j].get("id", "")) == str(rm.get("id", "")):
				ri = j
		var pts := Walls.pts_of(rm)
		if pts.size() >= 3:
			var lo := pts[0]
			var hi := pts[0]
			for p in pts:
				lo = lo.min(p)
				hi = hi.max(p)
			for r in range(maxi(0, floori(lo.y)), mini(rows, ceili(hi.y))):
				for c in range(maxi(0, floori(lo.x)), mini(cols, ceili(hi.x))):
					if Walls.in_area(rooms, ri, Vector2(c + 0.5, r + 0.5)):
						out.append(Vector2i(c, r))
		return out
	var b: Array = e.get("box", [])
	if b.size() == 4:
		for r in range(maxi(0, int(b[1])), mini(rows, int(b[1]) + int(b[3]))):
			for c in range(maxi(0, int(b[0])), mini(cols, int(b[0]) + int(b[2]))):
				out.append(Vector2i(c, r))
	return out

# Where each one goes when it's brought in: a free square of its area at random, the big ones
# first (a Large one needs 2 × 2 free squares, all inside), none on a square in `taken` (the
# tokens there) or a no-go one. [{key, ed, c, r}], fewer when they don't all fit.
# span_of: (key, ed) → squares on a side.
static func spots(rec: Dictionary, e: Dictionary, cols: int, rows: int, taken: Dictionary, span_of: Callable, rng: RandomNumberGenerator) -> Array:
	var area := {}
	for q in squares(rec, e, cols, rows):
		area[q] = true
	var nogo := Walls.nogo_of(rec)
	var units := []
	for w in e.get("who", []):
		for i in int(w.n):
			units.append({"key": str(w.key), "ed": str(w.ed), "span": maxi(1, int(span_of.call(str(w.key), str(w.ed))))})
	units.sort_custom(func(a, b): return a.span > b.span)
	var used := taken.duplicate()
	var out := []
	for u in units:
		var cands: Array = area.keys()
		# Shuffled with the given dice, so a check can repeat it.
		for i in range(cands.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = cands[i]
			cands[i] = cands[j]
			cands[j] = tmp
		for q in cands:
			var fits := true
			for dx in u.span:
				for dy in u.span:
					var s: Vector2i = q + Vector2i(dx, dy)
					if not area.has(s) or used.has(s) or nogo.has(s):
						fits = false
			if fits:
				for dx in u.span:
					for dy in u.span:
						used[q + Vector2i(dx, dy)] = true
				out.append({"key": u.key, "ed": u.ed, "c": q.x, "r": q.y})
				break
	return out
