# The Golden Girls test party (core/play_test.gd, core/ally.gd, core/brain.gd, ui/girls_bar.gd, ui/play_test.gd,
# ui/girls_sheet.gd): a whole fight on Auto, one of them played from her card and from her real sheet, Pause,
# the opportunity attacks both ways, the same fight again, and nothing kept when it ends.
# Run: CC_TABLE_PORTS=-19xxx CC_TABLE_CFG=… godot --headless -s res://tests/play_test_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const TableNet := preload("res://core/table_net.gd")
const PT := preload("res://core/play_test.gd")
const Brain := preload("res://core/brain.gd")
const Play := preload("res://core/play.gd")
const Storage := preload("res://core/storage.gd")
const TestLog := preload("res://core/test_log.gd")

var bad := 0
var mv
var net
var pt
var out := ""

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "\n       got: " + str(got).left(500)))
	if not good:
		bad += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	create_timer(58, true, false, true).timeout.connect(func():
		print("FAIL STOPPED PARTWAY: the script never got to the end")
		quit(1))
	_run.call_deferred()

func _until(cond: Callable, ms := 9000) -> bool:
	var at := Time.get_ticks_msec()
	while Time.get_ticks_msec() - at < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

# The two fights' logs: their words, and the walks in them, followed from where everybody stood, end where the
# log says they ended (what it's for: the user, 2026-12-23, "track their movements from the initial screenshot").
# (The first can be won before anybody has to walk; in the second Dorothy does, and swings.)
func _log_check(logs: Array[String]) -> void:
	var dirs := Array(DirAccess.get_directories_at(TestLog.dir))
	ok("a log of each fight on the DM's device, the newest %d kept, a folder that isn't a log left alone" % TestLog.KEEP, logs.size() == 2 and logs[0] != logs[1] and logs.all(func(x): return x != "" and FileAccess.file_exists(x.path_join("log.txt"))) \
		and dirs.size() == TestLog.KEEP + 1 and "2026-01-01 10.00.00 old" in dirs and not "2026-01-03 10.00.00 old" in dirs, dirs)
	var texts := logs.map(func(x): return FileAccess.get_file_as_string(x.path_join("log.txt")))
	var need := ["PLAY TEST · Fight!", "24 by 16 squares of 5 ft", "WHO'S WHERE", "  Goblin 1 at (15,6), ", "  Dorothy at (", "DOORS", "Door from corner (20,2) to (20,3), shut",
		"A FIGHT BEGINS", "Turn order: ", "ROUND 1", "'s turn, at (", " · DOWN", "THE END · "]
	ok("each has the map, who stood where, the doors, the turn order and the end", texts.all(func(text): return need.all(func(x): return text.contains(x))), need.filter(func(x): return not (texts[0].contains(x) and texts[1].contains(x))))
	ok("…and the dice, each said once", texts[1].contains("[to hit d20 (") and not texts[1].contains("damage Damage:"), texts[1].left(3000).right(500))
	var walks := 0
	var wrong := []
	var spot := RegEx.create_from_string("^  (.+?) at (\\(-?\\d+,-?\\d+\\)), ")
	var walk := RegEx.create_from_string("^\\d+:[\\d.]+   (.+) moves (\\d+) ft: (.+)$")
	for text in texts:
		var at := {}
		var part := ""
		for x in text.split("\n"):
			if x == "WHO'S WHERE" or x == "DOORS" or x.begins_with("THE END") or x.begins_with("ROUND"):
				part = x
			var m := spot.search(x)
			if m != null and part == "WHO'S WHERE":
				at[m.get_string(1)] = m.get_string(2)
			elif m != null and part.begins_with("THE END") and at.get(m.get_string(1), "") != m.get_string(2):
				wrong.append([m.get_string(1), at.get(m.get_string(1), ""), m.get_string(2)])
			m = walk.search(x)
			if m != null:
				walks += 1
				var path := m.get_string(3).split(" > ")
				if at.get(m.get_string(1), "") != path[0]:
					wrong.append(x)
				at[m.get_string(1)] = path[-1]
		if at.size() != 7:
			wrong.append(at)
	ok("every walk in them, followed from the start, ends where the log says they ended", walks > 0 and wrong.is_empty(), [walks, wrong])

