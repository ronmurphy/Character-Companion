# The tools and instruments a player picks (core/maker.gd tool_asks), against the free rules: a bard's three,
# a monk's one, a 2014 dwarf's, a 2024 soldier's game, 2024's Skilled ("any combination of three skills or
# tools"), a 2014 rogue's Expertise with thieves' tools; a book's "one kind of"; then the windows that ask
# (the creator's, a build's, a level's) and the sheet's Training card, pressed as a player would.
# godot --headless --path . -s res://tests/tool_picks_check.gd   (all.sh gives it a HOME of its own)
extends SceneTree
const Maker := preload("res://core/maker.gd")
const Multi := preload("res://core/multiclass.gd")
const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const Build := preload("res://core/build_plan.gd")
const Checks := preload("res://core/checks.gd")
const Items := preload("res://core/srd_items.gd")
const BP := preload("res://core/book_page.gd")
const FillIn := preload("res://core/fill_in.gd")
const Tools := preload("res://core/agent_tools.gd")
const Make := preload("res://ui/make_quick.gd")
const Themes := preload("res://ui/themes.gd")

var fails := 0
var mq: Control

func ok(what: String, good: bool, got = null) -> void:
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _tools(ch: Dictionary) -> Array:
	return Rules.compute(ch).proficiencies.tools

# Without the background's (a 2024 one has a tool of its own).
func _own_tools(ch: Dictionary) -> Array:
	return _tools(ch).filter(func(x): return not x in ["Calligrapher's Supplies", "Thieves' Tools"])

func _has(ch: Dictionary, item: String) -> bool:
	return ch["items"].any(func(i): return str(i.name) == item)

