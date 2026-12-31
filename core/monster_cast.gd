extends RefCounted
# A monster's spells, to cast from the DM's card (the user's pick A, 2026-12-28: mockups/shots/app/monster-cast-options.jpg;
# ui/dm_cast.gd draws them). Pure: its stat block's Spellcasting in, what a tap casts out, both years' ways of writing it:
#   2014: "- Cantrips (at will): light", "- 3rd level (3 slots): fireball, fly", "can cast invisibility at will", and
#         Innate Spellcasting's "At will: …", "1/day each: …", "can innately cast fog cloud"
#   2024: "At will: Acid Arrow (level 3 version), Fear. 1/day each: Scrying."
# of(st) = [{key, kind: "free" | "slot" | "day" | "recharge", label, level (a slot's), n, spells: [{name, lv: the level it's cast
#   at (0: its own), use: what its times a day are counted under (core/monsters.gd day_uses), before: cast before the fight,
#   dc, hit, mod, by: the caster's level (a cantrip's dice), mute: it casts with no spoken words}]}]
#   "recharge" (2024's pit fiend): n spells a use, main: the one it casts, once in place of which it may cast another;
#   rc: the d6 that brings it back, of: the action it's counted under in the fight (core/table_net.gd "leg", "spend").
#   own: a spell written as an entry of its own, and what it takes ("action", "bonus action", "reaction", "legendary action"): a
#   group named after the entry (entry(), legend()), of: that name in full. Each of its spells has when: the same, words: what the entry adds to
#   the spell, itself: cast on itself alone, plain: 2014's "magically turns invisible", which is no spell cast.
# action(x, year, lv) = the spell as an action of the stat block ({name, desc, hit, dc, dmg}), which ui/dm_card.gd rolls and
#   sends as any other, with {spell: true, lv, rec: its save (core/monster_saves.gd), where: who it reaches, conc, time, heal,
#   late: a save that comes after the cast ("DC 14 DEX"), times: rays that each roll, splash: half its damage on a miss, goes: a save its damage or its hit asks for (Heat Metal),
#   puts: what its hit leaves with no save (LEAVES),
#   lasts: what it does to whoever is in it on later turns (core/monster_zones.gd)}

