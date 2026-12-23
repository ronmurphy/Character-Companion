# What a play test (core/play_test.gd) may touch and must put back, at a table with a real player and two
# maps: a private map is asked about first and the players' own comes back; only the DM's tokens go back,
# those that joined later too; doors after Reset map; a second map shown; Stop hosting ends it; whose sheet
# asks for a concentration save. From the review of 2026-12-23, each found by its scripts.
# Run: CC_TABLE_PORTS=-19xxx CC_TABLE_CFG=… godot --headless -s res://tests/play_test_keep_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const TableNet := preload("res://core/table_net.gd")
const PT := preload("res://core/play_test.gd")
const MP := preload("res://core/map_photo.gd")
const Play := preload("res://core/play.gd")
const Storage := preload("res://core/storage.gd")
const Fight := preload("res://core/fight.gd")

const CHECKS := 23  # all of them: a crash half way isn't "0 failed"

var bad := 0
var ran := 0
var mv
var net
var pt
var out := ""

func ok(what: String, good: bool, got = "") -> void:
	ran += 1
	print(("PASS " if good else "FAIL ") + what + ("" if good else "\n       got: " + str(got).left(500)))
	if not good:
		bad += 1

func _initialize() -> void:
	create_timer(35, true, false, true).timeout.connect(func():
		print("FAIL STOPPED PARTWAY: the script never got to the end")
		quit(1))
	_run.call_deferred()

func _until(cond: Callable, ms := 6000) -> bool:
	var at := Time.get_ticks_msec()
	while Time.get_ticks_msec() - at < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _tok(id: String) -> Dictionary:
	return net.table_token(id)

func _map(name: String, toks: Array) -> Dictionary:
	var img := Image.create(480, 320, false, Image.FORMAT_RGB8)
	img.fill(Color(0.3, 0.4, 0.3))
	img.save_png(out.path_join(name))
	return {"map": out.path_join(name), "at": "2026-12-23 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5, "x": 0, "y": 0, "w": 1.0 / 24, "h": 1.0 / 16}, "named": true,
		"walls": [{"a": [20, 2], "b": [20, 3], "k": "door", "open": false}], "rooms": [], "tokens": toks}

static func _gob(id: String, c: int, r: int) -> Dictionary:
	return {"name": "Goblin " + id, "art": "goblin", "ed": "2014", "c": c, "r": r, "id": id}

# A real player at the table, on this device through a pipe (as a play test's are, but not one of them).
func _player(dev: String, name: String) -> Node:
	var ends: Array = load("res://core/loop_pipe.gd").pair()
	var id: int = net._next_peer
	net._next_peer += 1
	net.peers[id] = {"tcp": ends[0], "buf": PackedByteArray(), "out": [], "device": "", "name": "", "char": "", "state": "new", "at": Time.get_ticks_msec()}
	var n = TableNet.new()
	n.name = "Real_" + name
	n.as_dev = dev
	n.ch = {"id": "ch-" + name, "identity": {"name": name}, "classes": [{"name": "Fighter", "level": 3, "hitDie": 10}], "abilities": {}, "hp": {"base": 30}, "state": {}}
	root.add_child(n)
	n._tcp = ends[1]
	n._join_at = {"at": Time.get_ticks_msec()}
	n.role = "guest"
	await _until(func(): return net.peers.has(id) and str(net.peers[id].state) == "waiting")
	net.let_in(id, true)
	return n

func _door(rec: Dictionary) -> Dictionary:
	return rec.walls[0]

