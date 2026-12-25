# The loot claim after a fight (the user's idea and pick, 2026-12-12: D of
# mockups/shots/app/loot-claim-D.png and loot-claim-dm.png). The DM ticks what's in it before Give
# out: what the beaten creatures carried (a 2024 stat block's Gear line; a 2014 one's weapon attacks)
# and random drops from data/loot_drops.json (1 common for every 3 beaten, 1 uncommon for every 6).
# Then the players claim in turn: "1 claim, on that player's turn only"; the order turns round each
# round; Pass is "not this round"; a full round where nobody claims ends it, and so can the DM.
#
# A pool entry (on the DM's record, r.pool): {k, name, qty, of, on, src, art, kind: gear|drop|added|table,
#   tier, y14, y24}: qty is how many go into the claim (of: how many there are), y14/y24 the item's
#   name in each year's rules (a drop's; "" = the same).
# A claim (core/table_net.gd keeps it on the host, everyone sees it): {rid, on, round, order: [dev],
#   names: {dev: name}, at, got (claims this round), items: [{k, name, y14, y24, art, kind, qty}],
#   taken: [{id, dev, k, item, round, at}], log: [{at, text}], why}.
extends RefCounted

const Monsters := preload("res://core/monsters.gd")
const SRD := preload("res://core/srd_items.gd")
const Rewards := preload("res://core/rewards.gd")
const DROPS := "res://data/loot_drops.json"

static var _drops := {}

static func drops() -> Dictionary:
	if _drops.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(DROPS))
		_drops = d if d is Dictionary else {"common": [], "uncommon": []}
	return _drops

# "Arrows (20)" → "arrows", "Thieves' Tools" → "thieves-tools": an item's picture's name.
static func slug(name: String) -> String:
	var s := name.to_lower()
	var cut := s.find("(")
	if cut > 0:
		s = s.substr(0, cut)
	s = s.replace("'", "").replace(",", " ")
	var out := ""
	for ch in s:
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "-"
	while out.find("--") >= 0:
		out = out.replace("--", "-")
	return out.trim_prefix("-").trim_suffix("-")

# Its picture's key in art/items, or "" when there's none.
static func art_of(name: String) -> String:
	var k := slug(name)
	return k if k != "" and ResourceLoader.exists("res://art/items/%s.png" % k) else ""

static func pic(art: String) -> Texture2D:
	return load("res://art/items/%s.png" % art) if art != "" and ResourceLoader.exists("res://art/items/%s.png" % art) else null

static func _weapon_names() -> Dictionary:
	var out := {}
	for w in SRD.WEAPONS:
		if w[1] != "improvised":
			out[str(w[0]).to_lower()] = str(w[0])
	return out

# What a creature carries: [{name, qty}]. A 2024 stat block says it ("Leather Armor, Scimitar,
# Shield, Shortbow", "Javelins (6)"); a 2014 one has no Gear line, so it's the armour behind its
# AC ("armor", from SRD 5.1's "15 (leather armor, shield)": tools/srd_monsters.py) and its
# attacks named like a weapon of the free rules (a Goblin's Scimitar and Shortbow; not a Bite).
static func gear_of(st: Dictionary) -> Array:
	var out := []
	var g := str(st.get("gear", "")).strip_edges()
	if g != "":
		var re := RegEx.create_from_string("^(.+?)\\s*\\((\\d+)\\)$")
		for bit in g.split(","):
			var s := bit.strip_edges()
			if s == "":
				continue
			var q := 1
			var m := re.search(s)
			if m != null:
				s = m.get_string(1).strip_edges()
				q = maxi(1, int(m.get_string(2)))
			if q > 1 and s.ends_with("s") and SRD.find(s, "2024").is_empty() and not SRD.find(s.substr(0, s.length() - 1), "2024").is_empty():
				s = s.substr(0, s.length() - 1)  # "Daggers (3)" → 3 Daggers
			out.append({"name": s, "qty": q})
		return out
	var seen := {}
	for n in st.get("armor", []):
		if not seen.has(str(n).to_lower()):
			seen[str(n).to_lower()] = true
			out.append({"name": str(n), "qty": 1})
	var ws := _weapon_names()
	for a in st.get("actions", []):
		if not (a is Dictionary):
			continue
		var n := str(a.get("name", ""))
		var cut := n.find("(")
		if cut > 0:
			n = n.substr(0, cut)
		n = n.strip_edges().to_lower()
		if ws.has(n) and not seen.has(n):
			seen[n] = true
			out.append({"name": ws[n], "qty": 1})
	return out

