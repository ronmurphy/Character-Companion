# Rewards after a fight (the user, 2026-12-09: "letting the DM keep a combat rewards table. of what
# was killed, and the xp. method, like, equal. party split, vs ... majority damage, not killing
# stroke, also let them decide drops and loot"; "only players in the fight gets the XP and loot").
# The DM's device makes a record when a fight ends (core/table_net.gd _fight_over), the DM's drawer
# changes it (ui/rewards_log.gd), and Give out sends each player their part (ui/reward_card.gd).
#
# A record: {id, at, title, way: "split" | "most" | "milestone", given: false,
#   foes: [{id, name, art, xp, on, dmg: {device: damage}, enc: the encounter it came in with, up: it was
#     still standing at the end, fate: "fled" (XP, no loot) | "surrendered" (both) | "" (nothing)}], extra: [{what, xp}],
#   who: [{dev, name, on}], loot: [{what, qty, coins: {gp: 12…}, to: device | "party"}]}
extends RefCounted

const Monsters := preload("res://core/monsters.gd")

# The XP to reach each level, 1 to 20 (the same in the 2014 and 2024 rules).
const XP_AT := [0, 300, 900, 2700, 6500, 14000, 23000, 34000, 48000, 64000, 85000, 100000, 120000, 140000,
	165000, 195000, 225000, 265000, 305000, 355000]
const COINS := ["pp", "gp", "ep", "sp", "cp"]  # highest first
const IN_CP := {"pp": 1000, "gp": 100, "ep": 50, "sp": 10, "cp": 1}
const DOWN := {"pp": "gp", "gp": "sp", "ep": "sp", "sp": "cp"}
const WAYS := [["split", "Split equally"], ["most", "Most damage"], ["milestone", "Milestone"]]

static func level_of(ch: Dictionary) -> int:
	var n := 0
	for c in ch.get("classes", []):
		if c is Dictionary:
			n += int(c.get("level", 0))
	return clampi(n, 1, 20)

static func xp_of(ch: Dictionary) -> int:
	return int(ch.get("identity", {}).get("xp", 0)) if ch.get("identity") is Dictionary and ch.identity.get("xp") != null else 0

# The XP for the next level after `level` (0 at 20).
static func next_xp(level: int) -> int:
	return XP_AT[level] if level >= 1 and level < 20 else 0

# The level this much XP reaches.
static func level_for(xp: int) -> int:
	var lv := 1
	for i in XP_AT.size():
		if xp >= XP_AT[i]:
			lv = i + 1
	return lv

