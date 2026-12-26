# Rough ground, and walking past others (the user's pick A, 2026-12-25; core/footing.gd): the cheapest walk, beside a slow
# plain search on random maps; whose squares are closed, slow or free in both years; what costs nothing more; the
# DM's brush; a monster's turn and its own walk; a player's turn on the map sideways and on the phone's Map screen; crawling.
#   godot --headless --path app -s res://tests/rough_ground_check.gd -- DIR [OUT]
# With OUT and a window (godot-offscreen.sh), it saves rough-dm.png, rough-player.png, rough-3d.png.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const Footing := preload("res://core/footing.gd")
const Brain := preload("res://core/brain.gd")
const Play := preload("res://core/play.gd")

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

func set_of(list: Array) -> Dictionary:
	var out := {}
	for q in list:
		out[Vector2i(q[0], q[1])] = true
	return out

# Every square's cost by going over all of them until nothing gets cheaper: slow, and hard to get wrong.
func slow_costs(walls: Array, from: Vector2i, size: Vector2i, n: int, foot: Dictionary) -> Dictionary:
	var got := {from: 0}
	var again := true
	while again:
		again = false
		for at in got.keys():
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var nx: Vector2i = at + Vector2i(dx, dy)
					if nx == at or nx.x < 0 or nx.y < 0 or nx.x + n > size.x or nx.y + n > size.y or Walls.nogo_hits(foot.shut, nx, n) or Walls.blocks(walls, at, nx, n):
						continue
					var c: int = int(got[at]) + int(foot.b if Walls.nogo_hits(foot.rough, nx, n) else foot.a)
					if c < int(got.get(nx, 1 << 30)):
						got[nx] = c
						again = true
	return got

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() else "/tmp"
	var out: String = args[1] if args.size() > 1 else ""
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(100.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	_walks()
	_rules()
	await _table(dir, out)
	await _player(dir, out)
	print("rough_ground: %d failed" % fails)
	quit(1 if fails else 0)

# ---------- 1. the cheapest walk ----------

func _walks() -> void:
	var foot := {"rough": set_of([[3, 0], [3, 1], [3, 2], [3, 3]]), "shut": {}, "a": 1, "b": 2}
	var got := Walls.reach([], Vector2i(0, 1), 4, 10, 4, 1, {}, foot)
	eq("20 ft with a strip of rough ground: past it only 15 ft on", [got.has(Vector2i(3, 1)), got.get(Vector2i(3, 1)), got.has(Vector2i(4, 1)), got.has(Vector2i(2, 1))], [true, 4, false, true])
	eq("across it: three squares and one that costs double", Walls.walk([], Vector2i(1, 1), Vector2i(5, 1), 10, 4, 1, {}, foot), {"steps": 4, "rough": 1, "cost": 5})
	eq("a square of rough ground needs the feet for all of it", Walls.reach([], Vector2i(2, 1), 1, 10, 4, 1, {}, foot).has(Vector2i(3, 1)), false)
	foot.rough = set_of([[3, 1], [3, 2]])
	eq("round it when that's no farther", Walls.walk([], Vector2i(2, 1), Vector2i(4, 1), 10, 4, 1, {}, foot), {"steps": 2, "rough": 0, "cost": 2})
	foot.rough = {}
	foot.shut = set_of([[3, 0], [3, 1], [3, 2], [3, 3]])
	eq("closed squares all the way across: no way", Walls.walk([], Vector2i(1, 1), Vector2i(5, 1), 10, 4, 1, {}, foot), {})
	eq("a plain walk is as it was", [Walls.walk([], Vector2i(0, 0), Vector2i(5, 2)), Walls.walk_steps([], Vector2i(0, 0), Vector2i(5, 2))], [{"steps": 5, "rough": 0, "cost": 5}, 5])
	eq("crawling: every square two", Walls.walk([], Vector2i(0, 0), Vector2i(3, 0), 10, 4, 1, {}, {"rough": {}, "shut": {}, "a": 2, "b": 3}).cost, 6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	var bad := []
	for trial in 24:
		var size := Vector2i(11, 9)
		var walls := []
		for k in 5:
			var a := Vector2i(rng.randi_range(0, 10), rng.randi_range(0, 8))
			walls.append(Walls.make(a, a + (Vector2i(rng.randi_range(1, 4), 0) if rng.randf() < 0.5 else Vector2i(0, rng.randi_range(1, 4)))))
		var f := {"rough": {}, "shut": {}, "a": [1, 2][trial % 2], "b": [2, 3][trial % 2]}
		for k in 30:
			f.rough[Vector2i(rng.randi_range(0, 10), rng.randi_range(0, 8))] = true
		for k in 6:
			f.shut[Vector2i(rng.randi_range(2, 10), rng.randi_range(2, 8))] = true
		var n := 2 if trial % 5 == 4 else 1
		var want := slow_costs(walls, Vector2i.ZERO, size, n, f)
		if Walls.reach(walls, Vector2i.ZERO, 999, size.x, size.y, n, {}, f) != want:
			bad.append("reach %d" % trial)
		for q in want:
			var w := Walls.walk(walls, Vector2i.ZERO, q, size.x, size.y, n, {}, f)
			if q != Vector2i.ZERO and (w.is_empty() or int(w.cost) != int(want[q]) or (int(w.steps) - int(w.rough)) * int(f.a) + int(w.rough) * int(f.b) != int(w.cost)):
				if w.size() or int(want[q]) <= (maxi(q.x, q.y) * 3 + 4) * int(f.b):
					bad.append("walk %d %s" % [trial, q])
		if n == 1:
			var sq := Brain.squares(Rect2i(0, 0, 1, 1), 30, {"walls": walls, "cols": size.x, "rows": size.y, "foot": {"rough": f.rough, "shut": f.shut}})
			var plain := slow_costs(walls, Vector2i.ZERO, size, 1, f.merged({"a": 1, "b": 2}, true))
			if sq.size() != plain.size() or sq.keys().any(func(q): return int(sq[q].d) != int(plain[q])):
				bad.append("squares %d" % trial)
			var goal := Vector2i(10, 8)
			var ap := Fight.approach(Vector2i.ZERO, 1, Rect2i(goal, Vector2i.ONE), 1, [], [], size.x, size.y, 999, walls, {}, false, false, f)
			if ap.reached and Walls.path_cost(ap.path, 1, f) != int(want[ap.path[-1]]):
				bad.append("approach %d" % trial)
	eq("24 random maps: the same costs as the slow search, for every walk", bad, [])
	var foot2 := {"rough": set_of([[2, 0], [3, 0], [4, 0]]), "shut": {}, "a": 1, "b": 2}
	var ap2 := Fight.approach(Vector2i.ZERO, 1, Rect2i(9, 0, 1, 1), 1, [], [], 12, 1, 6, [], {}, false, false, foot2)
	eq("a monster's walk stops where its feet end: 1 + 2 + 2 of 6, not a fourth", [ap2.reached, ap2.path], [false, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]])

# ---------- 2. whose squares ----------

func _rules() -> void:
	var rec := {"npcs": [{"id": "n1", "name": "Ada", "mood": "friendly"}, {"id": "n2", "name": "Bo", "mood": "indifferent"}, {"id": "n3", "name": "Cy", "mood": "hostile"}]}
	var her := {"id": "p", "name": "Eri", "owner": "d1", "c": 0, "r": 0}
	var holt := {"id": "h", "name": "Holt", "owner": "d2", "c": 1, "r": 0}
	var mon := func(art: String, more := {}) -> Dictionary: return {"id": art, "name": art, "art": art, "ed": "2014", "hp": 9, "c": 2, "r": 0}.merged(more, true)
	var how := func(a: Dictionary, b: Dictionary, y: String) -> String: return Footing.passes(null, rec, a, b, y)
	var both := func(a: Dictionary, b: Dictionary) -> Array: return [how.call(a, b, "2014"), how.call(a, b, "2024")]
	eq("a friend: slow in 2014, free in 2024", both.call(her, holt), ["slow", "free"])
	eq("a bandit, her own size: closed", both.call(her, mon.call("bandit")), ["shut", "shut"])
	eq("an ogre, one size up: closed", both.call(her, mon.call("ogre")), ["shut", "shut"])
	eq("a hill giant, two up: through, slowly", both.call(her, mon.call("hill-giant")), ["slow", "slow"])
	eq("a rat, two down: slow in 2014, free in 2024 (Tiny)", both.call(her, mon.call("rat")), ["slow", "free"])
	eq("a giant past her: the same rule", both.call(mon.call("hill-giant"), her), ["slow", "slow"])
	eq("a bandit past her: closed; past another bandit as friends", [both.call(mon.call("bandit"), her), both.call(mon.call("bandit"), mon.call("goblin"))], [["shut", "shut"], ["slow", "free"]])
	eq("a ghost goes through her", both.call(mon.call("ghost"), her), ["slow", "slow"])
	eq("a swarm shares any space", both.call(her, mon.call("swarm-of-rats")), ["slow", "slow"])
	eq("NPCs: friendly, indifferent, hostile", [both.call(her, mon.call("commoner", {"npc": "n1"})), both.call(her, mon.call("commoner", {"npc": "n2"})), both.call(her, mon.call("commoner", {"npc": "n3"}))],
		[["slow", "free"], ["slow", "shut"], ["shut", "shut"]])
	var toks := [her, holt, mon.call("bandit", {"c": 4, "r": 4}), mon.call("ogre", {"c": 6, "r": 4}), mon.call("goblin", {"c": 9, "r": 9, "hp": 0}), {"id": "w", "name": "Weapon", "of": "p", "c": 3, "r": 3}]
	var f := Footing.of(null, rec.merged({"rough": [[8, 8]]}), her, toks)
	eq("on the map: the bandit's square, all four of the ogre's; not a body, a summoned weapon or her own", f.shut.keys(), [Vector2i(4, 4), Vector2i(6, 4), Vector2i(6, 5), Vector2i(7, 4), Vector2i(7, 5)])
	eq("one she can't see leaves no gap", Footing.of(null, rec, her, toks, {"bandit": true}).shut.has(Vector2i(4, 4)), false)
	eq("flying: over all of it", Footing.of(null, rec.merged({"rough": [[8, 8]]}), her, toks, {}, true), {})
	eq("a dragon flies, a bandit and a prone dragon don't", [Footing.monster_flies(mon.call("adult-red-dragon"), false), Footing.monster_flies(mon.call("bandit"), false), Footing.monster_flies(mon.call("adult-red-dragon"), true)], [true, false, false])
	eq("the kraken's Freedom of Movement: no rough ground for it", Footing.of(null, {"rough": [[8, 8]]}, mon.call("kraken"), []), {})

# ---------- 3. the DM's brush, a monster's turn ----------

func _table(dir: String, out: String) -> void:
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.36, 0.3))
	var pic := dir.path_join("rough-map.png")
	img.save_png(pic)
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": pic, "table": true, "named": true,
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5},
		"tokens": [{"id": "g1", "name": "Kenny (Bandit)", "art": "bandit", "ed": "2014", "c": 2, "r": 5, "hp": 11},
			{"id": "p1", "name": "Eri", "owner": "dev-eri", "color": "#4fb36b", "c": 14, "r": 5}]}]}
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(ch.maps[0])
	var fg := Fight.start(ch.maps[0].tokens, net.device_id())
	fg["round"] = 1
	fg["cur"] = "g1"
	net.fight = fg
	net.peers[99] = {"state": "in", "device": "dev-eri", "name": "Eri", "char": "", "out": []}
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await frames(5)
	var rec: Dictionary = mv.current()
	var g1: Dictionary = net.table_token("g1")
	var DmStrip = load("res://ui/dm_strip.gd")
	DmStrip._pref_set("dm_strip", "right,-1")
	DmStrip.toggle(mv)
	await frames(3)
	var st = mv.get_node_or_null("DmStrip")
	st.pick("nogo")
	await frames(2)
	st._ground_pick("rough")
	eq("Rough ground picked in the No-go tool's bar", [st.ground, st._fog_bar.find_child("GroundRough", true, false) != null, st._fog_bar.find_child("NogoCount", true, false).text], ["rough", true, "0 squares"])
	st._nogo_paint(Vector2(5.5, 5.5))
	st._nogo_size(3)
	st._nogo_paint(Vector2(8.5, 5.5))
	st._saved()
	eq("painted: 1 and 3 × 3, and no no-go square", [Walls.rough_of(rec).size(), Walls.nogo_of(rec).size(), st._ground_set().size()], [10, 0, 10])
	st._nogo_mode(true)
	st._nogo_painted = false
	st._nogo_paint(Vector2(8.5, 5.5))
	eq("Erase takes them off, Undo brings them back", [Walls.rough_of(rec).size(), (func(): st.undo(); return Walls.rough_of(rec).size()).call()], [1, 10])
	st._nogo_mode(false)
	st._nogo_clear()
	eq("Clear all: only the rough ground; Undo", [Walls.rough_of(rec).size(), (func(): st.undo(); return Walls.rough_of(rec).size()).call()], [0, 10])
	st.pick("nogo")  # off
	# What the table is told, and what a player's app makes of it.
	var outq: Array = net.peers[99].out
	outq.clear()
	net.walls_changed(rec)
	var said = outq.map(func(b): return JSON.parse_string(b.get_string_from_utf8()) if b is PackedByteArray else b).filter(func(m): return m is Dictionary and m.get("t", "") == "walls")
	eq("the players' maps get it", said.size() > 0 and Walls.rough_of({"rough": said[-1].get("rough", [])}).size() == 10, true)

	# Kenny's turn: 30 ft from (2, 5). Rough: rows 4 to 6 of columns 7 to 9, and (5, 5).
	rec["rough"] = []
	for x in range(4, 8):
		for y in range(0, 12):
			rec.rough.append([x, y])  # a strip four wide, all the way down
	mv.is_turn_of(g1)
	mv.monster_turn["moved"] = 0
	mv.monster_turn["extra"] = 0
	eq("Kenny's squares: one plain and two rough take 25 of his 30 ft", [Walls.reach([], Vector2i(2, 5), mv.walk_budget(g1, 6, true, {}, false), 20, 12, 1, {}, mv.footing(g1)).has(Vector2i(5, 5)), Walls.reach([], Vector2i(2, 5), 6, 20, 12, 1, {}, mv.footing(g1)).has(Vector2i(6, 5))], [true, false])
	mv._drop(g1, Vector2i(6, 5))
	eq("dragged too far over it: back where he was, and why", [int(g1.c), "rough ground costs double" in _note(mv)], [2, true])
	mv._drop(g1, Vector2i(5, 5))
	eq("dragged 15 ft over it: 25 ft gone", [int(g1.c), mv.spare_squares(g1), mv.squares_left(g1)], [5, 1, 1])
	mv._drop(g1, Vector2i(6, 5))
	eq("5 ft left aren't enough for another one", int(g1.c), 5)
	# His own walk to Eri (Move): the same feet.
	g1.merge({"c": 2, "r": 5}, true)
	mv.monster_turn["moved"] = 0
	mv.monster_turn["extra"] = 0
	var w: Dictionary = await mv.walk_into_reach(mv._token_index("g1"), mv._token_index("p1"), 1)
	eq("Move: as far as his feet go over it", [int(g1.c), int(w.moved), mv.spare_squares(g1)], [5, 3, 1])
	# Past Eri in a corridor: closed to him; a hill giant goes through her, slowly.
	rec["rough"] = []
	rec["walls"] = [Walls.make(Vector2i(0, 5), Vector2i(20, 5)), Walls.make(Vector2i(0, 6), Vector2i(20, 6))]
	g1.merge({"c": 12, "r": 5}, true)
	mv.monster_turn["moved"] = 0
	mv.monster_turn["extra"] = 0
	var can := Walls.reach(rec.walls, Vector2i(12, 5), 6, 20, 12, 1, {}, mv.footing(g1))
	eq("Eri in a corridor: nobody gets past her", [can.has(Vector2i(13, 5)), can.has(Vector2i(14, 5)), can.has(Vector2i(15, 5))], [true, false, false])
	rec["walls"] = []
	if out != "":
		rec["rough"] = [[5, 3], [6, 3], [7, 3], [5, 4], [6, 4], [7, 4], [8, 4], [4, 5], [5, 5], [6, 5], [7, 5], [4, 6], [5, 6], [6, 6]]
		g1.merge({"c": 2, "r": 5}, true)
		mv.monster_turn["moved"] = 0
		mv.monster_turn["extra"] = 0
		st.pick("nogo")
		mv._sel = -1
		mv._show_token_bar()
		mv._fit()
		await frames(20)
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("rough-dm.png"))
		st.pick("nogo")
	mv.queue_free()
	vp.queue_free()
	await frames()

