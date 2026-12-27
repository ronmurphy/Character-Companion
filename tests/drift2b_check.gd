# Copies of one job that had drifted apart, round 2: the maps, the links to the agents, the makers (the audit for
# repeated code, 2026-12-26). The first round's: tests/drift_check.gd.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (drift2b): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Opp := preload("res://core/opp.gd")
const Hide := preload("res://core/hide.gd")
const Walls := preload("res://core/walls.gd")
const MapView := preload("res://ui/map_view.gd")
const MapView3D := preload("res://ui/map_view_3d.gd")
const ALL_OF_THEM := 83

var mv  # the wide map (a member: a lambda keeps a local's value from when it was made)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _stripes(net)
	await _drag_3d(net)
	_one_look()
	await _fog_3d(net)
	await _swirl(net)
	await _pinched(net)
	await _healing(net)
	await _goggles(net)
	await _small_ones(net)
	await _no_answer()
	_screen_on()
	_two_hands()
	await _on_its_side()
	await _strip_back(net)
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("drift2b: %d failed" % failed)
	quit(1 if failed else 0)

# A guest's phone on its own turn, the DM's device at the table: Eri at 5,5, Goblin at 6,5 and Grik at 6,6, one farther.
func _my_go(net, me := {}) -> Array:
	table_of(net, me if me.size() else hero("Fighter", 5, [], "2014", {"speeds": {"walk": 30}}))
	Image.create(300, 300, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	net.ch.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	net.fight.cur = "eri"
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	net.opp_walk = {}
	net.reaction_used = false
	net.alert = {}
	net.jump = {}
	net.my_turn()
	return net.ch.maps[0].tokens

func _wide(net) -> void:
	mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()

# ---------- the stripes are round those the opportunity question would ask, and no others ----------

func _stripes(net) -> void:
	_my_go(net)
	await _wide(net)
	# Who's striped, by the middle of each reach, and who's asked about as it walks to `to`.
	var both := func(what: String, want: Array, ask := want) -> void:
		var toks: Array = mv._tokens()
		var on: Dictionary = toks[0]
		mv._sync_turn()
		mv._opp_done = {}
		mv._risk_turn = ""
		var striped := []
		for z in mv.risk_zones(toks, mv._bench()):
			for tk in toks:
				if tk != on and (z as Dictionary).size() == 9 and range(9).all(func(i): return z.has(Vector2i(int(tk.c) - 1 + i % 3, int(tk.r) - 1 + i / 3))):
					striped.append(str(tk.id))
		var asked: Array = mv._opp_check(on, Vector2i(5, 5), Vector2i(5, 9)).get("foes", []).map(func(f): return str(f.foe.id))
		ok(what, striped == want and asked == ask, [striped, asked])
	var mine := func(what: String, want: Array, set_up: Callable, ask := want) -> void:
		var toks := _my_go(net)
		toks[1].c = 4
		toks[2].merge({"c": 6, "r": 5}, true)
		toks[3]["hp"] = 0
		set_up.call(toks)
		mv.ch = net.ch
		both.call(what, want, ask)
	var cond := func(id: String, n: String) -> void: Fight.entry(net.fight, id).conds = [{"n": n}]
	mine.call("your turn, a goblin either side: both striped, both asked", ["g1", "g2"], func(_tk): pass)
	for c in ["Stunned", "Blinded", "Turned"]:
		mine.call("…a %s one: neither" % c, ["g2"], func(_tk): cond.call("g1", c))
	mine.call("…one that can't take reactions (Open Hand)", ["g2"], func(_tk): Fight.entry(net.fight, "g1")["mast"] = [{"p": "NoReact", "by": "eri", "n": 9}])
	mine.call("…one you hold comes along", ["g2"], func(_tk):
		cond.call("g1", "Grappled")
		Fight.entry(net.fight, "g1")["src"] = {"Grappled": {"id": "eri"}})
	mine.call("…you're invisible: none", [], func(_tk): cond.call("eri", "Invisible"))
	# Hidden, 2014: her stripes don't tell who has noticed her; the question knows.
	var one_sees := func(tk):  # a goblin's passive Perception is 9, a scout's 15
		Hide.start(net.ch, 12)
		tk[2]["art"] = "scout"
	mine.call("…2014, hidden from both: both striped, neither asked", ["g1", "g2"], func(_tk): Hide.start(net.ch, 25), [])
	mine.call("…hidden from one of them: both striped, the one that noticed asked", ["g1", "g2"], one_sees, ["g2"])
	mine.call("…hidden, and one the DM hides: no stripes round that one", ["g2"], func(tk):
		Hide.start(net.ch, 25)
		tk[1]["hide"] = true, [])
	mine.call("…a DM who plays along: the stripes go by who has noticed", ["g2"], func(tk):
		one_sees.call(tk)
		net._dm = net.my_id())
	mine.call("…a reaction spent", ["g1"], func(_tk): Fight.entry(net.fight, "g2")["reacted"] = true)
	mine.call("…one the DM hides: no stripes to tell of it, nor a word", ["g2"], func(tk): tk[1]["hide"] = true)
	mv.queue_free()
	# The DM's map on a monster's turn.
	var dms := func(what: String, want: Array, set_up: Callable) -> void:
		net.role = "host"
		net.fight = fight3()
		net.fight.cur = "g1"
		net.away = {"dev1": {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 600000}, "dev2": {"char": "Holt", "name": "", "until": Time.get_ticks_msec() + 600000}}
		net.sheets = {"dev1": hero("Fighter", 5, [], "2014")}
		net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("m.png"), "table": true, "grid": {"across": 30, "down": 30}, "npcs": [{"id": "np1", "name": "Tam", "key": "goblin", "ed": "2014", "mood": "friendly"}],
			"tokens": [{"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 7, "c": 5, "r": 5}, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 4, "r": 5}, {"id": "holt", "name": "Holt", "owner": "dev2", "c": 6, "r": 5}]}]}
		Monsters.dm_year = "2014"
		set_up.call(net.ch.maps[0].tokens)
		mv.ch = net.ch
		both.call(what, want)
	net.dm = ""
	_my_go(net)
	await _wide(net)
	dms.call("the DM's map, a goblin's turn: both players", ["eri", "holt"], func(_tk): pass)
	dms.call("…a paralyzed player: neither", ["holt"], func(_tk): cond.call("eri", "Paralyzed"))
	dms.call("…a player down: neither", ["holt"], func(_tk): Fight.entry(net.fight, "eri")["ds"] = {"state": "down"}; net.sheets = {})
	dms.call("…a player with no phone too", ["eri", "holt"], func(tk): tk[2].erase("owner"))
	dms.call("…2014, a friendly NPC's own move draws none", [], func(tk): tk[0]["npc"] = "np1")
	dms.call("…nor one the players don't see", [], func(tk): tk[0]["hide"] = true)
	mv.queue_free()
	net.away = {}
	net.sheets = {}
	Monsters.dm_year = ""

# ---------- the 3D map's drag: the way and the feet the drop counts ----------

func _drag_3d(net) -> void:
	MapView3D.CFG_PATH = out.path_join("view_prefs.cfg")
	_my_go(net)
	await _wide(net)
	mv.size = Vector2(1280, 760)
	mv.set_view_mode("iso")
	await _frames()
	var v3 = mv._view3d
	# [the label's feet, its squares, the feet the drop took, the column she's in then], Eri dragged from 5,5 to `to`.
	var go := func(to: Vector2i, set_up: Callable) -> Array:
		var toks := _my_go(net)
		for i in [1, 2, 3]:
			toks[i].c = 25
		net.map_in = true
		set_up.call(toks)
		mv.ch = net.ch
		mv._opp_wait = {}
		v3._drag_token = 0
		v3._drag_to = Vector2i(5, 5)
		v3._drag_path = [Vector2i(5, 5)]
		v3._grab = Vector2i.ZERO
		v3._moved = true
		v3._pointer_move(v3.world_to_screen(Vector3(to.x + 0.5, 0, to.y + 0.5)), Vector2.ONE)
		var path: Array = v3._drag_path.duplicate()
		var ft: int = v3._drag_ft
		v3._pointer_up(Vector2.ZERO)
		return [ft, path, int(net.my_turn().get("moved", 0)), int(net.ch.maps[0].tokens[0].c)]
	var line := [Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5)]
	var mud := func(_tk): net.ch.maps[0]["rough"] = range(3, 9).map(func(r): return [6, r]) + range(3, 9).map(func(r): return [7, r])
	var got: Array = go.call(Vector2i(8, 5), func(_tk): pass)
	ok("3D: a drag over plain ground says 15 ft, and takes 15", got == [15, line, 15, 8], got)
	got = go.call(Vector2i(8, 5), mud)
	ok("…two squares of mud: 25 ft, and takes 25", got[0] == 25 and got[2] == 25, got)
	got = go.call(Vector2i(8, 5), func(tk): tk[1].c = 6)
	ok("…a goblin in the way: round it, not through", got[0] == 15 and got[1].size() == 4 and not Vector2i(6, 5) in got[1], got)
	got = go.call(Vector2i(8, 5), func(tk):
		mud.call(tk)
		tk[1].c = 6
		net.ch.maps[0]["walls"] = [{"a": [7, 0], "b": [7, 12], "k": "wall"}]
		net.jump = {"what": "Misty Step", "ft": 30, "at": Time.get_ticks_msec(), "when": net._turn_key()})
	ok("…a teleport: straight there, 15 ft, through mud, goblin and wall", got == [15, line, 0, 8], got)
	got = go.call(Vector2i(8, 5), func(_tk): net.ch.maps[0]["walls"] = [{"a": [7, 0], "b": [7, 30], "k": "wall"}])
	ok("…walled off: only where it would land, 15 ft, and it goes back", got == [15, [Vector2i(5, 5), Vector2i(8, 5)], 0, 5], got)
	got = go.call(Vector2i(8, 5), func(_tk): Fight.entry(net.fight, "eri").conds = [{"n": "Prone"}]; net.ch.state["conditions"] = [{"name": "Prone"}])
	ok("…crawling: 30 ft, and takes 30", got[0] == 30 and got[2] == 30, got)
	mv.set_view_mode("2d")
	mv.queue_free()
	await _frames()
	# The DM's own drag of a monster that isn't on its turn: no feet are counted, so it's the distance.
	_my_go(net)
	net.fight.cur = "eri"
	net.role = "host"
	net.dm = ""
	mud.call([])
	await _wide(net)
	mv.size = Vector2(1280, 760)
	mv.set_view_mode("iso")
	await _frames()
	mv._tokens()[1].merge({"c": 5, "r": 9}, true)
	mv._view3d._drag_along(mv._tokens()[1], Vector2i(8, 9))
	ok("…the DM's drag off its turn: 15 ft, mud or not", mv._view3d._drag_ft == 15, [mv._view3d._drag_ft, mv._view3d._drag_path])
	mv.set_view_mode("2d")
	mv.queue_free()
	await _frames()

# The way round a long wall, asked again at every square of a drag: found with one search, as its feet are, not two.
func _one_look() -> void:
	var walls := Walls.clean([{"a": [15, 0], "b": [15, 24], "k": "wall"}, {"a": [4, 8], "b": [12, 8], "k": "wall"}])
	var from := Vector2i(4, 5)
	var to := Vector2i(24, 5)
	var best := [1 << 40, 1 << 40]  # the feet, the way: the best of eight, turn about (other checks run beside this one)
	var way := []
	for i in 8:
		var t0 := Time.get_ticks_usec()
		var feet := Walls.walk(walls, from, to, 30, 30, 2)
		var t1 := Time.get_ticks_usec()
		way = Walls.walk_path(walls, from, to, 30, 30, 2)
		best = [mini(best[0], t1 - t0), mini(best[1], Time.get_ticks_usec() - t1)]
		if way.size() != int(feet.steps):
			way = []
	var at := [from] + way
	var walked := range(way.size()).all(func(i): return Fight.squares_between(at[i], at[i + 1]) == 1 and not Walls.blocks(walls, at[i], at[i + 1], 2))
	ok("a drag round a long wall: the way takes one search, and it's a walk as long as its feet", way.size() > 20 and way[-1] == to and walked and best[1] < best[0] * 1.5, [best, way])

# ---------- the Fog tool's buttons in 3D: the same as on the flat map ----------

func _fog_3d(net) -> void:
	_my_go(net)
	net.fight = {}
	net.role = "host"
	var rec: Dictionary = net.ch.maps[0]
	var ell := [[2, 2], [14, 2], [14, 5], [5, 5], [5, 14], [2, 14]]  # its corners' average is outside it
	rec.grid = {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 1.0 / 30, "across": 30, "down": 30}
	rec.merge({"fog": true, "walls": [], "rooms": [{"id": "a", "pts": ell, "shown": false}, {"id": "b", "pts": [[16, 2], [24, 2], [24, 8], [16, 8]], "shown": false}, {"id": "a2", "pts": ell, "shown": false}]}, true)
	await _wide(net)
	mv.size = Vector2(1280, 760)
	mv.set_view_mode("iso")
	load("res://ui/dm_strip.gd").toggle(mv)
	mv.walls_edit.pick("fog")
	var v3 = mv._view3d
	v3.fit_map()
	await _frames(6)
	var press := func(k: int) -> void:
		var p: Vector2 = v3._fog_pill_rects[k][0].get_center()
		v3._pointer_down(p)
		v3._pointer_up(p)
		await _frames(6)
	var shown := func() -> Array: return rec.rooms.map(func(r): return r.shown)
	var n: int = v3._fog_pill_rects.size()
	var on: Array = v3._fog_pill_rects.map(func(x): return Walls.room_at(rec.rooms, v3.screen_to_floor(x[0].get_center(), 0.35)))
	ok("3D, the Fog tool: one button a room (one drawn twice has one), inside it, in an L too", n == 2 and on == [0, 1], [n, on])
	await press.call(0)
	ok("…Reveal: both copies of the room", shown.call() == [true, false, true], shown.call())
	mv.walls_edit.undo()
	ok("…and Undo hides it again", mv.current().rooms.map(func(r): return r.shown) == [false, false, false], mv.current().rooms)
	rec = mv.current()
	rec.merge({"explore": true, "fog_areas": [{"id": "fa1", "pts": [[16, 10], [24, 10], [24, 16], [16, 16]]}]}, true)
	mv.walls_saved()
	await _frames(6)
	n = v3._fog_pill_rects.size()
	if n == 1:
		await press.call(0)
	ok("…in Explore no Reveal: the fog area's ✕ alone, and it takes the area away", n == 1 and Walls.fog_areas_of(mv.current()).is_empty() and v3._fog_pill_rects.is_empty(), [n, mv.current().get("fog_areas")])
	load("res://ui/dm_strip.gd").toggle(mv)
	mv.set_view_mode("2d")
	mv.queue_free()
	await _frames()

# ---------- a teleport from the upright phone swirls on every screen, as one from the wide map ----------

func _swirl(net) -> void:
	_my_go(net)
	var up = load("res://ui/table_map.gd").new()
	up.t = Themes.get_theme("obsidian")
	root.add_child(up)
	var go := func(hop: bool) -> Array:
		var me: Dictionary = _my_go(net)[0]
		for i in [1, 2, 3]:
			net.ch.maps[0].tokens[i].c = 25
		if hop:
			net.jump = {"what": "Misty Step", "ft": 30, "at": Time.get_ticks_msec(), "when": net._turn_key()}
		up._move_to(net, me, Vector2i(8, 5))
		return net.combat_log.filter(func(e): return str(e.get("k", "")) == "fx").map(func(e): return [e.what, e.tid, e.c, e.r, e.c2, e.r2])
	var got: Array = go.call(true)
	ok("Misty Step on the upright phone: its line for every screen, from 5,5 to 8,5", got == [["Misty Step", "eri", 5, 5, 8, 5]], got)
	got = go.call(false)
	ok("…a walk: none", got.is_empty(), got)
	up.queue_free()
	await _frames()

# ---------- two fingers while a spell's area is aimed: the map zooms, the area stays ----------

func _finger(to: Control, i: int, at: Vector2, down := true) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = i
	ev.position = at
	ev.pressed = down
	to._on_input(ev) if to == mv else to._on_gui_input(ev)

func _slide(to: Control, i: int, at: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = i
	ev.position = at
	ev.relative = Vector2(2, 2)
	to._on_input(ev) if to == mv else to._on_gui_input(ev)

func _pinched(net) -> void:
	const AreaPlace := preload("res://ui/area_place.gd")
	_my_go(net)
	net.ch.maps[0].grid = {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 1.0 / 30, "across": 30, "down": 30}
	await _wide(net)
	mv.size = Vector2(1280, 760)
	await _frames()
	for view in ["2d", "iso"]:
		mv.set_view_mode(view)
		await _frames(6)
		var on: Control = mv if view == "2d" else mv._view3d
		for x in [{"shape": "cone", "size": 15, "title": "Burning Hands"}, {"shape": "sphere", "size": 20, "range": 150, "title": "Fireball"}]:
			AreaPlace.ask(self, Themes.get_theme("obsidian"), x, 0)
			await _frames()
			var pl = mv.area_place
			var was := [pl.origin, pl.aim]
			var a: Vector2 = pl._to_screen(pl.origin if x.shape == "sphere" else pl.aim)
			_finger(on, 0, a)
			_slide(on, 0, a + Vector2(0, 60))  # (the first finger moved a little before the second came)
			_finger(on, 1, a + Vector2(200, 0))
			_slide(on, 1, a + Vector2(260, 0))
			_finger(on, 1, a + Vector2(260, 0), false)
			_slide(on, 0, a + Vector2(0, 160))
			_finger(on, 0, a + Vector2(0, 160), false)
			ok("%s, %s: two fingers leave it where it was aimed" % [x.title, view], [pl.origin, pl.aim] == was, [was, pl.origin, pl.aim])
			_finger(on, 0, a + Vector2(-90, 90))
			_finger(on, 0, a + Vector2(-90, 90), false)
			ok("…and a tap still aims it", [pl.origin, pl.aim] != was, [was, pl.origin, pl.aim])
			pl._finish({"cancel": true})
			await _frames()
	mv.set_view_mode("2d")
	mv.queue_free()
	await _frames()

# ---------- who to heal, on a tablet that shows Spells or Notes: the map's picture, as for an attack ----------

func _healing(net) -> void:
	_my_go(net)
	net.map_in = true
	await _wide(net)
	var pics := func() -> Array:  # [who to attack, who to heal]: the still picture in the window?
		var out_ := []
		for w in ["target_pick", "heal_pick"]:
			var had := root.get_children()
			if w == "target_pick":
				load("res://ui/target_pick.gd").ask(self, Themes.get_theme("obsidian"), "Longsword", 5)
			else:
				load("res://ui/heal_pick.gd").ask(self, Themes.get_theme("obsidian"), net.ch, "Cure Wounds", 5)
			await _frames()
			out_.append(root.find_child("MapStill", true, false) != null)
			for c in root.get_children().filter(func(x): return not x in had):
				c.queue_free()
			await _frames()
		return out_
	var got: Array = await pics.call()
	ok("the map on screen: no picture of it in the window", got == [false, false], got)
	mv.hide()
	got = await pics.call()
	ok("the map there but out of sight: its picture in both windows", got == [true, true], got)
	mv.queue_free()
	await _frames()

# ---------- Darkvision gained while the upright phone's map is open ----------

func _goggles(net) -> void:
	_my_go(net)
	net.map_in = true
	net.ch.maps[0]["light"] = "dark"
	net.ch.maps[0].grid = {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 1.0 / 30, "across": 30, "down": 30}
	var up = load("res://ui/table_map.gd").new()
	up.t = Themes.get_theme("obsidian")
	root.add_child(up)
	await _frames()
	var seen := func() -> Array: return up._pic.toks.map(func(tk): return str(tk.id))
	var chip := func() -> bool: return up._light != null and up._light.find_children("*", "Label", true, false).any(func(l): return l.text == "Darkvision")
	ok("in the dark with no light: only those beside her", seen.call() == ["eri", "g1", "g2"] and not chip.call(), [seen.call(), chip.call()])
	net.ch["modifiers"] = net.ch.modifiers + [{"type": "sense", "subType": "darkvision", "value": 60, "from": "Goggles of Night"}]
	await create_timer(1.6).timeout
	ok("Darkvision put on with the map open: the goblins there are seen", seen.call() == ["eri", "g1", "g2", "g3"], seen.call())
	ok("…and the button says so", chip.call())
	up.queue_free()
	await _frames()

# ---------- the smaller ones: aims and closed squares in 3D, the bead on the upright phone ----------

func _small_ones(net) -> void:
	_my_go(net)
	var toks: Array = net.ch.maps[0].tokens
	net.ch.maps[0].grid = {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 1.0 / 30, "across": 30, "down": 30}
	toks[0].erase("target")
	toks[1]["target"] = "eri"
	toks[3].c = 25
	await _wide(net)
	mv.size = Vector2(1280, 760)
	mv.set_view_mode("2d")
	await _frames(6)
	var flat: Array = mv._shut_marks.duplicate()
	mv.set_view_mode("iso")
	await _frames(6)
	var v3 = mv._view3d
	var arrows := func(sel: int) -> int:
		mv._sel = sel
		v3._sync_targets_and_overlays(mv.current(), mv._tokens())
		await _frames()
		return v3._targets_root.get_child_count()
	var n := [await arrows.call(1), await arrows.call(0), await arrows.call(2)]
	ok("3D: an arrow with who aims selected, and with who's aimed at; none for another", n == [1, 1, 0], n)
	var shut: Array = v3._compute_active_reach(mv.current(), mv._tokens()).get("shut", [])
	ok("3D: the goblins' closed squares have the flat map's sign", flat == [Vector2i(6, 5)] and shut == flat, [flat, shut])
	mv.set_view_mode("2d")
	mv.queue_free()
	await _frames()
	# The bead.
	net.map_in = true
	net.combat_log = []
	var pic: Control = load("res://ui/map_still.gd").make(net, net.ch, Themes.get_theme("obsidian"))
	root.add_child(pic)
	pic.size = Vector2(400, 400)
	await _frames()
	var e := {"id": "a1", "k": "area", "who": "Eri", "name": "Fireball", "fx": "fire_ball", "dt": "fire", "at": Time.get_unix_time_from_system(), "shape": "sphere", "feet": 20, "c": 12.0, "r": 9.0, "mx": 12.0, "my": 9.0, "fc": 5.5, "fr": 5.5}
	net.combat_log.append(e)
	pic._process(0.5)
	await _frames(2)
	var f: Dictionary = pic._flashes[0] if pic._flashes.size() else {}
	ok("upright, a Fireball: the bead flies from the caster first, no fire yet", f.get("from") == Vector2(5.5, 5.5) and is_instance_valid(f.get("rect")) and not f.rect.visible, f)
	if f.has("rect"):
		f.t0 = int(f.t0) - 700
	pic.queue_redraw()
	await _frames(2)
	var age: float = (f.rect.material as ShaderMaterial).get_shader_parameter("age") if f.has("rect") else -1.0
	ok("…then the fire, from its start", f.has("rect") and f.rect.visible and age < 0.5, [age, f])
	net.combat_log = [e.merged({"id": "a2"}, true)]
	net.combat_log[0].erase("fc")
	pic._process(0.5)
	ok("…one from the caster (a cone): at once", pic._flashes.size() == 2 and pic._flashes[1].rect.visible, pic._flashes)
	pic.queue_free()
	await _frames()

# ---------- a question in a character's chat, and the link to the agent goes ----------

# In the place of a link: nothing is started, nothing leaves this check.
class NoAgent extends Node:
	var desk
	var state := "ready"
	var error := ""
	var asked := []
	func stop() -> void: state = "off"
	func start() -> void: state = "ready"
	func fresh() -> void: pass
	func char_dir() -> String: return "x"
	func put_file(_n: String, _b: PackedByteArray, _done: Callable) -> void: pass
	func prompt(text: String) -> void:
		asked.append(text)
		state = "busy"
		desk.set_busy(true)
	func fail(why: String) -> void:  # as the links' own _fail: no turn ends
		state = "failed"
		desk.set_busy(false)
		desk.say("note", why)
	func answer(text: String) -> void:
		desk.agent_chunk(text)
		desk.end_turn()
		state = "ready"

func _stand_in(d, prefix := "AgentApi_") -> NoAgent:
	var l := NoAgent.new()
	l.desk = d
	l.name = prefix + str(d.ch.id)
	root.add_child(l)
	return l

func _no_answer() -> void:
	const Prefs := preload("res://core/agent_prefs.gd")
	const Reader := preload("res://core/page_reader.gd")
	if OS.get_environment("CC_AGENT_CFG") == "":
		ok("run through tests/all.sh drift2b (its own agent settings)", false)
		return
	Prefs.set_values({"kind": "api"})
	var d = load("res://core/agent_desk.gd").new()
	d.ch = hero()
	var got := []
	var end := func(r: Dictionary) -> void: got.append([r.ok, str(r.get("last", "")), str(r.why)])
	var l := _stand_in(d)
	Reader.wait(d, l, end)
	l.prompt("?")
	l.answer("Here it is.")
	await _frames()
	ok("asked in a chat, answered: the answer", got == [[true, "Here it is.", ""]], got)
	got.clear()
	Reader.wait(d, l, end)
	l.prompt("?")
	l.fail("No key.")
	await _frames()
	ok("the link fails: said at once, with its own reason", got == [[false, "", "No key."]], got)
	l.state = "ready"
	l.prompt("something else")
	l.answer("An answer to something else.")
	await _frames()
	ok("…and the chat's next answer isn't taken for it", got.size() == 1, got)
	got.clear()
	Reader.wait(d, l, end, 60)
	l.prompt("?")
	await create_timer(0.3).timeout
	ok("no answer at all: too long", got.size() == 1 and got[0][2].contains("too long"), got)
	got.clear()
	Reader.wait(d, l, end)
	l.prompt("?")
	d.agent_chunk("Half an ans")
	load("res://core/agent_link.gd").reset_all(self)  # the agent's settings changed
	await _frames()
	ok("the agent's settings changed meanwhile: it ends, and the chat isn't left thinking", got.size() == 1 and not d.busy and not d.messages[-1].has("open"), [got, d.busy, d.messages[-1]])
	var acp = load("res://core/acp_link.gd").new()  # never started: only its way of failing
	acp.desk = d
	acp.state = "busy"
	d.set_busy(true)
	d.agent_chunk("Half of ano")
	var turns := [0]
	d.turn_ended.connect(func(): turns[0] += 1)
	acp._fail("It stopped.")
	ok("an agent here that stops in the middle of an answer: the turn ends, then the note", turns[0] == 1 and not d.messages[-2].has("open") and d.messages[-1].text == "It stopped.", [turns, d.messages.slice(-2)])
	acp.free()
	# Level up's wizard.
	var me := hero("Warlock", 5, [], "2014", {"id": "wren", "state": {}})
	me.classes[0]["subclass"] = "The Celestial"  # not in the free rules: the wizard can be asked
	me.identity["levelAsked"] = 6
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	await _frames()
	d = sh.desk()
	l = _stand_in(d)
	load("res://ui/level_up.gd").open_level(sh, 0)
	await _frames()
	var win: Node = root.find_child("LevelUpWindow", true, false)
	tap(win.find_child("WizardAsk", true, false))
	await _frames()
	var w = win.get_meta("w")
	var asking: bool = w.st.wz == "asking" and l.asked.size() == 1
	l.fail("The key was turned down.")
	await _frames()
	ok("level up, the wizard can't be reached: the window says why, not \"reading…\" for ever", asking and w.st.wz == "done" and _label("The key was turned down.") != null, [asking, w.st.wz, w.st.wz_note])
	l.state = "ready"
	l.prompt("something else")
	l.answer("An answer to something else.")
	await _frames()
	ok("…and the chat's next answer isn't put there", w.st.wz_note == "The key was turned down.", w.st.wz_note)
	# A map's photo.
	var img := Image.create(40, 30, false, Image.FORMAT_RGB8)
	var told := []
	sh._map_ask_border(img, func(txt: String, err: String): told.append([txt, err]))
	await _frames()
	var kept: String = load("res://core/agent_tools.gd").files_dir(me).path_join("map photo.jpg")
	var there := FileAccess.file_exists(kept)
	l.fail("Too many questions.")
	await _frames()
	ok("a map's photo, and the link fails: said, and its copy is gone", told == [["", "Too many questions."]] and there and not FileAccess.file_exists(kept), [told, there])
	Prefs.set_values({"kind": "relay"})
	var far := _stand_in(d, "AgentRelay_")
	told.clear()
	sh._map_ask_border(img, func(txt: String, err: String): told.append([txt, err]))
	await _frames()
	var waits := told.is_empty()
	far.state = "off"  # the connection closed with the picture on its way
	await _frames()
	ok("the picture on its way to the computer, and the connection goes: said", waits and told.size() == 1 and told[0][1].begins_with("Couldn't send the picture"), [waits, told])
	l.free()
	far.free()
	sh.queue_free()
	await _journal_moves()
	_not_twice()
	Prefs.set_values({"kind": "none"})
	await _frames()

# The journal asked for, or being written, as the agent's settings change; and a link that can't start one.
func _journal_moves() -> void:
	const Prefs := preload("res://core/agent_prefs.gd")
	const Journal := preload("res://core/agent_journal.gd")
	const Links := preload("res://core/agent_link.gd")
	Prefs.set_values({"kind": "api"})
	var d = load("res://core/agent_desk.gd").new()
	d.ch = hero("Fighter", 5, [], "2014", {"id": "journal"})
	var old := _stand_in(d)
	old.prompt("?")
	d.agent_chunk("Half an ans")
	Journal.begin(d, self)
	var wanted: bool = d.journal == "wanted"
	Links.reset_all(self)
	var new_one := _stand_in(d)
	await _frames()
	var writes: bool = d.journal == "writing" and new_one.asked == [Journal.ASK]
	new_one.answer("We talked. Next: nothing pending")
	await _frames()
	ok("the settings changed with a journal wanted after the answer: the new link writes it", wanted and writes and Journal.entries(d.ch).map(func(e): return e.text) == ["We talked. Next: nothing pending"], [wanted, writes, new_one.asked, Journal.entries(d.ch)])
	new_one.answer("Ready.")
	await _frames()
	new_one.prompt("?")
	new_one.answer("Thirty feet.")
	await _frames()
	ok("…and the next answer is the chat's", d.journal == "" and d.messages[-1].text == "Thirty feet.", [d.journal, d.messages[-1]])
	Journal.begin(d, self)
	d.agent_chunk("We talk")
	Links.reset_all(self)
	await _frames()
	ok("…changed in the middle of the entry: given up, no half of one kept", d.journal == "" and Journal.entries(d.ch).size() == 1 and str(d.messages[-1].text).contains("didn't come"), [d.journal, Journal.entries(d.ch), d.messages[-1]])
	for x in ["api", "acp", "relay"]:  # no key, no command, no computer
		Prefs.set_values({"kind": x})
		Journal.begin(d, self)
		var l = Links.running(d, self)
		await _frames()
		ok("a journal, and the link can't start (%s): given up, and the chat goes on" % x, l != null and l.state == "failed" and d.journal == "" and not d.messages.any(func(m): return str(m.text).begins_with("Writing the journal")), [l, d.journal, d.messages.slice(-2)])
		d.journal = ""
		if l != null:
			l.free()

# A question that failed isn't sent again in front of the next one; one asked while the link comes up still goes.
func _not_twice() -> void:
	const Prefs := preload("res://core/agent_prefs.gd")
	var d = load("res://core/agent_desk.gd").new()
	d.ch = hero("Fighter", 5, [], "2014", {"id": "twice"})
	for x in ["acp", "plasma"]:
		Prefs.set_values({"kind": "acp" if x == "acp" else "relay"})  # (no command, no computer: it can't start)
		var l = load("res://core/%s_link.gd" % x).new()  # (never in the tree: nothing is sent)
		l.desk = d
		l.prompt("The first?")
		ok("%s: a question that failed is dropped" % x, l.state == "failed" and l._queue.is_empty(), [l.state, l._queue])
		l._queue.clear()
		l.state = "starting" if x == "acp" else "connecting"
		l.prompt("The second?")
		if x == "plasma":
			l._retry_or_fail("No answer.")  # tried again in a moment
		var kept: Array = l._queue.duplicate()
		l._on_session({"sessionId": "s1"}, null)
		ok("…one asked while it signs in or connects waits, and goes once it's up", kept == ["The second?"] and l._queue.is_empty() and l.state == "busy", [kept, l._queue, l.state])
		d.end_turn()
		l.free()

# ---------- the phone's screen, kept on for an answer ----------

func _screen_on() -> void:
	var l = load("res://core/plasma_link.gd").new()  # never connected: nothing is sent
	l.desk = load("res://core/agent_desk.gd").new()
	l.desk.ch = hero()
	var on := []
	for x in ["the answer came", "the connection closed", "stopped"]:
		l.state = "ready"
		l.prompt("?")
		on.append(l._awake)
		match x:
			"the answer came":
				l._on_prompt_done({}, null)
			"the connection closed":
				l._ws = WebSocketPeer.new()  # (never opened: closed)
				l._process(0.0)
			_:
				l.stop()
		ok("the screen is kept on for an answer, and let go: %s" % x, on[-1] and not l._awake, [on, l._awake])
	l.free()

# ---------- a PDF's own Versatile weapon ----------

func _two_hands() -> void:
	var it: Dictionary = load("res://core/import_pdf.gd")._item({"name": "Oathkeeper", "qty": 1, "weight": 3.0, "attuned": false}, 0,
		{"name": "Oathkeeper", "damage": "1d8+3 Slashing", "notes": "Martial, Versatile (1d10)"})
	it["equipped"] = true
	var a := atk(hero("Fighter", 5, [it]), "Oathkeeper")
	ok("a PDF's weapon the free lists don't have keeps its two-handed die", it.weapon.versatile == "1d10" and str(a.get("damage", "")).contains("1d10"), [it.weapon, a])

# ---------- a phone's photo, stored on its side ----------

# 60 × 30 as stored (k times as big), its left half red; held upright (EXIF 6: a quarter to the right): 30 × 60, the top half red.
func _held(k := 1) -> PackedByteArray:
	var img := Image.create(60 * k, 30 * k, false, Image.FORMAT_RGB8)
	img.fill_rect(Rect2i(0, 0, 30 * k, 30 * k), Color.RED)
	var exif := "Exif".to_ascii_buffer() + PackedByteArray([0, 0]) + "II".to_ascii_buffer() + PackedByteArray([42, 0, 8, 0, 0, 0, 1, 0, 0x12, 1, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0, 0, 0, 0, 0])
	return PackedByteArray([0xFF, 0xD8, 0xFF, 0xE1, 0, exif.size() + 2]) + exif + img.save_jpg_to_buffer(0.95).slice(2)

func _on_its_side() -> void:
	var up := func(i) -> bool: return i is Image and i.get_height() == 2 * i.get_width() and i.get_pixel(i.get_width() / 2, i.get_height() / 5).r > 0.7 and i.get_pixel(i.get_width() / 2, i.get_height() * 4 / 5).r < 0.3
	var b := _held()
	var Pics := preload("res://core/portraits.gd")
	Pics.dir = out.path_join("portraits")
	Pics.save_bytes("held", b)
	var raw := Image.new()  # the file itself, as the agent on the computer reads it
	var kept := FileAccess.get_file_as_bytes(Pics.path_for("held"))
	ok("a portrait from the phone's camera stands upright", up.call(Pics.texture("held").get_image()))
	ok("…in its file too", raw.load_png_from_buffer(kept) == OK and up.call(raw), kept.slice(0, 4))
	var p := out.path_join("held.jpg")
	FileAccess.open(p, FileAccess.WRITE).store_buffer(b)
	ok("a map's photo: its small picture in the list", up.call(load("res://core/map_photo.gd").thumbnail(p, 40)))
	var w = load("res://ui/map_photo.gd").new().setup({"identity": {"name": "Eri"}, "maps": []}, Themes.get_theme("obsidian"))
	root.add_child(w)
	w.size = Vector2(412, 900)
	var shown := []
	w.ask_border = func(img: Image, _done: Callable): shown.append(img)
	w._open_photo(p)
	var t0 := Time.get_ticks_msec()
	while w._photo == null and Time.get_ticks_msec() - t0 < 5000:
		await process_frame
	await _frames()
	w._ask_agent()
	ok("…opened, and as the agent is asked to find its border", up.call(w._photo) and shown.size() == 1 and up.call(shown[0]), [w._photo, shown])
	w.queue_free()
	await _frames()
	# A 12 MP one. Turned before it was made small, with Godot's own turn, it took 50 times as long as one stored upright.
	b = _held(80)
	var flat := b.slice(0, 2) + b.slice(4 + (b[4] << 8 | b[5]))  # (the same without its EXIF)
	var MP = load("res://core/map_photo.gd")
	var ms := func(what: Callable) -> int:  # the best of three: other checks run beside this one
		return range(3).map(func(_i): var t := Time.get_ticks_usec(); what.call(); return Time.get_ticks_usec() - t).min() / 1000
	FileAccess.open(p, FileAccess.WRITE).store_buffer(b)
	var small: Image = MP.thumbnail(p, 240)
	var turned_ms: int = ms.call(func(): MP.thumbnail(p, 240))
	FileAccess.open(p, FileAccess.WRITE).store_buffer(flat)
	var flat_ms: int = ms.call(func(): MP.thumbnail(p, 240))
	ok("a 12 MP photo held upright: its small picture upright, about as quick as one that needn't be turned", up.call(small) and small.get_height() == 240 and turned_ms < 4 * flat_ms + 20, [small, turned_ms, flat_ms])
	var whole := Pics.image_from_bytes(b)
	turned_ms = ms.call(func(): Pics.image_from_bytes(b))
	var godots: int = ms.call(func(): Pics.image_from_bytes(flat).rotate_90(CLOCKWISE))
	ok("…turned at its full size (the map's photo, opened): far quicker than Godot's own turn", up.call(whole) and whole.get_height() == 4800 and turned_ms * 2 < godots, [whole, turned_ms, godots])
	var same := true
	var odd := Image.create(7, 4, false, Image.FORMAT_RGB8)
	for i in 28:
		odd.set_pixel(i % 7, i / 7, Color8(i * 9, 255 - i * 9, i))
	for right in [true, false]:
		var a: Image = odd.duplicate()
		var g: Image = odd.duplicate()
		Pics._quarter(a, right)
		g.rotate_90(CLOCKWISE if right else COUNTERCLOCKWISE)
		same = same and a.get_size() == g.get_size() and a.get_data() == g.get_data()
	ok("…to the right and the left, dot for dot as Godot's", same)

# ---------- the turn strip, while a spell's area is placed and the screen turns ----------

class Strip extends Control:  # in the turn strip's place
	func covered_bottom(_over: Rect2) -> float: return -INF
	func clear_of(want: Rect2) -> Rect2: return want
	func mark_dirty() -> void: pass

func _strip_back(net) -> void:
	_my_go(net)
	await _wide(net)
	var strip := Strip.new()
	strip.add_to_group("cc_turn_ui")
	root.add_child(strip)
	mv.size = Vector2(900, 400)
	await _frames()
	preload("res://ui/area_place.gd").ask(self, Themes.get_theme("obsidian"), {"shape": "sphere", "size": 20, "range": 150, "title": "Fireball"}, 0)
	var seen := []
	for y in [400, 900, 400]:
		mv.size = Vector2(900, y)
		await _frames()
		seen.append(strip.visible)
	mv.area_place._finish({"cancel": true})
	seen.append(strip.visible)
	ok("placing an area on a phone on its side, turned upright and back: the strip away, there, away; there once placed", seen == [false, true, false, true], seen)
	strip.free()
	mv.queue_free()
	await _frames()
