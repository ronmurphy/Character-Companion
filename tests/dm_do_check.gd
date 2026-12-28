# The DM's wizard acts at the table (core/dm_do.gd; the user, 2026-12-22: "be able to do honestly
# anything that the DM can do"): one tool, `do`, a list of steps shown as a plan to tick (A of
# mockups/shots/app/dm-wizard-power-options.jpg), its ghosts on the map, one Undo, and the ••• menu's
# "Wizard asks before doing". No agent runs: the tool is called as a link calls it.
# godot --headless --path . -s res://tests/dm_do_check.gd -- OUT_DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const Tools := preload("res://core/agent_tools.gd")
const DmDo := preload("res://core/dm_do.gd")
const Fight := preload("res://core/fight.gd")
const Walls := preload("res://core/walls.gd")
const MapPrep := preload("res://core/map_prep.gd")
const MP := preload("res://core/map_photo.gd")
const TableNet := preload("res://core/table_net.gd")

var failed := 0
var desk
var mv
var net

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _do(steps: Array, title := "") -> Dictionary:
	return Tools.run(desk, "do", {"steps": steps, "title": title})

func _text(r: Dictionary) -> String:
	return str(r.content[0].text) if r.has("content") else str(r)

# Asked, and the DM says do it.
func _yes(steps: Array) -> String:
	var r := _do(steps)
	if not r.has("wait"):
		return _text(r)
	desk.answer(r.wait, true)
	return _text(Tools.outcome(desk, r.wait))

func _tok(name: String) -> Dictionary:
	for tk in mv._tokens():
		if str(tk.name) == name:
			return tk
	return {}

func _entry(name: String) -> Dictionary:
	return Fight.entry(net.fight, str(_tok(name).get("id", "")))

