# The player's own book (core/my_book.gd, core/book_page.gd): a species, a background, a subclass and a feat
# (all made up here, no book's words) typed in or read, on characters made, levelled up, taken back and
# opened on another device; what a page's reader answers, and what's turned down.
# Through tests/all.sh (my_book): it writes user://my_book.json.
extends SceneTree
const U := preload("res://core/util.gd")
const Maker := preload("res://core/maker.gd")
const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const Book := preload("res://core/my_book.gd")
const BP := preload("res://core/book_page.gd")
const Build := preload("res://core/build_plan.gd")
const FillIn := preload("res://core/fill_in.gd")
const SpeciesOp := preload("res://core/species_op.gd")

var fails := 0
var n := 0

func ok(what: String, good: bool, got = null) -> void:
	n += 1
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

const URL := "https://example.org/brindlefolk"
const PAGE := "Brindlefolk. Nothing scares you for long, since you roll twice against anything that would frighten you. You may shout something rude."

func names(ch: Dictionary) -> Array:
	return ch.features.map(func(f): return str(f.name))

func has_mod(ch: Dictionary, type: String, sub: String) -> bool:
	return ch.modifiers.any(func(m): return m.type == type and m.subType == sub)

func put(kind: String, raw: Dictionary) -> Dictionary:
	var r := BP.build(BP.clean(kind, raw))
	ok("%s: made" % raw.name, r.ok, r)
	if r.ok:
		Book.keep(kind, r.entry)
	return r

func again(ch: Dictionary) -> Dictionary:  # saved and opened
	return JSON.parse_string(JSON.stringify(ch))

