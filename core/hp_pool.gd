# 2014's Sleep and Color Spray (SRD 5.1; Duet's night list, 2026-12-24): no saving throw. The caster rolls
# dice of hit points; the creatures in the area are taken by their current hit points, the lowest first,
# each one's taken off the total, until one has more than what's left. data/in_app.json's save_cond "pool"
# says the dice, ui/sheet.gd _cast rolls them, and the DM's device, which knows everyone's hit points,
# shares them out here and shows a row each on its card (ui/hit_card.gd pool_attack).
extends RefCounted

const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Fight := preload("res://core/fight.gd")
const Monsters := preload("res://core/monsters.gd")

# The dice with a higher slot: "5d8" and "2d8" a level above the spell's, two above: "9d8".
static func dice(base: String, up: String, above: int) -> String:
	var a := base.split("d")
	var b := up.split("d")
	if a.size() != 2 or b.size() != 2 or a[1] != b[1]:
		return base
	return "%dd%s" % [int(a[0]) + int(b[0]) * maxi(0, above), a[1]]

# them: [{id, hp, out: why the spell leaves it alone, "" when it doesn't}]. The same, in the order they're
# taken, each with hit and how ("7 HP: 22 left, now 15"). One left alone takes nothing off the total.
static func share(pool: int, them: Array) -> Array:
	var on := them.filter(func(x): return str(x.get("out", "")) == "")
	on.sort_custom(func(a, b): return int(a.hp) < int(b.hp))
	var left := pool
	var out := []
	for x in on:
		var hit: bool = int(x.hp) <= left
		out.append(x.merged({"hit": hit, "how": ("%d HP of the %d left" % [int(x.hp), left]) if hit else "%d HP, more than the %d left" % [int(x.hp), left]}))
		if hit:
			left -= int(x.hp)
	for x in them:
		if str(x.get("out", "")) != "":
			out.append(x.merged({"hit": false, "how": str(x.out)}))
	return out

# A creature on the table's map as the spell sees it: its current hit points, and why it's left alone.
# unmoved: who the spell doesn't touch, beside the unconscious (data/in_app.json). conds: what it puts on.
static func seen(net, id: String, unmoved: Array, conds: Array) -> Dictionary:
	var tk: Dictionary = net.table_token(id)
	var dev: String = str(net.my_id()) if tk.get("me", false) else str(tk.get("owner", ""))
	var has: Array = Fight.entry(net.fight, id).get("conds", []).map(func(c): return str(c.n)) if net.in_fight() else []
	var out := {"id": id, "hp": 0, "out": ""}
	if tk.is_empty():
		return out.merged({"out": "not on the map now"}, true)
	if dev != "":
		var sh: Dictionary = net.sheet_for(dev)
		if sh.is_empty():
			return out.merged({"out": "its hit points aren't known here: your call"}, true)
		var h: Dictionary = Rules.compute(sh).hitPoints
		out["hp_max"] = int(h.max)
		out.hp = int(h.temp) if Play.in_beast(sh) else int(h.current)  # a 2014 Wild Shape: the beast's
		has.append_array(Play.CONDITIONS.filter(func(c): return Play.has_condition(sh, c)))
		if int(h.current) <= 0 or "Unconscious" in has:
			out.out = "unconscious already"
		elif "Charmed" in unmoved and Play.immune_to(sh, "Charmed") != "":
			out.out = "immune to being charmed (%s)" % Play.immune_to(sh, "Charmed")
		elif "sleep" in unmoved and _sleepless(sh):
			out.out = "magic can't put them to sleep"
		elif "sight" in unmoved and "Blinded" in has:
			out.out = "can't see"
		else:
			for c in conds:
				if Play.immune_to(sh, str(c)) != "":
					out.out = "immune to %s (%s)" % [str(c).to_lower(), Play.immune_to(sh, str(c))]
		return out
	var st: Dictionary = Monsters.of(tk)
	var immune: String = str(st.get("cond_immune", "")).to_lower()
	out["hp_max"] = int(tk.get("hp_max", st.get("hp", 0)))
	out.hp = int(tk.get("hp", out.hp_max))
	if out.hp_max <= 0:
		out.out = "it has no hit points set: your call"
	elif out.hp <= 0 or "Unconscious" in has:
		out.out = "unconscious already" if out.hp > 0 else "down already"
	elif "Undead" in unmoved and str(st.get("type", "")).to_lower().contains("undead"):
		out.out = "undead"
	elif "Charmed" in unmoved and immune.contains("charmed"):
		out.out = "immune to being charmed"
	elif "sleep" in unmoved and _says(st.get("traits", []), "desc"):
		out.out = "magic can't put it to sleep"
	elif "sight" in unmoved and ("Blinded" in has or str(st.get("senses", "")).to_lower().contains("blind beyond")):
		out.out = "it can't see"
	else:
		for c in conds:
			if immune.contains(str(c).to_lower()):
				out.out = "immune to %s" % str(c).to_lower()
	return out

# Fey Ancestry and the like: "magic can't put you to sleep".
static func _sleepless(sh: Dictionary) -> bool:
	return _says(sh.get("features", []), "description")

# Why 2024's Sleep does nothing to them: an elf's Trance ("You don't need to sleep"), a Fey Ancestry of 2014's, or an
# Immunity to Exhaustion. "" when it can.
static func no_sleep(sh: Dictionary) -> String:
	if _sleepless(sh) or U.ag(sh, "features").any(func(f): return f is Dictionary and RegEx.create_from_string("(?i)(don.{1,7}t|no longer) need to sleep").search(str(f.get("description", ""))) != null) \
			or RegEx.create_from_string("(?i)\\b(elf|drow)\\b").search(str(U.dg(sh, "identity").get("species", ""))) != null:
		return "you don't sleep"
	return "you can't be exhausted" if Play.immune_to(sh, "Exhaustion") != "" else ""

static func _says(list, field: String) -> bool:
	return list is Array and (list as Array).any(func(x): return x is Dictionary and (str(x.get("name", "")) == "Fey Ancestry" \
		or RegEx.create_from_string("(?i)magic can.{1,7}t put").search(str(x.get(field, ""))) != null))
