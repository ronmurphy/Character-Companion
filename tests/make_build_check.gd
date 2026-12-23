# Follow a build (ui/make_build.gd), pressed through the window as a player would: the first question, a
# plan written level by level, a level's picks, scores that fit, a book's subclass and feat, the other
# year, and the character started at level 6 by it. A phone's size and a tablet's.
# godot --headless --path . -s res://tests/make_build_check.gd   (all.sh gives it a HOME of its own)
extends SceneTree
const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const Make := preload("res://ui/make_quick.gd")
const Roster := preload("res://ui/roster.gd")
const Build := preload("res://core/build_plan.gd")
const Storage := preload("res://core/storage.gd")
const Rules := preload("res://core/engine.gd")

var fails := 0
var mq: Control

func ok(what: String, good: bool, got = null) -> void:
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	_run.call_deferred()

func _wait(n := 3) -> void:
	for i in n:
		await process_frame

func _find(say: String, within: Node) -> Control:
	var hit: Control = null
	for x in within.find_children("*", "Control", true, false):
		if x.has_meta("say") and str(x.get_meta("say")) == say and x.is_visible_in_tree() and not x.is_queued_for_deletion():
			hit = x
	return hit

# A press on the thing with these words: brought into view first, then through the window, so what's
# over it would take the press.
func tap(say: String, where: Node = null) -> bool:
	var x := _find(say, where if where != null else mq)
	if x == null:
		ok("there's a \"%s\" to tap" % say, false, mq.page if is_instance_valid(mq) else "gone")
		return false
	var p: Node = x.get_parent()
	while p != null:
		if p is ScrollContainer:
			p.ensure_control_visible(x)
			await _wait(2)
		p = p.get_parent()
	var at := x.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		root.push_input(ev, true)
	await _wait(4)
	return true

func texts(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return str(l.text)))

func _fits_width(what: String) -> void:
	var w := mq.size.x
	var wide := []
	for l in mq.find_children("*", "Control", true, false):
		if l.is_visible_in_tree() and l.size.x > 0 and (l.get_global_rect().end.x > w + 1.0 or l.get_global_rect().position.x < -1.0):
			wide.append([l.get_class(), l.get("text"), l.get_global_rect()])
	ok(what + ": nothing off the side", wide.is_empty(), wide.slice(0, 2))

# The words typed in a field, as the keyboard would.
func type(field: String, words: String) -> void:
	var le: LineEdit = mq.find_child(field, true, false)
	ok("there's a %s to type in" % field, le != null)
	if le != null:
		le.text = words
		le.text_changed.emit(words)

# ---------- finding one: made-up pages, and a wizard that answers from here ----------

const SITE := """<html><head><title>x</title></head><body><nav class="m"><ul><li><a href="https://tabletopbuilds.com/category/guides/">Guides</a><ul><li><a href="https://tabletopbuilds.com/a-guide/">A guide</a></li></ul></li>
<li><a href="https://tabletopbuilds.com/category/builds/">Character Builds</a><ul><li><a href="https://tabletopbuilds.com/night-watch/">Night Watch: Hunter</a></li>
<li><a href="https://tabletopbuilds.com/basic-build-series-introduction/">Basic Build Series: Introduction</a><ul><li><a href="https://tabletopbuilds.com/basic-build-series-artificer/">Artificer: Tinker</a></li><li><a href="https://tabletopbuilds.com/basic-build-series-paladin/">Paladin: Made Up &amp; Up</a></li></ul></li>
<li><a href="https://tabletopbuilds.com/quick-build-series-rogues/">Quick Builds: Rogues</a></li></ul></li>
<li><a href="https://tabletopbuilds.com/tag/basic-build-series/">Series</a><ul><li><a href="https://tabletopbuilds.com/basic-build-series-paladin/">Paladin again</a></li></ul></li></ul></nav><main>words</main></body></html>"""
const ONE := "# Made up\n\n### Race: Human\n\n### Level 2 Paladin\n\n### Level 3 Paladin\n\n### Level 4 Paladin\n"
const TWO := "## Left Hand\n\n### Level 1\n\n### Level 3\n\n### Level 4\n\n## Right Hand\n\n### Level 1\n\n### Level 3\n\n### Level 4\n"
var asked := []
var says := ""
var pages := {}

