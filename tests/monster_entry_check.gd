# A spell with an entry of its own in a stat block (core/monster_cast.gd entry(), legend(); ui/dm_cast.gd, ui/dm_card.gd):
# 2024's "Magic of the Spider Queen (Recharge 5–6). The drider casts Darkness, Faerie Fire, or Web", a dragon's "Fiery Rays"
# as a legendary action, 2014's imp that "magically turns invisible". Cast from the spells' box, or from the legendary list.
# With tests/monster_cast_check.gd's table and helpers. Through tests/all.sh (monster_entry): its own settings. -- OUT_DIR
extends "res://tests/monster_cast_check.gd"

const ENTRIES := 66

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_entries()
	await _table()
	net.fight.cur = "g1"
	mv._sync_turn()
	await _shared()
	await _its_d6()
	await _unseen()
	await _jumps()
	await _instead()
	await _legends()
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != ENTRIES:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ENTRIES is old)" % [ran, ENTRIES])
		failed += 1
	print("monster_entry: %d failed" % failed)
	quit(1 if failed else 0)

func owns(key: String, y: String) -> Array:
	return Cast.of(Monsters.stats(key, y)).filter(func(g): return g.has("own"))

func leg(key: String, n: String) -> Dictionary:
	for a in Monsters.stats(key, "2024").legendary:
		if str(a.name).begins_with(n):
			return Cast.legend(Monsters.stats(key, "2024"), a)
	return {}

# ---------- the stat block's words ----------

func _entries() -> void:
	var n := {}
	for y in ["2014", "2024"]:
		n[y] = [0, 0]
		for k in Monsters.all(y):
			var st := Monsters.stats(str(k), y)
			n[y][0] += owns(str(k), y).size()
			for a in st.get("legendary", []) if st.get("legendary") is Array else []:
				n[y][1] += int(Cast.legend(st, a).size() > 0)
	ok("2014: six that turn invisible. 2024: 31 entries, and 29 legendary actions", n == {"2014": [6, 0], "2024": [31, 29]}, n)
	var g: Dictionary = owns("drider", "2024")[0]
	ok("a drider's: three spells, a bonus action, back on a 5 or 6", names(g) == ["Darkness", "Faerie Fire", "Web"] and g.own == "bonus action" and g.kind == "recharge" and g.rc == 5 and g.back == "5–6", g)
	ok("…by its own numbers", g.spells.all(func(x): return x.dc == 14 and x.hit == 6), g.spells)
	ok("a cloaker's says no DC: 8 + its proficiency bonus + its Wisdom", owns("cloaker", "2024")[0].spells[0].dc == 13 and owns("cloaker", "2024")[0].spells[0].hit == 5, owns("cloaker", "2024"))
	g = owns("priest", "2024")[0]
	ok("a priest's Divine Aid: four, three times a day in all", g.kind == "day" and g.n == 3 and names(g) == ["Bless", "Dispel Magic", "Healing Word", "Lesser Restoration"] and g.spells.all(func(x): return x.use == "Divine Aid" and x.dc == 13), g)
	g = owns("mage", "2024")[1]
	ok("a mage's Protective Magic: a reaction, \"in response to\" left out", g.own == "reaction" and names(g) == ["Counterspell", "Shield"], g)
	g = owns("vampire-vampire", "2024")[0]
	ok("a vampire's Charm: 24 hours, and what else it says", g.spells[0].hours == 24 and str(g.spells[0].words).begins_with("The Charmed target is a willing recipient") and Cast.action(g.spells[0], "2024").rec.secs == 86400, g)
	ok("…it says nothing of casting it again", not str(Cast.action(g.spells[0], "2024").rec.get("note", "")).contains("Cast again") and str(one("dryad", "2024", "Charm Monster").rec.note).contains("Cast again, it ends."), [Cast.action(g.spells[0], "2024").rec, one("dryad", "2024", "Charm Monster").get("rec")])
	ok("an ice devil's Wall of Ice, level 8, with no words said", owns("ice-devil", "2024")[0].spells[0].lv == 8 and owns("ice-devil", "2024")[0].spells[0].mute == true and not owns("drider", "2024")[0].spells[0].mute)
	g = leg("ancient-copper-dragon", "Mind Jolt")
	ok("a dragon's legendary Mind Spike: level 5, its Spellcasting's DC 21, once a round", names(g) == ["Mind Spike"] and g.spells[0].lv == 5 and g.spells[0].dc == 21 and g.once == true and g.cost == 1, g)
	ok("…Cloaked Flight: on itself, and it flies", leg("adult-blue-dragon", "Cloaked Flight").spells[0].itself == true and leg("adult-blue-dragon", "Cloaked Flight").spells[0].words == "It can fly up to half its Fly Speed.", leg("adult-blue-dragon", "Cloaked Flight"))
	ok("no spell: Pounce, a Multiattack, a pit fiend's Hellfire", leg("adult-red-dragon", "Pounce").is_empty() and owns("pit-fiend", "2024").is_empty() and owns("adult-red-dragon", "2024").is_empty() and owns("goblin", "2024").is_empty())
	var conc := func(k: String, y: String) -> Array: return Monsters.conc_spells(Monsters.stats(k, y), y)
	ok("what it may concentrate on has them too", ["Darkness", "Faerie Fire", "Web"].all(func(x): return x in conc.call("drider", "2024")) and conc.call("adult-white-dragon", "2024") == ["Fear"] and conc.call("stone-golem", "2024") == ["Slow"] and conc.call("imp", "2014") == ["Invisibility"], [conc.call("drider", "2024"), conc.call("adult-white-dragon", "2024"), conc.call("stone-golem", "2024")])
	ok("…each once", Monsters.all("2024").keys().all(func(k): return conc.call(str(k), "2024").all(func(x): return conc.call(str(k), "2024").count(x) == 1)))
	var rows := DmCard._acts(Monsters.stats("drider", "2024")).map(func(a): return str(a.name))
	ok("the card has no second row for it", not rows.any(func(x): return str(x).contains("Spider Queen")) and rows.size() > 0, rows)