# "Goblin Warrior 2" → "Goblin Warrior".
static func base_name(n: String) -> String:
	var m := RegEx.create_from_string("^(.*?)\\s+\\d+$").search(n.strip_edges())
	return m.get_string(1) if m != null else n.strip_edges()

# The pool for a record: the beaten creatures' gear (stacked, with where it came from), then the
# random drops. Made once (the DM's ticks are kept); rng for the tests.
static func build(r: Dictionary, rng: RandomNumberGenerator = null) -> Array:
	var pool := []
	var by := {}
	var beaten := 0
	for fo in r.get("foes", []):
		if not (fo is Dictionary) or not Rewards.left_gear(fo):
			continue  # not beaten, or it fled with what it had
		beaten += 1
		var st: Dictionary = Monsters.stats(str(fo.get("art", "")), "")
		# A Large or bigger creature's gear is made for it (a Fire Giant's Plate Armor): its own row,
		# unticked at first, its size said, so the DM gives it only on purpose (the user, 2026-12-12).
		var size := str(st.get("size", ""))
		var big := size in ["Large", "Huge", "Gargantuan"]
		for gi in gear_of(st):
			var key := str(gi.name).to_lower() + ("|" + size if big else "")
			if not by.has(key):
				by[key] = {"k": "g-" + slug(str(gi.name)) + ("-" + size.to_lower() if big else ""), "name": str(gi.name), "qty": 0, "of": 0, "on": not big, "src": [],
					"art": art_of(str(gi.name)), "kind": "gear", "tier": "", "y14": "", "y24": "", "size": size if big else ""}
				pool.append(by[key])
			var e: Dictionary = by[key]
			e.qty = int(e.qty) + int(gi.qty)
			e.of = int(e.of) + int(gi.qty)
			var b := base_name(str(fo.get("name", "?")))
			if not (b in e.src):
				e.src.append(b)
	for e in pool:
		e.src = ", ".join(e.src) + (" · %s-sized" % e.size if str(e.get("size", "")) != "" else "")
	for tier in ["common", "uncommon"]:
		var n := beaten / (3 if tier == "common" else 6)
		for i in n:
			var d := _pick(tier, pool, rng)
			if not d.is_empty():
				pool.append(d)
	return pool

# How many the random drops count: beaten or surrendered, not those that got away.
static func beaten_n(r: Dictionary) -> int:
	return r.get("foes", []).filter(func(f): return f is Dictionary and Rewards.left_gear(f)).size()

static func drops_for(beaten: int) -> Dictionary:
	return {"common": beaten / 3, "uncommon": beaten / 6}

# The DM ticked or unticked a creature (it fled, it surrendered): the gear follows the creatures,
# keeping the DM's ticks and counts; the drops keep the ones rolled (more when the count crosses 3
# or 6, fewer when it drops below); what the DM added stays.
static func refresh(r: Dictionary, rng: RandomNumberGenerator = null) -> Array:
	var old: Array = r.get("pool", []) if r.get("pool") is Array else []
	var was := {}
	for e in old:
		was[str(e.get("k", ""))] = e
	var fresh := build({"foes": r.get("foes", [])}, rng).filter(func(e): return e.kind == "gear")
	for e in fresh:
		var o: Dictionary = was.get(str(e.k), {})
		if not o.is_empty():
			e.on = o.get("on", true)
			e.qty = clampi(int(o.qty) + int(e.of) - int(o.get("of", e.of)), 1, int(e.of))  # more came: more in
	var beaten := beaten_n(r)
	var need := drops_for(beaten)
	var out: Array = fresh
	for tier in ["common", "uncommon"]:
		var have: Array = old.filter(func(e): return e.get("kind", "") == "drop" and e.get("tier", "") == tier).slice(0, int(need[tier]))
		out += have
		for i in int(need[tier]) - have.size():
			var d := _pick(tier, out, rng)
			if not d.is_empty():
				out.append(d)
	out += old.filter(func(e): return e.get("kind", "") in ["added", "table", "ammo"])
	return out