func _make(y: String, cn: String, more := {}) -> Dictionary:
	return JSON.parse_string(JSON.stringify(Maker.make({"year": y, "class": cn, "id": "x"}.merged(more, true))))

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_names()
	_classes()
	_skilled()
	_expertise()
	_book()
	await _creator()
	await _sheet_and_level()
	await _build()
	print("tool_picks: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

func _names() -> void:
	ok("17 artisan's tools, 10 instruments, 4 games, 6 others", [Maker.ARTISAN.size(), Multi.INSTRUMENTS.size(), Maker.GAMES.size(), Maker.OTHER_TOOLS.size()] == [17, 10, 4, 6])
	for id in Maker.tools():
		ok("%s: an item the app has, by the name it's shown by" % id, str(Items.find(Rules.tool_name(id), "2024").get("name", "")) == Rules.tool_name(id), Rules.tool_name(id))
	ok("the apostrophes and the hyphen", [Rules.tool_name("poisoners-kit"), Rules.tool_name("disguise-kit"), Rules.tool_name("three-dragon-ante-set")] == ["Poisoner's Kit", "Disguise Kit", "Three-Dragon Ante Set"])

func _classes() -> void:
	for y in ["2014", "2024"]:
		var b := _make(y, "Bard")
		ok(y + " bard: the app's three, the lute in the pack", _own_tools(b) == ["Lute", "Flute", "Drum"] and _has(b, "Lute"), _tools(b))
		b = _make(y, "Bard", {"tools": {"class": ["viol", "horn", "smiths-tools"]}})
		ok(y + " bard: their own two, one more picked, not a smith's tools", _own_tools(b).size() == 3 and "Viol" in _tools(b) and "Horn" in _tools(b) and "Lute" in _tools(b), _tools(b))
		b = _make(y, "Bard", {"tools": {"class": ["viol", "horn", "shawm"]}, "carries": "horn"})
		ok(y + " bard: the horn they carry, and no lute", _has(b, "Horn") and not _has(b, "Lute") and not _has(b, "Viol"), b["items"].map(func(i): return i.name))
		b = _make(y, "Bard", {"tools": {"class": ["viol", "horn", "shawm"]}, "carries": "lute"})
		ok(y + " bard: carrying one they can't play: the last they picked", _has(b, "Shawm") and not _has(b, "Lute"), b["items"].map(func(i): return i.name))
		var m := _make(y, "Monk")
		ok(y + " monk: a flute until they pick", _own_tools(m) == ["Flute"], _tools(m))
		m = _make(y, "Monk", {"background": "Acolyte", "tools": {"class": ["woodcarvers-tools"]}})
		ok(y + " monk: artisan's tools in its place", "Woodcarver's Tools" in _tools(m) and not "Flute" in _tools(m), _tools(m))
		ok(y + " monk: 2024's kit has the one picked, 2014's has none", _has(m, "Woodcarver's Tools") == (y == "2024") and not _has(m, "Flute"), m["items"].map(func(i): return i.name))
		ok(y + ": not for a class that picks none", Maker.tool_asks(Maker.fill({"year": y, "class": "Wizard", "species": "Elf", "background": "Acolyte"})).is_empty())
	ok("2014 dwarf: smith's tools until they pick", "Smith's Tools" in _tools(_make("2014", "Cleric", {"species": "Dwarf"})))
	var d := _make("2014", "Monk", {"species": "Dwarf", "tools": {"species": ["masons-tools"], "class": ["masons-tools"]}})
	ok("2014 dwarf monk: mason's once, something else for the other", _tools(d).size() == 2 and "Mason's Tools" in _tools(d), _tools(d))
	d = _make("2014", "Cleric", {"species": "Dwarf", "tools": {"species": ["cooks-utensils"]}})
	ok("2014 dwarf: only the three the rules name", _tools(d) == ["Smith's Tools"], _tools(d))
	ok("2024 dwarf: none", _tools(_make("2024", "Fighter", {"species": "Dwarf", "background": "Criminal"})) == ["Thieves' Tools"])
	var s := _make("2024", "Fighter", {"species": "Orc", "background": "Soldier"})
	ok("2024 soldier: dice until they pick", _tools(s) == ["Dice Set"] and _has(s, "Dice Set"), _tools(s))
	s = _make("2024", "Fighter", {"species": "Orc", "background": "Soldier", "tools": {"background": ["dragonchess-set"]}})
	ok("2024 soldier: dragonchess, trained and in the pack", _tools(s) == ["Dragonchess Set"] and _has(s, "Dragonchess Set") and not _has(s, "Dice Set"), [_tools(s), s["items"].map(func(i): return i.name)])
	# Another species on a character already made: the class's pick stays, the new species' is another.
	var x := _make("2014", "Monk", {"species": "Human", "tools": {"class": ["smiths-tools"]}})
	Maker.change_species(x, {"species": "Dwarf"})
	ok("a monk with smith's tools becomes a dwarf: brewer's beside them", _tools(x).size() == 2 and "Smith's Tools" in _tools(x) and "Brewer's Supplies" in _tools(x) and x.made.tools["class"] == ["smiths-tools"], [_tools(x), x.made.tools])
	Maker.change_species(x, {"species": "Human"})
	ok("…and back: the dwarf's gone, the monk's stays", _tools(x) == ["Smith's Tools"], _tools(x))
	var old := _make("2014", "Bard")  # one made before the picks were kept
	old.made.erase("tools")
	old.made.erase("carries")
	Maker.change_species(old, {"species": "Dwarf"})
	ok("an older character changes species too", _tools(old) == ["Lute", "Flute", "Drum", "Smith's Tools"], _tools(old))

func _skilled() -> void:
	var h := _make("2024", "Fighter", {"species": "Human", "background": "Criminal", "feat": "Skilled"})
	ok("a 2024 human's Skilled: the app picks skills", h.made.free_skills.size() == 4 and _tools(h) == ["Thieves' Tools"], h.made.free_skills)
	h = _make("2024", "Fighter", {"species": "Human", "background": "Criminal", "feat": "Skilled", "free_skills": ["arcana", "lute", "poisoners-kit", "medicine"]})
	ok("…a skill and two tools, beside the human's own skill", h.made.free_skills == ["arcana", "lute", "poisoners-kit", "medicine"] and _tools(h) == ["Thieves' Tools", "Lute", "Poisoner's Kit"], [h.made.free_skills, _tools(h)])
	h = _make("2024", "Fighter", {"species": "Human", "background": "Criminal", "feat": "Skilled", "free_skills": ["lute", "drum", "horn"]})
	ok("…three tools: the human's own is a skill all the same", h.made.free_skills.size() == 4 and h.made.free_skills.slice(1) == ["lute", "drum", "horn"] and Rules.SKILLS.any(func(s): return s[0] == h.made.free_skills[0]), h.made.free_skills)
	h = _make("2024", "Fighter", {"species": "Human", "background": "Criminal", "feat": "Skilled", "free_skills": ["arcana", "thieves-tools", "medicine", "nature"]})
	ok("…not a tool they have already", h.made.free_skills.size() == 4 and not "thieves-tools" in h.made.free_skills, h.made.free_skills)
	h = _make("2024", "Fighter", {"species": "Human", "background": "Criminal", "feat": "Savage Attacker", "free_skills": ["lute"]})
	ok("a human without it: no tool", h.made.free_skills.size() == 1 and _tools(h) == ["Thieves' Tools"], h.made.free_skills)
	# At a level, and by a warlock's Lessons.
	var ch := _make("2024", "Fighter", {"species": "Orc", "background": "Criminal", "level": 3})
	var a: Dictionary = Maker.feat_asks(ch, "Skilled", {})[0]
	ok("at a level: skills first, then every tool but the one known", a.from.size() > 40 and not a.from[0].has("tool") and a.from[-1].get("tool", false) and a.from.any(func(e): return e.name == "Smith's Tools") and not a.from.any(func(e): return e.id == "thieves-tools"), a.from.size())
	ok("…the app's own three are skills", a.pick.size() == 3 and a.pick.all(func(p): return Rules.SKILLS.any(func(s): return s[0] == p)), a.pick)
	var was := JSON.stringify(ch.modifiers)
	LevelUp.apply(ch, 0, {"die": 6, "how": "avg", "feat": {"name": "Skilled", "text": ""}, "why": "Skilled", "picks": {"feat_skills": ["smiths-tools", "nature", "viol"]}})
	ok("…a skill and two tools on the sheet", "Smith's Tools" in _tools(ch) and "Viol" in _tools(ch) and Rules.compute(ch).skills.any(func(k): return k.id == "nature" and k.prof >= 1), _tools(ch))
	LevelUp.undo(ch, 0)
	ok("…taken back", JSON.stringify(ch.modifiers) == was, _tools(ch))
	var w := _make("2024", "Warlock", {"species": "Orc", "background": "Acolyte"})
	# The level's three stay when a human who had Skilled too becomes an orc.
	var hu := _make("2024", "Fighter", {"species": "Human", "background": "Criminal", "feat": "Skilled", "free_skills": ["arcana", "lute", "medicine", "drum"], "level": 3})
	LevelUp.apply(hu, 0, {"die": 6, "how": "avg", "feat": {"name": "Skilled", "text": ""}, "why": "Skilled", "picks": {"feat_skills": ["smiths-tools", "nature", "viol"]}})
	Maker.change_species(hu, {"species": "Orc"})
	var hs: Array = Rules.compute(hu).skills.filter(func(k): return k.prof >= 1).map(func(k): return k.id)
	ok("a level's Skilled stays when the human's goes", "Smith's Tools" in _tools(hu) and "Viol" in _tools(hu) and "nature" in hs and not "Lute" in _tools(hu) and not "Drum" in _tools(hu) and not "medicine" in hs, [_tools(hu), hs])
	Maker.level(w, {"class": "Warlock", "picks": {"invocations": ["Lessons of the First Ones"], "lessons": ["Skilled"], "lesson_skills": ["stealth", "herbalism-kit", "drum"]}}, false)
	ok("a warlock's Lessons: Skilled's tools too", "Herbalism Kit" in _tools(w) and "Drum" in _tools(w), _tools(w))
	# A build's page names them in plain words.
	var b: Dictionary = Build.clean({"year": "2024", "species": "Orc", "background": "Criminal", "levels": ["Fighter", "Fighter", "Fighter", {"class": "Fighter", "feat": "Skilled", "picks": {"feat_skills": ["Smith's Tools", "Animal Handling", "three-dragon ante set"]}}]}).build
	ok("a build's Skilled: tools and skills by their names", b.levels[3].picks.feat_skills == ["smiths-tools", "animal-handling", "three-dragon-ante-set"], b.levels[3].get("picks"))
	var made := Maker.make(Build.choices(b, {"name": "X", "id": "x", "level": 4}))
	ok("…on the character", "Smith's Tools" in _tools(made) and "Three-Dragon Ante Set" in _tools(made), _tools(made))

func _expertise() -> void:
	var r: Array = Maker.first_asks({"year": "2014", "class": "Rogue"}).filter(func(a): return a.key == "expertise")
	ok("a 2014 rogue's Expertise offers thieves' tools", r.size() == 1 and r[0].n == 2 and r[0].from.any(func(e): return e.id == "thieves-tools" and e.name == "Thieves' Tools") and not "thieves-tools" in r[0].pick, r)
	ok("…2024's doesn't", not Maker.first_asks({"year": "2024", "class": "Rogue"}).filter(func(a): return a.key == "expertise")[0].from.any(func(e): return e.id == "thieves-tools"))
	ok("…nor a 2014 bard's", not Maker.asks(_make("2014", "Bard", {"level": 2}), 0, 3).filter(func(a): return a.key == "expertise")[0].from.any(func(e): return e.id == "thieves-tools"))
	var plain := _make("2014", "Rogue", {"background": "Acolyte", "picks": {"expertise": ["stealth", "perception"]}})
	var ch := _make("2014", "Rogue", {"background": "Acolyte", "picks": {"expertise": ["stealth", "thieves-tools"]}})
	var lock := {"ability": "dex", "tool": "Thieves' Tools"}
	ok("…the proficiency bonus twice on a lock", int(Checks.player_bonus(ch, lock).bonus) == int(Checks.player_bonus(plain, lock).bonus) + 2 and Rules.compute(ch).toolExpertise == ["Thieves' Tools"], [Checks.player_bonus(ch, lock), Checks.player_bonus(plain, lock)])
	ok("…and only there", int(Checks.player_bonus(ch, {"ability": "dex", "tool": ""}).bonus) == int(Checks.player_bonus(plain, {"ability": "dex", "tool": ""}).bonus))
	var hand := {"ability": "dex", "skill": "sleight-of-hand", "tool": "Thieves' Tools"}
	ch.modifiers.append({"type": "proficiency", "subType": "sleight-of-hand"})
	ok("…with the skill beside it: the better of the two", int(Checks.player_bonus(ch, hand).bonus) == int(Checks.player_bonus(ch, lock).bonus), Checks.player_bonus(ch, hand))
	ok("…offered at 6 when it's not doubled yet, not when it is", Maker.asks(_make("2014", "Rogue", {"level": 5, "picks": {"expertise": ["stealth", "perception"]}}), 0, 6)[0].from.any(func(e): return e.id == "thieves-tools")
		and not Maker.asks(_make("2014", "Rogue", {"level": 5, "picks": {"expertise": ["stealth", "thieves-tools"]}}), 0, 6)[0].from.any(func(e): return e.id == "thieves-tools"))
	# A rogue as the second class: the tools it has just learned count (the fourth review, 2026-12-23).
	var two: Dictionary = Build.clean({"year": "2014", "species": "Human", "levels": ["Fighter", {"class": "Rogue", "picks": {"expertise": ["Athletics", "Thieves' Tools"]}}]}).build
	var walk: Array = Build.walk(two)
	var second := Maker.make(Build.choices(two, {"name": "X", "id": "x", "level": 2}))
	ok("…a rogue's as a second class, by a plan", two.levels[1].picks.expertise == ["athletics", "thieves-tools"] and not "expertise" in walk[1].open and Rules.compute(second).toolExpertise == ["Thieves' Tools"], [two.levels[1], walk[1].open, Rules.compute(second).get("toolExpertise")])
	var b: Dictionary = Build.clean({"year": "2014", "species": "Human", "levels": [{"class": "Rogue", "picks": {"expertise": ["Stealth", "Thieves' Tools"]}}]}).build
	ok("…a build's page may name it", b.levels[0].picks.expertise == ["stealth", "thieves-tools"], b.levels[0])
	var t := Tools.sheet_text(ch)
	ok("the wizard's sheet: tools, languages, what's doubled", t.contains("Tool proficiencies: Thieves' Tools (expertise)") and t.contains("Languages: Common") and t.contains("Stealth +7 (expertise)") and t.contains("Weapon proficiencies: "), t.left(900))

func _book() -> void:
	ok("a book's \"one type of\": the kind", ["One type of gaming set", "Artisan's tools of your choice", "musical instrument", "Thieves’ Tools"].map(func(x): return BP.tool_slug(x)) == ["gaming-set", "artisans-tools", "musical-instrument", "thieves-tools"],
		["One type of gaming set", "Artisan's tools of your choice", "musical instrument", "Thieves’ Tools"].map(func(x): return BP.tool_slug(x)))
	var bg := {"name": "Lamp Keeper", "year": "2024", "book": true, "line": "", "skills": ["history", "persuasion"], "tools": ["gaming-set"], "languages": 0, "abilities": ["str", "int", "cha"], "feat": "Skilled", "items": ["Gaming set", "Candle"], "gold": 9}
	var ch := _make("2024", "Bard", {"species": "Orc", "own_background": bg, "background": "Lamp Keeper", "tools": {"background": ["playing-card-set"], "class": ["horn", "viol", "drum"]}, "carries": "viol"})
	ok("a book's background: cards of their pick, in the pack too", "Playing Card Set" in _tools(ch) and _has(ch, "Playing Card Set") and not _has(ch, "Gaming set") and _has(ch, "Viol"), [_tools(ch), ch["items"].map(func(i): return i.name)])
	ok("…and its Skilled's three", ch.made.free_skills.size() == 3 and ch.made.free_skills.all(func(x): return Rules.compute(ch).skills.any(func(k): return k.id == x and k.prof >= 1)), ch.made.free_skills)
	var mine := _make("2024", "Bard", {"species": "Orc", "own_background": bg, "background": "Lamp Keeper", "free_skills": ["smiths-tools", "nature", "arcana"]})
	Maker.change_species(mine, {"species": "Dwarf"})
	ok("…that stay with another species", mine.made.free_skills == ["smiths-tools", "nature", "arcana"] and "Smith's Tools" in _tools(mine), mine.made.free_skills)
	# …one with a skill of its own to pick, too, and back.
	var elf := _make("2024", "Fighter", {"species": "Orc", "own_background": bg, "background": "Lamp Keeper", "skills": ["athletics", "acrobatics"], "free_skills": ["perception", "insight", "smiths-tools"]})
	Maker.change_species(elf, {"species": "Elf"})
	ok("…an elf's Keen Senses is one beside them", elf.made.free_skills.size() == 4 and elf.made.free_skills.slice(1) == ["perception", "insight", "smiths-tools"] and elf.made.free_skills[0] == "survival", [elf.made.free_skills, elf.made.skills])
	Maker.change_species(elf, {"species": "Orc"})
	ok("…and back", elf.made.free_skills == ["perception", "insight", "smiths-tools"], elf.made.free_skills)
	Maker.change_species(elf, {"species": "Human"})
	ok("…a human's own Skilled comes after", elf.made.free_skills.size() == 1 + 3 * Maker.skilled(elf.made) and elf.made.free_skills.slice(1, 4) == ["perception", "insight", "smiths-tools"], elf.made.free_skills)
	Maker.change_species(elf, {"species": "Orc"})
	ok("…and goes with the human", elf.made.free_skills == ["perception", "insight", "smiths-tools"], elf.made.free_skills)
	# Two of one kind, and one of either kind.
	var more := bg.merged({"tools": ["artisans-tools", "artisans-tools"], "items": ["Artisan's Tools", "Artisan's Tools"], "feat": "Alert"}, true)
	ch = _make("2024", "Fighter", {"species": "Orc", "own_background": more, "background": "Lamp Keeper", "tools": {"background": ["masons-tools"], "background2": ["smiths-tools"]}})
	ok("two kinds of artisan's tools: both in the pack", _has(ch, "Mason's Tools") and _has(ch, "Smith's Tools") and not _has(ch, "Artisan's Tools"), ch["items"].map(func(i): return i.name))
	var either := BP.tool_slug("One type of artisan’s tools or one musical instrument")
	ok("\"artisan's tools or one musical instrument\": either", either == "artisans-tools-or-musical-instrument" and BP.tool_slug(Rules.tool_name(either)) == either and Rules.tool_name(either) == "Artisan's Tools or Musical Instrument" and Maker.of_kind(either).size() == 27, [either, Rules.tool_name(either)])
	ch = _make("2024", "Fighter", {"species": "Orc", "own_background": more.merged({"tools": [either], "items": ["Musical Instrument"]}, true), "background": "Lamp Keeper", "tools": {"background": ["viol"]}})
	ok("…a viol, in the pack too", "Viol" in _tools(ch) and _has(ch, "Viol") and not _has(ch, "Musical Instrument"), [_tools(ch), ch["items"].map(func(i): return i.name)])
	# A book's species whose trait trains a tool and a skill: another for the monk's, and not the same skill twice.
	var kin := {"name": "Lampkin", "size": "Medium", "speed": 30, "up": {"dex": 2}, "languages": ["common"], "spells": [], "traits": [], "mods": [], "book": true, "year": "2014",
		"parts": [{"name": "Wick Craft", "mods": [{"type": "proficiency", "subType": "smiths-tools"}, {"type": "proficiency", "subType": "history"}], "resources": []}]}
	var f := Maker.fill({"year": "2014", "class": "Monk", "own_species": kin, "species": "Lampkin", "background": "Acolyte", "skills": ["history", "stealth"], "tools": {"class": ["smiths-tools"]}})
	ok("a trait's tool isn't picked again", f.tools["class"] != ["smiths-tools"] and f.tools["class"].size() == 1 and "smiths-tools" in Maker.tools_of(f), f.tools)
	ok("…nor its skill", "history" in Maker.fixed_skills(f) and not "history" in f.skills and f.skills.size() == 2, f.skills)

# ---------- the windows ----------

func _wait(n := 3) -> void:
	for i in n:
		await process_frame

func _shown(say: String, within: Node) -> Control:
	var hit: Control = null
	for x in within.find_children("*", "Control", true, false):
		if x.has_meta("say") and str(x.get_meta("say")) == say and x.is_visible_in_tree() and not x.is_queued_for_deletion():
			hit = x
	return hit

func _press(x: Control, what: String) -> void:
	ok("there's a \"%s\" to tap" % what, x != null)
	if x == null:
		return
	var p: Node = x.get_parent()
	while p != null:
		if p is ScrollContainer:
			p.ensure_control_visible(x)
			await _wait(2)
		p = p.get_parent()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = x.get_global_rect().get_center()
		ev.global_position = ev.position
		root.push_input(ev, true)
	await _wait(4)

func tap(say: String) -> void:
	await _press(_shown(say, mq), say)

func texts(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return str(l.text)))

