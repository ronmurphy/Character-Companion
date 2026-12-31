# The second reader's list of 2026-12-29, the character's part: Find Steed's steed (its own saves, its paladin's aura, its
# opportunity attack, its slam's bonus, a mastiff's Bite, a tired rider, a word when it's too small), then subclasses missed,
# slots, once-a-day spells and gear. Both years. Through tests/all.sh (duet30_char): its own settings. -- OUT_DIR
extends "res://tests/ride_check.gd"

const SaveEdge := preload("res://core/save_edge.gd")
const AfterHit := preload("res://core/after_hit.gd")
const OppCard := preload("res://ui/opp_card.gd")
const LevelUp := preload("res://core/level_up.gd")
const LevelWin := preload("res://ui/level_up.gd")
const Build := preload("res://core/build_plan.gd")
const DUET := 156

func _run() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_block()
	for y in ["2014", "2024"]:
		await _aura(y)
		await _loose(y)
		await _tired(y)
	_slam()
	_bite()
	await _bitten()
	_small()
	for y in ["2014", "2024"]:
		_late_sub(y)
		_late_hunter(y)
	_late_dragon()
	await _late_window()
	await _late_asked()
	_slots_half()
	_pdf_often()
	_gift()
	_dryad()
	_hover()
	_kits()
	await _endless()
	_texts()
	if ran != DUET:
		print("FAIL %d checks ran, not %d: one crashed on the way (or DUET is old)" % [ran, DUET])
		failed += 1
	print("duet30_char: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the steed ----------

func _steed_tok(y: String, art: String) -> Dictionary:
	return {"id": "sd1", "name": "Otherworldly Steed (Fey)" if y == "2024" else "%s (Fey steed)" % art.capitalize(), "of": "d1", "steed": true, "art": art, "hp": 25, "hp_max": 25, "ac": 12, "c": 3, "r": 3}

# Its saves: 2024's one stat block for every look, 2014's animal with an Intelligence of 6 at the least.
func _block() -> void:
	for look in ["camel", "dire-wolf", "elk", "warhorse"]:
		var st := Monsters.of(_steed_tok("2024", look))
		var b := ["dex", "con", "wis", "str", "int", "cha"].map(func(a): return Monsters.save_bonus(st, a))
		ok("2024 steed, a %s's look: the steed's own saves" % look, b == [1, 2, 1, 4, -2, -1], b)
	var elk := Monsters.of(_steed_tok("2014", "elk"))
	ok("2014 elk steed: Intelligence 6, the rest the elk's", int(elk.abilities[3]) == 6 and Monsters.save_bonus(elk, "int") == -2 and Monsters.save_bonus(elk, "str") == 3, elk.get("abilities"))
	ok("…a wild elk keeps its 2", int(Monsters.stats("elk", "2014").abilities[3]) == 2)
	for y in ["2014", "2024"]:
		var made := Steed.make(hero("Paladin", 5, [], y), "elk", "Fey", 2, 6)
		var st := Monsters.of(_steed_tok(y, "elk").merged({"name": made.name}, true))
		ok(y + ": a cast one's name tells its year", Monsters.save_bonus(st, "dex") == (1 if y == "2024" else 0) and int(st.abilities[3]) == 6, [made.name, st.get("abilities")])

func _aura(y: String) -> void:
	await _paladin(y)
	_my_tok()["aura"] = [3, 10, ["Frightened"]]
	var got := SaveEdge.aura_on(net, _its_tok())
	ok(y + ": its paladin's Aura of Protection is on the steed's saves", got == 3, got)
	ok(y + ": …Aura of Courage too", "Frightened" in str(Monsters.now(net, _its_tok()).get("cond_immune", "")), Monsters.now(net, _its_tok()).get("cond_immune"))
	_its_tok().c = int(_my_tok().c) + 9
	ok(y + ": …45 ft away: neither", SaveEdge.aura_on(net, _its_tok()) == 0 and not "Frightened" in str(Monsters.now(net, _its_tok()).get("cond_immune", "")))
	await _player_done()

# Nobody on it: a reaction of its own, asked on its player's device, with its own attacks.
func _loose(y: String) -> void:
	await _paladin(y)
	var its := _its_tok()
	its.merge({"c": 8, "r": 5, "reacts": true}, true)
	_my_tok().merge({"c": 2, "r": 5}, true)
	var wolf: Dictionary = me.maps[0].tokens[1]
	wolf.merge({"c": 9, "r": 5}, true)
	var left := func() -> Array:
		var stop: Dictionary = Opp.leaving(net, me.maps[0], wolf, Vector2i(9, 5), Vector2i(12, 5), {"mon": true}).stop
		return U.ag(stop, "foes").map(func(f): return [str(f.foe.id), str(f.dev)])
	ok(y + ": a wolf leaves a riderless steed's reach: its player is asked", left.call() == [["sd1", net.my_id()]], left.call())
	its.erase("reacts")
	ok(y + ": …with an older app on their phone, nobody is", left.call().is_empty(), left.call())
	its["reacts"] = true
	_my_tok().merge({"c": 8, "r": 5}, true)
	ok(y + ": …ridden, it's not the steed that's asked", not left.call().any(func(x): return x[0] == "sd1"), left.call())
	var own_ = _my_tok().get("owner")
	_my_tok().erase("owner")
	ok(y + ": …nor when the rider's token only says it's mine (the host's own)", _my_tok().get("me") == true and not Opp.loose(me.maps[0].tokens, its, net.my_id()) and not left.call().any(func(x): return x[0] == "sd1"), [_my_tok(), left.call()])
	if own_ != null:
		_my_tok()["owner"] = own_
	_my_tok().merge({"c": 2, "r": 5}, true)
	its["hp"] = 0
	ok(y + ": …nor at 0 hit points", left.call().is_empty())
	its["hp"] = 25
	its.erase("reacts")
	net.summon_put("sd1", "Steed", 8, 5, "", {"steed": true, "art": "warhorse", "hp": 25, "hp_max": 25, "ac": 12})
	ok(y + ": …put on the map by this app: it can be asked", _its_tok().get("reacts") == true, _its_tok())
	var told: Array = Array(str(load("res://core/dm_tools.gd").table_text(me)).split("\n")).filter(func(l): return "- Steed at" in l)
	ok(y + ": …the DM's wizard reads its AC", told.size() == 1 and "AC 12" in told[0], told)
	# The player's card. Their own reaction is another matter.
	var q := {"id": "o1", "mover": "Wolf", "mover_id": "w1", "foe": "Steed", "foe_id": "sd1", "from_dev": "dmdev", "at": [9, 5]}
	net.reaction_used = true
	var c = OppCard.open(self, net, q.duplicate(true))
	await _frames(2)
	var all := " ".join(_labels(c).map(func(l): return str(l.text))) if c != null else ""
	ok(y + ": its card: the steed's reach, its reaction, its attack", c != null and "your steed's reach" in all and "Its reaction" in all and ("Otherworldly Slam" if y == "2024" else "Hooves") in all, all)
	if c != null:
		c._answer(false)
	await _frames(2)
	Steed.react(net, true)
	var r2 = OppCard.open(self, net, q.duplicate(true).merged({"id": "o2"}, true))
	ok(y + ": …used this round: not asked", r2 == null)
	if r2 != null:
		r2._answer(false)
	_my_turn()
	ok(y + ": …back on their next turn", not Steed.reacted(net))
	Steed.ride(me, true)
	var r3 = OppCard.open(self, net, q.duplicate(true).merged({"id": "o3"}, true))
	ok(y + ": …ridden: not asked", r3 == null)
	if r3 != null:
		r3._answer(false)
	await _player_done()

# A rider worn out (2014's Exhaustion 5: speed 0) still gets carried; a held one doesn't.
func _tired(y: String) -> void:
	await _paladin(y, true)
	Play.set_exhaustion(me, 5)
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	net.role = "guest"
	net._dm = "dmdev"
	net.map_in = true
	Image.create(300, 300, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	me.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	var wide = load("res://ui/map_view.gd").new().setup(me, ui.t)
	root.add_child(wide)
	var up = load("res://ui/table_map.gd").new()
	up.t = ui.t
	root.add_child(up)
	await _frames()
	up._start(net, false)
	ok(y + ": Exhaustion 5, riding: the steed's 60 ft, on both maps", [_left(), wide.my_feet_left(true)] == [60, 60] and "60 ft left" in up._pic.banner, [_left(), wide.my_feet_left(true), up._pic.banner])
	Play.set_condition(me, "Grappled", true)
	up._start(net, false)
	ok(y + ": …held: neither goes", [_left(), wide.my_feet_left(true)] == [0, 0] and up._pic.banner == "Grappled: you can't move", [_left(), wide.my_feet_left(true), up._pic.banner])
	wide.queue_free()
	up.queue_free()
	net.role = "host"
	Play.set_condition(me, "Grappled", false)
	Steed.ride(me, false)
	if y == "2014":
		ok("2014: …off it, their own speed is 0", Steed.stuck(me) == "Exhaustion 5", Steed.stuck(me))
	await _player_done()

# 2024: "Bonus equals your spell attack modifier": today's, and the paladin's own.
func _slam() -> void:
	var ch := hero("Paladin", 5, [], "2024")
	Steed.start(ch, Steed.make(ch, "elk", "Fey", 2, 5), "sd1")
	var cast := [{"className": "Paladin", "attack": 7}, {"className": "Sorcerer", "attack": 9}]
	ok("2024: the slam goes by the paladin's spell attack as it is now", Steed.attacks(ch, cast).map(func(a): return int(a.hit)) == [7], Steed.attacks(ch, cast))
	ok("…not a paladin's (Magical Secrets): the best there is", Steed.spell_hit(cast.slice(1)) == 9 and Steed.spell_hit([], 5) == 5)

# 2014: what a form's attack says besides its damage.
func _bite() -> void:
	var ch := hero("Paladin", 5, [], "2014")
	Steed.start(ch, Steed.make(ch, "mastiff", "Fey", 2, 5), "sd1")
	Steed.of(ch).attacks = [{"name": "Bite", "hit": 3, "dice": "1d6+1", "type": "piercing"}]  # an older build's
	var a: Dictionary = Steed.attacks(ch, [])[0]
	ok("2014 mastiff: its Bite says the save", int(a.get("dc", 0)) == 11 and "STR save, DC 11" in Steed.attack_line(a) and "Prone" in Steed.attack_line(a), a)
	Steed.start(ch, Steed.make(ch, "elk", "Fey", 2, 5), "sd1")
	var h: Array = Steed.attacks(ch, []).filter(func(x): return x.name == "Hooves")
	ok("2014 elk: its Hooves, at a Prone creature only", h.size() == 1 and "Prone creature only" in Steed.attack_line(h[0]), Steed.attacks(ch, []))

# …and the DM's card is told to ask for it.
func _bitten() -> void:
	await _paladin("2014")
	Steed.start(me, Steed.make(me, "mastiff", "Fey", 2, 5), "sd1")
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	net.role = "guest"
	net._dm = "dmdev"
	net.aim_my_token("w1")
	var got := {}
	for i in 40:  # (till it isn't a 1)
		net._out.clear()
		mv.steed_attack(Steed.attacks(me, [])[0], true)
		await _frames(3)
		var l := attacks_in(sent(net))
		if l.size() and l[0].get("after") is Dictionary:
			got = l[0].after
			break
	ok("2014 mastiff: the hit sent to the DM carries the save", U.ag(got, "do").map(func(x): return [x.get("p"), int(x.get("dc", 0))]) == [["Bite", 11]], got)
	ok("…a Strength save, and Prone when it fails", AfterHit.SAVE.Bite == "str" and AfterHit.COND.get("Bite") == "Prone")
	net.role = "host"
	await _player_done()

# The owner's word, 2026-12-30: too small a form is said, never refused.
func _small() -> void:
	var ch := hero("Paladin", 5, [], "2014")
	ch.identity["size"] = "Medium"
	ok("2014, Medium: a mastiff is too small to ride, a warhorse isn't", Steed.small(ch, "mastiff") == "mastiff" and Steed.small(ch, "warhorse") == "", [Steed.small(ch, "mastiff"), Steed.small(ch, "warhorse")])
	ch.identity["size"] = "Small"
	ok("…a Small rider's fits", Steed.small(ch, "mastiff") == "", Steed.small(ch, "mastiff"))
	ok("…2024's is Large, whatever it looks like", Steed.small(hero("Paladin", 5, [], "2024"), "mastiff") == "")

# ---------- a subclass not picked at its level ----------

# To level `last`, the subclass taken at the first level it's offered from `at` on.
func _levelled(y: String, cn: String, at: int, last: int) -> Dictionary:
	var ch := Maker.make({"year": y, "class": cn, "species": "Human", "level": 1})
	while int(ch.classes[0].level) < last:
		var p := LevelUp.plan(ch, 0)
		var c := {"die": LevelUp.average(int(p.die)), "how": "avg", "text": ""}
		if p.choose_sub.size() and int(p.to) >= at:
			c["sub"] = str(p.choose_sub[0].name)
		LevelUp.apply(ch, 0, c)
	return ch

# What it has, to lay beside another's.
func _whole(ch: Dictionary) -> Dictionary:
	var m: Array = ch.modifiers.map(func(x): return "%s %s %s" % [x.type, x.subType, x.get("value")])
	var f: Array = ch.features.filter(func(x): return not Maker.HUNTER["2014"].values().any(func(v): return v.has(x.name)) and not str(x.name).ends_with(" feature")).map(func(x): return "%s (%s)" % [x.name, x.source])
	var sp: Array = ch.spells.filter(func(x): return x.get("alwaysPrepared", false)).map(func(x): return str(x.name))
	var r: Array = ch.resources.map(func(x): return "%s %s" % [x.name, x.get("max")])
	for l in [m, f, sp, r]:
		l.sort()
	return {"mods": m, "features": f, "spells": sp, "uses": r, "sub": ch.classes[0].subclass, "hp": int(Rules.compute(ch).hitPoints.max)}

func _late_sub(y: String) -> void:
	for cn in Maker.classes(y):
		var on_time := _levelled(y, cn, 1, 11)
		var late := _levelled(y, cn, 11, 11)
		var a := _whole(on_time)
		var b := _whole(late)
		var off := []
		for k in a:
			if a[k] != b[k]:
				off.append([k, a[k].filter(func(x): return not x in b[k]), b[k].filter(func(x): return not x in a[k])] if a[k] is Array else [k, a[k], b[k]])
		ok("%s %s: the subclass picked at 11 brings all it would have at its own level" % [y, cn], off.is_empty(), off)
		var rec: Dictionary = late.levelUps[-1]
		LevelUp.undo(late, 0)
		if rec.has("sub_set"):  # (2014's clerics, sorcerers and warlocks have theirs from the start)
			ok("%s %s: …and that level taken back, it's asked again" % [y, cn], late.classes[0].subclass == null and LevelUp.plan(late, 0).choose_sub.size() > 0 and not late.features.any(func(f): return str(f.source).begins_with(str(rec.sub_set))), late.classes)

# Hunter picked at 5, or at 11: what it asks from the levels before is filed with that level, so it goes with it (the review, 2026-12-30).
func _late_hunter(y: String) -> void:
	var due := func(c: Dictionary) -> Array: return Maker.hunter_due(c).map(func(d): return "%s %d" % [d.name, d.lv])
	var has_ := func(c: Dictionary, n: String) -> bool: return c.features.any(func(f): return str(f.name) == n)
	var ch := _levelled(y, "Ranger", 5, 5)
	ok(y + " Ranger 5, Hunter picked now: Hunter's Prey is still to ask", due.call(ch) == ["Hunter's Prey 3"], due.call(ch))
	Maker.hunter_take(ch, Maker.hunter_due(ch)[0], "Colossus Slayer")
	ok(y + ": …Colossus Slayer, filed with level 5, whose picks stay its own", has_.call(ch, "Colossus Slayer") and due.call(ch).is_empty() and ch.levelUps[-1].features.any(func(f): return str(f.name) == "Colossus Slayer") and not ch.levelUps.any(func(r): return U.dg(r, "picks").has("hunter")), ch.levelUps.map(func(r): return [r.to, U.dg(r, "picks")]))
	LevelUp.undo(ch, 0)
	ok(y + ": …that level taken back, it's gone", int(ch.classes[0].level) == 4 and not has_.call(ch, "Colossus Slayer"), ch.features.map(func(f): return f.name))
	LevelUp.apply(ch, 0, {"die": 6, "how": "avg", "text": "", "sub": "Hunter"})
	ok(y + ": …picked again, it's asked again", due.call(ch) == ["Hunter's Prey 3"], due.call(ch))
	ch = _levelled(y, "Ranger", 3, 3)  # (as one from before the app asked)
	for l in [ch.features, ch.levelUps[-1].features]:
		for f in l.filter(func(f): return Maker.HUNTER[y][3].has(str(f.name))):
			l.erase(f)
	var d: Array = Maker.hunter_due(ch)
	if d.size():
		Maker.hunter_take(ch, d[0], "Colossus Slayer")
	ok(y + ": picked at its own level, it's that level's", U.dg(ch.levelUps[-1], "picks").get("hunter", []).size() == 1 and int(ch.levelUps[-1].to) == 3 and due.call(ch).is_empty(), [d, ch.levelUps[-1].get("picks")])

# A 2014 sorcerer joined at 1 with no origin, Draconic picked at 2: the same for Dragon Ancestor.
func _late_dragon() -> void:
	var ch := _levelled("2014", "Fighter", 3, 3)
	LevelUp.apply(ch, 0, {"die": 4, "how": "avg", "text": "", "join": "Sorcerer"})
	var p := LevelUp.plan(ch, 1)
	LevelUp.apply(ch, 1, {"die": 4, "how": "avg", "text": "", "sub": str(p.choose_sub[0].name) if p.choose_sub.size() else ""})
	var due: Array = Maker.hunter_due(ch)
	ok("a sorcerer 2, Draconic picked now: which dragon is still to ask", due.size() == 1 and due[0].name == "Dragon Ancestor" and int(ch.classes[1].level) == 2, [p.choose_sub, due, ch.classes])
	if due.size():
		Maker.hunter_take(ch, due[0], "White")
	var on: bool = ch.features.any(func(f): return str(f.name).begins_with("Dragon Ancestor: "))
	LevelUp.undo(ch, 1)
	ok("…White, and gone with that level", on and not ch.features.any(func(f): return str(f.name).begins_with("Dragon Ancestor: ")), ch.features.map(func(f): return f.name))

# In the level-up window: asked as it closes, not when the sheet is next opened.
func _late_asked() -> void:
	var ch := _levelled("2014", "Ranger", 99, 4)
	var sh := _sheet_for(ch)
	await _frames(6)
	sh._hunter_later[str(ch.get("id", ""))] = true  # (closed once before)
	LevelWin.open_level(sh, 0)
	await _frames()
	for n in ["Sub_Hunter", "HpAvg", "LevelUpDo"]:
		tap(root.find_child(n, true, false))
		await _frames()
	await _frames(4)
	var said := _said_in(sh)
	ok("Hunter picked at 5: Hunter's Prey is asked as the window closes", str(ch.classes[0].subclass) == "Hunter" and "Hunter's Prey · which one?" in said and "It comes with your subclass, from level 3." in said, [ch.classes, said.right(500)])
	for l in _labels(sh):
		if str(l.text) == "Horde Breaker":
			_press_up(l)
			break
	await _frames(4)
	ok("…answered: on the sheet", ch.features.any(func(f): return str(f.name) == "Horde Breaker") and Maker.hunter_due(ch).is_empty(), ch.features.map(func(f): return f.name))
	sh.queue_free()
	await _frames()

func _said_in(n: Node) -> String:
	return " | ".join(_labels(n).map(func(l): return str(l.text)))

func _late_window() -> void:
	var ch := _levelled("2024", "Fighter", 99, 4)
	ok("2024 Fighter 4 made with no subclass", ch.classes[0].subclass == null and LevelUp.total(ch) == 4)
	var sh := _sheet_for(ch)
	await _frames(6)
	LevelWin.open_level(sh, 0)
	await _frames()
	var win := root.find_child("LevelWin", true, false) if root.find_child("LevelWin", true, false) != null else root
	ok("…the level-up window at 5 offers it", win.find_child("Sub_Champion", true, false) != null, _said_in(win).left(600))
	tap(win.find_child("Sub_Champion", true, false))
	await _frames()
	ok("…tapped: Champion 3's features", "Improved Critical" in _said_in(win), _said_in(win).left(900))
	tap(win.find_child("Sub_Champion", true, false))
	await _frames()
	tap(win.find_child("HpAvg", true, false))
	await _frames()
	tap(win.find_child("LevelUpDo", true, false))
	await _frames()
	ok("…not picked: the level goes on all the same", int(ch.classes[0].level) == 5 and ch.classes[0].subclass == null, ch.classes)
	sh.queue_free()
	await _frames()
	# The plan's page: the same, and the scores are their own (Gauntlets of Ogre Power show 19).
	ch.items.append({"id": "g", "name": "Gauntlets of Ogre Power", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true,
		"modifiers": [{"type": "set", "subType": "strength-score", "value": 19}]})
	ch["build"] = Build.blank("2024")
	ch.build.levels = [1, 2, 3, 4, 5, 6].map(func(_i): return {"class": "Fighter"})
	var own := int(Rules.own_scores(ch).str)
	var q: Control = load("res://ui/make_quick.gd").new().setup_plan(Themes.get_theme("obsidian"), ch)
	root.add_child(q)
	await _frames()
	var plan = q.plan
	var row: Dictionary = Build.walk(plan.b, plan.cache, 6, ch)[5]
	var kids: Array = plan._sub_part(5, row)
	ok("…the build's page at 6 asks too", kids.any(func(k): return "Champion" in _said_in(k)), row)
	var step: Dictionary = plan.b.levels[5]
	var asi: Array = plan._asi_part(5, row, step)
	ok("the build's page raises their own STR %d, not the gauntlets' 19" % own, asi.any(func(k): return "STR %d" % own in _said_in(k)) and own < 18, asi.map(_said_in))
	for i in 2:
		asi = plan._asi_part(5, row, step)
		var chip: Control = null
		for k in asi:
			for l in _labels(k):
				if str(l.text).begins_with("STR "):
					chip = l
			if chip == null:
				k.free()
		var top := chip
		while top.get_parent() != null:
			top = top.get_parent()
		root.add_child(top)
		_press_up(chip)
		top.queue_free()
	ok("…+2 can be planned", U.dg(step, "up") == {"str": 2}, step)
	q.queue_free()
	await _frames()

# ---------- slots of two casting classes ----------

func _std(x) -> Array:
	return U.ag(x, "standard").map(func(r): return int(r.max)) if x is Dictionary else ["?"]

func _slots_half() -> void:
	var sc := func(d: int) -> Dictionary: return {"ability": "cha", "pact": false, "slotRow": [4, 2, 0, 0, 0, 0, 0, 0, 0], "multiclassDivisor": d, "multiclassRoundUp": false}
	for y in ["2014", "2024"]:
		var ch := hero("Paladin", 5, [], y)
		ch.meta["source"] = "dndbeyond-pdf"
		ch.classes = [{"name": "Paladin", "level": 5, "hitDie": 10, "spellcasting": sc.call(1)}, {"name": "Sorcerer", "level": 1, "hitDie": 6, "spellcasting": sc.call(1)}]
		var got := _std(LevelUp.slots_for(ch))
		ok(y + ": a PDF's paladin 5 with a sorcerer 1: half the paladin's levels", got == ([4, 2] if y == "2014" else [4, 3]), got)
		ch.classes[0].name = "Fighter"
		ch.classes[0]["subclass"] = "One from a book"
		ok(y + ": …a subclass's spells from a PDF: the app doesn't know, and says so", LevelUp.slots_for(ch) == null, LevelUp.slots_for(ch))
		ch.meta.source = "dndbeyond"
		ch.classes[0].spellcasting = sc.call(3)
		got = _std(LevelUp.slots_for(ch))
		ok(y + ": …from D&D Beyond itself: as it says", got == [3], got)
	# D&D Beyond's link: a 2014 ranger 1 has no slots yet.
	var rules := {"multiClassSpellSlotDivisor": 2, "multiClassSpellSlotRounding": 1, "levelSpellSlots": [[0, 0], [0, 0], [2, 0], [3, 0], [3, 0], [4, 2]]}
	var one := func(n: String, lv: int) -> Dictionary: return {"level": lv, "definition": {"name": n, "canCastSpells": true, "hitDice": 10, "spellRules": rules, "spellCastingAbilityId": 6}}
	for pair in [[5, 1, [4, 2]], [5, 2, [4, 2]], [1, 1, []]]:
		var d := {"id": 1, "name": "X", "race": {}, "stats": [], "classes": [one.call("Paladin", pair[0]), one.call("Ranger", pair[1])]}
		var got: Dictionary = load("res://core/import_ddb.gd").convert(d)
		var ch: Dictionary = got.get("character", got)
		ok("2014 paladin %d / ranger %d from the link: %s" % pair, _std(ch.get("spellSlots")) == pair[2], ch.get("spellSlots"))

# ---------- a PDF's spells from a species or a feat ----------

const Pdf := preload("res://core/import_pdf.gd")

func _pdf_often() -> void:
	var row := func(n: String, src: String, lv := 1) -> Dictionary: return {"name": n, "level": lv, "source": src, "usesSlot": false, "uses": null, "alwaysPrepared": true, "prepared": true}
	var say := func(n: String, kind: String, text: String, of := "") -> Dictionary: return {"name": n, "kind": kind, "source": of, "description": "<p>%s</p>" % text}
	# As a sheet saved before has it: opened, it's put right.
	var ch := hero("Warlock", 5, [], "2024")
	ch.meta["source"] = "dndbeyond-pdf"
	ch.identity["species"] = "Elf"
	ch.features = [say.call("Elven Lineage", "species", "You are part of a lineage."), say.call("High Elf", "option", "", "Elven Lineage"), say.call("Eldritch Invocations", "class", "Once per long rest, a thing."),
		say.call("Magic Initiate", "feat", "You can cast it once without a spell slot, and you regain the ability to cast it in that way when you finish a Long Rest.")]
	ch.spells = [row.call("Misty Step", "Elven Lineage", 2), row.call("Prestidigitation", "Elven Lineage", 0), row.call("Mage Armor", "Eldritch Invocations"), row.call("Bless", "Magic Initiate"), row.call("Shield", "Magic Initiate").merged({"uses": {"max": 1, "used": 1, "reset": "long"}}, true)]
	var sh := _sheet_for(ch)
	var u: Array = ch.spells.map(func(x): return [int(x.uses.max), int(x.uses.used), x.uses.reset] if x.uses is Dictionary else null)
	ok("2024 PDF: a High Elf's Misty Step and a feat's Bless once a long rest; a cantrip and an invocation at will; a spent one as it was", u == [[1, 0, "long"], null, null, [1, 0, "long"], [1, 1, "long"]], u)
	ch.spellSlots = {"pact": null, "standard": [{"level": 2, "max": 1, "used": 0}]}
	var got := [Play.cast(ch, 0), Play.cast(ch, 0), Play.cast(ch, 0)]
	ok("…cast: free, then a slot, then no more", got == [2, 2, -1] and int(ch.spellSlots.standard[0].used) == 1, got)
	Play.long_rest(ch)
	ok("…back after a long rest", int(ch.spells[0].uses.used) == 0)
	sh.free()
	var old := hero("Fighter", 5, [], "2014")
	old.meta["source"] = "dndbeyond-pdf"
	old.identity["species"] = "Tiefling"
	old.features = [say.call("Infernal Legacy", "species", "Words."), say.call("Fey Step", "species", "Once per short rest, you can cast the misty step spell."), say.call("Odd Gift", "feat", "You can cast jump at will."), say.call("Dumb Gift", "feat", "You know a spell.")]
	old.spells = [row.call("Hellish Rebuke", "Infernal Legacy"), row.call("Misty Step", "Fey Step", 2), row.call("Jump", "Odd Gift"), row.call("Bane", "Dumb Gift")]
	var untold := []
	var n := Pdf.spell_uses(old, untold)
	ok("2014 PDF: Infernal Legacy once a long rest, one by its own words once a short one; what nobody says stays at will, and is said", n == 2 and old.spells.map(func(x): return x.uses.reset if x.uses is Dictionary else null) == ["long", "short", null, null] and untold == ["Bane"], [n, old.spells, untold])
	ok("…Hellish Rebuke at level 2", Play.cast(old, 0) == 2 and Play.cast(old, 0) == -1)
	# A 2014 feat whose words let slots cast it too (the review, 2026-12-30), and one's that only speak of slots.
	var feat := hero("Sorcerer", 5, [], "2014")
	feat.meta["source"] = "dndbeyond-pdf"
	feat.features = [say.call("Fey Gift", "feat", "You learn the misty step spell. You can cast it without expending a spell slot. Once you cast it in this way, you can't do so again until you finish a long rest: you regain the ability to do so when you finish a long rest. You can also cast these spells using spell slots you have of the appropriate level."),
		say.call("Shy Gift", "feat", "You can cast the bless spell without using spell slots. You regain the ability to do so when you finish a long rest.")]
	feat.spells = [row.call("Misty Step", "Fey Gift", 2), row.call("Bless", "Shy Gift")]
	feat.spellSlots = {"pact": null, "standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 1, "used": 0}]}
	Pdf.spell_uses(feat)
	got = [Play.cast(feat, 0), Play.cast(feat, 0), Play.cast(feat, 0)]
	ok("2014 PDF: a feat's Misty Step free, then with a slot, as its words say", got == [2, 2, -1] and int(feat.spellSlots.standard[1].used) == 1, [got, feat.spells[0].uses])
	got = [Play.cast(feat, 1), Play.cast(feat, 1)]
	ok("…one whose words don't: once, and no slot", got == [1, -1] and int(feat.spellSlots.standard[0].used) == 0, [got, feat.spells[1].uses])
	var link := hero("Fighter", 5, [], "2014")
	link.meta["source"] = "dndbeyond"
	link.features = old.features
	link.spells = [row.call("Misty Step", "Fey Step", 2)]
	ok("…one from the link is as D&D Beyond sends it", Pdf.spell_uses(link) == 0)

# ---------- the smaller ones ----------

const SpellList := preload("res://core/spell_list.gd")
const Cast := preload("res://core/monster_cast.gd")
const SrdItems := preload("res://core/srd_items.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

# A sheet that keeps the buttons it's asked with.
class Asked:
	var ch := {}
	var s := {}
	var t: Dictionary = Themes.get_theme("obsidian")
	var got := []
	func _info_sheet(_name: String, _col: Color, _text: String, btns: Array) -> void:
		got = btns

# A spell the DM gives a wizard, past the picks: the next level's two are both there.
func _gift() -> void:
	for y in ["2014", "2024"]:
		var ch := Maker.make({"year": y, "class": "Wizard", "species": "Human", "level": 5})
		var left := func() -> int:
			var c := SpellList.caster(ch, "Wizard")
			return int(c.spells[1]) - int(c.spells[0])
		var free: String = ["Haste", "Fly", "Slow"].filter(func(n): return not SpellList.have(ch, "Wizard").has(n.to_lower()))[0]
		var was: int = left.call()
		var r := SpellList.add(ch, "Wizard", free, "gift")
		ok(y + ": a gift in the book takes no pick", r.ok and was == 0 and left.call() == 0, [r, was, left.call()])
		LevelUp.apply(ch, 0, {"die": 4, "how": "avg", "text": ""})
		ok(y + ": …at the next level: two", left.call() == 2, left.call())
	var who := Asked.new()
	who.ch = Maker.make({"year": "2024", "class": "Wizard", "species": "Human", "level": 5})
	var win = load("res://ui/spell_add.gd").new()
	win.h = who
	win.cls = "Wizard"
	win._add("Haste", 3)
	ok("…the window's Free button gives it so", who.got.filter(func(b): return b[0] == "Free").map(func(b): return b[2].get_bound_arguments()) == [["Haste", "gift"]], who.got)

func _dryad() -> void:
	var hit := {}
	for g in Cast.of(Monsters.stats("dryad", "2024")):
		for x in g.spells:
			if x.name == "Charm Monster":
				hit = Cast.action(x, "2024")
	ok("2024 dryad: its Charm Monster lasts 24 hours, and is said to", int(U.dg(hit, "rec").get("secs", 0)) == 86400 and "24 hours" in str(U.dg(hit, "rec").get("note", "")), hit.get("rec"))
	ok("…anyone else's an hour", int(MS.spell("Charm Monster", "2024", 4, true).secs) == 3600)

func _hover() -> void:
	for x in [["2024", "Air", false], ["2024", "Fire", true], ["2014", "Air", true]]:
		var ch := hero("Fighter", 5, [], x[0])
		ch["items"] = [{"id": "r", "name": "Ring of Elemental Command (%s)" % x[1], "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true, "own": true}]
		ok("%s Ring of Elemental Command (%s): %s" % [x[0], x[1], "may fall" if x[2] else "hovers, no fall to ask about"], TurnDue.aloft(ch, {"mode": "fly"}) == x[2])

func _kits() -> void:
	var worn := func(c: Dictionary) -> Array:
		var ch := Maker.make({"year": "2014", "species": "Human"}.merged(c))
		return ch["items"].filter(func(i): return i.get("armor") is Dictionary and i.armor.type != "shield").map(func(i): return str(i.name))
	ok("2014 cleric: scale mail, chain mail (a Life cleric's trained) or leather", [0, 1, 2].map(func(k): return worn.call({"class": "Cleric", "kit": k})) == [["Scale Mail"], ["Chain Mail"], ["Leather Armor"]], [0, 1, 2].map(func(k): return worn.call({"class": "Cleric", "kit": k})))
	ok("…of a domain from a book: no chain mail", worn.call({"class": "Cleric", "kit": 1, "sub": "A book's Domain"}) == ["Scale Mail"], worn.call({"class": "Cleric", "kit": 1, "sub": "A book's Domain"}))
	ok("2014 ranger: leather, or scale mail", [0, 1].map(func(k): return worn.call({"class": "Ranger", "kit": k})) == [["Leather Armor"], ["Scale Mail"]])
	var q: Control = load("res://ui/make_quick.gd").new().setup(Themes.get_theme("obsidian"), "2014")
	root.add_child(q)
	for sub in ["", "A book's Domain"]:
		q.hero = Maker.make({"year": "2014", "species": "Human", "class": "Cleric", "sub": sub})
		q._kit_win()
		var said := _said_in(q)
		ok("the window offers %s" % ("all three" if sub == "" else "the two they may wear"), ("Chain mail, a mace" in said) == (sub == "") and "Leather armor, a mace" in said, said.left(500))
		q._close_win()
	q.free()

func _endless() -> void:
	var ch := Maker.make({"year": "2014", "species": "Human", "class": "Barbarian", "level": 19})
	var p := LevelUp.plan(ch, 0)
	ok("2014 barbarian 20: Rages unlimited, in the level-up's words", p.extra.any(func(x): return "Rages 6 → unlimited" in x), p.extra)
	LevelUp.apply(ch, 0, {"die": 7, "how": "avg", "text": ""})
	var q: Control = load("res://ui/make_quick.gd").new().setup(Themes.get_theme("obsidian"), "2014")
	root.add_child(q)
	q.hero = ch
	ok("…on the maker's page", "Rage, unlimited" in q._special(), q._special())
	q.hero = Maker.make({"year": "2014", "species": "Human", "class": "Paladin", "level": 20})
	ok("…a paladin 20's Lay on Hands is 100 points, not unlimited (Duet's list, 2026-12-31, #23)", "Lay on Hands, 100 points a day" in q._special(), q._special())
	q.free()
	var sh := _sheet_for(ch)
	await _frames(4)
	var card: Control = sh._trackers_card()
	ok("…on the sheet", "Unlimited" in _said_in(card) and not "9999" in _said_in(card), _said_in(card))
	card.free()
	var uses: Control = sh._feat_uses({"name": "Rage"})
	ok("…on its feature, not 9,999 circles", uses.get_combined_minimum_size().x < 300 and _said_in(uses) == "Unlimited", uses.get_combined_minimum_size())
	uses.free()
	sh.queue_free()
	await _frames()

func _texts() -> void:
	var d := func(n: String) -> String: return str(SrdSpells.find(n, "2014").description)
	ok("2014 spell texts as the book has them", d.call("Mirror Image").count("roll a d20 to determine") == 1 and "no larger than 1 foot" in d.call("Mending") and "pouring wine" in d.call("Unseen Servant") and "your appearance" in d.call("Disguise Self"))
	ok("a Bead of Force weighs an ounce, both years", ["2014", "2024"].all(func(y): return is_equal_approx(float(SrdItems.find("Bead of Force", y).weight), 0.06)), SrdItems.find("Bead of Force", "2024").get("weight"))
	var tip := FileAccess.get_file_as_string("res://ui/dm_cast.gd")
	ok("Take it back, 2024: a slot comes back when it's countered, a use of so many a day doesn't", "so many times a day still is" in tip)
