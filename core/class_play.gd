extends RefCounted
# What class features add to a roll in play (SRD section 3, 2026-12-24, docs/srd/03-barbarian-bard-cleric.md):
#   Divine Strike     a cleric's, once on each of your turns: 1d8 more on a weapon's hit, 2d8 at 14.
#   Frenzy            2024's Berserker: as many d6 as Rage's damage bonus, once a turn, with Reckless Attack.
#   Indomitable Might a barbarian 18: a Strength check's total is never under the score (2024: saves too).
# All three were only words on the sheet. The sheet rolls them (ui/sheet.gd _rider_roll, _d20). A Rage's own
# (Mindless, Relentless, Persistent) are in core/effects.gd and core/play.gd, the healing in core/heal_to.gd.

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")

static func _named(ch: Dictionary, words: String) -> Dictionary:
	for f in U.ag(ch, "features"):
		if f is Dictionary and str(f.get("name", "")).contains(words):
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
		var m := RegEx.create_from_string("(?i)extra 1d8 (\\w+) damage").search(str(_named(ch, "Divine Strike").get("description", "")))
		if m != null:
			typ = m.get_string(1).to_lower()
	return {"dice": "2d8" if Effects.class_level(ch, "Cleric") >= 14 else "1d8", "type": typ}

# 2024's Frenzy (SRD 5.2, Berserker 3): "If you use Reckless Attack while your Rage is active, you deal extra
# damage to the first target you hit on your turn with a Strength-based attack": as many d6 as Rage's damage
# bonus, of the weapon's or Unarmed Strike's type. by_str: this attack uses Strength. The dice, or "".
static func frenzy(ch: Dictionary, a: Dictionary, by_str: bool) -> String:
	if not by_str or not (str(a.get("kind", "")) in ["weapon", "unarmed"]) or not Edition.is_2024(ch) or not Effects.has_feature(ch, "Frenzy"):
		return ""
	return "%dd6" % Effects.rage_bonus(ch) if Effects.is_on(ch, "Rage") and Effects.is_on(ch, "Reckless Attack") else ""

# Indomitable Might (Barbarian 18): "If your total for a Strength check is less than your Strength score, you
# can use that score in place of the total" (SRD 5.1); 2024's for a Strength saving throw too. The score it
# can't go under, or 0.
static func might(ch: Dictionary, kind: String, ab: String) -> int:
	if ab != "str" or not (kind == "check" or (kind == "save" and Edition.is_2024(ch))) or not Effects.has_feature(ch, "Indomitable Might"):
		return 0
	return int(load("res://core/engine.gd").compute(ch).abilities.str.score)