# What a girl's line says became of it: what it took, not what the dice said.
func _landed_check() -> void:
	var foe := {"id": "zz", "name": "Zombie"}
	var got := {"r": {"dmg": 11, "type": "radiant"}, "text": "?"}
	var said := func(e: Dictionary) -> String:
		net.combat_log.append({"k": "hit", "by_dev": "test:rose", "to_id": "zz", "dmg": 11, "type": "radiant"}.merged(e, true))
		var w: String = pt._landed("rose", "Sacred Flame", foe, got)
		net.combat_log.pop_back()
		return w
	var saved: String = said.call({"saved": true, "taken": 0, "how": "DEX save: d20 (13) − 2 = 11 vs DC 11"})
	ok("a save against Sacred Flame: no damage, and it says so", saved.contains("it saves, DEX save") and saved.ends_with("No damage") and not saved.contains("11 radiant"), saved)
	var half: String = said.call({"taken": 5, "how": "24 vs AC 8"})
	ok("a creature that takes half: what it took, not what was rolled", half.contains("a hit, 24 vs AC 8. 5 radiant"), half)
	var up: String = said.call({"taken": 9, "how": "24 vs AC 8", "fort": "Undead Fortitude: CON save: d20 (18) + 3 = 21 vs DC 14: stays up"})
	ok("Undead Fortitude made: it says it stays up", up.ends_with("Undead Fortitude: it stays up at 1 HP"), up)

func _tok(id: String) -> Dictionary:
	return net.table_token(id)

func _at(tk: Dictionary) -> Vector2i:
	return Vector2i(int(tk.get("c", -1)), int(tk.get("r", -1)))