# ---------- its uses ----------

func _shared() -> void:
	fresh("priest", "2024")
	level_tap("own:Divine Aid")
	ok("its box: the four", buttons() == ["Bless, level 1", "Dispel Magic, level 3", "Healing Word, level 1", "Lesser Restoration, level 2"], buttons())
	await press("Bless, level 1")
	ok("Bless: one of its three, and it concentrates", used("Divine Aid") == 1 and net.conc_of("g1") == "Bless", [gob.day, net.conc_of("g1")])
	var b := box()
	ok("…two left, on each of them", words(b).filter(func(w): return str(w).contains("2 of 3 left today")).size() == 4 and has_word(words(b), "Divine Aid 2/3"), words(b))
	b.free()
	await press("Healing Word, level 1")
	await press("Healing Word, level 1")
	ok("three in all: none left for any", used("Divine Aid") == 3 and buttons().is_empty(), [gob.day, buttons()])
	await child_tap("TakeBack")
	ok("the last one taken back", used("Divine Aid") == 2 and buttons().size() == 4, gob.day)

func _its_d6() -> void:
	fresh("drider", "2024")  # (all it has: open)
	await press("Web, level 2")
	mv.area_place._finish({"origin": Vector2(10, 10)})  # (where the DM puts it)
	await _frames()
	ok("a drider's Web: spent, and it concentrates", Fight.entry(net.fight, "g1").get("spent", {}).size() == 1 and net.conc_of("g1") == "Web" and buttons().is_empty(), [Fight.entry(net.fight, "g1"), buttons()])
	ok("…the save its Web asks is said (its lines: tests/monster_zones_check.gd)", state().lines.any(func(l): return str(l[0]).begins_with("The turn order asks: as a turn starts in it or one comes in: DC 14 DEX")), state().lines)
	ok("…its Darkness and Faerie Fire with it", DmCast._left(mv, gob, state(), owns("drider", "2024")[0]) == 0)
	var b := box()
	ok("…back on a 5 or 6", has_word(words(b), "Used · 5–6"), words(b))
	b.free()
	var back := Fight.turn_start(Fight.entry(net.fight, "g1"), func(): return 5)
	ok("…a 5 as its turn starts", back.size() == 1 and back[0].back == true and buttons().size() == 3, [back, buttons()])
	net.fight.round = int(net.fight.round) + 1

