# A second class (or a third), taken at a level-up: SRD 5.1 and SRD 5.2, "Multiclassing". What a class
# asks for (13s, in the new class and in every class you have), what its first level gives someone who
# isn't new (not all it gives at character level 1), and the class put on the character at level 0, so
# core/level_up.gd's plan and apply take it to 1 as they'd take any class one up.
# The builds need it (core/build_plan.gd: a Paladin / Monk), and the level-up window offers it.
extends RefCounted

const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const Edition := preload("res://core/edition.gd")

const LEAST := 13
# The abilities a class asks for: every group, one ability of it at 13 ("Strength or Dexterity" is one
# group of two). The same in both years: 2014's Multiclassing Prerequisites, 2024's Primary Ability.
const NEEDS := {"Barbarian": [["str"]], "Bard": [["cha"]], "Cleric": [["wis"]], "Druid": [["wis"]], "Fighter": [["str", "dex"]],
	"Monk": [["dex"], ["wis"]], "Paladin": [["str"], ["cha"]], "Ranger": [["dex"], ["wis"]], "Rogue": [["dex"]], "Sorcerer": [["cha"]],
	"Warlock": [["cha"]], "Wizard": [["int"]]}
# What the first level of a class that isn't your first gives. 2014: the Multiclassing Proficiencies
# table. 2024: each class's "As a Multiclass Character". skill: one from the class's list (a bard's is
# any); tool: one of the class's.
const GAINS := {
	"2014": {
		"Barbarian": {"prof": ["shields", "simple-weapons", "martial-weapons"]},
		"Bard": {"prof": ["light-armor"], "skill": true, "tool": true},
		"Cleric": {"prof": ["light-armor", "medium-armor", "shields"]},
		"Druid": {"prof": ["light-armor", "medium-armor", "shields"]},
		"Fighter": {"prof": ["light-armor", "medium-armor", "shields", "simple-weapons", "martial-weapons"]},
		"Monk": {"prof": ["simple-weapons", "shortsword"]},
		"Paladin": {"prof": ["light-armor", "medium-armor", "shields", "simple-weapons", "martial-weapons"]},
		"Ranger": {"prof": ["light-armor", "medium-armor", "shields", "simple-weapons", "martial-weapons"], "skill": true},
		"Rogue": {"prof": ["light-armor", "thieves-tools"], "skill": true},
		"Sorcerer": {}, "Warlock": {"prof": ["light-armor", "simple-weapons"]}, "Wizard": {}},
	"2024": {
		"Barbarian": {"prof": ["shields", "martial-weapons"]},
		"Bard": {"prof": ["light-armor"], "skill": true, "tool": true},
		"Cleric": {"prof": ["light-armor", "medium-armor", "shields"]},
		"Druid": {"prof": ["light-armor", "shields"]},
		"Fighter": {"prof": ["light-armor", "medium-armor", "shields", "martial-weapons"]},
		"Monk": {},
		"Paladin": {"prof": ["light-armor", "medium-armor", "shields", "martial-weapons"]},
		"Ranger": {"prof": ["light-armor", "medium-armor", "shields", "martial-weapons"], "skill": true},
		"Rogue": {"prof": ["light-armor", "thieves-tools"], "skill": true},
		"Sorcerer": {}, "Warlock": {"prof": ["light-armor"]}, "Wizard": {}}}

# "One musical instrument of your choice" (both years): the free rules' ten, as D&D Beyond names their
# proficiencies (Duet, 2026-12-23: only the bard's starting three were offered).
const INSTRUMENTS := ["lute", "flute", "drum", "bagpipes", "dulcimer", "horn", "lyre", "pan-flute", "shawm", "viol"]

# ---------- may they? ----------

# "WIS 13", "STR or DEX 13", "DEX 13 and WIS 13".
static func needs_text(cname: String) -> String:
	return " and ".join(NEEDS.get(cname, []).map(func(g): return "%s %d" % [" or ".join(g.map(func(a): return Rules.SHORT[a])), LEAST]))

# The groups of a class's that these scores ({str: 14, …}) don't reach: ["WIS 13 (yours is 10)"].
static func short_of(scores: Dictionary, cname: String) -> Array:
	var out := []
	for g in NEEDS.get(cname, []):
		if not g.any(func(a): return int(U.num(scores.get(a, 0))) >= LEAST):
			out.append("%s %d (yours is %s%s)" % [" or ".join(g.map(func(a): return Rules.SHORT[a])), LEAST, " and ".join(g.map(func(a): return str(int(U.num(scores.get(a, 0)))))),
				": items and Wild Shape don't count" if g.any(func(a): return a in scores.get("shown", [])) else ""])
	return out

