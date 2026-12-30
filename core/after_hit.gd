# What else a hit can do, asked on one card once the DM's device says it hit (ui/after_hit.gd; the user's pick A,
# 2026-12-25: mockups/shots/app/srd-4-6-options-after-a-hit.jpg). The free rules, both years:
#   Stunning Strike (Monk 5), 1 point, a CON save.
#     2014: "When you hit another creature with a melee weapon attack": Stunned "until the end of your next turn".
#       As often as there are points.
#     2024: "Once per turn when you hit a creature with a Monk weapon or an Unarmed Strike": Stunned "until the start
#       of your next turn"; a save made halves its Speed until then, "and the next attack roll made against the target
#       before then has Advantage".
#   Open Hand Technique (Monk 3), free, one of three on a hit of Flurry of Blows: a DEX save or Prone; a STR save or
#     up to 15 ft away; 2014: no reactions "until the end of your next turn"; 2024's Addle: no Opportunity Attacks
#     "until the start of its next turn".
#   An attack deflected down to nothing, 1 point (throw_back): 2024: a DEX save or two Martial Arts dice + DEX, at a
#     creature within 5 ft (a melee attack) or 60 ft; 2014: the missile caught, and a ranged attack with it (20/60).
# The DC: 8 + proficiency + Wisdom. Stunned fails STR and DEX saves by itself (both years), and on one hit the
# player whose turn it is has the stun come first: a push or a topple picked with it then needs no roll.
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const ItemHit := preload("res://core/item_hit.gd")

# What the DM's device can be asked for, and the save against it ("": none).
# Knock to Obscure: 2024's Cunning Strike (core/cunning.gd). Wither: the Staff of Withering's (core/item_hit.gd). Bite: a mastiff
# steed's, 2014 (core/steed.gd attacks).
const SAVE := {"Stun": "con", "Topple": "dex", "Push": "str", "Addle": "", "NoReact": "",
	"Knock": "con", "Poison": "con", "Dazed": "con", "Trip": "dex", "Obscure": "dex", "Wither": "con", "Bite": "str"}
const PUSH_FT := 15
const WORDS := {"Stun": "Stunning Strike", "Topple": "Topple", "Push": "Push", "Addle": "Addle", "NoReact": "No reactions",
	"Knock": "Knock Out", "Poison": "Poison", "Dazed": "Daze", "Trip": "Trip", "Obscure": "Obscure", "Wither": "Withering", "Bite": "Bite"}
# What each one's record in the fight has after its hit's id (ui/after_hit.gd _turn), so each is an effect of its own.
const MARK := {"Stun": "s", "Daze": "d", "Topple": "f", "Addle": "a", "NoReact": "n", "Knock": "k", "Poison": "o", "Dazed": "z", "Trip": "t", "Obscure": "b", "Wither": "w", "Bite": "m"}
# The condition a failed save puts on.
const COND := {"Stun": "Stunned", "Topple": "Prone", "Trip": "Prone", "Bite": "Prone", "Knock": "Unconscious", "Poison": "Poisoned", "Obscure": "Blinded"}
const AGAIN := ["Knock", "Poison"]  # for a minute, and the save again at the end of each of its turns

static func dc(ch: Dictionary) -> int:
	var c: Dictionary = Rules.compute(ch)
	return 8 + int(c.get("profBonus", 2)) + int(c.abilities.wis.mod)

# The counter of ki or focus points with one left, {} when none.
static func points(ch: Dictionary) -> Dictionary:
	return load("res://core/again.gd")._points(ch)

# How long, in the words of a sentence about them.
static func till(p: String, y24: bool) -> String:
	match p:
		"Stun": return "until your next turn starts" if y24 else "until your next turn ends"
		"NoReact": return "until your next turn ends"
		"Addle": return "until its next turn starts"
		"Dazed": return "on its next turn"
		"Obscure": return "until its next turn ends"
	return ""

