# Add from rulebooks (ui/my_book.gd), pressed through the window as a player would, at a phone's size, a small
# one's and a tablet's: a race read from a page (which one, the page's own words asked for again), changed by
# taps, and played; a background, a subclass and a feat typed in; the ones a build names; the feat a book's race
# gives; what's in the book changed and taken out; the level-up window's way in; the pages they gave. All made up.
# Through tests/all.sh (make_book): it writes user://my_book.json. The helpers are make_build_check.gd's.
extends "res://tests/make_build_check.gd"
const Book := preload("res://core/my_book.gd")
const Maker := preload("res://core/maker.gd")
const LevelUp := preload("res://core/level_up.gd")
const Pages := preload("res://core/my_pages.gd")
const BookPage := preload("res://core/book_page.gd")

const URL := "https://example.com/skyfolk"
const MOOR := "Skyfolk. Moor Skyfolk and Hill Skyfolk. The bitter cold of the high places never bothers them the way it bothers others."
var answers := []  # the wizard's, in turn

func _reader(p, wizard := true) -> void:
	_stand_in(p, wizard)
	p.ask = func(q, brief: String, question: String, done: Callable) -> Node:
		asked.append([brief, question])
		return Asking.start(q, done, {"ok": true, "why": "", "text": answers.pop_front()})

func words(s: String) -> void:
	var te: TextEdit = mq.find_child("TraitText", true, false)
	ok("there's a place for its words", te != null)
	if te != null:
		te.text = s
		te.text_changed.emit()

func _empty() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Book.FILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Pages.FILE))
	Pages.drop_list()
	Book.reread()

