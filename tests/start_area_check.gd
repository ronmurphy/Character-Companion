# The start area (the user's picks, 2026-12-29: mockups/shots/app/start-area-options.jpg, A and "ask the DM"; "large
# enough for all player tokens to fit 1 per square"): core/start_area.gd's squares, the DM's brush and its count, new
# players' tokens, the question about those from another night (yes, no, Undo, one who joins later, a DM at another's table).
#   godot --headless --path app -s res://tests/start_area_check.gd -- DIR [OUT]
# With OUT and a window (godot-offscreen.sh), it saves start-brush.png, start-short.png, start-phone.png, start-ask.png.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const SA := preload("res://core/start_area.gd")

var fails := 0
var net

func eq(what: String, got, want) -> void:
	if got == want:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL %s: got %s, want %s" % [what, got, want])

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() else "/tmp"
	var out: String = args[1] if args.size() > 1 else ""
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(100.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	_squares()
	await _table(dir, out)
	print("start_area: %d failed" % fails)
	quit(1 if fails else 0)

func _pl(id: String, dev: String, c: int, r: int) -> Dictionary:
	return {"id": id, "name": id.capitalize(), "owner": dev, "c": c, "r": r}

# ---------- 1. the squares ----------

func _squares() -> void:
	var rec := {"grid": {"across": 12, "down": 10}, "start": [[2, 2], [3, 2], [2, 3], [3, 3]], "tokens": [{"id": "g", "name": "Goblin", "art": "goblin", "c": 2, "r": 2}]}
	eq("free: the three squares the goblin isn't on", SA.open_sq(rec, SA.taken(rec.tokens)), [Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)])
	var a := [_pl("bee", "d1", 9, 9), _pl("bo", "d2", 9, 9), _pl("eri", "d3", 8, 1)]
	rec.tokens.append_array(a)
	var got := SA.gather(rec, a, rec.tokens)
	var at := a.map(func(tk): return SA.at(tk))
	eq("three players, three squares: one on each", [at.all(func(q): return SA.of(rec).has(q)), at[0] != at[1] and at[1] != at[2] and at[0] != at[2], at.has(Vector2i(2, 2)), got.beside], [true, true, false, 0])
	eq("the count: 1 square taken", SA.room(rec, 3).text, "4 squares (1 taken) for 3 players")
	eq("the count: too small", [SA.room(rec, 5).text, SA.room(rec, 5).short], ["4 squares (1 taken), 5 players: paint 2 more", 2])
	eq("the count: nobody knows how many", SA.room({"start": [[1, 1]]}, 0).text, "1 square")
	# A fourth: no room, so beside it, not through the wall on its right, nor on the no-go square under it.
	rec["walls"] = [Walls.make(Vector2i(4, 0), Vector2i(4, 10)), Walls.make(Vector2i(0, 2), Vector2i(4, 2)), Walls.make(Vector2i(2, 0), Vector2i(2, 10))]
	rec["nogo"] = [[2, 4]]
	eq("full: the nearest free one beside it, past no wall and on no no-go square", SA.spot(rec, SA.taken(rec.tokens)), Vector2i(3, 4))
	rec["walls"].append(Walls.make(Vector2i(2, 4), Vector2i(4, 4)))
	eq("full and walled in: nowhere", SA.spot(rec, SA.taken(rec.tokens)), null)
	rec.erase("walls")
	var few := [_pl("x", "d4", 11, 9), _pl("y", "d5", 11, 9)]
	rec.tokens.append_array(few)
	got = SA.gather(rec, few, rec.tokens)
	var all: Array = rec.tokens.map(func(tk): return SA.at(tk))
	var once := {}
	for q in all:
		once[q] = true
	eq("two more: beside it, never two on a square", [got.beside, once.size()], [2, all.size()])
	eq("no area: nothing moves", SA.gather({"tokens": few}, few, few).moved, [])
	# In it already: they stay. Two on one square: one moves. A steed comes with its rider, a familiar beside.
	var r2 := {"grid": {"across": 12, "down": 10}, "start": [[5, 5], [6, 5], [5, 6], [6, 6]], "tokens": [_pl("a", "d1", 5, 5), _pl("b", "d2", 5, 5), _pl("c", "d3", 1, 1),
		{"id": "s", "name": "Steed", "of": "d3", "size": "Large", "c": 1, "r": 1}, {"id": "f", "name": "Owl", "of": "d3", "size": "Tiny", "c": 3, "r": 3}]}
	SA.gather(r2, r2.tokens.slice(0, 3), r2.tokens)
	var t2: Array = r2.tokens.map(func(tk): return SA.at(tk))
	eq("one in it stays, the one sharing his square moves", [t2[0], t2[1] != t2[0] and SA.of(r2).has(t2[1])], [Vector2i(5, 5), true])
	eq("the steed under its rider", [t2[3], SA.of(r2).has(t2[2])], [t2[2], true])
	eq("the owl beside them, on a square of its own", [maxi(absi(t2[4].x - t2[2].x), absi(t2[4].y - t2[2].y)) <= 2, t2.slice(0, 3).has(t2[4])], [true, false])

