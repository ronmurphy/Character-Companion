# Weapon Mastery (SRD 5.2, "Mastery Properties"; the user's top 5, 2026-12-22: only the property's name
# showed). 2024's rules only, and only for a character with the Weapon Mastery feature, with the kinds
# of weapon they picked (a class table's number of them).
#   Cleave  a melee hit: one more attack with it at a second creature within 5 ft of the first and in
#           reach, its damage without the ability modifier (unless negative). Once a turn.
#   Graze   a miss still deals the ability modifier, of the weapon's type.
#   Nick    the Light property's extra attack is part of the Attack action, not a Bonus Action. Once a turn.
#   Push    a hit: up to 10 ft straight away, a Large or smaller creature.
#   Sap     a hit: disadvantage on its next attack roll before the start of your next turn.
#   Slow    a hit that deals damage: 10 ft less speed until the start of your next turn; never more than 10.
#   Topple  a hit: a CON save (DC 8 + the modifier + your proficiency bonus) or Prone.
#   Vex     a hit that deals damage: advantage on your next attack roll against it before the end of
#           your next turn.
# Who does what: the sheet sends the property with the attack (sent), the DM's device says whether it hit
# and does Graze, Push, Sap, Slow, Topple and Vex (ui/hit_card.gd _mast_apply); Sap, Slow and Vex are kept
# on the creature's fight entry (core/fight.gd mast_put). Cleave and Nick are more attacks, so they're the
# player's own (ui/sheet.gd _cleave_ask, ui/turn_ui.gd _nick_ready).
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const BeastHit := preload("res://core/beast_hit.gd")

const ALL := ["Cleave", "Graze", "Nick", "Push", "Sap", "Slow", "Topple", "Vex"]
# How many kinds of weapon, by class and its level (SRD 5.2's class tables). Two classes: each its own.
const COUNT := {"Barbarian": [[1, 2], [4, 3], [10, 4]], "Fighter": [[1, 3], [4, 4], [10, 5], [16, 6]],
	"Paladin": [[1, 2]], "Ranger": [[1, 2]], "Rogue": [[1, 2]]}
const RANGED := ["Blowgun", "Dart", "Hand Crossbow", "Heavy Crossbow", "Light Crossbow", "Longbow", "Musket", "Pistol", "Shortbow", "Sling"]
const SWAPS := ["Push", "Sap", "Slow"]  # a level 9 Fighter's Tactical Master, in place of the weapon's own
const MAY := ["Push", "Topple"]  # "you can": the player may leave it off
const NO_DAMAGE := ["Tumble", "Forceful", "Hamstring", "Stagger", "Sunder", "Oil", "Burn"]  # sent alone after a hit: a goliath's Hill's Tumble (core/gifts.gd), Brutal Strike's (core/class_play.gd BRUTAL), a flask of oil (core/gear_use.gd on_hit)
const KEPT := ["Sap", "Slow", "Vex", "Hamstring", "Stagger", "Sunder", "Stun", "Daze", "Addle", "NoReact", "Dazed", "Wither", "Oil", "NoHeal", "Grave", "Lit",  # on the creature's fight entry (core/fight.gd mast_put); NoHeal, Grave and Lit: OF_SPELL's; the six before Oil: core/after_hit.gd ("Daze" is Stunning Strike's half Speed, "Dazed" Cunning Strike's)
	"Guiding", "Outlined", "Baned", "Held"]  # a spell's (data/in_app.json save_cond "mark", "till"): Guiding Bolt, Faerie Fire, Bane, and a condition timed by the caster's turn
# What a cantrip's hit, or a failed save against it, leaves on the creature: [one of KEPT, when it ends (core/fight.gd mast_put's
# till)], and what the DM's card says of it. A device with an older build knows Sap and Slow, and leaves out the rest.
#   Vicious Mockery, both: "disadvantage on the next attack roll it makes before the end of its next turn".
#   Ray of Frost, both: "its speed is reduced by 10 feet until the start of your next turn".
#   Shocking Grasp: 2014 "can't take reactions", 2024 "can't make Opportunity Attacks", "until the start of its next turn".
#   Chill Touch: "can't regain hit points until the start of your next turn"; 2024: "until the end of" it. 2014, an undead:
#     "disadvantage on attack rolls against you until the end of your next turn" (Grave: ui/hit_card.gd _mast_apply).
#   Starry Wisp, 2024: "until the end of your next turn, it emits Dim Light in a 10-foot radius and can't benefit from the
#     Invisible condition".
const OF_SPELL := {
	"2014": {"Vicious Mockery": ["Sap", "own"], "Ray of Frost": ["Slow", "start"], "Shocking Grasp": ["NoReact", "its"], "Chill Touch": ["NoHeal", "start"]},
	"2024": {"Vicious Mockery": ["Sap", "own"], "Ray of Frost": ["Slow", "start"], "Shocking Grasp": ["Addle", "its"], "Chill Touch": ["NoHeal", "end"], "Starry Wisp": ["Lit", "end"],
		"Frost's Chill": ["Slow", "start"]}}  # (a goliath's, core/gifts.gd: ui/hit_card.gd calls it by its name)
