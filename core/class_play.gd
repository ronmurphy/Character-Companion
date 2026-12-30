extends RefCounted
# What class features add to a roll in play (SRD section 3, 2026-12-24, docs/srd/03-barbarian-bard-cleric.md):
#   Divine Strike     a cleric's, once on each of your turns: 1d8 more on a weapon's hit, 2d8 at 14.
#   Potent Spellcasting  a cleric's cantrips deal their Wisdom modifier more (core/engine.gd compute).
#   Frenzy            2024's Berserker: as many d6 as Rage's damage bonus, once a turn, with Reckless Attack.
#   Indomitable Might a barbarian 18: a Strength check's total is never under the score (2024: saves too).
#   Song of Rest      a 2014 bard's: one die more for each who spends Hit Dice on a short rest.
#   Font of Inspiration  a 2024 bard's: a spell slot for one use of Bardic Inspiration, no action.
# And from section 4 (docs/srd/04-druid-fighter-monk.md):
#   Elemental Fury    a 2024 druid's (7): Primal Strike, 1d8 more once a turn (2d8 at 15), or Potent Spellcasting.
#   Survivor          a Champion's (18): hit points at the start of a turn, at half or less.
#   Heroic Warrior    a 2024 Champion's (10): Heroic Inspiration at the start of a turn without it.
# And from section 5 (docs/srd/05-paladin-ranger-rogue.md):
#   Colossus Slayer   a Hunter's (3): 1d8 more, once a turn, on a creature that's hurt already.
#   Precise Hunter    a 2024 ranger's (17): advantage on the creature their Hunter's Mark is on.
#   Steady Aim        a 2024 rogue's (3): a bonus action, advantage on the next attack this turn, no moving.
#   Elusive           a rogue's (18): no attack roll has advantage against them.
# And from section 6 (docs/srd/06-sorcerer-warlock-wizard.md):
#   Elemental Affinity  a draconic sorcerer's (6): Charisma on one damage roll of a spell of their dragon's type.
#   Empowered Evocation an evoker's (10): Intelligence on one damage roll of a wizard's evocation spell.
#   Potent Cantrip    an evoker's (2014 6, 2024 3): half a cantrip's damage on a save made; 2024 on a miss too.
#   Pact of the Blade a warlock's pact weapon: proficient with it; 2024 Charisma to attack with it. Lifedrinker on it.
#   Dark One's Blessing a Fiend warlock's: temporary hit points when a creature falls.
#   Sorcerous Restoration, Magical Cunning, Eldritch Master: points and pact slots back.
# All were only words on the sheet. The sheet rolls them (ui/sheet.gd _rider_roll, _d20). A Rage's own
# (Mindless, Relentless, Persistent) are in core/effects.gd and core/play.gd, the healing in core/heal_to.gd.

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")

# (Not a druid's Elemental Fury, which has a Potent Spellcasting too.)
static func _named(ch: Dictionary, words: String) -> Dictionary:
	for f in U.ag(ch, "features"):
		if f is Dictionary and str(f.get("name", "")).contains(words) and not (str(f.name).begins_with("Elemental Fury") or str(f.get("source", "")).begins_with("Druid")):
			return f
	return {}

# Which of the two a cleric has: "strike" (Divine Strike), "potent" (Potent Spellcasting) or "". 2014's domain
# gives one by name (SRD 5.1's Life: Divine Strike at 8); 2024's Blessed Strikes at 7 is a choice (SRD 5.2),
# written "Blessed Strikes: Divine Strike" by the app's own maker, or just the option's name by an import. A
# sheet that only says "Blessed Strikes": the one that goes with its Divine Order (docs/srd-rulings.md).
static func blessed(ch: Dictionary) -> String:
	if not _named(ch, "Potent Spellcasting").is_empty():
		return "potent"
	if not _named(ch, "Divine Strike").is_empty():
		return "strike"
	if Edition.is_2024(ch) and not _named(ch, "Blessed Strikes").is_empty():
		return "potent" if not _named(ch, "Thaumaturge").is_empty() else "strike"
	return ""

# Divine Strike on this attack's hit: {dice, type, picks (the types to choose from, when there's a choice)}, or {}. 2014 "when you hit a creature with a weapon attack"
# (an unarmed strike is one); 2024 "with an attack roll using a weapon". Its type: the feature's own words
# (another domain's, from an import), else radiant; 2024 "Necrotic or Radiant damage (your choice)".
static func divine_strike(ch: Dictionary, a: Dictionary) -> Dictionary:
	var kind := str(a.get("kind", ""))
	if ch.is_empty() or not (kind == "weapon" or (kind == "unarmed" and not Edition.is_2024(ch))) or blessed(ch) != "strike":
		return {}
	var types := ["radiant", "necrotic"]
	if not Edition.is_2024(ch):
		types = _strike_types(str(_named(ch, "Divine Strike").get("description", "")), str(U.orv(a.get("type"), "")))
	return {"dice": "2d8" if Effects.class_level(ch, "Cleric") >= 14 else "1d8", "type": types[0]}.merged({"picks": types} if types.size() > 1 else {})

