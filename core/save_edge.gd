# What changes a monster's saving throw besides its bonus, for the DM's device, which rolls it
# (ui/hit_card.gd player_attack and react, core/dm_do.gd _save). Found 2026-12-23: every one was a plain d20
# and the bonus, so a golem's Magic Resistance or a restrained goblin's disadvantage never counted.
# Three things, each in both years' free rules:
#   its traits, read from their words (a DM's own creature with the same words counts too): Magic
#     Resistance, Gnome Cunning, Fey Ancestry, Brave, Two Heads, Bloodied Frenzy, Evasion, the Rakshasa's;
#   its conditions in the fight: Restrained (DEX: disadvantage), Paralyzed, Petrified, Stunned and
#     Unconscious (STR and DEX fail by themselves);
#   its kind, for the spells that treat one differently (KINDS).
# Advantage and disadvantage together cancel out, whatever their number.
extends RefCounted

const AttackMode := preload("res://core/attack_mode.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Lasting := preload("res://core/lasting.gd")

const HELPLESS := ["Paralyzed", "Petrified", "Stunned", "Unconscious"]
const ABS := {"str": "strength", "dex": "dexterity", "con": "constitution", "int": "intelligence", "wis": "wisdom", "cha": "charisma"}

# A spell's own words about a creature's kind, by the caster's rules. adv, dis, fail, ok (it succeeds) and none
# (no effect at all): those kinds. only: a spell for one kind. max: its most damage, on a failed save.
# fight: it has advantage while you're fighting it. dull: nothing at that Intelligence or lower. int: nothing
# at that or higher. "inorganic", "shapechanger", "charm-proof", "poison-proof",
# "tireless", "elf", "big", "huge" and "gargantuan" are read by _is.
const KINDS := {
	"Animal Friendship": {"both": {"only": "beast"}, "2014": {"only": "beast", "int": 4}},
	"Arcane Hand": {"2024": {"none": ["gargantuan"]}},
	"Blight": {"2014": {"none": ["undead", "construct"], "dis": ["plant"], "max": ["plant"]}, "2024": {"fail": ["plant"]}},
	"Charm Monster": {"2024": {"fight": true}},
	"Charm Person": {"both": {"only": "humanoid", "fight": true}},
	"Calm Emotions": {"both": {"only": "humanoid"}},
	"Command": {"2014": {"none": ["undead"]}},
	"Compulsion": {"2014": {"ok": ["charm-proof"]}},
	"Dominate Beast": {"both": {"only": "beast", "fight": true}},
	"Dominate Monster": {"both": {"fight": true}},
	"Dominate Person": {"both": {"only": "humanoid", "fight": true}},
	"Elemental Compulsion": {"both": {"only": "elemental"}},
	"Ensnaring Strike": {"2024": {"adv": ["big"]}},
	"Flesh to Stone": {"2014": {"none": ["inorganic"]}, "2024": {"ok": ["construct"]}},
	"Hold Monster": {"2014": {"none": ["undead"]}},
	"Hold Person": {"both": {"only": "humanoid"}},
	"Modify Memory": {"both": {"fight": true}},
	"Mass Suggestion": {"2014": {"none": ["charm-proof"]}},
	"Irresistible Dance": {"2014": {"none": ["charm-proof"]}},
	"Hideous Laughter": {"2014": {"dull": 4}},
	"Moonbeam": {"2014": {"dis": ["shapechanger"]}},
	"Polymorph": {"2014": {"none": ["shapechanger"]}},
	"Resilient Sphere": {"both": {"none": ["huge"]}},
	"Pure Rebuke": {"2024": {"dis": ["fiend", "undead"]}},
	"Ultimate End": {"2024": {"dis": ["celestial"]}},
	"Shatter": {"2014": {"dis": ["inorganic"]}, "2024": {"dis": ["construct"]}},
	"Sleep": {"2024": {"ok": ["tireless", "elf"]}},
	"Stinking Cloud": {"2014": {"ok": ["poison-proof"]}},
	"Suggestion": {"2014": {"none": ["charm-proof"]}},
	"Sunbeam": {"2014": {"dis": ["undead", "ooze"]}},
	"Sunburst": {"2014": {"dis": ["undead", "ooze"]}},
	"Telekinesis": {"2024": {"none": ["gargantuan"]}},
	"True Polymorph": {"2014": {"none": ["shapechanger"]}}}

# "Made of inorganic material such as stone, crystal, or metal" (2014 Shatter), not "made of flesh" (2014
# Flesh to Stone): the stat blocks don't say, so by their names. The DM's tap decides the others.
const INORGANIC := ["animated armor", "flying sword", "clay golem", "stone golem", "iron golem", "shield guardian", "earth elemental", "gargoyle"]

# "fiend (demon)" in the book, both years: the app's stat blocks have only "fiend", so by their names.
const DEMONS := ["balor", "dretch", "glabrezu", "hezrou", "marilith", "nalfeshnee", "quasit", "vrock"]

static func kind(spell: String, year: String) -> Dictionary:
	var k: Dictionary = KINDS.get(SrdSpells.called(spell), {})
	return k.get(year, k.get("both", {}))

static func _is(st: Dictionary, what: String) -> bool:
	var ty := str(st.get("type", "")).to_lower()
	match what:
		"inorganic":
			return str(st.get("name", "")).to_lower() in INORGANIC
		"demon":
			return ty.contains("demon") or str(st.get("name", "")).to_lower() in DEMONS
		"shapechanger":
			return ty.contains("shapechanger") or _named(st, "traits", "shapechanger") or _named(st, "bonus", "shape-shift") or _named(st, "actions", "shape-shift")
		"charm-proof":
			return str(st.get("cond_immune", "")).to_lower().contains("charmed")
		"tireless":
			return str(st.get("cond_immune", "")).to_lower().contains("exhaustion")
		"elf":  # they don't sleep
			return RegEx.create_from_string("\\b(elf|drow)\\b").search(ty + " " + str(st.get("name", "")).to_lower()) != null or _named(st, "traits", "fey ancestry")
		"big":  # "a Large or larger creature"
			return str(st.get("size", "")).to_lower().get_slice(" ", 0) in ["large", "huge", "gargantuan"]
		"huge":  # "a Large or smaller creature"
			return str(st.get("size", "")).to_lower().get_slice(" ", 0) in ["huge", "gargantuan"]
		"gargantuan":  # "a Huge or smaller creature"
			return str(st.get("size", "")).to_lower().get_slice(" ", 0) == "gargantuan"
		"poison-proof":
			return str(st.get("immune", "")).to_lower().contains("poison") or str(st.get("cond_immune", "")).to_lower().contains("poisoned")
	return RegEx.create_from_string("\\b%ss?\\b" % what).search(ty) != null  # ("swarm of Tiny beasts")

static func _named(st: Dictionary, part: String, name: String) -> bool:
	return st.get(part) is Array and (st[part] as Array).any(func(x): return x is Dictionary and str(x.get("name", "")).to_lower().begins_with(name))

static func _traits(st: Dictionary) -> Array:
	var l = st.get("traits", [])
	return (l as Array).filter(func(x): return x is Dictionary) if l is Array else []

# st: its stat block; conds: its conditions in the fight; ab: "dex". how: {magic (a spell or another magical
# effect), spell (its name, "" for none), year (the caster's rules), cond (what a failed save puts on it),
# half (half damage on a success), type (the damage's), fight (they're fighting it), hp, hp_max}.
# {adv: [why…], dis: [why…], mode: 1, -1 or 0, sure: -1 it fails, 1 it succeeds, 0 it rolls, why (of sure,
#  none or miss), none: the spell does nothing to it, miss: a spell's attack roll misses it, max: the spell's
#  most damage, evade: Evasion on this save}
static func of(st: Dictionary, conds: Array, ab: String, how := {}) -> Dictionary:
	var out := {"adv": [], "dis": [], "mode": 0, "sure": 0, "why": "", "none": false, "miss": false, "max": false, "evade": false}
	ab = ab.to_lower().substr(0, 3)
	var magic: bool = how.get("magic", false) == true
	var spell := str(how.get("spell", ""))
	var on := AttackMode.names(conds)
	_by_traits(out, st, ab, how, magic, spell)
	# Its conditions.
	var out_of_it := on.filter(func(c): return c in HELPLESS)
	if ab == "dex" and "Restrained" in on:
		out.dis.append("restrained")
	if ab == "dex" and "Dodging" in on and not AttackMode.still(on):
		out.adv.append("dodging")
	if Lasting.bad(conds, ab) != "":
		out.dis.append(Lasting.bad(conds, ab))
	if ab == "dex":
		out["slow"] = Lasting.less(conds)
	out["tired"] = tired(on)
	if tires(on):
		out.dis.append("exhaustion %d" % AttackMode.tired(on))
	if how.get("staggered") is Array and (how.staggered as Array).size():  # 2024's Staggering Blow, its next save (stagger_used)
		out.dis.append("%s's Staggering Blow" % str(how.staggered[0]))
	if how.get("heavy", false) == true:  # Metamagic (core/metamagic.gd)
		out.dis.append("Heightened Spell")
	if ab in ["str", "con"] and how.get("withered") is Array and (how.withered as Array).size():
		out.dis.append("%s's Staff of Withering" % str(how.withered[0]))
	if str(how.get("defied", "")) != "":  # a ghoul near a ghast (_ghast_near)
		out.adv.append("%s's Turn Defiance" % str(how.defied))
	if str(how.get("aura", "")) != "":
		out.adv.append("Aura of Authority (%s)" % str(how.aura))
	if ab == "wis" and on.any(func(c): return c.to_lower() == "beacon of hope"):  # on a creature (core/table_net.gd send_buff_token)
		out.adv.append("Beacon of Hope")
	if ab in ["str", "dex"] and out_of_it.size() and out.sure == 0:
		out.sure = -1
		out.why = str(out_of_it[0]).to_lower()
	if out.get("awake", false) and (out_of_it.size() or "Incapacitated" in on):
		out.evade = false
	# Its kind, for this spell.
	if magic and spell != "" and not st.is_empty():
		var k := kind(spell, str(how.get("year", "")))
		var ty := str(st.get("type", "")).to_lower().get_slice(" ", 0).trim_suffix(",")
		if (k.has("only") and not _is(st, str(k.only))) or (k.has("int") and _int(st) >= int(k.int)):
			out.none = true
			out.why = "%s is for a %s" % [spell, k.only] if not _is(st, str(k.only)) else "%s fails: its Intelligence is %d" % [spell, _int(st)]
		if k.has("dull") and st.get("abilities") is Array and _int(st) <= int(k.dull):
			out.none = true
			out.why = "%s does nothing to it: its Intelligence is %d" % [spell, _int(st)]
		for x in k.get("none", []):
			if _is(st, x) and not (x == "gargantuan" and ab == ""):  # (with no save: Arcane Hand's fist, which hits any size)
				out.none = true
				out.why = "%s has no effect on %s" % [spell, {"undead": "undead", "construct": "constructs", "inorganic": "what isn't flesh", "charm-proof": "one that can't be charmed", "shapechanger": "a shapechanger", "huge": "one bigger than Large", "gargantuan": "one bigger than Huge"}.get(x, x)]
		for x in k.get("fail", []):
			if _is(st, x):
				out.sure = -1
				out.why = "a %s fails it" % x
		for x in k.get("ok", []):
			if _is(st, x) and out.sure == 0:
				out.sure = 1
				out.why = {"poison-proof": "immune to poison", "charm-proof": "it can't be charmed", "tireless": "it can't be exhausted, so it doesn't sleep", "elf": "elves don't sleep"}.get(x, "a %s succeeds" % x)
		for x in k.get("adv", []):
			if _is(st, x):
				out.adv.append({"big": "Large or bigger"}.get(x, "a %s" % x))
		for x in k.get("dis", []):
			if _is(st, x):
				out.dis.append({"inorganic": "made of stone or metal", "shapechanger": "a shapechanger", "undead": "undead", "ooze": "an ooze"}.get(x, "a %s" % x))
		out.max = (k.get("max", []) as Array).any(func(x): return _is(st, x))
		if k.get("fight", false) == true and how.get("fight", false) == true:
			out.adv.append("you're fighting it")
	if how.get("hurt", false) == true:  # Hideous Laughter, as it takes damage (core/turn_due.gd _hurts)
		out.adv.append("it was hurt")
	out.mode = 1 if out.adv.size() and out.dis.is_empty() else (-1 if out.dis.size() and out.adv.is_empty() else 0)
	if how.get("baned") is Array and (how.baned as Array).size():
		out["bane"] = true
	if str(how.get("save_by", "")) != "":  # "A chosen creature automatically succeeds" (Careful Spell), whatever it's under
		out.sure = 1
		out.why = str(how.save_by)
	return out

# Bane, both years: "the target must subtract 1d4 from the attack roll or save". Rolled once for a roll and kept in
# its edge (e.d4), so a card counted again (its cover) has the same one. Two casters' don't add up. 0 without it.
# With what 2024's Exhaustion takes off (e.tired), Slow's 2 off a DEX save (e.slow), and what a paladin's aura adds (e.aura).
static func less(e: Dictionary) -> int:
	if e.get("bane", false) != true:
		return int(e.get("tired", 0)) + int(e.get("slow", 0)) - int(e.get("aura", 0))
	if not e.has("d4"):
		e["d4"] = randi_range(1, 4)
	return int(e.d4) + int(e.get("tired", 0)) + int(e.get("slow", 0)) - int(e.get("aura", 0))

# A creature's Exhaustion (core/attack_mode.gd tired), by the table's year. 2024: "When you make a D20 Test, the roll is
# reduced by 2 times your Exhaustion level". 2014: disadvantage on saves (and attacks) from level 3.
static func tired(conds: Array) -> int:
	return 2 * AttackMode.tired(conds) if load("res://core/monsters.gd").table_year() == "2024" else 0

static func tires(conds: Array) -> bool:
	return AttackMode.tired(conds) >= 3 and load("res://core/monsters.gd").table_year() != "2024"

static func tired_at(net, id: String) -> int:
	return tired(load("res://core/fight.gd").entry(net.fight, id).get("conds", [])) if is_instance_valid(net) and net.in_fight() else 0

# " − 3 Bane", " − 4 exhaustion", " − 2 Slow", for the sum; "" without any. off, slow: exhaustion's and Slow's part of n.
static func less_said(n: int, off := 0, slow := 0) -> String:
	return (" − %d exhaustion" % off if off > 0 else "") + (" − %d Slow" % slow if slow > 0 else "") + (" − %d Bane" % (n - off - slow) if n > off + slow else " + %d aura" % (off + slow - n) if n < off + slow else "")

# "3 off for Bane", "4 off for exhaustion".
static func off_said(n: int, off := 0, slow := 0) -> String:
	return ", ".join((["%d off for exhaustion" % off] if off > 0 else []) + (["%d off for Slow" % slow] if slow > 0 else []) + (["%d off for Bane" % (n - off - slow)] if n > off + slow else []))

# The same for a d20 rolled without an edge (Undead Fortitude, a monster's concentration).
static func bane_d4(net, id: String) -> int:
	if not is_instance_valid(net) or not net.in_fight():
		return 0
	var F = load("res://core/fight.gd")
	return less({"bane": F.mast_by(F.entry(net.fight, id), "Baned").size() > 0, "tired": tired_at(net, id), "aura": aura_on(net, net.table_token(id))})

static func _int(st: Dictionary) -> int:
	var a = st.get("abilities")
	return int(a[3]) if a is Array and (a as Array).size() > 3 else 0

# Its traits, a sentence at a time: "the golem has advantage on saving throws against spells and other
# magical effects".
static func _by_traits(out: Dictionary, st: Dictionary, ab: String, how: Dictionary, magic: bool, spell: String) -> void:
	var cond: Array = (how.get("cond") as Array).map(func(c): return str(c).to_lower()) if how.get("cond") is Array else []
	for tr in _traits(st):
		var name := str(tr.get("name", ""))
		var text := str(tr.get("desc", "")).to_lower().replace("’", "'")
		if name == "Evasion" and ab == "dex" and how.get("half", false) == true:
			out.evade = true
			out["awake"] = text.contains("incapacitated")  # (2024's only: "It can't use this trait if it has the Incapacitated condition")
		if magic and text.contains("automatically succeeds on saving throws against spells"):  # 2024's Rakshasa
			out.sure = 1
			out.miss = true  # "and the attack rolls of spells automatically miss it"
			out.why = name
		if magic and spell != "" and text.contains("can't be affected or detected by spells of 6th level or lower"):  # 2014's
			var lv = SrdSpells.find(spell, "2024" if str(how.get("year", "")) == "2024" else "2014").get("level")
			if lv != null and maxi(int(lv), int(how.get("lv", 0))) <= 6:  # (cast with a level 7 slot, it's a level 7 spell)
				out.none = true
				out.why = "%s: no spell of level 6 or lower" % name
		for s in text.split("."):
			if not s.contains("advantage on") or not s.contains("saving throws") or s.contains("disadvantage on"):
				continue
			var m := RegEx.create_from_string("advantage on (.*?)saving throws(.*)$").search(s)
			if m == null:
				continue
			# "on Strength and Dexterity saving throws": those only. (Not a check's: an ettin's Two Heads, "on
			# Wisdom (Perception) checks and on saving throws against being blinded…".)
			var on_what := m.get_string(1).get_slice("checks", m.get_string(1).get_slice_count("checks") - 1)
			var only := ABS.keys().filter(func(k): return on_what.contains(ABS[k]))
			if only.size() and not ab in only:
				continue
			var ag := m.get_string(2).get_slice(", and magic can't", 0)  # (Fey Ancestry: only its charm part is a save)
			var hits := false
			if not ag.contains("against"):
				# Bloodied Frenzy, and a vampire's mist while it's that. Others hang on more than the app knows.
				hits = (s.contains("while bloodied") and int(how.get("hp_max", 0)) > 0 and int(how.get("hp", 0)) * 2 <= int(how.hp_max)) \
					or (only.size() > 0 and str(st.get("name", "")).to_lower().contains("mist form"))
			elif ag.contains("turn") and ag.contains("undead"):  # a lich's Turn Resistance, a ghast's Turn Defiance
				hits = how.get("turns", false) == true
			elif magic and RegEx.create_from_string("\\b(spells|magic)\\b").search(ag) != null:
				hits = true
			elif ag.contains("poison") and not ag.contains("poisoned") and (str(how.get("type", "")).to_lower().contains("poison") or "poisoned" in cond):
				hits = true
			elif ag.contains("knock it prone") or ag.contains("knock it"):
				hits = "prone" in cond
			else:
				hits = cond.any(func(c): return ag.contains(c))
			if hits and not name in out.adv:
				out.adv.append(name)

# Its two d20s (or one: b 0) as this edge has them: the one that counts.
static func best(e: Dictionary, a: int, b := 0) -> int:
	if b <= 0 or int(e.get("mode", 0)) == 0:
		return a
	return maxi(a, b) if int(e.mode) > 0 else mini(a, b)

# A creature's save against dc, edge as at() has it. d 0: its dice are rolled here. d given: it and d2 stay as they were
# thrown (one die is one die, though the edge changed since: a card reckons it again each time it's drawn). plus: its cover.
# {d, d2, b (its bonus), tot, made, sum ("d20 (5, 17) + 3 − 2 Bane = 18")}. (Staggering Blow used up: stagger_used, apart.)
static func roll(edge: Dictionary, st: Dictionary, ab: String, dc: int, d := 0, d2 := 0, plus := 0) -> Dictionary:
	if d <= 0:
		d = randi_range(1, 20)
		d2 = randi_range(1, 20) if int(edge.get("mode", 0)) != 0 else 0
	var b: int = load("res://core/monsters.gd").save_bonus(st, ab)
	var tot := best(edge, d, d2) + b + plus - less(edge)
	var sure := int(edge.get("sure", 0))  # (Paralyzed and the like: no die decides it)
	return {"d": d, "d2": d2, "b": b, "tot": tot, "made": tot >= dc if sure == 0 else sure > 0, "sum": "%s = %d" % [sum_said(edge, dice(d, d2), b, plus), tot]}

# "d20 (12) + 3 + 2 cover − 4 exhaustion": all of a sum but its total. rolled: the dice's words (dice).
static func sum_said(e: Dictionary, rolled: String, b: int, plus := 0) -> String:
	return "%s %s%s%s" % [rolled, ("+ %d" % b) if b >= 0 else ("− %d" % -b), ((" + %d cover" % plus) if plus > 0 else "") + ((" + %d aura" % int(e.aura)) if int(e.get("aura", 0)) > 0 else ""), less_said(less(e) + int(e.get("aura", 0)), int(e.get("tired", 0)), int(e.get("slow", 0)))]

# "3 off for Bane", as this edge has it; "" with nothing off.
static func off(e: Dictionary) -> String:
	return off_said(less(e) + int(e.get("aura", 0)), int(e.get("tired", 0)), int(e.get("slow", 0)))

# "advantage: Magic Resistance", "disadvantage: restrained", "advantage and disadvantage cancel out (…)", "".
static func said(e: Dictionary) -> String:
	if int(e.get("mode", 0)) > 0:
		return "advantage: " + ", ".join(e.adv)
	if int(e.get("mode", 0)) < 0:
		return "disadvantage: " + ", ".join(e.dis)
	if (e.get("adv", []) as Array).size():
		return "advantage and disadvantage cancel out (%s; %s)" % [", ".join(e.adv), ", ".join(e.dis)]
	return ""

# The d20's words: "d20 (12)", "d20 (5, 17)".
static func dice(a: int, b := 0) -> String:
	return "d20 (%d, %d)" % [a, b] if b > 0 else "d20 (%d)" % a

# A creature's edge from its token at the table: its conditions from the fight, its hit points.
static func at(net, tk: Dictionary, ab: String, how := {}) -> Dictionary:
	var M = load("res://core/monsters.gd")
	var st: Dictionary = M.of(tk)
	var conds := []
	var h := how.duplicate()
	if net != null and net.in_fight():
		var e: Dictionary = load("res://core/fight.gd").entry(net.fight, str(tk.get("id", "")))
		conds = e.get("conds", [])
		if e.is_empty() and tk.get("steed", false) == true:
			conds = load("res://ui/dm_card.gd")._fight_conds(net, str(tk.get("id", "")))  # a steed's own Dodge
		h["fight"] = not e.is_empty()
		h["staggered"] = load("res://core/fight.gd").staggered(e)
		h["withered"] = load("res://core/fight.gd").mast_by(e, "Wither")
		h["baned"] = load("res://core/fight.gd").mast_by(e, "Baned")
	if net != null and h.get("turns", false) == true and str(st.get("name", "")).to_lower().contains("ghoul"):
		if not h.get("defied") is String:
			h["defied"] = ghast_by(net.table_tokens(), tk, maxi(1, int(net.grid_feet())))
	if net != null:
		h["aura"] = authority_by(net, tk)
	h["hp_max"] = int(tk.get("hp_max", st.get("hp", 0)))
	h["hp"] = int(tk.get("hp", h.hp_max))
	if str(h.get("year", "")) == "":
		h["year"] = M.year_of(tk)
	var e := of(st, conds, ab, h)
	e["aura"] = aura_on(net, tk)
	return e

# A paladin's Aura of Protection on an NPC the DM made friendly and on a Find Steed's steed ("an ally to you and your
# allies"), both years: "you or a friendly creature within 10 feet" (2014), "you and your allies" (2024). A player's is on
# their own sheet (core/table_net.gd _aura_check).
static func aura_on(net, tk: Dictionary) -> int:
	return int(net.aura_from(net.table_tokens(), tk, maxi(1, int(net.grid_feet()))).get("n", 0)) if aura_for(net, tk) else 0

static func aura_for(net, tk: Dictionary) -> bool:
	return net != null and (tk.get("steed", false) == true or (str(tk.get("npc", "")) != "" and net.mood_of(tk) == "friendly"))

# 2024's hobgoblin captain, Aura of Authority: "While in a 10-foot Emanation originating from the hobgoblin, the
# hobgoblin and its allies have Advantage on attack rolls and saving throws, provided the hobgoblin doesn't have
# the Incapacitated condition." The captain's name, or "". Its allies: the monsters, and NPCs of the same mood.
static func authority_by(net, tk: Dictionary) -> String:
	var M = load("res://core/monsters.gd")
	var F = load("res://core/fight.gd")
	var TP = load("res://ui/target_pick.gd")
	if not TP._monster(tk):
		return ""
	for o in net.table_tokens():
		if o is Dictionary and TP._monster(o) and int(o.get("hp", 1)) > 0 and M.has_trait(M.of(o), "Aura of Authority") and TP.gap(o, tk) * maxi(1, int(net.grid_feet())) <= 10 \
				and net.mood_of(o) == net.mood_of(tk) and not (net.in_fight() and (F.entry(net.fight, str(o.get("id", ""))).get("conds", []) as Array).any(func(c): return str(c.n) in HELPLESS + ["Incapacitated"])):
			return str(o.get("name", "the captain"))
	return ""

# 2014's Turn Defiance: "The ghast and any ghouls within 30 ft. of it have advantage on saving throws against
# effects that turn undead." A ghast's name near this ghoul on the map, or "".
static func ghast_by(toks: Array, tk: Dictionary, feet: int) -> String:
	var TP = load("res://ui/target_pick.gd")
	for o in toks:
		if o is Dictionary and str(o.get("id", "")) != str(tk.get("id", "")) and int(o.get("hp", 1)) > 0 and TP.gap(o, tk) * feet <= 30 \
				and _traits(load("res://core/monsters.gd").of(o)).any(func(x): return str(x.get("desc", "")).to_lower().contains("any ghouls within 30")):
			return str(o.get("name", "a ghast"))
	return ""

# That save is made: Staggering Blow counted for it, and no more. (On a guest's device here at once too: the next
# save, before the host's copy comes back, doesn't have it again.)
static func stagger_used(net, id: String, edge: Dictionary) -> void:
	if net != null and net.in_fight() and (edge.get("dis", []) as Array).any(func(x): return str(x).ends_with("Staggering Blow")):
		if str(net.role) == "guest":
			load("res://core/fight.gd").mast_use(net.fight, id, "Stagger")
		net.fight_op({"op": "mastery_used", "id": id, "p": "Stagger"})

# A creature's CON save rolled as one plain d20 (Undead Fortitude, its concentration), with all that counts for any
# other (at): a Staff of Withering, an Aura of Authority, 2014's Exhaustion 3, and Staggering Blow's disadvantage ("the
# next saving throw it makes"), once. [the die to keep, why ("" for none)].
static func staggered_d20(net, id: String, d: int) -> Array:
	if not is_instance_valid(net):
		return [d, ""]
	var edge := at(net, net.table_token(id), "con")
	stagger_used(net, id, edge)
	return [best(edge, d, randi_range(1, 20)), said(edge)]

# An attack that came to the DM (core/table_net.gd send_attack), as `how`. An app older than 2026-12-23 sends
# no "ed": the creature's own year then.
static func how_of(r: Dictionary) -> Dictionary:
	var magic: bool = r.get("magic", false) == true or r.get("spell", false) == true
	return {"magic": magic, "spell": str(r.get("attack", "")) if magic else "", "year": str(r.get("ed", "")), "cond": r.get("cond", []), "lv": int(r.get("lv", 0)) if r.get("lv") is int or r.get("lv") is float else 0,
		"half": r.get("half", true) == true, "type": str(r.get("type", "")), "turns": r.get("turns", false) == true, "heavy": r.get("heavy", false) == true, "save_by": str(r.get("save_by", "")).left(40)}.merged({"defied": r.defied} if r.get("turns", false) == true and r.get("defied") is String else {})
