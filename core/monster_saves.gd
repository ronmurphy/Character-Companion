# The save a monster's hit or power asks for, read from its stat block's own words (both years' free rules;
# the user's pick, 2026-12-25: A of mockups/shots/app/srd-7-14-options-monster-saves.jpg). Pure: words in, a
# record out. ui/dm_card.gd sends it with the hit, core/table_net.gd take_hit does what it says.
#   read(a) = {} (no save to ask) or
#     {ab: "str", dc, spare: ["undead", "elf"…] (who needs no save), only: "humanoid", size: "Medium" (or
#      smaller), hp: 100 (or fewer, a solar's arrow), dice, type, half (its own damage, on a fail; half on a
#      success), conds: ["Prone"], left: rounds (of the target's turns), secs: longer, till: "start" | "end" (of
#      the monster's next turn) or "its" (the start of the target's own), again (it saves again as each of its turns
#      ends), sight (that one with disadvantage while it can see the monster), wake (damage ends it), upto: 20 (what it
#      puts on is for one with so many hit points or fewer, the damage for the others),
#      fits: "Medium" (its conditions are for that size or smaller, its damage for any: fit()),
#      safe: made, it can't happen again for 24 hours (safe_all: ["mummy"], nor from another of these), alt: "dex" (the target's choice of the two saves),
#      five: {conds, left, secs, wake} (failed by 5 or more), then: {conds, left, again} (failed a second time,
#      at the end of its next turn), move: "pushed up to 10 feet away", say: what's left to say of a failure,
#      marks: ["Half speed"] what it leaves that is no condition (core/lasting.gd; say has it in words, for an older
#      app), fresh: not for one that has it already, spell: held by its concentration on that spell}
#   and what only a spell has (spell()): three: {then: ["Petrified"]} (again, till three are made or three failed), hurt:
#      "plain", "adv" or "ours" (a save each time it takes damage), unseen (it saves again only as its turn ends out of the
#      caster's sight), with: ["Prone"] (no save of its own, over with the rest)
extends RefCounted

