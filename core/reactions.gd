# Reactions a character could take when hit (the user, 2026-12-07: "I forget they exist and never
# use the reactions"). The hit card (ui/hit_card.gd) shows them in gold for 8 seconds; a tap spends
# the slot or use, rolls what can be rolled, and sends it to the DM, who resolves it.
# Known ones say what they do; anything else that's a reaction and talks about being hit or taking
# damage gets a plain button that tells the DM. Homebrew can't be planned for, and needn't be.
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Effects := preload("res://core/effects.gd")
const ItemPlay := preload("res://core/item_play.gd")
const ItemRules := preload("res://core/item_rules.gd")
const Gifts := preload("res://core/gifts.gd")
const Lasting := preload("res://core/lasting.gd")
const Again := preload("res://core/again.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

# What each known reaction does. effect:
#   rebuke: damage back at the attacker, a save for half (dice: at the lowest level; up: per level above)
#   shield: +5 AC against the attack, which may now miss (the DM undoes the damage), and on the
#     caster until the start of their next turn (core/item_play.gd turn_start); no damage from
#     Magic Missile (it's offered against one too)
#   halve: half the damage (the DM gives the rest back)
#   tell: the DM is told, with a roll when there is one
const KNOWN := {
	# "In response to being damaged by a creature within 60 feet of you that you can see" (both years).
	"Hellish Rebuke": {"effect": "rebuke", "dice": "2d10", "up": "1d10", "type": "fire", "save": "Dexterity", "within": 60, "sees": true},
	"Shield": {"effect": "shield"},
	"Absorb Elements": {"effect": "halve", "types": ["acid", "cold", "fire", "lightning", "thunder"]},
	"Uncanny Dodge": {"effect": "halve", "sees": true},  # "an attacker that you can see" (both years; Duet's SRD gaps, 2026-12-20, #19)
	"Superior Hunter's Defense": {"effect": "halve", "guard": true},  # 2024's: that type halved for the rest of the turn too
	"Wrath of the Storm": {"effect": "rebuke", "dice": "2d8", "type": "lightning or thunder", "save": "Dexterity"},
	# The damage drops by 1d10 + DEX + monk level (Duet's SRD gaps, 2026-12-20, #16: only told, never
	# taken off). 2014: a ranged weapon attack; 2024: an attack roll's Bludgeoning, Piercing or
	# Slashing (any type with Deflect Energy, Monk 13).
	"Deflect Missiles": {"effect": "reduce", "roll": "1d10", "plus": "dex", "monk": true, "ranged": true},
	"Deflect Attacks": {"effect": "reduce", "roll": "1d10", "plus": "dex", "monk": true, "types": ["bludgeoning", "piercing", "slashing"]},
	"Parry": {"effect": "tell", "why": "the damage drops by a superiority die + DEX"},
	"Warding Flare": {"effect": "tell", "why": "disadvantage on the attack, if it isn't too late"},
	"Defensive Duelist": {"effect": "tell", "why": "proficiency bonus to AC against this attack"},
	# Both years: "reduce any falling damage you take by an amount equal to five times your monk level" (SRD 5.1 p. 27, 5.2 p. 51).
	"Slow Fall": {"effect": "reduce", "times": 5, "monk": true, "fall": true},
	"Stone's Endurance": {"effect": "reduce", "roll": "1d12", "plus": "con"},
	# A goliath's (SRD 5.2): "When you take damage from a creature within 60 feet of you, you can take a
	# Reaction to deal 1d8 Thunder damage to that creature": no save.
	"Storm's Thunder": {"effect": "rebuke", "dice": "1d8", "type": "thunder", "save": "", "within": 60},
}
# These answer damage already taken, so a hit that knocked you out leaves nobody to take them. All the others come before
# the damage: they're about the hit itself (Shield, Uncanny Dodge, Deflect), or take some of it off (Absorb Elements,
# Superior Hunter's Defense, Stone's Endurance, Slow Fall).
const AFTER := ["Hellish Rebuke", "Storm's Thunder", "Retaliation"]
# Reactions that aren't about being hit: never on the hit card (the DM's call for a roll and
# Reactions button cover them, the user, 2026-12-07). Cutting Words has its own rows there (cutting).
const NOT_HIT := ["Counterspell", "Feather Fall", "Silvery Barbs", "Opportunity Attack", "Protection", "Sentinel",
	"Interception", "Cutting Words", "Soul of Vengeance", "Gift of Alacrity", "Zephyr Strike"]

static func _hit_words(text: String) -> bool:
	var s := text.to_lower()
	return "reaction" in s and ("you are hit" in s or "hits you" in s or "you take damage" in s or "damages you" in s or "you are damaged" in s or "taking damage" in s)

# The reactions this character could take now, for this hit: [{name, effect, kind: "spell" |
# "feature", i (the spell's index), cost (a short text), ...KNOWN's fields}]. Spells need a slot
# (or a use) left; features with uses need one left. dmg_type: the hit's ("" if unknown).
# Only against an attack roll: no use against a save (a breath, a trap; found 2026-12-09: Shield was
# offered against a dragon's Poison Breath).
const ATTACK_ONLY := ["Shield", "Uncanny Dodge", "Deflect Missiles", "Deflect Attacks", "Parry", "Warding Flare", "Defensive Duelist"]

# The hit is Magic Missile: a player's (its attack's name) or the DM's Hurt with "Magic Missile"
# typed as what it is (its from). Shield is taken against it too (both years).
static func magic_missile(h: Dictionary) -> bool:
	return "magic missile" in (str(h.get("attack", "")) + " " + str(h.get("from", ""))).to_lower()

# h: the hit, when known: a save (save_ab) rules out ATTACK_ONLY; the DM's call for a save that isn't
# a monster's (a trap, a fall: ask without from_card) has no creature to rebuke.
static func for_hit(ch: Dictionary, dmg_type := "", h := {}) -> Array:
	var out := []
	var seen := {}
	# Down already, or Incapacitated (Stunned, Paralyzed…): no reactions (seen on the Lenovo,
	# 2026-12-15: Shield offered to Eri at 0 HP). Unconscious only from this hit (it took them from
	# above 0 to 0) still counts as able: the reaction comes before the damage (but AFTER's).
	if (h.has("hp_was") and int(h.hp_was) <= 0) or h.get("image", false) == true:  # (Mirror Image: a duplicate was hit)
		return out
	if Lasting.no_react(Play.conditions(ch)) != "":
		return out  # the Slow spell and its kin: no reactions
	var cant := Play.cant_act(ch)
	if cant != "" and not (cant == "Unconscious" and int(h.get("hp_was", 0)) > 0 and int(h.get("hp", 1)) <= 0):
		return out
	# ft, unseen: how far off it is and whether it's out of sight, as the DM's map has it (ui/dm_card.gd seen_from); an older
	# app says no distance.
	var blind: bool = Play.has_condition(ch, "Blinded") or h.get("unseen", false) == true
	var fell: bool = Play.death_state(ch) != ""
	# It came to nothing (saved with Evasion, immune): no damage taken to answer, or to take some off. What temporary hit
	# points took counts (Duet's list, 2026-12-31, M2). Wrath of the Storm answers the hit itself.
	var unhurt: bool = h.has("taken") and int(h.taken) <= 0
	var no_use := func(n: String, k: Dictionary) -> bool:
		return (unhurt and (n in AFTER or str(k.get("effect", "")) in ["halve", "reduce"])) or (fell and n in AFTER) or (n == "Retaliation" and ItemPlay.cloud(ch)) or (k.get("sees", false) and blind) or int(h.get("ft", 0)) > int(k.get("within", 9999))
	# The DM's Hurt (a trap, a fall: ui/hurt_heal.gd sends no attack and no roll) isn't an attack:
	# no Shield, Uncanny Dodge or Parry (seen the same night).
	var save: bool = str(h.get("save_ab", "")) != "" or h.get("is_save", false) == true \
		or (h.has("attack") and str(h.attack) == "" and int(h.get("roll", 0)) == 0) \
		or h.get("no_attack", false) == true or magic_missile(h)  # (a spell that rolls no attack; Duet's list, 2026-12-29, #7)
	var no_creature: bool = (h.get("ask", false) == true and h.get("from_card", false) != true) or h.has("fall")
	# Shield's +5 AC can't turn this hit into a miss: a crit, or the roll beats the AC by 5 or more.
	var roll := int(h.get("roll", 0))
	var ac := int(h.get("ac", 0))
	var mm := magic_missile(h)
	var shield_late: bool = not mm and (h.get("crit", false) == true or (roll > 0 and ac > 0 and roll >= ac + 5))
	# Raging, or in armour without its training (core/item_rules.gd; Duet's SRD gaps, 2026-12-20, #22:
	# Shield was offered in chain mail a wizard isn't trained for): no spells, reactions too.
	var spells: Array = U.ag(ch, "spells") if Effects.no_casting(ch) == "" and ItemRules.untrained(ch, [], true) == "" else []
	for i in spells.size():
		var sp: Dictionary = spells[i]
		var name := str(sp.get("name", ""))
		if seen.has(name) or name in NOT_HIT or not ("reaction" in str(sp.get("castingTime", "")).to_lower()):
			continue
		if not sp.get("prepared", false):
			continue  # prepared, always prepared, known (D&D Beyond's import works it out)
		if Effects.no_casting(ch, name, sp) != "":
			continue  # in a beast's shape with Beast Spells: this one can't be cast there; nor one with words in a Silence
		if Play.Materials.why_not(ch, sp) != "":
			continue  # this table asks for its material, and there's none
		var k: Dictionary = KNOWN.get(name, {})
		if k.is_empty() and not _hit_words(str(sp.get("description", ""))):
			continue
		if k.get("effect", "") == "skip" or no_use.call(name, k) or not _type_ok(k, dmg_type) or (save and name in ATTACK_ONLY and not (mm and name == "Shield")) or (no_creature and k.get("effect", "") == "rebuke") or (shield_late and k.get("effect", "") == "shield"):
			continue
		var lv := Play.quick_level(ch, i)
		if lv < 0:
			# Its own level spent: a reaction has no time to open the spell, so the lowest higher slot
			# left (Duet's classes check, 2026-12-17: Shield vanished with level 2 slots left).
			for o in Play.cast_options(ch, i):
				if int(o.left) > 0:
					lv = int(o.level)
					break
		if lv < 0:
			continue  # no slot or use left
		var e := k.duplicate()
		if e.is_empty():
			e = {"effect": "tell", "why": ""}
		e["name"] = name
		e["kind"] = "spell"
		e["i"] = i
		e["level"] = lv
		e["cost"] = _spell_cost(ch, i, lv)
		out.append(e)
		seen[name] = true
	for f in U.ag(ch, "features"):
		var name: String = Gifts.name_of(str(f.get("name", "")))  # D&D Beyond's "Storm’s Thunder (Storm Giant)" too
		if seen.has(name) or name in NOT_HIT or (name.begins_with("Giant Ancestry") and Gifts.has_gift(ch)):
			continue
		var k: Dictionary = KNOWN.get(name, {})
		if k.is_empty() and not _hit_words(str(f.get("description", ""))):
			continue
		if name == "Deflect Attacks" and U.ag(ch, "features").any(func(x): return x is Dictionary and str(x.get("name", "")) == "Deflect Energy"):
			k = k.duplicate()
			k.erase("types")  # Deflect Energy: any damage type
		if k.get("effect", "") in ["skip", "rebuke"] and not (name in ["Wrath of the Storm", "Storm's Thunder"]) or not _type_ok(k, dmg_type):
			continue
		if k.get("fall", false) and (not h.has("fall") or int(h.get("taken", 0)) <= 0):
			continue
		# A ranged weapon attack only (2014 Deflect Missiles): not a melee one. Unknown kind: offered.
		# Nor a spell's (a barbed devil's Hurl Flame).
		if k.get("ranged", false) and (str(h.get("kind", "")) == "melee" or h.get("spell_hit", false) == true):
			continue
		if no_use.call(name, k):
			continue
		if name == "Superior Hunter's Defense" and Play._rules(ch) != "2024":
			continue  # (2014's is a choice of others by this name)
		if k.get("guard", false) and h.has("each") and _half_back(h, true) == 0:
			continue  # resistant to all of it already
		if (save and name in ATTACK_ONLY) or (no_creature and k.get("effect", "") == "rebuke"):
			continue
		var res := _resource(ch, name)
		if not res.is_empty() and int(U.num(res.get("used"))) >= int(U.num(res.get("max"))):
			continue
		var e := k.duplicate()
		if e.is_empty():
			e = {"effect": "tell", "why": ""}
		e["name"] = name
		e["kind"] = "feature"
		e["cost"] = ("1 use · %d left" % (int(U.num(res.max)) - int(U.num(res.get("used"))))) if not res.is_empty() else "your reaction"
		out.append(e)
		seen[name] = true
	# Gloves of Missile Snaring (both years): "a ranged weapon attack hits you", 1d10 + your Dexterity modifier less. Unknown kind: offered.
	if not save and str(h.get("kind", "")) != "melee" and h.get("spell_hit", false) != true and _type_ok(KNOWN["Deflect Attacks"], dmg_type) and not ItemRules.wearing(ch, "Gloves of Missile Snaring").is_empty():
		out.append({"name": "Gloves of Missile Snaring", "kind": "feature", "effect": "reduce", "roll": "1d10", "plus": "dex", "cost": "your reaction"})
	if not blind and int(h.get("ft", 0)) <= 60:  # "a creature that you can see within 60 feet of you" (both years)
		out.append_array(cutting(ch, h, true))
	return out

# A Lore bard's Cutting Words on a creature's attack that hit (SRD 5.1 p. 13, 5.2 p. 36): the bard's own die off
# its attack roll, or off its damage roll. h: a hit as sent, or its line in the history (another player's: ui/hit_card.gd
# ally_hit). The attack only while the die can still make it miss: 2014's bard doesn't know yet whether it hits, but
# one that can't change is no use to anyone. A natural 20 hits whatever is taken off; a hit that's critical because
# its target is Paralyzed or Unconscious doesn't (nat20: said by the DM's device; an older one's isn't known: no).
# Only a creature's: a trap has no from_id (ui/hurt_heal.gd). own: the hit is on the bard (for_hit has seen to whether
# they can still act: this very hit may have dropped them).
static func cutting(ch: Dictionary, h: Dictionary, own := false) -> Array:
	var roll := int(h.get("roll", 0))
	if roll <= 0 or str(h.get("from_id", "")) == "" or not Gifts.has_feat(ch, "Cutting Words") or Play.has_condition(ch, "Blinded") or (not own and Play.cant_act(ch) != "") or Lasting.no_react(Play.conditions(ch)) != "":
		return []
	if U.dg(ch, "state").get("hushed", false) == true and not load("res://core/edition.gd").is_2024(ch):
		return []  # inside a Silence nobody hears it: 2014's "immune if it can't hear you"
	var tr := Again._counter(ch, "Bardic Inspiration")
	if tr.is_empty():
		return []
	var die := Again.bard_die(ch)
	var ac := int(h.get("ac", 0))
	var one := {"name": "Cutting Words", "kind": "feature", "effect": "cut", "die": die, "key": str(tr.key)}
	var out := []
	if ac > 0 and roll >= ac and roll - die < ac and h.get("nat20", h.get("crit", false)) != true:
		out.append(one.merged({"off": "attack", "btn": "Cutting Words: the attack", "cost": "−1d%d of its %d vs AC %d" % [die, roll, ac]}))
	if int(h.get("taken", 0)) > 0 and _comes_to(h, int(h.taken)) != _comes_to(h, _taken_less(h, die)):
		out.append(one.merged({"off": "damage", "btn": "Cutting Words: the damage", "cost": "−1d%d · %d Inspiration left" % [die, Again._left(tr)]}))
	return out

# What they'd have taken with n off its damage roll: as resisted as it was. Their own device works it out again from
# all it knows (core/table_net.gd _fix_part).
static func _taken_less(h: Dictionary, n: int) -> int:
	var dealt := int(h.get("taken", 0))
	if h.get("raw") is Array:  # each part as it came, after a save that halved it: as _fix_part works it out
		return mini(dealt, int(Play.hit_left(h.raw, U.ag(h, "halved"), {"cut": n})[0]))
	var full := maxi(1, int(h.get("dmg", dealt)))
	var now := maxi(0, full - n)
	return mini(dealt, now if dealt == full else (now / 2 if dealt == full / 2 else dealt * now / full))

# The damage as dealt, once a save halved it.
static func _dealt(h: Dictionary) -> int:
	return (h.raw as Array).reduce(func(n, p): return n + int(p.n), 0) if h.get("raw") is Array else int(h.get("dmg", h.get("taken", 0)))

# Where that much damage leaves them: [hit points, temporary ones, a failed death save, killed outright]. The same for
# two numbers: less damage changes nothing (they're at 0 either way). An older app's line hasn't got their hit points.
static func _comes_to(h: Dictionary, d: int) -> Array:
	if not h.has("hp_was"):
		return [] if int(h.get("fails", 0)) > 0 else [d]
	var hp := int(h.hp_was)
	var temp := int(h.get("temp_was", 0))
	var over := maxi(0, d - temp) - hp
	return [maxi(0, -over), maxi(0, temp - d), hp <= 0 and d > 0, over >= maxi(1, int(h.get("hp_max", 1)))]

static func _type_ok(k: Dictionary, dmg_type: String) -> bool:
	if not k.has("types") or dmg_type == "":
		return true
	# "piercing and poison" (a monster's two damage types): any one of them will do.
	for part in dmg_type.to_lower().replace(" or ", " and ").replace(",", " and ").split(" and "):
		if part.strip_edges() in k.types:
			return true
	return false

static func _resource(ch: Dictionary, name: String) -> Dictionary:
	for r in U.ag(ch, "resources"):
		if str(r.get("name", "")) == name and U.num(r.get("max")) > 0:
			return r
	# A goliath's gift under D&D Beyond's names, or on the counter all of them share.
	var key := str(Gifts.counter(ch, name).get("key", "")) if name in Gifts.GIANT else ""
	if key.begins_with("res:"):
		return U.ag(ch, "resources")[key.trim_prefix("res:").to_int()]
	return {}

static func _spell_cost(ch: Dictionary, i: int, lv: int) -> String:
	var sp: Dictionary = U.ag(ch, "spells")[i]
	var fc := Play.free_cast(ch, sp)
	if not fc.is_empty() and (int(fc.left) > 0 or not Play.slots_after_free(ch, sp)):
		return "1 use"  # (2024: a slot once its free casts are spent; Duet's SRD gaps, 2026-12-20, #23)
	if lv == 0:
		return "free"
	for o in Play.cast_options(ch, i):
		if o.level == lv and o.left > 0:
			return "1 pact slot" if o.pact else "1 level %d slot" % lv
	return "1 slot"

# The player tapped it: the slot or use is spent, and what it does is worked out for the DM.
# hit: the hit as sent ({from, attack, roll, ac, dmg, type, taken}). Returns the message for the
# DM: {name, effect, lines: [text…], ...}: rebuke {dmg, type, dc, save, dice}; shield {ac, new_ac,
# misses}; halve {back}; tell {roll}.
# What halving a hit gives back. guard: by resistance (Superior Hunter's Defense), which counts once: not for the types
# a resistance halved already (core/table_net.gd take_hit: each, halved).
static func _half_back(hit: Dictionary, guard: bool) -> int:
	if not guard or not (hit.get("each") is Dictionary):
		var taken := int(hit.get("taken", hit.get("dmg", 0)))
		return taken - taken / 2
	var back := 0
	for k in hit.each:
		if not k in U.ag(hit, "halved"):
			back += int(hit.each[k]) - int(hit.each[k]) / 2
	return back

static func use(ch: Dictionary, r: Dictionary, hit: Dictionary) -> Dictionary:
	var c: Dictionary = Rules.compute(ch)
	var who := str(U.dg(ch, "identity").get("name", "A player"))
	var out := {"name": r.name, "effect": r.effect, "who": who, "hit": str(hit.get("id", "")), "lines": []}
	if r.kind == "spell":
		Play.cast(ch, int(r.i), int(r.get("level", -1)))
	else:
		var res := _resource(ch, str(r.name))
		if not res.is_empty():
			res["used"] = int(U.num(res.get("used"))) + 1
	match str(r.effect):
		"rebuke":
			var lv := maxi(1, int(r.get("level", 1)))
			var expr := str(r.dice)
			if r.has("up") and lv > 1:
				var base := expr.split("d")
				expr = "%dd%s" % [int(base[0]) + (lv - 1), base[1]]
			# What this caster adds to the spell's damage, as its cast from the sheet does (Elemental Affinity, Radiant Soul).
			if r.kind == "spell" and int(r.i) < U.ag(c, "spells").size():
				var dm := U.dg(U.dg(c.spells[int(r.i)], "computed"), "damage")
				expr = SrdSpells.with_plus(expr, int(U.num(dm.get("bonus"))) + int(U.num(dm.get("once"))))
			var roll := Play.roll(expr)
			for d in Lasting.dice(Play.conditions(ch)):  # 2024's Weakened: a die off each of your damage rolls
				var off := Play.roll(d)
				roll = {"total": maxi(0, int(roll.total) - int(off.total)), "text": "%s, less %s (Weakened)" % [roll.text, off.text]}
			var dc := 0
			if r.kind == "spell" and int(r.i) < U.ag(c, "spells").size():
				# The spell's own DC, by its own ability: a tiefling's Hellish Rebuke by CHA, a warlock's by
				# the class's (a review, 2026-12-22: the best class DC, or 13 with no casting class).
				dc = int(U.num(U.dg(c.spells[int(r.i)], "computed").get("dc")))
			else:
				for sc in U.ag(c, "casting"):
					dc = maxi(dc, int(U.num(sc.get("dc"))))
			if dc <= 0:
				dc = 13  # no spellcasting class (a feature): the DM can correct it
			if str(r.save) == "":
				dc = 0  # it just lands (Storm's Thunder)
			out.merge({"dmg": int(roll.total), "type": r.type, "dc": dc, "save": r.save, "dice": str(roll.text), "target": str(hit.get("from", "")), "target_id": str(hit.get("from_id", ""))})
			out.lines = ["→ %s · DC %d %s save" % [hit.get("from", "the attacker"), dc, r.save], "%d %s · %s · half on a save" % [int(roll.total), r.type, roll.text]]
			if dc == 0:
				out.lines = ["→ %s · no save" % hit.get("from", "the attacker"), "%d %s · %s" % [int(roll.total), r.type, roll.text]]
		"shield":
			# The AC the hit was against, its cover in it ("including against the triggering attack"; Duet's list, 2026-12-31,
			# M1), else the sheet's. One up already: its +5 isn't the base.
			var ac := (int(hit.get("ac", 0)) if int(hit.get("ac", 0)) > 0 else int(c.armorClass.total)) - (5 if ItemPlay.shielded(ch) else 0)
			var roll := int(hit.get("roll", 0))
			out["ac"] = ac
			out["new_ac"] = ac + 5
			out["misses"] = roll > 0 and roll < ac + 5 and not hit.get("crit", false)
			out.lines = ["AC %d → %d" % [ac, ac + 5] + ((" · %s rolled %d: %s" % [hit.get("from", "it"), roll, "it misses" if out.misses else "it still hits"]) if roll > 0 else "")]
			if magic_missile(hit):
				out.misses = true  # the DM's card: Undo the damage
				out.lines = ["AC %d → %d · no damage from Magic Missile" % [ac, ac + 5]]
			out.lines.append("Until the start of your next turn")
			# On the caster until their next turn starts, against every attack (Duet's night list,
			# 2026-12-19: only the triggering hit had it). The fight joins it at its next look
			# (core/item_play.gd prune); the DM's card reads the AC from the synced sheet.
			if str(r.name) == "Shield":
				ItemPlay.add_spell(ch, {"name": "Shield", "level": int(r.get("level", 1)), "from": "", "by": "", "conc": "",
					"at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 1, "hours": 0.0})
		"cut":
			# To the DM as a Shield that makes it miss, or as damage given back: an older app's card knows both.
			Again.spend(ch, {"key": r.key})
			var roll := Play.roll("1d%d" % int(r.die))
			out.merge({"roll": int(roll.total), "from_id": str(hit.get("from_id", "")), "rules": Play._rules(ch)})
			if str(r.off) == "attack":
				var now := int(hit.roll) - int(roll.total)
				out["effect"] = "shield"
				out["misses"] = now < int(hit.ac)
				out.lines = ["%s: %d − %d = %d vs AC %d, %s" % [str(hit.get("from", "it")), int(hit.roll), int(roll.total), now, int(hit.ac), "it misses" if out.misses else "it still hits"]]
			else:
				# Off the roll, so before a resistance: 14 fire taken as 7, less 4, is 5.
				var full := _dealt(hit)
				out["effect"] = "halve"
				out["back"] = int(hit.taken) - _taken_less(hit, int(roll.total))
				out["how"] = {"cut": int(roll.total)}
				out.lines = ["%s's damage roll: %d − %d = %d" % [str(hit.get("from", "it")), full, int(roll.total), maxi(0, full - int(roll.total))]]
		"halve":
			var taken := int(hit.get("taken", hit.get("dmg", 0)))
			out["back"] = _half_back(hit, r.get("guard", false) == true)
			out["how"] = {"guard" if r.get("guard", false) == true else "half": true}
			out.lines = ["Half the damage: %d back of %d" % [out.back, taken]]
			if r.get("guard", false) and str(r.get("turn_key", "")) != "":  # core/effects.gd resists; ended by core/table_net.gd _buzz_turn (turn: the hit's)
				var st := Play._state(ch)
				st["hunterGuard"] = Array(str(hit.get("type", "")).replace(" or ", " and ").replace(",", " and ").split(" and ", false)).map(func(x): return str(x).strip_edges().capitalize()).filter(func(x): return x != "")
				st["hunterTurn"] = str(r.turn_key)
				out.lines.append("Resistance to %s until this turn ends" % " and ".join(st.hunterGuard).to_lower())
		"reduce":
			# Stone's Endurance: the damage drops by 1d12 + CON; Deflect Missiles / Attacks by 1d10 + DEX +
			# monk level; Slow Fall by five times it, with nothing to roll.
			var taken := int(hit.get("taken", hit.get("dmg", 0)))
			var roll := Play.roll(str(r.roll)) if r.has("roll") else {"total": 0, "text": ""}
			var plus := int(U.dg(U.dg(c, "abilities"), str(r.get("plus", ""))).get("mod", 0)) if r.has("plus") else 0
			if r.get("monk", false):
				plus += int(r.get("times", 1)) * Effects.class_level(ch, "Monk")  # Deflect Missiles / Attacks: + monk level
			var less := maxi(0, int(roll.total) + plus)
			out["back"] = taken - _taken_less(hit, less)  # off the damage as dealt, so before a resistance
			out["how"] = {"off": less}
			out["effect"] = "halve"  # the DM's card: Give back N
			out.lines = ["%s %s %d = %d off (of %d)" % [roll.text, "+" if plus >= 0 else "−", absi(plus), less, _dealt(hit)] if r.has("roll") else "Five times your monk level: %d off (of %d)" % [less, _dealt(hit)]]
		_:
			if r.has("roll"):
				var roll := Play.roll(str(r.roll))
				out["roll"] = int(roll.total)
				out.lines.append("%s = %d" % [roll.text, int(roll.total)])
			if str(r.get("why", "")) != "":
				out.lines.append(str(r.why))
	out.lines.append_array(_ended(ch, r, int(out.get("dmg", 0))))
	return out

# What taking it ends on its own player, as a cast from the sheet does (ui/sheet.gd _cast; Duet's list, 2026-12-29, #3):
# Invisibility with any spell (both years), 2024's with damage dealt too, and hiding with a spell that has spoken words.
static func _ended(ch: Dictionary, r: Dictionary, dmg: int) -> Array:
	var gone := []
	var spell: bool = str(r.get("kind", "")) == "spell"
	if spell:
		var Hide = load("res://core/hide.gd")
		var sp: Dictionary = U.ag(ch, "spells")[int(r.i)]
		if Hide.total(ch) > 0 and Hide.voiced(sp, ch):
			Hide.stop(ch)
			gone.append("Hidden")
		gone.append_array(ItemPlay.broken_by(ch, "cast"))
	if dmg > 0:
		gone.append_array(ItemPlay.broken_by(ch, "damage"))
	return [] if gone.is_empty() else ["%s ends: %s" % ["Casting it" if spell else "The damage", ", ".join(gone)]]
