# "If this is on, then that changes" (the user, 2026-12-07: "we need an if.. then.. for things like
# a Barbarian's rage and other classes or racial abilities that will affect things").
# Two kinds:
# - toggles the player switches on in Status (Rage, Reckless Attack): while on, they change
#   resistances, advantage and damage everywhere the app works those out (core/engine.gd defenses
#   and weapon damage, play.gd d20_effects, table_net.gd take_hit);
# - passives that fire by themselves when their "if" happens (Relentless Endurance at 0 HP).
# Each is found on the sheet by its feature's name, so only characters who have it see it.
# Stored in state.effects (names on) and state.effectsUsed (passives used, until a long rest).
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")

# key: the feature's name on the sheet. Fields (all optional):
#   resist: damage types halved · adv: [[kind, ability]] (kind "attack", "check", "save")
#   melee_bonus: "rage" (by barbarian level) · uses: the tracker spent when it's switched on
#   ends_conc: switching it on ends concentration · against: what attacks against you get
#   rounds: how long it lasts in a fight (prune; Rage has its own clock, below)
#   text: one line for the Status sheet · icon: the chip's glyph
const ALL_BUT_FORCE := ["Acid", "Bludgeoning", "Cold", "Fire", "Lightning", "Necrotic", "Piercing", "Poison", "Psychic", "Radiant", "Slashing", "Thunder"]
const TOGGLES := {
	"Rage": {"resist": ["Bludgeoning", "Piercing", "Slashing"], "adv": [["check", "str"], ["save", "str"]], "melee_bonus": "rage", "uses": "Rage", "ends_conc": true, "icon": "rage",
		"text": "Resistance to bludgeoning, piercing and slashing damage; advantage on Strength checks and saves; +%d damage with Strength melee attacks. No spells or concentration. Lasts 1 minute."},
	"Reckless Attack": {"adv": [["attack", "str"]], "icon": "effect", "against": "advantage",
		"text": "Advantage on Strength melee attacks this turn; attacks against you have advantage until your next turn."},
	# 2024's Sorcerer (SRD 5.2): the DC and the advantage are core/engine.gd's (sorcerer_spell).
	"Innate Sorcery": {"uses": "Innate Sorcery", "rounds": 10, "icon": "effect",
		"text": "Your Sorcerer spells: +1 to their save DC, and advantage on their attack rolls. Lasts 1 minute: in a fight the app ends it after 10 rounds; outside one, switch it off yourself."},
	# A 2024 goliath's and dragonborn's, from character level 5 (SRD 5.2): the speeds are core/engine.gd's.
	"Large Form": {"uses": "Large Form", "adv": [["check", "str"]], "rounds": 100, "icon": "effect",
		"text": "You're Large: advantage on Strength checks, and 10 ft more speed. Lasts 10 minutes: in a fight the app ends it after 100 rounds; outside one, switch it off yourself."},
	"Draconic Flight": {"uses": "Draconic Flight", "rounds": 100, "icon": "effect",
		"text": "Spectral wings: a fly speed equal to your speed. Lasts 10 minutes, or until you're Incapacitated: in a fight the app ends it after 100 rounds; outside one, switch it off yourself."},
	# A draconic sorcerer's (14, both years). 2014: no uses, until dismissed ("a flying speed equal to your current
	# speed"); 2024: an hour, once a long rest, or 3 Sorcery Points for another.
	"Dragon Wings": {"uses": "Dragon Wings", "rounds": 600, "icon": "effect",
		"text": "Wings from your back, and a fly speed: 60 ft for an hour (2024), or your own speed until you put them away (2014, not in armour that isn't made for them)."},
	# A monk's (18): 2024's at the start of the turn, no action, 3 points; 2014's an action, 4 points, Invisible too.
	"Superior Defense": {"points": 3, "rounds": 10, "icon": "effect", "resist": ALL_BUT_FORCE,
		"text": "Resistance to all damage but force. 3 Focus Points, at the start of your turn. Lasts 1 minute, or until you're Incapacitated: in a fight the app ends it after 10 rounds; outside one, switch it off yourself."},
	"Empty Body": {"points": 4, "rounds": 10, "icon": "effect", "cond": "Invisible", "resist": ALL_BUT_FORCE,
		"text": "Invisible, and resistance to all damage but force. 4 ki points. Lasts 1 minute: in a fight the app ends it after 10 rounds; outside one, switch it off yourself."},
	# A 2014 draconic sorcerer's (6): "when you cast a spell that deals damage of the type associated with your draconic
	# ancestry", 1 sorcery point for "resistance to that damage type for 1 hour". (2024's resists it always.)
	"Elemental Affinity": {"sorcery": 1, "rounds": 600, "icon": "effect",
		"text": "Resistance to %s damage for an hour. 1 sorcery point, as you cast a spell that deals it: in a fight the app ends it after 600 rounds; outside one, switch it off yourself."},
	# A Devotion paladin's (20): its damage is core/table_net.gd's (_nimbus_turn).
	"Holy Nimbus": {"uses": "Holy Nimbus", "rounds": 100, "rounds14": 10, "icon": "effect",
		"text": "An enemy that starts its turn in your light takes radiant damage: the app sends it to the DM. Lasts 10 minutes (2024) or 1 minute (2014): in a fight the app ends it; outside one, switch it off yourself."},
}
# Passives: if … then … by themselves. once: "long" (once per long rest).
const PASSIVES := {
	"Relentless Endurance": {"if": "zero_hp", "then": "one_hp", "once": "long", "text": "Reduced to 0 HP but not killed outright: you drop to 1 HP instead (once per long rest)."},
}