# Arrows and javelins picked up after the fight (core/ammo.gd pick_up: half of what the monsters
# spent), as claim rows of their own (kind "ammo": kept when the DM ticks creatures).
static func ammo_rows(got: Dictionary) -> Array:
	var out := []
	for k in got:
		var nm := str(k).capitalize()
		out.append({"k": "ammo-" + slug(nm), "name": nm, "qty": int(got[k]), "of": int(got[k]), "on": true, "src": "picked up after the fight",
			"art": art_of(nm), "kind": "ammo", "tier": "", "y14": "", "y24": "", "size": ""})
	return out

# A loot table's roll (core/map_prep.gd roll_loot) into a record: its items into the claim (kind
# "table", from: the table's name), its coins into the loot, for the party to split. Says what came.
static func add_roll(r: Dictionary, got: Dictionary, src: String) -> String:
	if not (r.get("pool") is Array):
		r["pool"] = []
	if not (r.get("loot") is Array):
		r["loot"] = []
	var said := []
	for it in got.get("items", []):
		var nm := str(it.what).substr(0, 80)
		var q := clampi(int(it.qty), 1, 99)
		# Its name in each year's rules, so a 2024 player at a 2014 table gets Flame Tongue Longsword
		# with its stats (Loot.name_in), and a 2014 one Flame Tongue (Longsword).
		var ys := {}
		for y in ["2014", "2024"]:
			var k: String = SRD.known(nm, y)
			ys[y] = k if k != "" and not SRD.find(k, y).is_empty() else ""
		r.pool.append({"k": "t-%s-%d" % [slug(nm), randi() % 100000], "name": nm, "qty": q, "of": q, "on": true, "src": src,
			"art": art_of(nm), "kind": "table", "tier": "", "y14": ys["2014"], "y24": ys["2024"]})
		said.append(nm if q == 1 else "%d × %s" % [q, nm])
	var coins: Dictionary = got.get("coins", {})
	if not coins.is_empty():
		var Rw = load("res://core/rewards.gd")
		r.loot.append({"what": Rw.coins_text(coins), "coins": coins.duplicate(), "to": "party"})
		said.push_front(Rw.coins_text(coins))
	return ", ".join(said) if said.size() else "nothing this time"

# Gems and the like, when this table's spells need them (core/materials.gd; the user, 2026-12-16: "gemstones
# and a Component Pouch join the drops").
static func _materials(tier: String) -> Array:
	var rule: String = load("res://core/materials.gd").rule
	var m: Dictionary = drops().get("materials", {})
	return [] if rule == "off" else m.get(tier, []) + (m.get("plain", []) if rule == "all" and tier == "common" else [])

static func _pick(tier: String, pool: Array, rng: RandomNumberGenerator) -> Dictionary:
	var list: Array = drops().get(tier, []) + _materials(tier)
	var have := {}
	for e in pool:
		have[str(e.get("name", ""))] = true
	var free := list.filter(func(x): return x is Dictionary and not have.has(str(x.get("name", ""))))
	if free.is_empty():
		free = list
	if free.is_empty():
		return {}
	var x: Dictionary = free[(rng.randi() if rng != null else randi()) % free.size()]
	return {"k": "d-%s-%d" % [slug(str(x.name)), (rng.randi() if rng != null else randi()) % 100000], "name": str(x.name), "qty": 1, "of": 1, "on": true,
		"src": "random %s drop" % tier, "art": str(x.get("art", "")), "kind": "drop", "tier": tier,
		"y14": str(x.get("2014", "")) if x.get("2014") != null else "", "y24": str(x.get("2024", "")) if x.get("2024") != null else ""}