# The types in the feature's own words, from "1d8" to the end of that sentence: each one named (some domains
# offer a choice), or the weapon's own when it's "the same type". Life's is radiant.
static func _strike_types(words: String, own: String) -> Array:
	var m := RegEx.create_from_string("(?i)1d8([^.]*)").search(words)
	var said := m.get_string(1).to_lower() if m != null else ""
	if said.contains("same type"):
		var w := RegEx.create_from_string("[a-z]+").search(own.to_lower())
		return [w.get_string() if w != null else "radiant"]
	var named := []
	for f in RegEx.create_from_string("\\b(%s)\\b" % "|".join(load("res://core/fill_in.gd").DAMAGE)).search_all(said):
		if not f.get_string(1) in named:
			named.append(f.get_string(1))
	return named if named.size() else ["radiant"]

# Potent Spellcasting: "Add your Wisdom modifier to the damage you deal with any Cleric cantrip" (SRD 5.2; 2014's
# domains have the same words), "any Druid cantrip" for a 2024 druid's. Is this spell one: a cantrip of that
# class's, or on its list?
static func potent(ch: Dictionary, sp: Dictionary) -> bool:
	return (blessed(ch) == "potent" and _cantrip_of(ch, sp, "Cleric")) or (fury(ch) == "potent" and _cantrip_of(ch, sp, "Druid"))

static func _cantrip_of(ch: Dictionary, sp: Dictionary, cn: String) -> bool:
	if int(U.num(sp.get("level"))) != 0 or sp.get("item") is Dictionary:
		return false
	return str(sp.get("source", "")) == cn or cn in U.ag(load("res://core/srd_spells.gd").find(str(sp.get("name", "")), "2024" if Edition.is_2024(ch) else "2014"), "classes")

# 2024's Elemental Fury (Druid 7, SRD 5.2): "strike" (Primal Strike), "potent" (Potent Spellcasting) or "". Written
# "Elemental Fury: Primal Strike" by the app's own maker, or just the option's name by an import. A sheet that
# only says "Elemental Fury": the one that goes with its Primal Order, as a cleric's (docs/srd-rulings.md).
static func fury(ch: Dictionary) -> String:
	if not Edition.is_2024(ch) or Effects.class_level(ch, "Druid") < 7:
		return ""
	var plain := false
	var magic := false
	for f in U.ag(ch, "features"):
		if not (f is Dictionary):
			continue
		var n := str(f.get("name", ""))
		var ours := n.contains("Elemental Fury") or str(f.get("source", "")).begins_with("Druid")
		if n.contains("Primal Strike"):
			return "strike"
		if ours and n.contains("Potent Spellcasting"):
			return "potent"
		plain = plain or n.contains("Elemental Fury")
		magic = magic or n.contains("Magician")
	return ("potent" if magic else "strike") if plain else ""

# Primal Strike: "Once on each of your turns when you hit a creature with an attack roll using a weapon or a Beast
# form's attack in Wild Shape, you can cause the target to take an extra 1d8 Cold, Fire, Lightning, or Thunder
# damage (choose when you hit)", 2d8 at 15. Asked on the hit (ui/sheet.gd _turn_rider), thunder lit the first
# time: the fewest monsters resist it (6 of SRD 5.2's 342; lightning 30, cold 47, fire 56). As divine_strike, or {}.
static func primal_strike(ch: Dictionary, a: Dictionary) -> Dictionary:
	if ch.is_empty() or str(a.get("kind", "")) != "weapon" or fury(ch) != "strike":
		return {}
	return {"dice": "2d8" if Effects.class_level(ch, "Druid") >= 15 else "1d8", "type": "thunder", "picks": ["thunder", "cold", "fire", "lightning"]}

# Improved Elemental Fury (15), Potent Spellcasting: "When you cast a Druid cantrip with a range of 10 feet or
# greater, the spell's range increases by 300 feet." The feet more.
static func far(ch: Dictionary, sp: Dictionary) -> int:
	if Effects.class_level(ch, "Druid") < 15 or int(U.num(U.dg(sp, "range").get("feet"))) < 10:
		return 0
	return 300 if fury(ch) == "potent" and _cantrip_of(ch, sp, "Druid") else 0

# 2024's Spare the Dying: 15 feet, "the range doubles when you reach levels 5 (30 feet), 11 (60 feet), and 17 (120 feet)".
static func spare_ft(lv: int) -> int:
	return 120 if lv >= 17 else (60 if lv >= 11 else (30 if lv >= 5 else 15))

# What a turn's start brings (core/table_net.gd _buzz_turn), once for each turn (key: "fight/round/whose"): what
# happened, in words. A Champion's Survivor (18): "At the start of each of your turns, you regain hit points
# equal to 5 + your Constitution modifier if you have no more than half of your hit points left. You don't gain
# this benefit if you have 0 hit points" (SRD 5.1); 2024's Heroic Rally says the same (Bloodied, at least 1). A
# 2024 Champion's Heroic Warrior (10): "During combat, you can give yourself Heroic Inspiration whenever you
# start your turn without it" (always wanted, so the app does it).
static func turn_start(ch: Dictionary, key: String) -> Array:
	var said := []
	if ch.is_empty() or key == "" or not Effects.has_feature(ch, "Survivor") and not Effects.has_feature(ch, "Heroic Warrior"):
		return said
	var Play = load("res://core/play.gd")
	var st: Dictionary = Play._state(ch)
	if str(st.get("turnGot", "")) == key:
		return said
	st["turnGot"] = key
	if Effects.has_feature(ch, "Survivor") and Play.heal_blocked(ch) == "":
		var c: Dictionary = load("res://core/engine.gd").compute(ch)
		var now := int(c.hitPoints.current)
		var n := 5 + int(c.abilities.con.mod)
		if now > 0 and now * 2 <= int(c.hitPoints.max) and n > 0:
			Play.heal(ch, n)
			said.append("Survivor: %d hit points back" % (int(load("res://core/engine.gd").compute(ch).hitPoints.current) - now))
	if Edition.is_2024(ch) and Effects.has_feature(ch, "Heroic Warrior") and not Play.inspiration(ch):
		Play.set_inspiration(ch, true)
		said.append("Heroic Warrior: you have Heroic Inspiration")
	return said