const HAMSTRING_FT := 15
const FORCE_FT := 15
const SUNDER := 5
const PUSH_FT := 10
const SLOW_FT := 10
const WORDS := {
	"Cleave": "On a melee hit, attack a second creature within 5 ft of the first and in your reach. No ability modifier to that damage. Once a turn.",
	"Graze": "A miss still deals your ability modifier in damage.",
	"Nick": "The off-hand attack with it is part of your Attack action, so your bonus action stays free. Once a turn.",
	"Push": "A hit pushes a Large or smaller creature up to 10 ft straight away from you.",
	"Sap": "A creature you hit has disadvantage on its next attack roll before your next turn.",
	"Slow": "A hit that deals damage takes 10 ft off its speed until your next turn.",
	"Topple": "A creature you hit makes a CON save or falls prone.",
	"Vex": "After a hit that deals damage, your next attack on that creature has advantage, until the end of your next turn."}

static func has(ch: Dictionary) -> bool:
	return Edition.is_2024(ch) and Effects.has_feature(ch, "Weapon Mastery")

static func tactical(ch: Dictionary) -> bool:
	return has(ch) and Effects.has_feature(ch, "Tactical Master")

# How many kinds of weapon they may pick; 0 without the feature. A class of somebody's own, not in the
# table: two, as most have.
static func count(ch: Dictionary) -> int:
	if not has(ch):
		return 0
	var n := 0
	for c in U.ag(ch, "classes"):
		if not (c is Dictionary):
			continue
		var most := 0
		for row in COUNT.get(str(c.get("name", "")).get_slice(" (", 0).strip_edges().capitalize(), []):
			if int(U.num(c.get("level"))) >= int(row[0]):
				most = int(row[1])
		n += most
	return n if n > 0 else 2

# A Barbarian's are melee weapons only.
static func may_pick(ch: Dictionary, kind: String) -> bool:
	if not (kind in RANGED):
		return true
	var from := U.ag(ch, "classes").filter(func(c): return c is Dictionary and COUNT.has(str(c.get("name", "")).strip_edges().capitalize()))
	return from.is_empty() or from.any(func(c): return str(c.name).strip_edges().capitalize() != "Barbarian")

static func _state(ch: Dictionary) -> Dictionary:
	var st = ch.get("state")
	return st.mastery if st is Dictionary and st.get("mastery") is Dictionary else {}

static func _put(ch: Dictionary, key: String, v) -> void:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	if not (ch.state.get("mastery") is Dictionary):
		ch.state["mastery"] = {}
	ch.state.mastery[key] = v

static func kind_of(it: Dictionary) -> String:
	return load("res://core/srd_items.gd").mastery_kind(it.get("weapon", {}) if it.get("weapon") is Dictionary else {}, str(it.get("name", "")))

static func own(kind: String) -> String:
	return str(load("res://core/srd_items.gd").MASTERY.get(kind, ""))

# The kinds of weapon they carry, those in hand first.
static func carried(ch: Dictionary) -> Array:
	var out := []
	for held in [true, false]:
		for it in U.ag(ch, "items"):
			if it is Dictionary and it.get("weapon") is Dictionary and U.truthy(it.get("equipped")) == held:
				var k := kind_of(it)
				if k != "" and not (k in out):
					out.append(k)
	return out

# Whether the player picked them (else the app takes the first they carry).
static func picked(ch: Dictionary) -> bool:
	return _state(ch).get("kinds") is Array

# The kinds they've mastered: their picks, else the first ones they carry, so it works before anyone
# has looked at it, and never for more kinds than the rules give.
static func kinds(ch: Dictionary) -> Array:
	var n := count(ch)
	var from: Array = _state(ch).kinds if picked(ch) else carried(ch)
	var out := []
	for k in from:
		if out.size() < n and own(str(k)) != "" and may_pick(ch, str(k)) and not (str(k) in out):
			out.append(str(k))
	return out

static func set_kinds(ch: Dictionary, list: Array) -> void:
	_put(ch, "kinds", list.duplicate())

# Tactical Master's pick for a kind of weapon, "" for its own.
static func swap_of(ch: Dictionary, kind: String) -> String:
	var m = _state(ch).get("as")
	var p := str(m.get(kind, "")) if m is Dictionary else ""
	return p if p in SWAPS and tactical(ch) else ""

