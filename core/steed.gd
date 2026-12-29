# Find Steed (the user, 2026-12-11: "paladin spell. summon steed can put it's chosen token to either
# be a mount or to act in combat"; 2026-12-13: "the paladin in the group uses that spell"). My calls
# while the user was away: the cast asks its form (2014) or look (2024) and its type, puts its token
# beside you (core/table_net.gd summon_put, with its picture and hit points), and its card in Status
# rides it (you move together at its speed: a "mount" record in core/item_play.gd; the token follows
# yours, TableNet._steed_tick) or sends it in (its attack, to the DM's card), or dismisses it.
#   2014 (SRD 5.1): the form's own stat block (warhorse, pony, camel, elk, mastiff), its type
#     celestial, fey or fiend, Intelligence at least 6. Until dismissed or at 0 hit points.
#   2024 (SRD 5.2): the Otherworldly Steed (data/in_app.json "steed" block): AC 10 + the spell's
#     level, 5 + 10 x its level hit points, 60 ft (and fly 60 with a level 4+ slot), Otherworldly
#     Slam (your spell attack, 1d8 + the level, radiant / psychic / necrotic by its type), one bonus
#     action by type. Until 0 hit points or you die; cast again: a new one replaces it.
# Kept in state.steed: {id (its token), name, art, form, type, level, year, ac, hp_max, hp, speed,
# fly, attacks: [{name, hit, dice, type}], notes: [lines], mounted}.
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const InApp := preload("res://core/in_app.gd")
const Monsters := preload("res://core/monsters.gd")

static func _st(ch: Dictionary) -> Dictionary:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	return ch.state

static func of(ch: Dictionary) -> Dictionary:
	var s = _st(ch).get("steed")
	return s if s is Dictionary else {}

static func year_of(ch: Dictionary) -> String:
	return "2024" if Edition.of(ch) == "2024" else "2014"

# Its forms (2014) or looks (2024), and types, for the cast's questions.
static func choices(ch: Dictionary) -> Dictionary:
	var e := InApp.steed_of("Find Steed", year_of(ch))
	return {"forms": e.get("forms", e.get("looks", [])), "types": e.get("types", ["Celestial", "Fey", "Fiend"]), "e": e}

# The steed for a form or look, type and the spell's level: its numbers. spell_atk: your spell
# attack bonus (2024's slam).
static func make(ch: Dictionary, form: String, type: String, level: int, spell_atk: int) -> Dictionary:
	var y := year_of(ch)
	var e := InApp.steed_of("Find Steed", y)
	var nice := form.replace("-", " ").capitalize()
	var s := {"form": form, "type": type, "level": level, "year": y, "art": form, "mounted": false, "notes": []}
	if y == "2024":
		var b: Dictionary = e.get("block", {})
		s["name"] = "Otherworldly Steed (%s)" % nice
		s["ac"] = 10 + level
		s["hp_max"] = 5 + 10 * level
		s["speed"] = 60
		s["fly"] = 60 if level >= 4 else 0
		var slam: Dictionary = b.get("slam", {})
		s["attacks"] = [{"name": str(slam.get("name", "Otherworldly Slam")), "hit": spell_atk, "dice": "%s+%d" % [str(slam.get("dice", "1d8")), level],
			"type": str((slam.get("types", {}) as Dictionary).get(type, "radiant"))}]
		if str((b.get("bonus", {}) as Dictionary).get(type, "")) != "":
			s.notes.append("Bonus action, " + str(b.bonus[type]))
		if str(b.get("trait", "")) != "":
			s.notes.append(str(b.trait))
		s.notes.append("In a fight it shares your initiative; while you ride it, it's a controlled mount (Dash, Disengage or Dodge). If you're incapacitated it acts on its own, right after you.")
	else:
		var m: Dictionary = Monsters.stats(form, "2014")
		s["name"] = "%s (%s steed)" % [nice, type.to_lower()]
		s["ac"] = int(m.get("ac", 10))
		s["hp_max"] = int(m.get("hp", 10))
		var sp := RegEx.create_from_string("(\\d+) ft").search(str(m.get("speed", "40 ft.")))
		s["speed"] = int(sp.get_string(1)) if sp != null else 40
		s["fly"] = 0
		var atk := []
		for a in m.get("actions", []):
			if a is Dictionary and a.has("hit"):
				var d: Array = a.get("dmg", [])
				atk.append({"name": str(a.name), "hit": int(a.hit), "dice": str(d[0].dice) if d.size() else "1", "type": str(d[0].type) if d.size() else ""})
		s["attacks"] = atk
		for tr in m.get("traits", []):
			if tr is Dictionary:
				s.notes.append("%s: %s" % [str(tr.get("name", "")), str(tr.get("desc", ""))])
		s.notes.append("A %s instead of a beast, Intelligence 6, and it understands one language you speak. While you ride it, a spell you cast that targets only you can target it too." % type.to_lower())
	s["hp"] = int(s.hp_max)
	return s

