# What some traits of a species, and some feats, do in play (SRD section 2 read side by side with the
# code, 2026-12-24): the sheet had their words and a counter, the dice never heard of them.
#   Grappler         advantage on attack rolls against a creature you hold (both years; 2014 only while
#                    Strength is 13 or more). 2024's Fast Wrestler: one your size or smaller costs no
#                    extra feet to bring along (core/reminders.gd holds).
#   Savage Attacker  2024: once a turn, a weapon's damage dice rolled twice, the better kept.
#   Alert            2024: right after the roll, your initiative for a willing ally's (core/fight.gd swap_init).
#   ON_HIT           a goliath's gift on a hit: asked once the DM's device says it hit (ui/sheet.gd _gift).
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")

# dice, type: more damage, doubled on a critical hit. mast: what the DM's device does with it, as a
# weapon's mastery (ui/hit_card.gd _mast_apply): Slow (10 ft less until your next turn), Tumble (Prone, a
# Large or smaller creature, no save).
const ON_HIT := {
	"Fire's Burn": {"dice": "1d10", "type": "fire", "does": "1d10 more fire damage"},
	"Frost's Chill": {"dice": "1d6", "type": "cold", "mast": "Slow", "does": "1d6 more cold damage, and 10 ft less speed until your next turn"},
	"Hill's Tumble": {"mast": "Tumble", "does": "it falls prone (Large or smaller)"},
}

# Every goliath's gift by its giant (SRD 5.2, Giant Ancestry; 2014's goliaths have Stone's Endurance).
const GIANT := ["Cloud's Jaunt", "Fire's Burn", "Frost's Chill", "Hill's Tumble", "Stone's Endurance", "Storm's Thunder"]

# A gift's own name in a sheet's ("Storm’s Thunder (Storm Giant)"); any other name as it is.
static func name_of(n: String) -> String:
	for g in GIANT:
		if g in _plain(n):
			return g
	return n

static func has_gift(ch: Dictionary) -> bool:
	return U.ag(ch, "features").any(func(f): return f is Dictionary and name_of(str(f.get("name", ""))) in GIANT)

static func _plain(n: String) -> String:
	return n.replace("’", "'")

static func has_feat(ch: Dictionary, name: String) -> bool:
	return U.ag(ch, "features").any(func(f): return f is Dictionary and _plain(str(f.get("name", ""))) == name)

# Whether Grappler counts now: 2014, "If your Strength is reduced below 13 somehow … you can't benefit from
# the Grappler feat until your Strength is restored" (SRD 5.1); 2024 has no such words.
static func grappler(ch: Dictionary) -> bool:
	if ch.is_empty() or not has_feat(ch, "Grappler"):
		return false
	return Edition.is_2024(ch) or int(load("res://core/engine.gd").compute(ch).abilities.str.score) >= 13

# 2024's Savage Attacker with this attack ("when you hit a target with a weapon": not an unarmed strike, nor a beast's bite in
# Wild Shape, as 2024's Rage reads it: core/engine.gd).
static func savage(ch: Dictionary, a: Dictionary) -> bool:
	return Edition.is_2024(ch) and str(a.get("kind", "")) == "weapon" and not a.has("beast") and has_feat(ch, "Savage Attacker")

# 2024's Alert, Initiative Swap (SRD 5.2 p. 87): who with, core/fight.gd swap_with.
static func swaps_init(ch: Dictionary) -> bool:
	return Edition.is_2024(ch) and has_feat(ch, "Alert")

# The goliath's gift this character has for a hit, with a use left: {name, key (its counter), left, and
# ON_HIT's}. {} without. By the counter's name, or the feature's (D&D Beyond: "Giant Ancestry" counts for the
# gift picked, "Fire's Burn (Fire Giant)").
static func on_hit(ch: Dictionary) -> Dictionary:
	if ch.is_empty():
		return {}
	for g in ON_HIT:
		var tr := counter(ch, g)
		if not tr.is_empty():
			var left := maxi(0, int(tr.max) - int(tr.used))
			return {"name": g, "key": str(tr.key), "left": left}.merged(ON_HIT[g]) if left > 0 else {}
	return {}

# The counter of a gift: its own, else the Giant Ancestry one when the sheet has the gift. {} for none.
static func counter(ch: Dictionary, gift: String) -> Dictionary:
	var trs: Array = load("res://core/play.gd").trackers(ch).filter(func(x): return str(x.get("kind", "")) == "resource" and int(x.get("max", 0)) > 0)
	for tr in trs:
		if gift in _plain(str(tr.name)):
			return tr
	if U.ag(ch, "features").any(func(f): return f is Dictionary and gift in _plain(str(f.get("name", "")))):
		for tr in trs:
			if str(tr.name).begins_with("Giant Ancestry"):
				return tr
	return {}
