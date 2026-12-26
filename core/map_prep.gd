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
#   (core/walls.gd) or "", "box": [c, r, w, h] in squares or [], "in": true once brought in,
#   "loot": a loot table's id or "" (its creatures beaten: rolled into the fight's loot claim),
#   "hide": true when they come in hidden from the players (ui/map_eye.gd)}]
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
			"box": box, "in": e.get("in", false) == true, "loot": str(e.get("loot", "")), "hide": e.get("hide", false) == true})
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
	return {"id": "en%d%03d" % [Time.get_unix_time_from_system(), randi() % 1000], "name": "Encounter %d" % n, "who": [], "room": "", "box": [], "in": false, "loot": "", "hide": false}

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
	# The inside first, off the area's edge ring (the gauntlet, 2026-12-15: a goblin put on the room's
	# wall corner; a room is drawn along the picture's walls, a square thick on many maps); the edge
	# only when the inside is full.
	var inner := {}
	for q in area:
		if area.has(q + Vector2i(1, 0)) and area.has(q + Vector2i(-1, 0)) and area.has(q + Vector2i(0, 1)) and area.has(q + Vector2i(0, -1)):
			inner[q] = true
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
		var put := false
		for pool in [inner, area]:
			for q in cands:
				var fits := true
				for dx in u.span:
					for dy in u.span:
						var s: Vector2i = q + Vector2i(dx, dy)
						if not pool.has(s) or used.has(s) or nogo.has(s):
							fits = false
				if fits:
					for dx in u.span:
						for dy in u.span:
							used[q + Vector2i(dx, dy)] = true
					out.append({"key": u.key, "ed": u.ed, "c": q.x, "r": q.y})
					put = true
					break
			if put:
				break
	return out

# ---------- loot tables (the user's idea as a DM, 2026-12-13: "we would also need a loot drop editor
# for the loot tables"; my pick B of mockups/shots/app/loot-table-options.jpg) ----------
# loot: [{"id": "lt…", "name": "Bandit stash", "rows": [{"what": "Potion of Healing" (or a coin:
#   "gp"…), "n": "1" / "2d6" / "1d4+1", "chance": 100 / 75 / 50 / 25 / 10}]}]
# Each row is rolled on its own: its chance, then how many. An encounter can name one (its "loot"):
# its creatures beaten, the table is rolled into the fight's loot claim (core/table_net.gd
# _fight_over); or the DM rolls one at the table (a chest): straight to the Rewards. Never sent.
const LOOT_MOST := 30  # tables on one map
const ROWS_MOST := 24  # rows in one table
const CHANCES := [100, 75, 50, 25, 10]
# Pick one (the user's pick A, 2026-12-14, mockups/shots/app/loot-weights-options.jpg): one roll picks
# a row by its weight (×3 three times as likely as ×1), as many times as the table's picks.
const WEIGHTS := [1, 2, 3, 5, 10]
const PICKS := ["1", "2", "3", "1d3"]
const COIN_KINDS := ["pp", "gp", "ep", "sp", "cp"]

static func loot_tables(rec: Dictionary) -> Array:
	var out := []
	var seen := {}
	for lt in rec.get("loot", []) if rec.get("loot") is Array else []:
		if not (lt is Dictionary) or str(lt.get("id", "")) == "" or seen.has(str(lt.id)):
			continue
		seen[str(lt.id)] = true
		var rows := []
		for x in lt.get("rows", []) if lt.get("rows") is Array else []:
			if x is Dictionary and str(x.get("what", "")).strip_edges() != "":
				var ch := int(x.get("chance", 100))
				var row := {"what": str(x.what).strip_edges().left(60), "n": _n_text(str(x.get("n", "1"))),
					"chance": ch if ch in CHANCES else 100}
				if weight(x) != 1:
					row["w"] = weight(x)  # (kept only when not 1: a table made before weights is as it was)
				rows.append(row)
			if rows.size() >= ROWS_MOST:
				break
		var tidy := {"id": str(lt.id), "name": str(lt.get("name", "")).left(40), "rows": rows}
		if str(lt.get("pick", "")) in PICKS:
			tidy["pick"] = str(lt.pick)  # Pick one, this many times; none: each row on its own
		out.append(tidy)
		if out.size() >= LOOT_MOST:
			break
	return out