# A record from a fight that just ended: its players, its foes (ticked when down), and the damage
# each player did to each foe, from the history's hits since the fight began. fates: what the DM said
# at End fight of those still standing, by their entry's id (core/bodies.gd FATES).
static func from_fight(f: Dictionary, log_: Array, tokens: Array, now: float, fates := {}) -> Dictionary:
	var by_id := {}
	for tk in tokens:
		if tk is Dictionary:
			by_id[str(tk.get("id", ""))] = tk
	var who := []
	var seen := {}
	var foes := []
	# Those who walked out of the fight's room before it ended (core/fight.gd follow_tokens) count too.
	var went: Array = f.get("went", []) if f.get("went") is Array else []
	for e in f.get("list", []) + went:
		if not (e is Dictionary):
			continue
		var dev := str(e.get("dev", ""))
		if dev != "":
			if not seen.has(dev):
				seen[dev] = true
				who.append({"dev": dev, "name": str(e.get("name", "?")), "on": true})
			continue
		var tk: Dictionary = by_id.get(str(e.get("id", "")), {})
		var st: Dictionary = Monsters.of(e)
		# Beaten: at 0 HP on the map, or it was when the DM took it off (core/fight.gd follow_tokens).
		var down: bool = (tk.has("hp") and int(tk.hp) <= 0) if not tk.is_empty() else e.get("fell", false) == true
		var fo := {"id": str(e.id), "name": str(e.get("name", "?")), "art": str(e.get("art", "")), "xp": int(st.get("xp", 0)),
			"on": down, "dmg": {}, "enc": str(tk.get("enc", e.get("enc", "")))}
		if not down:
			fo["up"] = true
			set_fate(fo, str(fates.get(fo.id, "")))
		foes.append(fo)
	foes.sort_custom(func(a, b): return str(a.name).naturalnocasecmp_to(str(b.name)) < 0)  # Goblin 2 before Goblin 10
	var start := float(f.get("at", 0.0))
	var names := {}
	for w in who:
		names[str(w.name).to_lower()] = str(w.dev)
	for x in log_:
		if not (x is Dictionary) or str(x.get("k", "")) != "hit" or x.get("undone", false) or x.get("miss", false):
			continue
		if float(x.get("at", now)) < start or int(x.get("taken", 0)) <= 0:
			continue
		var dev := str(x.get("by_dev", ""))
		if dev == "":
			# An older line: "Fire Bolt (Eri)" → Eri's device.
			var m := RegEx.create_from_string("\\(([^()]+)\\)\\s*$").search(str(x.get("from", "")))
			dev = str(names.get(m.get_string(1).to_lower(), "")) if m != null else ""
		if dev == "" or not seen.has(dev):
			continue
		for fo in foes:
			if (str(x.get("to_id", "")) != "" and str(x.to_id) == fo.id) or (str(x.get("to_id", "")) == "" and str(x.get("to", "")) == fo.name):
				fo.dmg[dev] = int(fo.dmg.get(dev, 0)) + int(x.taken)
				break
	var t := Time.get_datetime_dict_from_unix_time(int(now) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	return {"id": str(f.get("id", "")) + "-" + str(int(now)), "at": now, "title": "Fight · %02d:%02d" % [int(t.hour), int(t.minute)],
		"way": "split", "given": false, "foes": foes, "extra": [], "who": who, "loot": []}

# One still standing at the end: fled, surrendered, or neither ("": nothing for it).
static func set_fate(fo: Dictionary, fate: String) -> void:
	fo["fate"] = fate if fate in ["fled", "surrendered"] else ""
	fo["on"] = fo.fate != ""

# Its gear is there to take: beaten or surrendered, not one that got away.
static func left_gear(fo: Dictionary) -> bool:
	return fo.get("on", false) == true and str(fo.get("fate", "")) != "fled"

# Worth a record: something was beaten, or a player hurt something. A fight started and ended with
# neither (a restart, a slip) leaves none (the user, 2026-12-09: "Fight · 19:00", all 0 XP, under
# the real one, looked like the rewards showing twice).
static func worth_keeping(r: Dictionary) -> bool:
	if not (r.get("extra", []) as Array).is_empty():
		return true
	return (r.get("foes", []) as Array).any(func(fo): return fo.get("on", false) or not (fo.get("dmg", {}) as Dictionary).is_empty())

static func total_xp(r: Dictionary) -> int:
	var n := 0
	for fo in r.get("foes", []):
		if fo.get("on", false):
			n += int(fo.get("xp", 0))
	for x in r.get("extra", []):
		n += int(x.get("xp", 0))
	return n

static func _on(r: Dictionary) -> Array:
	return r.get("who", []).filter(func(w): return w.get("on", true)).map(func(w): return str(w.dev))

# n split as evenly as whole numbers go, the odd ones to the first: [n0, n1…].
static func _even(n: int, k: int) -> Array:
	var out := []
	for i in k:
		out.append(n / k + (1 if i < n % k else 0))
	return out

# Who did the most damage to a foe, among the players getting XP ("" for nobody); ties: all of them.
static func top(fo: Dictionary, devs: Array) -> Array:
	var best := 0
	var out := []
	for dev in devs:
		var d := int(fo.get("dmg", {}).get(dev, 0))
		if d > best:
			best = d
			out = [dev]
		elif d == best and d > 0:
			out.append(dev)
	return out

# Each player's XP: {device: xp}. Milestone gives none.
static func shares(r: Dictionary) -> Dictionary:
	var devs := _on(r)
	var out := {}
	for dev in devs:
		out[dev] = 0
	if devs.is_empty() or str(r.get("way", "split")) == "milestone":
		return out
	var shared := 0  # split equally: everything; most damage: what nobody did damage to, and the extras
	for fo in r.get("foes", []):
		if not fo.get("on", false):
			continue
		var tops := top(fo, devs) if str(r.way) == "most" else []
		if tops.is_empty():
			shared += int(fo.xp)
		else:
			var bits := _even(int(fo.xp), tops.size())
			for i in tops.size():
				out[tops[i]] += bits[i]
	for x in r.get("extra", []):
		shared += int(x.get("xp", 0))
	var bits := _even(shared, devs.size())
	for i in devs.size():
		out[devs[i]] += bits[i]
	return out

# Coins split between k players, the rest changed down to smaller coins, the odd copper to the first.
static func split_coins(coins: Dictionary, k: int) -> Array:
	var out := []
	for i in k:
		out.append({})
	if k <= 0:
		return out
	var carry := {}  # what didn't split, changed into the next coin down (gold into silver, not electrum)
	for c in COINS:
		var n := int(coins.get(c, 0)) + int(carry.get(c, 0))
		if n <= 0:
			continue
		var each := n / k
		var left := n % k
		if each > 0:
			for o in out:
				o[c] = int(o.get(c, 0)) + each
		if left > 0:
			if c == "cp":
				for j in left:
					out[j]["cp"] = int(out[j].get("cp", 0)) + 1
			else:
				var down: String = DOWN[c]
				carry[down] = int(carry.get(down, 0)) + left * IN_CP[c] / IN_CP[down]
	return out

static func add_coins(a: Dictionary, b: Dictionary) -> void:
	for c in COINS:
		if int(b.get(c, 0)) > 0:
			a[c] = int(a.get(c, 0)) + int(b[c])

static func coins_text(c: Dictionary) -> String:
	var bits := []
	for k in COINS:
		if int(c.get(k, 0)) > 0:
			bits.append("%d %s" % [int(c[k]), k])
	return " ".join(bits)

# What each player gets: {device: {xp, coins, items: [{name, qty}]}}.
static func parts(r: Dictionary) -> Dictionary:
	var devs := _on(r)
	var xp := shares(r)
	var out := {}
	for dev in devs:
		out[dev] = {"xp": int(xp.get(dev, 0)), "coins": {}, "items": []}
	if devs.is_empty():
		return out
	for l in r.get("loot", []):
		var to := str(l.get("to", "party"))
		if l.get("coins") is Dictionary and not l.coins.is_empty():
			if to == "party" or not out.has(to):
				var each := split_coins(l.coins, devs.size())
				for i in devs.size():
					add_coins(out[devs[i]].coins, each[i])
			else:
				add_coins(out[to].coins, l.coins)
		elif str(l.get("what", "")) != "":
			var dev: String = to if out.has(to) else str(devs[0])
			out[dev].items.append({"name": str(l.what), "qty": maxi(1, int(l.get("qty", 1)))})
	return out

# "12 gp", "2 Potion of Healing", "Greataxe": one line of loot. Several: split on commas.
static func parse_loot(text: String) -> Array:
	var out := []
	var coin := RegEx.create_from_string("^(\\d+)\\s*(pp|gp|ep|sp|cp)$")
	var qty := RegEx.create_from_string("^(\\d+)\\s*[x×]?\\s+(.+)$")
	for bit in text.split(","):
		var s := bit.strip_edges()
		if s == "":
			continue
		var m := coin.search(s.to_lower())
		if m != null:
			out.append({"what": s, "coins": {m.get_string(2): int(m.get_string(1))}, "to": "party"})
			continue
		m = qty.search(s)
		if m != null and int(m.get_string(1)) > 0:
			out.append({"what": m.get_string(2).strip_edges(), "qty": int(m.get_string(1)), "to": ""})
		else:
			out.append({"what": s, "qty": 1, "to": ""})
	return out