func _run() -> void:
	var th := Themes.get_theme("obsidian")
	for sz in [Vector2i(412, 915), Vector2i(360, 640), Vector2i(1280, 800)]:
		var at := "%d wide" % sz.x
		_empty()
		asked.clear()
		root.size = sz
		root.content_scale_size = Vector2i.ZERO
		await _wait()
		var got := []
		mq = Make.new().setup(th, "2014")
		mq.page = "how"
		mq.asks_how = true
		mq.made.connect(func(ch): got.append(ch))
		root.add_child(mq)
		await _wait()

		# --- a race, from a page ---
		await tap("Quick character")
		await tap("+ From rulebooks")
		var p = mq.book
		ok(at + ": the page is open", mq.page == "book" and p.d.kind == "species" and p.d.year == "2014", mq.page)
		pages = {URL: {"ok": true, "html": "", "markdown": MOOR, "title": "Skyfolk"}}
		_reader(p, false)
		mq.show_page()
		await _wait()
		ok(at + ": no wizard yet, and it says so", _find("Set one up", mq) != null)
		_fits_width(at + ", empty")
		_reader(p)
		type("BookLink", " example.com/skyfolk ")
		var kin := {"name": "Moor Skyfolk", "year": "2014", "size": "Medium", "speed": 30, "up_ways": [[1, 1]], "feat": 1, "traits": [
			{"name": "Thick Skin", "text": "The bitter cold of the high places never bothers them.", "modifiers": [{"type": "resistance", "subType": "cold"}]},
			{"name": "Bird Talk", "text": "Small birds understand you."}]}
		answers = ["{\"several\": [\"Moor Skyfolk\", \"Hill Skyfolk\"]}", JSON.stringify(kin), "{\"Thick Skin\": \"Half damage from cold.\"}"]
		await tap("Read it")
		await _wait(6)
		ok(at + ": two on the page: which one?", texts(mq).contains("Which one?"), texts(mq).right(200))
		await tap("Moor Skyfolk")
		await _wait(8)
		ok(at + ": read, and the copied words asked for again", asked.size() == 3 and str(asked[1][1]).contains("called \"Moor Skyfolk\"") and p.d.traits[0].text == "Half damage from cold.", [asked.size(), p.d])
		var on := texts(mq)
		ok(at + ": where it's from, large, and what the app uses", on.contains("READ FROM") and on.contains("example.com") and on.contains("not marked as homebrew") and on.contains("The app uses it") and on.contains("Words only") and on.contains("Resistance: cold"), on.right(500))
		_fits_width(at + ", read")
		# Changed by taps: +2 DEX, dark sight, a trait's use.
		await tap("DEX")
		await tap("DEX +1")
		type("BookDark", "60")
		await tap("Trait Bird Talk")
		_fits_width(at + ", a trait")
		await tap("Proficiency bonus")
		await tap("A bonus action")
		await tap("Stealth")
		await tap("Frightened")
		await tap("Done")
		ok(at + ": the trait does what was tapped", p.d.traits[1].uses == {"max": "prof", "reset": "long"} and p.d.traits[1].activation == "bonus action" and p.d.traits[1].modifiers.size() == 2, p.d.traits[1])
		await tap("+ A spell")
		type("SpellName", "light")
		await tap("Done")
		await tap("Add it")
		ok(at + ": added, and picked for this character", mq.page == "pick" and mq.c.species == "Moor Skyfolk" and Book.of("species", "2014").size() == 1, [mq.page, mq.c])
		await tap("Make my character")
		var s := Rules.compute(mq.hero)
		var names: Array = mq.hero.features.map(func(f): return f.name)
		ok(at + ": on the character", "Bird Talk" in names and "Thick Skin" in names and int(mq.hero.made.up.dex) == 2 and mq.hero.made.up.size() == 3 and "cold" in s.defenses.resistances.map(func(r): return str(r).to_lower())
			and mq.hero.spells.any(func(x): return x.name == "Light") and s.senses.any(func(x): return int(x.value) == 60), [names, mq.hero.made.up, s.defenses.resistances])
		# The feat its race gives.
		await tap("A FEAT, AS A MOOR SKYFOLK")
		await tap("Grappler")
		ok(at + ": its feat", mq.hero.features.any(func(f): return f.name == "Grappler" and f.kind == "feat"))
		await tap("ABILITY SCORES")
		_fits_width(at + ", the scores")
		mq.back()
		await _wait()

		# --- a background, typed in ---
		await tap("BACKGROUND")
		await tap("+ From rulebooks")
		ok(at + ": straight to a background", p.d.kind == "backgrounds")
		await tap("Add it")
		ok(at + ": nothing in it: says what's missing", texts(mq).contains("Give it a name."))
		await tap("OK")
		type("BookName", "Kettle Mender")
		await tap("Survival")
		await tap("Persuasion")
		type("BookTools", "Tinker's Tools")
		type("BookThings", "Rope, Candle x 5")
		type("BookGold", "9")
		await tap("+ Its feature")
		type("TraitName", "A Pot to Mend")
		words("Any village feeds you for an evening's work.")
		await tap("Done")
		_fits_width(at + ", a background")
		await tap("Add it")
		ok(at + ": the character has it", mq.page == "meet" and mq.hero.identity.background == "Kettle Mender" and mq.hero.features.any(func(f): return f.name == "A Pot to Mend" and f.fill.site == "your book") and mq.hero["items"].any(func(i): return str(i.name).begins_with("Candle") and int(i.quantity) == 5), [mq.page, mq.hero.identity.background, mq.hero["items"].map(func(i): return i.name)])
		await tap("Play %s" % mq.hero.identity.name)
		ok(at + ": played", got.size() == 1 and got[0].made.own_species.name == "Moor Skyfolk" and got[0].made.own_background.name == "Kettle Mender")

		# --- a build that names a subclass, a feat and a race the free rules lack ---
		mq.page = "how"
		mq.show_page()
		await _wait()
		await _follow()
		_reader(mq.plan)
		mq.plan._got({"name": "Lamps", "url": "https://example.com/b", "year": "2014", "species": "Hill Skyfolk", "subs": {"Paladin": "Oath of the Lantern"}, "levels": ["Paladin", "Paladin", "Paladin", {"class": "Paladin", "feat": "Long Reach"}]})
		await _wait()
		await tap("Add from rulebooks")
		ok(at + ": which first?", texts(mq).contains("Which one first?") and _find("Hill Skyfolk", mq) != null and _find("Long Reach", mq) != null, texts(mq).right(200))
		await tap("Oath of the Lantern")
		ok(at + ": its name and class are there", p.d.kind == "subclasses" and p.d.name == "Oath of the Lantern" and p.d["class"] == "Paladin", p.d)
		await tap("+ A feature")
		ok(at + ": from the level it's chosen at", p.d.traits[0].level == 3, p.d.traits)
		type("TraitName", "Lantern Bearer")
		words("Your lamp never goes out.")
		await tap("Done")
		await tap("+ Another feature")
		type("TraitName", "Warm Glow")
		await tap("7")
		await tap("Cold")
		await tap("Done")
		_fits_width(at + ", a subclass")
		await tap("Add it")
		ok(at + ": back at the plan, which knows it now", mq.page == "plan" and texts(mq).contains("Lantern Bearer") == false and Build.missing(mq.plan.b).size() == 2, [mq.page, Build.missing(mq.plan.b)])
		await tap("Add from rulebooks")
		await tap("Long Reach")
		await tap("STR")
		await tap("+ Its words")
		words("You reach further.")
		await tap("+5 speed")
		await tap("Done")
		await tap("Add it")
		await tap("Add from rulebooks")  # one left: straight there
		ok(at + ": the race it names", p.d.kind == "species" and p.d.name == "Hill Skyfolk", p.d)
		await tap("+1 to two")
		await tap("Add it")
		ok(at + ": nothing missing now", Build.missing(mq.plan.b).is_empty() and mq.plan.b.species == "Hill Skyfolk" and _find("Add from rulebooks", mq) == null, mq.plan.b)
		for i in 3:
			await tap("+ Paladin %d" % (5 + i))
		ok(at + ": level 7 brings its feature", texts(mq).contains("Warm Glow"), texts(mq).left(600))
		await tap("Start at level 1")
		mq.c.level = 7
		mq.show_page()
		await _wait()
		names = mq.hero.features.map(func(f): return f.name)
		ok(at + ": made at 7: the oath's two features and the feat", ["Lantern Bearer", "Warm Glow", "Long Reach"].all(func(x): return x in names) and mq.hero.identity.species == "Hill Skyfolk", names)

		# --- what's in it: changed, and taken out ---
		mq.page = "how"
		mq.show_page()
		await _wait()
		await tap("Add from rulebooks")
		await tap("Moor Skyfolk")
		ok(at + ": opened as it was", p.was == "Moor Skyfolk" and p.d.up == {"dex": 2} and p.d.traits.size() == 2 and texts(mq).contains("READ FROM"), p.d)
		type("BookName", "Moorfolk")
		await tap("Keep it")
		ok(at + ": renamed", Book.of("species", "2014").map(func(e): return e.name) == ["Moorfolk", "Hill Skyfolk"], Book.of("species", "2014").map(func(e): return e.name))
		ok(at + ": still on the page, which says so", mq.page == "book" and texts(mq).contains("In your rulebooks now: Moorfolk."), mq.page)
		await tap("Moorfolk")
		await tap("Take it out")
		await tap("Take it out")
		ok(at + ": taken out", Book.of("species", "2014").map(func(e): return e.name) == ["Hill Skyfolk"] and mq.page == "book")
		mq.back()
		await _wait()
		ok(at + ": Back: where they came from", mq.page == "how", mq.page)
		mq.queue_free()
		await _wait()

	await _title_whole()
	await _changed_while_open()
	await _several_at_once()
	await _a_list()
	await _your_pages()
	await _for_later()

	# --- the level-up window: another feat, from the book ---
	_empty()
	root.size = Vector2i(412, 915)
	var ch: Dictionary = Maker.make({"year": "2014", "class": "Fighter", "level": 3, "name": "Ada", "id": "ada"})
	ch.identity["levelling"] = "milestone"
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(sh)
	await _wait(6)
	load("res://ui/level_up.gd").open_level(sh, 0)
	await _wait(6)
	var w = root.find_child("LevelUpWindow", true, false).get_meta("w")
	w._set_hp("avg", 6, "The average, 6")
	w._pick("other")
	w.st.other = "Long Reach"
	w._fill_level()
	await _wait()
	mq = root.find_child("LevelUpWindow", true, false)
	await tap("Add what it does from a rulebook")
	mq = root.find_child("MakeQuick", true, false)
	ok("the level-up window opens the page, with the feat's name", mq != null and mq.book.d.name == "Long Reach" and mq.book.d.kind == "feats")
	var bk = mq.book
	var d_was: Dictionary = bk.d
	var left := Node.get_orphan_node_ids().size()
	for x in [["feats", "2014", [{"name": "Long Reach", "text": "You reach further.", "level": 1}]], ["backgrounds", "2024", []]]:
		bk.d = d_was.duplicate(true)
		bk.d.merge({"kind": x[0], "year": x[1], "traits": x[2]}, true)
		for y in bk._traits():
			y.free()
		ok("the page's words, %s %s: nothing left behind" % [x[1], x[0]], Node.get_orphan_node_ids().size() == left, Node.get_orphan_node_ids().size() - left)
	bk.d = d_was
	await tap("+ Its words")
	words("You reach further.")
	await tap("+5 speed")
	await tap("Done")
	await tap("Add it")
	await _wait()
	ok("…and has it picked after", root.find_child("MakeQuick", true, false) == null and w.st.pick == "Long Reach", w.st.pick)
	print("make_book: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# An entry whose class or year was changed on its page (the review, 2026-12-23): "Take it out" then took the
# whole book out, "Keep it" left a copy with the old class, and one made for the other year's rules was added
# with nothing to see and no word why.
# The page's title beside the years, on phones a little narrower and wider than where they get a row of
# their own: "Add from rulebo…" was cut (a picture, 2026-12-23).
func _title_whole() -> void:
	_empty()
	for w in [360, 392, 400, 412, 430]:
		root.size = Vector2i(ceili(w * K.S), ceili(860 * K.S))
		await _wait()
		mq = Make.new().setup(Themes.get_theme("obsidian"), "2014")
		mq.page = "how"
		mq.asks_how = true
		root.add_child(mq)
		await _wait()
		mq.add_from_book("species", "2014")
		mq.show_page()
		await _wait()
		var l = mq.find_children("*", "Label", true, false).filter(func(x): return x.text.ends_with("rom rulebooks") and x.is_visible_in_tree()).front()
		var need: float = l.label_settings.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.label_settings.font_size).x if l != null else 0.0
		ok("%d units wide: the title isn't cut" % w, l != null and need <= l.size.x + 1, [l.text if l != null else "", need, l.size.x if l != null else 0.0])
		mq.queue_free()
		await _wait()

