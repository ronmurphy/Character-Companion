# How hard an encounter is (ui/enc_place.gd's editor; the user's pick A, 2026-12-28:
# mockups/shots/app/encounter-budget-options.jpg). SRD 5.2.1 pages 202 and 203: each character brings an amount of XP
# for a Low, Moderate or High fight by the party's level; the creatures' XP together says which it is. A creature's XP
# comes from its CR (the same in both years), so this is the CR, added up.
# SRD 5.1 has no such table: a 2014 table uses 2024's, and the window says so.
extends RefCounted

const U := preload("res://core/util.gd")
const Monsters := preload("res://core/monsters.gd")
const MapPrep := preload("res://core/map_prep.gd")
const Bodies := preload("res://core/bodies.gd")

# XP Budget per Character: [Low, Moderate, High], levels 1 to 20.
const PER := [[50, 75, 100], [100, 150, 200], [150, 225, 400], [250, 375, 500], [500, 750, 1100],
	[600, 1000, 1400], [750, 1300, 1700], [1000, 1700, 2100], [1300, 2000, 2600], [1600, 2300, 3100],
	[1900, 2900, 4100], [2200, 3700, 4700], [2600, 4200, 5400], [2900, 4900, 6200], [3300, 5400, 7800],
	[3800, 6100, 9800], [4500, 7200, 11700], [5000, 8700, 14200], [5500, 10700, 17200], [6400, 13200, 22000]]
const ZONES := ["Low", "Moderate", "High", "Over High"]
const MOST := 12  # players the window counts to

static func budget(players: int, level: int) -> Array:
	return (PER[clampi(level, 1, 20) - 1] as Array).map(func(x): return int(x) * maxi(1, players))

# Which of ZONES this much XP is: the lowest it fits in ("without going over").
static func zone(xp: int, b: Array) -> int:
	for i in 3:
		if xp <= int(b[i]):
			return i
	return 3

# Where the mark stands, 0 to 1, on a bar whose three zones are 3 tenths each and what's over High the last tenth.
static func along(xp: int, b: Array) -> float:
	var z := zone(xp, b)
	if z == 3:
		return minf(0.98, 0.9 + 0.1 * (xp - int(b[2])) / float(b[2]))
	var from := int(b[z - 1]) if z > 0 else 0
	return 0.3 * z + 0.3 * (xp - from) / float(int(b[z]) - from)

# The lowest level at which these players find it Low, 0 when none does.
static func low_from(xp: int, players: int) -> int:
	for lv in range(1, 21):
		if zone(xp, budget(players, lv)) == 0:
			return lv
	return 0

# who: [{key, ed, n}] (core/map_prep.gd). {xp, n, kinds, zero: how many of CR 0, top: the highest CR, top_key,
# unknown: how many with no CR to go by (a creature of the DM's own without a stat block)}
static func add_up(who: Array) -> Dictionary:
	var out := {"xp": 0, "n": 0, "kinds": 0, "zero": 0, "top": -1.0, "top_key": "", "unknown": 0}
	for w in who:
		var n := int(w.get("n", 0))
		if n <= 0:
			continue
		out.n += n
		out.kinds += 1
		var st := Monsters.stats(str(w.get("key", "")), str(w.get("ed", "")))
		if st.get("cr") == null:
			out.unknown += n
			continue
		var cr := U.num(st.cr)
		out.xp += n * int(U.num(st.get("xp", 0)))
		out.zero += n if cr == 0 else 0
		if cr > float(out.top):
			out.top = cr
			out.top_key = str(w.key)
	return out

# What page 203 says to keep in mind, only what holds for this one. top_name, top_cr: the strongest one's, in words.
static func tips(sum: Dictionary, players: int, level: int, top_name: String, top_cr: String) -> Array:
	var out := []
	if int(sum.n) > 2 * players:
		out.append("%d creatures for %d player%s: more than two each. Pick some that fall fast." % [int(sum.n), players, "" if players == 1 else "s"])
	if float(sum.top) > level:
		out.append("%s is CR %s, above level %d: one of its turns could take someone out." % [top_name, top_cr, level])
	if int(sum.zero) > players:
		out.append("%d of CR 0: a swarm is easier to run than many small ones." % int(sum.zero))
	if int(sum.kinds) > 3:
		out.append("%d kinds of creature: a lot of stat blocks at once." % int(sum.kinds))
	return out

# ---------- the whole map (the user, 2026-12-29: "a thing that examines ALL creatures on the map and it's total
# encounter threat level / total exp payout"; the pick A of mockups/shots/app/whole-map-xp-options.jpg) ----------