# Roll another drop in place of this one (the DM's "Roll another").
static func reroll(pool: Array, k: String, rng: RandomNumberGenerator = null) -> bool:
	for i in pool.size():
		var e: Dictionary = pool[i]
		if str(e.get("k", "")) == k and str(e.get("kind", "")) == "drop":
			var d := _pick(str(e.tier), pool, rng)
			if d.is_empty():
				return false
			d.on = e.get("on", true)
			pool[i] = d
			return true
	return false

# The DM's "+ Add to the claim": "Longsword", "2 Potion of Healing" (several: split on commas).
static func add(pool: Array, text: String) -> void:
	var qty := RegEx.create_from_string("^(\\d+)\\s*[x×]?\\s+(.+)$")
	for bit in text.split(","):
		var s := bit.strip_edges().substr(0, 80)
		if s == "":
			continue
		var q := 1
		var m := qty.search(s)
		if m != null and int(m.get_string(1)) > 0:
			q = mini(99, int(m.get_string(1)))
			s = m.get_string(2).strip_edges()
		pool.append({"k": "a-%s-%d" % [slug(s), randi() % 100000], "name": s, "qty": q, "of": q, "on": true, "src": "added by you",
			"art": art_of(s), "kind": "added", "tier": "", "y14": "", "y24": ""})

# What goes into the claim: the ticked entries, as many as the DM left in.
static func in_claim(pool: Array) -> Array:
	var out := []
	for e in pool:
		if e is Dictionary and e.get("on", false) and int(e.get("qty", 0)) > 0:
			out.append({"k": str(e.k), "name": str(e.name), "y14": str(e.get("y14", "")), "y24": str(e.get("y24", "")), "art": str(e.get("art", "")),
				"kind": str(e.get("kind", "gear")), "qty": int(e.qty), "size": str(e.get("size", ""))})
	return out

# An item's name in a year's rules (a 2014 character only sees 2014 everything).
static func name_in(e: Dictionary, year: String) -> String:
	var n := str(e.get("y24" if year == "2024" else "y14", ""))
	return n if n != "" else str(e.get("name", "?"))

# ---------- the claim (the host's; these only change the dictionary) ----------

static func start(rid: String, order: Array, items: Array, now: float) -> Dictionary:
	var devs := []
	var names := {}
	for o in order:
		if o is Dictionary and str(o.get("dev", "")) != "" and not (str(o.dev) in devs):
			devs.append(str(o.dev))
			names[str(o.dev)] = str(o.get("name", "?")).substr(0, 60)
	var c := {"rid": rid, "cid": "%s~%d" % [rid, int(now * 1000.0) % 1000000000], "on": not devs.is_empty() and not items.is_empty(), "round": 1, "order": devs, "names": names, "at": 0, "got": 0,
		"items": items, "taken": [], "log": [], "why": ""}
	if c.on:
		_say(c, "The claim started: %s first." % str(names[devs[0]]), now)
	return c

# This round's order: as rolled in round 1, turned round in round 2, and so on.
static func round_order(c: Dictionary) -> Array:
	var o: Array = (c.get("order", []) as Array).duplicate()
	if int(c.get("round", 1)) % 2 == 0:
		o.reverse()
	return o

static func cur(c: Dictionary) -> String:
	var o := round_order(c)
	var i := int(c.get("at", 0))
	return str(o[i]) if c.get("on", false) and i >= 0 and i < o.size() else ""

# The one choosing now went last in the round before (the order turns round): their second turn
# in a row, which the card explains (the user, 2026-12-12: keep the order, and say so).
static func again(c: Dictionary) -> bool:
	return c.get("on", false) and int(c.get("round", 1)) > 1 and int(c.get("at", 0)) == 0 and (c.get("order", []) as Array).size() > 1