# 2024's Frenzy (SRD 5.2, Berserker 3): "If you use Reckless Attack while your Rage is active, you deal extra
# damage to the first target you hit on your turn with a Strength-based attack": as many d6 as Rage's damage
# bonus, of the weapon's or Unarmed Strike's type. by_str: this attack uses Strength. The dice, or "".
static func frenzy(ch: Dictionary, a: Dictionary, by_str: bool) -> String:
	if not by_str or not (str(a.get("kind", "")) in ["weapon", "unarmed"]) or not Edition.is_2024(ch) or not Effects.has_feature(ch, "Frenzy"):
		return ""
	return "%dd6" % Effects.rage_bonus(ch) if Effects.is_on(ch, "Rage") and Effects.is_on(ch, "Reckless Attack") else ""

# 2024's Brutal Strike (Barbarian 9, SRD 5.2): "If you use Reckless Attack, you can forgo any Advantage on one
# Strength-based attack roll of your choice on your turn. The chosen attack roll mustn't have Disadvantage." A
# hit: 1d10 more of the attack's type and one of its effects; at 13 two more to pick from; at 17 2d10 and two
# different ones. {dice, picks, effects}, or {}. The turn's bar arms it (net.turn.brutal: "on", then "used").
const BRUTAL := {
	"Forceful Blow": {"p": "Forceful", "short": "Push it 15 ft", "does": "pushed 15 ft straight away; then you may move up to half your speed straight toward it, with no opportunity attacks"},
	"Hamstring Blow": {"p": "Hamstring", "short": "15 ft less speed", "does": "15 ft less speed until your next turn"},
	"Staggering Blow": {"p": "Stagger", "short": "Worse next save", "does": "disadvantage on its next saving throw, and no opportunity attacks, until your next turn"},
	"Sundering Blow": {"p": "Sunder", "short": "+5 for an ally", "does": "the next attack roll by somebody else on it gets +5, before your next turn"}}

static func brutal(ch: Dictionary) -> Dictionary:
	var lv := Effects.class_level(ch, "Barbarian") if not ch.is_empty() else 0
	if lv < 9 or not Edition.is_2024(ch) or not Effects.has_feature(ch, "Brutal Strike"):
		return {}
	return {"dice": "2d10" if lv >= 17 else "1d10", "picks": 2 if lv >= 17 else 1, "effects": BRUTAL.keys().slice(0, 4 if lv >= 13 else 2)}

# Whether the turn's bar offers it: Reckless Attack on, and not used this turn. "" (no), "ready" or "on".
static func brutal_now(ch: Dictionary, tu: Dictionary) -> String:
	if tu.is_empty() or str(tu.get("brutal", "")) == "used" or not Effects.is_on(ch, "Reckless Attack") or brutal(ch).is_empty():
		return ""
	return "on" if str(tu.get("brutal", "")) == "on" else "ready"

# A Hunter's Colossus Slayer (3): "When you hit a creature with a weapon attack, the creature takes an extra 1d8
# damage if it's below its hit point maximum. You can deal this extra damage only once per turn" (SRD 5.1; an
# unarmed strike is a weapon attack there); "When you hit a creature with a weapon, the weapon deals an extra 1d8
# damage to the target if it's missing any of its Hit Points" (SRD 5.2). The weapon's own type. {dice}, or {}.
static func colossus(ch: Dictionary, a: Dictionary) -> Dictionary:
	var kind := str(a.get("kind", ""))
	if ch.is_empty() or not (kind == "weapon" or (kind == "unarmed" and not Edition.is_2024(ch))) or _named(ch, "Colossus Slayer").is_empty():
		return {}
	return {"dice": "1d8"}

# Precise Hunter (2024's Ranger 17): "You have Advantage on attack rolls against the creature currently marked by
# your Hunter's Mark". id: the target's token.
static func precise(ch: Dictionary, id: String) -> bool:
	if id == "" or not Edition.is_2024(ch) or not Effects.has_feature(ch, "Precise Hunter"):
		return false
	var on := str(load("res://core/play.gd").concentration(ch))
	return on.replace("’", "'") == "Hunter's Mark" and str(load("res://core/srd_spells.gd").mark_of(ch, on).get("id", "")) == id

# Steady Aim (2024's Rogue 3): "As a Bonus Action, you give yourself Advantage on your next attack roll on the
# current turn. You can use this feature only if you haven't moved during this turn, and after you use it, your
# Speed is 0 until the end of the current turn." On the turn (net.turn.aim: "on", then "used": still no moving).
# Why it can't be used now, "" when it can.
static func aim_no(tu: Dictionary) -> String:
	if str(tu.get("aim", "")) != "":
		return "You've aimed already this turn."
	return "Only if you haven't moved this turn: you've moved %d ft." % int(tu.moved) if int(U.num(tu.get("moved"))) > 0 else ""

