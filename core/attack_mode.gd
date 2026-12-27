# An attack roll's advantage or disadvantage from conditions and distance, as the free rules have it
# (SRD 5.1 and 5.2 agree on these). Found at the live tablet test, 2026-12-09: a goblin's shortbow
# at a prone Eri, 4 squares away, rolled one d20 (it should have had disadvantage). For the DM's
# monster card (ui/dm_card.gd), once its look is picked (mockups/shots/app/attack-conditions-options.png).
#   att, tgt: the attacker's and the target's conditions (names, or {n}/{name} as the fight and the
#   sheets keep them); gap: squares between them (1 = side by side, 5 ft.); ranged: a ranged attack.
#   who: the target's name, for the reasons. ex: {exhaustion: the attacker's level, rules: "2014" or
#   "2024", foe_near: a ranged attacker has an enemy within 5 ft. of it, adv_more: more reasons for
#   advantage, from its traits (Pack Tactics: an ally of it next to the target), dis_more: more for
#   disadvantage (a ranged attack past its normal range), grappler: who holds it (2024's Grappled), when
#   known, by_target: that's the target, no_see: why the attacker can't see the target in this light (core/sight.gd;
#   "" it can), not_seen: why the target can't see the attacker, unseen: it can't for another reason, said elsewhere}
# Returns {mode: 1 advantage, -1 disadvantage, 0 neither (or both, which cancel), adv: [why…],
#   dis: [why…], crit: a hit is a critical hit (paralyzed or unconscious, within 5 ft.),
#   minus: what exhaustion takes off the roll (2024: 2 a level)}.
extends RefCounted

# The attacker's own conditions that give it disadvantage.
const ATT_DIS := {"Blinded": "it can't see", "Frightened": "it's frightened (while it can see what scares it)",
	"Aversion To Fire": "it took fire damage (Aversion to Fire)", "Poisoned": "it's poisoned", "Prone": "it's prone", "Restrained": "it's restrained"}
# The target's conditions that give attacks against it advantage (Prone is by distance, below).
const TGT_ADV := {"Blinded": "%s can't see", "Paralyzed": "%s is paralyzed", "Petrified": "%s is petrified",
	"Restrained": "%s is restrained", "Stunned": "%s is stunned", "Reckless": "%s attacks recklessly", "Unconscious": "%s is unconscious"}

# These end what Dodge does: Incapacitated, or a Speed of 0.
const STILL := ["Incapacitated", "Stunned", "Paralyzed", "Petrified", "Unconscious", "Grappled", "Restrained"]

# A creature's Exhaustion in the fight is a condition with its level in the name, "Exhaustion 3" (an older app shows it and
# counts nothing): the level, 0 without it. A player's is on their sheet (core/play.gd exhaustion).
static func tired(conds: Array) -> int:
	return names(conds).reduce(func(most, n): return maxi(most, str(n).get_slice(" ", 1).to_int()) if str(n).begins_with("Exhaustion ") else most, 0)

# What ends a Dodge is on it (t: names): 2014's Exhaustion 5 is a Speed of 0 too.
static func still(t: Array) -> bool:
	return t.any(func(n): return n in STILL) or (tired(t) >= 5 and load("res://core/monsters.gd").table_year() != "2024")

static func names(conds: Array) -> Array:
	var out := []
	for c in conds:
		var n := str(c.get("n", c.get("name", ""))) if c is Dictionary else str(c)
		if n != "":
			out.append(n.strip_edges().capitalize())
	return out

static func mode(att: Array, tgt: Array, gap: int, ranged: bool, who := "the target", ex := {}) -> Dictionary:
	var a := names(att)
	var t := names(tgt)
	var adv := []
	var dis := []
	for n in a:
		if ATT_DIS.has(n):
			dis.append(ATT_DIS[n])
	# 2024: "Disadvantage on attack rolls against any target other than the grappler" (2014's Grappled only
	# stops its speed; Duet's night list, 2026-12-24).
	if "Grappled" in a and str(ex.get("rules", "2014")) == "2024" and ex.get("by_target", false) != true:
		dis.append("it's grappled by %s" % str(ex.grappler) if ex.has("grappler") else "it's grappled (unless %s is the one holding it)" % who)
	if "Invisible" in a:
		adv.append("it's invisible")
	for n in t:
		if TGT_ADV.has(n):
			adv.append(TGT_ADV[n] % who)
	# Unconscious is Prone too, both years: beyond 5 ft. its advantage and Prone's disadvantage cancel
	# (SRD 5.1 and 5.2.1; the review, 2026-12-15: a downed character is Unconscious and Prone now).
	if "Prone" in t:
		if gap <= 1:
			adv.append("%s is prone, within 5 ft." % who)
		else:
			dis.append("%s is prone, more than 5 ft. away" % who)
	if "Invisible" in t:
		dis.append("%s is invisible" % who)
	# In the dark (core/sight.gd): once, when neither Blinded nor Invisible is why already.
	var no_see := str(ex.get("no_see", ""))
	if no_see != "" and not ("Blinded" in a or "Invisible" in t):
		dis.append(no_see)
	var not_seen := str(ex.get("not_seen", ""))
	if not_seen != "" and not ("Invisible" in a or "Blinded" in t):
		adv.append(not_seen)
	# Dodge: "if you can see the attacker", and lost while Incapacitated or at Speed 0 (both years).
	if "Dodging" in t and not ("Invisible" in a or "Blinded" in t or not_seen != "" or ex.get("unseen", false) == true) and not still(t):
		dis.append("%s is dodging" % who)
	for why in ex.get("adv_more", []):
		adv.append(str(why))
	for why in ex.get("dis_more", []):
		dis.append(str(why))
	if ranged and ex.get("foe_near", false) == true:
		dis.append("an enemy is within 5 ft. of it")
	var lvl := int(ex.get("exhaustion", 0))
	var minus := 0
	if lvl > 0:
		if str(ex.get("rules", "2014")) == "2024":
			minus = 2 * lvl  # 2024: d20 tests take 2 a level
		elif lvl >= 3:
			dis.append("exhaustion %d" % lvl)  # 2014: level 3 and up
	var m := 0
	if adv.size() and not dis.size():
		m = 1
	elif dis.size() and not adv.size():
		m = -1
	var crit: bool = gap <= 1 and ("Paralyzed" in t or "Unconscious" in t)
	return {"mode": m, "adv": adv, "dis": dis, "crit": crit, "minus": minus}

# One line for the card: "Disadvantage: Eri is prone, more than 5 ft. away." or both, cancelled.
static func said(r: Dictionary) -> String:
	if int(r.mode) == 1:
		return "Advantage: %s." % "; ".join(r.adv)
	if int(r.mode) == -1:
		return "Disadvantage: %s." % "; ".join(r.dis)
	if r.adv.size() and r.dis.size():
		return "Advantage and disadvantage cancel out (%s; %s)." % ["; ".join(r.adv), "; ".join(r.dis)]
	return ""