func _fits(n: Control, what: String) -> void:
	var wide := n.find_children("*", "Control", true, false).filter(func(l): return l.is_visible_in_tree() and l.size.x > 0 and (l.get_global_rect().end.x > root.size.x + 1.0 or l.get_global_rect().position.x < -1.0))
	ok(what + ": nothing off the side", wide.is_empty(), wide.slice(0, 2).map(func(l): return [l.get("text"), l.get_global_rect()]))

func _open_make(size: Vector2i, c: Dictionary) -> void:
	if is_instance_valid(mq):
		mq.queue_free()
		await _wait()
	root.size = size
	root.content_scale_size = Vector2i.ZERO
	mq = Make.new().setup(Themes.get_theme("obsidian"), str(c.year))
	root.add_child(mq)
	mq.c = c
	mq.page = "meet"
	mq.show_page()
	await _wait()

func _creator() -> void:
	for size in [Vector2i(360, 640), Vector2i(1280, 800)]:
		var at := "%d wide" % size.x
		await _open_make(size, {"year": "2014", "class": "Bard", "species": "Dwarf", "name": "Nell", "level": 1})
		ok(at + ": the page says their tools", texts(mq).contains("TOOLS\nLute, Flute, Drum, Smith's Tools"), texts(mq))
		await tap("TOOLS")
		ok(at + ": a dwarf's one, a bard's three, the one in the pack", ["AS A DWARF: PICK 1", "AS A BARD: PICK 3", "THE ONE IN YOUR PACK"].all(func(x): return texts(mq._win).contains(x)), texts(mq._win))
		_fits(mq, at + ", the tools")
		await tap("Mason's Tools")
		await tap("Viol")  # four now: the lute, the oldest, lets go
		ok(at + ": the lute's not in the pack to pick any more", mq._win.find_children("*", "Label", true, false).filter(func(l): return str(l.text) == "Lute").size() == 1, texts(mq._win))
		await tap("Horn")  # …and the flute
		var pack: Array = mq._win.find_children("*", "Control", true, false).filter(func(x): return x.has_meta("say") and str(x.get_meta("say")) == "Horn")
		await _press(pack[-1], "Horn, in the pack")
		await tap("Done")
		ok(at + ": theirs", _tools(mq.hero) == ["Drum", "Viol", "Horn", "Mason's Tools"] and _has(mq.hero, "Horn") and not _has(mq.hero, "Lute"), [_tools(mq.hero), mq.hero["items"].map(func(i): return i.name)])
		ok(at + ": …on the page", texts(mq).contains("Drum, Viol, Horn, Mason's Tools") and texts(mq).contains("Horn, Entertainer's Pack"), texts(mq))
		# A monk: two kinds, each under its name.
		await _open_make(size, {"year": "2024", "class": "Monk", "species": "Orc", "background": "Soldier", "name": "Bo", "level": 1})
		await tap("TOOLS")
		ok(at + ": a soldier's games, a monk's two kinds", ["AS A SOLDIER: PICK 1", "Three-Dragon Ante Set", "AS A MONK: PICK 1", "Artisan's tools", "Instruments"].all(func(x): return texts(mq._win).contains(x)), texts(mq._win))
		_fits(mq, at + ", a monk's")
		await tap("Cook's Utensils")
		await tap("Playing Card Set")
		await tap("Done")
		ok(at + ": cook's utensils and cards, both in the pack", _tools(mq.hero) == ["Cook's Utensils", "Playing Card Set"] and _has(mq.hero, "Cook's Utensils") and _has(mq.hero, "Playing Card Set"), _tools(mq.hero))
	# 2014: a skill and a tool that came twice (SRD 5.1, page 60).
	var lock := {"name": "Lock Child", "line": "", "skills": ["perception", "stealth"], "tools": ["thieves-tools"], "languages": 0, "items": [], "gold": 0, "book": true}
	await _open_make(Vector2i(412, 915), {"year": "2014", "class": "Rogue", "species": "Elf", "own_background": lock, "background": "Lock Child", "name": "Ada", "level": 1})
	await tap("GOOD AT")
	ok("an elf's Perception and the background's: another skill", texts(mq._win).contains("PERCEPTION CAME TWICE: PICK ANOTHER INSTEAD"), texts(mq._win))
	_fits(mq, "a skill that came twice")
	await _press(mq._win.find_children("*", "Control", true, false).filter(func(x): return x.has_meta("say") and str(x.get_meta("say")) == "Religion" and not x.is_queued_for_deletion())[-1], "Religion")
	await tap("Done")
	ok("…theirs", mq.hero.made.free_skills == ["religion"], mq.hero.made.free_skills)
	await tap("TOOLS")
	ok("a rogue's thieves' tools and the background's: another tool", texts(mq._win).contains("THIEVES' TOOLS CAME TWICE: PICK ANOTHER INSTEAD"), texts(mq._win))
	_fits(mq, "a tool that came twice")
	await tap("Cook's Utensils")
	await tap("Done")
	ok("…theirs", _tools(mq.hero) == ["Thieves' Tools", "Cook's Utensils"], _tools(mq.hero))
	# A 2024 human's skill, and Skilled's three beside it.
	await _open_make(Vector2i(412, 915), {"year": "2024", "class": "Fighter", "species": "Human", "background": "Criminal", "feat": "Skilled", "name": "Ada", "level": 1})
	await tap("GOOD AT")
	ok("a human's one and Skilled's three, apart, the tools folded", ["AS A FIGHTER: PICK 2", "AS A HUMAN: PICK 1", "SKILLED: PICK 3 SKILLS OR TOOLS", "Or tools  ▾"].all(func(x): return texts(mq._win).contains(x)) and not texts(mq._win).contains("Brewer's Supplies"), texts(mq._win))
	await tap("Or tools  ▾")
	ok("…unfolded, by kind, without the one they have", ["Artisan's tools", "Brewer's Supplies", "Games", "Other tools"].all(func(x): return texts(mq._win).contains(x)) and not texts(mq._win).contains("Thieves' Tools"), texts(mq._win))
	_fits(mq, "Skilled's")
	var human: String = mq.hero.made.free_skills[0]
	var twice: Array = mq._win.find_children("*", "Control", true, false).filter(func(x): return x.has_meta("say") and str(x.get_meta("say")) == mq._title(human) and not x.is_queued_for_deletion())
	ok("…the human's own is dim in the fighter's and in Skilled's", twice.size() == 3 and twice[1].modulate.a == 1.0 and twice[0].modulate.a < 0.5 and twice[2].modulate.a < 0.5, twice.map(func(x): return x.modulate.a))
	await _press(twice[-1], "the same skill again")
	var done := _shown("Done", mq)
	ok("Done stays in sight under the long list", done != null and done.get_global_rect().end.y < root.size.y and not mq._win.get_meta("sc").is_ancestor_of(done))
	await tap("Brewer's Supplies")
	await tap("Disguise Kit")
	await tap("Done")
	ok("…two tools and a skill, the human's own as it was", mq.hero.made.free_skills.size() == 4 and mq.hero.made.free_skills[0] == human and mq.hero.made.free_skills.slice(2) == ["brewers-supplies", "disguise-kit"], mq.hero.made.free_skills)
	ok("…on the page", texts(mq).contains("Thieves' Tools, Brewer's Supplies, Disguise Kit"), texts(mq))
	await tap("TOOLS")
	ok("…its Change opens Skilled's, unfolded now", texts(mq._win).contains("SKILLED: PICK 3") and texts(mq._win).contains("Smith's Tools"), texts(mq._win))
	await tap("Close")
	# One with no pick to make: said, not asked. One with no tools: no line.
	await _open_make(Vector2i(412, 915), {"year": "2024", "class": "Rogue", "species": "Orc", "background": "Criminal", "name": "Cy", "level": 1})
	await tap("TOOLS")
	ok("a rogue's tools: nothing to change", mq._win == null and texts(mq).contains("TOOLS\nThieves' Tools"))
	await _open_make(Vector2i(412, 915), {"year": "2014", "class": "Fighter", "species": "Human", "name": "Di", "level": 1})
	ok("a fighter without tools: no line for them", not texts(mq).contains("TOOLS"))
	mq.queue_free()
	await _wait()

