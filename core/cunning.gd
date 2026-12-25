# 2024's Cunning Strike (Rogue 5; the user's pick A, 2026-12-25: mockups/shots/app/srd-4-6-options-cunning-strike.jpg):
# "When you deal Sneak Attack damage, you can add one of the following Cunning Strike effects. Each effect has a die
# cost, which is the number of Sneak Attack damage dice you must forgo … You remove the die before rolling, and the
# effect occurs immediately after the attack's damage is dealt." SRD 5.2, both the words and the costs:
#   Poison 1d6    a CON save or Poisoned for 1 minute, the save again at the end of each of its turns. A Poisoner's Kit
#                 on your person.
#   Trip 1d6      Large or smaller: a DEX save or Prone.
#   Withdraw 1d6  up to half your Speed, no Opportunity Attacks.
#   Stealth Attack 1d6 (Thief 9, Supreme Sneak)  still hidden, "if you end the turn behind Three-Quarters Cover or
#                 Total Cover".
#   Devious Strikes (14)  Daze 2d6: a CON save, or on its next turn it moves or takes an action or a Bonus Action, one
#                 of the three. Knock Out 6d6: a CON save or Unconscious for 1 minute or until any damage, the save
#                 again at the end of each of its turns. Obscure 3d6: a DEX save or Blinded until the end of its next turn.
# Level 11 (Improved Cunning Strike): up to two at once. The DC: 8 + Dexterity + proficiency.
# Asked on the hit's card before the dice are rolled (ui/cunning.gd; ui/sheet.gd _sneak_ask); the saves are the DM's
# device's (ui/after_hit.gd apply, with core/after_hit.gd's SAVE).
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const AfterHit := preload("res://core/after_hit.gd")

# p: what goes to the DM's device (core/after_hit.gd SAVE), "" on its save for what's the rogue's own.
const ALL := [
	{"p": "Poison", "t": "Poison", "cost": 1, "from": "Cunning Strike"},
	{"p": "Trip", "t": "Trip", "cost": 1, "from": "Cunning Strike"},
	{"p": "Withdraw", "t": "Withdraw", "cost": 1, "from": "Cunning Strike"},
	{"p": "Stealth", "t": "Stealth Attack", "cost": 1, "from": "Supreme Sneak"},
	{"p": "Dazed", "t": "Daze", "cost": 2, "from": "Devious Strikes"},
	{"p": "Knock", "t": "Knock Out", "cost": 6, "from": "Devious Strikes"},
	{"p": "Obscure", "t": "Obscure", "cost": 3, "from": "Devious Strikes"}]

static func on(ch: Dictionary) -> bool:
	return not ch.is_empty() and Edition.is_2024(ch) and Play.sneak_dice(ch) > 0 and Effects.has_feature(ch, "Cunning Strike")

static func most(ch: Dictionary) -> int:
	return 2 if Effects.has_feature(ch, "Improved Cunning Strike") else 1

static func dc(ch: Dictionary) -> int:
	var c: Dictionary = Rules.compute(ch)
	return 8 + int(c.get("profBonus", 2)) + int(c.abilities.dex.mod)

static func kit(ch: Dictionary) -> bool:
	return U.ag(ch, "items").any(func(it): return it is Dictionary and str(it.get("name", "")).to_lower().replace("’", "'").contains("poisoner's kit") and int(U.num(it.get("quantity", 1))) > 0)

# Half your Speed, in feet: none while it's 0 (Grappled, Restrained…).
static func half(ch: Dictionary) -> int:
	if Play.speed_zero(ch) != "":
		return 0
	return int(load("res://core/fight.gd").turn_kit(ch, Rules.compute(ch)).walk) / 2

# What this rogue can add: [{p, t (its button), cost, save, dc, y24, ft (Withdraw's), no (why it can't be, "": it can)}].
# at: {big: it's Huge or larger, off: not their own turn, in a fight, still: Steady Aim, Speed 0 until the turn ends}. Only what their dice can pay for.
static func options(ch: Dictionary, at := {}) -> Array:
	var out := []
	if not on(ch):
		return out
	var n := Play.sneak_dice(ch)
	for x in ALL:
		if int(x.cost) > n or not Effects.has_feature(ch, str(x.from)):
			continue
		var o := {"p": x.p, "t": x.t, "cost": x.cost, "save": str(AfterHit.SAVE.get(x.p, "")), "dc": dc(ch), "y24": true, "no": ""}
		match str(x.p):
			"Poison":
				if not kit(ch):
					o.no = "Poison needs a Poisoner's Kit in your Gear."
			"Trip":
				if at.get("big", false) == true:
					o.no = "It's too big to trip."
			"Withdraw":
				o["ft"] = half(ch) if not at.get("still", false) else 0
				if at.get("off", false) == true:
					o.no = "Withdraw is for your own turn here. Your DM can move you half your Speed."
				elif int(o.ft) <= 0:
					o.no = "You can't move, so no Withdraw."
		out.append(o)
	return out

static func cost(picks: Array) -> int:
	return picks.reduce(func(sum, o): return int(sum) + int(o.cost), 0)

# "3d6", twice as many on a critical hit; "" for none left.
static func dice(n: int, crit := false) -> String:
	return "%dd6" % (n * (2 if crit else 1)) if n > 0 else ""

# What one does, in a sentence for the card.
static func does(o: Dictionary) -> String:
	var save := "a %s save against your DC %d" % [str(o.save).to_upper(), int(o.dc)]
	match str(o.p):
		"Poison": return "Poison: %s, or it's Poisoned for a minute. It saves again as each of its turns ends." % save
		"Trip": return "Trip: %s, or it falls Prone. Large or smaller." % save
		"Withdraw": return "Withdraw: right after the damage, walk up to %d ft. Nobody gets an opportunity attack." % int(o.get("ft", 0))
		"Stealth": return "Stealth Attack: you stay hidden, if you end your turn behind three-quarters or total cover."
		"Dazed": return "Daze: %s, or on its next turn it only moves, or takes an action, or a bonus action." % save
		"Knock": return "Knock Out: %s, or it's Unconscious for a minute. Any damage wakes it, and it saves again as each of its turns ends." % save
		"Obscure": return "Obscure: %s, or it's Blinded until its next turn ends." % save
	return ""

# What was added, short, for the attack's lines and History: "Trip: DEX save DC 15 or Prone".
static func line(o: Dictionary) -> String:
	match str(o.p):
		"Withdraw": return "Withdraw: up to %d ft with no opportunity attacks" % int(o.get("ft", 0))
		"Stealth": return "Stealth Attack: still hidden behind three-quarters or total cover"
	return "%s: %s save DC %d or %s" % [str(o.t), str(o.save).to_upper(), int(o.dc), {"Poison": "Poisoned", "Trip": "Prone", "Dazed": "Dazed", "Knock": "Unconscious", "Obscure": "Blinded"}.get(str(o.p), "")]
