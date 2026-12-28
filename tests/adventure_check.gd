# The test party finds its own way (core/adventure.gd, core/scout.gd, ui/play_test.gd's Explore): what they know
# and where they look next, a whole time through a small map with a locked and a secret door, the objective, the
# end report, Reset map, and a test the app was closed in the middle of.
# Run: CC_TABLE_PORTS=-19xxx CC_TABLE_CFG=… godot --headless -s res://tests/adventure_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const PT := preload("res://core/play_test.gd")
const Scout := preload("res://core/scout.gd")
const Walls := preload("res://core/walls.gd")
const Win := preload("res://ui/play_test.gd")
const Storage := preload("res://core/storage.gd")

var bad := 0
var out := ""
var mv
var pt
var runs := []

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "\n       got: " + str(got).left(600)))
	if not good:
		bad += 1

func _initialize() -> void:
	create_timer(58, true, false, true).timeout.connect(func():
		print("FAIL STOPPED PARTWAY: the script never got to the end")
		quit(1))
	_run.call_deferred()

func _until(cond: Callable, ms := 15000) -> bool:
	var at := Time.get_ticks_msec()
	while Time.get_ticks_msec() - at < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _at(tk: Dictionary) -> Vector2i:
	return Vector2i(int(tk.get("c", -1)), int(tk.get("r", -1)))

# A hall down the left (x 0 to 12); a room at the top right behind a shut door, one at the bottom right behind
# a locked door out of that room, and a secret door from the hall into it.
func _map() -> Array:
	return [{"a": [12, 0], "b": [12, 4], "k": "wall"}, {"a": [12, 4], "b": [12, 5], "k": "door", "open": false}, {"a": [12, 5], "b": [12, 12], "k": "wall"},
		{"a": [12, 12], "b": [12, 13], "k": "door", "open": false, "tex": "secret"}, {"a": [12, 13], "b": [12, 16], "k": "wall"},
		{"a": [12, 8], "b": [18, 8], "k": "wall"}, {"a": [18, 8], "b": [19, 8], "k": "door", "open": false, "locked": true, "dc": 1}, {"a": [19, 8], "b": [24, 8], "k": "wall"}]

func _scout() -> void:
	var walls := _map()
	var s := Scout.new(24, 16)
	s.walls(walls)
	s.look(Vector2i(4, 8), Walls.sight_walls({"walls": walls}), 30.0)
	ok("they know the hall they stand in, and nothing behind its doors", s.known.has(Vector2i(11, 1)) and s.known.has(Vector2i(0, 15)) and not s.known.has(Vector2i(13, 4)) and not s.known.has(Vector2i(13, 12)), s.known.size())
	var go := s.next(Vector2i(4, 8))
	ok("next: the shut door they can see, never the secret one", go.get("kind") == Scout.DOOR and go.door == 1 and go.to == Vector2i(11, 4) and go.path.size() == 7 and go.path[-1] == Vector2i(11, 4), go)
	walls[1].open = true
	s.walls(walls)
	s.look(Vector2i(12, 4), Walls.sight_walls({"walls": walls}), 30.0)
	ok("through it, they see the room", s.known.has(Vector2i(20, 6)) and not s.known.has(Vector2i(20, 10)))
	go = s.next(Vector2i(12, 4))
	ok("then the locked door, last", go.get("kind") == Scout.LOCK and go.door == 6 and go.to == Vector2i(18, 7), go)
	s.stuck[Scout.door_key(walls[6])] = true
	ok("…once: when it beat them there's nothing left", s.next(Vector2i(12, 4)).is_empty(), s.next(Vector2i(12, 4)))
	ok("they saw about three quarters of the map", absf(s.share(Vector2i(4, 8), walls) - 0.75) < 0.02, s.share(Vector2i(4, 8), walls))
	ok("a way to somebody they've seen; none to one across the wall", s.way_to(Vector2i(4, 8), Rect2i(20, 3, 1, 1)).path.size() == 15 and s.way_to(Vector2i(4, 8), Rect2i(20, 12, 1, 1)).is_empty(), s.way_to(Vector2i(4, 8), Rect2i(20, 3, 1, 1)))
	# One standing right behind a shut door, in a square they've seen: they go to the door, not to the wall beside it.
	var shut := _map()
	var c := Scout.new(24, 16)
	c.walls(shut)
	c.look(Vector2i(4, 8), Walls.sight_walls({"walls": shut}), 30.0)
	c.known[Vector2i(12, 4)] = true
	go = c.way_to(Vector2i(11, 5), Rect2i(12, 4, 1, 1))
	ok("one right behind a shut door: they go and open it", go.get("to") == Vector2i(11, 4) and go.kind == Scout.DOOR and go.door == 1, go)
	var far := Scout.new(60, 10)
	far.walls([])
	far.look(Vector2i(5, 5), [], 8.0)
	go = far.next(Vector2i(5, 5))
	ok("in the dark they see 40 ft, and walk to the edge of it", not far.known.has(Vector2i(20, 5)) and go.get("kind") == Scout.FREE and go.path.size() >= 5, go)
	var n := far.known.size()
	far.look(go.to, [], 8.0)
	ok("…and from there see farther", far.known.size() > n + 20, [n, far.known.size()])