# When it ends, for the fight (core/fight.gd mast_put): the start or the end of the attacker's next turn, the start of
# its own ("its") or the end of its own ("own").
static func ends(p: String, y24: bool) -> String:
	match p:
		"Stun": return "start" if y24 else "end"
		"Daze": return "start"
		"NoReact": return "end"
		"Addle": return "its"
		"Dazed": return "own"
	return ""

static func stuns(ch: Dictionary, a: Dictionary, far := false) -> bool:
	if ch.is_empty() or not Effects.has_feature(ch, "Stunning Strike"):
		return false
	var kind := str(a.get("kind", ""))
	if kind == "unarmed":
		return true
	if Edition.is_2024(ch):
		return kind == "weapon" and a.get("monk", false) == true  # (thrown too: "hit with a Monk weapon")
	return kind == "weapon" and a.get("ranged", false) != true and not far  # "a melee weapon attack"

# Everything this hit can do, a group a line on the card: [{key, head, most (how many of it), opts: [{p, t (its button),
# save, dc, y24}]}]. a: the attack. at: {far: it was thrown, turns: there's a turn to count by, flurry: it's one of
# Flurry of Blows' strikes, stunned: this turn's Stunning Strike is used, bonus, crit: core/item_hit.gd's}. An item's
# charges come last: key "item", its options with item (core/item_hit.gd groups).
static func groups(ch: Dictionary, a: Dictionary, at := {}) -> Array:
	var out := []
	var y24 := Edition.is_2024(ch)
	if stuns(ch, a, at.get("far", false) == true) and not (y24 and at.get("stunned", false) == true):
		var pt := points(ch)
		if not pt.is_empty():
			var left := int(pt.max) - int(pt.used)
			out.append({"key": "stun", "most": 1, "head": "For a %s point (%d left)%s" % ["focus" if y24 else "ki", left, " · once a turn" if y24 else ""],
				"opts": [{"p": "Stun", "t": WORDS.Stun, "save": SAVE.Stun, "dc": dc(ch), "y24": y24}]})
	if str(a.get("kind", "")) == "unarmed" and Effects.has_feature(ch, "Open Hand Technique") and (at.get("flurry", false) == true or not at.get("turns", false)):
		var n := dc(ch)
		out.append({"key": "hand", "most": 1, "head": "Open Hand · %sfree, pick one" % ("" if at.get("flurry", false) else "if it's Flurry of Blows' · "),
			"opts": ["Topple", "Push", "Addle" if y24 else "NoReact"].map(func(p): return {"p": p, "t": "Push 15 ft" if p == "Push" else WORDS[p], "save": SAVE[p], "dc": n, "y24": y24})})
	out.append_array(ItemHit.groups(ch, a, at))
	return out

# What was picked, in a sentence for the card: "The Bandit saves against your DC 14: CON or Stunned until your next
# turn starts, DEX or Prone."
static func sentence(to: String, picks: Array) -> String:
	if picks.is_empty():
		return ""
	var ours := picks.filter(func(o): return ItemHit.is_ours(o))
	picks = picks.filter(func(o): return not ItemHit.is_ours(o))
	var saves := picks.filter(func(o): return str(o.save) != "")
	var said := []
	if saves.size():
		said.append("%s saves against your DC %d: %s." % [to.left(1).to_upper() + to.substr(1), int(saves[0].dc), ", ".join(saves.map(func(o): return "%s or %s" % [str(o.save).to_upper(), or_else(o)]))])
	for o in picks:
		match str(o.p):
			"Stun":
				if o.y24:
					said.append("A CON save made still halves its Speed, and the next attack on it has advantage.")
			"Addle":
				said.append("It can't make opportunity attacks %s." % till("Addle", true))
			"NoReact":
				said.append("It can't take reactions %s." % till("NoReact", false))
	said.append_array(ours.map(func(o): return ItemHit.does(o)))
	return " ".join(said)

static func or_else(o: Dictionary) -> String:
	match str(o.p):
		"Stun": return "Stunned " + till("Stun", o.y24)
		"Topple": return "Prone"
		"Push": return "pushed up to %d ft" % PUSH_FT
	return ""