func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Book.FILE))
	Book.reread()
	var free := [Maker.species("2014").size(), Maker.backgrounds("2014").size(), LevelUp.data("2014").feats.size(), LevelUp.data("2014").classes.Paladin.subclasses.size()]
	ok("an empty book: the free rules only", free == [9, 11, 1, 1], free)

	# --- a species ---
	var kin := {"name": "Brindlefolk", "year": "2014", "url": URL, "size": "Small or Medium", "speed": 35, "darkvision": 60, "up_ways": [[1, 1], [2]], "skills": 1, "feat": 1, "languages": 1,
		"spells": [{"name": "Light", "level": 1}, {"name": "Sleep", "level": 3}, {"name": "Rude Song", "level": 1}],
		"traits": [{"name": "Darkvision", "text": "Sees in the dark.", "modifiers": [{"type": "sense", "subType": "darkvision", "value": 60}]},
			{"name": "Steady Heart", "text": "Hard to scare.", "modifiers": [{"type": "advantage", "subType": "saving-throws", "restriction": "against being frightened"}, {"type": "made-up", "subType": "thing one"}]},
			{"name": "Rude Shout", "text": "Throws one foe off.", "activation": "1 bonus action", "uses": {"max": "prof", "reset": "long"}},
			{"name": "Thick Fur", "text": "Cold does half.", "level": 3, "modifiers": [{"type": "resistance", "subType": "cold"}]}]}
	var d := BP.clean("species", kin)
	ok("cleaned: either size, darkvision is a number, not a trait too, a made-up modifier left out", d.size == "either" and d.traits.size() == 3 and d.traits[0].modifiers.size() == 1, d)
	ok("a spell the free rules lack is said", BP.unknown_spells(d) == ["Rude Song"])
	ok("chips say what the app runs", BP.chips(d.traits[1]) == ["In your bonus actions", "Uses: your proficiency bonus, per long rest"] and BP.chips(d.traits[2]) == ["Resistance: cold"], [BP.chips(d.traits[1]), BP.chips(d.traits[2])])
	put("species", kin)
	Book.reread()  # from its file
	ok("in the list, after the free nine", Maker.species("2014").size() == 10 and Maker.species("2014")[9].name == "Brindlefolk" and Maker.species("2024").size() == 9)
	var c := {"year": "2014", "class": "Rogue", "species": "Brindlefolk", "name": "Tam", "id": "tam"}
	ok("the ways its scores go up: 15 pairs and 6 twos", Maker.up_ways(Maker.fill(c)).size() == 21, Maker.up_ways(Maker.fill(c)).size())
	var ch := Maker.make(c)
	var s := Rules.compute(ch)
	ok("on the sheet: name, speed, dark", ch.identity.species == "Brindlefolk" and int(ch.speeds.walk) == 35 and s.senses.any(func(x): return int(x.value) == 60), s.senses)
	ok("its traits, not the one of level 3", ["Darkvision", "Steady Heart", "Rude Shout"].all(func(x): return x in names(ch)) and not "Thick Fur" in names(ch), names(ch))
	ok("DEX goes up", ch.made.up.has("dex"), ch.made.up)
	ok("a skill of its choice, Light ready, uses by proficiency", ch.made.free_skills.size() == 1 and ch.spells.any(func(x): return x.name == "Light") and ch.resources.any(func(x): return x.name == "Rude Shout" and int(x.max) == 2))
	ok("each trait says where it's from", ch.features.filter(func(f): return f.name == "Rude Shout")[0].fill.site == "example.org")
	ch = Maker.make(c.merged({"up": {"cha": 2}, "feat": "Grappler"}))
	ok("the player's own +2, and a feat", int(Rules.compute(ch).abilities.cha.score) == int(ch.made.scores.cha) + 2 and "Grappler" in names(ch), [ch.made.up, names(ch)])
	ok("not one of its ways: the app's pick", not Maker.fill(c.merged({"up": {"cha": 3}})).up.has("cha") or int(Maker.fill(c.merged({"up": {"cha": 3}})).up.cha) < 3)
	ch = again(Maker.make(c.merged({"level": 3})))
	ok("level 3: Thick Fur and Sleep", "Thick Fur" in names(ch) and has_mod(ch, "resistance", "cold") and ch.spells.any(func(x): return x.name == "Sleep"), names(ch))
	LevelUp.undo(ch, 0)
	ok("…back at 2: both gone", not "Thick Fur" in names(ch) and not has_mod(ch, "resistance", "cold") and not ch.spells.any(func(x): return x.name == "Sleep"), names(ch))
	Maker.change_species(ch, {"species": "Dwarf"})
	ok("a dwarf: nothing of it left", not JSON.stringify([ch.features, ch.modifiers, ch.spells, ch.resources, ch.identity]).contains("Brindlefolk") and not "Steady Heart" in names(ch), names(ch))
	Maker.change_species(ch, {"species": "Brindlefolk"})
	ok("…and back by its name alone", "Steady Heart" in names(ch) and ch.made.own_species.name == "Brindlefolk")
	ok("the wizard needs only its name too", SpeciesOp.build(again(Maker.make({"class": "Rogue", "year": "2014", "species": "Elf"})), {"op": "species", "name": "brindlefolk"}, {}).ok)

	d = BP.clean("species", {"name": "Moth Elf", "year": "2014", "up": {"dex": 2}, "tongues": ["Elven", "Common"], "spells": [{"name": "Faerie Fire", "level": 3}], "spell_ability": "Charisma", "traits": [{"name": "Moth Magic", "text": "You cast Faerie Fire once a day.", "uses": {"max": 1, "reset": "long"}}]})
	ok("Elven is Elvish, its spells' ability, and no second counter beside the spell's own", d.tongues == ["elvish"] and d.spell_ability == "cha" and not d.traits[0].has("uses") and BP.build(d).entry.spell_ability == "cha", d)

	# --- a background ---
	put("backgrounds", {"name": "Kettle Mender", "year": "2014", "skills": ["Sleight of Hand", "Persuasion"], "tools": ["Tinker's Tools"], "languages": 1, "gold": 12, "items": ["Tinker's Tools", ["Tin Whistle", 2]],
		"traits": [{"name": "Always a Pot to Mend", "text": "Any village feeds you for an evening's work."}]})
	ch = Maker.make({"year": "2014", "class": "Fighter", "background": "Kettle Mender", "name": "Ada"})
	ok("2014 background: skills, tool, things, gold, its feature", ch.identity.background == "Kettle Mender" and has_mod(ch, "proficiency", "sleight-of-hand") and has_mod(ch, "proficiency", "tinkers-tools") and ch["items"].any(func(i): return i.name == "Tin Whistle" and int(i.quantity) == 2) and int(ch.currency.gp) >= 12 and "Always a Pot to Mend" in names(ch), ch.modifiers.map(func(m): return m.subType))
	put("backgrounds", {"name": "Lamp Lighter", "year": "2024", "skills": ["Perception", "Stealth"], "abilities": ["Dexterity", "con", "WIS"], "feat": "Sure Grip", "gold": 20})
	put("feats", {"name": "Sure Grip", "year": "2024", "type": "origin", "up": [], "traits": [{"name": "x", "text": "You don't drop things.", "modifiers": [{"type": "bonus", "subType": "initiative", "value": 1}]}]})
	ch = Maker.make({"year": "2024", "class": "Rogue", "background": "Lamp Lighter", "species": "Dwarf"})
	ok("2024 background: +3 in all, and its feat with what it does", ch.made.up.values().reduce(func(a, b): return a + b) == 3 and "Sure Grip" in names(ch) and has_mod(ch, "bonus", "initiative"), [ch.made.up, names(ch)])

	# --- a feat ---
	put("feats", {"name": "Long Reach", "year": "2014", "up": ["str", "dex"], "traits": [{"name": "Long Reach", "text": "You reach further.", "modifiers": [{"type": "bonus", "subType": "speed", "value": 5}], "uses": {"max": 1, "reset": "short"}}]})
	ch = Maker.make({"year": "2014", "class": "Fighter", "level": 3})
	ok("offered at level 4", LevelUp.feats(ch, "asi", 4).map(func(f): return f.name) == ["Grappler", "Long Reach"])
	LevelUp.apply(ch, 0, {"die": 6, "up": {"strength": 1}, "why": "Long Reach", "feat": {"name": "Long Reach", "text": ""}})
	ch = again(ch)
	ok("taken: its words, +5 speed, a use a short rest", "Long Reach" in names(ch) and ch.features.any(func(f): return f.name == "Long Reach" and f.source == "Feat (level 4)" and f.description == "You reach further.") and has_mod(ch, "bonus", "speed") and ch.resources.any(func(r): return r.name == "Long Reach"), ch.features[-1])
	LevelUp.undo(ch, 0)
	ok("…taken back", not JSON.stringify([ch.features, ch.modifiers, ch.resources]).contains("Long Reach"))
	ch = Maker.make({"year": "2014", "class": "Fighter", "species": "Brindlefolk", "feat": "Long Reach"})
	ok("at level 1 by a species that gives one: +1 where it counts", ch.modifiers.any(func(m): return m.source == "Long Reach" and m.subType in ["strength-score", "dexterity-score"] and int(m.value) == 1), ch.modifiers.filter(func(m): return m.source == "Long Reach"))

	# --- a subclass ---
	var oath := {"name": "Oath of the Lantern", "class": "paladin", "year": "2014", "url": "https://example.org/lantern", "spells": [{"name": "Light", "level": 3}, {"name": "Bless", "level": 3}, {"name": "Lantern's Song", "level": 5}],
		"traits": [{"name": "Lantern Bearer", "level": 3, "text": "Your lamp never goes out."}, {"name": "Warm Glow", "level": 7, "text": "Friends near you shrug off cold.", "modifiers": [{"type": "resistance", "subType": "cold"}]}, {"name": "Early Bird", "level": 1, "text": "Up at dawn."}]}
	put("subclasses", oath)
	var srd: Dictionary = LevelUp.data("2014").classes.Paladin
	ok("beside Devotion, from level 3 (an earlier feature moved there)", srd.subclasses.keys() == ["Devotion", "Oath of the Lantern"] and srd.subclasses["Oath of the Lantern"].keys() == ["3", "7"] and srd.subclasses["Oath of the Lantern"]["3"].size() == 2, srd.subclasses.keys())
	ch = Maker.make({"year": "2014", "class": "Paladin", "level": 3})
	ok("nobody asked for it: still Devotion", ch.classes[0].subclass == "Devotion", ch.classes[0].subclass)
	var b: Dictionary = Build.clean({"year": "2014", "levels": range(7).map(func(_i): return {"class": "Paladin"}), "subs": {"Paladin": "Lantern"}, "species": "Brindlefolk", "background": "Kettle Mender"}).build
	ok("a build that names all three: nothing left that the app lacks", Build.from_book(b).is_empty() and b.species == "Brindlefolk" and b.subs.Paladin == "Oath of the Lantern", [Build.from_book(b), b])
	ch = Maker.make(Build.choices(b, {"level": 6}))
	ok("made by it at 6: the oath, its feature and spells", ch.classes[0].subclass == "Oath of the Lantern" and "Lantern Bearer" in names(ch) and ch.spells.any(func(x): return x.name == "Bless" and x.alwaysPrepared) and ch.made.background == "Kettle Mender", names(ch))
	ok("what level 7 brings, in the plan", Build.line("2014", "Paladin", 7, Maker.step_of(b, 6)).contains("Warm Glow"), Build.line("2014", "Paladin", 7, Maker.step_of(b, 6)))
	# On another device: no book there.
	ch = again(ch)
	var file := FileAccess.get_file_as_string(Book.FILE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Book.FILE))
	Book.reread()
	ok("the other device's lists are the free rules'", Maker.species("2014").size() == 9 and LevelUp.data("2014").classes.Paladin.subclasses.keys() == ["Devotion"] and LevelUp.data("2014").feats.size() == 1)
	var p := LevelUp.plan(ch, 0)
	ok("…and this character knows its own", p.sub_name == "Oath of the Lantern" and p.sub_note == "" and p.sub_features.size() == 1, p)
	LevelUp.apply(ch, 0, {"die": 6})
	ok("level 7 there: Warm Glow, half the cold", "Warm Glow" in names(ch) and has_mod(ch, "resistance", "cold"), names(ch))
	ok("its species and background too", Maker.species_of(ch.made).name == "Brindlefolk" and Maker.background_of(ch.made).name == "Kettle Mender" and not ch.made.own_species.has("said"))
	ok("nothing of it stays on that device", LevelUp.data("2014").classes.Paladin.subclasses.keys() == ["Devotion"] and Book.of("subclasses", "2014").is_empty())
	var f := FileAccess.open(Book.FILE, FileAccess.WRITE)
	f.store_string(file)
	f.close()
	Book.reread()
	# A cleric chooses at level 1.
	put("subclasses", {"name": "Kettle Domain", "class": "Cleric", "year": "2014", "spells": [{"name": "Shield of Faith", "level": 1}], "traits": [{"name": "Soup's On", "level": 1, "text": "You always have soup.", "uses": {"max": "wis", "reset": "long"}}]})
	ch = Maker.make({"year": "2014", "class": "Cleric"})
	ok("a plain cleric: Life", ch.classes[0].subclass == "Life" and not "Soup's On" in names(ch), ch.classes[0].subclass)
	ch = Maker.make({"year": "2014", "class": "Cleric", "sub": "Kettle Domain"})
	ok("a kettle cleric: its use by WIS, its spell ready", "Soup's On" in names(ch) and ch.resources.any(func(r): return r.name == "Soup's On" and int(r.max) >= 2) and ch.spells.any(func(x): return x.name == "Shield of Faith" and x.alwaysPrepared) and ch.book.subclasses.size() == 1, ch.resources)
	ch = Maker.make({"year": "2014", "class": "Cleric", "sub": "Domain of Nobody Knows"})
	ok("one the app doesn't have: its name, as before", ch.classes[0].subclass == "Domain of Nobody Knows" and not ch.features.any(func(x): return str(x.source).begins_with("Life")), names(ch))

	# --- turned down, and changed ---
	var no := func(what: String, kind: String, raw: Dictionary, word: String) -> void:
		var r := BP.build(BP.clean(kind, raw))
		ok(what, not r.ok and str(r.why).contains(word), r)
	no.call("a free one's name", "species", {"name": "Wood Elf", "year": "2024"}, "already")
	no.call("the free subclass by its main word", "subclasses", {"name": "Oath of Devotion", "class": "Paladin", "traits": [{"name": "x", "text": "y", "level": 3}]}, "already")
	no.call("a 2014 race that raises nothing", "species", {"name": "Plainfolk"}, "ability scores")
	no.call("a background with no skills", "backgrounds", {"name": "Idler"}, "skills")
	no.call("a 2024 one with two scores", "backgrounds", {"name": "Idler", "year": "2024", "skills": ["Stealth"], "abilities": ["str", "dex"]}, "three")
	no.call("no name", "feats", {"name": " "}, "name")
	d = Book.find("species", "2014", "Brindlefolk").said
	d = BP.clean("species", d)
	ok("its draft comes back whole from the file", d.up_ways == [[1, 1], [2]] and d.traits.size() == 3 and d.size == "either" and d.darkvision == 60 and d.traits[1].uses.max == "prof", d)
	d.name = "Brindlekin"
	Book.keep("species", BP.build(d).entry, "Brindlefolk")
	ok("renamed: in its place", Book.of("species", "2014").map(func(x): return x.name) == ["Brindlekin"], Book.of("species", "2014").size())
	Book.take_out("subclasses", Book.find("subclasses", "2014", "Oath of the Lantern"))
	ok("taken out: gone from the class", LevelUp.data("2014").classes.Paladin.subclasses.keys() == ["Devotion"] and Book.of("subclasses", "2014").size() == 1)

	# --- the reader's words ---
	for kind in Book.KINDS:
		ok("the brief for %s: its shape, own words, the list of what the app runs" % kind, BP.brief(kind).contains("YOUR OWN WORDS") and BP.brief(kind).contains("resistance / immunity") and BP.brief(kind).contains("\"several\""))
	ok("no site is named to them", not (BP.brief("species") + BP.question("species", URL, "t", "x")).to_lower().contains("wikidot"))
	ok("several", BP.answer("species", "{\"several\": [\"Hill Brindle\", {\"name\": \"Moor Brindle\"}]}").several.map(func(x): return [x.kind, x.name]) == [["species", "Hill Brindle"], ["species", "Moor Brindle"]])
	var all: Array = BP.answer("feats", JSON.stringify({"several": [{"kind": "race", "name": "Hill Brindle"}, {"kind": "Subclass", "name": "Oath of the Lantern", "class": "paladin"}, {"kind": "background", "name": "Kettle Mender"}, {"kind": "feat", "name": "Long Reach"}, {"kind": "feat", "name": "long reach"}, {"name": "Odd One"}, {"kind": "race", "name": " "}]})).several
	ok("everything the page has, each once, with its kind and a subclass's class", all.map(func(x): return [x.kind, x.name, x["class"]]) == [["species", "Hill Brindle", ""], ["subclasses", "Oath of the Lantern", "Paladin"], ["backgrounds", "Kettle Mender", ""], ["feats", "Long Reach", ""], ["feats", "Odd One", ""]], all)
	# A list page: names only, each a link to its own.
	var links := []
	var list := BP.cut("# Folk\n\n[Home](https://example.org/home)\n\n|\n[Hill Brindle](http://example.org/hill#top) |\n\n- [Moor Brindle](https://www.example.org/moor), [Tide Folk](https://example.org/tide)\n\n[Hill Brindle](https://example.org/hill)\n\n[This page](https://example.org/folk) and [a shop](https://shop.example.com/x)\n\nEvery one of them can cast a spell like [Light](https://example.org/light) before breakfast, if they feel like it.", "", "https://example.org/folk", links)
	ok("a list's links are numbered: the same site's, each once, not a sentence's", links == ["https://example.org/home", "https://example.org/hill", "https://www.example.org/moor", "https://example.org/tide"] and list.contains("\nHill Brindle {2} |\n- Moor Brindle {3}, Tide Folk {4}\nHill Brindle {2}\nThis page and a shop\n") and list.contains("like Light before"), [links, list])
	ok("without its link, a page is its words", not BP.cut("[Hill Brindle](https://example.org/hill)").contains("{"))
	var groups := BP.answer("feats", JSON.stringify({"year": "2024 rules", "several": [{"kind": "race", "from": "Hills and Moors", "names": ["Hill Brindle {2}", "Moor Brindle {3}", "Tide Folk {99}"]}, {"kind": "race", "from": "Playtest", "names": ["Moor Brindle {4}", "Hill Brindle {2}"]}, {"kind": "subclass", "class": "paladin", "from": "", "names": ["Oath of the Lantern"]}]}), links)
	ok("in groups: each with its heading and its link; a playtest's says so; the same link once", groups.year == "2024" and groups.several.map(func(x): return [x.kind, x.name, x["class"], x.from, x.link]) == [["species", "Hill Brindle", "", "Hills and Moors", links[1]], ["species", "Moor Brindle", "", "Hills and Moors", links[2]], ["species", "Tide Folk", "", "Hills and Moors", ""], ["species", "Moor Brindle (Playtest)", "", "Playtest", links[3]], ["subclasses", "Oath of the Lantern", "Paladin", "", ""]], groups)
	ok("a number that came along in the words goes", BP.answer("species", "{\"name\": \"Hill Brindle {2}\", \"traits\": [{\"name\": \"Sing\", \"text\": \"Casts Light {5}.\"}]}", links).draft.traits[0].text == "Casts Light.")
	ok("it raises scores: 2014's, whatever the wizard says; the list's year goes first", BP.answer("species", "{\"name\": \"B\", \"year\": \"2024\", \"up\": {}, \"up_ways\": [[2, 1]]}").draft.year == "2014" and BP.answer("species", "{\"name\": \"B\", \"year\": \"2024\", \"up\": {\"dex\": 0}}").draft.year == "2024" and BP.answer("species", "{\"name\": \"B\", \"year\": \"2014\"}", [], "2024").draft.year == "2024")
	ok("a class the app lacks: said, not a Fighter's", str(BP.answer("subclasses", "{\"name\": \"Kettle Smith\", \"class\": \"Artificer\"}").get("why", "")).contains("Artificer"))
	ok("none", BP.answer("species", "Sorry! {\"none\": \"a shop\"}").none == "a shop")
	ok("words around it", BP.answer("species", "Here:\n```json\n%s\n```" % JSON.stringify(kin)).draft.name == "Brindlefolk" and BP.answer("species", "no idea").is_empty())
	d = BP.clean("species", {"name": "B", "traits": [{"name": "Brave", "text": "Nothing scares you for long, since you roll twice against anything."}, {"name": "Loud", "text": "You shout."}]})
	ok("the page's own words are caught", BP.copied(d, PAGE) == [0], BP.copied(d, PAGE))
	ok("asked again for that one only", BP.reword(d, [0], PAGE).contains("Brave") and not BP.reword(d, [0], PAGE).contains("Loud"))
	ok("…told which words are the page's", FillIn.shared("Well: nothing scares you for long, since you roll twice, he said.", PAGE) == ["nothing scares you for long since you roll twice"] and BP.reword(d, [0], PAGE).contains("nothing scares you for long since you roll twice"), FillIn.shared(str(d.traits[0].text), PAGE))
	BP.reworded(d, [0], "{\"Brave\": {\"text\": \"Nothing scares you for long, since you roll twice against fear.\"}}", PAGE, false)
	ok("still the page's, with a turn left: it stays for that", d.traits[0].text.ends_with("against fear.") and BP.copied(d, PAGE) == [0], d.traits[0].text)
	BP.reworded(d, [0], "{\"Brave\": \"Advantage against fear.\"}", PAGE)
	ok("its new words", d.traits[0].text == "Advantage against fear." and BP.copied(d, PAGE).is_empty())
	BP.reworded(d, [0], "{\"Brave\": \"Nothing scares you for long, since you roll twice against anything.\"}", PAGE)
	ok("copied again: no words, and the sheet says to look in the book", d.traits[0].text == "" and BP._part(d.traits[0], "B", "species", d).text == BP.NO_WORDS)
	var long := "\n".join(range(3000).map(func(i): return "line %d of a long page" % i)) + "\n## Moor Brindle\nthe one"
	ok("a long page: from the one asked for", BP.cut(long, "Moor Brindle").begins_with("## Moor Brindle") and BP.cut(long).length() <= BP.BUDGET and BP.cut(long).ends_with("only its headings:]\n## Moor Brindle"), BP.cut(long, "Moor Brindle").substr(0, 60))
	# The wizard's change in a character's chat goes in the book, once said Yes to.
	var r2 := SpeciesOp.build(again(Maker.make({"class": "Rogue", "year": "2014"})), {"op": "species", "name": "Mudfolk", "source_url": URL, "size": "Small", "speed": 30, "up": {"con": 2}, "languages": ["Terran"], "traits": [{"name": "Muddy", "text": "You like mud."}]}, {URL: PAGE})
	SpeciesOp.keep(r2)
	d = BP.clean("species", U.dg(Book.find("species", "2014", "Mudfolk"), "said"))
	ok("a race the wizard put on is in the book, and can be changed there", BP.build(d).ok and d.tongues == ["terran"] and d.traits[0].name == "Muddy" and Maker.make({"year": "2014", "species": "Mudfolk"}).identity.species == "Mudfolk", d)
	# {} is no entry (a lookup that found nothing): the book stays whole (the review, 2026-12-23).
	var whole: Array = Book.all()["species"].duplicate(true)
	Book.take_out("species", {})
	ok("nothing to take out: nothing goes", whole.size() > 0 and Book.all()["species"] == whole, Book.all()["species"].size())
	print("%d checks, %d failed" % [n, fails])
	quit(1 if fails else 0)