func _sheet_and_level() -> void:
	root.size = Vector2i(412, 915)
	var ch := _make("2024", "Fighter", {"species": "Orc", "background": "Criminal", "level": 3, "name": "Ed"})
	ch.identity["levelling"] = "milestone"
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await _wait(4)
	load("res://ui/level_up.gd").open_level(sh, 0)
	await _wait()
	var win: Node = root.find_child("LevelUpWindow", true, false)
	var chip: Array = win.find_children("*", "Label", true, false).filter(func(l): return str(l.text) == "Skilled")
	ok("level 4: Skilled's there to take", chip.size() == 1)
	await _tap_label(win, "Skilled")
	ok("…its tools folded", texts(win).contains("SKILLED: SKILLS OR TOOLS: PICK 3") and win.find_child("OrTools", true, false) != null and win.find_child("Pick_smiths-tools", true, false) == null, texts(win))
	await _press(win.find_child("OrTools", true, false), "Or tools")
	ok("…unfolded by kind", texts(win).contains("Artisan's tools") and win.find_child("Pick_smiths-tools", true, false) != null, texts(win))
	_fits(win, "the level's")
	await _press(win.find_child("Pick_smiths-tools", true, false), "Smith's Tools")
	await _press(win.find_child("HpAvg", true, false), "Average")
	await _press(win.find_child("LevelUpDo", true, false), "Level up")
	ok("…taken: smith's tools on the sheet", int(ch.classes[0].level) == 4 and "Smith's Tools" in _tools(ch), _tools(ch))
	var page := VBoxContainer.new()
	sh.s = Rules.compute(ch)
	sh._page_skills(page)
	root.add_child(page)
	await _wait()
	ok("the sheet's Skills tab: Training, with tools and languages", ["Training", "Tools · +2 to the check", "Languages", "Common"].all(func(x): return texts(page).contains(x)) and texts(page).contains("Smith's Tools"), texts(page).right(400))
	page.queue_free()
	sh.queue_free()
	await _wait()
	# By hand, a 2014 rogue as the second class: Expertise has the thieves' tools it brings.
	ch = _make("2014", "Fighter", {"species": "Human", "name": "Flo"})
	ch.identity["levelling"] = "milestone"
	sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await _wait(4)
	load("res://ui/level_up.gd").open_level(sh, 0)
	await _wait()
	win = root.find_child("LevelUpWindow", true, false)
	await _press(win.find_child("OtherClass", true, false), "Another class")
	await _press(win.find_child("Join_Rogue", true, false), "Rogue")
	ok("a rogue as a second class: thieves' tools to double", win.find_child("Pick_thieves-tools", true, false) != null, texts(win))
	sh.queue_free()
	await _wait()

