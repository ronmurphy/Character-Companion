extends RefCounted
# What class features add to a roll in play (SRD section 3, 2026-12-24, docs/srd/03-barbarian-bard-cleric.md):
#   Divine Strike     a cleric's, once on each of your turns: 1d8 more on a weapon's hit, 2d8 at 14.
#   Potent Spellcasting  a cleric's cantrips deal their Wisdom modifier more (core/engine.gd compute).
#   Frenzy            2024's Berserker: as many d6 as Rage's damage bonus, once a turn, with Reckless Attack.
#   Indomitable Might a barbarian 18: a Strength check's total is never under the score (2024: saves too).
#   Song of Rest      a 2014 bard's: one die more for each who spends Hit Dice on a short rest.
#   Font of Inspiration  a 2024 bard's: a spell slot for one use of Bardic Inspiration, no action.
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

# Divine Strike on this attack's hit: {dice, type}, or {}. 2014 "when you hit a creature with a weapon attack"
# (an unarmed strike is one); 2024 "with an attack roll using a weapon". Its type: the feature's own words
# (another domain's, from an import), else radiant; 2024 lets you choose necrotic, the app rolls radiant.
static func divine_strike(ch: Dictionary, a: Dictionary) -> Dictionary:
	var kind := str(a.get("kind", ""))
	if ch.is_empty() or not (kind == "weapon" or (kind == "unarmed" and not Edition.is_2024(ch))) or blessed(ch) != "strike":
		return {}
	var typ := "radiant"
	if not Edition.is_2024(ch):
		typ = _strike_type(str(_named(ch, "Divine Strike").get("description", "")), str(U.orv(a.get("type"), "")))
	return {"dice": "2d8" if Effects.class_level(ch, "Cleric") >= 14 else "1d8", "type": typ}

# The type in the feature's own words, from "1d8" to the end of that sentence: the first one named (some domains
# offer a choice), or the weapon's own when it's "the same type". Life's is radiant.
static func _strike_type(words: String, own: String) -> String:
	var m := RegEx.create_from_string("(?i)1d8([^.]*)").search(words)
	var said := m.get_string(1).to_lower() if m != null else ""
	if said.contains("same type"):
		var w := RegEx.create_from_string("[a-z]+").search(own.to_lower())
		return w.get_string() if w != null else "radiant"
	var found := RegEx.create_from_string("\\b(%s)\\b" % "|".join(load("res://core/fill_in.gd").DAMAGE)).search(said)
	return found.get_string(1) if found != null else "radiant"

# Potent Spellcasting: "Add your Wisdom modifier to the damage you deal with any Cleric cantrip" (SRD 5.2; 2014's
# domains have the same words). Is this spell one: a cantrip of the cleric's, or on the Cleric list?
static func potent(ch: Dictionary, sp: Dictionary) -> bool:
	if int(U.num(sp.get("level"))) != 0 or sp.get("item") is Dictionary or blessed(ch) != "potent":
		return false
	return str(sp.get("source", "")) == "Cleric" or "Cleric" in U.ag(load("res://core/srd_spells.gd").find(str(sp.get("name", "")), "2024" if Edition.is_2024(ch) else "2014"), "classes")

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