func _changed_while_open() -> void:
	_empty()
	root.size = Vector2i(412, 915)
	await _wait()
	var put := func(kind: String, raw: Dictionary):
		var r := BookPage.build(BookPage.clean(kind, raw))
		ok("%s: made" % raw.name, r.ok, r)
		Book.keep(kind, r.entry)
	var part := [{"name": "Lantern Bearer", "level": 3, "text": "Your lamp never goes out."}]
	for n in ["Path of Rust", "Path of Tin"]:
		put.call("subclasses", {"name": n, "class": "Barbarian", "year": "2014", "traits": part})
	put.call("subclasses", {"name": "Oath of the Lantern", "class": "Paladin", "year": "2024", "traits": part})
	var all := func(kind: String) -> Array:
		return (Book.all()[kind] as Array).map(func(e): return "%s, %s%s" % [e.name, str(e.get("class", "")) + " " if e.has("class") else "", e.year])
	var opened := func(kind: String, n: String):
		mq = Make.new().setup(Themes.get_theme("obsidian"), "2014")
		mq.page = "how"
		mq.asks_how = true
		root.add_child(mq)
		await _wait()
		await tap("Add from rulebooks")
		if kind != "":
			await tap(kind)
		await tap(n)
	await opened.call("Subclass", "Path of Rust")
	ok("a subclass opened", mq.book.was == "Path of Rust" and mq.book.d["class"] == "Barbarian", mq.book.d)
	await tap("Fighter")
	await tap("Take it out")
	await tap("Take it out")
	ok("its class changed, then taken out: only that one goes", all.call("subclasses") == ["Path of Tin, Barbarian 2014", "Oath of the Lantern, Paladin 2024"], all.call("subclasses"))
	Book.reread()
	ok("…on the disk too", all.call("subclasses").size() == 2, all.call("subclasses"))
	mq.queue_free()
	await _wait()
	await opened.call("Subclass", "Path of Tin")
	await tap("Fighter")
	await tap("Keep it")
	ok("its class changed and kept: it moved, no copy left", all.call("subclasses").filter(func(x): return x.begins_with("Path of Tin")) == ["Path of Tin, Fighter 2014"], all.call("subclasses"))
	mq.queue_free()
	await _wait()
	for n in ["Moor Skyfolk", "Hill Skyfolk"]:
		put.call("species", {"name": n, "year": "2014", "size": "Medium", "speed": 30, "up": {"dex": 2}, "traits": [{"name": "Bird Talk", "text": "Small birds understand you."}]})
	await opened.call("", "Moor Skyfolk")
	await tap("2024")
	await tap("Take it out")
	await tap("Take it out")
	ok("a race's year changed, then taken out: only that one goes", all.call("species") == ["Hill Skyfolk, 2014"], all.call("species"))
	mq.queue_free()
	await _wait()
	# Its year or class changed with its name: another one's, of the old name, stays (the third review, 2026-12-23).
	for y in ["2014", "2024"]:
		put.call("species", {"name": "Reed Skyfolk", "year": y, "size": "Medium", "speed": 30, "up": {"dex": 2}, "traits": [{"name": "Bird Talk", "text": "Small birds understand you."}]})
	for c in ["Fighter", "Barbarian"]:
		put.call("subclasses", {"name": "Path of Brass", "class": c, "year": "2014", "traits": part})
	var had_all: Array = all.call("species") + all.call("subclasses")
	mq = Make.new().setup(Themes.get_theme("obsidian"), "2014")
	mq.page = "how"
	mq.asks_how = true
	root.add_child(mq)
	await _wait()
	mq.add_from_book("species", "2014")
	await _wait()
	mq.book._edit(Book.find("species", "2014", "Reed Skyfolk"), "species")
	mq.book._again()
	await _wait()
	await tap("2024")
	type("BookName", "Reedling")
	await tap("Keep it")
	ok("a race's year and name changed: a new one, and nobody else's went", all.call("species").has("Reedling, 2024") and had_all.all(func(x): return x in all.call("species") + all.call("subclasses")), all.call("species"))
	mq.book._edit(Book.find("subclasses", "2014", "Path of Brass", "Fighter"), "subclasses")
	mq.book._again()
	await _wait()
	await tap("Barbarian")
	type("BookName", "Brass Knight")
	await tap("Keep it")
	ok("a subclass's class and name changed: it moved, and the other class's stays", all.call("subclasses").has("Brass Knight, Barbarian 2014") and all.call("subclasses").has("Path of Brass, Barbarian 2014") and not all.call("subclasses").has("Path of Brass, Fighter 2014"), all.call("subclasses"))
	for kind in ["species", "subclasses"]:
		for e in (Book.all()[kind] as Array).filter(func(x): return str(x.name) in ["Reed Skyfolk", "Reedling", "Path of Brass", "Brass Knight"]):
			Book.take_out(kind, e)
	mq.queue_free()
	await _wait()
	# For one character: made for the other year's rules.
	mq = Make.new().setup(Themes.get_theme("obsidian"), "2014")
	mq.page = "how"
	mq.asks_how = true
	root.add_child(mq)
	await _wait()
	await tap("Quick character")
	await tap("Make my character")
	var usual: String = mq.hero.identity.background
	var had: String = Maker.backgrounds("2014").map(func(b): return str(b.name)).filter(func(b): return b != usual)[0]
	await tap("BACKGROUND")
	await tap(had)
	ok("another background than the class's usual one", mq.hero.identity.background == had, [mq.hero.identity.background, had])
	await tap("BACKGROUND")
	await tap("+ From rulebooks")
	await tap("2024")
	type("BookName", "Kettle Mender")
	await tap("Survival")
	await tap("Persuasion")
	for a in ["STR", "DEX", "CON"]:
		if _find(a, mq) != null:
			await tap(a)
	await tap("Add it")
	ok("a 2024 background for a 2014 character: it says so", texts(mq).contains("For the 2024 rules") and texts(mq).contains("This one plays by the 2014 rules"), texts(mq).right(400))
	ok("…it's in the book", all.call("backgrounds") == ["Kettle Mender, 2024"], all.call("backgrounds"))
	await tap("OK")
	ok("…and the character is as it was", mq.page == "meet" and mq.hero.identity.background == had and mq.c.year == "2014", [mq.page, mq.hero.identity.background])
	mq.queue_free()
	await _wait()
	# The first page, where the rules can still change: they become the entry's, nothing to say.
	mq = Make.new().setup(Themes.get_theme("obsidian"), "2014")
	mq.page = "how"
	mq.asks_how = true
	root.add_child(mq)
	await _wait()
	await tap("Quick character")
	await tap("+ From rulebooks")
	await tap("2024")
	type("BookName", "Fen Skyfolk")
	await tap("+ A trait")
	type("TraitName", "Bird Talk")
	words("Small birds understand you.")
	await tap("Done")
	await tap("Add it")
	ok("a 2024 race on the first page: the character is a 2024 one now", mq.page == "pick" and mq.c.year == "2024" and mq.c.species == "Fen Skyfolk" and not texts(mq).contains("For the 2024 rules"), [mq.page, mq.c.year, mq.c.species, texts(mq).right(300)])
	mq.queue_free()
	await _wait()
	# Another of the same name, typed in: it took the first one's place without a word (2026-12-23).
	mq = Make.new().setup(Themes.get_theme("obsidian"), "2024")
	mq.page = "how"
	mq.asks_how = true
	root.add_child(mq)
	await _wait()
	await tap("Add from rulebooks")
	await tap("Species")
	type("BookName", "fen skyfolk")
	await tap("+ A trait")
	type("TraitName", "Fish Talk")
	words("Small fish understand you.")
	await tap("Done")
	var now := func() -> Array: return Book.of("species", "2024").map(func(e): return str(e.name))
	var trait_ := func() -> String: return str(Book.of("species", "2024")[0].said.traits[0].name)
	await tap("Add it")
	ok("the same name again: asks before it replaces", texts(mq).contains("Replace the one you have?") and trait_.call() == "Bird Talk", texts(mq).right(300))
	await tap("Not now")
	ok("…not now: theirs is as it was, and what they typed is still there", mq.book.d.name == "fen skyfolk" and mq.book.d.traits.size() == 1 and trait_.call() == "Bird Talk", mq.book.d)
	await tap("Add it")
	await tap("Replace it")
	ok("…yes: one of that name, the new one", now.call() == ["fen skyfolk"] and trait_.call() == "Fish Talk" and texts(mq).contains("In your rulebooks now: fen skyfolk."), now.call())
	await tap("fen skyfolk")
	await tap("Keep it")
	ok("…changing that one itself asks nothing", not texts(mq).contains("Replace the one") and texts(mq).contains("In your rulebooks now: fen skyfolk."), texts(mq).right(300))
	# Its name changed to another one's.
	type("BookName", "Marsh Folk")
	await tap("+ A trait")
	type("TraitName", "Mud Talk")
	words("Mud understands you.")
	await tap("Done")
	await tap("Add it")
	await tap("Marsh Folk")
	type("BookName", "Fen Skyfolk")
	await tap("Keep it")
	ok("…renamed to one that's there: asks", texts(mq).contains("Replace the one you have?") and now.call().size() == 2, now.call())
	await tap("Replace it")
	ok("…yes: one left", now.call() == ["Fen Skyfolk"] and trait_.call() == "Mud Talk", now.call())
	mq.queue_free()
	await _wait()
	_empty()

