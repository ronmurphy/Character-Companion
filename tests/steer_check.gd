# Help me pick (core/steer.gd): what players say, and who the app suggests. The first line is the user's
# own (2026-12-21). godot --headless --path . -s res://tests/steer_check.gd
extends SceneTree
const Steer := preload("res://core/steer.gd")
const Maker := preload("res://core/maker.gd")
const Items := preload("res://core/srd_items.gd")
const Rules := preload("res://core/engine.gd")

var fails := 0

func ok(what: String, good: bool, got = null) -> void:
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _first(text: String, year := "2014") -> Array:
	var f := Steer.fit(Steer.read(text), year)
	return f.fits.map(func(x): return x["class"])

func _initialize() -> void:
	for r in [["i want to be a friend to the animals", "Druid"], ["I love kittens", "Druid"], ["I want to turn into a bear", "Druid"], ["a sneaky thief who steals stuff", "Rogue"],
			["I want to blow things up with fireballs", "Sorcerer"], ["heal my friends", "Cleric"], ["a knight in shining armor", "Paladin"], ["shoot arrows like Legolas", "Ranger"],
			["punch and kick people", "Monk"], ["sing songs and make people laugh", "Bard"], ["made a deal with a demon", "Warlock"], ["I'm smart and I read books", "Wizard"],
			["SMASH! I am angry", "Barbarian"], ["something easy, it's my first time", "Fighter"], ["sneaking in the shadows", "Rogue"], ["I want to hit things but no magic", "Barbarian"]]:
		var got := _first(r[0])
		ok("\"%s\": %s first" % r, got.size() > 0 and got[0] == r[1], got)
	ok("\"no magic\" leaves the wizard and sorcerer out", not ["Wizard", "Sorcerer"].any(func(c): return c in _first("I want to fight, no magic please")), _first("I want to fight, no magic please"))
	ok("\"I don't want to heal\": not a cleric", not "Cleric" in _first("I don't want to heal, just hit stuff"), _first("I don't want to heal, just hit stuff"))
	ok("nothing it knows: nobody", _first("purple bananas").is_empty(), _first("purple bananas"))
	ok("nothing typed: nobody", _first("").is_empty())
	# A species they ask for comes with it.
	for r in [["a dragon who does magic", "Dragonborn"], ["a tiny sneaky person", "Halfling"], ["a dwarf with an axe", "Dwarf"], ["an elf with a bow", "Elf"]]:
		var f := Steer.fit(Steer.read(r[0]), "2014")
		ok("\"%s\": %s" % r, f.species.size() > 0 and f.species[0] == r[1], f.species)
	ok("2024 has its own: a giant is a Goliath", Steer.fit(Steer.read("a huge giant who smashes"), "2024").species[0] == "Goliath", Steer.fit(Steer.read("a huge giant who smashes"), "2024").species)
	ok("a wish's species only where it suits the class: a barbarian friend of animals isn't sent an Elf", Steer.species_for(Steer.fit({"animals": 1}, "2014"), "Barbarian", "2014") == ["Half-Orc", "Dwarf"], Steer.species_for(Steer.fit({"animals": 1}, "2014"), "Barbarian", "2014"))
	ok("2024: the druid's is the gnome, who talks to small animals", Steer.species_for(Steer.fit({"animals": 1}, "2024"), "Druid", "2024")[0] == "Gnome")
	# The question when two are close: animals, the druid or the ranger.
	var f := Steer.fit({"animals": 1}, "2014")
	ok("animals: a question between the druid and the ranger", not f.ask.is_empty() and f.ask.a[0][0] == "Druid" and f.ask.a[1][0] == "Ranger", f.ask)
	# What they said reaches the character: speaks with animals, is good with them.
	for y in ["2014", "2024"]:
		var g := Steer.fit({"animals": 1}, y)
		var ch := Maker.make(Steer.choices(g, "Druid", y))
		ok(y + " friend to the animals: the druid can talk to them", ch.spells.any(func(s): return s.name == "Speak with Animals"), ch.spells.map(func(s): return s.name))
		ok(y + " and is good with them", Rules.compute(ch).skills.any(func(s): return s.id == "animal-handling" and s.prof >= 1), ch.made.skills)
	var bow := Maker.make(Steer.choices(Steer.fit({"far": 1}, "2014"), "Fighter", "2014"))
	ok("shoot from far away as a fighter: the bow and Archery", bow["items"].any(func(i): return i.name == "Longbow") and bow.features.any(func(x): return x.name == "Archery"), bow["items"].map(func(i): return i.name))
	# Every wish, alone, in both years: someone fits, and every name in the lists is real.
	for k in Steer.WISHES:
		var w: Dictionary = Steer.WISHES[k]
		for y in ["2014", "2024"]:
			ok("%s %s: a class and a character" % [y, k], Steer.fit({k: 1}, y).fits.size() >= 1)
			for c in w.fits:
				ok("%s: %s is a class" % [k, c], Maker.classes(y).has(c))
				var ch := Maker.make(Steer.choices(Steer.fit({k: 1}, y), c, y))
				ok("%s %s %s: made" % [y, k, c], ch.classes[0].name == c and int(Rules.compute(ch).hitPoints.max) > 0)
			for s in w.species.get(y, []):
				ok("%s: %s is a species in %s" % [k, s, y], Maker.species(y).any(func(x): return x.name == s))
		if w.has("button"):
			ok("%s: its picture is there" % k, ResourceLoader.exists("res://art/items/%s.png" % w.pic) or FileAccess.file_exists("res://art/items/%s.png" % w.pic))
	print("steer: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