# Elusive (Rogue 18): "No attack roll has advantage against you while you aren't incapacitated" (SRD 5.1; 5.2 the
# same). r: core/attack_mode.gd mode's answer for an attack on them, its advantage taken off and said.
static func elusive(ch: Dictionary, r: Dictionary, who: String) -> void:
	if ch.is_empty() or (r.adv as Array).is_empty() or not Effects.has_feature(ch, "Elusive") or load("res://core/play.gd").cant_act(ch) != "" \
			or str(load("res://core/play.gd").death_state(ch)) != "":
		return
	r["elusive"] = "%s is elusive: no advantage against them (%s)" % [who, "; ".join(r.adv)]
	r["adv"] = []
	r["mode"] = -1 if (r.dis as Array).size() else 0

# Indomitable Might (Barbarian 18): "If your total for a Strength check is less than your Strength score, you
# can use that score in place of the total" (SRD 5.1); 2024's for a Strength saving throw too. The score it
# can't go under, or 0.
static func might(ch: Dictionary, kind: String, ab: String) -> int:
	if ab != "str" or not (kind == "check" or (kind == "save" and Edition.is_2024(ch))) or not Effects.has_feature(ch, "Indomitable Might"):
		return 0
	return int(load("res://core/engine.gd").compute(ch).abilities.str.score)

# Song of Rest (Bard 2, SRD 5.1 only): "If you or any friendly creatures who can hear your performance regain
# hit points at the end of the short rest by spending one or more Hit Dice, each of those creatures regains an
# extra 1d6 hit points", 1d8 at 9, 1d10 at 13, 1d12 at 17. This bard's die, 0 for anyone else. The table tells
# everyone (core/table_net.gd song_here); the short rest rolls it (ui/sheet.gd _hd_fill).
static func song(ch: Dictionary) -> int:
	if not U.ag(ch, "features").any(func(f): return f is Dictionary and str(f.get("name", "")).begins_with("Song of Rest")):
		return 0
	var lv := Effects.class_level(ch, "Bard")
	return 12 if lv >= 17 else (10 if lv >= 13 else (8 if lv >= 9 else (6 if lv >= 2 else 0)))

# What another device said its die is: one of the four, else 0.
static func song_die(x) -> int:
	return int(U.num(x)) if int(U.num(x)) in [6, 8, 10, 12] else 0

# 2024's Font of Inspiration (Bard 5, SRD 5.2): "you can expend a spell slot (no action required) to regain one
# expended use of Bardic Inspiration". The slot it would take, the lowest there is (a pact slot before another of
# its level: a short rest brings it back): {slot, level, res}, {} when no use is spent or no slot is left.
static func font(ch: Dictionary) -> Dictionary:
	if not Edition.is_2024(ch) or not Effects.has_feature(ch, "Font of Inspiration"):
		return {}
	var res := ""
	var slot := {}
	for tr in load("res://core/play.gd").trackers(ch):
		if str(tr.kind) == "resource" and str(tr.name) == "Bardic Inspiration" and int(tr.used) > 0:
			res = str(tr.key)
		elif str(tr.kind) == "slot" and int(tr.used) < int(tr.max):
			var lv := int(U.num(U.dg(U.dg(ch, "spellSlots"), "pact").get("level"))) if str(tr.key) == "pact" else str(tr.key).get_slice(":", 1).to_int()
			if slot.is_empty() or lv < int(slot.level):
				slot = {"slot": str(tr.key), "level": lv}
	return slot.merged({"res": res}) if res != "" and not slot.is_empty() else {}

# Does it: what happened, in words, "" when it can't.
static func font_go(ch: Dictionary) -> String:
	var f := font(ch)
	if f.is_empty():
		return ""
	var Play = load("res://core/play.gd")
	var left := 0
	for tr in Play.trackers(ch):
		if str(tr.key) == str(f.slot):
			Play.set_used(ch, str(tr.key), int(tr.used) + 1)
		elif str(tr.key) == str(f.res):
			Play.set_used(ch, str(tr.key), int(tr.used) - 1)
			left = int(tr.max) - int(tr.used) + 1
	return "A level %d slot spent: %d use%s of Bardic Inspiration ready. It takes no action." % [int(f.level), left, "" if left == 1 else "s"]

# ---------- section 6: the sorcerer, the warlock and the wizard ----------

# The dragons and what their magic deals (SRD 5.1, Draconic Ancestry).
const DRAGONS := {"Black": "acid", "Blue": "lightning", "Brass": "fire", "Bronze": "lightning", "Copper": "acid", "Gold": "fire",
	"Green": "poison", "Red": "fire", "Silver": "cold", "White": "cold"}

# The damage type of a draconic sorcerer's Elemental Affinity (6), "" for anyone else. 2024: the one picked, which
# they resist (core/maker.gd "affinity"). 2014: their Dragon Ancestor's, "Dragon Ancestor: Red" by the app's own
# maker, or an import's option of the Sorcerer's that names a dragon or a type (never a dragonborn's own ancestry).
static func affinity(ch: Dictionary) -> String:
	if ch.is_empty() or not Effects.has_feature(ch, "Elemental Affinity"):
		return ""
	for m in U.ag(ch, "modifiers"):
		# (The app's maker names it in source; a D&D Beyond import says "Class" there and the feature in from.)
		if m is Dictionary and str(m.get("type", "")) == "resistance" and [m.get("source"), m.get("from")].any(func(w): return str(w).begins_with("Elemental Affinity")):
			return str(m.get("subType", "")).to_lower()
	for f in U.ag(ch, "features"):
		if not (f is Dictionary):
			continue
		var n := str(f.get("name", ""))
		var src := str(f.get("source", ""))
		if not (n.begins_with("Dragon Ancestor") or n.begins_with("Elemental Affinity") or src.contains("Dragon Ancestor") or src.contains("Elemental Affinity")):
			continue
		for d in DRAGONS:
			if RegEx.create_from_string("\\b(%s|%s)\\b" % [d, str(DRAGONS[d]).capitalize()]).search(n) != null:
				return DRAGONS[d]
	return ""