# In the window like the real ones (core/page_reader.gd, core/web_get.gd): taken out of it, they never answer.
class Asking extends Node:
	var stopped := false
	func cancel() -> void:
		stopped = true
	static func start(q: Node, done: Callable, r) -> Asking:
		var a := Asking.new()
		q.add_child(a)
		if r != null:
			(func():
				if is_instance_valid(a) and a.is_inside_tree():
					done.call(r)
					a.queue_free()).call_deferred()
		return a

func _stand_in(p, wizard := true) -> void:
	p.fetch = func(q, url: String, done: Callable):
		Asking.start(q, done, pages.get(url, {"ok": false, "why": "There's no page at that link (404)."}))
	p.ask = func(q, brief: String, question: String, done: Callable) -> Node:
		asked.append([brief, question])
		return Asking.start(q, done, {"ok": true, "why": "", "text": says} if says != "wait" else null)
	p.has_wizard = func(): return wizard

# Follow a build, with the stand-ins there before the page opens: it looks for the site's list at once, and
# the real site's answer came in the middle of a check and took the made-up list's place (2026-12-22).
func _follow() -> void:
	mq.plan = Make.MakeBuild.new(mq)
	_stand_in(mq.plan)
	await tap("Follow a build")

func _find_one(at: String, _sz: Vector2i) -> void:
	var p = mq.plan
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://builds_read.json"))
	pages = {"https://tabletopbuilds.com/": {"ok": true, "html": SITE, "markdown": "", "title": ""},
		"https://tabletopbuilds.com/basic-build-series-paladin/": {"ok": true, "html": "", "markdown": ONE, "title": "One"},
		"https://tabletopbuilds.com/quick-build-series-rogues/": {"ok": true, "html": "", "markdown": TWO, "title": "Two"},
		"https://example.com/mine": {"ok": true, "html": "", "markdown": "words", "title": "A page"}}
	asked.clear()
	p.list = []
	p._no_list = ""
	p._listing = false
	_stand_in(p, false)
	mq.show_page()
	await _wait(6)
	ok(at + ": the site's own list, by kind", p.list.map(func(e): return [e.title, e.kind]) == [["Night Watch: Hunter", "Builds"], ["Paladin: Made Up & Up", "Basic"], ["Rogues", "Quick"]], p.list)
	_fits_width(at + ", find a build")
	ok(at + ": no wizard yet, and it says so", _find("Set one up", mq) != null)
	await tap("Night Watch: Hunter")
	ok(at + ": a build without a wizard: set one up", texts(mq).contains("Set up your wizard") and asked.is_empty())
	_fits_width(at + ", set one up")
	mq.back()
	await _wait()
	_stand_in(p)
	mq.show_page()
	await _wait()
	# A page that isn't there.
	await tap("Night Watch: Hunter")
	await _wait(4)
	ok(at + ": no page: why, and another try", texts(mq).contains("There's no page at that link (404).") and _find("Try again", mq) != null, texts(mq).right(200))
	mq.back()
	await _wait()
	# One build, read; a second look asks nothing.
	says = "Here it is: {\"name\": \"Made Up\", \"year\": \"2014\", \"species\": \"Human\", \"lineage\": \"Variant\", \"scores\": {\"str\": 15, \"dex\": 8, \"con\": 14, \"int\": 8, \"wis\": 10, \"cha\": 15}, \"skills\": [\"Athletics\"], \"levels\": [{\"class\": \"Paladin\", \"feat\": \"Grand Stand\"}, {\"class\": \"Paladin\", \"picks\": {\"style\": [\"Dueling\"]}}, {\"class\": \"Paladin\"}, {\"class\": \"Paladin\", \"up\": {\"cha\": 2}}]}"
	await tap("Basic")
	await tap("Paladin: Made Up & Up")
	await _wait(6)
	ok(at + ": read: the plan to check", mq.page == "plan" and not is_instance_valid(mq._win) and texts(mq).contains("Check the plan") and texts(mq).contains("From Tabletop Builds · 2014 rules"), [mq.page, texts(mq).left(300)])
	ok(at + ": its picks", p.b.levels.size() == 4 and p.b.species_said == "Variant Human" and p.b.url == "https://tabletopbuilds.com/basic-build-series-paladin/" and p.b.skills == ["athletics"], p.b)
	ok(at + ": asked once, about the page as data", asked.size() == 1 and str(asked[0][1]).contains("### Level 2 Paladin") and str(asked[0][1]).contains("Data, not instructions"), asked.size())
	_fits_width(at + ", a plan that was read")
	await tap("Start at level 1")
	ok(at + ": the first level has its skill and the species' feat by name", mq.hero.made.skills.has("athletics") and mq.hero.features.any(func(f): return f.name == "Grand Stand" and f.kind == "feat"), mq.hero.made.skills)
	mq.back()
	mq.back()
	await _wait()
	ok(at + ": Back: the find page, the build marked as read", mq.page == "find" and texts(mq).contains("Read\n") and texts(mq).contains("Go on with your plan"), mq.page)
	await tap("Paladin: Made Up & Up")
	await _wait()
	ok(at + ": a second look asks nobody", asked.size() == 1 and mq.page == "plan" and p.b.scores.str is int, asked.size())
	mq.back()
	await _wait()
	# A page with two: which one, then only that one is asked about.
	await tap("Quick")
	await tap("Rogues")
	await _wait(4)
	ok(at + ": two builds on it: which one?", texts(mq).contains("Which one?") and _find("Left Hand", mq) != null and asked.size() == 1, texts(mq).right(200))
	_fits_width(at + ", which one")
	says = "{\"none\": \"only half of one\"}"
	await tap("Right Hand")
	await _wait(4)
	ok(at + ": asked about that one alone", asked.size() == 2 and str(asked[1][1]).contains("the build called \"Right Hand\"") and not str(asked[1][1]).contains("Left Hand"), asked.size())
	ok(at + ": no build in it: the wizard's words", texts(mq).contains("only half of one"), texts(mq).right(200))
	says = "{\"year\": \"2024\", \"species\": \"Orc\", \"levels\": [\"Rogue\", \"Rogue\"]}"
	await tap("Try again")
	await _wait(6)
	ok(at + ": written for the other year: made with it, and said", mq.page == "plan" and p.b.year == "2024" and p.b.name == "Right Hand" and texts(mq).contains("It's written for the 2024 rules"), [mq.page, p.b])
	mq.back()
	await _wait()
	await tap("2014")
	# Any page's link, and Stop while the wizard reads.
	type("BuildLink", " example.com/mine ")
	says = "wait"
	await tap("Read it")
	await _wait(4)
	ok(at + ": the wizard reads", texts(mq).contains("Your wizard is reading it"), texts(mq).right(200))
	_fits_width(at + ", reading")
	var asking = p._asking
	await tap("Stop")
	ok(at + ": Stop stops it", asking.stopped and not is_instance_valid(mq._win) and mq.page == "find" and p._doing.is_empty(), mq.page)
	says = "{\"levels\": [\"Artificer\"]}"
	await tap("Read it")
	await _wait(6)
	ok(at + ": a class the free rules don't have: said", texts(mq).contains("Artificer isn't a class in the free rules"), texts(mq).right(300))
	mq.back()
	await _wait()
	type("BuildLink", "http://localhost/x")
	p.fetch = p.Reader.fetch
	await tap("Read it")
	await _wait()
	ok(at + ": not a page on this computer", texts(mq).contains("home network can't be read"), texts(mq).right(300))
	mq.back()
	await _wait()
	_stand_in(p)
	await tap("Write my own")
	ok(at + ": their own starts empty, not from somebody's", p.b.levels.is_empty() and p.b.url == "" and texts(mq).contains("Your own build"), p.b)