static func start(ch: Dictionary, s: Dictionary, token_id: String) -> void:
	s["id"] = token_id
	_st(ch)["steed"] = s
	ride(ch, false)

# Gone: dismissed, at 0 hit points, or cast again. Its token's id ("" if none).
static func end(ch: Dictionary) -> String:
	var s := of(ch)
	ride(ch, false)
	_st(ch).erase("steed")
	return str(s.get("id", ""))

# Riding it or not: a "mount" record in play (core/item_play.gd) gives you its speed.
static func ride(ch: Dictionary, on: bool) -> void:
	var s := of(ch)
	var list: Array = U.ag(_st(ch), "itemsOn").filter(func(r): return not (r is Dictionary and str(r.get("kind", "")) == "mount"))
	if on and not s.is_empty():
		s["mounted"] = true
		var mods := [["set", "innate-speed-walking", int(s.get("speed", 40))]]
		if int(s.get("fly", 0)) > 0:
			mods.append(["set", "innate-speed-flying", int(s.fly)])
		list.append({"key": "mount", "kind": "mount", "name": "Riding %s" % str(s.get("name", "your steed")), "fam": "mount",
			"at": int(Time.get_unix_time_from_system()), "rounds": 0, "hours": 0.0,
			"e": {"mods": mods, "state": "riding", "text": "You ride your steed: you move at its speed (%d ft%s); it moves with you." % [int(s.get("speed", 40)),
				(", fly %d ft" % int(s.fly)) if int(s.get("fly", 0)) > 0 else ""]}})
	elif not s.is_empty():
		s["mounted"] = false
	_st(ch)["itemsOn"] = list

# The speeds while you ride: the steed's own, whatever yours is (your plate, load, potion or tiredness doesn't slow or
# quicken it). [] when you don't. 2014: "you can make any spell you cast that targets only you also target your steed", so
# your own Haste, Longstrider or Fly counts on it; 2024's Find Steed says nothing of the kind.
static func speeds(ch: Dictionary) -> Array:
	if not riding(ch):
		return []
	var s := of(ch)
	var walk := float(s.get("speed", 40))
	var fly := float(s.get("fly", 0))
	if load("res://core/edition.gd").of(ch) != "2024":
		var ItemPlay = load("res://core/item_play.gd")
		var twice := false
		for r in ItemPlay.records(ch):
			if str(r.get("kind", "")) != "spell" or str(r.get("from", "")) != "":
				continue
			for row in U.ag(ItemPlay.spell_fx(r), "mods"):
				match "%s %s" % [row[0], row[1]]:
					"bonus speed", "bonus speed-walking": walk += float(U.num(row[2]))
					"multiply speed-walking": twice = true
					"set innate-speed-flying": fly = maxf(fly, float(U.num(row[2])))
		if twice:
			walk *= 2.0
	return [{"type": "walk", "value": int(walk)}] + ([{"type": "fly", "value": int(fly)}] if fly > 0 else [])

# Riding now: its record is in play (a long rest, or End in Status, takes it off).
static func riding(ch: Dictionary) -> bool:
	return not of(ch).is_empty() and U.ag(_st(ch), "itemsOn").any(func(r): return r is Dictionary and str(r.get("kind", "")) == "mount")