static func loot_table(rec: Dictionary, id: String) -> Dictionary:
	for lt in loot_tables(rec):
		if lt.id == id:
			return lt
	return {}

static func new_loot(rec: Dictionary) -> Dictionary:
	var names := loot_tables(rec).map(func(x): return x.name)
	var n := names.size() + 1
	while names.has("Loot %d" % n):
		n += 1
	return {"id": "lt%d%03d" % [Time.get_unix_time_from_system(), randi() % 1000], "name": "Loot %d" % n, "rows": []}

# Saves it (in its place, or added at the end).
static func put_loot(rec: Dictionary, lt: Dictionary) -> void:
	var list := loot_tables(rec)
	var at := -1
	for i in list.size():
		if list[i].id == str(lt.get("id", "")):
			at = i
	if at >= 0:
		list[at] = lt
	else:
		list.append(lt)
	rec["loot"] = list
	rec["loot"] = loot_tables(rec)

# Gone, and no encounter names it any more.
static func drop_loot(rec: Dictionary, id: String) -> void:
	rec["loot"] = loot_tables(rec).filter(func(x): return x.id != id)
	var encs := encounters(rec)
	for e in encs:
		if e.loot == id:
			e.loot = ""
	rec["encounters"] = encs

# The encounters that roll it.
static func loot_used_by(rec: Dictionary, id: String) -> Array:
	return encounters(rec).filter(func(e): return e.loot == id and id != "")

# "2d6 gp, Potion of Healing, 1d4 Arrows" (the DM's line): rows, each Always to begin with.
static func parse_rows(text: String, year := "") -> Array:
	var out := []
	var coins := RegEx.create_from_string("^(\\d+(?:d\\d+(?:\\s*[+-]\\s*\\d+)?)?)\\s*((?:pp|gp|ep|sp|cp)\\.?)$")  # "10gp", "2d6gp"
	for bit: String in pieces(text, year):
		var s := bit.strip_edges().left(60)
		if s == "":
			continue
		var n := "1"
		var m := coins.search(s.to_lower())
		if m == null:
			m = RegEx.create_from_string(LEAD).search(s.to_lower())
		if m != null:
			n = _n_text(m.get_string(1))
			s = s.substr(s.length() - m.get_string(2).length()).strip_edges()
		var coin := s.to_lower().trim_suffix(".")
		if coin in COIN_KINDS:
			s = coin
		else:
			s = item_name(s, year)
		out.append({"what": s, "n": n, "chance": 100})
	return out

# How many before a thing: "2 ", "1d4+1 ", "3 x ", "1D4 " (any case).
const LEAD := "(?i)^(\\d+(?:d\\d+(?:\\s*[+-]\\s*\\d+)?)?)\\s*[x×]?\\s+(.+)$"

# A typed line's things, split at its commas, but not inside a name: "Longsword, +1", "Lantern,
# hooded" and "Ball Bearings (bag of 1,000)" are one thing each (Antigravity, batch 8: 181 of the
# app's names have a comma, and picking one from the list split it in two).
static func pieces(text: String, year := "") -> Array:
	var raw := []
	var cur := ""
	var depth := 0
	for ch in text:
		if ch == "(":
			depth += 1
		elif ch == ")":
			depth = maxi(depth - 1, 0)
		if ch == "," and depth == 0:
			raw.append(cur)
			cur = ""
		else:
			cur += ch
	raw.append(cur)
	var out := []
	var i := 0
	while i < raw.size():
		var upto := i
		var joined := str(raw[i])
		for j in range(i + 1, mini(i + 3, raw.size())):
			joined += "," + str(raw[j])
			# Only into a name that has the comma itself: "Dragon Slayer, Longsword" is two things,
			# though 2014's Dragon Slayer (Longsword) reads the same without its brackets (Antigravity,
			# batch 9).
			if str(raw[j]).strip_edges() != "" and _known(_bare(joined), year).contains(","):
				upto = j
		out.append(",".join(raw.slice(i, upto + 1)))
		i = upto + 1
	return out