const Slots := preload("res://core/monster_slots.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const Monsters := preload("res://core/monsters.gd")
const U := preload("res://core/util.gd")
const ABS := ["Strength", "Dexterity", "Constitution", "Intelligence", "Wisdom", "Charisma"]
# Areas the spell data has no size for: [shape, feet] ("burst": a radius; a 20-foot square is within 10).
const AREA := {"Lightning Bolt": ["line", 100], "Flame Strike": ["burst", 10], "Ice Storm": ["burst", 20], "Entangle": ["burst", 10], "Confusion": ["burst", 10], "Moonbeam": ["burst", 5], "Chain Lightning": ["pick", 150]}
# Their save isn't the cast's: one who doesn't want the light on them, one who attacks (Sanctuary), one whose mind it probes…
const NO_SAVE_NOW := ["Light", "Sanctuary", "Detect Thoughts", "Dispel Evil and Good", "Animal Messenger", "Control Water", "Dream"]
# …while these ask one at the cast, though their damage comes later (damageWhen "later").
const SAVE_FIRST := ["Geas", "Phantasmal Killer", "Phantasmal Force", "Weird"]
# Again on its later turns while it lasts, with no slot, and what it takes then (both years: "As a bonus action on your
# turn…"; Telekinesis: "as your action each round for the duration").
const REPEATS := {"Spiritual Weapon": "bonus action", "Heat Metal": "bonus action", "Telekinesis": "action"}
const Zones := preload("res://core/monster_zones.gd")
# These ask nothing as they're cast, but whoever is in them on their turns: in a fight core/turn_due.gd has a line for each; out of
# one the DM asks whoever stands in it, by the card (ui/dm_cast.gd cast).
const IN_IT := ["Web", "Zone of Truth"]
const Lasting := preload("res://core/lasting.gd")
# What it does beside its damage, by the year's words. puts: on a hit, with no save, as core/monster_saves.gd put has it
# (mark: core/fight.gd's, for the next attack roll on them); saves: a hit asks for this one too; rec: more of what its own
# failed save does; later: more damage once, as its next turn ends (up: a die more for each slot level). (Those that only the DM can judge, a statue, a zombie, stay in the spell's words.)
const LEAVES := {
	"2014": {
		"Guiding Bolt": {"puts": {"mark": "Guiding", "till": "end", "say": "the next attack roll on them has advantage"}},
		"Ray of Frost": {"puts": {"conds": [Lasting.CHILLED], "till": "start"}},
		"Shocking Grasp": {"puts": {"conds": [Lasting.SHOCKED], "till": "its", "left": 1}},
		"Plane Shift": {"saves": {"ab": "cha", "conds": [], "say": "sent to another plane"}},
		"Vicious Mockery": {"rec": {"marks": [Lasting.MOCKED], "left": 1}},
		"Thunderwave": {"rec": {"move": "pushed 10 feet away"}},
		"Faerie Fire": {"rec": {"marks": [Lasting.OUTLINED], "left": 10}},
		"Acid Arrow": {"later": {"dice": "2d4", "up": 1}},
		"Harm": {"rec": {"drain": {"type": "Necrotic", "least": 1}, "least": 1, "say": "it can't bring them under 1 hit point"}},
	},
	"2024": {
		"Guiding Bolt": {"puts": {"mark": "Guiding", "till": "end", "say": "the next attack roll on them has advantage"}},
		"Ray of Sickness": {"puts": {"conds": ["Poisoned"], "till": "end"}},
		"Thunderwave": {"rec": {"move": "pushed 10 feet away"}},
		"Faerie Fire": {"rec": {"marks": [Lasting.OUTLINED], "left": 10}},
		"Mind Spike": {"rec": {"say": "their place is known to it while it lasts: no hiding from it, and being invisible doesn't help"}},
		"Harm": {"rec": {"drain": {"type": "Necrotic", "least": 1}}},
		"Acid Arrow": {"later": {"dice": "2d4", "up": 1}},
		"Vitriolic Sphere": {"later": {"dice": "5d4", "up": 0}},  # ("The initial damage increases…")
	}}
const LISTS := "(?i)(cantrips \\(at will\\)|at will|(\\d+)/day(?: each)?) ?: *([^\\n]+?)(?=\\.? (?:\\d+/day|at will)\\b|\\.?\\s*(?:\\n|$))"

static func _find(p: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(p).search(s)

static func of(st: Dictionary) -> Array:
	var out := []
	for part in ["traits", "actions", "bonus"]:
		for a in st.get(part, []) if st.get(part) is Array else []:
			if a is Dictionary and str(a.get("name", "")).to_lower().contains("spellcasting"):
				_read(out, st, a)
	var rank := func(g): return {"cantrips": 0, "will": 1}.get(g.key, 10 + int(g.level) if g.kind == "slot" else 100 - int(g.n))
	out.sort_custom(func(a, b): return rank.call(a) < rank.call(b))
	for part in PARTS:  # after them, in the stat block's order
		for a in st.get(part, []) if st.get(part) is Array else []:
			var g := entry(st, a, part) if a is Dictionary else {}
			if g.size():
				out.append(g)
	return out

const PARTS := {"actions": "action", "bonus": "bonus action", "reactions": "reaction"}

# An entry that is a spell cast, as a group of its own; {} for any other. 2024: "The drider casts Darkness, Faerie Fire, or
# Web, requiring no Material components and using Wisdom as the spellcasting ability (spell save DC 14)", "The dragon uses
# Spellcasting to cast Fear", both with a level of their own at times ("(level 2 version)"). 2014: an imp's Invisibility.
static func entry(st: Dictionary, a: Dictionary, part: String) -> Dictionary:
	var nm := str(a.get("name", "")).get_slice(" (", 0).strip_edges()
	if a.has("hit") or a.has("dmg") or nm == "Multiattack" or nm.to_lower().contains("spellcasting"):
		return {}
	var d := " ".join(str(a.get("desc", "")).replace("’", "'").replace("\n", " ").split(" ", false))
	var when := str(PARTS.get(part, "legendary action"))
	var x := {"when": when, "words": "", "itself": false, "plain": false}
	var gone := _find("magically (?:turns|become) invisible until [^.]*concentration", d) != null
	var m: RegExMatch = null if gone else _find("^(?:While ([^,.]+), )?[Tt]he [\\w' ]+? (?:casts|uses Spellcasting to cast) (?:the )?((?:[^.,(]|\\([^)]*\\)|, (?:or )?(?=[A-Z]))+)", d)
	var its := []
	if m != null:
		var said := _find("^(.+?)(?: spell| in response to .*| on itself)*$", m.get_string(2).strip_edges()).get_string(1)
		its = names_in(said.replace(", or ", ", ").replace(" or ", ", "))
		x.itself = d.contains(" on itself")
		x.words = _besides(d, m.get_string(1))
	elif gone:
		its = names_in("Invisibility")
		x.merge({"itself": true, "plain": true, "words": str(a.desc)}, true)
	if its.is_empty() or its.any(func(y): return SrdSpells.find(str(y.name), "2024").is_empty()):
		return {}
	var by := _by_own(st, a, d)
	var long := _find("duration is (\\d+) hours", d)  # (a vampire's Charm, a sea hag's Illusory Appearance)
	if long != null:
		x["hours"] = int(long.get_string(1))
	if x.plain:
		by["mute"] = true
	var use := Monsters._title(nm).left(60)
	var out := {"key": "own:" + nm, "own": when, "of": str(a.name), "kind": "free", "label": nm, "level": 0, "n": 0, "spells": its.map(func(y): return y.merged(by).merged({"use": use}.merged(x), true))}
	var rc := Monsters.recharge_of(a)
	var day: Array = Monsters.day_uses({part: [a]})
	if rc > 0:
		out.merge({"kind": "recharge", "rc": rc, "n": 1, "main": "", "back": "6" if rc >= 6 else "%d–6" % rc}, true)
	elif day.size():
		out.merge({"kind": "day", "n": int(day[0].n), "rest": day[0].rest}, true)
	return out

# A legendary action that is a spell cast: what it costs and whether it's once a round are its row's (ui/dm_card.gd _legendary).
static func legend(st: Dictionary, a: Dictionary) -> Dictionary:
	var g := entry(st, a, "legendary")
	return g.merged({"kind": "legendary", "cost": Monsters.leg_cost(a), "once": Monsters.leg_once(a)}, true) if g.size() else {}

# What the entry says besides the spell and its numbers: "It can fly up to half its Fly Speed."
static func _besides(d: String, first: String) -> String:
	var out := []
	if first != "":
		out.append("While %s." % first)
	var also := _find(", and (it can [^.]+)\\.", d)
	if also != null:
		out.append(also.get_string(1).left(1).to_upper() + also.get_string(1).substr(1) + ".")
	var rest := RegEx.create_from_string(" : [^.:]+\\.$").sub(d, "")  # (the data's list of its spells, at the end)
	for x in rest.split(". ").slice(1):
		if not x.contains("take this action again"):
			out.append(x.trim_suffix(".") + ".")
	return " ".join(out)

# Its numbers: its own ("using Charisma as the spellcasting ability (spell save DC 17)"), else its Spellcasting's.
static func _by_own(st: Dictionary, a: Dictionary, d: String) -> Dictionary:
	var its := {}
	for part in ["traits", "actions", "bonus"]:
		for x in st.get(part, []) if st.get(part) is Array else []:
			if its.is_empty() and x is Dictionary and str(x.get("name", "")).to_lower().contains("spellcasting"):
				its = x
	var own: bool = _find("using (?:%s) as the" % "|".join(ABS), d) != null
	var by := _by(st, a if own or its.is_empty() else its)
	if int(by.dc) <= 0 and (own or its.size()):  # (one that asks no save doesn't say)
		by.dc = 8 + int(U.num(st.get("prof"))) + int(by.mod)
		by.hit = int(by.dc) - 8
	if not d.contains("uses Spellcasting"):
		by.mute = _find("(?i)requiring no (?:spell )?components", d) != null
	return by

static func _by(st: Dictionary, a: Dictionary) -> Dictionary:
	var d := str(a.get("desc", "")).replace("’", "'")
	var ab := _find("(?i)(?:spell ?casting ability is|using) (%s)" % "|".join(ABS), d)
	var mod := 0
	if ab != null and st.get("abilities") is Array and (st.abilities as Array).size() == 6:
		mod = floori((int(st.abilities[ABS.find(ab.get_string(1).capitalize())]) - 10) / 2.0)
	var dc := _find("(?i)spell save DC (\\d+)", d)
	var hit := _find("([+-]\\d+) to hit with spell attacks", d)
	var lv := _find("(\\d+)(?:st|nd|rd|th)-level spellcaster", d)
	var n := int(dc.get_string(1)) if dc != null else 0
	# (An innate cantrip with no level given: the monster's challenge rating, SRD 5.1 "Innate Spellcasting".)
	return {"dc": n, "hit": int(hit.get_string(1)) if hit != null else maxi(0, n - 8), "mod": mod, "by": int(lv.get_string(1)) if lv != null else int(float(st.get("cr", 0))),
		"evil": str(st.get("alignment", "")).to_lower().contains("evil"),
		"mute": _find("(?i)requiring no (?:spell )?components", d) != null}  # (a unicorn's; "no material components" still has its words)

static func _read(out: Array, st: Dictionary, a: Dictionary) -> void:
	var d := str(a.get("desc", "")).replace("’", "'")
	var by := _by(st, a)
	var put := func(key: String, kind: String, label: String, more: Dictionary, names: Array) -> void:
		var i := out.find_custom(func(g): return g.key == key)
		if i < 0:
			out.append({"key": key, "kind": kind, "label": label, "level": 0, "n": 0, "spells": []}.merged(more, true))
			i = out.size() - 1
		for x in names:
			if not out[i].spells.any(func(y): return y.name == x.name):
				out[i].spells.append(x.merged(by))
	for m in RegEx.create_from_string(LISTS).search_all(d):
		var what := m.get_string(1).to_lower()
		if what.begins_with("cantrips"):
			put.call("cantrips", "free", "Cantrips", {}, names_in(m.get_string(3)))
		elif what == "at will":
			put.call("will", "free", "At will", {}, names_in(m.get_string(3)))
		else:
			var k := m.get_string(2)
			put.call("day" + k, "day", k + "/day", {"n": int(k)}, names_in(m.get_string(3)))
	for s in Slots.of({"traits": [a]}):
		var raw := _find("(?i)%d(?:st|nd|rd|th)[ -]level \\(\\d+ slots?\\):? *([^\\n]*)" % s.level, d)  # (with its stars: cast before the fight)
		put.call(s.name, "slot", Slots.said(s.level), {"level": s.level, "n": s.n}, names_in(raw.get_string(1) if raw != null else s.spells))
	var will := _find("(?i) can cast ([^.\\n:]+?) at will", d)
	if will != null:  # the archmage's "disguise self and invisibility"
		put.call("will", "free", "At will", {}, names_in(will.get_string(1).replace(" and ", ", ")))
	if out.is_empty() and d.contains(" casts "):  # 2024's pit fiend: "casts Fireball (level 5 version) twice", its spells named at the end
		var last := _find(": ([A-Z][^.:]+)\\.$", d.strip_edges())
		var rc := Monsters.recharge_of(a)
		var twice := _find(" casts ([A-Z][A-Za-z' ]+?)(?: \\([^)]*\\))? twice", d)
		var its := {} if rc <= 0 else {"rc": rc, "of": str(a.name), "n": 2 if twice != null else 1, "main": twice.get_string(1) if twice != null else ""}
		put.call("its", "free" if rc <= 0 else "recharge", "Spells" if rc <= 0 else "Recharge %s" % ("6" if rc >= 6 else "%d–6" % rc), its, names_in(last.get_string(1) if last != null else "").map(func(x):
			var v := _find("%s \\(level (\\d+)" % x.name, d)
			return x.merged({"lv": int(v.get_string(1)) if v != null else 0}, true)))
	var one := _find("(?i) can innately cast ([a-z' ]+?)(?: \\([^)]*\\))?(?:,| at will|\\.)", d)
	if one != null and not SrdSpells.find(one.get_string(1), "2014").is_empty():  # the mephits' one spell, counted under the trait's name
		var said := (str(a.get("usage", "")) + " " + str(a.get("name", ""))).to_lower()
		var k := _find("(\\d+)\\s*/\\s*day", said)
		var x := names_in(one.get_string(1))
		if k != null:
			put.call("day" + k.get_string(1), "day", k.get_string(1) + "/day", {"n": int(k.get_string(1))},
				x.map(func(y): return y.merged({"use": Monsters._title(str(a.name).get_slice(" (", 0).strip_edges())}, true)))
		else:
			put.call("will", "free", "At will", {}, x)

# "acid arrow (level 3 version), mage armor*, and fear" → its names, titled, each {name, lv, use, before}.
static func names_in(s: String) -> Array:
	var out := []
	for m in RegEx.create_from_string("([^,(]+)(?:\\(([^)]*)\\))?").search_all(s):
		var raw := m.get_string(1).strip_edges().trim_prefix("and ")
		var n := raw.replace("*", "").strip_edges().trim_suffix(".").strip_edges()
		if n == "":
			continue
		var v := _find("(?i)level (\\d+)", m.get_string(2))
		var long := _find("(?i)\\blasts (\\d+) hours", m.get_string(2))
		var sp := SrdSpells.find(n, "2014")  # (its name as the book writes it: Blindness/Deafness)
		out.append({"name": str(sp.get("name", Monsters._title(n))), "lv": int(v.get_string(1)) if v != null else 0, "use": Monsters._title(n), "before": raw.contains("*") or m.get_string(2).contains("before combat") or m.get_string(2).contains("included in AC"),
			"hours": int(long.get_string(1)) if long != null else 0, "anew": m.get_string(2).contains("casts the spell again"),  # (2024's dryad: its Charm Monster)
			"no_conc": _find("(?i)\\bno concentration\\b", m.get_string(2)) != null})  # (2024's dragons, couatl and deva: their Shapechange)
	return out

# The level it's cast at: the slot's, the one its words give, else its own. 0: a cantrip.
static func level(x: Dictionary, year: String, lv := 0) -> int:
	return maxi(maxi(lv, int(x.lv)), int(SrdSpells.find(str(x.name), year).get("level", 0)))

# "Fireball, level 5" (the user, 2026-12-28): what its button says.
static func said(x: Dictionary, year: String, lv := 0) -> String:
	var n := level(x, year, lv)
	return load("res://core/play.gd").cast_words(str(x.name), n)

# Whether a higher slot gives it more: listed under those slots too.
static func grows(x: Dictionary, year: String) -> bool:
	var sp := SrdSpells.find(str(x.name), year)
	return int(sp.get("level", 0)) > 0 and _find("At Higher Levels|Higher-Level Spell Slot", str(sp.get("description", ""))) != null

static func action(x: Dictionary, year: String, slot := 0) -> Dictionary:
	var sp := SrdSpells.find(str(x.name), year)
	var lv := level(x, year, slot)
	var out := {"name": str(x.name), "desc": words(sp), "spell": true, "year": year, "lv": lv, "conc": sp.get("concentration") == true and x.get("no_conc", false) != true \
		and not SrdSpells.NO_CONC.get(str(x.name), {}).get(year, []).any(func(s): return lv >= int(s[0])), "time": str(x.get("when", sp.get("castingTime", ""))), "times": 1}
	if sp.is_empty():
		return out
	var up := lv - int(sp.level)
	var dmg := dice(x, sp, lv) if str(sp.get("damageWhen", "")) in ["", "again"] else []
	var rg := U.dg(sp, "range")
	var feet := int(U.num(rg.get("feet")))
	if sp.get("attack") != null:
		var far: bool = str(sp.attack) != "melee"
		var apart := not far and feet > 5  # Spiritual Weapon: it appears within range and strikes from there, its caster stays put
		if apart:
			out["apart"] = true
		out["hit"] = int(x.hit)
		out["desc"] = "%s Spell Attack: %+d to hit, %s, one target. " % ["Ranged" if far else "Melee", int(x.hit), "range %d ft." % feet if far else ("reach %d ft. (from where it appears)" % (feet + 5) if apart else "reach 5 ft.")] + out.desc
		out["times"] = SrdSpells.darts(sp, lv) if SrdSpells.MULTI.has(str(sp.name)) else 1
		if SrdSpells.splashes(str(sp.name)):
			out["splash"] = true
	elif str(sp.name) == "Heat Metal":  # its damage has no save; one holding the metal then saves or drops it (both years)
		out["goes"] = {"ab": "con", "dc": int(x.dc), "conds": [], "say": "the hot metal is dropped; still held or worn, it's disadvantage on attack rolls and ability checks until its caster's next turn"}
	elif sp.get("save") != null and not str(sp.name) in NO_SAVE_NOW and (str(sp.get("damageWhen", "")) != "later" or str(sp.name) in SAVE_FIRST or str(sp.name) in IN_IT):
		var rec := MonsterSaves.spell(str(x.name), year, lv, true)
		if rec.size():
			for k in ["dmg", "name", "year"]:
				rec.erase(k)
			if int(x.get("hours", 0)) > 0 and rec.has("secs"):  # "lasts 24 hours; ends early if the dryad casts the spell again"
				rec["secs"] = int(x.hours) * 3600
				rec["note"] = str(rec.get("note", "")).replace("for an hour", "for %d hours" % int(x.hours)) + (" Cast again, it ends." if x.get("anew", false) else "")
			rec["dc"] = int(x.dc)
			rec["half"] = dmg.size() > 0 and SrdSpells.half(sp)
			out["dc"] = {"n": int(x.dc), "ab": str(rec.ab).to_upper()}
			out["rec"] = rec
			var many: Array = AREA.get(str(sp.name), [])
			out["where"] = {"kind": many[0], "feet": many[1], "width": 5} if many.size() else where(rg, feet, rec.many or (up > 0 and _find("(?i)additional (?:creature|humanoid|target|beast)", str(sp.get("description", ""))) != null))
			out["desc"] = "DC %d saving throw%s%s. " % [int(x.dc), ", from a point it picks" if out.where.kind == "burst" else "", ", half as much damage on a success" if rec.half else ""] + _rest(out.desc)
			if str(sp.name) in IN_IT:
				rec.merge(Zones.leaves(str(sp.name), year, int(x.dc)), true)
	var more: Dictionary = LEAVES[year].get(str(sp.name), {}) if LEAVES.has(year) else {}
	if more.has("puts"):
		out["puts"] = {"conds": [], "say": ""}.merged(more.puts, true)
	if more.has("later"):
		var acid: Dictionary = load("res://core/turn_harm.gd").ACID.merged({"dice": "%dd4" % (int(str(more.later.dice).get_slice("d", 0)) + up * int(more.later.up))})
		if out.has("rec"):
			out.rec["harm"] = acid
		else:
			out["puts"] = {"conds": [], "say": "", "harm": acid}
	if more.has("saves"):
		out["goes"] = (more.saves as Dictionary).merged({"dc": int(x.dc)})
	if more.has("rec") and out.has("rec"):
		out.rec.merge((more.rec as Dictionary).duplicate(true), true)
	if Zones.rule(str(sp.name), year).size():
		out["lasts"] = lasts(x, sp, year, lv)
	# A save that comes later (a Web's, as somebody walks into it; a Sanctuary's, as they attack): said, asked by hand.
	if sp.get("save") != null and str(sp.name) != "Light" and int(x.dc) > 0 and not ["rec", "hit", "goes"].any(func(k): return out.has(k)) and (not out.has("lasts") or Zones.rule(str(sp.name), year).has("put")):
		out["late"] = "DC %d %s" % [int(x.dc), str(sp.save).to_upper()]
	if dmg.size():
		out["dmg"] = dmg
	elif str(U.orv(sp.get("healing"), "")) != "":
		out["heal"] = heal(x, sp, lv)
	return out

# What it does to whoever is in it on later turns (core/monster_zones.gd): its save ("" for none), its dice, how long.
static func lasts(x: Dictionary, sp: Dictionary, year: String, lv: int) -> Dictionary:
	var its := dice(x, sp, lv) if not str(sp.name) in ["Web", "Zone of Truth"] else []  # (a Web's dice are for one that burns)
	var d: Dictionary = its[0] if its.size() else {"dice": "", "type": ""}
	if str(sp.name) == "Ice Knife":  # the shard's burst
		var b: Dictionary = SrdSpells.SECOND["Ice Knife"]["2024"]
		d = {"dice": "%dd6" % (int(str(b.dice).get_slice("d", 0)) + lv - int(sp.level)), "type": str(b.type)}
	# "radiant damage (if you are good or neutral) or … necrotic damage (if you are evil)" (both years).
	var type: String = "necrotic" if str(sp.name) == "Spirit Guardians" and x.get("evil", false) == true else str(d.type)
	return {"y": year, "ab": "" if Zones.rule(str(sp.name), year).get("plain", false) else str(sp.save), "dc": int(x.dc), "dice": str(d.dice), "type": type, "half": SrdSpells.half(sp) and d.dice != "" and str(sp.name) != "Ice Knife",
		"conc": sp.get("concentration") == true, "rounds": maxi(1, SrdSpells.rounds_of(str(sp.get("duration", ""))))}

# (Whether a save still halves its damage is said once, by the line before its words: ui/dm_card.gd saves_half reads them.)
static func _rest(s: String) -> String:
	return RegEx.create_from_string("(?i)\\bhalf\\b").sub(s, "part", true)

# Its damage at that level: [{dice, type}], the second kind too (Ice Storm's cold).
static func dice(x: Dictionary, sp: Dictionary, lv: int) -> Array:
	var dm := U.dg(sp, "damage")
	if str(dm.get("dice", "")) == "":
		return []
	var d := str(dm.dice)
	if str(dm.get("scaling", "")) == "character-level":
		for s in U.ag(dm, "steps"):
			if int(x.by) >= int(s.level):
				d = str(s.dice)
	else:
		d = SrdSpells.dice_at(sp, SrdSpells.with_plus(d, int(x.mod) if SrdSpells.adds_mod(sp) else 0), lv)
	if str(sp.name) == "Magic Missile":  # its darts strike together: all of them at one, unless the DM shares them out
		var n := SrdSpells.darts(sp, lv)
		d = "%dd4+%d" % [n, n]
	var out := [{"dice": d, "type": str(U.orv(dm.get("type"), ""))}]
	if dm.get("plus") is Dictionary:
		out.append({"dice": SrdSpells.dice_at({"level": sp.level, "damage": dm.plus}, str(dm.plus.dice), lv), "type": str(U.orv(dm.plus.get("type"), ""))})
	return out

# What it heals at that level: "2d8+3"; a flat number (Heal's 70) as it is.
static func heal(x: Dictionary, sp: Dictionary, lv: int) -> String:
	var d := str(sp.healing)
	var txt := str(sp.get("description", ""))
	var b := _find("^(\\d+)d(\\d+)$", d)
	var more := _find("(?i)healing increases by (\\d+)(?:d(\\d+))? for each", txt)
	var up := lv - int(sp.level)
	if b == null:
		return str(int(d) + (up * int(more.get_string(1)) if more != null else 0))
	if more != null and more.get_string(2) == b.get_string(2):
		d = "%dd%s" % [int(b.get_string(1)) + up * int(more.get_string(1)), b.get_string(2)]
	return SrdSpells.with_plus(d, int(x.mod) if txt.contains("your spellcasting ability modifier") else 0)

# Who it reaches, as core/monster_saves.gd where has it; "pick": several, each picked (Hold Person with a higher slot).
static func where(rg: Dictionary, feet: int, many: bool) -> Dictionary:
	var size := int(U.num(rg.get("aoeValue")))
	var own: bool = str(rg.get("origin", "")) == "Self"
	match str(U.orv(rg.get("aoeType"), "")).to_lower():
		"cone":
			return {"kind": "cone", "feet": size}
		"line":
			return {"kind": "line", "feet": size, "width": 5}
		"":
			return {"kind": "pick" if many else "one", "feet": feet if feet > 0 else -1}
		"cube", "square":
			return {"kind": "near", "feet": size} if own else {"kind": "burst", "feet": ceili(size / 2.0)}
	return {"kind": "near" if own else "burst", "feet": size}

# What it does, in its first words: the DM reads the rest in the spell.
static func words(sp: Dictionary) -> String:
	var s := RegEx.create_from_string("<[^>]+>").sub(str(U.orv(sp.get("description"), "")).replace("</p>", " "), "", true).replace("&nbsp;", " ").replace("&amp;", "&")
	s = " ".join(s.replace("\n", " ").split(" ", false))
	for x in [" Using a Higher-Level Spell Slot.", " At Higher Levels."]:  # (a monster has its level already)
		s = s.get_slice(x, 0)
	if s.length() <= 240:
		return s
	var end := s.rfind(". ", 240)
	return s.left(end + 1) if end > 60 else s.left(238).rstrip(" ,") + "…"