func _run() -> void:
	out = OS.get_cmdline_user_args()[0].path_join("play_test")
	DirAccess.make_dir_recursive_absolute(out.path_join("mon"))
	load("res://core/monsters.gd").dir = out.path_join("mon")
	DmHome.PATH = out.path_join("dm.json")
	var img := Image.create(480, 320, false, Image.FORMAT_RGB8)
	img.fill(Color(0.3, 0.4, 0.3))
	img.save_png(out.path_join("map.png"))
	_brain()
	_rooms()
	TestLog.dir = out.path_join("playtests")
	for i in 12:  # older ones on the device: the newest stay, and what isn't a log is left alone
		DirAccess.make_dir_recursive_absolute(TestLog.dir.path_join("2026-01-%02d 10.00.00 old" % (i + 1)))
		if i != 0:
			FileAccess.open(TestLog.dir.path_join("2026-01-%02d 10.00.00 old/log.txt" % (i + 1)), FileAccess.WRITE).store_line("old")

	var toks := []
	for i in 3:
		toks.append({"name": "Goblin %d" % (i + 1), "art": "goblin", "ed": "2014", "c": 15 + i, "r": 6, "id": "m%d" % i, "loot": "a key"})
	var rec := {"map": out.path_join("map.png"), "at": "2026-12-22 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5, "x": 0, "y": 0, "w": 1.0 / 24, "h": 1.0 / 16}, "named": true,
		"walls": [{"a": [20, 2], "b": [20, 3], "k": "door", "open": false}], "rooms": [], "tokens": toks, "seen": {"k": "kept"}}
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "display": {"theme": "obsidian"}, "maps": [rec]}))
	f.close()
	root.size = Vector2i(1400, 900)
	var home: Control = DmHome.new().setup(Storage.new(out.path_join("chars")))
	home.size = Vector2(1400, 900)
	root.add_child(home)
	await _frames(3)
	home._open_map()
	await _frames(3)
	mv = home.mv
	net = TableNet.get_net(self)
	load("res://core/edition.gd").lock = "2014"
	var maps_rec: Dictionary = mv.current()
	var before := JSON.stringify([maps_rec.tokens, maps_rec.walls, maps_rec.get("seen")])
	Engine.time_scale = 12.0

	# ---- the menu and the start window ----
	ok("no test yet", PT.of(self) == null)
	mv._play_test()
	await _frames(3)
	var win = get_first_node_in_group("cc_play_test_window")
	ok("Play test opens its window: a row for each of the four, the monsters, the levels", win != null and ["Row_dorothy", "Row_rose", "Row_blanche", "Row_sophia", "Row_foes", "Levels"].all(func(n): return win.find_child(n, true, false) != null))
	win._go()
	pt = PT.of(self)
	ok("Put them on this map: a table opened for it, four players at it, four tokens more", pt != null and net.role == "host" and await _until(func(): return net.players().size() == 5) and mv._tokens().size() == 7, net.players())
	if pt == null:
		quit(1)
		return
	ok("the window is gone, the cards are on the map", get_nodes_in_group("cc_play_test_window").all(func(x): return x.is_queued_for_deletion()) and is_instance_valid(pt.bar) and await _until(func(): return pt.bar._cards.size() == 4))
	ok("each has her own picture, and the table has it for her token", PT.GIRLS.all(func(g): return PT.face(g.key) == null or str(net.pics.get("test:" + str(g.key), "")).length() > 500), net.pics.keys())  # (no picture file: her initials)
	ok("a second one isn't started", PT.start(mv).has("why"))
	# An upright phone: with the test on, the bar still fits (the lit chip pushed ••• off its end, 2026-12-22).
	var full := home.size
	var words := func() -> Array: return mv._bar.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("the bar has a lit Play test button", await _until(func(): return words.call().has("Play test"), 2000), words.call())
	home.set_anchors_preset(Control.PRESET_TOP_LEFT)
	home.size = Vector2(412, 915)
	ok("an upright phone: it goes into •••, and the bar fits", await _until(func(): return words.call().has("•••") and not words.call().has("Play test") \
		and mv._bar.get_child(0).get_combined_minimum_size().x <= 412 - 20 * load("res://ui/kit.gd").S + 1, 2000), [words.call(), mv._bar.get_child(0).get_combined_minimum_size().x, mv.size])
	home.size = full
	await _until(func(): return words.call().has("Play test"), 2000)
	ok("the fighter is the one nearest the monsters", PT.GIRLS.all(func(g): return _gap(pt.token("dorothy")) <= _gap(pt.token(g.key))))
	ok("Sophia has Mage Armor up (AC 13 and her DEX)", int(pt.sheet("sophia").armorClass.total) >= 13 and str(pt.sheet("sophia").armorClass.parts).contains("Mage Armor"))

	# ---- all on Auto ----
	var told := []  # what the DM's strip said
	net.changed.connect(func():
		var said := str(net.alert.get("text", "")) if net.alert is Dictionary else ""
		if said != "" and (told.is_empty() or told[-1] != said):
			told.append(said))
	mv._start_fight()
	ok("everyone on Auto: the fight begins, is fought and ends by itself", await _until(func(): return pt.reports.size() == 1, 22000), pt.doing)
	var r: Dictionary = pt.reports[0] if pt.reports.size() else {}
	ok("its report: the rounds, the three goblins beaten, four rows", not r.is_empty() and int(r.rounds) >= 1 and int(r.foes) == 3 and int(r.left) == 0 and r.girls.size() == 4, r)
	ok("the monsters on Auto: the DM's never told \"Your turn, DM\"", told.filter(func(x): return str(x).begins_with("Your turn, DM")).is_empty(), told)
	await _frames(3)
	var logs: Array[String] = [pt.jot.last]
	_landed_check()
	win = get_first_node_in_group("cc_play_test_window")
	ok("the report opens: \"The party won in …\"", win != null and win._title.text.begins_with("The party won in "), win._title.text if win != null else "")
	ok("no XP or loot waits for anyone", net.rewards_open().is_empty(), net.rewards_open())
	ok("the goblins are down on the map", range(3).all(func(i): return int(_tok("m%d" % i).get("hp", 9)) <= 0))
	if win != null:
		win.close()

	# ---- the same fight again, Dorothy on Me ----
	ok("Same fight again can be had", pt.can_again())
	pt.set_auto("dorothy", false)
	pt.set_foes(false)
	pt.again()
	await _until(func(): return net.in_fight() and net.fight.list.size() == 7)
	ok("the goblins are up again where they stood, the party rested", range(3).all(func(i): return not _tok("m%d" % i).has("hp") or int(_tok("m%d" % i).hp) > 0) and _at(_tok("m0")) == Vector2i(15, 6)
		and PT.GIRLS.all(func(g): return pt.hp(g.key).now == pt.hp(g.key).max), mv._tokens())
	await _until(func(): return net.fight.list.all(func(e): return e.get("init") != null), 4000)
	ok("not everybody's on Auto: round 1 waits for the DM", net.in_fight() and int(net.fight.get("round", 0)) == 0)
	# In this order: Dorothy, then the goblins, then the others.
	for e in net.fight.list.duplicate():  # (it sorts itself again at each one)
		net.fight_op({"op": "init", "id": str(e.id), "d": 0, "total": 30 if str(e.get("dev", "")) == "test:dorothy" else (20 if str(e.get("dev", "")) == "" else 5)})
	net.fight_op({"op": "next"})
	ok("Dorothy's turn, and it's the DM's: her card offers her attacks, Move, Dodge, End turn", await _until(func(): return pt.up() == "dorothy" and pt.moves("dorothy").size() > 4)
		and ["a:Longsword", "move", "dodge", "end"].all(func(i): return pt.moves("dorothy").any(func(m): return m.id == i)), pt.moves("dorothy").map(func(m): return m.id))
	await _frames(4)
	ok("…her card is the big one, with a button each", pt.bar._cards.dorothy[1].get_meta("big") and pt.bar._cards.dorothy[1].find_child("Do_a_Longsword", true, false) != null and not pt.bar._cards.rose[1].get_meta("big"))
	ok("the DM's column opens no card for her", mv._sel < 0)
	ok("nothing happens until the DM does something", not await _until(func(): return pt.up() != "dorothy", 500))
	# Move, then a tap on a square.
	var was := _at(pt.token("dorothy"))
	var step := was + Vector2i(1, 0) if Brain.squares(Rect2i(was, Vector2i.ONE), 1, pt._world(pt.token("dorothy"), pt._foes())).has(was + Vector2i(1, 0)) else was + Vector2i(0, -1)
	pt.act("dorothy", "move")
	ok("Move, then a tap on the square beside her: she walks there, 5 ft of her 30", pt.tap(step) and await _until(func(): return _at(pt.token("dorothy")) == step and not pt._busy) and pt.feet_left("dorothy") == 25, [_at(pt.token("dorothy")), pt.feet_left("dorothy")])
	ok("a tap with Move off is an ordinary tap", not pt.tap(was))
	var far: Vector2i = step + Vector2i(-9, 0)
	pt.drag(pt.token("dorothy"), far)
	await _frames(3)
	ok("dragged farther than she has feet for: she stays", _at(pt.token("dorothy")) == step)
	# Her attack from the card: she walks into reach first.
	pt._aim("dorothy", _tok("m0"))
	var hits := func() -> int: return net.combat_log.filter(func(e): return str(e.get("k", "")) == "hit" and str(e.get("by_dev", "")) == "test:dorothy").size()
	var n0: int = hits.call()
	await pt.act("dorothy", "a:Longsword")
	ok("Longsword on her card: into reach of Goblin 1, one attack in the History, said on the strip", Brain.gap(pt._rect(pt.token("dorothy")), pt._rect(_tok("m0"))) <= 1 and (hits.call() == n0 + 1 or str(pt.last.dorothy).contains("natural 1"))
		and str(pt.last.dorothy).begins_with("Longsword at Goblin 1: "), [pt.last.get("dorothy"), hits.call() - n0])
	ok("Extra Attack: one more swing, but no Dodge now", pt.moves("dorothy").any(func(m): return m.id == "a:Longsword" and m.why == "") and pt.moves("dorothy").any(func(m): return m.id == "dodge" and m.why != ""))

	# ---- her real sheet (D) ----
	var gs = load("res://ui/girls_sheet.gd").open(mv, pt, "dorothy")
	await _frames(4)
	ok("a tap on her face: her real sheet, and it plays at the table from her own seat", gs != null and gs._sheet._table() == pt.seats.dorothy and TableNet.at(self) == pt.seats.dorothy)
	if gs != null:
		for tk in mv._tokens():
			if not tk.has("owner"):
				tk["hp"] = 7  # whichever she's at, there's one to hit
		pt._aim("dorothy", pt.target("dorothy"))
		await _until(func(): return str(pt.seats.dorothy.my_target().get("id", "")) == str(pt.target("dorothy").get("id", "")), 3000)
		n0 = hits.call()
		var n1: int = net.combat_log.size()
		var ls: Array = gs._sheet.s.attacks.filter(func(x): return str(x.name) == "Longsword")
		gs._sheet._roll_attack(ls[0])
		await _until(func(): return not gs._sheet._last_hit.is_empty(), 4000)
		var nat1: bool = gs._sheet._last_hit.get("miss", false)
		if not nat1:
			gs._sheet._roll_damage(ls[0])
		ok("an attack and its damage rolled on her sheet: in the History as hers", await _until(func(): return hits.call() > n0 or (nat1 and net.combat_log.size() > n1), 5000), [gs._sheet._last_hit, hits.call() - n0])
		ok("…and it's her Attack action's second swing", await _until(func(): return pt.seats.dorothy.act_block("attack", 0, ls[0]) != "", 3000))
		gs.show_girl("rose")
		ok("Rose's tab: Rose's sheet, from Rose's seat", TableNet.at(self) == pt.seats.rose and str(gs._sheet.ch.identity.name) == "Rose")
		gs.close()
		await _frames(2)
		ok("the sheet put away: this device is only the DM's again", TableNet.at(self) == net and get_first_node_in_group("cc_girls_sheet") == null and mv.avoid == Rect2())
	# On a phone it's over everything, under the "Update needed" bar (the review, 2027-01-01: her tabs and Close were
	# behind it, and a tap on Close did nothing).
	var kit := load("res://ui/kit.gd")
	var all: Vector2 = home.size
	root.size = Vector2i(412, 915)
	home.set_anchors_preset(Control.PRESET_TOP_LEFT)
	home.size = Vector2(412, 915)
	await _frames(6)
	kit.top_bar = 36.0
	gs = load("res://ui/girls_sheet.gd").open(mv, pt, "dorothy")
	await _frames(6)
	ok("a phone: her sheet over everything, its tabs and Close under the bar", gs.get_parent() == root and gs._tabs.get_global_rect().position.y >= 36.0 and gs._panel.get_global_rect().end.y <= root.get_visible_rect().size.y, [gs.get_parent(), gs._tabs.get_global_rect(), gs._panel.get_global_rect()])
	kit.top_bar = 0.0
	await _frames(6)
	ok("…the bar gone: up to the top again", gs._tabs.get_global_rect().position.y < 36.0, gs._tabs.get_global_rect())
	gs.close()
	root.size = Vector2i(1400, 900)
	home.size = all
	await _frames(8)

	# ---- opportunity attacks ----
	var foe: Dictionary = pt._foes()[0]
	foe["hp"] = 7
	var dt: Dictionary = pt.token("dorothy")
	# A goblin beside her: she walks away on Me, and the DM is asked (the monsters are on Me).
	for m in pt._foes():
		m["hp"] = 7
		m.c = 2 + pt._foes().find(m) * 2
		m.r = 1
	foe.c = int(dt.c) + 1 if int(dt.c) < 20 else int(dt.c) - 1
	foe.r = int(dt.r)
	mv._changed()
	pt.drag(dt, Vector2i(int(dt.c), int(dt.r) + (3 if int(dt.r) < 11 else -3)))
	var said: bool = await _until(func(): return pt.doing.contains("your opportunity attack?"), 4000)
	ok("she leaves a goblin's reach, the monsters on Me: the DM is asked", said, pt.doing)
	if said:
		pt.seats.dorothy.opp_answered.emit({"id": pt.doing_q, "yes": false})  # the DM's answer (ui/opp_card.gd), as it reaches her seat
		ok("Let it go: she walks on", await _until(func(): return not pt._busy, 4000) and Brain.gap(pt._rect(pt.token("dorothy")), pt._rect(foe)) > 1, [_at(pt.token("dorothy")), _at(foe)])
	# A goblin leaves her reach: her card asks.
	foe.c = int(pt.token("dorothy").c) + 1 if int(pt.token("dorothy").c) < 20 else int(pt.token("dorothy").c) - 1
	foe.r = int(pt.token("dorothy").r)
	foe["hp"] = 7
	mv._changed()
	pt.act("dorothy", "end")
	await _until(func(): return pt.up() == "")
	ok("…and on Me the DM's told whose turn it is", told.any(func(x): return str(x).begins_with("Your turn, DM: Goblin")), told)
	ok("on Me the monsters wait for the DM", not await _until(func(): return pt.up() != "", 400) and str(net.fight.cur).begins_with("m"), net.fight.cur)
	while str(net.fight.cur) != str(foe.id) and pt.up() == "":
		net.fight_op({"op": "next"})
		await _frames(2)
	mv._drop(foe, Vector2i(int(foe.c), int(foe.r) + (4 if int(foe.r) < 11 else -4)))
	ok("a goblin leaves her reach: her card asks for her opportunity attack", await _until(func(): return pt.asks.has("dorothy"), 4000) and await _until(func(): return pt.bar._ask.get_child_count() == 1, 1000), pt.asks)
	n0 = net.combat_log.size()
	pt.opp_reply("dorothy", true)
	ok("Attack: she swings, her reaction's spent", await _until(func(): return net.combat_log.size() > n0, 4000) and pt.seats.dorothy.reaction_spent(), pt.last.get("dorothy"))

	# ---- Rose heals without a walk that would be struck at (the user's recording, 2026-12-22) ----
	for k in pt.GIRLS:
		pt.set_auto(k.key, false)
	for i in 8:
		if pt.up() == "rose":
			break
		net.fight_op({"op": "next"})
		await _frames(3)
	for m in pt._foes():
		m.merge({"c": 20 + pt._foes().find(m), "r": 14, "hp": 7}, true)
	var rt: Dictionary = pt.token("rose")
	rt.merge({"c": 5, "r": 12}, true)
	pt._foes()[0].merge({"c": 4, "r": 12}, true)
	pt.token("dorothy").merge({"c": 11, "r": 12}, true)
	for k in ["blanche", "sophia"]:
		pt.token(k).merge({"c": 1, "r": 1 + ["blanche", "sophia"].find(k) * 2}, true)
	mv._changed()
	pt.seats.dorothy.take_hit({"id": "hw", "from": "x", "to": "Dorothy", "dmg": int(pt.hp("dorothy").now) - 9, "type": "fire"})
	await _frames(2)
	await pt._mend("rose", pt._key())
	await _until(func(): return pt.hp("dorothy").now > 9, 3000)
	ok("a goblin beside Rose and Dorothy hurt six squares off: Healing Word from where she stands", pt.up() == "rose" and _at(rt) == Vector2i(5, 12) and pt.hp("dorothy").now > 9 and str(pt.last.get("rose", "")).begins_with("Healing Word"), [pt.up(), _at(rt), pt.hp("dorothy"), pt.last.get("rose")])
	ok("…and the log says why", FileAccess.get_file_as_string(pt.jot.folder.path_join("log.txt")).contains("(Rose: the walk there would be struck at: Healing Word from here)"), pt.jot.folder)

	for k in pt.GIRLS:
		pt.set_auto(k.key, true)

	# ---- Pause ----
	pt.set_foes(true)
	pt.set_auto("dorothy", true)
	await _until(func(): return pt._busy, 4000)
	pt.set_paused(true)
	await _frames(3)
	var held := [str(net.fight.get("cur", "")), int(net.fight.get("round", 0))]
	await create_timer(0.5, true, false, true).timeout
	ok("Pause: the turn stays where it is", held == [str(net.fight.get("cur", "")), int(net.fight.get("round", 0))], net.fight.get("cur"))
	pt.set_paused(false)
	ok("Go on: it's played to the end", await _until(func(): return pt.reports.size() == 2, 20000), pt.doing)

	logs.append(pt.jot.last)
	_log_check(logs)

	# ---- the end: nothing is kept ----
	pt.stop()
	await _frames(4)
	Engine.time_scale = 1.0
	ok("End test: no test, no table, no cards", PT.of(self) == null and net.role == "" and net.get_children().all(func(x): return x.name in ["History", "Faces"]) and mv.get_node_or_null("GirlsBar") == null, [net.role, net.get_children()])
	ok("the map's tokens, door and explored squares are as they were", JSON.stringify([maps_rec.tokens, maps_rec.walls, maps_rec.get("seen")]) == before and not maps_rec.has("test_was"), [maps_rec.tokens, maps_rec.walls, maps_rec.get("seen")])
	var kept := []
	for d in [out.path_join("chars"), Storage.new().dir if "dir" in Storage.new() else "user://characters"]:
		if DirAccess.dir_exists_absolute(d):
			for x in DirAccess.get_files_at(d):
				if x.contains("made-"):
					kept.append(x)
	ok("none of the four is among the player's characters", kept.is_empty(), kept)
	ok("…and the DM's file has none of them either", not FileAccess.get_file_as_string(DmHome.PATH).contains("test:"))
	# The app closed in the middle of one: put back when the map is next shared.
	var hurt: Dictionary = maps_rec.duplicate(true)
	PT.keep(hurt, ["m0", "m1"])
	hurt.tokens[0]["hp"] = 0
	hurt.tokens[0]["c"] = 3
	hurt.walls[0]["open"] = true
	hurt["seen"] = {"k": "more"}
	hurt.tokens.append({"name": "Rose", "owner": "test:rose", "c": 1, "r": 1, "id": "x"})
	TableNet.sweep_testers(hurt)
	ok("the app closed mid-test: the next time that map is up it's as it was, and she's gone", JSON.stringify([hurt.tokens, hurt.walls, hurt.get("seen")]) == before, hurt.tokens)
	net.role = "guest"
	ok("at someone else's table it isn't started", PT.start(mv).has("why"))
	net.role = ""
	print("ALL OK" if bad == 0 else "%d FAILED" % bad)
	quit(1 if bad else 0)