# What a class adds to ONE damage roll of a spell, its damage being of type `typ`: {n, why}, {} for nothing.
# Elemental Affinity (both years): "when you cast a spell that deals damage of the type associated with your
# draconic ancestry, you can add your Charisma modifier to one damage roll of that spell". Empowered Evocation (both
# years): "you can add your Intelligence modifier to one damage roll of any wizard evocation spell you cast". From a scroll
# or a wand as well (the user's ruling, 2026-12-30): there a wizard's is one on the wizard's list. Not an item's own power.
static func spell_more(ch: Dictionary, sp: Dictionary, typ: String, abilities: Dictionary) -> Dictionary:
	if sp.get("power", false):
		return {}
	var wizard: bool = "Wizard" in U.ag(sp, "classes") if sp.get("item") is Dictionary else str(sp.get("source", "")) == "Wizard"
	var n := 0
	var why := []
	if typ != "" and typ.to_lower() == affinity(ch):
		n += maxi(0, int(abilities.cha.mod))
		why.append("Elemental Affinity")
	if wizard and str(sp.get("school", "")).to_lower() == "evocation" and Effects.has_feature(ch, "Empowered Evocation"):
		n += maxi(0, int(abilities.int.mod))
		why.append("Empowered Evocation")
	return {"n": n, "why": " and ".join(why)} if n > 0 else {}

# Potent Cantrip: 2014 "when a creature succeeds on a saving throw against your cantrip, the creature takes half
# the cantrip's damage (if any)"; 2024 "when you cast a cantrip at a creature and you miss with the attack roll or
# the target succeeds on a saving throw". on: "save" or "miss".
static func potent_cantrip(ch: Dictionary, sp: Dictionary, on: String) -> bool:
	return int(U.num(sp.get("level"))) == 0 and not (sp.get("item") is Dictionary) and Effects.has_feature(ch, "Potent Cantrip") and (on == "save" or Edition.is_2024(ch))

# A warlock's pact weapon (Pact of the Blade): the first melee weapon they have equipped, {} for none. The sheet doesn't
# say which one it is, and there's one bond at a time (docs/srd-rulings.md). 2014: "You are proficient with it";
# 2024 the same, and "you can use your Charisma modifier for the attack and damage rolls instead of using
# Strength or Dexterity".
static func pact_item(ch: Dictionary, equipped: Array) -> Dictionary:
	if not Effects.has_feature(ch, "Pact of the Blade"):
		return {}
	for it in equipped:
		if it is Dictionary and it.get("weapon") is Dictionary and str(it.weapon.get("attack", "")) != "ranged":
			return it
	return {}

# Lifedrinker, on a hit with the pact weapon (a.pact). 2014 (12): "the creature takes extra necrotic damage equal to
# your Charisma modifier (minimum 1)": {n, type}. 2024 (9): "Once per turn ... an extra 1d6 Necrotic, Psychic, or
# Radiant damage (your choice)": {dice, type, picks, any (anyone's turn)}, as _turn_rider takes them. {} for neither.
static func lifedrinker(ch: Dictionary, a: Dictionary) -> Dictionary:
	if ch.is_empty() or a.get("pact", false) != true or not Effects.has_feature(ch, "Lifedrinker"):
		return {}
	if Edition.is_2024(ch):
		return {"dice": "1d6", "type": "necrotic", "picks": ["necrotic", "psychic", "radiant"], "any": true, "heals": true}
	return {"n": maxi(1, int(load("res://core/engine.gd").compute(ch).abilities.cha.mod)), "type": "necrotic"}

# 2024's Eldritch Smite (5), on a hit with the pact weapon: "Once per turn when you hit a creature with your pact
# weapon, you can expend a Pact Magic spell slot to deal an extra 1d8 Force damage to the target, plus another 1d8 per
# level of the spell slot, and you can give the target the Prone condition if it is Huge or smaller". As _turn_rider
# takes it, with the slot it spends; {} with none left.
static func eldritch_smite(ch: Dictionary, a: Dictionary) -> Dictionary:
	if ch.is_empty() or a.get("pact", false) != true or not Edition.is_2024(ch) or not Effects.has_feature(ch, "Eldritch Smite"):
		return {}
	var pact := U.dg(U.dg(ch, "spellSlots"), "pact")
	var left := int(U.num(pact.get("max"))) - int(U.num(pact.get("used")))
	var lv := int(U.num(pact.get("level")))
	if left <= 0 or lv <= 0:
		return {}
	return {"dice": "%dd8" % (1 + lv), "type": "force", "picks": ["force"], "any": true, "slot": "pact",
		"words": "Spend a pact slot · %s force", "ask": "on this hit?", "left": left,
		"then": "it falls Prone, if the warlock wants it and it's Huge or smaller"}

