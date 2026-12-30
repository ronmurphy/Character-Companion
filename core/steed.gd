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

# Off it by a fall. A drop to 0 hit points (or a sleep) did it: marked, so taking that back (the DM's Undo, Relentless
# Endurance) puts you in the saddle again (core/play.gd undo_down, set_condition).
static func unseat(ch: Dictionary) -> void:
	var st := _st(ch)
	if "Prone" in U.ag(st, "downConds") or U.truthy(st.get("fell")):
		st["unseated"] = str(of(ch).get("id", ""))
	ride(ch, false)

static func reseat(ch: Dictionary) -> void:
	var id := str(_st(ch).get("unseated", ""))
	_st(ch).erase("unseated")
	if id != "" and str(of(ch).get("id", "")) == id:
		ride(ch, true)

# ---------- riding in a fight ("Mounted Combat": SRD 5.1 p. 99, SRD 5.2.1 p. 15; docs/srd-rulings.md, "Riding") ----------
# The turn's record (core/table_net.gd my_turn) keeps the steed's part by itself, so its feet and its action don't use up its
# rider's: tu.steed {moved, act: "" or one of ACTS}; tu.rode: got on or off this turn; tu.ride0 {on, sq}: as the turn began,
# for Reset. The rider's own stay where they were (tu.moved, tu.dash): getting on or off is paid from those.
const ACTS := ["Dash", "Disengage", "Dodge"]  # "it has only three action options", both years

static func part(tu: Dictionary) -> Dictionary:
	if not (tu.get("steed") is Dictionary):
		tu["steed"] = {"moved": 0, "act": ""}
	return tu.steed

static func act(tu: Dictionary) -> String:
	return str(U.dg(tu, "steed").get("act", ""))

static func moved(tu: Dictionary) -> int:
	return int(U.dg(tu, "steed").get("moved", 0))

# How far it may still go this turn, [left, of]: its own speed (kit: core/fight.gd turn_kit's, the steed's while you ride),
# twice with its Dash. Held or webbed, you hold it back with you.
static func left(tu: Dictionary, kit: Dictionary, ch: Dictionary) -> Array:
	if load("res://core/play.gd").speed_zero(ch) != "":
		return [0, 0]
	var speed := int(kit.get(str(tu.get("mode", "walk")), 0))
	if speed <= 0:
		speed = int(kit.get("walk", 40))
	var allowed := speed * (2 if act(tu) == "Dash" else 1)
	return [maxi(0, allowed - moved(tu)), allowed]

# The rider's own feet, on it or beside it: as the sheet has them without the ride.
static var _own := {}  # {key: the sheet's (core/fight.gd kit_key), kit}
static func own_kit(ch: Dictionary) -> Dictionary:
	var Fight = load("res://core/fight.gd")
	var afoot := ch
	if riding(ch):
		afoot = ch.duplicate()
		afoot["state"] = (ch.state as Dictionary).duplicate()
		afoot.state["itemsOn"] = U.ag(ch.state, "itemsOn").filter(func(r): return not (r is Dictionary and str(r.get("kind", "")) == "mount"))
	var key: String = Fight.kit_key(afoot)
	if str(_own.get("key", "-")) != key:
		_own = {"key": key, "kit": Fight.turn_kit(afoot, load("res://core/engine.gd").compute(afoot))}
	return _own.kit

# "Costs an amount of movement equal to half your speed" (2024: rounded down).
static func cost(ch: Dictionary) -> int:
	return int(own_kit(ch).get("walk", 30)) / 2

# What's left of the rider's own movement this turn.
static func own_left(tu: Dictionary, ch: Dictionary) -> int:
	if str(tu.get("aim", "")) != "" or load("res://core/play.gd").speed_zero(ch) != "":
		return 0
	return maxi(0, int(own_kit(ch).get("walk", 30)) * (1 + int(tu.get("dash", 0))) + int(tu.get("free_ft", 0)) + int(tu.get("free_more", 0)) - int(tu.get("moved", 0)))

# Why you can't get on (or off) it now, "" when you can. tu: your turn in the fight, {} on another's. gap: how many squares
# off it is (0 or 1 is beside it), -1 with no map.
static func why_not(ch: Dictionary, tu: Dictionary, on: bool, gap := -1) -> String:
	var Play = load("res://core/play.gd")
	if on and Play.has_condition(ch, "Prone"):
		return "You're Prone: stand up first."
	if tu.is_empty():
		return "In a fight, getting %s it is part of your move: do it on your turn." % ("on" if on else "off")
	if year_of(ch) != "2024" and tu.get("rode", false) == true:
		return "Once a turn, you can get on or off (2014). You did already."
	if on and gap > 1:
		return "Your steed is too far: get within 5 ft of it first."
	var zero: String = Play.speed_zero(ch)
	if zero != "":
		return "%s: your speed is 0, so you can't get %s." % [zero, "on" if on else "off"]
	var half := cost(ch)
	if own_left(tu, ch) < half:
		return "Getting %s takes %d ft of your own movement, and you have %d ft left." % ["on" if on else "off", half, own_left(tu, ch)]
	return ""

# On it or off it as part of your move. sq: where the steed stands now, [c, r] or [].
static func turn_ride(ch: Dictionary, tu: Dictionary, on: bool, sq := []) -> void:
	if not (tu.get("ride0") is Dictionary):
		tu["ride0"] = {"on": riding(ch), "sq": sq}
	tu.ride0.erase("was")
	tu["moved"] = int(tu.get("moved", 0)) + cost(ch)
	tu["rode"] = true
	tu["mode"] = "walk"
	tu.erase("up")
	ride(ch, on)

# Off it on your turn without paying for it (a fall, the DM's word): Reset leaves you off it, and the steed goes back to
# where the turn began too, if you were on it then. was: Reset's own, should that fall be taken back.
static func off_free(tu: Dictionary) -> void:
	if tu.is_empty():
		return
	var was: Dictionary = U.dg(tu, "ride0")
	tu["ride0"] = {"on": false, "sq": U.ag(tu, "from") if was.is_empty() or was.get("on") == true else U.ag(was, "sq"), "was": was}

# Reset: every foot back, and on or off it as the turn began. The square the steed goes back to, [] when it stays (its
# action stays used, as your own Dash does).
static func turn_reset(ch: Dictionary, tu: Dictionary) -> Array:
	if tu.get("steed") is Dictionary:
		tu.steed["moved"] = 0
	var was: Dictionary = U.dg(tu, "ride0")
	if was.has("was") and riding(ch):
		was = was.was  # (that fall was taken back)
	tu.erase("ride0")
	tu.erase("rode")
	if was.is_empty() or of(ch).is_empty():
		return []
	ride(ch, was.on == true)
	return U.ag(was, "sq") if was.on != true else []

# The turn's line in History.
static func turn_said(tu: Dictionary, ch: Dictionary) -> Array:
	var out := []
	if tu.get("rode", false) == true:
		out.append("got on the steed" if riding(ch) else "got off the steed")
	if act(tu) != "":
		out.append("the steed's " + act(tu))
	if moved(tu) > 0:
		out.append("rode %d ft" % moved(tu))
	return out

# Whether an attack of opportunity on this move is at the steed too, or only at it: "if the mount provokes an opportunity
# attack while you're on it, the attacker can target you or the mount" (2014). 2024 has no such line: whoever's "moved without
# using your movement" draws none, so it's the steed alone.
static func opp_who(ch: Dictionary) -> String:
	return "" if not riding(ch) else ("steed" if year_of(ch) == "2024" else "either")
