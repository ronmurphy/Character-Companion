# The play history (core/play_history.gd): hosting records a session to its own folder (CC_HISTORY_DIR)
# as it happens, and reading it back rebuilds the table at any moment: the map (its picture copied
# beside the file), tokens appearing, moving, changing and leaving, a log entry and its later change,
# the fight's turn, who's there, the end. A test never writes to the user's Documents.
#   CC_TABLE_PORTS=400 CC_HISTORY_DIR=/tmp/h CC_TABLE_CFG=/tmp/h/t.cfg godot --headless --path app -s res://tests/history_check.gd -- /tmp/h
extends SceneTree

const PH := preload("res://core/play_history.gd")
var fails := 0

func eq(what: String, cond: bool, got = "") -> void:
	print(("ok   " if cond else "FAIL ") + what + ("" if cond else "  " + str(got)))
	if not cond:
		fails += 1

func _wait(s: float) -> void:
	await create_timer(s).timeout

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var dir := OS.get_environment("CC_HISTORY_DIR")
	if dir == "" or OS.get_environment("CC_TABLE_PORTS") == "":
		print("FAIL set CC_TABLE_PORTS and CC_HISTORY_DIR")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	eq("a test's history goes to its own folder", PH.dir() == dir, PH.dir())
	eq("names Windows takes", PH.safe("Morrow's: table?") == "Morrow's- table-")
	var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.3, 0.2))
	img.save_jpg(dir.path_join("the-map.jpg"))
	var ch: Dictionary = JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").load_char()))
	ch.merge({"id": "h1", "identity": {"name": "Tamsin Vale"}}, true)
	ch["maps"] = [{"map": dir.path_join("the-map.jpg"), "grid": {"across": 8, "down": 6}, "tokens": [{"name": "Goblin", "art": "goblin", "c": 6, "r": 5, "id": "gob1", "hp": 7}]}]
	var net = load("res://core/table_net.gd").get_net(self)
	net.host(ch, func(): pass)
	net.share(ch.maps[0])
	await _wait(1.2)
	var rec: Dictionary = net.host_rec()
	eq("recording while hosting", str(net.history.path).begins_with(dir) and str(net.history.path).ends_with(".jsonl"), net.history.path)
	# Play: the goblin walks, a wolf comes, the goblin is hit (a log line, then its change), a fight turn, the wolf goes.
	for tk in rec.tokens:
		if tk.get("id", "") == "gob1":
			tk.c = 3
	net.tokens_changed(rec)
	await _wait(1.0)
	# A moment between the goblin's walk (recorded at the next look, within 0.5 s) and what comes
	# next (times are kept to a tenth of a second, so not right at the edge: it failed there once).
	var t_mid: float = (Time.get_ticks_msec() - int(net.history._t0)) / 1000.0 - 0.25
	rec.tokens.append({"name": "Wolf", "art": "wolf", "c": 1, "r": 1, "id": "wolf1"})
	net.tokens_changed(rec)
	net.log_put({"id": "hit1", "k": "hit", "who": "Tamsin Vale", "dmg": 5})
	net.log_put({"id": "hit1", "dmg": 6})
	net.fight = {"id": "f1", "round": 1, "cur": "gob1"}
	net.fight_changed.emit()
	await _wait(0.8)
	for tk in rec.tokens:
		if tk.get("id", "") == "gob1":
			tk.hp = 1
	rec.tokens = rec.tokens.filter(func(x): return x.get("id", "") != "wolf1")
	net.pics["guest1"] = "ZmFjZQ=="  # a player's picture came
	net.pics["test:dorothy"] = "Z2lybA=="  # the test party's: the app's own, not kept
	net.tokens_changed(rec)
	await _wait(0.8)
	var file: String = net.history.path
	net.stop()
	await _wait(0.8)
	eq("stopped hosting: the file closed", str(net.history.path) == "")
	var ev := PH.read(file)
	eq("events written, start first and end last", ev.size() > 5 and ev[0].k == "start" and ev[-1].k == "end", ev.map(func(e): return e.k))
	eq("the map's picture beside it", FileAccess.file_exists(file.trim_suffix(".jsonl") + ".map-1.jpg"))
	var end := PH.state_at(ev)
	eq("at the end: the goblin at 3,5 with 1 HP", end.tokens.has("gob1") and int(end.tokens.gob1.c) == 3 and int(end.tokens.gob1.hp) == 1, end.tokens)
	eq("the wolf has gone", not end.tokens.has("wolf1"))
	eq("the hit, changed to 6", end.log.size() == 1 and int(end.log[0].dmg) == 6 and end.log[0].who == "Tamsin Vale", end.log)
	eq("the fight's turn", str(end.fight.get("cur", "")) == "gob1")
	eq("who was there", end.players.size() >= 1 and str(end.players[0]).begins_with("Tamsin Vale"), end.players)
	eq("a player's face, for the recap", end.faces.get("guest1", "") == "ZmFjZQ==" and not end.faces.has("test:dorothy") and str(ev[0].dev) == str(net.my_id()), end.faces)
	eq("it ended", end.ended)
	var mid := PH.state_at(ev, t_mid)
	eq("mid-way: the goblin had walked, no wolf yet, no hit yet", int(mid.tokens.gob1.c) == 3 and not mid.tokens.has("wolf1") and mid.log.is_empty(), [mid.tokens, mid.log])
	eq("a move is a move, not the whole token again", ev.any(func(e): return e.k == "move" and e.id == "gob1"))
	eq("its length", PH.duration(ev) > 2.0, PH.duration(ev))
	# A crash cuts the last line short: the rest still reads.
	var f := FileAccess.open(file, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_string("{\"k\": \"move\", \"id\": \"gob")
	f.close()
	eq("a line cut short is skipped", PH.read(file).size() == ev.size())
	await _fuller(net, ch, dir)
	await _players_copy(net, ch, dir)
	print("%d failed" % fails)
	quit(1 if fails else 0)

# The weekly comic's record (the user, 2026-12-24): the walls and a door that opens, the game clock, and
# the History's lines in words.
func _fuller(net, ch: Dictionary, dir: String) -> void:
	var Monsters = load("res://core/monsters.gd")
	var Walls = load("res://core/walls.gd")
	ch.maps[0]["tokens"] = [{"name": "Goblin", "art": "goblin", "c": 6, "r": 5, "id": "gob1", "hp": 7, "hp_max": 7}, {"name": "The innkeeper", "art": "commoner", "c": 1, "r": 1, "id": "inn1", "npc": "np1"}]
	ch.maps[0]["npcs"] = [{"id": "np1", "name": "Tamas Rook", "who": "an innkeeper with a limp", "key": "commoner", "shown": "The innkeeper", "notes": "the murderer"}, {"id": "np2", "name": "Nobody Yet", "key": "commoner"}]
	ch.maps[0]["walls"] = [Walls.make(Vector2(2, 0), Vector2(2, 3)), Walls.make(Vector2(2, 3), Vector2(2, 4), "door")]
	# The DM's own picture of a goblin (the app's commoner has none of theirs).
	Monsters.dir = dir.path_join("my-monsters")
	Monsters._my_files = null
	DirAccess.make_dir_recursive_absolute(Monsters.my_dir())
	Image.create(8, 8, false, Image.FORMAT_RGB8).save_png(Monsters.my_dir().path_join("goblin.png"))
	net.combat_log = []
	net.host(ch, func(): pass)
	net.share(ch.maps[0])
	await _wait(1.2)
	var file: String = net.history.path
	net.host_rec().walls[1]["open"] = true
	net.host_rec()["light"] = "dark"
	net.peers[91] = {"tcp": null, "state": "in", "device": "dev-eri", "name": "Phone", "char": "Eri", "out": []}
	net.dm = net.my_id()
	net.sheets["dev-eri"] = {"identity": {"name": "Eri", "species": "Wood Elf"}, "classes": [{"name": "Rogue", "level": 3}, {"name": "Cleric", "level": 1}]}
	net.history._check_heroes()
	net.history._check_heroes()  # nothing new: not written again
	net.peers.erase(91)
	net.clock_op({"op": "add", "s": 3600})
	net.log_put({"id": "h2", "k": "hit", "from": "Longsword (Tamsin Vale)", "to": "Goblin", "to_id": "gob1", "taken": 5, "type": "slashing", "monster": true, "hp": 2, "hp_max": 7, "at": 1.0,
		"rolls": [{"t": "to hit d20 (12) + 6 = 18", "vs": "AC 15"}]})
	await _wait(0.8)
	net.stop()
	await _wait(0.7)
	var ev := PH.read(file)
	eq("the DM's own copy says so", ev[0].get("eyes", "") == "dm", ev[0])
	var ws := ev.filter(func(e): return e.k == "walls")
	eq("the walls once, and again when a door opens", ws.size() == 2 and ws[0].walls.size() == 2 and not ws[0].walls[1].get("open", false) and ws[1].walls[1].get("open", false) == true, ws)
	eq("the map's own wall and door look with them", ws.all(func(w): return w.get("wall_tex", "") == "auto" and w.get("door_tex", "") == "oak"), ws)
	var cl := ev.filter(func(e): return e.k == "clock")
	eq("the game clock, before and after an hour", cl.size() == 2 and int(cl[1].s) - int(cl[0].s) == 3600 and str(cl[1].w).begins_with("Day "), cl)
	var hit: Dictionary = ev.filter(func(e): return e.k == "log" and e.e.id == "h2")[0]
	eq("a hit in the History's words, the DM's with its HP", hit.get("w", []) == ["Longsword (Tamsin Vale) → Goblin", "5 slashing · HP 2/7 · Bloodied"], hit.get("w"))
	eq("how hurt, and how hard for its size", [hit.get("hurt"), hit.get("hard")] == ["Bloodied", "huge"], hit)
	var npcs := ev.filter(func(e): return e.k == "npc")
	eq("the NPC on the map: who they are, once; not one who isn't on it", npcs.size() == 1 and [npcs[0].name, npcs[0].who, npcs[0].art] == ["Tamas Rook", "an innkeeper with a limp", "commoner"], npcs)
	var heroes := ev.filter(func(e): return e.k == "hero" and e.id == "dev-eri")
	eq("who a player's character is: species and classes, once", heroes.size() == 1 and [heroes[0].who, heroes[0].kin, heroes[0].cls] == ["Eri", "Wood Elf", ["Rogue 3", "Cleric 1"]], heroes)
	eq("the place's light, and when it changes", ev.filter(func(e): return e.k == "light").map(func(e): return e.w) == ["day", "dark"], ev.filter(func(e): return e.k == "light"))
	eq("what kind of creature a token is", ev.any(func(e): return e.k == "tok" and e.tk.id == "gob1" and e.get("type", "") == "humanoid"))
	eq("never the DM's notes", not FileAccess.get_file_as_string(file).contains("murderer"))
	var arts := ev.filter(func(e): return e.k == "art")
	eq("the DM's own picture beside the file, not the app's", arts.size() == 1 and arts[0].key == "goblin" and FileAccess.file_exists(file.get_base_dir().path_join(str(arts[0].file))), arts)
	Monsters.dir = ""
	Monsters._my_files = null
	var end := PH.state_at(ev)
	eq("read back: the open door, the clock, the NPC", end.walls.walls[1].get("open", false) == true and end.clock == str(cl[1].w) and end.npcs.np1.name == "Tamas Rook", [end.walls, end.clock, end.npcs])
	ch.maps[0].erase("npcs")

# A device that isn't the DM's writes only what its player may know: a player who hosts, and one who
# asked for a copy at someone else's table.
func _players_copy(net, ch: Dictionary, dir: String) -> void:
	var Walls = load("res://core/walls.gd")
	ch.maps[0]["tokens"] = [{"name": "Goblin", "art": "goblin", "c": 6, "r": 5, "id": "gob1", "hp": 7, "hp_max": 7, "roster": "x"},
		{"name": "Goblin", "art": "goblin", "c": 0, "r": 5, "id": "gob2", "hp": 7, "hp_max": 7},
		{"name": "Lurker", "art": "ghoul", "c": 1, "r": 1, "id": "lurk1", "hp": 22, "hp_max": 22},
		{"name": "Tamsin Vale", "c": 3, "r": 3, "id": "tam1", "owner": net.my_id(), "hp": 9, "npc": "np9"}]
	ch.maps[0]["npcs"] = [{"id": "np9", "name": "Really a Spy", "who": "the baron's spy", "key": "commoner"}]  # an NPC a player was given to play: still the DM's words
	# Tamsin at (3, 3): the wall on her left has a secret door in it, and behind it there's one she can't see.
	ch.maps[0]["walls"] = [Walls.make(Vector2(2, 0), Vector2(2, 3)), Walls.make(Vector2(2, 3), Vector2(2, 4), "door").merged({"tex": "secret", "locked": true, "dc": 17}), Walls.make(Vector2(2, 4), Vector2(2, 8)),
		Walls.make(Vector2(1, 0), Vector2(1, 8))]
	net.combat_log = []
	net.host(ch, func(): pass)
	net.dm = "gabes-laptop"  # somebody else runs the game
	net.share(ch.maps[0])
	await _wait(1.2)
	var file: String = net.history.path
	net.fight = {"id": "f2", "round": 1, "cur": "lurk1", "list": [{"id": "lurk1", "name": "Lurker", "init": 19}]}
	net.fight_changed.emit()
	net.log_put({"id": "s1", "k": "check", "who": "Lurker", "what": "Stealth", "total": 21, "dm_only": true, "at": 1.0})
	await _wait(0.8)
	var before := FileAccess.get_file_as_string(file)
	eq("a player who hosts: the copy says so", before.contains("\"eyes\":\"player\""), before.left(300))
	eq("nothing of a creature the History hasn't named, nor its secret check", not before.contains("Lurker") and not before.contains("lurk1") and not before.contains("Goblin"), before)
	eq("the players' own tokens, without hit points", before.contains("tam1") and not before.contains("\"hp\""), before)
	var saw: Array = PH.state_at(PH.read(file)).walls.get("walls", [])
	eq("the wall she sees, in one piece: not a word of its secret door, nor of the wall behind it", saw.size() == 1 and str(saw[0].k) == "wall" and [saw[0].a, saw[0].b].map(func(p): return [int(p[0]), int(p[1])]) == [[2, 0], [2, 8]] and not before.contains("secret") and not before.contains("\"dc\"") and not before.contains("locked"), saw)
	eq("the round, not the list", before.contains("\"round\":1") and not before.contains("\"init\""))
	net.log_put({"id": "h3", "k": "hit", "from": "Longsword (Tamsin Vale)", "to": "Goblin", "to_id": "gob1", "taken": 5, "type": "slashing", "monster": true, "hp": 2, "hp_max": 7, "how": "18 vs AC 15", "at": 1.0, "new_secret": 3,
		"rolls": [{"t": "to hit d20 (12) + 6 = 18", "vs": "AC 15"}, {"t": "its save d20 (3) + 1 = 4", "dm": true}]})
	await _wait(0.8)
	# What a player wears and holds: told by their device, written when it changes.
	net.peers[90] = {"tcp": null, "state": "in", "device": "dev-eri", "name": "Phone", "char": "Eri", "out": []}
	net._host_message(90, {"t": "me", "frame": "", "ds": "", "worn": ["Chain Mail", "Shield", "  ", "Mace"]})
	net._host_message(90, {"t": "me", "frame": "", "ds": "down", "worn": ["Chain Mail", "Shield", "Mace"]})
	net._host_message(90, {"t": "me", "frame": "", "ds": "", "worn": ["Chain Mail", "Warhammer"]})
	net.changed.emit()  # something else at the table: her gear isn't written again
	net.peers[90].erase("worn")  # just back on a new connection
	net.changed.emit()
	net.peers.erase(90)
	# The house rule off: a player isn't told how hurt a creature is, only how they are themselves.
	net.house = {"use": "on", "hurt": "off"}
	net.log_put({"id": "h4", "k": "hit", "from": "Longsword (Tamsin Vale)", "to": "Goblin", "to_id": "gob1", "taken": 1, "type": "slashing", "monster": true, "hp": 1, "hp_max": 7, "at": 2.0})
	net.log_put({"id": "h5", "k": "hit", "from": "Goblin", "from_id": "gob1", "to": "Tamsin Vale", "to_dev": "x", "taken": 3, "type": "piercing", "hp": 2, "hp_max": 31, "at": 3.0})
	net.house = {}
	net.log_put({"id": "ar", "k": "area", "who": "Eri", "name": "Burning Hands", "in": ["Goblin"], "in_ids": ["gob1"], "at": 3.5})
	net.log_put({"id": "ht", "k": "heal", "who": "Eri", "to": "Goblin", "tok": "gob1", "n": 2, "at": 3.6})
	net.log_put({"id": "mk", "k": "mark", "by": "Eri", "dev": "dev-eri", "of": "h4", "about": "Longsword (Tamsin Vale) → Goblin", "text": "take that", "at": 4.0})
	await _wait(0.3)
	# She steps through to the other side: what she sees there is in it by the end, not a line for each step.
	for tk in net.host_rec().tokens:
		if tk.get("id", "") == "tam1":
			tk.c = 1
	net.tokens_changed(net.host_rec())
	await _wait(1.2)
	var so_far := PH.read(file).filter(func(e): return e.k == "walls").size()
	net.stop()
	await _wait(0.7)
	var ev := PH.read(file)
	var ws := ev.filter(func(e): return e.k == "walls")
	eq("the walls again before the end, the one behind too; not at each step", so_far == 1 and ws.size() == 2 and ws[1].walls.size() == 2 and not JSON.stringify(ws).contains("secret"), [so_far, ws])
	var hit: Array = ev.filter(func(e): return e.k == "log" and e.e.id == "h3")
	eq("a hit in the words the player reads: no HP", hit.size() == 1 and hit[0].w == ["Longsword (Tamsin Vale) → Goblin", "5 slashing · Bloodied"] and hit[0].get("hurt") == "Bloodied", hit)
	eq("only this device's own character's species and class, and no creature's kind", ev.filter(func(e): return e.k == "hero").map(func(e): return e.id) == [net.my_id()] and not ev.any(func(e): return e.k == "tok" and e.has("type")), ev.filter(func(e): return e.k == "hero"))
	eq("this device's own character's gear too", ev.any(func(e): return e.k == "gear" and e.id == net.my_id() and "Mace" in e.worn))
	var gear := ev.filter(func(e): return e.k == "gear" and e.who == "Eri")
	eq("what Eri wears, and when it changes; not her coming back", gear.map(func(e): return [e.who, e.worn]) == [["Eri", ["Chain Mail", "Shield", "Mace"]], ["Eri", ["Chain Mail", "Warhammer"]]], gear)
	eq("read back: what she wears at the end", PH.state_at(ev).worn.get("dev-eri") == ["Chain Mail", "Warhammer"])
	var line := func(id: String) -> Dictionary: return ev.filter(func(e): return e.k == "log" and e.e.id == id)[0]
	eq("the house rule off: nothing on how hurt a creature is", not line.call("h4").has("hurt") and not line.call("h4").has("hard") and line.call("h4").w[1] == "1 slashing", line.call("h4"))
	eq("…a player's own, still in the file", [line.call("h5").get("hurt"), line.call("h5").get("hard")] == ["Barely standing", "light"], line.call("h5"))
	eq("a heart, with its words and its line", [line.call("mk").e.get("text"), line.call("mk").e.get("of"), line.call("mk").w[0]] == ["take that", "h4", "Eri marked Longsword (Tamsin Vale) → Goblin"], line.call("mk"))
	eq("no NPCs of the DM's", not ev.any(func(e): return e.k == "npc") and not FileAccess.get_file_as_string(file).contains("spy"))
	eq("only what's equipped", net.worn_of({"items": [{"name": "Shield", "equipped": true}, {"name": "Rope"}, {"name": "Torch", "equipped": false}, {"name": "Dart", "equipped": true, "quantity": 0}]}) == ["Shield"])
	ch.maps[0].erase("npcs")
	eq("its dice without the AC, not the DM's own", hit.size() == 1 and hit[0].e.get("rolls", []) == [{"t": "to hit d20 (12) + 6 = 18"}], hit)
	eq("and none of its other fields", hit.size() == 1 and not hit[0].e.has("hp") and not hit[0].e.has("how") and not hit[0].e.has("new_secret"), hit)
	var gob: Array = ev.filter(func(e): return e.k == "tok" and e.tk.id == "gob1")
	eq("the creature it names, and its square", gob.size() == 1 and int(gob[0].tk.c) == 6 and int(gob[0].tk.r) == 5 and not gob[0].tk.has("hp") and not gob[0].tk.has("roster"), gob)
	eq("the other Goblin, that no line is about, isn't in it", not FileAccess.get_file_as_string(file).contains("gob2"))
	eq("it hasn't gone because it wasn't looked at", not ev.any(func(e): return e.k == "gone"))
	# A player at someone else's table: only when they asked for it.
	var Dock = load("res://ui/dm_dock.gd")
	var prefs: String = Dock.PREFS
	Dock.PREFS = dir.path_join("night.cfg")
	net.role = "guest"
	net.status = "At Gabe's table"
	net._dm = "gabes-laptop"
	eq("a player's device keeps nothing by itself", not net.history._wanted())
	PH.set_night(true)
	eq("until its player asks for a copy", net.history._wanted())
	net.status = "Looking for the table"
	eq("and only while at the table", not net.history._wanted())
	# The screen off, or the Wi-Fi gone for a moment: the same file goes on when they're back (the
	# review, 2026-12-24: every screen-off began another).
	net.process_mode = Node.PROCESS_MODE_DISABLED  # nothing to reach: only the recorder looks
	net.history.process_mode = Node.PROCESS_MODE_ALWAYS
	var look := func(status: String, retry: Dictionary) -> String:
		net.status = status
		net._retry = retry
		net.changed.emit()
		net.combat_changed.emit()
		net.fight_changed.emit()
		await _wait(0.7)
		return net.history.path
	var x1 := {"id": "x1", "k": "check", "who": "Eri", "what": "Stealth", "total": 12, "at": 1.0}
	net.table_name = "Gabe's table"
	net.combat_log = [x1]
	var one: String = await look.call("At Gabe's table", {})
	eq("a copy is on its way", one != "" and FileAccess.file_exists(one), one)
	var away := {"ip": "", "port": 0, "at": Time.get_ticks_msec() + 1000000}
	eq("the table lost: the file waits", await look.call("Lost Gabe's table, trying again…", away) == one, net.history.path)
	net.combat_log = []
	eq("…and while the host has to let them in", await look.call("Waiting for Gabe's table to let you in…", away) == one, net.history.path)
	net.combat_log = [x1, x1.merged({"id": "x2", "at": 2.0}, true)]
	eq("back: it goes on", await look.call("At Gabe's table", {}) == one, net.history.path)
	var kinds := PH.read(one).filter(func(e): return e.k in ["start", "end", "log", "log_clear"]).map(func(e): return e.k if e.k != "log" else e.e.id)
	eq("one night, each line once, nothing cleared", kinds == ["start", "x1", "x2"], kinds)
	PH.set_night(false)
	eq("the switch turned off while away: it ends", await look.call("Lost Gabe's table, trying again…", away) == "", net.history.path)
	PH.set_night(true)
	eq("…and nothing begins till they're back", await look.call("Lost Gabe's table, trying again…", away) == "", net.history.path)
	var two: String = await look.call("At Gabe's table", {})
	eq("back: a file of its own", two != "" and two != one, two)
	eq("another table: that one's over", await look.call("Asking to join…", {}) == "", net.history.path)
	net.history.process_mode = Node.PROCESS_MODE_INHERIT
	net.process_mode = Node.PROCESS_MODE_INHERIT
	net.table_name = ""
	net.combat_log = []
	net.role = ""
	net.status = ""
	net._dm = ""
	Dock.PREFS = prefs