# A Fiend warlock's Dark One's Blessing: "when you reduce a hostile creature to 0 hit points, you gain temporary hit
# points equal to your Charisma modifier + your warlock level (minimum of 1)" (SRD 5.1); 2024 "also ... if someone
# else reduces an enemy within 10 feet of you to 0 Hit Points". mine: they did it; near: it was within 10 ft. How
# many they got, 0 for none (temporary hit points don't add up: the higher stays).
static func blessing(ch: Dictionary, mine: bool, near: bool) -> int:
	if ch.is_empty() or not Effects.has_feature(ch, "Dark One's Blessing") or not (mine or (near and Edition.is_2024(ch))):
		return 0
	var Play = load("res://core/play.gd")
	if Play.death_state(ch) != "":
		return 0
	var n := maxi(1, int(load("res://core/engine.gd").compute(ch).abilities.cha.mod) + Effects.class_level(ch, "Warlock"))
	return n if Play.give_temp(ch, n) else 0

# Sorcerous Restoration, on a short rest: what it gave, in words, "" for nothing. 2014 (20): "you regain 4 expended
# sorcery points whenever you finish a short rest". 2024 (5): "you can regain expended Sorcery Points, but no more
# than a number equal to half your Sorcerer level (round down)", once a long rest: used when that many are spent,
# else kept for a later rest (docs/srd-rulings.md).
static func restoration(ch: Dictionary) -> String:
	var pts: Dictionary = load("res://core/bonus.gd").sorcery(ch)
	if pts.is_empty() or not Effects.has_feature(ch, "Sorcerous Restoration"):
		return ""
	var Play = load("res://core/play.gd")
	var spent := int(pts.used)
	var n := 4
	if Edition.is_2024(ch):
		n = Effects.class_level(ch, "Sorcerer") / 2
		if n <= 0 or spent < n:
			return ""
		var once := _once(ch, "Sorcerous Restoration")
		if once.is_empty() or int(once.used) >= int(once.max):
			return ""
		Play.set_used(ch, str(once.key), int(once.used) + 1)
	n = mini(n, spent)
	if n <= 0:
		return ""
	Play.set_used(ch, str(pts.key), spent - n)
	return "Sorcerous Restoration: %d sorcery point%s back" % [n, "" if n == 1 else "s"]

static func _once(ch: Dictionary, name: String) -> Dictionary:
	for tr in load("res://core/play.gd").trackers(ch):
		if str(tr.kind) == "resource" and str(tr.name) == name and int(tr.max) > 0:
			return tr
	return {}

# A minute's rite for a warlock's pact slots, once a long rest. 2024's Magical Cunning (2): "you regain expended
# Pact Magic spell slots but no more than a number equal to half your maximum (round up)", at 20 (Eldritch Master)
# all of them. 2014's Eldritch Master (20): "regain all your expended spell slots from your Pact Magic feature".
# {res, name, n (how many now), used (the pact slots spent)}, {} when it's used, or no slot is spent.
static func cunning(ch: Dictionary) -> Dictionary:
	var y24 := Edition.is_2024(ch)
	var once := _once(ch, "Magical Cunning" if y24 else "Eldritch Master")
	var pact := U.dg(U.dg(ch, "spellSlots"), "pact")
	var most := int(U.num(pact.get("max")))
	var spent := int(U.num(pact.get("used")))
	if once.is_empty() or int(once.used) >= int(once.max) or most <= 0 or spent <= 0:
		return {}
	var n := most if not y24 or Effects.has_feature(ch, "Eldritch Master") else (most + 1) / 2
	return {"res": str(once.key), "name": str(once.name), "n": mini(n, spent), "used": spent, "at": int(once.used)}

static func cunning_go(ch: Dictionary) -> String:
	var c := cunning(ch)
	if c.is_empty():
		return ""
	var Play = load("res://core/play.gd")
	Play.set_used(ch, str(c.res), int(c.at) + 1)
	Play.set_used(ch, "pact", int(c.used) - int(c.n))
	return "%d pact slot%s back. It takes a minute, and comes back with a long rest." % [int(c.n), "" if int(c.n) == 1 else "s"]

# Repelling Blast on this attack's hit: 2014 Eldritch Blast's ("push the creature up to 10 feet away from you in a
# straight line"), 2024 the cantrip picked for it, a Large or smaller creature. As the Push mastery (ui/hit_card.gd _mast_push).
static func repels(ch: Dictionary, attack: String) -> bool:
	for f in U.ag(ch, "features"):
		if f is Dictionary and str(f.get("name", "")).get_slice(" (", 0) == "Repelling Blast" and attack == (str(f.get("of", "")) if str(f.get("of", "")) != "" else "Eldritch Blast"):
			return true
	return false