# ---------- unseen ----------

# What it's Invisible by: {} when it isn't.
func inv() -> Dictionary:
	var e := Fight.entry(net.fight, "g1")
	return e.get("by_spell", {}).get("Invisible", {"spell": "nothing"}) if has_cond("g1", "Invisible") else {}

func _unseen() -> void:
	fresh("imp", "2024")
	ok("an imp: its only spell, open at once", buttons() == ["Invisibility, level 2"], buttons())
	gob["hide"] = true
	await press("Invisibility, level 2")
	ok("Invisible, held by its concentration", inv().get("spell") == "Invisibility" and net.conc_of("g1") == "Invisibility", [inv(), net.conc_of("g1")])
	ok("…with no words spoken: still hidden", gob.get("hide", false) == true and not has_word(state().lines.map(func(l): return l[0]), "spoken words"), state().lines)
	gob.erase("hide")
	await child_tap("TakeBack")
	ok("taken back: seen again, nothing kept up", inv().is_empty() and net.conc_of("g1") == "", [inv(), net.conc_of("g1")])
	fresh("green-hag")
	level_tap("own:Invisible Passage")
	net.combat_log = []
	await press("Invisibility, level 2")
	ok("2014's hag: Invisible by her Invisible Passage", inv().get("spell") == "Invisible Passage" and net.conc_of("g1") == "Invisible Passage", [inv(), net.conc_of("g1")])
	ok("…which is no spell cast: History", net.combat_log.any(func(e): return str(e.get("text", "")) == "Vex turns invisible") and not net.combat_log.any(func(e): return str(e.get("text", "")).contains("casts")), net.combat_log)
	ok("…it ends as she attacks", DmCard.shown(mv, gob, "attack") == "Invisible Passage" and inv().is_empty() and net.conc_of("g1") == "", [inv(), net.conc_of("g1")])

# ---------- where it goes, and what it takes ----------

func _jumps() -> void:
	fresh("cloud-giant", "2024")
	mv.monster_turn = {}
	level_tap("own:Misty Step")
	await press("Misty Step, level 2")
	ok("a cloud giant's Misty Step: its squares light, 30 ft", mv.token_jump_now().get("id") == "g1" and int(mv.token_jump_now().ft) == 30 and has_word(state().lines.map(func(l): return l[0]), "up to 30 ft away"), [mv.token_jump, state().lines])
	await child_tap("TakeBack")
	ok("…taken back: they're out, so a walk counts its feet", mv.token_jump_now().is_empty(), mv.token_jump)
	mv.token_jump = {}
	fresh("night-hag", "2024")
	level_tap("own:Nightmare Haunting")
	var b0 := box()
	ok("a night hag's Dream: only on the Ethereal Plane, said on its row", has_word(words(b0), "While on the Ethereal Plane."), words(b0))
	ok("…and the save it asks later", has_word(words(b0), "save later: DC 14 WIS"), words(b0))
	b0.free()
	fresh("cultist-fanatic", "2024")
	level_tap("own:Spiritual Weapon")
	var b := box()
	ok("a fanatic's Spiritual Weapon: a bonus action", has_word(words(b), "bonus action"), words(b))
	b.free()

# 2024's dragons: "It can replace one attack with a use of Spellcasting to cast …".
func _instead() -> void:
	fresh("adult-blue-dragon", "2024")
	mv.monster_turn = {}
	level_tap("will")
	await press("Shatter, level 2")
	var done: Array = mv.monster_turn.get("done", [])
	ok("a dragon's Shatter is one of its attacks this turn", done.size() == 1 and done[0].did == "cast" and str(done[0].a).begins_with("Shatter"), done)
	await press("Detect Magic, level 1")
	ok("…a Detect Magic isn't", mv.monster_turn.done.size() == 1, mv.monster_turn.done)
	var p: Control = DmCard.turn_panel(mv, gob)
	ok("…its turn's list says so", words(p.find_child("Done1", true, false)) == ["1st · Shatter, level 2:", "cast"], words(p.find_child("Done1", true, false)))
	p.free()
	mv.monster_turn = {}
	await _swaps()
	mv.monster_turn = {}