func _gap(tk: Dictionary) -> int:
	return range(3).map(func(i): return Brain.gap(pt._rect(tk), pt._rect(_tok("m%d" % i)))).min()

# Two rooms, a door between them (core/brain.gd, core/party_style.gd): what the four do together.
func _rooms() -> void:
	const Style := preload("res://core/party_style.gd")
	const Walls := preload("res://core/walls.gd")
	var door := {"a": [12, 8], "b": [12, 9], "k": "door", "open": false}
	var walls := [{"a": [12, 0], "b": [12, 8], "k": "wall"}, {"a": [12, 9], "b": [12, 16], "k": "wall"}, door]
	var w := {"walls": PT.doors_for_her(walls), "sight": walls, "nogo": {}, "cols": 24, "rows": 16, "foes": [], "others": []}
	var me := Rect2i(9, 8, 1, 1)
	var sq := Brain.squares(me, 6, w)
	ok("a shut door: she can go through it", sq.has(Vector2i(13, 8)))
	ok("…a locked one and a secret one she can't", not Brain.squares(me, 6, w.merged({"walls": PT.doors_for_her([walls[0], walls[1], door.merged({"locked": true})])}, true)).has(Vector2i(13, 8))
		and not Brain.squares(me, 6, w.merged({"walls": PT.doors_for_her([walls[0], walls[1], door.merged({"tex": "secret"})])}, true)).has(Vector2i(13, 8)))
	var foe := [{"at": Rect2i(14, 8, 1, 1), "hp": 7}]
	var go := Brain.spot(me, foe, sq, w, {"reach": 1})
	ok("she attacks from beyond the door, which she opens on her way", go.get("to", Vector2i.ZERO).x >= 12 and Brain.opened(walls, me.position, go.path).size() == 3, go)
	ok("nobody shoots through a shut door from where she stands", Brain.spot(me, foe, {me.position: {"d": 0, "from": me.position, "stop": true}}, w, {"reach": 16, "ranged": true}).is_empty())
	var foes := [Rect2i(16, 5, 1, 1), Rect2i(18, 8, 1, 1), Rect2i(16, 10, 1, 1), Rect2i(19, 6, 1, 1)]
	var us := [Rect2i(5, 8, 1, 1), Rect2i(4, 7, 1, 1), Rect2i(3, 8, 1, 1)]
	var h := Brain.hold(sq, foes, us, w)
	ok("the doorway: she stands right behind it, and nobody gets past her", h.get("to") == Vector2i(11, 8) and int(h.front) <= 3, h)
	ok("…not when a friend is out there with them", Brain.hold(sq, foes, us + [Rect2i(15, 12, 1, 1)], w).is_empty())
	ok("…and not on an open floor", Brain.hold(Brain.squares(me, 6, w.merged({"walls": []}, true)), foes, us, w.merged({"walls": []}, true)).is_empty())
	ok("who holds one: Rose from two foes, Sophia and Blanche when outnumbered, Dorothy never", Style.holds(Style.of("rose"), 2, 4) and not Style.holds(Style.of("sophia"), 4, 4) and Style.holds(Style.of("sophia"), 5, 4)
		and Style.holds(Style.of("blanche"), 5, 4) and not Style.holds(Style.of("dorothy"), 9, 4))
	var list := [{"at": Rect2i(10, 8, 1, 1), "hp": 20, "cr": 50.0}, {"at": Rect2i(14, 8, 1, 1), "hp": 5, "cr": 50.0}, {"at": Rect2i(16, 8, 1, 1), "hp": 60, "cr": 450.0}]
	ok("one target for all: the nearest, the weakest or the strongest, by who leads", ["near", "weak", "strong"].map(func(x): return Brain.pick_mark(list, [me], x)) == [0, 1, 2])
	var two := [{"at": Rect2i(8, 5, 1, 1), "hp": 9}, {"at": Rect2i(10, 11, 1, 1), "hp": 9}]
	var open := w.merged({"walls": [], "sight": []}, true)
	ok("…and each goes for it when she can", [0, 1].map(func(i): return int(Brain.spot(me, two, Brain.squares(me, 6, open), open, {"reach": 1, "mark": i}).foe)) == [0, 1])