# The point it costs, spent. False with none left.
static func spend(ch: Dictionary) -> bool:
	var pt := points(ch)
	if pt.is_empty():
		return false
	Play.set_used(ch, str(pt.key), int(pt.used) + 1)
	return true

# …and given back: nothing came of it.
static func unspend(ch: Dictionary) -> void:
	for tr in Play.trackers(ch):
		if str(tr.kind) == "resource" and Play._is_ki(str(tr.name)) and int(tr.used) > 0:
			Play.set_used(ch, str(tr.key), int(tr.used) - 1)
			return

# What goes to the DM's device, and the same from a message: only what it may be.
static func clean(m) -> Dictionary:
	if not (m is Dictionary) or not (m.get("do") is Array):
		return {}
	var out := []
	for x in (m.do as Array).slice(0, 12):
		if x is Dictionary and SAVE.has(str(x.get("p", ""))) and not out.any(func(o): return o.p == str(x.p)):
			var one := {"p": str(x.p), "dc": clampi(int(U.num(x.get("dc"))), 1, 30), "y24": x.get("y24", false) == true}
			if str(x.get("name", "")) != "":  # an item's: its own name, and magic (Magic Resistance counts)
				one["name"] = str(x.name).left(24)
				one["magic"] = true
			out.append(one)
	out = out.filter(func(o): return o.p == "Knock") + out.filter(func(o): return o.p != "Knock")  # (out cold, it fails the DEX save)
	return {"on": str(m.get("on", "")).left(16), "do": out} if out.size() else {}

# ---------- a deflected attack thrown back ----------

# What this monk can do with an attack whose damage they took all of off: {} or {y24, dc, die, dex, prof, type, feet
# (how far), left (points)}. h: the hit (core/reactions.gd use); back: the damage taken off it.
static func throw_back(ch: Dictionary, name: String, h: Dictionary, back: int) -> Dictionary:
	if not (name in ["Deflect Attacks", "Deflect Missiles"]) or back <= 0 or back < int(h.get("taken", h.get("dmg", 0))):
		return {}
	var pt := points(ch)
	if pt.is_empty():
		return {}
	var c: Dictionary = Rules.compute(ch)
	var y24 := name == "Deflect Attacks"
	var melee: bool = y24 and str(h.get("kind", "")) == "melee"
	return {"y24": y24, "dc": dc(ch), "die": maxi(4, Rules.martial_arts_die(ch)), "dex": int(c.abilities.dex.mod), "prof": int(c.get("profBonus", 2)),
		"type": Play.own_type(h, Play.hit_parts(h)).get_slice(" and ", 0).strip_edges().to_lower(), "feet": 5 if melee else 60, "left": int(pt.max) - int(pt.used)}

static func throw_note(b: Dictionary) -> String:
	var plus := ("%s %d" % ["+" if int(b.dex) >= 0 else "−", absi(int(b.dex))]) if int(b.dex) != 0 else ""
	if b.y24:
		return "It makes a DEX save against DC %d, or takes %s." % [int(b.dc), ("2d%d %s" % [int(b.die), plus]).strip_edges() + (" " + str(b.type) if str(b.type) != "" else "")]
	return "Caught in a free hand, if it fits in one. A ranged attack with it: %s to hit, %s. Past 20 ft at disadvantage, 60 ft at most." % [U.signed(int(b.dex) + int(b.prof)), ("1d%d %s" % [int(b.die), plus]).strip_edges() + (" " + str(b.type) if str(b.type) != "" else "")]

# 2014's: the caught missile as an attack of the sheet's: "You make this attack with proficiency, … and the missile
# counts as a monk weapon", so the Martial Arts die; "a normal range of 20 feet and a long range of 60 feet".
static func missile(b: Dictionary) -> Dictionary:
	return {"name": "Caught missile", "kind": "weapon", "ranged": true, "ab": "dex", "toHit": int(b.dex) + int(b.prof), "notes": "Range (20/60)",
		"damage": "1d%d%s %s" % [int(b.die), U.signed(int(b.dex)) if int(b.dex) != 0 else "", (str(b.type) if str(b.type) != "" else "piercing").capitalize()]}