func _act(n: String) -> Dictionary:
	return Monsters.of(gob).actions.filter(func(a): return str(a.name).begins_with(n))[0]

func _over(a: Dictionary) -> bool:
	return DmCard.over_stop(mv, gob, Monsters.of(gob), a)

func _do(n: String) -> void:
	DmCard._roll(Monsters.of(gob), _act(n), mv, state(), gob)

# One swap a turn, a breath counted too, and one attack too many held once (the user, 2026-12-30: "the dragon actions and
# shatter needs to be updated").
func _swaps() -> void:
	var tr := func(k: String): return Monsters.trades(Monsters.stats(k, "2024"))
	ok("what a silver dragon may do in place of an attack", tr.call("adult-silver-dragon") == {"most": 1, "costs": 1, "uses": ["paralyzing breath"], "spells": ["ice knife"], "cast": false}, tr.call("adult-silver-dragon"))
	ok("…a young brass's breath takes two, a naga may swap any, an oni casts any", tr.call("young-brass-dragon").costs == 2 and tr.call("guardian-naga").most == 0 and tr.call("oni").cast and tr.call("chimera").uses == ["fire breath"], [tr.call("young-brass-dragon"), tr.call("guardian-naga"), tr.call("oni"), tr.call("chimera")])
	ok("…a goblin or a 2014 dragon none", Monsters.trades(Monsters.stats("goblin-warrior", "2024")).is_empty() and Monsters.trades(Monsters.stats("adult-blue-dragon", "2014")).is_empty())
	fresh("adult-blue-dragon", "2024")
	await _frames()
	mv.monster_turn = {"key": "k1", "id": str(gob.id), "moved": 0}
	level_tap("will")
	await press("Shatter, level 2")
	var n := func() -> Array: return DmCard.attack_count(mv, gob)
	ok("Shatter: one of its three", n.call() == [1, 3], n.call())
	await press("Shatter, level 2")
	ok("…a second one is held", n.call() == [1, 3], mv.monster_turn.get("done"))
	await press("Shatter, level 2")
	ok("…the same tap again casts it", n.call() == [2, 3], mv.monster_turn.get("done"))
	await child_tap("TakeBack")
	ok("…taken back: one again", n.call() == [1, 3], mv.monster_turn.get("done"))
	ok("two Rends beside it", not _over(_act("Rend")))
	_do("Rend")
	ok("…the second", not _over(_act("Rend")))
	_do("Rend")
	ok("…a third is held, once", n.call() == [3, 3] and _over(_act("Rend")) and not _over(_act("Rend")), n.call())
	fresh("adult-silver-dragon", "2024")
	await _frames()
	mv.monster_turn = {"key": "k2", "id": str(gob.id), "moved": 0}
	_do("Paralyzing Breath")
	ok("a silver dragon's breath: one of its three", n.call() == [1, 3] and mv.monster_turn.done[0].did == "used", mv.monster_turn.get("done"))
	ok("…no Ice Knife besides", _over({"name": "Ice Knife", "spell": true, "hit": 11}))
	ok("…but a Hold Monster is no swap", not _over({"name": "Hold Monster", "spell": true}))
	fresh("young-brass-dragon", "2024")
	await _frames()
	mv.monster_turn = {"key": "k3", "id": str(gob.id), "moved": 0}
	_do("Rend")
	_do("Rend")
	ok("a young brass, two Rends: its breath takes two, so it's held", _over(_act("Sleep Breath")))

# ---------- its legendary actions ----------

func legs() -> Control:
	return DmCard._legendary(mv, gob, Monsters.of(gob), state())