# A Fiend warlock's Hurl Through Hell (14), on a hit with any attack roll, once a long rest: the target is gone until
# the end of your next turn. 2014: 10d10 psychic, no save. 2024: "once per turn", a CHA save against your spell save DC
# or 8d10 psychic and Incapacitated; a pact slot gives a used one back (no action). Neither hurts a fiend (type: the
# target's, "" when the app doesn't know). As _turn_rider takes it, {} with none left.
static func hurl(ch: Dictionary, type := "") -> Dictionary:
	if ch.is_empty() or not Effects.has_feature(ch, "Hurl Through Hell"):
		return {}
	var y24 := Edition.is_2024(ch)
	var once := _once(ch, "Hurl Through Hell")
	var pact := U.dg(U.dg(ch, "spellSlots"), "pact")
	var out := {"type": "psychic", "picks": ["psychic"], "any": true, "dice": "8d10" if y24 else "10d10", "ask": "through the lower planes?", "words": "Hurl it · %s psychic"}
	if once.is_empty() or int(once.used) < int(once.max):
		out["res"] = str(once.get("key", ""))
		out["hint"] = "Once a long rest."
	elif y24 and int(U.num(pact.get("used"))) < int(U.num(pact.get("max"))):
		out["slot"] = "pact"
		out["hint"] = "Used already: a pact slot brings it back (%d left)." % (int(U.num(pact.max)) - int(U.num(pact.get("used"))))
	else:
		return {}
	if type.to_lower().contains("fiend"):
		out["dice"] = "0 (a fiend)"
	var back := "gone until the warlock's next turn ends" + ("" if type != "" else "; a fiend takes no damage")
	if y24:
		var c: Dictionary = load("res://core/engine.gd").compute(ch)
		var dc := 8 + int(c.profBonus) + int(c.abilities.cha.mod)
		for x in c.get("casting", []):
			if x is Dictionary and str(x.get("className", "")).begins_with("Warlock"):
				dc = int(x.dc)
		out["how"] = {"save_ab": "cha", "dc": dc, "half": false, "cond": ["Incapacitated"], "cond_left": 1, "cond_note": back}
	else:
		out["then"] = back
	return out

# A Berserker's Intimidating Presence, in ui/channel.gd's window (ui/turn_ui.gd dread). 2014 (10): "you can use your
# action to frighten someone": one creature you can see within 30 ft, a WIS save (8 + proficiency + CHA) or Frightened
# "until the end of your next turn", and an action on a later turn makes it last a turn more. 2024 (14): a bonus action,
# each creature you choose within 30 ft (8 + STR + proficiency), a minute, the save again as each of its turns ends;
# once a long rest "unless you expend a use of your Rage (no action required)".
const DREAD := "Intimidating Presence"

# The counter its next use takes: {key "" (2014: none), max, used}; a Rage's, once its own is used.
static func dread_pool(ch: Dictionary) -> Dictionary:
	var own := _once(ch, DREAD) if Edition.is_2024(ch) else {}
	if own.is_empty():
		return {"key": "", "max": 1, "used": 0}
	var rage := _once(ch, "Rage") if int(own.used) >= int(own.max) else {}
	return rage if not rage.is_empty() and int(rage.used) < int(rage.max) else own

static func dread_dc(ch: Dictionary) -> int:
	var c: Dictionary = load("res://core/engine.gd").compute(ch)
	return 8 + int(c.get("profBonus", 2)) + int(c.abilities["str" if Edition.is_2024(ch) else "cha"].mod)

# What goes to the DM's device for each, as a spell's save with a condition. more: 2014's later turn, no save.
static func dread_message(ch: Dictionary, who: String, foe: Dictionary, more := false) -> Dictionary:
	var y24 := Edition.is_2024(ch)
	var m := {"who": who, "attack": DREAD, "to": str(foe.name), "to_id": str(foe.id), "dmg": 0, "type": "", "crit": false, "nofx": true, "ed": Edition.of(ch), "rolls": [], "half": false, "cond": ["Frightened"]}
	if y24:
		m.merge({"cond_left": 10, "cond_again": "WIS save, DC %d" % dread_dc(ch)})
	else:
		m.merge({"cond_left": 1, "till": "end", "cond_note": "Over if it ends its turn out of %s's sight, or more than 60 ft away" % who})
	return m.merged({"fate": {"hit": true, "how": "it goes on, with no save"}} if more else {"save": true, "save_ab": "wis", "dc": dread_dc(ch)})

# One use of a counter spent; true too without a counter (""), false with none left.
static func spend_one(ch: Dictionary, key: String) -> bool:
	if key == "":
		return true
	var Play = load("res://core/play.gd")
	for tr in Play.trackers(ch):
		if str(tr.key) == key and int(tr.used) < int(tr.max):
			Play.set_used(ch, key, int(tr.used) + 1)
			return true
	return false

# 2024's Studied Attacks (Fighter 13): ui/sheet.gd _studied.
static func studies(ch: Dictionary) -> bool:
	return Edition.is_2024(ch) and Effects.has_feature(ch, "Studied Attacks")

# 2024's Smite of Protection (a Devotion paladin's, 15): "Whenever you cast Divine Smite, you and your allies have Half
# Cover while in your Aura of Protection. The aura has this benefit until the start of your next turn" (SRD 5.2). In a
# fight: core/effects.gd aura_of puts it on the aura, ui/target_pick.gd cover_of counts it, my_turn ends it.
static func smite_aura(ch: Dictionary, spell: String, fight_id: String) -> void:
	if fight_id != "" and spell.strip_edges().to_lower() == "divine smite" and Edition.is_2024(ch) and Effects.has_feature(ch, "Smite of Protection"):
		ch.get_or_add("state", {})["smiteAura"] = fight_id

# Divine Intervention (Cleric 10). 2014: "roll percentile dice. If you roll a number equal to or lower than your cleric
# level, your deity intervenes", and then "you can't use this feature again for 7 days. Otherwise, you can use it again
# after you finish a long rest"; at 20 it "succeeds automatically". 2024: any Cleric spell of level 5 or lower "that doesn't
# require a Reaction to cast", with no slot and no materials; at 20 Wish too, and then not "until you finish 2d4 Long Rests".
const INTERVENE := "Divine Intervention"