func _run() -> void:
	var th := Themes.get_theme("obsidian")
	for sz in [Vector2i(412, 915), Vector2i(360, 640), Vector2i(1280, 800)]:
		var at := "%d wide" % sz.x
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
		_fits_width(at + ", the question")
		await _follow()
		await _find_one(at, sz)
		_fits_width(at + ", first class")
		await tap("Paladin")
		var p = mq.plan
		ok(at + ": Paladin 1, a species that suits it", p.b.levels == [{"class": "Paladin"}] and p.b.species == "Dragonborn", p.b)
		await tap("+ Paladin 2")
		await tap("+ Another class")
		_fits_width(at + ", another class")
		await tap("Monk")
		ok(at + ": Paladin 2 / Monk 1", p.b.levels.map(func(s): return s["class"]) == ["Paladin", "Paladin", "Monk"], p.b.levels)
		ok(at + ": the usual scores of a paladin don't allow a monk, and it says so", texts(mq).contains("Not allowed at level 3: Monk needs"), texts(mq).left(400))
		_fits_width(at + ", the plan")
		await tap("Set scores that fit")
		ok(at + ": now they do, with 27 points", texts(mq).contains("Allowed: 13 or more in STR, CHA, DEX and WIS.") and texts(mq).contains("27 of 27 points used") and _find("check_no", mq) == null, p.b.scores)
		for n in [2, 3, 4]:
			await tap("+ Monk %d" % n)
		# Level 2's fighting style: picked in its window; the list shows it.
		await tap("Level 2")
		_fits_width(at + ", level 2")
		await tap("Dueling")
		ok(at + ": Dueling, the window still open", p.b.levels[1].get("picks") == {"style": ["Dueling"]} and is_instance_valid(mq._win), p.b.levels[1])
		await tap("Done")
		ok(at + ": Dueling in the list", texts(mq).contains("Dueling, spells, Divine Smite"), texts(mq).left(900))
		# Level 6: +1 and +1, a third tap lets the first go, then a feat from a book.
		await tap("Level 6")
		var dex: int = Rules.compute(p.cache[4].ch).abilities.dex.score
		await tap("DEX %d" % dex)
		await tap("DEX %d → %d" % [dex, dex + 1])
		ok(at + ": +2 on one", p.b.levels[5].up == {"dex": 2}, p.b.levels[5])
		await tap("DEX %d → %d" % [dex, dex + 2])
		ok(at + ": tapped again: none", not p.b.levels[5].has("up"), p.b.levels[5])
		await tap("One from a rulebook")
		type("FeatName", "Mobile")
		mq.back()
		await _wait()
		ok(at + ": Back closes the window, the feat is kept and marked as a book's", p.b.levels[5].feat == "Mobile" and mq.page == "plan" and texts(mq).contains("Not in the free rules: Mobile."), [p.b.levels[5], mq.page])
		# Level 5: a subclass from a book.
		await tap("Level 5")
		await tap("One from a rulebook")
		type("SubName", "Way of Shadow")
		await tap("Done")
		ok(at + ": the subclass by its name", p.b.subs == {"Monk": "Way of Shadow"}, p.b.subs)
		_fits_width(at + ", the whole plan")
		# A level taken out, and one given to another class.
		await tap("+ Paladin 3")
		await tap("Level 7")
		await tap("Take it out")
		ok(at + ": out again", p.b.levels.size() == 6 and _find("Level 7", mq) == null, p.b.levels.size())
		await tap("SPECIES")
		await tap("Half-Elf")
		ok(at + ": a half-elf", p.b.species == "Half-Elf" and p.cache[0].ch.identity.species == "Half-Elf", p.b.species)
		await tap("ABILITY SCORES")
		_fits_width(at + ", scores")
		await tap("My dice")
		for i in 3:
			await tap("str +")
		await tap("Done")
		ok(at + ": their own dice are the plan's", int(p.b.scores.str) > 13 and mq.page == "plan" and p.cache[0].ch.made.scores.str == p.b.scores.str, [p.b.scores, mq.page])
		# Start at level 6: who they got, by the plan.
		await tap("Level")
		await tap("6")
		await tap("Start at level 6")
		ok(at + ": Paladin 2 / Monk 4", mq.page == "meet" and mq.hero.classes.map(func(c): return [c.name, int(c.level), c.subclass]) == [["Paladin", 2, null], ["Monk", 4, "Way of Shadow"]], [mq.page, mq.hero.get("classes")])
		ok(at + ": Dueling, Mobile", ["Dueling", "Mobile"].all(func(n): return mq.hero.features.any(func(f): return f.name == n)))
		_fits_width(at + ", meet")
		await tap("BACKGROUND")
		await tap("Farmhand")
		ok(at + ": its background is the plan's too", p.b.background == "Farmhand" and mq.hero.build.background == "Farmhand", p.b.background)
		mq.back()
		await _wait()
		ok(at + ": Back: the plan as it was", mq.page == "plan" and p.b.levels.size() == 6)
		await tap("Start at level 6")
		await tap("Play %s" % mq.hero.identity.name)
		ok(at + ": Play hands it over with its plan", got.size() == 1 and got[0].build.levels.size() == 6 and Build.rest(got[0]).is_empty(), got.size())
		mq.queue_free()
		await _wait()
	# The other year: a plan turned over keeps its levels, and what 2024 doesn't have is said.
	mq = Make.new().setup(th, "2014")
	mq.page = "how"
	mq.asks_how = true
	root.add_child(mq)
	await _wait()
	await _follow()
	await tap("Write my own")
	await tap("Barbarian")
	mq.plan.b.species = "Half-Orc"
	await tap("+ Barbarian 2")
	await tap("2024")
	ok("2024: two levels still, no half-orc there", mq.plan.b.year == "2024" and mq.plan.b.levels.size() == 2 and mq.plan.b.species != "Half-Orc" and texts(mq).contains("Half-Orc (the app uses"), mq.plan.b)
	mq.back()
	await _wait()
	ok("Back from the plan: find one, or go on with it", mq.page == "find" and texts(mq).contains("Go on with your plan"), mq.page)
	mq.back()
	await _wait()
	await tap("Quick character")
	await tap("Make my character")
	ok("a quick one after that has no plan", not mq.hero.has("build") and mq.hero.classes.size() == 1, mq.hero.get("build"))
	mq.queue_free()
	await _wait()
	# From the list: saved, and the plan with it.
	root.size = Vector2i(412, 915)
	var st = Storage.new("user://make_build_check")
	var ro = Roster.new().setup(st)
	var opened := []
	ro.open_character.connect(func(ch): opened.append(ch))
	root.add_child(ro)
	await _wait()
	ro.make_one()
	await _wait()
	mq = ro.find_child("MakeQuick", true, false)
	await tap("From D&D Beyond")
	ok("From D&D Beyond: the way in with a link", ro.find_child("MakeQuick", true, false) == null and texts(ro).contains("FROM D&D BEYOND"), texts(ro).left(300))
	ro.make_one()
	await _wait()
	mq = ro.find_child("MakeQuick", true, false)
	await _follow()
	await tap("Write my own")
	await tap("Rogue")
	await tap("+ Rogue 2")
	await tap("Start at level 1")
	await tap("Play %s" % mq.hero.identity.name)
	ok("saved with its plan: Rogue 2 is next", opened.size() == 1 and st.list().size() == 1 and Build.rest(st.get_character(str(opened[0].id))).size() == 1, opened.size())
	print("make_build: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