# Everything a page has, ticked (the user, 2026-12-22: "let's just use your tick marks idea"): from the first
# question, a race, a subclass and two feats on one page.
const FOUND := {"several": [{"kind": "race", "name": "Moor Skyfolk"}, {"kind": "subclass", "name": "Oath of the Lantern", "class": "Paladin"}, {"kind": "feat", "name": "Long Reach"}, {"kind": "feat", "name": "Keen Nose"}]}
func _several_at_once() -> void:
	var moor := {"name": "Moor Skyfolk", "year": "2014", "size": "Medium", "speed": 30, "up": {"dex": 2}, "traits": [{"name": "Bird Talk", "text": "Small birds understand you."}]}
	var oath := {"name": "Oath of the Lantern", "year": "2014", "traits": [{"name": "Lantern Bearer", "level": 3, "text": "Your lamp never goes out."}]}
	var reach := {"name": "Long Reach", "year": "2014", "traits": [{"name": "Long Reach", "text": "The bitter cold of the high places never bothers them."}]}
	for sz in [Vector2i(412, 915), Vector2i(360, 640), Vector2i(1280, 800)]:
		var at := "several, %d wide" % sz.x
		_empty()
		asked.clear()
		root.size = sz
		await _wait()
		mq = Make.new().setup(Themes.get_theme("obsidian"), "2014")
		mq.page = "how"
		mq.asks_how = true
		root.add_child(mq)
		await _wait()
		await tap("Add from rulebooks")
		var p = mq.book
		pages = {URL: {"ok": true, "html": "", "markdown": MOOR, "title": "Skyfolk"}}
		_reader(p)
		type("BookLink", URL)
		answers = [JSON.stringify(FOUND)]
		await tap("Read it")
		await _wait(6)
		var on := texts(mq)
		ok(at + ": all of it is listed by kind", on.contains("What do you want from it?") and on.contains("RACE") and on.contains("SUBCLASS") and on.contains("FEATS") and on.contains("Paladin") and on.contains("Tick what you want"), on.right(400))
		_fits_width(at + ", the list")
		var go := _find("Tick what you want", mq)
		ok(at + ": the buttons stay in sight under the list", go != null and root.get_visible_rect().encloses(go.get_global_rect()) and not (mq._win.get_meta("sc") as Control).is_ancestor_of(go), go.get_global_rect() if go != null else null)
		await tap("Tick what you want")
		ok(at + ": nothing ticked, nothing read", asked.size() == 1 and is_instance_valid(mq._win), asked.size())
		await tap("All of them")
		ok(at + ": all four ticked", texts(mq).contains("Read these 4"))
		await tap("Keen Nose")
		# The race, the subclass, the feat (its words are the page's: asked for again, twice, then it has none).
		var copied := JSON.stringify({"Long Reach": reach.traits[0].text})
		answers = [JSON.stringify(moor), "{\"none\": \"it only links to it\"}", JSON.stringify(reach), copied, copied]
		await tap("Read these 3")
		await _wait(14)
		ok(at + ": each asked for by its name and kind", asked.size() == 6 and str(asked[1][1]).contains("Read the species called \"Moor Skyfolk\"") and str(asked[2][1]).contains("Read the subclass called \"Oath of the Lantern\"") and str(asked[3][1]).contains("Read the feat called \"Long Reach\""), asked.map(func(a): return str(a[1]).left(60)))
		# A (the user, 2026-12-22): one list that fills in, each saying how it went.
		on = texts(mq)
		ok(at + ": one list, by kind", mq.page == "book" and on.contains("From this page") and on.contains("RACE") and on.contains("SUBCLASS") and on.contains("FEAT") and on.contains("All read but one: tap it to see why."), on.left(400))
		ok(at + ": what each one is", _row_says("Moor Skyfolk") == "Moor Skyfolk\nread" and _row_says("Oath of the Lantern") == "Oath of the Lantern\ncouldn't read" and _row_says("Long Reach") == "Long Reach\nneeds a look", [_row_says("Moor Skyfolk"), _row_says("Oath of the Lantern"), _row_says("Long Reach")])
		ok(at + ": not in the book before they say so, and only what's right as it is can go", Book.of("species", "2014").is_empty() and _find("Add this one", mq) != null)
		_fits_width(at + ", the list")
		var add := _find("Add this one", mq)
		ok(at + ": its buttons stay in sight", add != null and root.get_visible_rect().encloses(add.get_global_rect()) and not mq._sc.is_ancestor_of(add))
		await tap("Oath of the Lantern")
		ok(at + ": the one that didn't work says why", texts(mq).contains("Couldn't read Oath of the Lantern") and texts(mq).contains("it only links to it"))
		answers = [JSON.stringify(oath)]
		await tap("Try again")
		await _wait(6)
		ok(at + ": read the second time", _row_says("Oath of the Lantern") == "Oath of the Lantern\nread" and _find("Add these 2", mq) != null, _row_says("Oath of the Lantern"))
		# The feat needs a look: checked, given words, and back.
		await tap("Long Reach")
		ok(at + ": checked on the page, saying why it needs a look", p.d.kind == "feats" and p.d.traits[0].text == "" and texts(mq).contains("One has no words") and texts(mq).contains("FROM THIS PAGE") and _find("Looks right", mq) != null, p.d)
		_fits_width(at + ", one checked")
		await tap("Looks right")
		ok(at + ": not as it is", texts(mq).contains("Not yet"))
		await tap("OK")
		await tap("Trait Long Reach")
		words("You reach 5 feet further.")
		await tap("Done")
		await tap("Looks right")
		ok(at + ": back on the list, read, with its words", texts(mq).contains("From this page") and _row_says("Long Reach") == "Long Reach\nread" and _find("Add these 3", mq) != null and p._many["items"][2].draft.traits[0].text == "You reach 5 feet further.", _row_says("Long Reach"))
		# Checked, renamed, and left out.
		await tap("Moor Skyfolk")
		type("BookName", "Moor Folk")
		await tap("Leave it out")
		ok(at + ": left out, as they changed it", _find("Tick Moor Folk", mq) != null and _find("Add these 2", mq) != null)
		await tap("Add these 2")
		ok(at + ": two in the book, the one left out not, and it says so", Book.of("species", "2014").is_empty() and Book.of("feats", "2014").size() == 1 and Book.of("subclasses", "2014").size() == 1 and texts(mq).contains("In your rulebooks now: Oath of the Lantern, Long Reach."), texts(mq).left(400))
		ok(at + ": a clean page after", mq.page == "book" and p._many.is_empty() and p.d.name == "" and mq.find_child("BookLink", true, false).text == "")
		# Added while the rest is read, then stopped: what went in stays, the rest isn't asked for.
		type("BookLink", URL)
		answers = [JSON.stringify(FOUND)]
		await tap("Read it")
		await _wait(6)
		ok(at + ": the ticks know what's in the book", texts(mq).contains("in your rulebooks"))
		await tap("Moor Skyfolk")
		await tap("Keen Nose")
		var slow := []
		p.ask = func(_q, _b, question: String, done: Callable) -> Node:
			slow.append([question, done])
			var a := Asking.new()
			root.add_child(a)
			return a
		await tap("Read these 2")
		ok(at + ": one being read, one waiting, nothing to add yet", _row_says("Moor Skyfolk") == "Moor Skyfolk\nbeing read…" and _row_says("Keen Nose") == "Keen Nose\nwaiting" and _find("Nothing ready yet", mq) != null and texts(mq).contains("0 of 2 read."), texts(mq).left(300))
		slow[0][1].call({"ok": true, "why": "", "text": JSON.stringify(moor)})
		await _wait(4)
		ok(at + ": what's read can go in while the next is read", slow.size() == 2 and texts(mq).contains("1 of 2 read. You can add what's ready now.") and _row_says("Keen Nose") == "Keen Nose\nbeing read…", texts(mq).left(300))
		# One of that name came in meanwhile: asked first, and No leaves both as they are (2026-12-23).
		Book.keep("species", {"name": "Moor Skyfolk", "year": "2014", "line": "The old one"})
		await tap("Add this one")
		ok(at + ": one of that name is there: asks first", texts(mq).contains("Replace the one you have?") and texts(mq).contains("Moor Skyfolk is in your rulebooks already."), texts(mq).right(300))
		_fits_width(at + ", replace it?")
		await tap("Not now")
		ok(at + ": not now: the old one is as it was", Book.find("species", "2014", "Moor Skyfolk").line == "The old one" and _row_says("Moor Skyfolk") == "Moor Skyfolk\nread", _row_says("Moor Skyfolk"))
		await tap("Add this one")
		await tap("Replace it")
		ok(at + ": replaced", Book.find("species", "2014", "Moor Skyfolk").line != "The old one")
		ok(at + ": in the book at once, and the list goes on", Book.of("species", "2014").size() == 1 and _row_says("Moor Skyfolk") == "Moor Skyfolk\nin your rulebooks" and _find("Stop", mq) != null, _row_says("Moor Skyfolk"))
		await tap("Stop")
		ok(at + ": stopped: says so, and the rest can still be read", texts(mq).contains("Stopped at 1 of 2.") and _find("Read the rest", mq) != null and _row_says("Keen Nose") == "Keen Nose\nnot read", texts(mq).left(300))
		slow[1][1].call({"ok": true, "why": "", "text": JSON.stringify(reach)})
		await _wait(4)
		ok(at + ": a late answer changes nothing", _row_says("Keen Nose") == "Keen Nose\nnot read" and Book.of("feats", "2014").size() == 1, _row_says("Keen Nose"))
		await tap("Done")
		ok(at + ": done: it says what went in", not is_instance_valid(mq._win) and p._many.is_empty() and p.d.name == "" and texts(mq).contains("In your rulebooks now: Moor Skyfolk."), texts(mq).left(300))
		# One thing on it, and not what's lit: read as what it is.
		_reader(p)
		await tap("Background")
		type("BookLink", URL)
		answers = [JSON.stringify({"several": [{"kind": "feat", "name": "Long Reach"}]}), JSON.stringify(reach), "{}"]
		await tap("Read it")
		await _wait(10)
		ok(at + ": a page with one feat, Background lit: the feat, no list", p.d.kind == "feats" and p.d.name == "Long Reach" and not texts(mq).contains("OF 1"), p.d)
		ok(at + ": …one they have: it says that keeping it replaces theirs", not Book.find("feats", "2014", "Long Reach").is_empty() and texts(mq).contains("One by this name is in your rulebooks already"), p._note)
		mq.back()
		await _wait()
		ok(at + ": Back leaves", mq.page == "how" and p._many.is_empty(), mq.page)
		mq.queue_free()
		await _wait()