static func intervene_spells(lv: int) -> Array:
	var out := []
	for e in load("res://core/srd_spells.gd").data().get("2024", {}).values():
		if int(e.get("level", 0)) == lv and "Cleric" in e.get("classes", []) and not str(e.get("castingTime", "")).to_lower().contains("reaction"):
			out.append(str(e.name))
	out.sort()
	return out

# Used up for this many long rests (2014's 7 days, a rest a day). intervened_rest: one of them, after its use came back.
static func intervened(ch: Dictionary, rests: int) -> void:
	ch.get_or_add("state", {})["intervened"] = rests

static func intervened_rest(ch: Dictionary) -> void:
	var st: Dictionary = U.dg(ch, "state")
	if not st.has("intervened"):
		return
	st.intervened = int(U.num(st.intervened)) - 1
	if int(st.intervened) <= 0:
		st.erase("intervened")
		return
	var P = load("res://core/play.gd")
	for tr in P.trackers(ch):
		if str(tr.name).begins_with(INTERVENE):
			P.set_used(ch, str(tr.key), int(tr.max))

# 2024's Land's Aid (a Land druid's, 3): a Wild Shape for a 10-foot-radius sphere within 60 feet, CON saves against 2d6
# necrotic (3d6 at 10, 4d6 at 14), half on a success, and as much healing for one creature in it. {} without it.
static func lands_aid(ch: Dictionary) -> Dictionary:
	if not Edition.is_2024(ch) or not Effects.has_feature(ch, "Land's Aid"):
		return {}
	var lv := Effects.class_level(ch, "Druid")
	return {"dice": "%dd6" % (4 if lv >= 14 else (3 if lv >= 10 else 2)), "key": load("res://core/play.gd").wild_key(ch), "area": {"shape": "sphere", "size": 10, "range": 60, "from_self": false, "pick": true}}

# 2024's Improved Blessed Strikes (Cleric 14), Potent Spellcasting: a cleric cantrip that deals damage gives "yourself or
# another creature within 60 feet" temporary hit points, twice the Wisdom modifier. 0 for others.
static func vitality(ch: Dictionary, sp: Dictionary) -> int:
	if not Edition.is_2024(ch) or Effects.class_level(ch, "Cleric") < 14 or blessed(ch) != "potent" or not _cantrip_of(ch, sp, "Cleric"):
		return 0
	return maxi(0, 2 * int(load("res://core/engine.gd").compute(ch).abilities.wis.mod))

# 2024's Fleet Step (Open Hand, 11): "When you take a Bonus Action other than Step of the Wind, you can also use Step of the
# Wind immediately after that Bonus Action". tu: the turn (core/table_net.gd my_turn). Whether it's there to use now.
static func fleet(ch: Dictionary, tu: Dictionary) -> bool:
	if not Edition.is_2024(ch) or tu.get("bonus", false) != true or tu.get("fleet", false) == true or not Effects.has_feature(ch, "Fleet Step"):
		return false
	return not (tu.get("did") is Array and (tu.did as Array).any(func(x): return str(x).contains("Step of the Wind")))

# 2024's Uncanny Metabolism (Monk 2): "When you roll Initiative, you can regain all expended Focus Points. When you do so,
# roll your Martial Arts die, and regain a number of Hit Points equal to your Monk level plus the number rolled", once a
# long rest. {key, ki, die, plus}, {} without it, used, or with no point to get back.
static func metabolism(ch: Dictionary) -> Dictionary:
	var ki := Effects.ki_of(ch)
	if not Edition.is_2024(ch) or int(ki.get("used", 0)) <= 0:
		return {}
	for tr in load("res://core/play.gd").trackers(ch):
		if str(tr.name) == "Uncanny Metabolism" and int(tr.used) < int(tr.max):
			return {"key": str(tr.key), "ki": str(ki.key), "die": load("res://core/engine.gd").martial_arts_die(ch), "plus": Effects.class_level(ch, "Monk")}
	return {}

# A Hunter's Multiattack Defense (7), on the DM's device: who hit whom this turn (the hits it sent). 2014: "a +4 bonus to
# AC against all subsequent attacks made by that creature for the rest of the turn"; 2024: "Disadvantage on all other
# attack rolls against you this turn". turn: the fight's (core/table_net.gd _turn_key), "" outside one.
static var _struck := {}

static func struck(turn: String, by: String, dev: String) -> void:
	if turn != str(_struck.get("turn", "")):
		_struck = {"turn": turn}
	_struck["%s>%s" % [by, dev]] = true

static func multi_defense(ch: Dictionary, turn: String, by: String, dev: String) -> bool:
	return turn != "" and turn == str(_struck.get("turn", "")) and _struck.has("%s>%s" % [by, dev]) and Effects.has_feature(ch, "Multiattack Defense")

# 2024's Superior Hunter's Prey (Hunter, 11): "Once per turn when you deal damage to a creature marked by your Hunter's
# Mark, you can also deal that spell's extra damage to a different creature that you can see within 30 feet of the first
# creature". id: the creature's token. The mark's dice, "" when it isn't that.
static func prey(ch: Dictionary, id: String) -> String:
	if id == "" or not Edition.is_2024(ch) or not Effects.has_feature(ch, "Superior Hunter's Prey"):
		return ""
	for rd in load("res://core/srd_spells.gd").riders_now(ch, ""):
		if str(rd.name).replace("’", "'") == "Hunter's Mark" and str(load("res://core/srd_spells.gd").mark_of(ch, str(rd.name)).get("id", "")) == id:
			return str(rd.dice)
	return ""
