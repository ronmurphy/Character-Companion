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
	print("%d failed" % fails)
	quit(1 if fails else 0)