# What's left to beat on a map: {rows: [{id, name, in, sum, fell}], one an encounter, then those in none (id ""), if any;
# all: add_up of them all, fell: how many are down, npcs: how many NPCs aren't counted}.
# An encounter that was brought in counts its tokens still up, however many were planned; one that waits, its plan.
static func whole(rec: Dictionary, tokens: Array) -> Dictionary:
	var up := {}  # an encounter's id, or "" → [{key, ed, n}]
	var fell := {}
	var npcs := 0
	var encs := MapPrep.encounters(rec)
	var ids := encs.map(func(e): return str(e.id))
	for tk in tokens:
		if not (tk is Dictionary) or not Bodies.is_foe(tk):
			continue
		var id := str(tk.get("enc", ""))
		id = id if id in ids else ""
		if load("res://core/footing.gd").side(rec, tk) != "foe":
			npcs += 1
		elif Bodies.fallen(tk):
			fell[id] = int(fell.get(id, 0)) + 1
		else:
			_put(up.get_or_add(id, []), str(tk.art), str(tk.get("ed", "")), 1)
	var rows := []
	var every := []
	for e in encs + [{"id": "", "name": "Not in an encounter", "in": true, "who": []}]:
		var who: Array = up.get(e.id, [])
		if not e.in:
			for w in e.who:
				_put(who, str(w.key), str(w.ed), int(w.n))
		if e.id == "" and who.is_empty():
			continue
		for w in who:
			_put(every, w.key, w.ed, w.n)
		rows.append({"id": str(e.id), "name": str(e.name), "in": e.in, "sum": add_up(who), "fell": int(fell.get(e.id, 0))})
	return {"rows": rows, "all": add_up(every), "fell": fell.values().reduce(func(a, b): return a + b, 0), "npcs": npcs}

static func _put(who: Array, key: String, ed: String, n: int) -> void:
	for w in who:
		if w.key == key and w.ed == ed:
			w.n += n
			return
	who.append({"key": key, "ed": ed, "n": n})

# What each player gets of it, and how far that takes them: "925 XP each for 6 players: 12% of the way from level 5 to 6."
static func each_line(xp: int, players: int, level: int) -> String:
	var Rewards = load("res://core/rewards.gd")
	var each := floori(xp / float(maxi(1, players)))
	var said := "%s XP each for %d players" % [_n(each), players] if players != 1 else "%s XP for 1 player" % _n(each)
	var nxt: int = Rewards.next_xp(level)
	if nxt <= 0:
		return said + "."
	var from: int = Rewards.XP_AT[level - 1]
	var to: int = Rewards.level_for(from + each)
	if to > level:
		return "%s: enough to go from level %d to %d." % [said, level, to]
	var part := floori(100.0 * each / (nxt - from))
	return "%s: %s of the way from level %d to %d." % [said, "%d%%" % part if part > 0 else "under 1%", level, level + 1]

static func _n(n: int) -> String:
	return load("res://core/materials.gd")._gp(n)

# ---------- the party: who's at the table now, else who was there the last time ----------

# {players, level, from: "now" / "last" / "you" / ""}. level: the middle of theirs, rounded.
static func party(net) -> Dictionary:
	var now := at_table(net)
	if not now.is_empty():
		return now.merged({"from": "now"})
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var v = cf.get_value("table", "party_size", [])
	if v is Array and v.size() == 3:
		return {"players": clampi(int(v[0]), 1, MOST), "level": clampi(int(v[1]), 1, 20), "from": str(v[2])}
	return {"players": 4, "level": 1, "from": ""}

# real: not a play test's party. (With real players there too, it's always them.)
static func at_table(net, real := false) -> Dictionary:
	if net == null or not net.is_dm() or str(net.role) == "":
		return {}
	var lv := []
	var devs: Array = net.party_list().filter(func(d): return not net.is_tester(str(d)))
	for dev in devs if real or devs.size() else net.party_list():
		var sh: Dictionary = net.sheet_for(dev)
		if sh.get("classes") is Array and not (sh.classes as Array).is_empty():
			lv.append(load("res://core/rewards.gd").level_of(sh))
	if lv.is_empty():
		return {}
	return {"players": mini(lv.size(), MOST), "level": clampi(roundi(lv.reduce(func(a, b): return a + b, 0) / float(lv.size())), 1, 20)}

# Kept for the next time the DM sets one up away from the table.
static func keep(p: Dictionary, from: String) -> void:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var v := [int(p.players), int(p.level), from]
	if cf.get_value("table", "party_size", []) != v:
		cf.set_value("table", "party_size", v)
		cf.save(_cfg())

static func _cfg() -> String:
	return load("res://core/table_net.gd")._cfg()