func _run() -> void:
	out = OS.get_cmdline_user_args()[0].path_join("play_test_keep")
	DirAccess.make_dir_recursive_absolute(out.path_join("mon"))
	load("res://core/monsters.gd").dir = out.path_join("mon")
	DmHome.PATH = out.path_join("dm.json")
	var a := _map("a.png", [_gob("a1", 15, 6)])
	var b := _map("b.png", [_gob("b1", 15, 6), _gob("b2", 20, 12)])
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "display": {"theme": "obsidian"}, "maps": [a, b]}))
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
	var maps: Array = net.ch.maps if not net.ch.is_empty() else mv.ch.maps
	Engine.time_scale = 12.0

	# ---- a private map, with a player at the table ----
	net.host(mv.ch, mv.on_save)
	maps = net.ch.maps
	var fa := MP.map_file(maps[0])
	var fb := MP.map_file(maps[1])
	net.share(maps[0])
	var eri = await _player("dev-eri", "Eri")
	ok("a real player is at the table, on map A", await _until(func(): return net.players().any(func(p): return str(p.name) == "Eri")) and net.shared_file == fa, net.players())
	if bad:
		quit(1)
		return
	await _until(func(): return maps[0].tokens.any(func(tk): return str(tk.get("owner", "")) == "dev-eri"))
	_pick(maps[1])
	await _frames(2)
	ok("the DM looks at map B, by themselves", MP.map_file(mv.current()) == fb and net.shared_file == fa, [mv.current().get("map"), net.shared_file])
	var got: Dictionary = PT.start(mv, {"level": 3})
	ok("a play test on it is asked about first, and nobody's shown it", got.get("show", false) == true and str(got.why).contains("Eri") and PT.of(self) == null and net.shared_file == fa, got)
	var win = load("res://ui/play_test.gd").open(mv)
	await _frames(2)
	win._go()
	await _frames(2)
	ok("…the window says so, and its button says what it does", win._why.contains("Eri") and win.find_children("*", "Label", true, false).any(func(l): return l.text == "Show it and start"), win._why)
	win._go()
	pt = PT.of(self)
	ok("a second tap: it's on, on map B", pt != null and net.shared_file == fb)
	if pt == null:
		quit(1)
		return
	await _until(func(): return net.players().size() == 6)
	ok("Eri's phone gets nothing of what the test puts back", await _until(func(): return eri.shared_file == fb) and maps[1].has("test_was") and not eri.host_rec().has("test_was") and not MP.table_record(maps[1]).has("test_was"), MP.table_record(maps[1]).keys())

	# ---- a fight with the real player's token in it, and a monster that joins ----
	pt.set_foes(false)
	for g in PT.GIRLS:
		pt.set_auto(str(g.key), false)  # nobody plays: the check moves them
	var et := func() -> Dictionary: return maps[1].tokens.filter(func(tk): return str(tk.get("owner", "")) == "dev-eri")[0]
	await _until(func(): return maps[1].tokens.any(func(tk): return str(tk.get("owner", "")) == "dev-eri"))
	et.call().merge({"c": 3, "r": 3}, true)
	var ids: Array = maps[1].tokens.filter(func(tk): return str(tk.id) != "b2").map(func(tk): return str(tk.id))
	mv._start_fight(ids, {}, ["b2"])
	await _until(func(): return net.in_fight() and pt._fight.size() > 0)
	et.call().merge({"c": 9, "r": 4}, true)
	net.fight_op({"op": "join", "id": "b2"}, mv._fight_tokens())
	ok("Goblin b2 joins the fight", not Fight.entry(net.fight, "b2").is_empty())
	for id in ["b1", "b2"]:
		_tok(id).merge({"c": 5, "r": 9, "hp": 0}, true)
	await create_timer(0.6 * 12, true, false, false).timeout
	mv.remove_token(mv._token_index("b2"))
	net.fight_op({"op": "end"})
	await _frames(3)
	ok("the same fight again: the one that joined stands where it stood", pt.can_again() and pt._again.tokens.any(func(x): return str(x.id) == "b2" and int(x.c) == 20), pt._again.get("ids"))

	# ---- Reset map, then a door the DM locks ----
	pt.reset_map()
	ok("Reset map: both goblins up where they were", int(_tok("b1").get("c", 0)) == 15 and int(_tok("b2").get("c", 0)) == 20 and int(_tok("b2").get("hp", 7)) > 0, [_tok("b1"), _tok("b2")])
	ok("…Eri's token stays where they walked it", int(et.call().c) == 9, et.call())
	ok("…and there's nothing to reset now", not pt.changed_map())
	_door(maps[1])["locked"] = true

	# ---- another map shown while it's on ----
	net.share(maps[0])
	_pick(maps[0])
	await _frames(3)
	ok("map A shown: remembered as it is", maps[0].has("test_was") and not pt.changed_map())
	_door(maps[0])["open"] = true
	maps[0]["seen"] = {"x": "y"}
	pt.stop()
	await _frames(3)
	ok("End test: A's door is shut and what was explored gone", _door(maps[0]).get("open", false) != true and not maps[0].has("seen"), maps[0].walls)
	ok("…B's door is still locked: the DM did that after Reset map", _door(maps[1]).get("locked", false) == true, maps[1].walls)
	ok("…Eri's token on B is where it was walked, the goblins as before, the four gone", int(et.call().c) == 9 and maps[1].tokens.size() == 3 and maps[1].tokens.all(func(tk): return str(tk.id).begins_with("b") == false or int(tk.get("hp", 7)) > 0), maps[1].tokens)

	# ---- the players' map again ----
	_pick(maps[1])
	PT.start(mv, {"level": 3, "show": true})
	pt = PT.of(self)
	await _until(func(): return net.players().size() == 6)
	pt.stop()
	await _frames(3)
	ok("a test on a private map ends: the players see theirs again", net.shared_file == fa and await _until(func(): return eri.shared_file == fa), [net.shared_file, eri.shared_file])

	# ---- whose concentration save ----
	_pick(maps[0])
	PT.start(mv, {"level": 5})
	pt = PT.of(self)
	await _until(func(): return net.players().size() == 6)
	for k in ["rose", "blanche"]:
		pt.seats[k].ch.state["concentration"] = "Bless"
	pt.set_auto("rose", false)
	load("res://ui/girls_sheet.gd").open(mv, pt, "rose")
	await _frames(4)
	var sheet = get_nodes_in_group("cc_sheets").filter(func(x): return is_same(x.ch, pt.seats.rose.ch))
	ok("Rose's sheet is open", sheet.size() == 1)
	pt.set_process(false)  # her saves are rolled by it: not yet
	pt.seats.blanche.take_hit({"id": "h1", "from": "x", "to": "Blanche", "dmg": 4, "type": "fire"})
	ok("a hit on Blanche: Rose owes no save, Blanche does", Play.conc_due(pt.seats.rose.ch).is_empty() and Play.conc_due(pt.seats.blanche.ch) == [4], [Play.conc_due(pt.seats.rose.ch), Play.conc_due(pt.seats.blanche.ch)])
	pt.seats.rose.take_hit({"id": "h2", "from": "x", "to": "Rose", "dmg": 4, "type": "fire"})
	pt._conc_saves()
	ok("Blanche's is rolled for her, and said", Play.conc_due(pt.seats.blanche.ch).is_empty() and str(pt.last.get("blanche", "")).begins_with("Bless: CON save "), pt.last)
	ok("…it ends when it fails", (Play.concentration(pt.seats.blanche.ch) == "") == str(pt.last.blanche).ends_with("it ends"), pt.last)
	ok("Rose, on Me with her sheet open, is asked there", Play.conc_due(pt.seats.rose.ch) == [4], Play.conc_due(pt.seats.rose.ch))
	pt.set_process(true)

	# ---- Stop hosting ----
	var bar = pt.bar
	net.stop()
	await _frames(4)
	ok("Stop hosting ends the test: no cards, its tokens gone", PT.of(self) == null and not is_instance_valid(bar) and not maps[0].tokens.any(func(tk): return str(tk.get("owner", "")).begins_with("test:")) and not maps[0].has("test_was"))
	ok("…and another can be started", PT.start(mv, {"level": 3}).is_empty() and PT.of(self) != null)
	PT.of(self).stop()
	eri.queue_free()
	if ran != CHECKS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CHECKS is old)" % [ran, CHECKS])
		bad += 1
	print("play_test_keep: %d failed" % bad)
	quit(1 if bad else 0)

func _pick(rec: Dictionary) -> void:
	mv._which = MP.map_file(rec)
	mv._peek = true
	mv.refresh()