func _run() -> void:
	out = OS.get_cmdline_user_args()[0].path_join("adventure")
	DirAccess.make_dir_recursive_absolute(out.path_join("mon"))
	load("res://core/monsters.gd").dir = out.path_join("mon")
	DmHome.PATH = out.path_join("dm.json")
	var img := Image.create(480, 320, false, Image.FORMAT_RGB8)
	img.fill(Color(0.3, 0.4, 0.3))
	img.save_png(out.path_join("map.png"))
	_scout()
	var toks := [{"name": "Snick", "art": "goblin", "ed": "2014", "c": 20, "r": 3, "id": "m0", "hp": 3, "hp_max": 7}, {"name": "Grub (Goblin)", "art": "goblin", "ed": "2014", "c": 22, "r": 5, "id": "m1"},
		{"name": "The Chief", "art": "goblin", "ed": "2014", "c": 20, "r": 13, "id": "boss"}, {"name": "Moss", "art": "goblin", "ed": "2014", "c": 8, "r": 2, "id": "npc", "npc": "n1"},
		{"name": "Dorothy", "color": "#fff", "c": 1, "r": 1, "id": "left", "owner": "test:dorothy"}]
	# Kept as the app left it, closed in the middle of a test: the door she opened, a goblin she killed.
	var walls := _map()
	walls[1].open = true
	var was: Array = _map().filter(func(w): return w.k == "door").map(func(w): return load("res://core/checks.gd").door_was(w).merged({"a": w.a, "b": w.b}))
	var rec := {"map": out.path_join("map.png"), "at": "2026-12-22 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5, "x": 0, "y": 0, "w": 1.0 / 24, "h": 1.0 / 16}, "named": true,
		"npcs": [{"id": "n1", "name": "Moss", "mood": "friendly", "key": "goblin", "ed": "2014"}],
		"walls": walls, "rooms": [{"id": "ra", "name": "The guardroom", "pts": [[12, 0], [24, 0], [24, 8], [12, 8]]}, {"id": "rb", "pts": [[12, 8], [24, 8], [24, 16], [12, 16]]}], "encounters": [{"id": "e1", "name": "The Chief's hall", "room": "rb"}], "tokens": toks,
		"test_was": {"seen": null, "doors": was, "tokens": [{"name": "Grub (Goblin)", "art": "goblin", "ed": "2014", "c": 21, "r": 5, "id": "m1"}]}}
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
	var map: Dictionary = mv.current()
	ok("the app was closed in the middle of a test: its party is gone and the map as it was, at once", not map.has("test_was") and map.tokens.size() == 4 and not map.tokens.any(func(x): return str(x.get("owner", "")) != "")
		and map.walls[1].get("open", false) == false and int(map.tokens[1].c) == 21, map.tokens)
	load("res://core/edition.gd").lock = "2014"

	ok("the test starts", PT.start(mv, {"level": 5, "leader": "rose"}).is_empty())
	pt = PT.of(self)
	pt.explored.connect(func(r): runs.append(r))
	await _until(func(): return pt.net.players().size() >= 5)
	await _frames(4)
	ok("they play by the rules this map's monsters are from", pt.year == "2014" and PT.map_year({"tokens": [{"ed": "2024"}, {"ed": "2024"}, {"ed": "2014"}]}) == "2024", pt.year)
	for i in 4:
		var tk: Dictionary = pt.token(PT.GIRLS[i].key)
		tk.c = 9 + i % 2
		tk.r = 10 + i / 2
	mv._drop(pt.token("dorothy"), Vector2i(2, 9))
	ok("the first drag brings the other three along", PT.GIRLS.all(func(g): return _at(pt.token(g.key)).distance_to(Vector2i(2, 9)) < 3.0), PT.GIRLS.map(func(g): return _at(pt.token(g.key))))
	mv._drop(pt.token("sophia"), Vector2i(8, 9))
	ok("…after that each goes alone", _at(pt.token("sophia")) == Vector2i(8, 9) and _at(pt.token("rose")).x < 5)
	mv._drop(pt.token("sophia"), Vector2i(1, 10))
	var began := PT.GIRLS.map(func(g): return _at(pt.token(g.key)))

	# The window: who leads and the objective.
	Win._was.leader = "rose"
	var w = Win.explore(mv, pt)
	await _frames(2)
	var goals: Array = w._list.find_child("Goals", true, false).get_children().filter(func(c): return str(c.name).begins_with("Goal_")).map(func(c): return str(c.name))
	ok("the objective: clear the map, or one of the hostile monsters", goals.size() == 4 and goals[0] == "Goal_clear" and "Goal_boss" in goals and not "Goal_npc" in goals, goals)
	Win._was.goal = "boss"
	Engine.time_scale = 30.0
	w._go_in()
	ok("they're on their way", pt.exploring() and pt.adv.goal == {"id": "boss", "name": "The Chief"} and pt.bar.words("").ends_with("to kill The Chief"), pt.bar.words(""))
	await _until(func(): return pt.net.in_fight())
	var in_it: Array = pt.net.fight.get("list", []).map(func(e): return str(e.id))
	ok("the first fight: the two in the guardroom, not the one behind the locked door nor the friendly one", "m0" in in_it and "m1" in in_it and not "boss" in in_it and not "npc" in in_it, in_it)
	ok("…the door open, and all four in it", map.walls[1].get("open", false) and PT.GIRLS.all(func(g): return str(pt.token(g.key).id) in in_it))
	var clash := false
	while runs.is_empty() and Time.get_ticks_msec() < 90000:  # (8 s alone; 40 was too short on a busy laptop, 2026-12-28)
		await process_frame
		if pt.net.in_fight() and int(pt.net.fight.get("round", 0)) == 0:  # (later they may walk through each other)
			var sq := {}
			for g in PT.GIRLS:
				sq[_at(pt.token(g.key))] = true
			clash = clash or sq.size() < 4
	ok("they got through it", runs.size() == 1, [pt.adv.said, pt.net.in_fight(), pt.doing])
	if runs.is_empty():
		quit(1)
		return
	var r: Dictionary = runs[0]
	ok("the objective is met", r.how == "met" and Win.ran(r) == "Objective met: The Chief is dead", [r.how, Win.ran(r)])
	ok("two fights, in the rooms they were in", r.fights.size() == 2 and r.fights[0].place == "The guardroom" and r.fights[1].place == "The Chief's hall" and r.fights[0].foes.size() == 2, r.fights)
	ok("the locked door, picked or forced", r.locks.size() == 1 and r.locks[0].ok and r.locks[0].by != "" and int(r.locks[0].dc) == 1, r.locks)
	ok("the secret door is in the report, and still shut", r.secrets.size() == 1 and not map.walls[3].get("open", false), r.secrets)
	ok("nobody on somebody else's square when a fight begins", not clash)
	ok("no report window for each fight, one at the end", get_nodes_in_group("cc_play_test_window").size() == 1 and pt.reports.size() == 2)
	await _frames(3)
	var win = get_first_node_in_group("cc_play_test_window")
	ok("…with a line for each fight, the door and the secret door", win._list.find_child("Fight_2", true, false) != null and win._list.find_child("Lock_0", true, false) != null and win._list.find_child("Secret_0", true, false) != null)

	# Reset map, from that window.
	win._reset()
	Engine.time_scale = 1.0
	await _frames(4)
	var m0: Dictionary = pt.net.table_token("m0")
	ok("Reset map: every monster up, with all its hit points, where it stood", int(m0.get("hp", 0)) == 7 and _at(m0) == Vector2i(20, 3) and _at(pt.net.table_token("m1")) == Vector2i(21, 5) and _at(pt.net.table_token("boss")) == Vector2i(20, 13)
		and ["m1", "boss"].all(func(id): return int(pt.net.table_token(id).get("hp", 1)) > 0), map.tokens)
	ok("…the doors shut and locked again", not map.walls[1].get("open", false) and not map.walls[6].get("open", false) and Walls.locked(map.walls[6]), map.walls[6])
	ok("…the party rested, back where it set out", PT.GIRLS.map(func(g): return _at(pt.token(g.key))) == began and PT.GIRLS.all(func(g): return pt.hp(g.key).now == pt.hp(g.key).max), PT.GIRLS.map(func(g): return _at(pt.token(g.key))))
	ok("…knowing nothing of the map, the test still on", pt.adv == null and not pt.changed_map() and PT.of(self) == pt)

	# A lock that beats them, nothing else to do: the run ends and says so.
	map.walls[6]["dc"] = 40
	pt.net.table_token("m1")["c"] = 14  # the DM moves one for the next go: that stays
	Engine.time_scale = 30.0
	pt.leader = "blanche"
	pt.explore({"id": "boss", "name": "The Chief"})
	await _until(func(): return runs.size() == 2, 20000)
	Engine.time_scale = 1.0
	r = runs[-1]
	ok("a lock nobody can beat: they go on without it, and never find him", runs.size() == 2 and r.how == "done" and r.locks.size() == 1 and not r.locks[0].ok and int(r.locks[0].tries) == 4 and r.never.map(func(x): return x.name) == ["The Chief"]
		and Win.ran(r) == "They never found The Chief" and r.missed.map(func(x): return x.name) == ["The Chief's hall"], r)
	await _frames(3)
	win = get_first_node_in_group("cc_play_test_window")
	ok("…and the report has the earlier run to compare", win._list.get_children().any(func(c): return c is Label and c.text.begins_with("Rose leading, level 5: objective met")), win._list.get_children().filter(func(c): return c is Label).map(func(c): return c.text))
	win.close()

	# Stop, and the test ends: as before it.
	pt.adv = null
	pt.explore({})
	pt.stop_exploring()
	ok("Stop: they stop, with a report", not pt.exploring() and runs[-1].how == "stopped")
	pt.stop()
	await _frames(4)
	ok("the test is over: the goblin hurt before it is hurt again, the one the DM moved stands where he put it", int(map.tokens[0].hp) == 3 and int(map.tokens[1].c) == 14 and map.tokens.size() == 4 and not map.has("test_was"), map.tokens)

	# Resting by the rules.
	var Adv := preload("res://core/adventure.gd")
	var Play := preload("res://core/play.gd")
	var ch: Dictionary = PT.make(PT.GIRLS[0], 5, "2014")
	ch.state["damage"] = int(preload("res://core/engine.gd").compute(ch).hitPoints.max)
	Play.set_death_saves(ch, 3, 0)
	var got := Adv.short_rest(ch)
	ok("a short rest: up from 0, by her own hit dice, never past them", Play.death_state(ch) == "" and int(got.n) >= 1 and int(got.n) <= 5 and Play.hit_dice(ch)[0].left == 5 - int(got.n), [got, Play.hit_dice(ch)])
	var one: Dictionary = PT.make(PT.GIRLS[1], 1, "2014")
	var top := int(preload("res://core/engine.gd").compute(one).hitPoints.max)
	one.state["damage"] = ceili(top * 0.35)
	got = Adv.short_rest(one, 0.7)
	ok("…a die too when she's under the leader's share, however little it's worth: or they'd rest for ever", int(got.n) == 1 and int(one.state.damage) < ceili(top * 0.35), [top, got])
	print("ALL OK" if bad == 0 else "%d FAILED" % bad)
	quit(1 if bad else 0)