# A page that is only a list (the user, 2026-12-22: "if an all page is read … check all the links and import
# everything … some races it could not find info"): each one's own page is opened, and a 2014 one's kinds
# take its place.
const LIST := "https://example.com/folk"
func _a_list() -> void:
	var page := func(title: String, md: String) -> Dictionary: return {"ok": true, "html": "", "markdown": md, "title": title}
	var kin := func(name: String) -> String: return JSON.stringify({"name": name, "year": "2014", "up": {"dex": 2}, "traits": [{"name": "Bird Talk", "text": "Small birds understand you."}]})
	var said := {"year": "2014", "several": [{"kind": "race", "from": "Hills and Moors", "names": ["Skyfolk {1}", "Elf {2}", "Tide Folk {3}"]}, {"kind": "race", "from": "Far Shores", "names": ["Reed Folk {4}", "Kettle Folk {5}"]},
		{"kind": "subclass", "class": "Artificer", "from": "", "names": ["Kettle Smith {6}"]}, {"kind": "feat", "from": "", "names": ["Grappler {7}"]}]}
	pages = {LIST: page.call("Folk", "Folk\n[Skyfolk](/sky)".replace("(/", "(https://example.com/") + "\n" + "\n".join(["Elf", "Tide Folk", "Reed Folk", "Kettle Folk", "Kettle Smith", "Grappler"].map(func(n): return "[%s](https://example.com/%s)" % [n, n.to_lower().replace(" ", "-")]))),
		"https://example.com/sky": page.call("Skyfolk", MOOR), "https://example.com/elf": page.call("Elf", "Moth Elf and High Elf and Reed Folk"), "https://example.com/reed-folk": page.call("Reed Folk", "They hum.")}
	for sz in [Vector2i(412, 915), Vector2i(360, 640), Vector2i(1280, 800)]:
		var at := "a list, %d wide" % sz.x
		_empty()
		asked.clear()
		root.size = sz
		await _wait()
		mq = Make.new().setup(Themes.get_theme("obsidian"), "2024")
		mq.page = "how"
		mq.asks_how = true
		root.add_child(mq)
		await _wait()
		await tap("Add from rulebooks")
		var p = mq.book
		_reader(p)
		type("BookLink", LIST)
		answers = [JSON.stringify(said)]
		await tap("Read it")
		await _wait(6)
		var on := texts(mq)
		ok(at + ": by the page's own headings, its year said", on.contains("RACES · HILLS AND MOORS") and on.contains("RACES · FAR SHORES") and on.contains("They're for the 2014 rules."), on.right(500))
		ok(at + ": what the app has, and what it can't use, say so", on.contains("in the app") and on.contains("no Artificer in the app yet") and _find("Kettle Smith", mq) != null, on.right(300))
		ok(at + ": the wizard got the links' numbers", str(asked[0][1]).contains("Tide Folk {3}"), str(asked[0][1]).right(300))
		_fits_width(at)
		await tap("All of them")
		ok(at + ": all but those two", texts(mq).contains("Read these 5") and _find("None of them", mq) != null)
		await tap("Kettle Smith")
		ok(at + ": that one can't be ticked", texts(mq).contains("Read these 5"))
		await tap("None of races · Far Shores")
		await tap("Reed Folk")
		ok(at + ": a book's in one tap, and one of them back", texts(mq).contains("Read these 4") and _find("All of races · Far Shores", mq) != null, texts(mq).right(200))
		# Skyfolk's own page; the elf page has two, one of them the app's, and one that's on the list; no page for the Tide Folk.
		answers = [kin.call("Skyfolk"), JSON.stringify({"several": [{"kind": "race", "from": "Old Tales", "names": ["Moth Elf", "High Elf", "Dusk Elf", "Reed Folk"]}, {"kind": "feat", "names": ["Elf Ears"]}]}), kin.call("Moth Elf"), kin.call("Dusk Elf"), kin.call("Reed Folk")]
		await tap("Read these 4")
		await _wait(30)
		ok(at + ": each from its own page, told what the list called it", asked.size() == 6 and str(asked[1][1]).contains("Link: https://example.com/sky") and str(asked[1][1]).contains("The player chose the species \"Skyfolk\" on a list") and str(asked[3][1]).contains("Read the species called \"Moth Elf\"") and str(asked[3][1]).contains("Link: https://example.com/elf"), asked.map(func(a): return str(a[1]).left(140)))
		on = texts(mq)
		ok(at + ": the elf page's take its place, under its book's heading", on.contains("RACES · HILLS AND MOORS") and on.contains("RACES · OLD TALES") and on.contains("RACES · FAR SHORES") and _find("Moth Elf", mq) != null and _find("Dusk Elf", mq) != null and _find("Elf", mq) == null and on.contains("They're for the 2014 rules."), on.left(400))
		ok(at + ": each says how it went", _row_says("Skyfolk") == "Skyfolk\nread" and _row_says("Moth Elf") == "Moth Elf\nread" and _row_says("Tide Folk") == "Tide Folk\ncouldn't read" and on.contains("All read but one") and _find("Add these 4", mq) != null, [_row_says("Skyfolk"), _row_says("Tide Folk")])
		_fits_width(at + ", the list")
		await tap("Skyfolk")
		ok(at + ": from its own page, for the list's rules", p.d.name == "Skyfolk" and p.d.url == "https://example.com/sky" and p.d.year == "2014" and texts(mq).contains("FROM THIS PAGE · HILLS AND MOORS"), p.d)
		_fits_width(at + ", the first")
		mq.back()
		await _wait()
		ok(at + ": Back: the list again", texts(mq).contains("From this page") and _find("Add these 4", mq) != null and mq.page == "book")
		await tap("Tide Folk")
		ok(at + ": no page for that one: says so", texts(mq).contains("Couldn't read Tide Folk") and texts(mq).contains("(404)"))
		await tap("Leave it out")
		await tap("Untick Dusk Elf")
		ok(at + ": unticked", _find("Add these 3", mq) != null and _find("Tick Dusk Elf", mq) != null)
		mq.back()
		await _wait()
		ok(at + ": Back: kept for later, on the first page", mq.page == "book" and p._many.is_empty() and texts(mq).contains("NOT FINISHED") and texts(mq).contains("3 read, not in your rulebooks yet") and not texts(mq).contains("still to read"), texts(mq).left(500))
		_fits_width(at + ", kept")
		await tap("Not finished: Folk")
		ok(at + ": as it was", texts(mq).contains("From this page") and _row_says("Skyfolk") == "Skyfolk\nread" and _find("Tick Dusk Elf", mq) != null and _find("Tick Tide Folk", mq) != null and _find("Add these 3", mq) != null and texts(mq).contains("All read but one"), texts(mq).left(400))
		await tap("Add these 3")
		ok(at + ": the end: what's in the book, and what the app had", p._many.is_empty() and Book.of("species", "2014").map(func(e): return e.name) == ["Skyfolk", "Moth Elf", "Reed Folk"] and texts(mq).contains("In your rulebooks now: Skyfolk, Moth Elf, Reed Folk. In the app already: High Elf."), texts(mq).left(500))
		ok(at + ": nothing kept for later after", Pages.the_list().is_empty() and not texts(mq).contains("NOT FINISHED"))
		# For this character's race, from the same list: one, by its link.
		mq.back()
		await _wait()
		await tap("Quick character")
		await tap("+ From rulebooks")
		_reader(p)
		type("BookLink", LIST)
		answers = [JSON.stringify(said), kin.call("Reed Folk")]
		await tap("Read it")
		await _wait(6)
		ok(at + ": which one?", texts(mq).contains("Which one?") and _find("Grappler", mq) == null)
		await tap("Reed Folk")
		await _wait(8)
		ok(at + ": read from its own page", p.d.name == "Reed Folk" and p.d.url == "https://example.com/reed-folk", p.d)
		mq.queue_free()
		await _wait()