# Without its how-many: "2 Lantern, hooded" is "Lantern, hooded".
static func _bare(s: String) -> String:
	var m := RegEx.create_from_string(LEAD).search(s.strip_edges())
	return m.get_string(2) if m != null else s.strip_edges()

static func _known(typed: String, year: String) -> String:
	return load("res://core/srd_items.gd").known(typed, _year(year))

# The rules year: the one asked for, else the table's (Edition.lock), else 2014.
static func _year(year: String) -> String:
	return year if year in ["2014", "2024"] else load("res://core/edition.gd").of({})

# The app's name for a typed item (Longsword for "long sword"), so it comes with its picture and
# stats; anything else as typed (a goblin's ear is loot too).
static func item_name(typed: String, year := "") -> String:
	var k := _known(typed, year)
	return k if k != "" else typed.strip_edges()

# How many: up to 99999 of a thing (1000 gp), or up to 999 dice ("2d6", "1d4+1").
const N_FORM := "^(\\d{1,5})(?:d(\\d{1,3})(?:([+-])(\\d{1,3}))?)?$"

# "2d6", "1d4+1", "3" (anything else: "1"), as it's shown.
static func _n_text(s: String) -> String:
	var t := s.to_lower().replace(" ", "")
	var m := RegEx.create_from_string(N_FORM).search(t)
	if m == null or int(m.get_string(1)) <= 0 or (m.get_string(2) != "" and (int(m.get_string(2)) <= 0 or m.get_string(1).length() > 3)):
		return "1"
	return t

# How many: "2d6" rolled, "3" as it is; never under 1.
static func roll_n(n: String, rng: RandomNumberGenerator) -> int:
	var m := RegEx.create_from_string(N_FORM).search(_n_text(n))
	if m == null:
		return 1
	if m.get_string(2) == "":
		return maxi(1, int(m.get_string(1)))
	var total := 0
	for i in int(m.get_string(1)):
		total += rng.randi_range(1, int(m.get_string(2)))
	if m.get_string(3) != "":
		total += int(m.get_string(4)) * (1 if m.get_string(3) == "+" else -1)
	return maxi(1, total)

# A row as it's shown: "2d6 gp", "Potion of Healing", "1d4 × Arrows".
static func row_text(x: Dictionary) -> String:
	if str(x.what) in COIN_KINDS:
		return "%s %s" % [x.n, x.what]
	return str(x.what) if str(x.n) == "1" else "%s × %s" % [x.n, x.what]

# A row's weight in a Pick one table (1 when it has none).
static func weight(x: Dictionary) -> int:
	var w := int(x.get("w", 1))
	return w if w in WEIGHTS else 1

# Its share of one pick, 0 to 100.
static func share(lt: Dictionary, i: int) -> int:
	var tot := 0
	for x in lt.get("rows", []):
		tot += weight(x)
	return roundi(100.0 * weight(lt.rows[i]) / tot) if tot > 0 else 0

# One roll of a table: {"coins": {"gp": 7…}, "items": [{"what", "qty"}]}.
static func roll_loot(lt: Dictionary, rng: RandomNumberGenerator = null, year := "") -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var coins := {}
	var items := []
	var rows: Array = lt.get("rows", [])
	var got := []
	if str(lt.get("pick", "")) in PICKS:
		# Pick one: a row by weight, as many times as the picks (each row once at most).
		var left := range(rows.size())
		for k in mini(roll_n(str(lt.pick), rng), rows.size()):
			var tot := 0
			for i in left:
				tot += weight(rows[i])
			var r := rng.randi_range(1, tot)
			for j in left.size():
				r -= weight(rows[left[j]])
				if r <= 0:
					got.append(rows[left[j]])
					left.remove_at(j)
					break
	else:
		for x in rows:
			if int(x.chance) >= 100 or rng.randi_range(1, 100) <= int(x.chance):
				got.append(x)
	for x in got:
		var q := roll_n(str(x.n), rng)
		if str(x.what) in COIN_KINDS:
			coins[x.what] = int(coins.get(x.what, 0)) + q
		else:
			items.append({"what": item_name(str(x.what), year), "qty": q})
	return {"coins": coins, "items": items}

