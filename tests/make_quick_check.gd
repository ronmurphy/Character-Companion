# The quick character's pages (ui/make_quick.gd), pressed through the window as a player would: pick,
# Help me pick (taps and own words), the question between two, who they got, every line's window, Play
# (the character is saved and opened from the list). A phone's size and a tablet's.
# godot --headless --path . -s res://tests/make_quick_check.gd   (all.sh gives it a HOME of its own)
extends SceneTree
const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const Make := preload("res://ui/make_quick.gd")
const Roster := preload("res://ui/roster.gd")
const Storage := preload("res://core/storage.gd")
const Portraits := preload("res://core/portraits.gd")
const Rules := preload("res://core/engine.gd")
const BackRule := preload("res://ui/back_rule.gd")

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

func _run() -> void:
	var th := Themes.get_theme("obsidian")
	for sz in [Vector2i(412, 915), Vector2i(360, 640), Vector2i(1280, 800)]:
		var at := "%d wide" % sz.x
		root.size = sz
		root.content_scale_size = Vector2i.ZERO
		await _wait()
		var got := []
		mq = Make.new().setup(th, "2014")
		mq.made.connect(func(ch): got.append(ch))
		root.add_child(mq)
		await _wait()
		_fits_width(at + ", pick")
		ok(at + ": 12 classes", Make.FACE.keys().all(func(cn): return _find(cn, mq) != null))
		await tap("Fighter")
		ok(at + ": Fighter picked, a species that suits it", mq.c["class"] == "Fighter" and mq.c.species == "Human", mq.c)
		await tap("Dwarf")
		await tap("Wizard")
		ok(at + ": the species they chose stays with a new class", mq.c.species == "Dwarf" and mq.c["class"] == "Wizard", mq.c)
		await tap("Another name")
		var nm: String = mq.c.name
		await tap("Cleric")
		ok(at + ": and so does the name", mq.c.name == nm, [nm, mq.c.name])
		await tap("Level")
		await tap("3")
		ok(at + ": level 3", int(mq.c.level) == 3, mq.c.get("level"))
		await tap("2024")
		ok(at + ": 2024, a dwarf still", mq.c.year == "2024" and mq.c.species == "Dwarf", mq.c)
		await tap("2014")
		await tap("Half-Orc")
		await tap("2024")
		ok(at + ": a Half-Orc isn't in 2024's: one that suits the class", mq.c.species != "Half-Orc", mq.c.species)
		await tap("2014")
		# Help me pick: the user's own words.
		await tap("Not sure? Help me pick")
		_fits_width(at + ", help")
		await tap("Show me who fits")
		ok(at + ": nothing said: it says so", texts(mq).contains("Tell me what sounds fun"))
		await tap("Try again")
		var le: LineEdit = mq.find_child("OwnWords", true, false)
		le.text = "i want to be a friend to the animals"
		le.text_changed.emit(le.text)
		await tap("Show me who fits")
		ok(at + ": friend to the animals: Druid first, and a question", mq.page == "fits" and mq.fits.fits[0]["class"] == "Druid" and texts(mq).contains("With the animals"), texts(mq).left(200))
		_fits_width(at + ", fits")
		await tap("turn into one")
		ok(at + ": a druid who talks with animals", mq.page == "meet" and mq.hero.made["class"] == "Druid" and mq.hero.spells.any(func(s): return s.name == "Speak with Animals"), [mq.page, mq.c])
		ok(at + ": still level 3", int(mq.hero.classes[0].level) == 3)
		_fits_width(at + ", meet")
		BackRule.close_top(self)
		await _wait()
		ok(at + ": Back: the first page", mq.page == "pick", mq.page)
		# The windows of a fighter (2014) and a dragonborn, one by one.
		await tap("Not sure? Help me pick")
		await tap("Shoot from far away")
		await tap("Show me who fits")
		await tap("Fighter")
		ok(at + ": the bow", mq.hero.made.style == "Archery" and int(mq.hero.made.kit) == 2, mq.hero.made)
		await tap("SPECIAL")
		ok(at + ": SPECIAL reads the rules: Second Wind's words", texts(mq).contains("regain hit points equal to 1d10"), texts(mq).right(200))
		await tap("Close")
		await tap("FIGHTS WITH")
		_fits_width(at + ", the kits")
		await tap("A big sword")
		ok(at + ": a big sword instead", mq.hero["items"].any(func(i): return i.name == "Greatsword") and mq.hero.made.style == "Great Weapon Fighting", mq.hero.made.style)
		await tap("FIGHTING STYLE")
		await tap("Defense")
		ok(at + ": Defense: 1 more armor (16 + 1)", Rules.compute(mq.hero).armorClass.total == 17, Rules.compute(mq.hero).armorClass.total)
		await tap("GOOD AT")
		await tap("History")
		await tap("Done")
		ok(at + ": History picked, still two", "history" in mq.hero.made.skills and mq.hero.made.skills.size() == 2, mq.hero.made.skills)
		await tap("BACKGROUND")
		_fits_width(at + ", backgrounds")
		await tap("Farmhand")
		ok(at + ": a farmhand", mq.hero.identity.background == "Farmhand" and mq.hero.made.skills.size() == 2, [mq.hero.identity.background, mq.hero.made.skills])
		await tap("SPEAKS")
		await tap("Goblin")
		await tap("Done")
		ok(at + ": speaks Goblin, no more than before", "goblin" in mq.hero.made.languages, mq.hero.made.languages)
		await tap("ABILITY SCORES")
		_fits_width(at + ", scores")
		var before: Dictionary = mq.hero.made.scores.duplicate()
		await tap("str")
		await tap("dex")
		await tap("Done")
		ok(at + ": STR and DEX swapped", [mq.hero.made.scores.str, mq.hero.made.scores.dex] == [before.dex, before.str], mq.hero.made.scores)
		await tap("ABILITY SCORES")
		await tap("Roll")
		await tap("Done")
		ok(at + ": rolled: each 3 to 18, the best on STR", Make.AB.all(func(a): return int(mq.hero.made.scores[a]) >= 3 and int(mq.hero.made.scores[a]) <= int(mq.hero.made.scores.str)), mq.hero.made.scores)
		await tap("ABILITY SCORES")
		await tap("Points")
		await tap("str +")
		await tap("Done")
		ok(at + ": points: 27 spent, a 16th isn't for sale", int(mq.hero.made.scores.str) == 15, mq.hero.made.scores)
		await tap("ABILITY SCORES")
		await tap("My dice")
		await tap("str +")
		await tap("Done")
		ok(at + ": their own dice: 16", int(mq.hero.made.scores.str) == 16, mq.hero.made.scores)
		mq.back()
		await _wait()
		await tap("Dragonborn")
		await tap("Make my character")
		await tap("YOUR KIND OF DRAGONBORN")
		await tap("Blue · lightning")
		ok(at + ": a blue dragonborn", mq.hero.made.dragon == "Blue" and "Lightning" in Rules.compute(mq.hero).defenses.resistances, mq.hero.made.dragon)
		await tap("Play %s" % mq.hero.identity.name)
		ok(at + ": Play hands over the character", got.size() == 1 and got[0].made.dragon == "Blue", got.size())
		ok(at + ": with a face", Portraits.texture(str(got[0].id)) != null)
		mq.queue_free()
		await _wait()
	# 2024: the background's scores.
	mq = Make.new().setup(th, "2024")
	root.add_child(mq)
	await _wait()
	await tap("Barbarian")
	await tap("Make my character")
	await tap("ABILITY SCORES")
	await tap("STR +2, DEX +1")
	await tap("Done")
	ok("2024: +2 STR, +1 DEX from the background", mq.hero.made.up == {"str": 2, "dex": 1} and Rules.compute(mq.hero).abilities.str.score == 17, mq.hero.made.up)
	mq.queue_free()
	await _wait()
	# From the list: Add a character, Make a character, Play, and it's there.
	root.size = Vector2i(412, 915)
	var st = Storage.new("user://make_quick_check")
	var ro = Roster.new().setup(st)
	var opened := []
	ro.open_character.connect(func(ch): opened.append(ch))
	root.add_child(ro)
	await _wait()
	ro.show_add()
	await _wait()
	var one: Control = ro.find_child("MakeOne", true, false)
	ok("Make a character is in Add a character", one != null and one.is_visible_in_tree())
	one.get_parent().get_child(0)
	ro.make_one()
	await _wait()
	mq = ro.find_child("MakeQuick", true, false)
	ok("the first question: quick, or a build", mq.page == "how" and texts(mq).contains("Follow a build"), mq.page)
	await tap("Quick character")
	mq.back()
	await _wait()
	ok("Back: the question again", mq.page == "how", mq.page)
	await tap("Quick character")
	await tap("Rogue")
	await tap("Make my character")
	await tap("Play %s" % mq.hero.identity.name)
	ok("Play opens the sheet's character, saved", opened.size() == 1 and st.list().size() == 1 and st.list()[0].summary == "Rogue 1", [opened.size(), st.list()])
	ok("no question for a picture: it has a face", opened.size() == 1 and not opened[0].display.get("askPicture", false), opened[0].get("display") if opened.size() else null)
	print("make_quick: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