static func _state(ch: Dictionary) -> Dictionary:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	return ch.state

static func has_feature(ch: Dictionary, name: String) -> bool:
	for f in U.ag(ch, "features"):
		if str(f.get("name", "")) == name:
			return true
	for r in U.ag(ch, "resources"):
		if str(r.get("name", "")) == name:
			return true
	return false

# What keeps this character from being surprised, by its own words ("you can't be surprised"): a
# feature (a feat of theirs), an item at work (worn, and attuned when it has to be; the Ioun Stone's
# words list every kind, so only Awareness), or Foresight on them (SRD 5.1). "": nothing does.
static func no_surprise(ch: Dictionary) -> String:
	if ch.is_empty() or load("res://core/play.gd").cant_act(ch) != "":
		return ""  # asleep or out: they can be
	var rx := RegEx.create_from_string("(?i)can(?:'|no)t be surprised")
	var says := func(x) -> bool:
		return x is Dictionary and rx.search(str(x.get("description", x.get("text", ""))).replace("’", "'").replace("&rsquo;", "'").replace("&#39;", "'")) != null
	for f in U.ag(ch, "features"):
		if says.call(f):
			return str(f.get("name", ""))
	for it in [] if load("res://core/item_rules.gd").merged(ch) else U.ag(ch, "items"):
		var nm := str(it.get("name", "")) if it is Dictionary else ""
		if nm == "" or not U.truthy(it.get("equipped")) or (U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned"))):
			continue
		if ("Awareness" in nm and not Edition.is_2024(ch)) if nm.begins_with("Ioun Stone") else says.call(it):  # (2024's gives advantage: ItemRules.WORN)
			return nm
	for r in load("res://core/item_play.gd").records(ch):
		if str(r.get("name", "")) == "Foresight" and not Edition.is_2024(ch):
			return "Foresight"
	return ""

# Aura of Protection (a Paladin's, level 6; SRD 5.1 and 5.2): [the bonus to saves, feet] it gives
# the allies near it, or [] when there's none or it's off (2014: "you must be conscious"; 2024: off
# while Incapacitated). The bonus is the CHA modifier, at least +1; 30 ft from level 18 (2014's Aura
# Improvements, 2024's Aura Expansion). The paladin's own is on their sheet (D&D Beyond's modifier, a
# PDF's from core/import_pdf.gd); the table gives it to the others (core/table_net.gd _aura_check).
# Duet's night list, 2026-12-19: nobody got it.
const AURA_NO := {"Aura of Courage": "Frightened", "Aura of Devotion": "Charmed"}
static func aura_of(ch: Dictionary) -> Array:
	if not has_feature(ch, "Aura of Protection"):
		return []
	var P = load("res://core/play.gd")
	if str(P.death_state(ch)) != "":
		return []  # down, stable or dead: unconscious
	if aura_off(ch):
		return []
	var cha :=int(load("res://core/engine.gd").compute(ch).abilities.cha.mod)
	var far := has_feature(ch, "Aura Improvements") or has_feature(ch, "Aura improvements") or has_feature(ch, "Aura Expansion")
	# (And what it keeps off its allies: Aura of Courage, Aura of Devotion. The same feet in both years.)
	var no := []
	for w in AURA_NO:
		if has_feature(ch, w):
			no.append(AURA_NO[w])
	var smite := str(_state(ch).get("smiteAura", "")) != ""  # Half Cover in it too (core/class_play.gd smite_aura)
	return [maxi(1, cha), 30 if far else 10] + ([no] if no.size() or smite else []) + ([true] if smite else [])

# Holy Nimbus on (a Devotion paladin's, 20): [the radiant damage, feet], [] when it isn't. SRD 5.1: "Whenever an
# enemy creature starts its turn in the bright light, the creature takes 10 radiant damage", 30 ft; SRD 5.2: in the
# Aura of Protection, "equal to your Charisma modifier plus your Proficiency Bonus".
static func nimbus(ch: Dictionary) -> Array:
	if not is_on(ch, "Holy Nimbus"):
		return []
	if not Edition.is_2024(ch):
		return [10, 30]
	var au := aura_of(ch)
	var c: Dictionary = load("res://core/engine.gd").compute(ch) if au.size() else {}
	return [maxi(0, int(c.abilities.cha.mod) + int(c.profBonus)), int(au[1])] if au.size() else []

# The paladin's conditions turn the aura off, theirs too (core/engine.gd active_modifiers): 2014
# Unconscious (0 HP sets it: core/play.gd _go_down), 2024 Incapacitated or a condition with it. By the
# conditions alone, so the engine can ask it without computing the hit points.
static func aura_off(ch: Dictionary) -> bool:
	var P = load("res://core/play.gd")
	# (Unconscious by name: with Paralyzed or Stunned beside it, cant_act names that one. Duet, 2026-12-23.)
	return P.cant_act(ch) != "" if Edition.is_2024(ch) else "Unconscious" in P.conditions(ch)

# The toggles this character has (their names), for the Status menu.
const AFFINITY := "Elemental Affinity"
static func toggles(ch: Dictionary) -> Array:
	return TOGGLES.keys().filter(func(n): return has_feature(ch, n) and (n != AFFINITY or _affinity(ch) != ""))

# What a 2014 draconic sorcerer's Elemental Affinity resists for a point, "" for anyone else, and 2024's.
static func _affinity(ch: Dictionary) -> String:
	return "" if Edition.is_2024(ch) else load("res://core/class_play.gd").affinity(ch)

static func active(ch: Dictionary) -> Array:
	return U.ag(_state(ch), "effects").map(func(x): return str(x))

# The heavy armour this character wears (its name), or "". Rage gives none of its benefits in it
# (2014: "if you aren't wearing heavy armor"; 2024: you can't start one in it, and putting it on ends
# it). Duet's night list, 2026-12-18: the resistance, damage and advantage counted in plate.
static func heavy_armor(ch: Dictionary) -> String:
	for it in [] if load("res://core/item_rules.gd").merged(ch) else U.ag(ch, "items"):
		if U.truthy(it.get("equipped")) and it.get("armor") is Dictionary and str(it.armor.get("type", "")) == "heavy":
			return str(it.get("name", "heavy armour"))
	return ""

# What's on and working: active(), less a Rage in heavy armour.
static func _working(ch: Dictionary) -> Array:
	var on := active(ch)
	return on.filter(func(n): return n != "Rage") if "Rage" in on and heavy_armor(ch) != "" else on

static func is_on(ch: Dictionary, name: String) -> bool:
	return name in active(ch)

# Switch one on or off. Returns what the player should hear ("" if nothing): no uses left, the
# concentration it ended. fight_id, round: the fight it's switched on in ("" none), for one that lasts
# some rounds (prune).
static func set_on(ch: Dictionary, name: String, on: bool, fight_id := "", round := -1) -> String:
	var list := active(ch).filter(func(x): return x != name)
	var said := ""
	var turned: bool = name == "Rage" and on != is_on(ch, "Rage")
	if turned:
		_state(ch).erase("rageClock")  # a new Rage's clock starts with it (rage_turn_start)
	if on:
		var e: Dictionary = TOGGLES.get(name, {})
		var heavy := heavy_armor(ch) if name == "Rage" else ""
		if heavy != "" and Edition.is_2024(ch):
			return "No rage in heavy armour: take off your %s first (Gear)." % heavy
		if heavy != "":
			said = "In your %s (heavy armour), Rage gives none of its benefits." % heavy
		if e.has("points") and not is_on(ch, name):  # a monk's focus or ki points
			var ki := ki_of(ch)
			var left := int(ki.get("max", 0)) - int(ki.get("used", 0))
			if left < int(e.points):
				return "No: it takes %d points, and you have %d." % [int(e.points), maxi(0, left)]
			load("res://core/play.gd").set_used(ch, str(ki.key), int(ki.used) + int(e.points))
		if e.has("sorcery") and not is_on(ch, name):
			var sp: Dictionary = load("res://core/bonus.gd").sorcery(ch)
			if int(sp.get("max", 0)) - int(sp.get("used", 0)) < int(e.sorcery):
				return "No sorcery point left for it."
			load("res://core/play.gd").set_used(ch, str(sp.key), int(sp.used) + int(e.sorcery))
		if e.has("uses") and not (name == "Rage" and endless_rage(ch)):
			for r in U.ag(ch, "resources"):
				if str(r.get("name", "")) == str(e.uses) and U.num(r.get("max")) > 0:
					if int(U.num(r.get("used"))) >= int(U.num(r.max)):
						var pts := points_for(ch, name)
						if int(pts.get("max", 0)) - int(pts.get("used", 0)) >= int(POINTS.get(name, 99)):
							load("res://core/play.gd").set_used(ch, str(pts.key), int(pts.used) + int(POINTS[name]))
							said = "It took %s: none of its uses were left." % points_word(name)
							break
						return "No %s left: a long rest brings them back." % str(e.uses).to_lower()
					r["used"] = int(U.num(r.get("used"))) + 1
		if e.get("ends_conc", false) and str(U.orv(_state(ch).get("concentration"), "")) != "":
			said = ((said + " ") if said != "" else "") + "%s ends: you can't concentrate while raging." % _state(ch).concentration
			load("res://core/play.gd").end_concentration(ch)  # a held bead goes off, its marks and all
		list.append(name)
	if TOGGLES.get(name, {}).has("cond") and on != is_on(ch, name):
		load("res://core/play.gd").set_condition(ch, str(TOGGLES[name].cond), on)
	_state(ch)["effects"] = list
	if TOGGLES.get(name, {}).has("rounds"):
		var at: Dictionary = _state(ch).get("fxAt") if _state(ch).get("fxAt") is Dictionary else {}
		at.erase(name)
		if on:
			at[name] = {"fight": fight_id, "round": maxi(0, round)}
		_state(ch)["fxAt"] = at
	if turned:
		var mind: String = load("res://core/play.gd").rage_mind(ch, on)
		if mind != "":
			said = ((said + " ") if said != "" else "") + mind
	return said

# A monk's Focus or Ki Points: their tracker, {} without one.
static func ki_of(ch: Dictionary) -> Dictionary:
	var P = load("res://core/play.gd")
	for tr in P.trackers(ch):
		if P._is_ki(str(tr.name)):
			return tr
	return {}

# A 2014 barbarian 20: "Unlimited" rages (SRD 5.1's table; 2024 has 6 at 20, SRD 5.2).
static func endless_rage(ch: Dictionary) -> bool:
	return class_level(ch, "Barbarian") >= 20 and not Edition.is_2024(ch)

# Persistent Rage (Barbarian 15): "your rage is so fierce that it ends early only if you fall unconscious or if
# you choose to end it" (SRD 5.1); "your Rage now lasts for 10 minutes without you needing to do anything to
# extend it from round to round. Your Rage ends early if you have the Unconscious condition (not just the
# Incapacitated condition)" (SRD 5.2).
static func persistent(ch: Dictionary) -> bool:
	return has_feature(ch, "Persistent Rage")

# Sorcery Incarnate (SRD 5.2, Sorcerer 7): "If you have no uses of Innate Sorcery left, you can use it if
# you spend 2 Sorcery Points". The Sorcery Points tracker, {} for one who can't.
const INCARNATE_COST := 2
static func incarnate(ch: Dictionary) -> Dictionary:
	if not Edition.is_2024(ch) or not (class_level(ch, "Sorcerer") >= 7 or has_feature(ch, "Sorcery Incarnate")):
		return {}
	return load("res://core/bonus.gd").sorcery(ch)

# What sorcery points pay for once no use is left: Innate Sorcery (above) and 2024's Dragon Wings ("unless you spend 3
# Sorcery Points (no action required) to restore your use of it"). The points' tracker, {} for one who can't.
# 2024's Holy Nimbus: "You can also restore your use of it by expending a level 5 spell slot": that level's slots.
const POINTS := {"Innate Sorcery": INCARNATE_COST, "Dragon Wings": 3, "Holy Nimbus": 1}
static func points_word(name: String) -> String:
	return "a level 5 spell slot" if name == "Holy Nimbus" else "%d sorcery points" % int(POINTS[name])

static func points_for(ch: Dictionary, name: String) -> Dictionary:
	if name == "Holy Nimbus":
		var five: Array = load("res://core/play.gd").std_slots(ch).filter(func(s): return int(s.level) == 5) if Edition.is_2024(ch) else []
		return {"key": "slot:5", "max": int(five[0].max), "used": int(five[0].used)} if five.size() else {}
	if name == "Dragon Wings":
		return load("res://core/bonus.gd").sorcery(ch) if Edition.is_2024(ch) else {}
	return incarnate(ch) if name == "Innate Sorcery" else {}

# What lasted its rounds and is over now (Innate Sorcery's minute): off, their names returned. One
# switched on before the fight joins it, its rounds counted from now; one from a fight that's gone
# is over. my_turn: at the start of this player's turn, when its last round is up; else a round later,
# for a device that missed it. Outside a fight nothing ends by itself (a table that keeps no fight in
# the app takes far longer than a minute over ten rounds).
static func prune(ch: Dictionary, fight_id: String, round: int, my_turn := false) -> Array:
	var at = _state(ch).get("fxAt")
	if not (at is Dictionary) or fight_id == "" or round < 0:
		return []
	var gone := []
	for n in at.keys():
		var c = at[n]
		if not (c is Dictionary) or not is_on(ch, n):
			at.erase(n)
			continue
		if n == "Dragon Wings" and not Edition.is_2024(ch):
			continue  # 2014's last until dismissed
		if str(c.get("fight", "")) == "":
			at[n] = {"fight": fight_id, "round": round}
			continue
		var tg: Dictionary = TOGGLES.get(n, {})
		var lasts := int(tg.get("rounds14" if not Edition.is_2024(ch) and tg.has("rounds14") else "rounds", 0)) + (0 if my_turn else 1)
		if str(c.fight) != fight_id and lasts > 11:
			at[n] = {"fight": fight_id, "round": round}  # 10 minutes outlast a fight: into this one with it (core/clock.gd ends it)
			continue
		if str(c.fight) != fight_id or round - int(U.num(c.get("round"))) >= lasts:
			gone.append(n)
	for n in gone:
		set_on(ch, n, false)
	return gone

# A Sorcerer spell, for Innate Sorcery: one from the class, or from a feature of the class or its
# subclass (SRD 5.2: always prepared ones "otherwise count as Sorcerer spells for you"); not a feat's,
# a species' or an item's. One with no source written: a Sorcerer's with no other casting class.
static func sorcerer_spell(ch: Dictionary, sp: Dictionary) -> bool:
	var src := str(sp.get("source", "")) if sp.get("source") != null else ""
	if sp.get("item") is Dictionary or src == "item":
		return false
	var casters := []
	var sub := ""
	for c in U.ag(ch, "classes"):
		if str(c.get("name", "")) == "Sorcerer":
			sub = str(c.get("subclass", "")) if c.get("subclass") != null else ""
		if c.get("spellcasting") is Dictionary:
			casters.append(str(c.get("name", "")))
	if src == "":
		return casters == ["Sorcerer"]
	if src == "Sorcerer" or (sub != "" and src == sub):
		return true
	for f in U.ag(ch, "features"):
		if str(f.get("name", "")) == src and str(f.get("kind", "")) in ["class", "option"]:
			var from := str(f.get("source", ""))
			if from.begins_with("Sorcerer") or (sub != "" and from.begins_with(sub)):
				return true
	return false

# Why this character can't cast a spell now, or "": raging (both years: "you can't cast them or
# concentrate on them while raging", 2014; "you can't cast spells", 2024). Duet's night list,
# 2026-12-18: Rage only ended the concentration running when it started. Or in a beast's shape
# (Wild Shape, both years: "You can't cast spells"; one cast before goes on), but for Druid 18's Beast
# Spells (_beast_spell). A review, 2026-12-22: a druid in a shape could cast anything.
# spell: the spell's name on the sheet; "" asks about spells at all.
# Or inside a Silence, for a spell with words to speak. It's asked here since every way a spell starts comes by: the Spells
# tab, the Attacks list, a reaction, a smite, an item (Duet's list, 2026-12-30, #1: three of them hadn't asked). sp: the
# spell itself, when it isn't simply the sheet's by that name (an item's). wordless: no words now (Subtle Spell, a readied one let go).
static func no_casting(ch: Dictionary, spell := "", sp := {}, wordless := false) -> String:
	if is_on(ch, "Rage"):
		return "You can't cast spells while raging."
	var Items = load("res://core/item_play.gd")
	if Items.cloud(ch):
		return Items.CLOUD_WHY
	if spell != "" and not wordless and _in_silence(ch, spell, sp):
		return "You're inside a Silence, and this spell has words to speak. Step out of it first."
	var st = ch.get("state")
	if not (st is Dictionary and st.get("shape") is Dictionary and not (st.shape as Dictionary).is_empty()):
		return ""
	if not has_feature(ch, "Beast Spells"):
		return "You can't cast spells in a beast's shape (Wild Shape)."
	return _beast_spell(ch, spell)

static func _on_sheet(ch: Dictionary, spell: String) -> Dictionary:
	for s in U.ag(ch, "spells"):
		if s is Dictionary and str(s.get("name", "")) == spell:
			return s
	return {}

# "Casting a spell that includes a verbal component is impossible there" (both years). A 2014 scroll casts its spell "without
# having to provide any of the spell's components"; 2024's needs the words (the owner's ruling, 2026-12-30).
static func _in_silence(ch: Dictionary, spell: String, sp: Dictionary) -> bool:
	if not U.dg(ch, "state").get("hushed", false):
		return false
	var one := sp if not sp.is_empty() else _on_sheet(ch, spell)
	var Materials = load("res://core/materials.gd")
	if Materials.subtle != "" and Materials.subtle == Materials.key(one):
		return false
	if U.dg(one, "item").get("scroll", false) == true and not Edition.is_2024(ch):
		return false
	return load("res://core/hide.gd").voiced(one, ch)

# Beast Spells in a beast's shape, by the spell's components on the sheet. 2014: "many of your druid
# spells", but "you aren't able to provide material components" (Archdruid at 20 ignores those "that
# lack a cost and aren't consumed"). 2024: any spell "except for any spell that has a Material
# component with a cost specified or that consumes its Material component". A spell not on the
# sheet (or none named): allowed, the app can't tell.
static func _beast_spell(ch: Dictionary, spell: String) -> String:
	var sp := _on_sheet(ch, spell)
	if sp.is_empty():
		return ""
	var y24 := Edition.is_2024(ch)
	if not y24 and not (str(sp.get("source", "")) in ["", "Druid"]):
		return "In a beast's shape, Beast Spells lets you cast only your druid spells."
	var comps := str(sp.get("components", ""))
	if not comps.get_slice("(", 0).contains("M"):
		return ""
	var what := comps.get_slice("(", 1).to_lower() if comps.contains("(") else ""
	var costly := what.contains("consume") or RegEx.create_from_string("\\d\\+?\\s*(gp|sp|cp|ep|pp)\\b").search(what) != null
	if costly or not (y24 or has_feature(ch, "Archdruid")):
		return "In a beast's shape you can't provide %s's material component." % spell
	return ""

# ---------- Rage's own clock (Duet's night list, 2026-12-20: it never ended mid-fight) ----------
# 2014 (SRD 5.1): it lasts 1 minute (10 rounds), and ends early "if your turn ends and you haven't
# attacked a hostile creature since your last turn or taken damage since then".
# 2024 (SRD 5.2): it lasts "until the end of your next turn"; on that turn an attack roll against an
# enemy, forcing an enemy to make a saving throw (a Grapple or Shove) or a bonus action extends it to
# the end of the next one; 10 minutes (100 rounds) at most. Taking damage doesn't keep it going.
# Kept on state: rageKept (what kept it since your last turn ended: "attack", "hurt", "bonus"),
# rageClock {fight, round it started in, start: the turn it was on at the start of, open: the turn
# under way}, rageLast {key, kept, clock, off} (the turn that just ended, for the banner's Undo and
# the DM's Undo of a Next). The table calls rage_turn_start and
# rage_turn_end as this player's turns come and go (core/table_net.gd _rage_turns).
const RAGE_ROUNDS := {"2014": 10, "2024": 100}

# Something that keeps a Rage going happened: why "attack" (an attack roll, a Grapple or Shove),
# "hurt" (damage taken), "bonus" (2024's bonus action to extend it). on_turn: on this player's own
# turn (2024 counts only those). Kept even before the Rage starts (2014: "since your last turn").
static func rage_kept(ch: Dictionary, why: String, on_turn: bool) -> void:
	if not has_feature(ch, "Rage"):
		return
	if Edition.is_2024(ch):
		if not on_turn or why == "hurt" or (why == "bonus" and not is_on(ch, "Rage")):
			return
	elif why == "bonus":
		return
	if str(_state(ch).get("rageKept", "")) == "":
		_state(ch)["rageKept"] = why

static func _rage_clock(ch: Dictionary, fight_id: String, round: int) -> Dictionary:
	var c = _state(ch).get("rageClock")
	if not (c is Dictionary) or str(c.get("fight", "")) != fight_id:
		c = {"fight": fight_id, "round": round}
	return c

# This player's turn starts (key: the turn's, core/table_net.gd _turn_key). Returns what to tell
# them ("" nothing): the minute (2014) or 10 minutes (2024) are up, or the last turn's end, missed
# while the app was closed, ended it. The same turn back (the DM's Undo of a Next): what it was.
static func rage_turn_start(ch: Dictionary, key: String, fight_id: String, round: int) -> String:
	var st := _state(ch)
	var last = st.get("rageLast")
	st.erase("rageLast")
	if last is Dictionary and str(last.get("key", "")) == key:
		# The same turn again: what kept the Rage, and the Rage the Next ended, back.
		if str(last.get("kept", "")) != "":
			st["rageKept"] = str(last.kept)
		if last.get("clock") is Dictionary:
			var c1: Dictionary = (last.clock as Dictionary).duplicate()
			if last.get("off", false):
				rage_back(ch, c1)
			c1["open"] = key
			st["rageClock"] = c1
		return ""
	var said := ""
	var c0 = st.get("rageClock")
	if c0 is Dictionary and str(c0.get("open", "")) not in ["", key]:
		said = rage_turn_end(ch, str(c0.open))  # the last turn's end went by unseen (the app was closed)
	if not is_on(ch, "Rage"):
		st.erase("rageClock")
		return said
	var c := _rage_clock(ch, fight_id, round)
	var y := "2024" if Edition.is_2024(ch) else "2014"
	if round - int(c.round) >= int(RAGE_ROUNDS[y]):
		set_on(ch, "Rage", false)
		st.erase("rageClock")
		st.erase("rageKept")
		return "Your Rage ends: its %s is up." % ("10 minutes" if y == "2024" else "minute")
	c["start"] = key
	c["open"] = key
	st["rageClock"] = c
	return ""

# This player's turn ends. Returns what to tell them ("" nothing): the Rage ended, nothing kept it.
static func rage_turn_end(ch: Dictionary, key: String) -> String:
	var st := _state(ch)
	var kept := str(st.get("rageKept", ""))
	st.erase("rageKept")
	if not is_on(ch, "Rage"):
		st.erase("rageClock")
		st["rageLast"] = {"key": key, "kept": kept}
		return ""
	var parts := key.split("/")
	var c := _rage_clock(ch, parts[0] if parts.size() > 0 else "", int(parts[1]) if parts.size() > 1 else 0)
	c.erase("open")
	var started_now := str(c.get("start", "")) != key  # off when this turn started
	st["rageLast"] = {"key": key, "kept": kept, "clock": c.duplicate()}
	st["rageClock"] = c
	if kept != "" or persistent(ch) or (Edition.is_2024(ch) and started_now):
		return ""  # kept going; 2024: one started this turn lasts until the end of your next turn
	set_on(ch, "Rage", false)
	st.rageLast["off"] = true
	st.erase("rageClock")
	if Edition.is_2024(ch):
		return "Your Rage ended: no attack, no Grapple or Shove, and no bonus action to keep it this turn."
	return "Your Rage ended: you didn't attack an enemy or take damage since your last turn."

# The Rage the end of a turn took, back on (no use spent): the banner's Undo, the DM's Undo of a Next.
# clock: the Rage's clock as it was (rageLast's when left out).
static func rage_back(ch: Dictionary, clock = null) -> bool:
	var st := _state(ch)
	var last = st.get("rageLast")
	if clock == null:
		if not (last is Dictionary) or not last.get("off", false):
			return false
		clock = last.get("clock")
	if is_on(ch, "Rage"):
		return false
	var on := active(ch)
	on.append("Rage")
	st["effects"] = on
	load("res://core/play.gd").rage_mind(ch, true)
	if clock is Dictionary:
		st["rageClock"] = (clock as Dictionary).duplicate()
	if last is Dictionary:
		last.erase("off")
	return true

# What ends a Rage besides its clock: knocked unconscious (2014), the Incapacitated condition (2024,
# which Paralyzed, Petrified, Stunned and Unconscious bring). core/play.gd set_condition calls it.
static func rage_cond(ch: Dictionary, cond: String, incapacitating: bool) -> bool:
	if not is_on(ch, "Rage"):
		return false
	if cond == "Unconscious" or (incapacitating and Edition.is_2024(ch) and not persistent(ch)):
		set_on(ch, "Rage", false)
		_state(ch).erase("rageClock")
		return true
	return false

# Rests end what's on; a long rest gives the once-per-rest passives back.
static func rest(ch: Dictionary, long: bool) -> void:
	set_on(ch, "Empty Body", false)  # its Invisible with it
	_state(ch)["effects"] = []
	load("res://core/play.gd").rage_mind(ch, false)
	_state(ch)["rests"] = int(U.num(_state(ch).get("rests"))) + 1  # (core/play.gd hits_again)
	_state(ch).erase("relentless")  # Relentless Rage's DC is 10 again ("a short or long rest", both years)
	_state(ch).erase("displacedOff")  # a Cloak of Displacement hit before the rest works again
	if long:
		_state(ch)["effectsUsed"] = {}
		_state(ch).erase("rageBack")  # 2024's Persistent Rage gives the Rages back again (core/play.gd at_initiative)

static func class_level(ch: Dictionary, cls: String) -> int:
	for c in U.ag(ch, "classes"):
		if str(c.get("name", "")) == cls:
			return int(U.num(c.get("level")))
	return 0

static func rage_bonus(ch: Dictionary) -> int:
	var lv := class_level(ch, "Barbarian")
	return 4 if lv >= 16 else (3 if lv >= 9 else 2)

# What the toggles on now add: resistances (titled, as engine.gd's defenses), and the extra
# damage on Strength melee weapon attacks.
static func resists(ch: Dictionary) -> Array:
	var out := []
	for n in _working(ch):
		for r in TOGGLES.get(n, {}).get("resist", []):
			if not (r in out):
				out.append(r)
	for one in [resilience(ch), _affinity(ch) if is_on(ch, AFFINITY) else ""]:
		if one != "" and not one.capitalize() in out:
			out.append(one.capitalize())
	# 2024's Superior Hunter's Defense: "Resistance to that damage and any other damage of the same type until the end of
	# the current turn" (core/reactions.gd use; core/table_net.gd ends it with the turn).
	for r in U.ag(_state(ch), "hunterGuard"):
		if not (r in out):
			out.append(r)
	return out

# A Fiend warlock's Fiendish Resilience (10): "choose one damage type when you finish a short or long rest. You gain
# resistance to that damage type until you choose a different one" (2024: "other than Force"). The one chosen, ""
# for none yet; asked after a rest (ui/sheet.gd _resilience_ask).
const DAMAGE := ["acid", "bludgeoning", "cold", "fire", "force", "lightning", "necrotic", "piercing", "poison", "psychic", "radiant", "slashing", "thunder"]

static func resilience(ch: Dictionary) -> String:
	return str(U.dg(ch, "state").get("resilience", "")) if has_feature(ch, "Fiendish Resilience") else ""

static func melee_bonus(ch: Dictionary) -> int:
	var n := 0
	for name in _working(ch):
		if TOGGLES.get(name, {}).get("melee_bonus", "") == "rage":
			n += rage_bonus(ch)
	return n

# Advantage from what's on, for a d20 roll: [why…] (play.gd d20_effects).
static func adv_for(ch: Dictionary, kind: String, ab: String) -> Array:
	var out := []
	for n in _working(ch):
		for a in TOGGLES.get(n, {}).get("adv", []):
			if a[0] == kind and (a[1] == "" or a[1] == ab):
				out.append(n)
	return out

static func text(ch: Dictionary, name: String) -> String:
	var t := str(TOGGLES.get(name, PASSIVES.get(name, {})).get("text", ""))
	return t % rage_bonus(ch) if "%d" in t else (t % _affinity(ch) if "%s" in t else t)

# A passive whose "if" just happened, unused: its name, and it's marked used. "" if none.
# Its own counter on the sheet (D&D Beyond's or a PDF's "Relentless Endurance", 1 / Long Rest)
# counts too: spent already (by hand, the DM ruling it used), it doesn't fire; fired, it's spent
# (Duet's SRD gaps, 2026-12-20, #13: the counter still said 1 left after the app used it). Read
# straight from ch.resources: Effects can't preload Play.
static func fire(ch: Dictionary, when: String) -> String:
	var used: Dictionary = _state(ch).get("effectsUsed", {}) if _state(ch).get("effectsUsed") is Dictionary else {}
	for n in PASSIVES:
		var p: Dictionary = PASSIVES[n]
		if p.if == when and has_feature(ch, n) and not used.get(n, false):
			var ctr := {}
			for r in U.ag(ch, "resources"):
				if r is Dictionary and str(r.get("name", "")) == n and int(U.num(r.get("max"))) > 0:
					ctr = r
					break
			if not ctr.is_empty() and int(U.num(ctr.get("used"))) >= int(U.num(ctr.get("max"))):
				continue
			used[n] = true
			_state(ch)["effectsUsed"] = used
			if not ctr.is_empty():
				ctr["used"] = int(U.num(ctr.get("used"))) + 1
			return n
	return ""

# The DM's Undo of the hit that set one off (core/table_net.gd _fix): unused again, and its own
# counter on the sheet one back, as fire spent them.
static func unfire(ch: Dictionary, n: String) -> void:
	if n.contains(" and "):  # Relentless Rage's save failed, and Relentless Endurance after it
		for x in n.split(" and "):
			unfire(ch, x)
		return
	if n == "Death Ward":
		load("res://core/item_play.gd").ward_back(ch)
		return
	if n == "Relentless Rage":
		_state(ch)["relentless"] = maxi(0, int(U.num(_state(ch).get("relentless"))) - 1)
		return
	var used = _state(ch).get("effectsUsed")
	if used is Dictionary:
		(used as Dictionary).erase(n)
	for r in U.ag(ch, "resources"):
		if r is Dictionary and str(r.get("name", "")) == n and int(U.num(r.get("used"))) > 0:
			r["used"] = int(U.num(r.get("used"))) - 1
			return