static func set_swap(ch: Dictionary, kind: String, p: String) -> void:
	var m: Dictionary = _state(ch).get("as") if _state(ch).get("as") is Dictionary else {}
	if p in SWAPS and p != own(kind):
		m[kind] = p
	else:
		m.erase(kind)
	_put(ch, "as", m)

# Push and Topple are the player's choice: left off here, a hit doesn't do them.
static func is_off(ch: Dictionary, p: String) -> bool:
	var l = _state(ch).get("off")
	return p in MAY and l is Array and p in l

static func set_off(ch: Dictionary, p: String, off: bool) -> void:
	var l: Array = (_state(ch).get("off") as Array).filter(func(x): return x != p) if _state(ch).get("off") is Array else []
	if off and p in MAY:
		l.append(p)
	_put(ch, "off", l)

# A weapon's mastery for its attack line (core/engine.gd): {p, kind, on}; {} when the character has no
# Weapon Mastery or the weapon has no property. on: it's one of their kinds, and they're proficient.
static func of_weapon(ch: Dictionary, it: Dictionary, prof: bool, mine: Array) -> Dictionary:
	var k := kind_of(it)
	if k == "" or not has(ch):
		return {}
	var sw := swap_of(ch, k)
	return {"p": sw if sw != "" else own(k), "kind": k, "on": prof and k in mine}

# What goes to the DM's device with an attack: {p, mod, dc}, {} for none (Cleave and Nick are attacks of
# their own; Push or Topple left off).
static func sent(ch: Dictionary, a: Dictionary) -> Dictionary:
	if a.has("beast"):  # Wild Shape: what its bite does (a wolf's: Prone)
		return BeastHit.sent(ch, a)
	if str(a.get("kind", "")) == "spell":
		return of_spell(str(a.get("name", "")), "2024" if Edition.is_2024(ch) else "2014")
	var p := str(a.get("mastery", ""))
	if p == "" or p in ["Cleave", "Nick"] or is_off(ch, p):
		return {}
	return {"p": p, "mod": int(a.get("mastMod", 0)), "dc": int(a.get("mastDc", 10))}

# A cantrip's own (OF_SPELL): {p, till, spell}, {} for none. The DM's device looks it up again by its name and year.
static func of_spell(name: String, year: String) -> Dictionary:
	var x: Array = OF_SPELL.get(year, {}).get(name, [])
	return {"p": x[0], "till": x[1], "spell": name, "ed": year} if x.size() else {}

# The same from a message: only what it may be. push: Repelling Blast's, beside what the cantrip leaves (Chill Touch).
static func clean(m) -> Dictionary:
	if m is Dictionary and str(m.get("p", "")) == "Beast":
		return BeastHit.clean(m)
	if m is Dictionary and m.has("spell"):
		var own_ := of_spell(str(m.spell), str(m.get("ed", "")))
		return own_.merged({"push": {"p": "Push", "mod": 0, "dc": 10}}) if own_.size() and m.get("push", false) == true else own_
	if not (m is Dictionary) or not (str(m.get("p", "")) in ["Graze", "Push", "Sap", "Slow", "Topple", "Vex"] + NO_DAMAGE):
		return {}
	return {"p": str(m.p), "mod": clampi(int(U.num(m.get("mod"))), -5, 10), "dc": clampi(int(U.num(m.get("dc"))), 1, 30)}.merged({"any": true} if m.get("any", false) == true else {}).merged({"ed": "2024" if str(m.get("ed", "")) == "2024" else "2014"} if str(m.p) == "Burn" else {})

# Graze's damage on a miss, 0 for none.
static func graze(m: Dictionary) -> int:
	return maxi(0, int(m.get("mod", 0))) if str(m.get("p", "")) == "Graze" else 0

# Under the roll, before anyone knows whether it hit.
static func if_line(ch: Dictionary, a: Dictionary) -> String:
	if a.has("beast"):
		return BeastHit.words(ch, a)
	var p := str(a.get("mastery", ""))
	if p == "" or is_off(ch, p):
		return ""
	match p:
		"Graze": return "Graze: %d damage if it misses" % int(a.get("mastMod", 0)) if int(a.get("mastMod", 0)) > 0 else ""
		"Push": return "Push: a hit pushes it up to 10 ft"
		"Sap": return "Sap: a hit gives it disadvantage on its next attack"
		"Slow": return "Slow: a hit takes 10 ft off its speed"
		"Topple": return "Topple: a hit makes it save (CON, DC %d) or fall prone" % int(a.get("mastDc", 10))
		"Vex": return "Vex: a hit gives you advantage on your next attack on it"
	return ""
