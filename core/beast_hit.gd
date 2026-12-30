# What a druid's beast (Wild Shape) does besides its damage, by its stat block's own words, as for a DM's monster of
# that kind (core/monster_saves.gd read and put, core/charge.gd): Prone, a grapple, Poisoned, a charge. The DC is the
# beast's printed one, both years. The player's sheet sends only which beast's attack it was (sent); the DM's device
# reads the rest for itself (clean) and does it once the hit is known (ui/hit_card.gd _topple), so an app from before
# 2026-12-30 leaves it out. A poison with a save and dice of its own rides on the attack instead (rider), and what
# asks for a save with no attack roll (2024's Constrict, Web, Roar) is a row of its own (power): both in core/engine.gd.
# Words only, still: Swallow, a disease, a stirge's hold, the bonus attack after a pounce.
extends RefCounted

const U := preload("res://core/util.gd")
const Monsters := preload("res://core/monsters.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")

# [its stat block, that attack], both empty when there's none.
static func _find(key: String, ed: String, name: String) -> Array:
	var st := Monsters.stats(key, ed) if key != "" else {}
	for a in U.ag(st, "actions"):
		if a is Dictionary and str(a.get("name", "")) == name:
			return [st, a]
	return [{}, {}]

static func _mine(ch: Dictionary, a: Dictionary) -> Array:
	var P = load("res://core/play.gd")
	return _find(str(P.shape(ch).get("key", "")), P.shape_rules(ch), str(a.name)) if a.has("beast") else [{}, {}]

# What a run straight at the target adds to this attack (ui/dm_card.gd charge_rider), {} for none.
static func run(ch: Dictionary, a: Dictionary) -> Dictionary:
	var x := _mine(ch, a)
	return load("res://ui/dm_card.gd").charge_rider(x[0], x[1]) if not x[1].is_empty() else {}

# The attack after that run (s: run's): its dice more, or in place of its own.
static func charged(a: Dictionary, s: Dictionary) -> Dictionary:
	var out := a.merged({"ran": true})
	if str(s.get("dice", "")) == "":
		return out
	if str(s.do) == "instead":
		return out.merged({"damage": "%s %s" % [str(s.dice), str(s.type).capitalize()]}, true)
	return out.merged({"riders": U.ag(a, "riders") + [{"name": "Charge", "dice": str(s.dice), "type": str(s.type)}]}, true)

# What its hit puts on: a record as core/monster_saves.gd's (ab and dc when there's a save), {} for nothing.
static func _does(st: Dictionary, a: Dictionary, ran: bool) -> Dictionary:
	var s: Dictionary = load("res://ui/dm_card.gd").charge_rider(st, a) if ran else {}
	var r: Dictionary = s.get("rec", {})
	if s.has("cond"):
		r = {"conds": [str(s.cond)]}.merged({"size": str(s.size)} if s.has("size") else {})
	elif r.is_empty():
		r = MonsterSaves.read(a)
		r = MonsterSaves.put(a) if r.is_empty() else (r if str(r.get("dice", "")) == "" else {})
	return r if U.ag(r, "conds").size() else {}

static func sent(ch: Dictionary, a: Dictionary) -> Dictionary:
	var x := _mine(ch, a)
	var P = load("res://core/play.gd")
	return {"p": "Beast", "key": str(P.shape(ch).key), "ed": P.shape_rules(ch), "a": str(a.name), "ran": a.has("ran")} if _does(x[0], x[1], a.has("ran")).size() else {}

# The same from a message, with what it does. feet: how far its grapple holds.
static func clean(m: Dictionary) -> Dictionary:
	var ed := "2024" if str(m.get("ed", "")) == "2024" else "2014"
	var x := _find(str(m.get("key", "")), ed, str(m.get("a", "")))
	var r := _does(x[0], x[1], m.get("ran", false) == true)
	return r.merged({"p": "Beast", "ed": ed, "name": str(x[1].name), "feet": MonsterSaves.grip_feet(x[0])}, true) if r.size() else {}

# Under the roll, before anyone knows whether it hit: "If it hits: a STR save, DC 11, or Prone".
static func words(ch: Dictionary, a: Dictionary) -> String:
	var x := _mine(ch, a)
	var r := _does(x[0], x[1], a.has("ran"))
	if r.is_empty():
		return ""
	return "If it hits%s: %s%s" % [", and it's %s or smaller" % r.size if r.has("size") else "", "a %s save, DC %d, or " % [str(r.ab).to_upper(), int(r.dc)] if r.has("dc") else "",
		" ".join([" and ".join(r.conds), MonsterSaves.time_words(r).replace("its next", "your next"), "(escape DC %d)" % int(r.esc) if int(r.get("esc", 0)) > 0 else ""].filter(func(w): return w != ""))]

# A poison with a save and dice of its own, as a rider of the attack (ui/sheet.gd _rider_roll): rolled once the hit is
# known, not doubled by a critical hit. stable: 2014's spiders, centipede and wasp ("If the poison damage reduces the
# target to 0 hit points, the target is stable but poisoned for 1 hour").
static func rider(a: Dictionary) -> Dictionary:
	var r := MonsterSaves.read(a) if a.has("hit") else {}
	if str(r.get("dice", "")) == "":
		return {}
	return {"name": "%s: %s" % [str(a.name), str(r.type)], "id": "", "dice": str(r.dice), "type": str(r.type),
		"save": {"save_ab": str(r.ab), "dc": int(r.dc), "half": r.half}.merged({"stable": true} if str(a.get("desc", "")).contains("is stable but poisoned for 1 hour") else {})}

# What asks one creature for a save, with no attack roll: {save, dc, dice, type, cond, till, note, size, feet, turn (what
# it takes: the action, or one of a Multiattack's attacks), again: "Recharge 5–6"}, {} for anything else.
static func power(st: Dictionary, a: Dictionary) -> Dictionary:
	var r := MonsterSaves.read(a) if not a.has("hit") else {}
	var at := MonsterSaves.where(a) if r.size() else {}
	if str(at.get("kind", "")) != "one" or int(at.feet) < 0:
		return {}
	var d: Dictionary = a.dmg[0] if U.ag(a, "dmg").size() else {}
	var desc := str(a.get("desc", ""))
	var esc := RegEx.create_from_string("has the Grappled condition \\((escape DC \\d+)\\)").search(desc)
	var web := RegEx.create_from_string("until the web is destroyed[^)]*\\)").search(desc)
	var multi := " ".join(U.ag(st, "actions").filter(func(x): return str(x.get("name", "")) == "Multiattack").map(func(x): return str(x.desc)))
	return {"save": str(r.ab), "dc": int(r.dc), "dice": str(d.get("dice", "")), "type": str(d.get("type", "")), "half": r.half, "cond": U.ag(r, "conds") + (["Grappled"] if esc != null else []),
		"till": str(r.get("till", "")), "note": esc.get_string(1) if esc != null else (web.get_string() if web != null else ""), "size": str(r.get("size", "")), "feet": int(at.feet),
		"turn": "action" if not multi.contains(str(a.name)) else ("attack" if multi.contains("replace") else "turn"), "again": str(a.get("usage", ""))}