func _tap_label(within: Node, text: String) -> void:
	for l in within.find_children("*", "Label", true, false):
		if str(l.text) == text and l.is_visible_in_tree():
			await _press(l, text)
			return
	ok("there's %s to tap" % text, false)

# A build's page: Skilled at 4, its tools behind a tap there too.
func _build() -> void:
	mq = Make.new().setup(Themes.get_theme("obsidian"), "2024")
	root.add_child(mq)
	await _wait()
	var b: Dictionary = Build.clean({"year": "2024", "name": "P", "species": "Orc", "background": "Criminal", "levels": ["Fighter", "Fighter", "Fighter", {"class": "Fighter", "feat": "Skilled"}]}).build
	mq.plan = load("res://ui/make_build.gd").new(mq)
	mq.plan.b = b
	mq.plan._level_win(3)
	await _wait()
	ok("a build's level: skills, the tools folded", texts(mq._win).contains("SKILLED: SKILLS OR TOOLS: PICK 3") and texts(mq._win).contains("Or tools  ▾") and not texts(mq._win).contains("Potter's Tools"), texts(mq._win))
	await tap("Or tools  ▾")
	await tap("Potter's Tools")
	ok("…one picked, in the plan", mq.plan.b.levels[3].get("picks", {}).get("feat_skills", []) == ["potters-tools"], mq.plan.b.levels[3])
	mq.queue_free()
	await _wait()
	ok("reached its end", true)