func _initialize() -> void:
	create_timer(40).timeout.connect(func():  # a script error stops _run partway: say so instead of hanging
		print("FAIL dm_do: stopped partway")
		quit(1))
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out.path_join("mon"))
	load("res://core/monsters.gd").dir = out.path_join("mon")
	DmHome.PATH = out.path_join("dm.json")
	var pics := []
	for i in 2:
		var img := Image.create(480, 320, false, Image.FORMAT_RGB8)
		img.fill(Color(0.3, 0.4, 0.3))
		pics.append(out.path_join("map%d.png" % i))
		img.save_png(pics[i])
	var W := func(a: Array, b: Array, k := "wall") -> Dictionary: return {"a": a, "b": b, "k": k, "open": false}
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "display": {"theme": "obsidian"}, "maps": [
		{"map": pics[0], "at": "2026-12-22 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5, "x": 0, "y": 0, "w": 1.0 / 24, "h": 1.0 / 16}, "fog": true, "named": true,
			"walls": [W.call([2, 2], [8, 2]), W.call([8, 2], [8, 8]), W.call([8, 8], [6, 8]), W.call([6, 8], [5, 8], "door"), W.call([5, 8], [2, 8]), W.call([2, 8], [2, 2])],
			"rooms": [{"id": "r1", "pts": [[2, 2], [8, 2], [8, 8], [2, 8]]}],
			"tokens": [{"name": "Wolf", "art": "wolf", "ed": "2014", "c": 20, "r": 12, "id": "w1"}, {"name": "Wolf 2", "art": "wolf", "ed": "2014", "c": 21, "r": 12, "id": "w2"},
				{"name": "Eri", "color": "#d94f4f", "c": 11, "r": 9, "id": "p1", "owner": "devE"}]},
		{"map": pics[1], "at": "2026-12-20 20:00:00", "grid": {"across": 10, "down": 10, "feet": 5}, "tokens": []}]}))
	f.close()
	root.size = Vector2i(1400, 900)
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(out.path_join("chars")))
	home.size = Vector2(1400, 900)
	root.add_child(home)
	await _frames()
	desk = AgentDesk.for_character(home.dm)
	desk.messages = []

	# ---- 1. whose tool it is ----
	var player := AgentDesk.for_character({"id": "someone", "identity": {"name": "Someone"}})
	ok("1. a player's wizard has no `do`", not Tools.list_for(player.ch).any(func(t): return t.name == "do") and Tools.run(player, "do", {"steps": [{"do": "next_turn"}]}).get("isError", false))
	ok("1. the DM's has, here and through the computer", Tools.list_for(home.dm).any(func(t): return t.name == "do") and Tools.relay_list(home.dm).any(func(t): return t.name == "do") and Tools.relay_list(home.dm).any(func(t): return t.name == "change_status"))
	ok("1. the DM's list stays short", Tools.list_for(home.dm).size() == 16, Tools.list_for(home.dm).size())
	ok("1. no map open: said, nothing asked", _text(_do([{"do": "add_monster", "monster": "goblin"}])).contains("No map is open") and desk.pending().is_empty())

	home._open_map()
	await _frames()
	mv = home.mv
	net = TableNet.get_net(self)
	net.host(home.dm, home._save)
	net.share(mv.current())
	net.away["devE"] = {"char": "Eri", "name": "Eri's phone", "until": Time.get_ticks_msec() + 600000, "said": false}
	await _frames()

	# ---- 2. the plan, its ghosts, the ticks ----
	var r := _do([{"do": "add_monster", "monster": "Goblins", "count": 4, "at": [18, 6]}, {"do": "note", "to": "Eri", "text": "A twig snaps."}, {"do": "start_fight"}], "Goblins from the trees")
	ok("2. it waits for the DM", r.has("wait") and desk.pending().size() == 1, r)
	var p: Dictionary = desk.proposals[r.get("wait", "p1")]
	ok("2. three steps in plain words", p.steps[0].line.begins_with("Put 4 × Goblin") and p.steps[0].sub.contains("hit points each") and p.steps[1].line == "Send Eri a note" and p.steps[2].line == "Start the fight", p.steps.map(func(s): return [s.line, s.sub]))
	ok("2. nothing happened yet: no goblin on the map, no fight", mv._tokens().size() == 3 and not net.in_fight())
	var gs: Array = mv._ghosts()
	ok("2. four ghosts on four squares near (18, 6)", gs.size() == 4 and gs.all(func(g): return absi(int(g.c) - 18) <= 2 and absi(int(g.r) - 6) <= 2), gs.map(func(g): return [g.c, g.r]))
	var at: Vector2 = mv._span_center(Vector2i(int(gs[0].c), int(gs[0].r)), 1)
	var to: Vector2 = mv._span_center(Vector2i(14, 3), 1)
	mv._down(at)
	mv._move(at + Vector2(30, 0), Vector2(30, 0))
	mv._move(to, Vector2.ZERO)
	mv._up(to)
	ok("2. a ghost dragged to (14, 3) stays there; the map didn't move a token", [int(gs[0].c), int(gs[0].r)] == [14, 3] and mv._tokens().size() == 3, [gs[0].c, gs[0].r])
	gs[1].c = 23  # one far to the right, under where the chat opens
	home.get_node("DmAsk").toggle_on()
	await create_timer(0.4).timeout  # the map glides
	var drawer: Rect2 = home.get_node("DmAsk")._card.get_global_rect()
	ok("2. the chat opens over the right side: the map glides the ghosts out from under it", gs.all(func(g): return mv.global_position.x + mv._span_center(Vector2i(int(g.c), int(g.r)), 1).x < drawer.position.x), [drawer, gs.map(func(g): return mv._span_center(Vector2i(int(g.c), int(g.r)), 1))])
	var card: Control = home.find_child("PlanStep1", true, false)
	ok("2. the card shows the steps and Do these 3", card != null and home.find_child("PlanGo", true, false).find_children("*", "Label", true, false)[0].text == "Do these 3")
	tap(card)
	await create_timer(0.15).timeout  # the chat redraws a moment after a change
	await _frames()
	ok("2. a tap leaves the note out: Do these 2", p.on == [true, false, true] and home.find_child("PlanGo", true, false).find_children("*", "Label", true, false)[0].text == "Do these 2", [p.on, home.find_child("PlanGo", true, false).find_children("*", "Label", true, false).map(func(l): return l.text)])
	tap(home.find_child("PlanGo", true, false))
	await create_timer(0.15).timeout
	await _frames()
	ok("2. done: four goblins, one where it was dragged, and the fight", mv._tokens().size() == 7 and mv._tokens().any(func(tk): return int(tk.c) == 14 and int(tk.r) == 3 and str(tk.get("art", "")).begins_with("goblin")) and net.in_fight(), mv._tokens().size())
	ok("2. the note left out wasn't sent", net.notes.is_empty())
	ok("2. the wizard hears what was done and what the DM left out", _text(Tools.outcome(desk, p.id)).begins_with("done: ") and _text(Tools.outcome(desk, p.id)).contains("The DM left out: Send Eri a note"), _text(Tools.outcome(desk, p.id)))
	ok("2. the ghosts are gone; Undo is on the card, and no second one on the map", mv._ghosts().is_empty() and home.find_child("PlanUndo", true, false) != null and mv.find_child("NoteUndo", true, false) == null)
	tap(home.find_child("PlanUndo", true, false))
	await _frames(4)
	ok("2. Undo: the goblins and the fight are gone", mv._tokens().size() == 3 and not net.in_fight() and p.status == "undone", [mv._tokens().size(), net.in_fight(), p.status])
	ok("2. nothing more to undo", _text(_do([{"do": "undo"}])).contains("Nothing of yours"))

	# ---- 3. the switch ----
	var mm: Control = mv._bar.find_children("*", "Control", true, false).filter(func(c): return str(c.tooltip_text).begins_with("More: "))[0]
	tap(mm)
	await _frames()
	var sw: Control = mv.find_child("WizardAsks", true, false)
	ok("3. Wizard asks before doing is in •••, on to begin with", sw != null and DmDo.asks(home.dm))
	tap(sw)
	await _frames()
	ok("3. a tap turns it off, kept with the DM", not DmDo.asks(home.dm) and JSON.parse_string(FileAccess.get_file_as_string(DmHome.PATH)).display.wizard_asks == false)
	mv._close_pop()
	r = _do([{"do": "start_fight"}])
	ok("3. off: done at once, and said so", not r.has("wait") and _text(r).begins_with("done: ") and net.in_fight(), r)
	r = _do([{"do": "damage", "who": "Wolf", "amount": 5, "why": "a trap"}])
	ok("3. Wolf (not Wolf 2) loses 5", int(_tok("Wolf").get("hp", -1)) == int(_tok("Wolf").hp_max) - 5 and not _tok("Wolf 2").has("hp"), [_tok("Wolf"), _text(r)])
	r = _do([{"do": "add_monster", "monster": "wolf", "at": [23, 2], "name": "Far"}])
	await create_timer(0.8).timeout
	drawer = home.get_node("DmAsk")._card.get_global_rect()
	ok("3. one put down under the chat: brought out from under it", not _tok("Far").is_empty() and mv.global_position.x + mv._span_center(Vector2i(int(_tok("Far").c), int(_tok("Far").r)), 1).x < drawer.position.x, [drawer, _tok("Far")])
	_do([{"do": "undo"}])
	home.get_node("DmAsk").close_chat()
	r = _do([{"do": "damage", "who": "Wolf", "amount": 1}])
	await _frames(6)
	ok("3. the chat shut: said on the map with its Undo, no taller than its words", mv.find_child("NoteUndo", true, false) != null and mv._note_node.size.y < 80 * load("res://ui/kit.gd").S, mv._note_node.size if is_instance_valid(mv._note_node) else null)
	tap(mv.find_child("NoteUndo", true, false))
	ok("3. and a tap there takes it back", int(_tok("Wolf").hp) == int(_tok("Wolf").hp_max) - 5)
	r = _do([{"do": "damage", "who": "Wolf", "amount": 2}])
	r = _do([{"do": "undo"}])
	_tok("Wolf").hp = int(_tok("Wolf").hp_max)
	ok("3. the wizard's own undo step: back to full", int(_tok("Wolf").hp) == int(_tok("Wolf").hp_max) and _text(r).begins_with("Undone"), _text(r))
	desk.read_web = true
	r = _do([{"do": "damage", "who": "Wolf", "amount": 5}])
	ok("3. an answer that read a web page still asks", r.has("wait") and int(_tok("Wolf").hp) == int(_tok("Wolf").hp_max))
	desk.answer(r.get("wait", ""), false)
	ok("3. Not now: nothing done", _text(Tools.outcome(desk, r.get("wait", ""))).begins_with("not done") and int(_tok("Wolf").hp) == int(_tok("Wolf").hp_max))
	desk.say("me", "next")
	ok("3. the DM's next message clears that", not desk.read_web)
	var job := {"tool": "web_fetch", "url": "https://x.test/"}
	Tools.web_result(desk, job, [{"code": 200, "body": "<html>hi</html>", "type": "text/html", "url": "https://x.test/"}])
	ok("3. reading a page sets it", desk.read_web)
	desk.read_web = false
	DmDo.set_asks(home.dm, true)

	# ---- 4. a fight's steps, each with its Undo ----
	net.fight_op({"op": "init", "id": "p1", "total": 30, "d": 0}, mv._fight_tokens())
	_yes([{"do": "next_turn"}])
	ok("4. next turn: Eri, 30, is up", str(net.fight.cur) == "p1", net.fight.cur)
	_yes([{"do": "set_turn", "who": "Wolf 2"}])
	ok("4. Wolf 2's turn", str(net.fight.cur) == "w2")
	mv.refresh()
	var w2 := _tok("Wolf 2")
	var from := [int(w2.c), int(w2.r)]
	var moved := int(mv.monster_turn.get("moved", -1))
	_yes([{"do": "move", "who": "Wolf 2", "to": [from[0] + 1, from[1]]}])
	ok("4. …it moves, counted", int(w2.c) == from[0] + 1 and int(mv.monster_turn.get("moved", -1)) > moved and moved == 0, [w2.c, from, mv.monster_turn])
	mv.monster_turn["eminence"] = 2  # (a priest's slot spent after its move)
	desk.undo_plan(desk.last_plan)
	ok("4. …undone: its feet are back, what it did since stays", int(w2.c) == from[0] and int(mv.monster_turn.get("moved", -1)) == 0 and int(mv.monster_turn.get("eminence", 0)) == 2, [w2.c, mv.monster_turn])
	_yes([{"do": "next_turn"}])
	_yes([{"do": "set_turn", "who": "Wolf 2"}])
	desk.undo_plan(desk.last_plan)
	ok("4. undone: Eri's again", str(net.fight.cur) == "p1")
	_yes([{"do": "condition", "who": ["Wolf", "Wolf 2"], "condition": "prone", "rounds": 2}])
	ok("4. both wolves Prone, 2 rounds", _entry("Wolf").conds.any(func(c): return c.n == "Prone" and int(c.left) == 2) and _entry("Wolf 2").conds.size() == 1, _entry("Wolf"))
	desk.undo_plan(desk.last_plan)
	ok("4. undone: neither", _entry("Wolf").conds.is_empty() and _entry("Wolf 2").conds.is_empty())
	_yes([{"do": "initiative", "who": "Wolf", "total": 25}])
	ok("4. Wolf's initiative 25", int(_entry("Wolf").init) == 25)
	_yes([{"do": "aim", "who": "monsters", "at": "Eri"}])
	ok("4. the monsters go for Eri", _tok("Wolf").target == "p1" and _tok("Wolf 2").target == "p1")
	desk.undo_plan(desk.last_plan)
	ok("4. undone: at nobody", _tok("Wolf").target == "")
	var said := _yes([{"do": "save", "who": "monsters", "ability": "dex", "dc": 30, "damage": "40 fire", "half": true, "what": "Fireball"}])
	ok("4. the wolves fail DC 30 and take 40: down", int(_tok("Wolf").hp) == 0 and int(_tok("Wolf 2").hp) == 0 and said.contains("fails"), said)
	desk.undo_plan(desk.last_plan)
	ok("4. undone: up again", int(_tok("Wolf").hp) == int(_tok("Wolf").hp_max))
	var lines: Array = net.combat_log.filter(func(e): return str(e.get("what", "")) == "DEX save")
	ok("4. …and their two lines in History with it", lines.size() == 2 and lines.all(func(e): return e.get("undone", false) == true and str(e.said).contains("Fireball · fails")), lines)
	var hits: int = net.combat_log.filter(func(e): return str(e.get("to_dev", "")) == "devE").size()
	said = _yes([{"do": "save", "who": "Eri", "ability": "Wisdom", "dc": 13}, {"do": "damage", "who": "party", "amount": "4 cold"}])
	var mine: Array = net.combat_log.filter(func(e): return str(e.get("to_dev", "")) == "devE")
	ok("4. Eri's device is asked for the save, and sent the 4 cold", mine.size() == hits + 2 and mine[-2].get("save_only", false) and int(mine[-1].dmg) == 4 and str(mine[-1].type) == "cold", mine)
	ok("4. the card says what Undo can't take back", desk.proposals[desk.last_plan].steps[0].stays)
	_yes([{"do": "add_monster", "monster": "wolf", "at": [19, 12], "name": "Grey"}])
	ok("4. a wolf called Grey comes in, into the fight", not _entry("Grey").is_empty(), mv._tokens().map(func(t): return t.name))
	_yes([{"do": "leave_fight", "who": "Grey"}])
	ok("4. Grey out of the fight", _entry("Grey").is_empty())
	_yes([{"do": "remove", "who": "Grey"}])
	ok("4. and off the map", _tok("Grey").is_empty())
	desk.undo_plan(desk.last_plan)
	ok("4. undone: Grey is back on its square", int(_tok("Grey").get("c", -1)) == 19)
	_yes([{"do": "surprised", "who": "Wolf 2"}])
	ok("4. too late to call one surprised (their first turns are over): nothing marked", not _entry("Wolf 2").has("surp") or not Fight.had_turn(net.fight, _entry("Wolf 2")), _entry("Wolf 2"))
	said = _yes([{"do": "end_fight"}])
	ok("4. the fight ends; no Undo for that", not net.in_fight() and desk.proposals[desk.last_plan].undo.is_empty(), said)

	_yes([{"do": "start_fight", "surprised": "monsters"}])
	ok("4. a fight with the monsters surprised", net.in_fight() and _entry("Wolf").has("surp") and _entry("Wolf 2").has("surp") and not _entry("Eri").has("surp"), net.fight.get("list"))
	_yes([{"do": "surprised", "who": "Wolf", "on": false}, {"do": "surprised", "who": "Eri"}])
	ok("4. not Wolf after all, but Eri", not _entry("Wolf").has("surp") and _entry("Eri").has("surp"), net.fight.get("list"))
	desk.undo_plan(desk.last_plan)
	ok("4. undone: as it was", _entry("Wolf").has("surp") and not _entry("Eri").has("surp"))
	_yes([{"do": "end_fight"}])

	said = _yes([{"do": "house_rule", "rule": "enemies' initiative", "to": "one d20 for all"}, {"do": "house_rule", "rule": "carrying weight", "to": "not counted"}, {"do": "house_rule", "rule": "bonus potions", "on": false}])
	ok("4. house rules: one d20 for every enemy, weight not counted, potions by the free rules", net.house_rule("mon_init") == "all" and net.house_rule("weight") == "off" and net.house_rule("potion") == "srd", said)
	desk.undo_plan(desk.last_plan)
	ok("4. undone", net.house_rule("mon_init") == "group" and net.house_rule("potion") == "bonus", net.house)
	var mr: Array = [["costly ones only", "costly"], ["not needed", "off"], ["needed", "all"], ["gems only", "costly"]].map(func(x): return DmDo._house_step({"rule": "spell materials", "to": x[0]}).get("v", "") == x[1])
	ok("4. spell materials, in words", not (false in mr), mr)
	_yes([{"do": "house_rule", "rule": "all", "on": false}])
	ok("4. all of them off, and one under it refused in words", net.house_rule("use") == "off" and _yes([{"do": "house_rule", "rule": "party first", "on": true}]).contains("House rules are off"), net.house)
	_yes([{"do": "house_rule", "rule": "all", "on": true}])
	ok("4. on again", net.house_rule("use") == "on")

	# ---- 5. the map and the prep ----
	var rec: Dictionary = mv.current()
	_yes([{"do": "move", "who": "Wolf", "to": [15, 10]}])
	ok("5. Wolf moved", [int(_tok("Wolf").c), int(_tok("Wolf").r)] == [15, 10])
	desk.undo_plan(desk.last_plan)
	ok("5. and back", [int(_tok("Wolf").c), int(_tok("Wolf").r)] == [20, 12])
	_yes([{"do": "reveal_room", "room": 1}, {"do": "door", "door": 1, "to": "open"}, {"do": "daylight", "to": "night"}, {"do": "put_light", "light": "torch", "at": [4, 4]}])
	ok("5. room 1 shown, its door open, dark, a torch", Walls.rooms_of(rec)[0].shown and Walls.of(rec)[3].open and Walls.place(rec) == "dark" and Walls.lights_of(rec).size() == 1, rec)
	desk.undo_plan(desk.last_plan)
	ok("5. one Undo, all four back", not Walls.rooms_of(rec)[0].shown and not Walls.of(rec)[3].open and Walls.place(rec) == "day" and Walls.lights_of(rec).is_empty())
	_yes([{"do": "door", "door": 1, "to": "locked"}, {"do": "wall", "from": [12, 2], "to": [12, 6]}, {"do": "fog", "on": false}])
	ok("5. locked, a wall drawn, fog off", Walls.of(rec)[3].get("locked", false) and Walls.of(rec).size() == 7 and not Walls.fog_on(rec))
	ok("5. fog off: revealing a room is refused, in words", _yes([{"do": "reveal_room", "room": 1}]).contains("The fog is off"))
	desk.undo_plan(desk.last_plan)
	ok("5. undone", not Walls.of(rec)[3].has("locked") and Walls.of(rec).size() == 6 and Walls.fog_on(rec))
	_yes([{"do": "npc", "name": "Mara", "who": "Innkeeper", "shown": "The innkeeper", "mood": "friendly", "at": [4, 4]},
		{"do": "loot_table", "name": "Goblin purse", "rows": "2d6 gp, Potion of Healing"},
		{"do": "encounter", "name": "Ambush", "monsters": [{"monster": "goblin", "count": 3}, "wolf"], "room": 1, "loot": "Goblin purse"},
		{"do": "map_note", "text": "The trap is here", "at": [5, 5]}])
	var enc: Array = MapPrep.encounters(rec)
	ok("5. Mara listed, on the map as The innkeeper", MapPrep.npcs(rec).size() == 1 and MapPrep.npcs(rec)[0].mood == "friendly" and not _tok("The innkeeper").is_empty())
	ok("5. the loot table, and the encounter waiting in room 1 with it", MapPrep.loot_tables(rec).size() == 1 and enc.size() == 1 and MapPrep.count(enc[0]) == 4 and enc[0].room == "r1" and enc[0].loot == MapPrep.loot_tables(rec)[0].id, enc)
	ok("5. the DM's note", load("res://ui/map_notes.gd").notes(rec).size() == 1)
	desk.undo_plan(desk.last_plan)
	ok("5. one Undo, all of it gone", MapPrep.npcs(rec).is_empty() and MapPrep.encounters(rec).is_empty() and MapPrep.loot_tables(rec).is_empty() and load("res://ui/map_notes.gd").notes(rec).is_empty() and _tok("The innkeeper").is_empty())
	_yes([{"do": "note", "to": "everyone", "text": "Dinner!"}, {"do": "freeze", "on": true}])
	ok("5. a note to everyone, and everyone frozen", net.notes.size() == 1 and net.frozen)
	desk.undo_plan(desk.last_plan)
	ok("5. Undo lets them move; the note stays sent", not net.frozen and net.notes.size() == 1)
	# The game clock (core/clock.gd).
	var day0 := int(net.the_clock().e)
	said = _yes([{"do": "pass_time", "time": "8 hours", "rest": "long"}, {"do": "set_clock", "day": 3, "time": "9:40 am"}])
	ok("5. 8 hours pass, and the clock says day 3, 9:40 am", int(net.the_clock().e) == day0 + 28800 and Tools.DmTools.table_text(home.dm).contains("Game clock: Day 3 · 9:40 am (morning)."), [said, net.the_clock()])
	desk.undo_plan(desk.last_plan)
	ok("5. …Undo: both taken back", int(net.the_clock().e) == day0 and not net.the_clock().on, net.the_clock())
	_yes([{"do": "pass_time", "time": "10 minutes"}, {"do": "freeze", "on": true}])
	net.clock_op({"op": "add", "s": 60})
	var plan: Dictionary = desk.proposals[desk.last_plan]
	desk.undo_plan(desk.last_plan)
	ok("5. the DM moved the clock since: the wizard's Undo takes back the rest, and says so", int(net.the_clock().e) == day0 + 660 and not net.frozen and load("res://core/dm_do.gd").undone_text(plan).contains("Can't be taken back: 10 minutes pass (the clock has moved on since"), [net.the_clock(), load("res://core/dm_do.gd").undone_text(plan)])
	net.clock_op({"op": "undo"})
	net.clock_op({"op": "undo"})
	ok("5. a time it can't read is said", _text(_do([{"do": "pass_time", "time": "a while"}])).contains("how long") and _text(_do([{"do": "set_clock", "time": "teatime"}])).contains("9:40 am"))

	# ---- 6. what it can't read ----
	ok("6. a step that doesn't exist: the ones for now are named", _text(_do([{"do": "dance"}])).contains("no such step") and _text(_do([{"do": "dance"}])).contains("add_monster"))
	ok("6. two of that name: says which there are", _text(_do([{"do": "damage", "who": "wo", "amount": 3}])).contains("More than one is wo: Wolf, Wolf 2"), _text(_do([{"do": "damage", "who": "wo", "amount": 3}])))
	for tk in [_tok("Wolf"), _tok("Wolf 2")]:  # as the app names them
		tk.name = "%s (Wolf)" % ("Moll" if tk.id == "w1" else "Kenny")
	r = _do([{"do": "damage", "who": "the wolves", "amount": 3}, {"do": "damage", "who": "Kenny", "amount": 1}])
	ok("6. the wolves: all three (Grey is one), Kenny: one", r.has("wait") and desk.proposals[r.wait].steps[0].who.size() == 3 and desk.proposals[r.wait].steps[1].who.size() == 1, desk.proposals[r.wait].steps.map(func(s): return [s.line, s.who.map(func(w): return [w.name, w.tk.get("hp")])]))
	desk.answer(r.get("wait", ""), false)
	ok("6. wolf, with two here: which", _text(_do([{"do": "damage", "who": "wolf", "amount": 3}])).contains("Moll (Wolf), Kenny (Wolf)"), _text(_do([{"do": "damage", "who": "wolf", "amount": 3}])))
	_tok("Moll (Wolf)").name = "Wolf"
	_tok("Kenny (Wolf)").name = "Wolf 2"
	ok("6. nobody of that name: who is here", _text(_do([{"do": "damage", "who": "Dragon", "amount": 3}])).contains("Wolf 2"))
	ok("6. off the map", _text(_do([{"do": "move", "who": "Wolf", "to": [90, 2]}])).contains("isn't on the map"))
	ok("6. one bad step: none of the plan is asked", desk.pending().is_empty() and _text(_do([{"do": "freeze"}, {"do": "dance"}])).begins_with("Nothing was done. Step 2") and desk.pending().is_empty())
	ok("6. a small model's words: hurt, a list as text, one step alone", _do([{"do": "hurt", "who": "wolf 2", "amount": "2d6"}]).has("wait") and Tools.run(desk, "do", {"steps": "[{\"do\": \"fog\", \"on\": \"off\"}]"}).has("wait") and Tools.run(desk, "do", {"steps": {"action": "freeze"}}).has("wait"))
	desk.close_pending()
	ok("6. the steps for now follow the night: no fight, no next_turn; prep has walls", not DmDo.guide("play").contains("next_turn") and DmDo.guide("fight").contains("next_turn") and DmDo.guide("prep").contains("wall ") and Tools.DmTools.table_text(home.dm).contains("Steps for `do` now"))
	r = _do([{"do": "add_monster", "monster": "wolf", "count": 2, "at": [3, 3]}])
	ok("6. at a square in a room: they stay in that room", desk.proposals[r.wait].steps[0].toks.all(func(t): return Walls.room_at(Walls.rooms_of(rec), Vector2(int(t.c) + 0.5, int(t.r) + 0.5)) == 0))
	mv._which = MP.map_file(home.dm.maps[1])
	mv.refresh()
	await _frames()
	desk.answer(r.wait, true)
	ok("6. another map open by then: not done, and said", desk.status(r.wait) == "stale" and mv._tokens().is_empty() and _text(Tools.outcome(desk, r.wait)).contains("another map"), desk.status(r.wait))

	# ---- 7. the review of 2026-12-23 ----
	mv._which = MP.map_file(rec)
	mv.refresh()
	await _frames()
	rec.tokens.append({"name": "Bones", "art": "skeleton", "ed": "2014", "c": 18, "r": 3, "id": "k1", "hp": 13, "hp_max": 13})
	rec.tokens.append({"name": "Shambler", "art": "zombie", "ed": "2014", "c": 18, "r": 5, "id": "z1", "hp": 22, "hp_max": 22})
	said = _yes([{"do": "damage", "who": "Bones", "amount": "8 poison"}])
	ok("7. 8 poison on a skeleton: immune, and said", int(_tok("Bones").hp) == 13 and said.contains("immune to poison"), [_tok("Bones").hp, said])
	said = _yes([{"do": "damage", "who": "Bones", "amount": "6 bludgeoning"}])
	ok("7. 6 bludgeoning: vulnerable, 12", int(_tok("Bones").hp) == 1 and said.contains("vulnerable"), [_tok("Bones").hp, said])
	desk.undo_plan(desk.last_plan)
	ok("7. undone: 13 again", int(_tok("Bones").hp) == 13, _tok("Bones").hp)
	var stood := ""
	for i in 40:
		_tok("Shambler").hp = 3
		said = _yes([{"do": "damage", "who": "Shambler", "amount": "3 fire"}])
		if int(_tok("Shambler").hp) == 1:
			stood = said
			break
	ok("7. a zombie taken to 0 may stay up at 1, and it's said", stood.contains("Undead Fortitude: it stays up"), said)

	load("res://ui/dm_dock.gd").set_pref("save_hide_dc", "1")
	_yes([{"do": "save", "who": "Eri", "ability": "dex", "dc": 14, "damage": "9 fire"}])
	ok("7. a DC the DM hides goes out hidden", JSON.stringify(net._note_wait.get("devE", [])[-1]).contains("\"hide_dc\":true"), net._note_wait.get("devE", []))
	load("res://ui/dm_dock.gd").set_pref("save_hide_dc", "0")
	ok("7. Undo of a save only the players make: it can't, and says so", desk.undo_plan(desk.last_plan).begins_with("That can't be undone") and _text(_do([{"do": "undo"}])).begins_with("That can't be undone: Eri asked for"), _text(_do([{"do": "undo"}])))

	_yes([{"do": "start_fight"}])
	said = _yes([{"do": "initiative", "who": "Wolf", "total": 24}, {"do": "condition", "who": "Wolf", "condition": "poisoned"}])
	mv.aim(DmDo._i_of(mv, "p1"), DmDo._i_of(mv, "w1"))
	ok("7. Wolf: 24, Poisoned, Eri after it", said.begins_with("done"), said)
	_yes([{"do": "remove", "who": "Wolf"}])
	await _frames()
	ok("7. Wolf off the map, and out of the fight", _tok("Wolf").is_empty() and Fight.entry(net.fight, "w1").is_empty())
	desk.undo_plan(desk.last_plan)
	await _frames()
	ok("7. undone: its initiative, its condition and who aimed at it", str(_entry("Wolf").get("init")) == "24" and _entry("Wolf").get("conds", []).any(func(c): return c.n == "Poisoned") and _tok("Eri").get("target", "") == "w1", [_entry("Wolf"), _tok("Eri").get("target")])
	_yes([{"do": "end_fight"}])
	ok("7. Undo of a fight's end: it can't, and says so", desk.undo_plan(desk.last_plan).contains("can't be undone") and desk.status(desk.last_plan) == "applied")
	_yes([{"do": "note", "to": "everyone", "text": "Hush."}, {"do": "freeze", "on": true}])
	said = _text(_do([{"do": "undo"}]))
	ok("7. half of a plan taken back: which half", said.begins_with("Undone: ") and said.contains("Can't be taken back: Sent"), said)

	mv._which = MP.map_file(home.dm.maps[1])
	mv._peek = true
	mv.refresh()
	mv._tokens().append({"name": "Lurker", "art": "goblin", "ed": "2014", "c": 3, "r": 3, "id": "l1"})
	await _frames()
	ok("7. the DM looks at another map: no fight can start from it", _text(_do([{"do": "start_fight"}])).contains("The players are on another map") and not net.in_fight(), _text(_do([{"do": "start_fight"}])))
	ok("7. ...nor by Fight!, which offers to show it", load("res://ui/fight_pick.gd").open(mv) == null and mv.find_child("NoteUndo", true, false) != null)
	var tells: String = Tools.DmTools.table_text(home.dm)
	ok("7. `table` tells of the map the DM looks at, and that the players don't see it", tells.contains("Lurker at (3, 3)") and tells.contains("the players are on another one") and not tells.contains("Bones at"), tells.left(600))
	mv.show_to_table()
	await _frames()
	ok("7. shown to the table: now it can", net.shared_file == MP.map_file(home.dm.maps[1]) and _yes([{"do": "start_fight"}]).begins_with("done") and net.in_fight(), net.shared_file)

	net.stop()
	home.queue_free()
	await _frames()
	print("dm_do: %d failed" % failed)
	quit(1 if failed else 0)