# A row of the list that fills in: its name and how it went ("Skyfolk\nread").
func _row_says(name: String) -> String:
	var x := _find(name, mq)
	return "" if x == null else texts(x)

# Held down for half a second, as a finger would, and let go.
func hold(say: String) -> void:
	var x := _find(say, mq)
	ok("there's a \"%s\" to hold" % say, x != null)
	if x == null:
		return
	var at := x.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		root.push_input(ev, true)
		if down:
			await create_timer(0.7).timeout
	await _wait(4)

# "Your pages" (the user, 2026-12-22): a page they gave is one tap the next time, its list there with no wizard
# and no waiting.
func _your_pages() -> void:
	var page := func(title: String, md: String) -> Dictionary: return {"ok": true, "html": "", "markdown": md, "title": title}
	var kin := func(name: String) -> String: return JSON.stringify({"name": name, "year": "2014", "up": {"dex": 2}, "traits": [{"name": "Bird Talk", "text": "Small birds understand you."}]})
	var folk := {"year": "2014", "several": [{"kind": "race", "from": "Hills", "names": ["Skyfolk {1}", "Moth Folk {2}", "Tide Folk"]}]}
	var feats := {"year": "2014", "several": [{"kind": "feat", "names": ["Long Reach", "Keen Nose"]}]}
	pages = {LIST: page.call("Folk - The Site", "Folk\n[Skyfolk](https://example.com/sky)\n[Moth Folk](https://example.com/moth)\nTide Folk. They hum when it rains."),
		"https://example.com/sky": page.call("Skyfolk", MOOR), "https://example.com/moth": page.call("Moth Folk", "Dusk Moth and Dawn Moth"),
		"https://example.com/feats": page.call("Feats | The Site", "Long Reach. Keen Nose."), "https://example.com/reed": page.call("Reed Folk", "They hum.")}
	for sz in [Vector2i(412, 915), Vector2i(360, 640), Vector2i(1280, 800)]:
		var at := "your pages, %d wide" % sz.x
		_empty()
		asked.clear()
		root.size = sz
		await _wait()
		mq = Make.new().setup(Themes.get_theme("obsidian"), "2014")
		mq.page = "how"
		mq.asks_how = true
		root.add_child(mq)
		await _wait()
		await tap("Add from rulebooks")
		var p = mq.book
		_reader(p)
		ok(at + ": none until one is given, and no site is named", not texts(mq).contains("YOUR PAGES") and texts(mq).contains("Paste a link"))
		# Three pages given: a list of races, one of feats, one race.
		for x in [[LIST, folk, "Close"], ["https://example.com/feats", feats, "Close"]]:
			type("BookLink", x[0])
			answers = [JSON.stringify(x[1])]
			await tap("Read it")
			await _wait(6)
			await tap(x[2])
		type("BookLink", "https://example.com/reed")
		answers = [kin.call("Reed Folk")]
		await tap("Read it")
		await _wait(6)
		await tap("Add it")
		var on := texts(mq)
		ok(at + ": all three, the last one first, by their titles without the site's name", Pages.all().map(func(e): return e.title) == ["Reed Folk", "Feats", "Folk"] and on.contains("YOUR PAGES") and on.contains("example.com · 2014 rules") and not on.contains("The Site"), Pages.all().map(func(e): return e.title))
		ok(at + ": what's on each, and what's in the book", on.contains("3 on it") and on.contains("2 on it") and on.contains("Reed Folk, in your rulebooks"), on.right(400))
		ok(at + ": only names and links are kept, none of the page's words", not FileAccess.get_file_as_string(Pages.FILE).contains("hum"))
		_fits_width(at)
		# Opened with no wizard: the list is there all the same; reading some of it needs one.
		asked.clear()
		var went := []
		p.fetch = func(q, url: String, done: Callable):
			went.append(url)
			Asking.start(q, done, pages.get(url, {"ok": false, "why": "There's no page at that link (404)."}))
		p.has_wizard = func(): return false
		await tap("Open Folk")
		ok(at + ": the list at once, nothing fetched, nobody asked", texts(mq).contains("What do you want from it?") and _find("Moth Folk", mq) != null and asked.is_empty() and went.is_empty(), [asked.size(), went])
		_fits_width(at + ", opened")
		await tap("Skyfolk")
		await tap("Read it")
		ok(at + ": reading one needs a wizard", texts(mq).contains("Set up your wizard") and went.is_empty())
		await tap("Close")
		p.has_wizard = func(): return true
		# One by its link, one with several kinds, one whose words are on the page itself.
		await tap("Open Folk")
		await tap("All of them")
		answers = [kin.call("Skyfolk"), JSON.stringify({"several": [{"kind": "race", "names": ["Dusk Moth", "Dawn Moth"]}]}), kin.call("Dusk Moth"), kin.call("Dawn Moth"), kin.call("Tide Folk")]
		await tap("Read these 3")
		await _wait(30)
		ok(at + ": each page fetched once, and the list's own for the one that's on it", went == [LIST, "https://example.com/sky", "https://example.com/moth"], went)
		ok(at + ": that one is read from the page's words", asked.size() == 5 and str(asked[4][1]).contains("called \"Tide Folk\"") and str(asked[4][1]).contains("They hum when it rains"), asked.map(func(a): return str(a[1]).left(90)))
		await tap("Untick Dawn Moth")
		await tap("Untick Tide Folk")
		await tap("Add these 2")
		on = texts(mq)
		ok(at + ": counted: one by its name, one by its page", Book.of("species", "2014").size() == 3 and on.contains("3 on it, 2 in your rulebooks"), on.right(300))
		ok(at + ": the last one used is first, and the pages it led to aren't theirs", Pages.all().map(func(e): return e.title) == ["Folk", "Reed Folk", "Feats"], Pages.all().map(func(e): return e.title))
		await tap("Open Folk")
		ok(at + ": the list says so too", texts(mq).contains("in your rulebooks") and texts(mq).contains("some in your rulebooks") and texts(mq).contains("Tick what you want"))
		await tap("Moth Folk")
		ok(at + ": …and that one can be read again, for its others", texts(mq).contains("Read it"))
		# The page has more on it by now.
		folk.several[0].names.append("Kettle Folk")
		answers = [JSON.stringify(folk)]
		await tap("Look at the page again")
		await _wait(6)
		folk.several[0].names.pop_back()
		ok(at + ": looked at again: the new one is on the list, and kept", _find("Kettle Folk", mq) != null and Pages.all()[0]["items"].size() == 4 and Pages.all().size() == 3, Pages.all()[0]["items"].size())
		await tap("Close")
		# The one race's page, which is in the book: not read again unless they say so.
		asked.clear()
		await tap("Open Reed Folk")
		ok(at + ": a page with one, in the book: shown first", texts(mq).contains("What do you want from it?") and asked.is_empty())
		await tap("Close")
		# The page is gone: says so.
		var was: Dictionary = pages["https://example.com/feats"]
		pages.erase("https://example.com/feats")
		await tap("Open Feats")
		await tap("Keen Nose")
		await tap("Read it")
		await _wait(6)
		ok(at + ": the page is gone: says so", texts(mq).contains("Couldn't read it") and texts(mq).contains("(404)"), texts(mq).right(200))
		await tap("Close")
		pages["https://example.com/feats"] = was
		# Held: taken off, after asking.
		await hold("Open Feats")
		ok(at + ": held: asks first, and the list didn't open", texts(mq).contains("Take it off your pages?") and not texts(mq).contains("What do you want from it?"), texts(mq).right(200))
		_fits_width(at + ", held")
		await tap("Leave it")
		ok(at + ": left", Pages.all().size() == 3)
		await hold("Open Feats")
		await tap("Take it off")
		ok(at + ": taken off", Pages.all().size() == 2 and _find("Open Feats", mq) == null and _find("Open Folk", mq) != null)
		# More than a few: the rest behind one tap.
		for i in 4:
			Pages.keep("https://example.com/f%d" % i, "Feats %d" % i, "2014", [{"kind": "feats", "name": "Long Reach"}])
		mq.show_page()
		await _wait()
		ok(at + ": a few of six", _find("Open Feats 3", mq) != null and _find("Open Folk", mq) == null)
		await tap("All 6 of your pages")
		ok(at + ": all of them", _find("Open Folk", mq) != null and _find("Open Reed Folk", mq) != null)
		# For this character's race: only the pages with a race, and one is picked.
		mq.back()
		await _wait()
		await tap("Quick character")
		await tap("+ From rulebooks")
		_reader(p)
		ok(at + ": for a race: only pages with one", _find("Open Folk", mq) != null and _find("Open Feats 3", mq) == null)
		await tap("Open Folk")
		ok(at + ": which one?", texts(mq).contains("Which one?") and _find("Tide Folk", mq) != null)
		answers = [kin.call("Tide Folk")]
		await tap("Tide Folk")
		await _wait(8)
		ok(at + ": read from the page itself", p.d.name == "Tide Folk" and p.d.url == LIST, p.d)
		mq.queue_free()
		await _wait()
	# The same page under another spelling of its link is one page; a damaged file is no pages.
	_empty()
	Pages.keep("https://www.example.com/folk/", "Folk", "", [{"kind": "species", "name": "Skyfolk"}])
	Pages.keep("http://example.com/folk#hills", "Folk", "2024", [{"kind": "species", "name": "Skyfolk"}, {"kind": "nonsense", "name": "x"}, 7])
	ok("one page, however its link is written", Pages.all().size() == 1 and Pages.all()[0].year == "2024" and Pages.all()[0]["items"].size() == 1, Pages.all())
	for i in 40:
		Pages.keep("https://example.com/%d" % i, "P", "", [{"kind": "species", "name": "Skyfolk"}])
	ok("thirty at most, the oldest go", Pages.all().size() == Pages.MOST and Pages.all()[0].url == "https://example.com/39")
	var f := FileAccess.open(Pages.FILE, FileAccess.WRITE)
	f.store_string("{\"half\": [")
	f.close()
	ok("a damaged file: no pages, no fuss", Pages.all().is_empty())
	_empty()

