# A paladin's Lay on Hands (the user's list, 2026-12-22: a tap only took a point off the pool, and
# healed nobody). A pool of 5 × your paladin level, back after a long rest.
# SRD 5.1: "As an action, you can touch a creature and draw power from the pool to restore a number of
#   hit points to that creature, up to the maximum amount remaining in your pool. Alternatively, you
#   can expend 5 hit points from your pool of healing to cure the target of one disease or neutralize
#   one poison affecting it. You can cure multiple diseases and neutralize multiple poisons with a
#   single use … This feature has no effect on undead and constructs."
# SRD 5.2: "As a Bonus Action, you can touch a creature (which could be yourself) … You can also expend
#   5 Hit Points from the pool of healing power to remove the Poisoned condition from the creature;
#   those points don't also restore Hit Points to the creature." Level 14, Restoring Touch: "Blinded,
#   Charmed, Deafened, Frightened, Paralyzed, or Stunned. You must expend 5 Hit Points … for each".
# The window is ui/lay_hands.gd; the heal goes the way every other does (core/heal_to.gd give).
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")

const COST := 5  # for each thing it ends
const REACH := 5
const DISEASE := "a disease"  # 2014's; the app keeps no diseases, so it's only said and written down
# What the Restorations and their like take off besides conditions (core/srd_spells.gd RESTORES). A level of
# exhaustion and a lowered maximum come off the sheet; the others the app doesn't keep, so they're only said and
# written down.
const TIRED := "a level of exhaustion"
const LOWERED := "a lowered hit point maximum"  # this one the sheet has too (core/play.gd hp_cuts)
const SAID := [DISEASE, "a curse", "a lowered ability score", LOWERED]
const RESTORING := ["Blinded", "Charmed", "Deafened", "Frightened", "Paralyzed", "Stunned"]

static func is_name(n: String) -> bool:
	return n.to_lower().strip_edges().begins_with("lay on hands")

# Its pool on the sheet (made here, the PDF's, D&D Beyond's "Lay on Hands: Healing Pool"); {} without one.
static func pool(ch: Dictionary) -> Dictionary:
	for tr in Play.trackers(ch):
		if str(tr.kind) == "resource" and is_name(str(tr.name)) and int(tr.max) > 0:
			return tr
	return {}

static func left(ch: Dictionary) -> int:
	var tr := pool(ch)
	return maxi(0, int(tr.max) - int(tr.used)) if not tr.is_empty() else 0

# What it takes of a turn: "bonus" by the 2024 rules, "action" by 2014's.
static func turn(ch: Dictionary) -> String:
	return "bonus" if Edition.is_2024(ch) else "action"

# What it can end, 5 points each, by the sheet's rules.
static func cures(ch: Dictionary) -> Array:
	if not Edition.is_2024(ch):
		return ["Poisoned", DISEASE]
	return ["Poisoned"] + (RESTORING if Effects.class_level(ch, "Paladin") >= 14 else [])

static func cost(n: int, cure: Array) -> int:
	return maxi(0, n) + COST * cure.size()

# What came with a message: known names only, each once.
static func clean(cure) -> Array:
	var out := []
	if cure is Array:
		for c in cure:
			if (str(c) in RESTORING or str(c) in ["Poisoned", "Petrified", TIRED] or str(c) in SAID) and not str(c) in out:
				out.append(str(c))
	return out

# "ends Poisoned and Frightened", "cures a disease", "" for none.
static func words(cure: Array) -> String:
	var ends := cure.filter(func(c): return c != DISEASE and c != TIRED)
	var parts := []
	if ends.size():
		parts.append("ends " + (str(ends[0]) if ends.size() == 1 else ", ".join(ends.slice(0, -1)) + " and " + str(ends[-1])))
	if DISEASE in cure:
		parts.append("cures " + DISEASE)
	if TIRED in cure:
		parts.append("takes off " + TIRED)
	return ", ".join(parts)

# Why it does nothing for this one (core/heal_to.gd targets), or "".
static func why_not(ch: Dictionary, tg: Dictionary) -> String:
	if str(tg.get("kind", "me")) == "me":
		return Play.heal_blocked(ch)
	if str(tg.get("state", "")) == "dead":
		return "%s is dead: healing can't bring them back." % str(tg.get("name", "?"))
	if str(tg.get("kind", "")) == "token" and not Edition.is_2024(ch):
		var ty := str(load("res://core/monsters.gd").of(tg.get("tk", {})).get("type", "")).to_lower()
		if ty.begins_with("undead") or ty.begins_with("construct"):
			return "It has no effect on undead and constructs (%s)." % str(tg.get("name", "?"))
	return ""

# Doing it: n hit points and what it ends, for one of the targets. {} when it can't (nothing asked, too
# few points left, or why_not), and then nothing is spent. Else {line, id, healed, saves, cured (your own
# conditions it ended), key, cost, what ("Lay on Hands to Eri")}.
static func use(net, ch: Dictionary, tg: Dictionary, n: int, cure := []) -> Dictionary:
	cure = clean(cure).filter(func(c): return c in cures(ch))
	n = maxi(0, n)
	var tr := pool(ch)
	var c := cost(n, cure)
	if tr.is_empty() or c <= 0 or c > left(ch) or why_not(ch, tg) != "":
		return {}
	Play.set_used(ch, str(tr.key), int(tr.used) + c)
	var g: Dictionary = load("res://core/heal_to.gd").give(net, ch, tg, n, "Lay on Hands", "", cure)
	g["key"] = str(tr.key)
	g["cost"] = c
	g["what"] = "Lay on Hands" + ("" if str(tg.get("kind", "me")) == "me" else " to " + str(tg.get("name", "?")))
	# Kept, so the DM's Undo of it gives the points back, and the action (core/table_net.gd _heal_back_in).
	if net != null and str(net.role) != "" and str(g.get("id", "")) != "":
		net.heal_spent_keep(str(g.id), str(g.what), {"pool": str(tr.key), "n": c}, turn(ch))
	return g

# The conditions of `cure` this sheet has come off. Which ones did.
static func end_on(ch: Dictionary, cure: Array) -> Array:
	var out := []
	for c in cure:
		if c == TIRED:
			if Play.exhaustion(ch) > 0:
				Play.set_exhaustion(ch, Play.exhaustion(ch) - 1)
				out.append(c)
		elif c == LOWERED:
			if Play.hp_uncut_all(ch):
				out.append(c)
		elif not c in SAID and Play.has_condition(ch, c):
			Play.set_condition(ch, c, false)
			out.append(c)
	return out

# On again: the DM's Undo, or "Not used after all". cured: what end_on said it ended.
static func back_on(ch: Dictionary, cured: Array) -> void:
	for c in cured:
		if str(c) == TIRED:
			Play.set_exhaustion(ch, Play.exhaustion(ch) + 1)
		elif str(c) == LOWERED:
			Play.hp_recut(ch)
		else:
			Play.set_condition(ch, str(c), true)