# ---------- NPC lists (the user's idea as a DM, 2026-12-13: "linked tables = encounter, loot, npc,
# etc. … the information tables specific to the map or campaign"; my pick A of
# mockups/shots/app/npc-list-options.jpg) ----------
# npcs: [{"id": "np…", "name": "Mara", "who": "Innkeeper, the Rusty Flagon", "key": a stat block's
#   key ("commoner"), "ed": its year, "mood": "friendly" / "indifferent" / "hostile", "shown": what
#   the players call them ("" = the name; "The innkeeper"), "notes": the DM's own}]
# Put on the map, a token takes the shown name and the NPC's id ("npc"): the DM's card shows the
# rest. The list is never sent (core/map_photo.gd DM_ONLY); the token carries the name the players
# know and its stat block (its picture shows: a "looks like" choice is for after Friday).
const NPC_MOST := 40  # NPCs on one map
const MOODS := ["friendly", "indifferent", "hostile"]
const NPC_KEY := "commoner"  # a new one's stat block

static func npcs(rec: Dictionary) -> Array:
	var out := []
	var seen := {}
	for n in rec.get("npcs", []) if rec.get("npcs") is Array else []:
		if not (n is Dictionary) or str(n.get("id", "")) == "" or seen.has(str(n.id)):
			continue
		seen[str(n.id)] = true
		var mood := str(n.get("mood", "indifferent"))
		out.append({"id": str(n.id), "name": str(n.get("name", "")).strip_edges().left(40),
			"who": str(n.get("who", "")).left(80), "key": str(n.get("key", NPC_KEY)) if str(n.get("key", "")) != "" else NPC_KEY,
			"ed": str(n.get("ed", "")), "mood": mood if mood in MOODS else "indifferent",
			"shown": str(n.get("shown", "")).strip_edges().left(40), "notes": str(n.get("notes", "")).left(2000)})
		if out.size() >= NPC_MOST:
			break
	return out

static func npc(rec: Dictionary, id: String) -> Dictionary:
	for n in npcs(rec):
		if n.id == id:
			return n
	return {}

# A new one: a name no one on the map has (core/monster_names.gd's own names), a Commoner.
static func new_npc(rec: Dictionary, year: String, rng: RandomNumberGenerator = null) -> Dictionary:
	return {"id": "np%d%08d" % [Time.get_unix_time_from_system(), randi() % 100000000], "name": npc_name(rec, rng),
		"who": "", "key": NPC_KEY, "ed": year, "mood": "indifferent", "shown": "", "notes": ""}

# A name from the app's own list that no NPC or token on this map has yet ("" when all are).
static func npc_name(rec: Dictionary, rng: RandomNumberGenerator = null) -> String:
	var taken := {}
	for n in npcs(rec):
		taken[str(n.name).to_lower()] = true
		taken[str(n.shown).to_lower()] = true
	for tk in rec.get("tokens", []) if rec.get("tokens") is Array else []:
		if tk is Dictionary:
			taken[str(tk.get("name", "")).get_slice(" (", 0).to_lower()] = true
	var free: Array = load("res://core/monster_names.gd").NAMES.filter(func(x): return not taken.has(str(x).to_lower()))
	if free.is_empty():
		return ""
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	return str(free[rng.randi_range(0, free.size() - 1)])

# Saves it (in its place, or added at the end).
static func put_npc(rec: Dictionary, n: Dictionary) -> void:
	var list := npcs(rec)
	var at := -1
	for i in list.size():
		if list[i].id == str(n.get("id", "")):
			at = i
	if at >= 0:
		list[at] = n
	else:
		list.append(n)
	rec["npcs"] = list
	rec["npcs"] = npcs(rec)

static func drop_npc(rec: Dictionary, id: String) -> void:
	rec["npcs"] = npcs(rec).filter(func(x): return x.id != id)

# What the players call them: the shown name, else the name.
static func shown_name(n: Dictionary) -> String:
	var s := str(n.get("shown", "")).strip_edges()
	return s if s != "" else str(n.get("name", "")).strip_edges()

# Where their token is in the map's list, or -1.
static func npc_token(rec: Dictionary, id: String) -> int:
	var toks: Array = rec.get("tokens", []) if rec.get("tokens") is Array else []
	for i in toks.size():
		if toks[i] is Dictionary and str(toks[i].get("npc", "")) == id and id != "":
			return i
	return -1