# The big list's downsides (2026-12-22): Done asks about the ticked ones that need a look too; what's read
# stays when the app closes or they go Back, and comes back as it was; checking one shows no year to change.
func _for_later() -> void:
	var moor := {"name": "Moor Skyfolk", "year": "2014", "size": "Medium", "speed": 30, "up": {"dex": 2}, "traits": [{"name": "Bird Talk", "text": "Small birds understand you."}]}
	var oath := {"name": "Oath of the Lantern", "year": "2014", "traits": [{"name": "Lantern Bearer", "level": 3, "text": "Your lamp never goes out."}]}
	var reach := {"name": "Long Reach", "year": "2014", "traits": [{"name": "Long Reach", "text": "The bitter cold of the high places never bothers them."}]}
	var keen := {"name": "Keen Nose", "year": "2014", "traits": [{"name": "Keen Nose", "text": "You smell rain a day ahead."}]}
	var copied := JSON.stringify({"Long Reach": reach.traits[0].text})
	for sz in [Vector2i(412, 915), Vector2i(360, 640), Vector2i(1280, 800)]:
		var at := "for later, %d wide" % sz.x
		_empty()
		asked.clear()
		root.size = sz
		await _wait()
		mq = Make.new().setup(Themes.get_theme("obsidian"), "2024")
		mq.page = "how"
		mq.asks_how = true
		root.add_child(mq)
		await _wait()
		await tap("Add from rulebooks")
		var p = mq.book
		pages = {URL: {"ok": true, "html": "", "markdown": MOOR, "title": "Skyfolk"}}
		_reader(p)
		type("BookLink", URL)
		answers = [JSON.stringify(FOUND)]
		await tap("Read it")
		await _wait(6)
		ok(at + ": the ticks say what the list does", texts(mq).contains("one at a time, and you can check each one as it's read") and not texts(mq).contains("something else"))
		await tap("All of them")
		answers = [JSON.stringify(moor), JSON.stringify(oath), JSON.stringify(reach), copied, copied, JSON.stringify(keen)]
		await tap("Read these 4")
		await _wait(20)
		ok(at + ": three ready, one needs a look", _find("Add these 3", mq) != null and _row_says("Long Reach") == "Long Reach\nneeds a look", texts(mq).left(300))
		# Checking one: its year can't be changed there.
		await tap("Moor Skyfolk")
		ok(at + ": checked with no year to change, the page's rules said", texts(mq).contains("Check it") and _find("2024", mq) == null and _find("2014", mq) == null and texts(mq).contains("written for the 2014 rules"), texts(mq).left(300))
		_fits_width(at + ", checked")
		mq.back()
		await _wait()
		# Done, with one that needs a look among them.
		await tap("Done")
		ok(at + ": Done asks, the one that needs a look said too", texts(mq).contains("Add the 3 you ticked?") and texts(mq).contains("One more needs a look first"), texts(mq).right(300))
		_fits_width(at + ", asked")
		await tap("Add them")
		ok(at + ": three in, the list stays for the other", Book.of("species", "2014").size() == 1 and Book.of("subclasses", "2014").size() == 1 and Book.of("feats", "2014").size() == 1 and texts(mq).contains("From this page") and _row_says("Long Reach") == "Long Reach\nneeds a look", texts(mq).left(300))
		await tap("Done")
		ok(at + ": then about that one alone", texts(mq).contains("Leave out the one that needs a look?") and _find("Check it", mq) != null, texts(mq).right(300))
		await tap("Check it")
		ok(at + ": Check it opens it", p.d.name == "Long Reach" and _find("Looks right", mq) != null)
		mq.back()
		await _wait()
		await tap("Done")
		await tap("Leave it out")
		ok(at + ": left out: the end, saying what went in", p._many.is_empty() and Book.of("feats", "2014").size() == 1 and texts(mq).contains("In your rulebooks now: Moor Skyfolk, Oath of the Lantern, Keen Nose.") and Pages.the_list().is_empty(), texts(mq).left(300))
		# The app closes while one is read: what's read is there the next time.
		Book.take_out("species", Book.of("species", "2014")[0])
		Book.take_out("feats", Book.of("feats", "2014")[0])
		type("BookLink", URL)
		answers = [JSON.stringify(FOUND)]
		await tap("Read it")
		await _wait(6)
		await tap("Moor Skyfolk")
		await tap("Long Reach")
		await tap("Keen Nose")
		var slow := []
		p.ask = func(_q, _b, question: String, done: Callable) -> Node:
			slow.append([question, done])
			var a := Asking.new()
			root.add_child(a)
			return a
		await tap("Read these 3")
		slow[0][1].call({"ok": true, "why": "", "text": JSON.stringify(moor)})
		await _wait(4)
		ok(at + ": one read, the next being read", _row_says("Moor Skyfolk") == "Moor Skyfolk\nread" and _row_says("Long Reach") == "Long Reach\nbeing read…", _row_says("Long Reach"))
		ok(at + ": kept as it goes, with none of the page's words", Pages.the_list()["items"].size() == 3 and not FileAccess.get_file_as_string(Pages.LIST).contains("high places") and FileAccess.get_file_as_string(Pages.LIST).contains("Small birds"))
		mq.queue_free()  # the app closed: no Back, no Done
		await _wait()
		mq = Make.new().setup(Themes.get_theme("obsidian"), "2024")
		mq.page = "how"
		mq.asks_how = true
		root.add_child(mq)
		await _wait()
		await tap("Add from rulebooks")
		p = mq.book
		asked.clear()
		var went := []
		_reader(p)
		p.fetch = func(q, url: String, done: Callable):
			went.append(url)
			Asking.start(q, done, pages.get(url, {"ok": false, "why": "There's no page at that link (404)."}))
		var on := texts(mq)
		ok(at + ": the next time, on the first page", on.contains("NOT FINISHED") and on.contains("1 read, not in your rulebooks yet · 2 still to read") and _find("Not finished: Skyfolk", mq) != null, on.left(500))
		_fits_width(at + ", the card")
		await tap("Not finished: Skyfolk")
		on = texts(mq)
		ok(at + ": as it was, stopped, nothing asked yet", on.contains("From this page") and on.contains("Stopped at 1 of 3.") and _row_says("Moor Skyfolk") == "Moor Skyfolk\nread" and _row_says("Long Reach") == "Long Reach\nnot read" and _find("Add this one", mq) != null and asked.is_empty() and went.is_empty(), on.left(400))
		await tap("Moor Skyfolk")
		ok(at + ": its draft came back whole", p.d.name == "Moor Skyfolk" and p.d.traits.size() == 1 and p.d.traits[0].text == "Small birds understand you." and int(p.d.up.get("dex", 0)) == 2, p.d)
		mq.back()
		await _wait()
		answers = [JSON.stringify(reach), "{}", "{}", JSON.stringify(keen)]
		await tap("Read the rest")
		await _wait(16)
		ok(at + ": the page fetched again, once, for the rest", went == [URL] and str(asked[0][1]).contains("Long Reach") and _row_says("Keen Nose") == "Keen Nose\nread", [went, asked.size()])
		# Back keeps it too; held, it's forgotten after asking.
		mq.back()
		await _wait()
		ok(at + ": Back: kept again", p._many.is_empty() and texts(mq).contains("NOT FINISHED"))
		await hold("Not finished: Skyfolk")
		ok(at + ": held: asks first", texts(mq).contains("Forget this list?"))
		await tap("Keep it")
		ok(at + ": kept", not Pages.the_list().is_empty())
		await hold("Not finished: Skyfolk")
		await tap("Forget it")
		ok(at + ": forgotten, nothing added", Pages.the_list().is_empty() and not texts(mq).contains("NOT FINISHED") and Book.of("species", "2014").is_empty())
		mq.queue_free()
		await _wait()
	# Two pages' lists side by side (the user's ok, 2026-12-22: a second one replaced the first).
	var one := func(url: String, title: String, n: String) -> Dictionary:
		return {"url": url, "title": title, "year": "2014", "page_year": "", "added": [], "had": [], "items": [{"kind": "feats", "name": n, "class": "", "from": "", "state": "", "on": true, "n": 0}]}
	_empty()
	Pages.keep_list(one.call("https://example.com/a", "First page", "Long Reach"))
	Pages.keep_list(one.call("https://example.com/b", "Second page", "Keen Nose"))
	ok("two pages: two lists, the last one first", Pages.lists().map(func(m): return m.title) == ["Second page", "First page"], Pages.lists())
	Pages.keep_list(one.call("http://www.example.com/a/", "First page", "Sharp Eye"))
	ok("the same page again: in its own place, at the top", Pages.lists().map(func(m): return m["items"][0].name) == ["Sharp Eye", "Keen Nose"], Pages.lists())
	mq = Make.new().setup(Themes.get_theme("obsidian"), "2024")
	mq.page = "how"
	mq.asks_how = true
	root.add_child(mq)
	await _wait()
	await tap("Add from rulebooks")
	ok("both on the first page", _find("Not finished: First page", mq) != null and _find("Not finished: Second page", mq) != null, texts(mq).left(400))
	await tap("Not finished: Second page")
	ok("a tap opens that one", str(mq.book._many.get("title", "")) == "Second page", mq.book._many.get("title"))
	mq.back()
	await _wait()
	ok("Back: both kept", Pages.lists().size() == 2)
	await hold("Not finished: First page")
	await tap("Forget it")
	ok("held and forgotten: only that one", Pages.lists().map(func(m): return m.title) == ["Second page"], Pages.lists())
	mq.queue_free()
	await _wait()
	for k in 12:
		Pages.keep_list(one.call("https://example.com/p%d" % k, "P%d" % k, "Long Reach"))
	ok("at most %d, the oldest gone" % Pages.MOST_LISTS, Pages.lists().size() == Pages.MOST_LISTS and Pages.lists()[0].title == "P11")
	# The file as Build 2026-12-22 13:57 wrote it: the one list on its own.
	var f0 := FileAccess.open(Pages.LIST, FileAccess.WRITE)
	f0.store_string(JSON.stringify(one.call("https://example.com/old", "Old page", "Long Reach")))
	f0.close()
	ok("a list kept by an older build is still there", Pages.lists().map(func(m): return m.title) == ["Old page"], Pages.lists())
	# A damaged file is no list.
	var f := FileAccess.open(Pages.LIST, FileAccess.WRITE)
	f.store_string("{\"items\": [7, {\"kind\": \"nonsense\", \"name\": \"x\"}]}")
	f.close()
	ok("a damaged list: none, no fuss", Pages.the_list().is_empty())
	_empty()