const TurnHarm := preload("res://core/turn_harm.gd")
const Lasting := preload("res://core/lasting.gd")
const InApp := preload("res://core/in_app.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const U := preload("res://core/util.gd")
const CONDS := ["Blinded", "Charmed", "Deafened", "Frightened", "Incapacitated", "Paralyzed", "Petrified", "Poisoned", "Prone", "Restrained", "Stunned", "Unconscious"]
const KINDS := ["undead", "construct", "elf", "demon", "devil", "fiend", "humanoid", "elemental", "plant", "dwarf"]
const SIZES := ["Tiny", "Small", "Medium", "Large", "Huge", "Gargantuan"]
const ABS := "Strength|Dexterity|Constitution|Intelligence|Wisdom|Charisma"
static var _re := {}

static func _rx(p: String) -> RegEx:
	if not _re.has(p):
		_re[p] = RegEx.create_from_string(p)
	return _re[p]

static func _find(p: String, s: String) -> RegExMatch:
	return _rx(p).search(s)

# One power with several saves in it, each under its own name (2014's "one of the following breath weapons", the
# androsphinx's three roars): each as a power of its own {name, desc, dc, dmg}, [] for the others.
# of: the power they're in (one Recharge, one count a day for all of them); intro: what it says of who's in reach.
static func modes(a: Dictionary) -> Array:
	if a.has("hit"):
		return []
	var out := []
	var intro := ""
	for l in str(a.get("desc", "")).replace("’", "'").split("\n", false):
		var m := _find("^((?:[A-Z][a-z]+ )?[A-Z][a-z]+)\\. (.*DC (\\d+) (%s) saving throw.*)$" % ABS, l.strip_edges())
		if m == null:
			if out.is_empty():
				intro += l.strip_edges() + " "
			continue
		var one := {"of": str(a.get("name", "")), "intro": intro.strip_edges(), "name": m.get_string(1), "desc": m.get_string(2), "dc": {"n": int(m.get_string(3)), "ab": m.get_string(4).left(3).to_upper()}}
		var d := _find("\\d+ \\((\\d+d\\d+[^)]*)\\) (\\w+) damage", m.get_string(2))
		if d != null:
			one["dmg"] = [{"dice": d.get_string(1).replace(" ", ""), "type": d.get_string(2)}]
		for k in ["usage", "recharge"]:
			if a.has(k):
				one[k] = a[k]
		out.append(one)
	return out if out.size() > 1 else []

# A power whose damage is only in its words (2014's air elemental, bulette, otyugh): with it as dice of its own.
static func with_dice(a: Dictionary) -> Dictionary:
	if a.has("hit") or a.has("dmg"):
		return a
	var rec := read(a)
	if rec.is_empty():
		return a
	var desc := " ".join(str(a.get("desc", "")).replace("\n", " ").split(" ", false))
	var d := _rx("(?:taking|takes?|Failure:) \\d+ \\((\\d+d\\d+[^)]*)\\)(?: (\\w+))? damage(?: plus \\d+ \\((\\d+d\\d+[^)]*)\\) (\\w+) damage)?(?! at the start| for every)").search(desc, maxi(0, desc.find("aving throw")))
	if d == null:
		return a
	var out := a.duplicate(true)
	out["dmg"] = [{"dice": d.get_string(1).replace(" ", ""), "type": d.get_string(2)}]
	if d.get_string(3) != "":
		out.dmg.append({"dice": d.get_string(3).replace(" ", ""), "type": d.get_string(4)})
	if not out.has("dc"):
		out["dc"] = {"n": int(rec.dc), "ab": str(rec.ab).to_upper()}
	return out

# Who a power reaches, by its words: {kind: "near" (each within feet of it) | "cone" | "line" (width) | "burst"
# (each within feet of where it lands) | "one", feet: -1 where they don't say, held: one it's grappling (a Swallow)}.
# {}: not said.
static func where(a: Dictionary) -> Dictionary:
	if a.get("where") is Dictionary:
		return a.where
	for s in [str(a.get("desc", "")), str(a.get("intro", ""))]:
		var got := _where(" ".join(s.replace("’", "'").replace("\n", " ").to_lower().split(" ", false)))
		if not got.is_empty():
			return got
	return {}

static func _where(d: String) -> Dictionary:
	d = d.get_slice(" failure:", 0)  # 2024: who it reaches is said before that (a worm's Swallow: where they come out again, after)
	if d.contains("casts the slow spell"):
		return {"kind": "burst", "feet": 20}  # "in a 40-foot Cube": up to six, round whom it's going for
	var m := _find("(\\d+)[- ]?(?:foot|ft\\.?)[- ]cone", d)
	if m != null:
		return {"kind": "cone", "feet": int(m.get_string(1))}
	m = _find("(\\d+)-foot-long, (\\d+)-foot-wide line|(\\d+)-foot line that is (\\d+) (?:feet|ft\\.?) wide|(\\d+)[- ](?:foot|feet)[- ]long,? (\\d+)[- ](?:foot|feet)[- ]?wide|line (?:of [a-z]+ )?that is (\\d+) (?:feet|ft\\.?) long and (\\d+) (?:feet|ft\\.?) wide", d)
	if m != null:
		var n := ["", ""]
		for i in range(1, 9):
			n[(i + 1) % 2] += m.get_string(i)
		return {"kind": "line", "feet": int(n[0]), "width": int(n[1])}
	m = _find("(\\d+)-foot emanation|(\\d+)-foot[- ]radius (?:cloud )?[a-z ]*extends out from", d)
	if m != null:
		return {"kind": "near", "feet": int(m.get_string(1) + m.get_string(2))}
	m = _find("(\\d+)-foot[- ]radius", d)
	if m != null:
		return {"kind": "burst", "feet": int(m.get_string(1))}
	m = _find("\\b(?:each|every|any) [^.]*?within (\\d+) (?:feet|ft\\.?) of (?:it\\b|(the|that) ([a-z]+))", d)
	if m != null:
		return {"kind": "burst" if m.get_string(3) in ["flash", "point", "target", "sphere", "area", "explosion"] else "near", "feet": int(m.get_string(1))}
	m = _find("\\bone or more creatures [^.]*?within (\\d+) (?:feet|ft\\.?)", d)
	if m != null:
		return {"kind": "near", "feet": int(m.get_string(1))}
	if _find("\\beach creature in the [a-z ]+'s space", d) != null:
		return {"kind": "near", "feet": 0}
	m = _find("\\bone (?:[a-z]+ ){0,4}?(?:creature|humanoid|beast|target|giant|enemy)\\b( grappled by the)?", d)
	if m != null and m.get_string(1) != "":
		return {"kind": "one", "feet": -1, "held": true}
	if m != null:
		var f := _rx("within (\\d+) (?:feet|ft\\.?)").search(d, m.get_start())
		return {"kind": "one", "feet": int(f.get_string(1)) if f != null and f.get_start() - m.get_start() < 90 else -1}
	return {}

# What asks a save of whoever starts a turn near it (a ghast's Stench, a medusa's gaze; a chain devil's is its
# reaction): [{name, desc, ab, dc, feet, foe: only its enemies, or whom it likes, sees: only one that can see it,
# seen: and that it sees, awake: not while it's Incapacitated, react, kinds: ["humanoid"], away: it may avert its eyes}]
static func near_start(st: Dictionary) -> Array:
	var out := []
	for part in ["traits", "reactions"]:
		for a in st.get(part, []) if st.get(part) is Array else []:
			var d := " ".join(str(a.get("desc", "")).replace("’", "'").replace("\n", " ").to_lower().split(" ", false)) if a is Dictionary else ""
			var m := _find("\\bstarts its turn [^.]*?(\\d+)[- ]?(?:feet|foot|ft)\\b", d)
			if m == null:  # "in the aura", "in that area"
				m = _find("(\\d+)[- ]?foot (?:emanation|radius).*\\bstarts its turn in (?:the|that) a", d)
			var r := read(a) if m != null else {}
			if r.is_empty():
				continue
			var x := {"name": str(a.name), "desc": str(a.desc), "ab": str(r.ab), "dc": int(r.dc), "feet": int(m.get_string(1)), "dice": "", "type": "", "half": false, "react": part == "reactions",
				"sees": _find("(?<!while it )can see", d) != null, "seen": d.contains("each other") or d.contains("can see the creature") or part == "reactions", "awake": d.contains("incapacitated") or part == "reactions", "away": d.contains("avert its eyes")}
			x["foe"] = x.seen or d.contains("hostile to") or d.contains("any enemy")
			var k := _find("any (?:(beast) or )?(humanoid)", d)
			if k != null:
				x["kinds"] = [k.get_string(1), k.get_string(2)].filter(func(w): return w != "")
			out.append(x)
	return out

# The save this player makes, where the words give two (2014's Deadly Leap: "Strength or Dexterity, target's choice"):
# their better one.
static func ab_for(r: Dictionary, sheet: Dictionary) -> String:
	if str(r.get("alt", "")) == "" or sheet.is_empty():
		return str(r.ab)
	var sv: Dictionary = load("res://core/engine.gd").compute(sheet).get("saves", {})
	return str(r.alt) if int(sv.get(str(r.alt), {}).get("total", 0)) > int(sv.get(str(r.ab), {}).get("total", 0)) else str(r.ab)

static func read(a: Dictionary) -> Dictionary:
	if a.get("rec") is Dictionary:  # a spell's, made already (core/monster_cast.gd)
		return a.rec.duplicate(true)
	var many := modes(a)
	if many.size():
		return read(many[0])
	var desc := " ".join(str(a.get("desc", "")).replace("’", "'").replace("\n", " ").split(" ", false))
	var hits := a.has("hit")
	if hits and desc.contains("Hit:"):
		desc = desc.substr(desc.find("Hit:") + 4).strip_edges()
	var m := _find("(%s) Saving Throw: DC (\\d+)" % ABS, desc)
	var new := m != null  # the 2024 way of saying it
	var out := {}
	var cast := _find("casts the Slow spell[^.]*spell save DC (\\d+)", desc) if m == null else null
	if cast != null:  # 2024's stone golem: the spell's own save, and its concentration
		return {"ab": "wis", "dc": int(cast.get_string(1)), "conds": [], "marks": [Lasting.SLOWED], "left": 10, "again": true, "half": false, "spell": "Slow",
			"say": "slowed for 1 minute: speed halved, −2 to AC and DEX saves, no reactions, and an action or a bonus action, not both, with one attack"}
	if new:
		out = {"ab": m.get_string(1).left(3).to_lower(), "dc": int(m.get_string(2))}
	else:
		m = _find("DC (\\d+) (%s)(?: or (%s))? saving throw" % [ABS, ABS], desc)
		if m == null:
			return {}
		out = {"ab": m.get_string(2).left(3).to_lower(), "dc": int(m.get_string(1))}
		if m.get_string(3) != "":
			out["alt"] = m.get_string(3).left(3).to_lower()
	var before := desc.left(m.get_start())
	var after := desc.substr(m.get_end())
	# The kraken's own save, for who it swallowed; the otyugh's, for a Long Rest: not the hit's.
	if hits and (before.contains("creature inside it") or before.contains("Long Rest")):
		return {}
	# The monster's own save (a behir with someone inside it), and one asked at the start of its turns (a mound's Engulf).
	if not hits and not new and (_find("(?:^|[.,] )(?:If|the) ?[^.]*(?:, the (?!target|creature)[a-z]+(?: [a-z]+)?) must succeed on a $", before) != null or after.begins_with(" at the start of each of the")):
		return {}
	_who(out, before.substr(maxi(0, before.trim_suffix(" ").trim_suffix(".").rfind(". "))) if not new else before)
	var fail := ""
	var made := ""
	var five := ""
	var second := ""
	if new:
		var f := _find("(?:First )?Failure: ", after)
		if f == null:
			return {}
		_who(out, after.left(f.get_start()))  # "one Medium or smaller creature in the elemental's space"
		fail = after.substr(f.get_end())
		for p in [["Failure or Success:", "x"], ["Success:", "made"], ["Second Failure:", "second"], ["Subsequent Failures:", "x"], ["Failure by 5 or More:", "five"]]:
			var at := fail.find(p[0])
			if at < 0:
				continue
			var rest := fail.substr(at + str(p[0]).length()).strip_edges()
			fail = fail.left(at)
			match p[1]:
				"made": made = rest
				"second": second = rest
				"five": five = rest
	else:
		var end := after.find(". ")
		fail = after if end < 0 else after.left(end + 1)
		var tail := "" if end < 0 else after.substr(end + 2)
		var ag := _find("^ ?against [^.]*?(?= or |\\.)", fail)
		if ag != null:
			fail = fail.substr(ag.get_end())
		var also := _find("On a fail(?:ed save|ure), (?:a|the) (?:target|creature) (?:begins|takes|can't)[^.]*\\.|On a failed save, [^.]*\\.", tail)
		if also != null:
			fail += " " + also.get_string()
		var v := _find("(?i)If (?:the|its|a creature's|the target fails the) (?:saving throw|save) (?:fails by 5 or more|by 5 or more|result is 5 or lower),? ([^.]*\\.)(?: The target (wakes up if it takes damage))?", tail)
		if v != null:
			five = v.get_string(1)
			tail = tail.replace(v.get_string(), "")
			if v.get_string(2) != "":
				five += " " + v.get_string(2)
		# "While charmed by the harpy, a target is incapacitated", the androsphinx's "A frightened creature is paralyzed".
		var w := _find("(?:(?:Until this poison ends|While poisoned in this way|While charmed by the [a-z]+), (?:the target is|it is|a target is)|A frightened creature is) (unconscious|paralyzed|incapacitated)", tail)
		if w != null:
			fail += " and " + w.get_string(1)
		if _find("effect ends for (?:a|the) creature if the creature takes damage", tail) != null:
			out["wake"] = true  # a brass dragon's Sleep Breath
		if _find("Until this grapple ends, the (?:target|creature) is restrained", tail) != null:
			fail += " and restrained"  # a water elemental's Whelm
		var oth := _find("Otherwise, a creature that fails the save ([^.]*\\.)", tail)
		if oth != null:
			fail += " " + oth.get_string(1)  # 2014's medusa
		var s := _find("On a failure, the (?:creature|target) is (petrified|turned to stone|unconscious|paralyzed)[^.]*\\.", tail)
		if s != null:
			second = s.get_string().replace("turned to stone", "petrified")
		elif tail.contains("becoming petrified on a failure"):
			second = "petrified"
		# A purple worm's bite: what being swallowed does.
		var sw := _find("A swallowed creature is ([a-z]+ and [a-z]+)", tail)
		if sw != null and fail.contains("swallowed"):
			fail += " and " + sw.get_string(1)
			out["swallow"] = true
		made = tail
	out.merge(_effect(fail, new), true)
	# "If the target is a Medium or smaller creature, it has the Prone condition": the damage is for any size.
	var fits := _find("(?i)\\bIf (?:the target|it) is (?:a )?(Tiny|Small|Medium|Large|Huge) or smaller(?: creature)?, it (?:has the|is swallowed)", fail) if new else null
	if fits != null:
		out["fits"] = fits.get_string(1).capitalize()
	if five != "":
		# "Also unconscious while poisoned in this way", "unconscious for the same duration": the first effect too, as long.
		var fe := _effect(five, new)
		for c in out.conds:
			if not c in fe.conds and not five.contains("instantly"):  # (a medusa's gaze: stone at once)
				fe.conds.append(c)
		if not (fe.has("left") or fe.has("secs") or fe.has("till")):
			for k in ["left", "secs", "till"]:
				if out.has(k):
					fe[k] = out[k]
		out["five"] = fe
	if second != "" or (new and fail.contains("when it repeats the save")):
		out["then"] = _effect(second, new)
		out["next"] = true  # it saves again at the end of its next turn, and "then" is what a second failure does
		out.erase("left")
	# Its own damage: an attack's save has it here, a power's is in its dmg already.
	if hits:
		var d := _find("(?:taking|or take|^) ?(?:\\d+ \\(([^)]+)\\)|(\\d+)) (\\w+) damage", fail.strip_edges())
		if d != null:
			out["dice"] = (d.get_string(1) if d.get_string(1) != "" else d.get_string(2)).replace(" ", "")
			out["type"] = d.get_string(3).to_lower()
			out.say = ""
	elif _find("\\d+ \\([^)]*\\d*d\\d+[^)]*\\) \\w+ damage", out.say) != null:
		# A power's damage is in its own dice: what's left to say is what comes with it.
		var more := _find("[Dd]amage(?: on a failed save)?,? and (?:the target )?(.*)$", out.say)
		out.say = more.get_string(1) if more != null and not more.get_string(1).contains("half as much") else ""
	elif str(out.say).begins_with("half as much"):
		out.say = ""
	if _find("(?i)gains? 1 exhaustion level", fail) != null:
		out["tire"] = 1
		out.say = ""
	var low := drain_of(fail)
	if low.is_empty() and drain_of(after).size():
		low = drain_of(after)
		low["both"] = true  # a succubus's kiss: saved or not, by what it took
	if low.size():
		if _find("(?i)lasts until removed by the greater restoration", desc) != null:
			low["stay"] = true  # 2014's clay golem
		out["drain"] = low
		out.say = drain_words(low)
	if _find("(?i)immune to [^.]* 24 hours", after) != null:
		out["safe"] = true
		var kin := _find("(?i)immune to the [^.]* of all ([a-z ]+?)(?: \\(| for)", after)
		if kin != null:  # 2014's mummies: "of all mummies and mummy lords"
			out["safe_all"] = Array(kin.get_string(1).to_lower().split(" and ")).map(func(w): return w.trim_suffix("mies") + "my" if w.ends_with("mies") else w.trim_suffix("s"))
		if _find("or (?:if )?the effect (?:on it )?ends", after) != null:  # ("or the effect ends for it", a succubus's "or if the effect on it ends")
			out["over"] = true  # and so is one who failed, once it's over (2014)
	out["half"] = _find("(?i)half as much damage|half damage", after) != null
	var up := _find("^If the (?:target|creature) has (\\d+) Hit Points or fewer, .*Otherwise, the target takes", fail) if out.conds.size() else null
	if up != null:
		out["upto"] = int(up.get_string(1))  # 2024's Nightmare: 20 or fewer, Unconscious; else the damage
	var again := _find("(?i)repeats? the (?:saving throw|save) (?:at the end of|on) each of its turns|at the end of each of its turns, the target repeats the save|repeats the save at the end of each", after)
	if again != null:
		var to: Dictionary = out.then if out.has("then") else out
		to["again"] = true
		if _find("with disadvantage if the [a-z ]+ is within line of sight", after) != null:
			to["sight"] = true  # a quasit's Scare, a tarrasque
		if _find("After 1 minute, it succeeds", after) != null and int(to.get("left", -1)) < 0:
			to["left"] = 10
		# By 5 or more, the first effect all the same, and more: that save again too (2014's ghost).
		if out.has("five") and not out.has("then") and out.conds.size() and out.conds.all(func(c): return c in out.five.conds):
			for k in ["again", "sight"]:
				if to.has(k):
					out.five[k] = to[k]
	if out.has("marks") and not (out.has("left") or out.has("secs") or out.has("till")):
		out["left"] = 10  # "These effects last for 1 minute", in a sentence of its own
	if _find("until it ends its turn with the [a-z -]+ out of line of sight", fail) != null:
		out["lose"] = true  # 2024's nalfeshnee: said, for the DM to take off
	if desc.contains("If the target is thrown at another creature, that creature must"):
		out.say = "the damage of the one thrown at it, 1d6 for every 10 ft"  # 2014's kraken: the one it throws has no save, it's just Prone
	if desc.contains("isn't currently affected by"):
		out["fresh"] = true
	if _find("rolls (?:a d8|1d8) to determine what it does", after) != null:  # a gibbering mouther
		out.say = "rolls a d8: 1–4 does nothing, 5–6 only moves, at random, 7–8 one melee attack at random" + ("; no reactions" if not new else "")
	for x in [out, out.get("five", {}), out.get("then", {})]:
		if x.has("say"):
			# ". On a failed save, the creature can't use reactions…": what it does, without the way there.
			x.say = _rx("^[ .,]*(?:On a (?:failed save|failure), (?:a|the) (?:target|creature) |and |the target )?").sub(str(x.say), "")
			if str(x.say).begins_with("to avoid "):
				x.say = ""  # a rust monster's antennae: whether it touches them at all
		if str(x.get("say", "")).length() > 110:
			x.say = str(x.say).left(108).rstrip(" ,") + "…"
	# What it goes on doing as turns start or end (a pit fiend's poison, being swallowed). A grapple's own comes from
	# the grapple (core/turn_due.gd harms), unless this save restrains too (a whelm).
	if hits and zero(a).size():
		out["zero"] = zero(a)
	var later := TurnHarm.lasting(a)
	if later.size():
		if later.tie == "Grappled" and "Restrained" in out.conds:
			later.tie = "Restrained"
		if later.tie != "Grappled":
			out["harm"] = later
	return out

# A spell cast on a player, as the DM calls for its save (ui/save_call.gd): read's record from the app's own spell data
# (data/in_app.json save_cond, core/srd_spells.gd), by the year's rules, with {name, year, conc, note: for the DM, choose:
# the caster picks one, dmg: "11d8 necrotic", foe: advantage on the first save when the caster's side is fighting them,
# many: not one creature's}. lv: the level it's cast at (0: its own). {} for any other spell, and for one a player's phone
# can't go on with: no first save (2014's Contagion and Ray of Enfeeblement are attack rolls, 2014's Sleep and Power Word
# Stun go by hit points), or each failed save hurts again (Phantasmal Killer, Weird).
# any: a spell with just one save too (Fireball, Charm Person): a monster's cast from its card (core/monster_cast.gd).
static func spell(name_: String, year: String, lv := 0, any := false) -> Dictionary:
	var sp := SrdSpells.find(name_, year)
	var sc := InApp.save_cond_of(str(sp.get("name", "")), year)
	if (str(sp.get("edition", "")) != year and not any) or not (any or sc.get("resave", false) == true or sc.has("three") or sc.has("hurt") or sc.has("unseen")) \
			or sp.get("save") == null or sp.get("attack") != null or sc.get("no_save", false) == true or sc.has("pool") or (not any and str(sp.get("damageWhen", "")) in ["later", "again"]):
		return {}
	var desc := str(sp.get("description", ""))
	var out := {"name": str(sp.name), "year": year, "ab": str(sp.save), "conc": sp.get("concentration") == true, "note": str(sc.get("note", "")).replace("your spell save DC", "its DC"),
		"foe": desc.contains("fighting it"), "many": U.dg(sp, "range").get("aoeType") != null or desc.contains("ach creature"), "half": SrdSpells.half(sp)}
	if sc.get("choose") is Array:
		out["choose"] = sc.choose
	var conds: Array = sc.get("cond", []) if not out.has("choose") else [out.choose[0]]
	out["conds"] = conds.filter(func(c): return c in CONDS)
	out["marks"] = Lasting.of(conds)
	if sp.get("damage") is Dictionary:
		out["dmg"] = "%s %s" % [str(sp.damage.dice), str(sp.damage.type)]
	# How long: a minute is ten rounds; a longer one by its clock, the longest its level gives (2024's Dominate Person,
	# "level of 6 (up to 10 minutes), 7 (up to 1 hour), or 8+ (up to 8 hours)"); days are till it's ended.
	var long := str(sp.get("duration", ""))
	for m in _rx("(\\d)\\+? \\((up to \\d+ (?:minutes?|hours?))\\)").search_all(desc):
		if lv >= int(m.get_string(1)):
			long = m.get_string(2)
	var t := _find("(\\d+) (minute|hour)", long)
	if int(sc.get("turns", 0)) > 0:
		out["left"] = int(sc.turns)
		if str(sc.get("till", "")) != "":
			out["till"] = str(sc.till)  # of the caster's next turn (2024's Telekinesis, Sunbeam)
	elif t != null and t.get_string() == "1 minute":
		out["left"] = 10
	elif t != null:
		out["secs"] = int(t.get_string(1)) * {"minute": 60, "hour": 3600}[t.get_string(2)]
	if sc.get("resave", false) == true and sc.get("wake", false) == true:  # 2024's Sleep: one more save, and a failure is Unconscious
		out.merge({"next": true, "then": {"conds": ["Unconscious"], "wake": true}})
	elif sc.get("resave", false) == true:
		out["again"] = true
	for k in ["wake", "unseen"]:
		if sc.get(k, false) == true:
			out[k] = true
	if sc.get("three") is Dictionary:
		out["three"] = {"then": U.ag(sc.three, "then")}
	if str(sc.get("hurt", "")) != "":
		out["hurt"] = str(sc.hurt)
	if "Prone" in out.conds and out.conds.size() > 1 and not "Prone" in U.ag(sc, "stays"):
		out["with"] = ["Prone"]
	out["you"] = str(sc.get("you", ""))
	return out.merged({"say": say(out)})

# What it does besides its conditions, for the player's card: "slowed for 1 minute: speed halved…".
static func say(r: Dictionary) -> String:
	var you := str(r.get("you", ""))
	return " and ".join((r.get("marks", []) as Array).map(func(n):
		var rule := Lasting.rule(n, str(r.get("year", "")) == "2024").trim_suffix(".")
		return "%s: %s" % [(str(n).to_lower() + " " + time_words(r)).strip_edges(), rule.left(1).to_lower() + rule.substr(1)]) + ([you] if you != "" else []))

# Who needs no save: "a creature other than an undead or a construct", "a creature that isn't an Undead or elf",
# "a non-Undead creature", "a humanoid", "a Medium or smaller creature", "100 hit points or fewer".
static func _who(out: Dictionary, s: String) -> void:
	var low := s.to_lower()
	var x := _find("(?:other than|isn't|that aren't) (?:an? )?([a-z]+)(?: or (?:an? )?([a-z]+))?", low)
	var spare := []
	if x != null:
		for i in [1, 2]:
			if x.get_string(i) in KINDS:
				spare.append(x.get_string(i))
	var non := _find("non-([a-z]+) creature", low)
	if non != null:
		spare.append(non.get_string(1))
	if spare.size():
		out["spare"] = spare
	if _find("target is a humanoid", low) != null:
		out["only"] = "humanoid"
	var z := _find("(tiny|small|medium|large|huge) or smaller", low)
	if z != null:
		out["size"] = z.get_string(1).capitalize()
	var hp := _find("(\\d+) hit points or fewer", low)
	if hp != null:
		out["hp"] = int(hp.get_string(1))

# What a failure does, by its words.
static func _effect(s: String, new: bool) -> Dictionary:
	var e := {"conds": [], "say": ""}
	s = _rx("(?i),? instead of the \\w+ condition").sub(s, "", true)
	var low := s.to_lower()
	low = _rx("(?:unless|if) the [a-z ]+ (?:is|isn't) incapacitated").sub(low, "")  # the monster itself (a pit fiend, a medusa)
	for c in CONDS:
		if c == "Prone" and low.contains("swallow"):
			continue  # as it comes out again
		var hit := _find("\\b%s\\b" % c.to_lower(), low)
		if hit == null:
			continue
		# "instead of the Restrained condition", "while Poisoned", "if it is still Restrained", "ends the Charmed": not put on.
		if new and _find("(?:has|have) the [a-z, ]*\\b%s\\b[a-z, ]*conditions?|, (?:and )?%s\\b" % [c.to_lower(), c.to_lower()], low) == null:
			continue
		e.conds.append(c)
	if Lasting.read(low).size():
		e["marks"] = Lasting.read(low)
	# ("… and is immune to this ghost's Possession for 24 hours": not how long it lasts.)
	var t := _find("for (\\d+)(?: \\([^)]*\\))? (minute|hour|day)s?", _rx("[^.,]*\\bimmune to\\b[^.]*").sub(low, "", true))
	var mine := _find("until the (start|end) of (?:its|the target's|the creature's|their) next turn", low)
	var its := _find("until the (start|end) of the (?!target|creature)[a-z' -]+'s? next turn", low)
	if _find("until the end of its turn", low) != null:
		e["left"] = 1
		e["turn"] = true  # this one (a chain devil's mask), and not the next
	elif mine != null:
		e["left"] = 1
		if mine.get_string(1) == "start":
			e["till"] = "its"  # 2014's dretch; "left" for a host older than that
	elif its != null:
		e["till"] = its.get_string(1)
	elif t != null and t.get_string(2) == "minute" and int(t.get_string(1)) == 1:
		e["left"] = 10
	elif t != null:
		e["secs"] = int(t.get_string(1)) * {"minute": 60, "hour": 3600, "day": 86400}[t.get_string(2)]
		var md := _find("for \\d+ \\((\\d*d\\d+)\\) minutes", low)
		if md != null:
			e["mins"] = md.get_string(1)  # a homunculus's 1d10 minutes, rolled as it's sent
	if _find("(?<!whenever it )(?<!each time it )takes (?:any )?damage", low) != null and e.conds.size():
		e["wake"] = true
	var mv := _find("(pushed|pulled) (?:straight )?(?:up to )?(\\d+) feet (?:straight )?(away|toward)", low)
	if mv == null:
		mv = _find("(pushed|pulled) up to (\\d+) (?:feet|ft\\.?) (away|toward)", low)
	if mv != null:
		e["move"] = "%s up to %s feet %s" % [mv.get_string(1), mv.get_string(2), mv.get_string(3)]
	if e.conds.is_empty() and not e.has("move"):
		var w := s.strip_edges()
		if new:
			w = w.get_slice(". ", 0).trim_prefix("The target ")
		w = w.replace("have its speed reduced to 0", "speed 0").trim_prefix("or ").trim_prefix("against this magic or ").trim_prefix("be ").trim_suffix(".")
		e.say = w
	return e

# A hit point maximum that goes down by the damage taken (a wight's Life Drain, a vampire's bite): {type: "" for all
# of it, else that type's part only ("Necrotic")}, {} for none. The slow ones (a mummy's curse, an otyugh's disease:
# dice of their own, every 24 hours) are the DM's.
static func drain_of(s: String) -> Dictionary:
	var m := _find("(?i)hit point maximum (?:is )?(?:reduced|decreases) by an amount equal to the (?:([a-z]+) )?damage taken", s)
	return {"type": m.get_string(1).capitalize()} if m != null else {}

static func drain_words(d: Dictionary) -> String:
	return "hit point maximum down by the %sdamage taken" % (str(d.type).to_lower() + " " if str(d.get("type", "")) != "" else "")

# ---------- what goes with the hit, and what the phone does with it ----------

# Why this character makes no such save: "an elf" ("other than an elf or undead"), "Large", "more than 100 hit
# points". "" when they do. ch: their sheet.
static func spared(r: Dictionary, ch: Dictionary) -> String:
	if ch.is_empty():
		return ""
	var who: Dictionary = ch.identity if ch.get("identity") is Dictionary else {}
	var sp := str(who.get("species", "")).to_lower()
	for k in r.get("spare", []):
		var is_it: bool = (sp.contains("elf") and not sp.contains("half")) or sp.contains("drow") if k == "elf" else sp.contains(str(k))
		if is_it:
			return ("an " if str(k).left(1) in ["a", "e", "i", "o", "u"] else "a ") + str(k)
	var mine: int = load("res://core/grapple.gd").size_now(ch)  # Enlarge, a beast's shape: as it is now (-1: the sheet doesn't say)
	if r.has("size") and mine > SIZES.find(str(r.size)):
		return SIZES[mine]
	if r.get("fresh", false) == true and (r.get("marks", []) as Array).any(func(n): return load("res://core/play.gd").has_condition(ch, n)):
		return "affected by it already"
	if int(r.get("hp", 0)) > 0 and int(load("res://core/engine.gd").compute(ch).hitPoints.current) > int(r.hp):
		return "more than %d hit points" % int(r.hp)
	return ""

# The same save for this character: without what it only puts on someone smaller (fits: a gladiator's Shield Bash knocks
# down a Medium or smaller one, and hurts the others all the same).
static func fit(r: Dictionary, ch: Dictionary) -> Dictionary:
	if not r.has("fits") or ch.is_empty() or load("res://core/grapple.gd").size_now(ch) <= SIZES.find(str(r.fits)):
		return r
	var out := r.duplicate(true)
	for k in ["left", "secs", "till", "again", "sight", "wake", "harm", "then", "next", "five", "marks", "move"]:
		out.erase(k)
	return out.merged({"conds": [], "say": ""}, true)

# 2024's Nightmare (upto): whether this one has so few hit points that it puts them to sleep, with no damage.
static func few(r: Dictionary, ch: Dictionary) -> bool:
	return r.has("upto") and not ch.is_empty() and int(load("res://core/engine.gd").compute(ch).hitPoints.current) <= int(r.upto)

# What a failure does, in short, for the DM: "Paralyzed", "2d8 poison (half on a success)", "Prone".
static func short(r: Dictionary) -> String:
	var l := []
	if str(r.get("dice", "")) != "":
		l.append("%s %s" % [str(r.dice), str(r.get("type", ""))])
	if (r.get("conds", []) as Array).size():
		l.append(" and ".join(r.conds))
	if int(r.get("tire", 0)) > 0:
		l.append("a level of Exhaustion")
	if str(r.get("move", "")) != "":
		l.append(str(r.move))
	if str(r.get("say", "")) != "":
		l.append(str(r.say))
	return " and ".join(l) + (" (half on a success)" if r.get("half", false) == true and str(r.get("dice", "")) != "" else "")

# How long, for the player: "for 1 minute", "until the end of its next turn".
static func time_words(r: Dictionary) -> String:
	if str(r.get("till", "")) in ["start", "end"]:
		return "until the %s of its next turn" % str(r.till)
	if r.get("turn", false) == true:
		return "until this turn ends"
	if int(r.get("left", 0)) == 1:
		return "until the %s of your next turn" % ("start" if str(r.get("till", "")) == "its" else "end")
	if int(r.get("left", 0)) == 10:
		return "for 1 minute"
	return "for " + load("res://core/clock.gd").long(int(r.secs)) if int(r.get("secs", 0)) > 0 else ""

# What a failure does besides its damage, for the player's card: "paralyzed for 1 minute", then what else to know
# ("You save again as each of your turns ends."). [the first, the rest]
static func fail_words(r: Dictionary) -> Array:
	var l := []
	var conds: Array = r.get("conds", [])
	if conds.size():
		var t := time_words(r)
		l.append(" and ".join(conds).to_lower() + (" " + t if t != "" and conds != ["Prone"] else ""))
	if int(r.get("tire", 0)) > 0:
		l.append("a level of Exhaustion")
	for k in ["move", "say"]:
		if str(r.get(k, "")) != "":
			l.append(str(r[k]).trim_prefix(". "))
	var more := []
	var then: Dictionary = r.get("then", {}) if r.get("then") is Dictionary else {}
	if r.get("next", false) == true:
		var tc: Array = then.get("conds", [])
		more.append("You save again as your next turn ends" + (": fail that, and you're %s." % " and ".join(tc).to_lower() if tc.size() else "."))
	elif r.get("again", false) == true:
		more.append("You save again as each of your turns ends.")
	elif r.has("three"):
		var th: Array = U.ag(r.three, "then")
		more.append("You save again as each of your turns ends, till three are made and it's over, or three failed and %s." % ("you're " + " and ".join(th).to_lower() if th.size() else "it stays"))
	elif r.get("unseen", false) == true:
		more.append("You save again as a turn of yours ends out of its sight.")
	if str(r.get("hurt", "")) != "":
		more.append("You save %seach time you take damage%s." % ["again " if more.is_empty() else "", {"adv": ", with advantage", "ours": ", with advantage when its side did it"}.get(r.hurt, "")])
	if r.get("wake", false) == true:
		more.append("Damage ends it.")
	if r.get("lose", false) == true:
		more.append("It ends too if a turn of yours ends out of its sight.")
	var h: Dictionary = r.get("harm", {}) if r.get("harm") is Dictionary else {}
	if h.size() and not str(r.get("say", "")).contains("of its turns"):
		more.append(("Then %s %s at the %s of " + ("%s next turn." if h.get("once", false) == true else "each of %s turns.")) % ["you lose" if str(h.type) == "" else "you take", TurnHarm.dice_words(h) + ("" if str(h.type) == "" else " damage"), str(h.at), "your" if str(h.whose) == "own" else "its"])
	var five: Dictionary = r.get("five", {}) if r.get("five") is Dictionary else {}
	if not five.is_empty():
		var fc: Array = (five.get("conds", []) as Array).filter(func(c): return not c in conds)
		var fw := " and ".join(fc).to_lower() if fc.size() else str(five.get("say", ""))
		if fw != "":
			more.append("Fail by 5 or more: %s too." % fw)
	return [" and ".join(l), " ".join(more)]

const WIRE := ["conds", "left", "secs", "till", "wake", "again", "sight", "next", "five", "then", "say", "move", "tire", "harm", "drain", "marks", "turn", "three", "hurt", "unseen", "with", "zero", "lose", "least"]

# The save as it goes to the player's phone, with the hit (core/table_net.gd call_save): what a failure does. An
# older phone knows only cond and cond_secs beside the damage: a minute, where the rounds would tell it.
static func wire(r: Dictionary) -> Dictionary:
	var out := {}
	for k in WIRE:
		if r.has(k):
			out[k] = r[k]
	var secs := int(r.get("secs", 0))
	return {"rider": out, "cond": ", ".join(r.get("conds", [])), "cond_secs": secs if secs > 0 else (60 if int(r.get("left", 0)) > 0 or str(r.get("till", "")) != "" else 0), "tire": int(r.get("tire", 0))}

# On the phone: the save failed, so the hit's own fields say what take_hit puts on (cond_fail, cond_left, cond_wake,
# cond_till, cond_again, cond_secs). five: by 5 or more. fight: rounds count here, else a clock's seconds.
static func failed_as(h: Dictionary, r: Dictionary, five: bool, fight: bool) -> Dictionary:
	var use: Dictionary = r.five if five and r.get("five") is Dictionary and not (r.five as Dictionary).is_empty() else r
	var conds: Array = (use.get("conds", []) as Array).filter(func(c): return c in CONDS) + Lasting.of(use.get("marks", []))
	h["cond_fail"] = ", ".join(conds)
	for k in ["cond_left", "cond_wake", "cond_till", "cond_again", "cond_secs", "cond_turn", "cond_kept"]:
		h.erase(k)
	var left := clampi(int(use.get("left", 0)), 0, 100)
	var till := str(use.get("till", ""))
	if fight and str(h.get("from_id", "")) != "" and till in ["start", "end"]:
		h["cond_till"] = till
		h["cond_left"] = 1  # for a host older than "till"
	elif fight and left > 0:
		h["cond_left"] = left
		if use.get("turn", false) == true:
			h["cond_turn"] = true
		if till == "its":
			h["cond_till"] = till
	elif left > 0 or till != "":
		h["cond_secs"] = maxi(6, left * 6)
	elif int(use.get("secs", 0)) > 0:
		h["cond_secs"] = clampi(int(use.secs), 6, 86400)
	if use.get("wake", false) == true:
		h["cond_wake"] = true
	if fight and (str(use.get("hurt", "")) != "" or use.get("unseen", false) == true):
		h["cond_kept"] = true  # saved against again, though not as each turn ends (take_hit keeps it: state.turnSaves)
	if fight and (use.get("again", false) == true or use.get("next", false) == true or use.has("three")):
		h["cond_again"] = "%s save, DC %d" % [str(h.get("save_ab", "")).to_upper(), int(h.get("dc", 0))]
	h["does"] = ["move", "say"].map(func(k): return str(use.get(k, "")).trim_prefix(". ")).filter(func(x): return x != "")
	return use

# When they save again against what holds them (core/table_net.gd state.turnSaves), in words: "as your next turn ends".
static func next_words(rec: Dictionary) -> String:
	var l := []
	if rec.get("turns", true) == true:
		l.append("as a turn of yours ends out of its sight" if rec.get("unseen", false) == true else "as your next turn ends")
	if str(rec.get("hurt", "")) != "":
		l.append("when you next take damage")
	return " and ".join(l)

# A spider's, a centipede's or a wasp's poison that brings them to 0 hit points: "the target is stable but poisoned for 1 hour,
# even after regaining hit points, and is paralyzed while poisoned in this way" (2014; 2024's phase spider "becomes
# Stable"). {secs}, {} for any other attack. In 2014 it's the poison's own damage that does it (the save's), except a swarm's.
static func zero(a: Dictionary) -> Dictionary:
	var desc := " ".join(str(a.get("desc", "")).replace("\n", " ").to_lower().split(" ", false))
	var m := _find("\\bto 0 hit points\\b.*\\bstable\\b.*\\bpoisoned\\b.* for (\\d+) hour.*\\bparalyzed\\b", desc)
	return {"secs": int(m.get_string(1)) * 3600} if m != null else {}

const ZERO_SAID := "If it brings them to 0 HP: stable, but poisoned and paralyzed for %s"

# What a hit (2024's, and 2014's web) puts on with no save at all: "If the target is a Medium or smaller creature, it has the Prone
# condition", "and the target has the Poisoned condition until the start of the devil's next turn". {conds, left,
# secs, till, size, drain…} as read's, {} for none. A grapple's, both years: grab. Not a charge's (its own row).
static func put(a: Dictionary) -> Dictionary:
	if not a.has("hit") or not read(a).is_empty():
		return {}
	var held := grab(a)
	if held.size():
		return held
	var desc := " ".join(str(a.get("desc", "")).replace("’", "'").replace("\n", " ").split(" ", false))
	desc = desc.get_slice(" Whenever the Poisoned target finishes a Long Rest", 0)  # 2024's otyugh: that save is the DM's
	desc = desc.get_slice(" The target dies if it is reduced to 0 Hit Points", 0)  # a gibbering mouther's
	var at := desc.find("Hit:")
	var low := drain_of(desc)
	if low.size():
		return {"conds": [], "say": "", "drain": low}  # both years' vampires, 2024's specter, wraith and clay golem
	# 2014's two: a web's Restrained, till they get free (free: the STR check's DC), and the lamia's Intoxicating Touch.
	var web := _find("Hit: The (?:target|creature) is restrained by webbing\\. As an action, [^.]*?DC (\\d+) Strength check", desc)
	if web != null:
		var held_by := {"conds": ["Restrained"], "say": "", "free": int(web.get_string(1)), "web": str(a.get("name", "Web"))}
		_who(held_by, desc)
		return held_by
	if at >= 0 and Lasting.TOUCHED in Lasting.read(desc.to_lower()):
		return {"conds": [Lasting.TOUCHED], "say": "", "secs": 3600}
	if at < 0 or not desc.contains("Attack Roll:") or desc.contains("Saving Throw") or desc.contains("Grappled condition") or desc.contains("to 0 Hit Points") or _find("(?i)\\bmoved \\d+|\\bchooses?\\b|\\bone of the following", desc) != null:
		return {}
	desc = desc.substr(at + 4)
	var out := _effect(desc, true)
	if desc.contains("had Advantage on the attack roll, "):
		out["adv"] = true  # 2024's darkmantle: over the head only then
	if (out.conds as Array).is_empty():
		return {}
	out.say = ""
	out.erase("move")
	_who(out, desc)
	return out

# How far its grapple holds, in feet: the reach of the attack, or of the save, that grapples (a kraken's tentacle, 30; a 2024
# salamander's Constrict, 10). 0: none of its own. No stat block of the free rules has two that differ.
static func grip_feet(st: Dictionary) -> int:
	var out := 0
	for sec in ["actions", "bonus", "reactions", "legendary"]:
		for a in (st.get(sec, []) if st.get(sec) is Array else []):
			var d := " ".join(str(a.get("desc", "")).replace("\n", " ").to_lower().split(" ", false)) if a is Dictionary else ""
			if _find("(?:has the grappled condition|(?:is|are|be) grappled(?! by))", d) == null:
				continue
			var ft := _find("reach (\\d+)", d)
			if ft == null:
				ft = _find("within (\\d+) feet", d)
			if ft != null:
				out = maxi(out, int(ft.get_string(1)))
	return out

# A hit that grapples by itself, both years: "the target is grappled (escape DC 14)", "it has the Grappled condition".
# {conds: Grappled and what lasts until the grapple ends (Restrained, a 2014 rug's Blinded, a 2024 roper's Poisoned), size,
# grab: true, esc: its escape DC (0: not said), most: how many it can hold that way (0: the words don't limit it), only: with
# those full, the hit doesn't grapple}. {} for one that chooses ("Instead of dealing damage, the vampire can grapple the
# target", 2024's rug) or has a save (read).
static func grab(a: Dictionary) -> Dictionary:
	var desc := " ".join(str(a.get("desc", "")).replace("’", "'").replace("\n", " ").to_lower().split(" ", false))
	var hit := desc.substr(maxi(0, desc.find("hit:")))
	if not a.has("hit") or _find("\\b(?<!if )(?:target|creature|it) (?:is grappled(?! by)|has the grappled condition)", hit) == null:
		return {}
	var out := {"conds": ["Grappled"] + ["Restrained", "Blinded", "Poisoned"].filter(func(c): return _find("\\b%s\\b" % c.to_lower(), hit) != null), "say": "", "grab": true, "esc": 0, "most": 1}
	_who(out, desc)
	var esc := _find("escape dc (\\d+)", hit)
	if esc != null:
		out.esc = int(esc.get_string(1))
	var n := _find("(?:has|one of|have) (two|three|four|six|ten) [a-z ]*(?:claws|pincers|tentacles|chains|hands)|doesn't have (two) other creatures grappled", hit)
	if n != null:
		out.most = {"two": 2, "three": 3, "four": 4, "six": 6, "ten": 10}[n.get_string(1) + n.get_string(2)]
	elif hit.contains("the same tendril"):
		out.most = 0
	if hit.contains("isn't already") or hit.contains("other creatures grappled"):
		out["only"] = true
	return out