func leg_tap(n: String, what := "LegUse") -> bool:
	var v := legs()
	for c in v.find_children(what, "Control", true, false):
		if what != "LegUse" or has_word(words(c.get_parent().get_parent()), n):
			tap(c)
			await _frames()
			v.free()
			return true
	v.free()
	return false

func leg_words(n: String) -> Array:
	var v := legs()
	var got := []
	for r in v.get_children():
		if n in words(r):
			got = words(r)
	v.free()
	return got

func _legends() -> void:
	fresh("adult-red-dragon", "2024")
	net.fight.cur = "eri"
	mv._sync_turn()
	var e: Callable = func() -> Dictionary: return Fight.entry(net.fight, "g1")
	e.call().erase("leg")
	e.call().erase("leg_once")
	ok("Fiery Rays, in its legendary actions: what it casts, its rays", has_word(leg_words("Fiery Rays"), "Scorching Ray, level 2 · +12 to hit, 3 rays"), leg_words("Fiery Rays"))
	var hit_: bool = await leg_tap("Fiery Rays")
	ok("used: one of its three, once a round, the first ray rolled", hit_ and int(e.call().leg) == 1 and e.call().leg_once.size() == 1 and state().send.size() > 0 and state().cast_more.left == 2, [e.call(), state()])
	ok("…a next ray, and why it can't be used again", "Next ray (2 left)" in leg_words("Fiery Rays") and "Used this round" in leg_words("Fiery Rays"), leg_words("Fiery Rays"))
	await leg_tap("", "NextRay")
	await leg_tap("", "NextRay")
	ok("…two more, for the same action", int(e.call().leg) == 1 and not has_word(leg_words("Fiery Rays"), "Next ray") and "Used this round" in leg_words("Fiery Rays"), [e.call(), leg_words("Fiery Rays")])
	ok("…its way back is there, not in the spells' box", not shown("LastCast"))
	await leg_tap("", "TakeBack")
	ok("taken back: the action too, and it may be used again", int(e.call().leg) == 0 and e.call().leg_once.is_empty() and not "Used this round" in leg_words("Fiery Rays"), e.call())
	await leg_tap("Fiery Rays")
	level_tap("will")
	ok("a ray used, two left: its own Scorching Ray isn't those", state().cast_more.left == 2 and "Scorching Ray, level 2" in buttons() and not shown("NextRay"), [state().get("cast_more"), buttons()])
	net.fight.cur = "g1"
	mv._sync_turn()
	await press("Scorching Ray, level 2")
	ok("…on its own turn it casts it anew: three rays, one rolled", state().cast_more.left == 2 and state().cast_more.of == "" and net.combat_log.filter(func(l): return str(l.get("text", "")).contains("casts Scorching Ray")).size() == 2 and shown("NextRay"), [state().get("cast_more"), net.combat_log.map(func(l): return l.get("text", ""))])
	net.fight.round += 1
	mv._sync_turn()
	ok("…a round later the ones left are gone", not shown("NextRay") and "Scorching Ray, level 2" in buttons(), buttons())
	net.fight.round -= 1
	net.fight.cur = "eri"
	mv._sync_turn()
	fresh("adult-blue-dragon", "2024")
	await leg_tap("Cloaked Flight")
	ok("Cloaked Flight: Invisible, and it may fly", inv().get("spell") == "Invisibility" and has_word(state().lines.map(func(l): return l[0]), "It can fly up to half its Fly Speed."), [inv(), state().lines])
	ok("…at nobody, though it fights Eri, and nothing of higher slots", state().lines.any(func(l): return str(l[0]) == "Invisibility") and not has_word(state().lines.map(func(l): return l[0]), "Higher-Level"), state().lines)
	await leg_tap("", "TakeBack")
	fresh("adult-silver-dragon", "2024")
	await leg_tap("Chill")
	ok("a silver dragon's Chill: Hold Monster, DC 19 WIS to ask for", state().send.dc_n == 19 and state().send.dc_ab == "WIS" and net.conc_of("g1") == "Hold Monster", [state().get("send"), net.conc_of("g1")])