func _note(mv) -> String:
	return " ".join(mv._note_node.find_children("*", "Label", true, false).map(func(l): return l.text)) if is_instance_valid(mv._note_node) else ""

# ---------- 4. a player's turn ----------

func _player(dir: String, out: String) -> void:
	var pic := dir.path_join("rough-map.png")
	for y in ["2014", "2024"]:
		var ch := {"id": "c1", "meta": {"rules": y}, "identity": {"name": "Holt", "species": "Human", "size": "Medium"}, "display": {"theme": "obsidian"},
			"abilities": {"str": {"base": 17}, "con": {"base": 14}, "dex": {"base": 13}, "wis": {"base": 11}, "int": {"base": 10}, "cha": {"base": 12}}, "hp": {"base": 44, "bonus": 0, "override": null},
			"classes": [{"name": "Fighter", "level": 5, "hitDie": 10}], "speed": 30, "state": {},
			"maps": [{"map": pic, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5},
				"rough": [[4, 0], [4, 1], [4, 2], [4, 3], [4, 4], [4, 5], [4, 6], [4, 7], [4, 8], [4, 9], [4, 10], [4, 11]],
				"tokens": [{"id": "me", "name": "Holt", "me": true, "c": 2, "r": 5}, {"id": "e", "name": "Eri", "owner": "dev-eri", "c": 2, "r": 4},
					{"id": "k", "name": "Kenny (Bandit)", "art": "bandit", "c": 3, "r": 5}]}]}
		net.save_cb = func(): pass
		net.combat_log = []
		net.role = "guest"
		net._dm = "devD"
		net.ch = ch
		net.shared_file = load("res://core/map_photo.gd").map_file(ch.maps[0])
		net.fight = {"on": true, "id": "f" + y, "round": 2, "cur": "me", "list": [{"id": "me", "name": "Holt", "dev": net.my_id(), "init": 14, "conds": []},
			{"id": "e", "name": "Eri", "dev": "dev-eri", "init": 12, "conds": []}, {"id": "k", "name": "Kenny (Bandit)", "init": 9, "conds": []}]}
		var vp := SubViewport.new()
		vp.size = Vector2i(1200, 720)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var mv = load("res://ui/map_view.gd").new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
		vp.add_child(mv)
		mv.size = Vector2(vp.size)
		await frames(5)
		var me: Dictionary = mv._tokens()[mv._my_token()]
		net.my_turn()["did"] = ["Disengage"]  # (no opportunity attacks: tests/move_check.gd has those)
		var feet: int = mv.my_feet_left(true)
		eq(y + ": his turn, 30 ft", feet, 30)
		var foot: Dictionary = mv.footing(me)
		eq(y + ": Kenny's square closed, Eri's %s" % ("slow" if y == "2014" else "plain"), [foot.shut.keys(), foot.rough.has(Vector2i(2, 4)), foot.a, foot.b], [[Vector2i(3, 5)], y == "2014", 1, 2])
		mv._drop(me, Vector2i(5, 5))
		eq(y + ": round Kenny and over the rough strip: 20 ft of his 30", [int(me.c), int(net.my_turn().moved)], [5, 20])
		me.merge({"c": 2, "r": 5}, true)
		net.my_turn()["moved"] = 15
		mv._drop(me, Vector2i(5, 5))
		eq(y + ": with 15 left it's too far, and it says why", [int(me.c), "That takes 20 ft of movement (rough ground costs double): you have 15 ft left." in _note(mv)], [2, true])
		# North past Eri: straight through her, or round.
		net.my_turn()["moved"] = 0
		ch.maps[0]["walls"] = [Walls.make(Vector2i(2, 0), Vector2i(2, 12)), Walls.make(Vector2i(3, 0), Vector2i(3, 12))]
		mv._drop(me, Vector2i(2, 3))
		eq(y + ": a corridor with Eri in it", int(net.my_turn().moved), 15 if y == "2014" else 10)
		me.merge({"c": 2, "r": 5}, true)
		ch.maps[0].tokens[1].merge({"c": 9, "r": 9}, true)
		ch.maps[0].tokens[2].merge({"c": 2, "r": 4}, true)
		net.my_turn()["moved"] = 0
		mv._drop(me, Vector2i(2, 3))
		eq(y + ": with Kenny in it: no way", [int(me.r), int(net.my_turn().moved), "You can't go through an enemy's square" in _note(mv)], [5, 0, true])
		net.fight.list[2].conds = [{"n": "Unconscious", "left": -1}]
		mv._drop(me, Vector2i(2, 3))
		eq(y + ": Kenny asleep: over him in 2024 only", [int(me.r), int(net.my_turn().moved)], [5, 0] if y == "2014" else [3, 15])
		net.fight.list[2].conds = []
		ch.maps[0]["walls"] = []
		# Crawling over rough ground: 15 ft a square.
		ch.maps[0].tokens[2].merge({"c": 12, "r": 1}, true)
		me.merge({"c": 3, "r": 5}, true)
		net.my_turn()["moved"] = 0
		Play.set_condition(ch, "Prone", true)
		mv._drop(me, Vector2i(5, 5))
		eq(y + ": crawling onto it 15 ft, off it 10", [int(me.c), int(net.my_turn().moved)], [5, 25])
		Play.set_condition(ch, "Prone", false)
		# Freedom of Movement, and the Fly picked.
		me.merge({"c": 3, "r": 5}, true)
		net.my_turn()["moved"] = 0
		ch["items"] = [{"id": "r1", "name": "Ring of Free Action", "equipped": true, "attuned": true}]
		mv._drop(me, Vector2i(5, 5))
		eq(y + ": a Ring of Free Action: 10 ft", int(net.my_turn().moved), 10)
		ch.erase("items")
		me.merge({"c": 3, "r": 5}, true)
		net.my_turn()["moved"] = 0
		net.my_turn()["mode"] = "fly"
		mv._drop(me, Vector2i(5, 5))
		eq(y + ": flying: 10 ft", int(net.my_turn().moved), 10)
		net.my_turn()["mode"] = "walk"
		if out != "" and y == "2014":
			me.merge({"c": 3, "r": 6}, true)
			net.my_turn()["moved"] = 10
			ch.maps[0].tokens[1].merge({"c": 2, "r": 5}, true)
			ch.maps[0].tokens[2].merge({"c": 4, "r": 5}, true)
			ch.maps[0]["rough"] = [[6, 3], [7, 3], [8, 3], [5, 4], [6, 4], [7, 4], [8, 4], [9, 4], [5, 5], [6, 5], [7, 5], [8, 5], [9, 5], [5, 6], [6, 6], [7, 6], [4, 7], [5, 7], [6, 7], [4, 8], [5, 8]]
			mv.mark_3d_dirty()
			if is_instance_valid(mv._note_node):
				mv._note_node.queue_free()
			mv._fit()
			await frames(20)
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(out.path_join("rough-player.png"))
			mv.set_view_mode("iso")
			await frames(40)
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(out.path_join("rough-3d.png"))
			mv.set_view_mode("2d")
			await frames(4)
		# The phone's Map screen counts the same.
		ch.maps[0]["rough"] = []
		for r in 12:
			ch.maps[0].rough.append([4, r])
		me.merge({"c": 2, "r": 5}, true)
		ch.maps[0].tokens[1].merge({"c": 2, "r": 4}, true)
		ch.maps[0].tokens[2].merge({"c": 3, "r": 5}, true)
		net.my_turn()["moved"] = 10
		var tm = load("res://ui/table_map.gd").new()
		net.status = "At Morrow's table"
		net.map_in = true
		tm.t = mv.t
		root.add_child(tm)
		await frames(3)
		tm._start(net, false)
		eq(y + ": the phone's lit squares: 20 ft left, none past the strip but one beyond", [tm._reach.has(Vector2i(4, 5)), tm._reach.has(Vector2i(5, 5)), tm._reach.has(Vector2i(6, 5)), tm._reach.has(Vector2i(3, 5))], [true, true, false, false])
		tm._move_to(net, me, Vector2i(4, 5))
		eq(y + ": …and a move onto the strip takes 15", int(net.my_turn().moved), 25)
		tm.queue_free()
		mv.queue_free()
		vp.queue_free()
		await frames()