# The choices, on an empty floor (core/brain.gd).
func _brain() -> void:
	ok("the healer: whoever's at 40% or less, a downed one before a hurt one", Brain.hurt([{"hp": 16, "max": 38}, {"hp": 30, "max": 30}]) == -1 and Brain.hurt([{"hp": 10, "max": 38}, {"hp": 30, "max": 30}]) == 0
		and Brain.hurt([{"hp": 10, "max": 38}, {"hp": 0, "max": 30}]) == 1)
	var w := {"walls": [], "nogo": {}, "cols": 40, "rows": 40, "foes": [Rect2i(10, 10, 1, 1)], "others": [Rect2i(10, 10, 1, 1)]}
	var me := Rect2i(2, 10, 1, 1)
	var foes := [{"at": Rect2i(10, 10, 1, 1), "hp": 7}]
	ok("a foe 40 ft off, 30 ft of speed: no sword reaches it, a bow does", Brain.spot(me, foes, Brain.squares(me, 6, w), w, {"reach": 1}).is_empty() and not Brain.spot(me, foes, Brain.squares(me, 6, w), w, {"reach": 16, "ranged": true, "want": 6}).is_empty())
	var three := [{"at": Rect2i(10, 10, 1, 1)}, {"at": Rect2i(12, 10, 1, 1)}, {"at": Rect2i(11, 13, 1, 1)}]
	ok("Fireball: on three foes together, never with a friend in it", not Brain.burst(me, three, [], 20, 150, 5).is_empty() and Brain.burst(me, three, [Rect2i(11, 11, 1, 1)], 20, 150, 5).is_empty() and Brain.burst(me, three.slice(0, 2), [], 20, 150, 5).is_empty())