# Who's after the one choosing now ("" at the end of the round).
static func next_up(c: Dictionary) -> String:
	var o := round_order(c)
	var i := int(c.get("at", 0)) + 1
	return str(o[i]) if c.get("on", false) and i < o.size() else ""

static func left(c: Dictionary) -> Array:
	return (c.get("items", []) as Array).filter(func(x): return int(x.get("qty", 0)) > 0)

static func left_count(c: Dictionary) -> int:
	var n := 0
	for x in left(c):
		n += int(x.qty)
	return n

static func item(c: Dictionary, k: String) -> Dictionary:
	for x in c.get("items", []):
		if str(x.get("k", "")) == k:
			return x
	return {}

# dev claims one of k, named as_name (its name in their year). The taken record, or {} (not their
# turn, gone, a name that isn't the item's).
static func claim(c: Dictionary, dev: String, k: String, as_name: String, now: float) -> Dictionary:
	if cur(c) != dev or dev == "":
		return {}
	var x := item(c, k)
	if x.is_empty() or int(x.qty) <= 0:
		return {}
	if not (as_name in [str(x.name), str(x.get("y14", "")), str(x.get("y24", ""))]) or as_name == "":
		as_name = str(x.name)
	x.qty = int(x.qty) - 1
	var tk := {"id": "%s:claim:%d" % [str(c.get("cid", c.rid)), (c.taken as Array).size() + 1], "dev": dev, "k": k, "item": as_name, "round": int(c.round), "at": now}
	c.taken.append(tk)
	c.got = int(c.got) + 1
	_say(c, "%s took %s." % [str(c.names.get(dev, "?")), as_name], now)
	_advance(c, now)
	return tk

# The one choosing passes (not this round), or the DM skips them.
static func pass_turn(c: Dictionary, dev: String, by_dm: bool, now: float) -> bool:
	return _pass(c, dev, ("The DM skipped %s." if by_dm else "%s passed."), now)

# The one choosing was away from the table too long (the host's timer, core/table_net.gd): skipped
# like the DM's Skip, so the claim goes on. Back in time for the next round, they choose then.
static func skip_away(c: Dictionary, dev: String, now: float) -> bool:
	return _pass(c, dev, "%s was away: skipped.", now)

static func _pass(c: Dictionary, dev: String, said: String, now: float) -> bool:
	if cur(c) != dev or dev == "":
		return false
	_say(c, said % str(c.names.get(dev, "?")), now)
	_advance(c, now)
	return true

# This turn, as a key: the away timer's (core/table_net.gd) "away_turn".
static func turn_key(c: Dictionary) -> String:
	return "%s/%d/%d" % [str(c.get("cid", "")), int(c.get("round", 1)), int(c.get("at", 0))]

static func end(c: Dictionary, why: String, now: float) -> void:
	if not c.get("on", false):
		return
	c.on = false
	c.why = why
	_say(c, why, now)

static func _advance(c: Dictionary, now: float) -> void:
	if left_count(c) == 0:
		end(c, "Everything was claimed.", now)
		return
	c.at = int(c.at) + 1
	if int(c.at) < (c.order as Array).size():
		return
	if int(c.got) == 0:
		end(c, "Everyone passed: the claim is over.", now)
		return
	c.round = int(c.round) + 1
	c.at = 0
	c.got = 0
	_say(c, "Round %d: %s first." % [int(c.round), str(c.names.get(cur(c), "?"))], now)

static func _say(c: Dictionary, text: String, now: float) -> void:
	c.log.append({"at": now, "text": text})
	while (c.log as Array).size() > 60:
		c.log.pop_front()

# What a player took in a claim: ["Longsword", …].
static func took(c: Dictionary, dev: String) -> Array:
	return (c.get("taken", []) as Array).filter(func(t): return str(t.get("dev", "")) == dev).map(func(t): return str(t.item))