# The scores the 13s are asked of: the character's own (the user's pick, 2026-12-23), not Gauntlets of Ogre
# Power's 19 nor a Wild Shape bear's. shown: what the sheet shows instead, where that's another number.
static func scores_of(ch: Dictionary) -> Dictionary:
	var out := Rules.own_scores(ch)
	var ab: Dictionary = Rules.compute(ch).abilities
	out["shown"] = Rules.ABILS.filter(func(a): return int(ab[a].score) != int(out[a]))
	return out

# Why these scores don't allow class `cname` beside the classes they have (the new one's 13s and every
# old one's), a line each; [] when they do.
static func why_not(scores: Dictionary, have: Array, cname: String) -> Array:
	var out := []
	for n in [cname] + have:
		var miss := short_of(scores, str(n))
		if miss.size():
			out.append("%s needs %s" % [str(n), " and ".join(miss)])
	return out

static func names(ch: Dictionary) -> Array:
	return U.ag(ch, "classes").map(func(c): return str(c.get("name", "")))

# The free rules' classes this character hasn't got: [{name, needs, why: [lines]}], those the scores
# allow first.
static func offers(ch: Dictionary) -> Array:
	var have := names(ch)
	var low := have.map(func(n): return n.to_lower())
	var sc := scores_of(ch)
	var can := []
	var not_yet := []
	for n in NEEDS:
		if n.to_lower() in low:
			continue
		var why := why_not(sc, have, n)
		(can if why.is_empty() else not_yet).append({"name": n, "needs": needs_text(n), "why": why})
	return can + not_yet

# ---------- what its first level gives ----------

# {prof: [what isn't had yet], skills: [to pick one of] , skill: the suggested one, tools: […], tool}.
static func gains(ch: Dictionary, cname: String) -> Dictionary:
	var y := Edition.own(ch)
	var g: Dictionary = GAINS["2024" if y == "2024" else "2014"].get(cname, {})
	var had := {}
	for m in U.ag(ch, "modifiers"):
		if m is Dictionary and str(m.get("type", "")) == "proficiency":
			had[str(m.get("subType", ""))] = true
	var cl: Dictionary = load("res://core/maker.gd").classes(y).get(cname, {})
	var out := {"prof": g.get("prof", []).filter(func(p): return not had.has(p)), "skills": [], "skill": "", "tools": [], "tool": ""}
	if g.get("skill", false):
		out.skills = cl.skills.from.filter(func(s): return not had.has(s))
		for s in cl.skills.best + out.skills:
			if s in out.skills:
				out.skill = s
				break
	if g.get("tool", false):
		out.tools = (INSTRUMENTS if cname == "Bard" else cl.tools).filter(func(x): return not had.has(x))
		out.tool = str(out.tools[0]) if out.tools.size() else ""
	return out

# The same as the sheet's proficiencies, with the skill and the tool picked: what the new class's own choices
# go by (core/maker.gd asks: a rogue's Expertise with the thieves' tools just learned).
static func trained(g: Dictionary, skill: String, tool: String) -> Array:
	return (g.get("prof", []) + [skill, tool]).filter(func(x): return str(x) != "").map(func(x): return {"type": "proficiency", "subType": str(x)})

# ---------- on the character, at level 0 ----------

static func entry(ch: Dictionary, cname: String) -> Dictionary:
	var srd: Dictionary = load("res://core/level_up.gd").srd_class(ch, cname)
	return {"name": cname, "subclass": null, "level": 0, "hitDie": int(srd.get("die", 8)), "hitDiceUsed": 0, "starting": false, "spellcasting": null,
		"joined": true}  # taken in the app: core/maker.gd grow works out all it brings, on an imported character too

# The character with the new class at level 0, for core/level_up.gd's plan (the index: classes.size() - 1).
# The rest is shared, not copied: only to look at.
static func joined(ch: Dictionary, cname: String) -> Dictionary:
	var out := ch.duplicate()
	out["classes"] = U.ag(ch, "classes") + [entry(ch, cname)]
	return out

# The class put on for real, at level 0: its index, or -1 when the character has it already or the free
# rules don't have it.
static func join(ch: Dictionary, cname: String) -> int:
	if not NEEDS.has(cname) or names(ch).any(func(n): return n.to_lower() == cname.to_lower()):
		return -1
	if not (ch.get("classes") is Array):
		ch["classes"] = []
	ch.classes.append(entry(ch, cname))
	return ch.classes.size() - 1

# An Unarmored Defense already there (a barbarian's by CON, a monk's by WIS), in any character's file.
static func has_unarmored(ch: Dictionary) -> bool:
	return U.ag(ch, "modifiers").any(func(m): return m is Dictionary and str(m.get("type", "")) == "set" and str(m.get("subType", "")) == "unarmored-armor-class" and str(m.get("ability", "")) in ["con", "wis"])

# A counter two classes both have, each its own (2024: "this class's Channel Divinity"): the second's name.
static func own_use(use: String, cname: String) -> String:
	return "%s (%s)" % [use, cname]
