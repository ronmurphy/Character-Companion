# SRD section 2, species, backgrounds and feats (docs/srd/02-species-backgrounds-feats.md): the rules no
# other check has. SRD 5.1 pages 3 to 7, 60, 61 and 75; SRD 5.2.1 pages 83 to 88.
#   godot --headless --path app -s res://tests/srd_origins_check.gd
extends SceneTree

const LevelUp := preload("res://core/level_up.gd")
const Maker := preload("res://core/maker.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const U := preload("res://core/util.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _make(y: String, cn: String, more := {}) -> Dictionary:
	return JSON.parse_string(JSON.stringify(Maker.make({"year": y, "class": cn, "id": "x"}.merged(more, true))))

func _trained(ch: Dictionary) -> Array:
	return Rules.compute(ch).skills.filter(func(s): return s.prof >= 1).map(func(s): return s.id)

func _tools(ch: Dictionary) -> Array:
	return Rules.compute(ch).proficiencies.tools

func _initialize() -> void:
	_twice()
	_twice_tools()
	_boons()
	_resourceful()
	_powerful()
	print("%d failure(s)" % fails)
	quit(1 if fails else 0)

# "If a character would gain the same proficiency from two different sources, he or she can choose a
# different proficiency of the same kind (skill or tool) instead" (2014, page 60).
func _twice() -> void:
	var bad := []
	var n := 0
	var again := 0
	for cn in Maker.classes("2014"):
		for sp in Maker.species("2014"):
			for bg in Maker.backgrounds("2014"):
				var c := Maker.fill({"year": "2014", "class": cn, "species": sp.name, "background": bg.name})
				var all := {}
				for s in Maker.fixed_skills(c) + c.skills + c.free_skills:
					all[s] = true
				var own: int = Maker._species_trains(c).filter(func(x): return Rules.SKILLS.any(func(s): return s[0] == x)).size()
				n += 1
				again += Maker.twice(c).size()
				if all.size() != 2 + own + int(U.dg(sp, "pick").get("skill", 0)) + int(Maker.classes("2014")[cn].skills.n):
					bad.append([cn, sp.name, bg.name, all.keys()])
	ok("2014: every species, background and class gets each of its skills (%d ways, %d with one twice)" % [n, again], bad.is_empty() and n == 12 * 9 * 11 and again > 0, bad.slice(0, 4))
	var elf := _make("2014", "Fighter", {"species": "Elf", "background": "Guard"})
	ok("an elf who was a guard: Perception twice, so one more skill of their own", elf.made.free_skills.size() == 1 and _trained(elf).size() == 5, _trained(elf))
	elf = _make("2014", "Fighter", {"species": "Elf", "background": "Guard", "free_skills": ["religion"]})
	ok("…the one they pick", elf.made.free_skills == ["religion"] and "religion" in _trained(elf) and _trained(elf).size() == 5, _trained(elf))
	elf = _make("2014", "Fighter", {"species": "Elf", "background": "Guard", "free_skills": ["intimidation"]})
	ok("…not one they have", not "intimidation" in elf.made.free_skills and _trained(elf).size() == 5, elf.made.free_skills)
	var orc := _make("2014", "Barbarian", {"species": "Half-Orc", "background": "Guard"})
	ok("a half-orc guard's Intimidation the same", orc.made.free_skills.size() == 1 and _trained(orc).size() == 5, _trained(orc))
	elf = _make("2014", "Fighter", {"species": "Elf", "background": "Acolyte"})
	ok("nothing twice: nothing more", elf.made.free_skills.is_empty() and _trained(elf).size() == 5, _trained(elf))
	# The species changes under a class that already gave the skill, and back.
	var f := _make("2014", "Fighter", {"species": "Human", "background": "Acolyte", "skills": ["perception", "athletics"], "level": 3})
	Maker.change_species(f, {"species": "Elf"})
	ok("a fighter trained in Perception becomes an elf: another skill", f.made.free_skills.size() == 1 and _trained(f).size() == 5 and "perception" in _trained(f), _trained(f))
	Maker.change_species(f, {"species": "Human"})
	ok("…and a human again: without it", f.made.free_skills.is_empty() and _trained(f).size() == 4 and "perception" in _trained(f), _trained(f))
	var h := _make("2014", "Bard", {"species": "Half-Elf", "background": "Guard"})
	Maker.change_species(h, {"species": "Half-Elf"})
	ok("a half-elf's two stay two", h.made.free_skills.size() == 2 and _trained(h).size() == 7, _trained(h))

func _twice_tools() -> void:
	var bg := {"name": "Lock Child", "line": "", "skills": ["deception", "stealth"], "tools": ["thieves-tools"], "languages": 0, "items": [], "gold": 0, "book": true}
	var r := _make("2014", "Rogue", {"species": "Human", "own_background": bg, "background": "Lock Child"})
	ok("a rogue whose background has thieves' tools too: another tool", _tools(r).size() == 2 and "Thieves' Tools" in _tools(r), _tools(r))
	r = _make("2014", "Rogue", {"species": "Human", "own_background": bg, "background": "Lock Child", "tools": {"again": ["cooks-utensils"]}})
	ok("…the one they pick", _tools(r) == ["Thieves' Tools", "Cook's Utensils"], _tools(r))
	bg.tools = ["tinkers-tools"]
	var g := _make("2014", "Wizard", {"species": "Gnome", "own_background": bg, "background": "Lock Child", "tools": {"species_again": ["cooks-utensils"]}})
	ok("a rock gnome's tinker's tools the same", _tools(g) == ["Tinker's Tools", "Cook's Utensils"], _tools(g))
	Maker.change_species(g, {"species": "Human"})
	ok("…gone with the gnome", _tools(g) == ["Tinker's Tools"] and not g.made.tools.has("species_again"), [_tools(g), g.made.tools])
	var c := _make("2024", "Rogue", {"species": "Orc", "background": "Criminal"})
	ok("2024 has no such rule: a rogue who was a criminal has one", _tools(c) == ["Thieves' Tools"], _tools(c))

# 2024, page 88: which scores each boon raises.
func _boons() -> void:
	var own := {"Boon of Irresistible Offense": ["strength", "dexterity"], "Boon of Spell Recall": ["intelligence", "wisdom", "charisma"]}
	for f in LevelUp.data("2024").feats:
		if str(f.type) == "epic-boon":
			ok("%s raises %s" % [f.name, " or ".join(own.get(f.name, ["any score"]))], str(f.asi["from"]) == str(own.get(f.name, "any")) and int(f.asi.max) == 30, f.asi)
			ok("…and says so", str(f.text).contains("one ability score of your choice") != own.has(f.name))

	var seer := _make("2024", "Fighter", {"level": 19})
	var far := func() -> Array: return Rules.compute(seer).senses.filter(func(x): return x.name == "Truesight").map(func(x): return int(x.value))
	ok("no Truesight without its boon", far.call() == [], far.call())
	seer.features.append({"name": "Boon of Truesight", "kind": "feat"})
	ok("the Boon of Truesight: 60 feet", far.call() == [60], far.call())

# 2024, page 86: "You gain Heroic Inspiration whenever you finish a Long Rest."
func _resourceful() -> void:
	var h := _make("2024", "Fighter", {"species": "Human", "background": "Soldier"})
	Play.set_inspiration(h, false)
	Play.short_rest(h)
	ok("a 2024 human: nothing on a short rest", not Play.inspiration(h))
	Play.long_rest(h)
	ok("…Heroic Inspiration on a long one", Play.inspiration(h))
	for x in [["2024", "Orc"], ["2014", "Human"]]:
		var o := _make(x[0], "Fighter", {"species": x[1]})
		Play.long_rest(o)
		ok("not a %s %s" % [x[0], x[1].to_lower()], not Play.inspiration(o))

# 2024, page 86: a goliath counts "as one size larger when determining your carrying capacity".
func _powerful() -> void:
	var cap := func(ch: Dictionary, size: String) -> int:
		ch.identity.size = size
		return int(Rules.carrying(ch, 10).capacity)
	var g := _make("2024", "Fighter", {"species": "Goliath"})
	ok("a goliath carries as a Large one: 30 x Strength", cap.call(g, "Medium") == 300, cap.call(g, "Medium"))
	ok("…Large (a spell): as a Huge one", cap.call(g, "Large") == 600)
	var o := _make("2024", "Fighter", {"species": "Orc"})
	ok("an orc: 15 x", cap.call(o, "Medium") == 150 and cap.call(o, "Small") == 150 and cap.call(o, "Tiny") == 75)
	o.features.append({"name": "Hidden Strength", "kind": "species", "description": "You count as one size larger when determining your carrying capacity."})
	ok("the same words on a sheet from a book", cap.call(o, "Medium") == 300 and cap.call(o, "Small") == 150 and cap.call(o, "Gargantuan") == 1200)