# ---------- 2. the DM's brush, the table ----------

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _heard(id: int, t: String) -> Array:
	var s := ""
	for b in net.peers[id].out:
		s += b.get_string_from_utf8()
	net.peers[id].out.clear()
	return Array(s.split("\n", false)).map(func(l): return JSON.parse_string(l)).filter(func(m): return m is Dictionary and str(m.get("t", "")) == t)

func _tick() -> void:
	if not net.start_due.is_empty():
		net._start_tick()

func _spots(rec: Dictionary, ids: Array) -> Array:
	return ids.map(func(i): return SA.at(rec.tokens.filter(func(tk): return str(tk.get("name", "")) == i)[0]))

func _inside(rec: Dictionary, ids: Array) -> bool:
	var at := _spots(rec, ids)
	var once := {}
	for q in at:
		once[q] = true
	return once.size() == at.size() and at.all(func(q): return SA.of(rec).has(q))

func _table(dir: String, out: String) -> void:
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.36, 0.3))
	for f in ["start-map.png", "other-map.png"]:
		img.save_png(dir.path_join(f))
	var grid := {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5}
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": dir.path_join("start-map.png"), "grid": grid, "tokens": [{"id": "g1", "name": "Kenny (Bandit)", "art": "bandit", "ed": "2014", "c": 14, "r": 5, "hp": 11}]},
		{"map": dir.path_join("other-map.png"), "grid": grid.duplicate(), "tokens": []}]}
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = dir
	net.ch = ch
	net.role = "host"
	net.peers = {1: _peer("d1", "Bee"), 2: _peer("d2", "Bo"), 3: _peer("d3", "Eri")}
	var rec: Dictionary = ch.maps[0]
	var other: Dictionary = ch.maps[1]
	net.share(other)
	eq("no start area: they stand together in the middle, as before", _spots(other, ["Bee"])[0], Vector2i(10, 6))
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	mv._peek = true
	mv._which = "start-map.png"
	mv.refresh()
	await frames(5)
	eq("the DM looks at the other map on their own", [mv.current() == rec, net.shared_file], [true, "other-map.png"])
	var DmStrip = load("res://ui/dm_strip.gd")
	DmStrip._pref_set("dm_strip", "right,-1")
	DmStrip.toggle(mv)
	await frames(3)
	var st = mv.get_node_or_null("DmStrip")
	st.pick("nogo")
	st._ground_pick("start")
	await frames(2)
	var bar := func(n: String): return st._fog_bar.find_child(n, true, false)
	eq("the tool's name: Map marks", st._strip.find_child("ToolNogo", true, false).tooltip_text.get_slice("\n", 0), "Map marks: no-go, rough ground, start area")
	eq("Start area picked beside No-go", [st.ground, bar.call("GroundStart") != null, bar.call("NogoCount").text], ["start", true, "0 squares"])
	st._nogo_paint(Vector2(3.5, 8.5))
	st._nogo_painted = false
	st._nogo_paint(Vector2(4.5, 8.5))
	st._saved()
	st._fog_bar_show()
	eq("two squares for three: it says so, in red", [bar.call("NogoCount").text, bar.call("NogoCount").label_settings.font_color == t.danger], ["2 squares, 3 players: paint 1 more", true])
	if out != "":
		await _shot(vp, out, "start-short.png")
	st._nogo_painted = false
	st._nogo_size(3)
	st._nogo_paint(Vector2(4.5, 8.5))
	st._saved()
	st._fog_bar_show()
	eq("3 × 3: room for all, and no no-go square", [bar.call("NogoCount").text, bar.call("NogoCount").label_settings.font_color == t.danger, Walls.nogo_of(rec).size(), Walls.rough_of(rec).size()], ["9 squares for 3 players", false, 0, 0])
	st._nogo_clear()
	eq("Clear all, and Undo", [SA.of(rec).size(), (func(): st.undo(); return SA.of(rec).size()).call()], [0, 9])
	eq("the players aren't on this map: no Move the players here", bar.call("StartBring"), null)
	if out != "":
		await _shot(vp, out, "start-brush.png")
	# Shown: the three stand on it, one to a square. Nobody to ask about.
	for p in net.peers:
		net.peers[p].out.clear()
	net.alert = {}
	net.share(rec)
	_tick()
	eq("shown: every new token on the green, one to a square", _inside(rec, ["Bee", "Bo", "Eri"]), true)
	eq("nobody from another night: no question", net.alert.is_empty(), true)
	var m: Dictionary = _heard(1, "map")[0]
	eq("the phones get where they stand", (m.rec.tokens as Array).filter(func(tk): return str(tk.get("owner", "")) == "d1").size(), 1)

	# Another night: they walked off, the other map was up, and this one again.
	var walk := func() -> void:
		var k := 0
		for tk in rec.tokens:
			if str(tk.get("owner", "")) != "":
				tk.c = 12 + k
				tk.r = 1
				k += 1
	walk.call()
	net.share(other)
	net.alert = {}
	net.share(rec)
	_tick()
	eq("up again: the DM is asked, and nobody has moved", [net.alert.get("kind"), net.alert.get("text"), _spots(rec, ["Bee"])], ["start_ask", "3 players are still where they stood last time. Move them to the start area?", [Vector2i(12, 1)]])
	var banner = load("res://ui/table_banner.gd").new()
	vp.add_child(banner)
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	await frames(4)
	var yes: Node = banner.find_child("StartYes", true, false)
	eq("two buttons: Start area, Leave them", [yes != null, banner.find_child("StartNo", true, false) != null], [true, true])
	if out != "":
		st.pick("nogo")
		await _shot(vp, out, "start-ask.png")
		st.pick("nogo")
	net.start_answer("no")
	_tick()
	eq("Leave them: where they were, not asked again", [_spots(rec, ["Bee"]), net.alert.is_empty()], [[Vector2i(12, 1)], true])
	st._fog_bar_show()
	eq("changed your mind: Move the players here, on the brush's bar", bar.call("StartBring") != null, true)
	net.share(other)
	net.alert = {}
	net.share(rec)
	_tick()
	net.start_answer("yes")
	eq("Start area: all three on it, and it says so, with Undo", [_inside(rec, ["Bee", "Bo", "Eri"]), net.alert.get("text"), net.alert.get("undo_start")], [true, "3 players moved to the start area.", true])
	await frames(3)
	eq("…the Undo button", banner.find_child("StartUndo", true, false) != null, true)
	net.start_answer("undo")
	eq("Undo: back where they stood", _spots(rec, ["Bee", "Bo", "Eri"]), [Vector2i(12, 1), Vector2i(13, 1), Vector2i(14, 1)])
	# Asked as the table opens, before anyone is back: they go there as they join.
	var all: Dictionary = net.peers
	net.peers = {}
	net.shared_file = ""
	net.alert = {}
	net.share(rec)
	_tick()
	eq("nobody back yet: asked all the same", net.alert.get("text"), "Your players' tokens are still where they stood last time. Move them to the start area?")
	net.start_answer("yes")
	eq("…they stay till they join", [_spots(rec, ["Bee"]), net.alert.get("text")], [[Vector2i(12, 1)], "They go to the start area as they join."])
	net.peers = all
	for id in all:
		net._add_guest_token(id, all[id])
	eq("…then each on a square of their own", _inside(rec, ["Bee", "Bo", "Eri"]), true)
	var there := _spots(rec, ["Bee"])
	net._add_guest_token(1, all[1])
	eq("a phone back from sleep: where it was", _spots(rec, ["Bee"]), there)
	rec.tokens.filter(func(tk): return tk.name == "Bee")[0].c = 9
	net._add_guest_token(1, all[1])
	eq("…also when she has walked on", _spots(rec, ["Bee"])[0].x, 9)
	# One who doesn't come any more (the review, 2026-12-29): named, and asked about once at a table, however often the map comes up.
	for id in all:
		net._add_guest_token(id, all[id])
	net._start_go("yes", net.shared_file)
	rec.tokens.append({"name": "Ivo", "owner": "gone", "c": 14, "r": 1, "id": "ivo"})
	var up := func() -> Dictionary:
		net.share(other)
		net.alert = {}
		net.start_due = {}
		net.share(rec)
		_tick()
		return net.alert
	eq("only one who isn't back stands elsewhere: named", up.call().get("text"), "Ivo isn't back yet, and stood somewhere else last time. Send Ivo to the start area when they join?")
	net.start_answer("yes")
	eq("…answered: not asked about again tonight", up.call().is_empty(), true)
	rec.tokens.filter(func(tk): return tk.name == "Bee")[0].c = 9
	eq("…someone here who walked off is", up.call().get("text"), "Bee is still where they stood last time. Move them to the start area?")
	# Start area, then Leave them: the last word counts for who comes later.
	net.start_answer("no")
	net._add_guest_token(9, _peer("gone", "Ivo"))
	eq("Leave them after Start area: Ivo joins where he stood", _spots(rec, ["Ivo"]), [Vector2i(14, 1)])
	net._start_late = {net.shared_file: {"gone": true}}
	# A fight begun with the question still open: not asked again after it.
	up.call()
	eq("(the question is open)", net._start_open, net.shared_file)
	net.fight = {"on": true, "id": "f0", "round": 1, "cur": "g1", "list": [{"id": "g1", "name": "Kenny", "init": 3, "conds": []}]}
	net._fight_send()
	net.fight = {}
	eq("a fight since: the question is dropped", net._start_open, "")
	rec.tokens = rec.tokens.filter(func(tk): return tk.name != "Ivo")
	# In a fight nobody is asked, and nobody moves.
	walk.call()
	net.alert = {}
	net.start_due = {"file": net.shared_file}
	net.fight = {"on": true, "id": "f", "round": 1, "cur": "g1", "list": [{"id": "g1", "name": "Kenny", "init": 3, "conds": []}]}
	_tick()
	net.start_answer("yes")
	eq("a fight on: no question, nobody moves", [net.alert.is_empty(), _spots(rec, ["Bee"])], [true, [Vector2i(12, 1)]])
	net.fight = {}
	# The DM is a guest: the question goes to their device, their answer comes back.
	net.peers[4] = _peer("d4", "Gabe")
	net.make_dm("d4")
	net.share(other)
	net.alert = {}
	net.peers[4].out.clear()
	net.share(rec)
	_tick()
	eq("the DM at another's table: the question goes to them only", [net.alert.get("kind", ""), _heard(4, "start_area").map(func(x): return x.k), _heard(1, "start_area").size()], ["", ["ask"], 0])
	net._host_message(1, {"t": "start_go", "what": "yes", "file": net.shared_file})
	eq("a player can't answer it", _spots(rec, ["Bee"]), [Vector2i(12, 1)])
	net._host_message(4, {"t": "start_go", "what": "yes", "file": net.shared_file})
	eq("the DM's yes moves them, and they hear it", [_inside(rec, ["Bee", "Bo", "Eri"]), _heard(4, "start_area").map(func(x): return [x.k, int(x.n)])], [true, [["done", 3]]])
	net._host_message(4, {"t": "dm_walls", "file": net.shared_file, "walls": [], "rooms": [], "start": [[1, 1]]})
	eq("the DM's brush there reaches the host", SA.of(rec).keys(), [Vector2i(1, 1)])
	net._host_message(4, {"t": "dm_walls", "file": net.shared_file, "walls": [], "rooms": []})
	eq("an older DM app sends none: kept", SA.of(rec).size(), 1)
	mv.queue_free()
	vp.queue_free()
	await frames()
	if out != "":
		await _phone(dir, out, rec, t)

func _phone(_dir: String, out: String, rec: Dictionary, t: Dictionary) -> void:
	net.dm = ""
	net.peers.erase(4)
	rec["start"] = [[3, 8], [4, 8]]
	var vp := SubViewport.new()
	vp.size = Vector2i(412, 860)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, t)
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await frames(5)
	if mv.get_node_or_null("DmStrip") == null:
		load("res://ui/dm_strip.gd").toggle(mv)
		await frames(3)
	var st = mv.get_node_or_null("DmStrip")
	st.pick("nogo")
	st._ground_pick("start")
	await _shot(vp, out, "start-phone.png")

func _shot(vp: SubViewport, out: String, f: String) -> void:
	await frames(20)
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out.path_join(f))
