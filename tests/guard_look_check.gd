# Which way a guard looks (core/look.gd, ui/guard_look.gd; the user's pick, 2026-12-28: 120°, guards only): the cone and
# what stops it, who's seen in the dark, hidden or Invisible, walking and the arrow turning one (flat and 3D), the DM's
# card and its three answers, and that it's off by default, in a fight and on a player's screen.
# CC_TABLE_CFG=OUT/t.cfg godot --headless --path . -s res://tests/guard_look_check.gd -- OUT_DIR
extends SceneTree

const Look := preload("res://core/look.gd")
const Walls := preload("res://core/walls.gd")
const Net := preload("res://core/table_net.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const DmDo := preload("res://core/dm_do.gd")

const ALL_OF_THEM := 70
var ran := 0
var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	ran += 1
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func eq(name: String, got, want) -> void:
	ok(name, got == want, "%s, not %s" % [got, want])

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func words(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return str(l.text)) if n != null else []

func _initialize() -> void:
	_run.call_deferred()

func _inside(poly: PackedVector2Array, p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, poly)

# What's seen on a map full of walls, beside the plain way: a square is seen when no wall lies between (core/walls.gd tries
# each ray only against the walls lying its way, so one it missed would be seen through).
func _many_walls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var wrong := []
	var tried := 0
	for m in 8:
		var walls := []
		for i in 60 + m * 20:
			var a := Vector2(rng.randi_range(0, 40), rng.randi_range(0, 40))
			walls.append(Walls.make(a, a + [Vector2(rng.randi_range(1, 25), 0), Vector2(0, rng.randi_range(1, 25)), Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))][i % 3]))
		var at := Walls.eye(walls, Vector2(rng.randi_range(5, 35) + 0.5, rng.randi_range(5, 35) + 0.5))
		var seen := Walls.sight_poly(walls, at, 80.0)
		var segs := walls.map(func(w): return [Walls.a_of(w), Walls.b_of(w)])
		for k in 400:
			var p := at + Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(0.5, 12.0)
			var way := (p - at).normalized() * 0.05
			# Behind a wall, in front of them all, or so near one's face or end that either is right.
			var by := [way, -way, way.orthogonal(), -way.orthogonal()].map(func(o): return segs.any(func(s): return Geometry2D.segment_intersects_segment(at, p + o, s[0], s[1]) != null))
			if by.has(true) and by.has(false):
				continue
			tried += 1
			if _inside(seen, p) == by[0]:
				wrong.append([m, p])
	ok("400 squares on each of eight maps full of walls: seen when no wall's between, never through one", wrong.is_empty() and tried > 2500, [tried, wrong.size(), wrong.slice(0, 3)])

# How many of these triangles a point is in.
func _hits(seen: Dictionary, p: Vector2) -> int:
	var n := 0
	for k in range(0, seen.idx.size(), 3):
		if Geometry2D.point_is_inside_triangle(p, seen.pts[seen.idx[k]], seen.pts[seen.idx[k + 1]], seen.pts[seen.idx[k + 2]]):
			n += 1
	return n

# What a cone shows on a dark map (the user, 2026-12-28: only what the guard really sees).
func _in_the_dark() -> void:
	var at := Vector2(10.5, 10.5)
	var cone := Look.cone([], at, 0, 50.0)
	var none := {"dark": 0, "only": 0}
	var sixty := {"dark": 60, "only": 0}
	var shows := func(eyes: Dictionary, dark: bool, lit: Array, xs: Array) -> Array:
		var got := Look.seen(cone, at, eyes, 5.0, dark, lit)
		return xs.map(func(x): return _hits(got, Vector2(x, 10.6)) > 0)
	eq("by day: all of it", shows.call(none, false, [], [11, 22, 24, 50]), [true, true, true, true])
	eq("in the dark, 60 ft of darkvision: 12 squares and no more", shows.call(sixty, true, [], [11, 22.8, 23.2, 50]), [true, true, false, false])
	ok("…with none: nothing, and no line", shows.call(none, true, [], [11, 12, 30]) == [false, false, false] and Look.seen(cone, at, none, 5.0, true, []).edge.is_empty())
	var torch := Look.apart([Walls.sight_poly([], Vector2(30.5, 10.5), 8.0)])
	eq("…but a torch far off, and only round it", shows.call(none, true, torch, [21, 24, 37, 40]), [false, true, true, false])
	eq("…past the darkvision too", shows.call(sixty, true, torch, [20, 24, 37, 40]), [true, true, true, false])
	eq("blind past 30 ft: no further, a torch or not, day or night", [shows.call({"dark": 30, "only": 30}, true, torch, [16, 18, 30]), shows.call({"dark": 30, "only": 30}, false, [], [16, 18, 30])], [[true, false, false], [true, false, false]])
	eq("no stat block: all of it, as nothing's known", shows.call({}, true, [], [50]), [true])

	# Lights over each other and over its own eyes' reach, round walls: each place is drawn once, and only where it sees.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var wrong := []
	var tried := 0
	for m in 12:
		var walls := []
		for i in 25:
			var a := Vector2(rng.randi_range(0, 30), rng.randi_range(0, 30))
			walls.append(Walls.make(a, a + [Vector2(rng.randi_range(1, 8), 0), Vector2(0, rng.randi_range(1, 8))][i % 2]))
		var here := Vector2(rng.randi_range(4, 26) + 0.5, rng.randi_range(4, 26) + 0.5)
		var poly := Look.cone(walls, here, rng.randi_range(0, 359), 45.0)
		var lamps := []
		for i in 9:
			lamps.append(Walls.sight_poly(walls, Vector2(rng.randi_range(2, 28) + 0.5, rng.randi_range(2, 28) + 0.5), [2.0, 6.0, 12.0][i % 3]))
		var ft: int = [0, 10, 30, 60][m % 4]
		var got := Look.seen(poly, here, {"dark": ft, "only": 0}, 5.0, true, Look.apart(lamps))
		for k in 300:
			var p := Vector2(rng.randf_range(0, 30), rng.randf_range(0, 30))
			var d := (p - here).abs()
			var near := func(q: Vector2) -> bool: return _inside(poly, q) and ((ft > 0 and maxf(absf(q.x - here.x), absf(q.y - here.y)) <= ft / 5.0 + 0.5) or lamps.any(func(l): return _inside(l, q)))
			var by := [Vector2(0.03, 0), Vector2(-0.03, 0), Vector2(0, 0.03), Vector2(0, -0.03)].map(func(o): return near.call(p + o))
			if by.has(true) and by.has(false):
				continue  # on an edge
			tried += 1
			if _hits(got, p) != (1 if by[0] else 0):
				wrong.append([m, p, _hits(got, p), by[0]])
	ok("nine lights and its own eyes among walls: every place it sees drawn once, no other", wrong.is_empty() and tried > 3000, [tried, wrong.size(), wrong.slice(0, 3)])

	# Peeking round a corner: the end of a wall, the token's middle behind it.
	var g := {"id": "g", "name": "Goblin", "art": "goblin", "c": 2, "r": 12, "facing": 0}
	var wall := [Walls.make(Vector2(8, 0), Vector2(8, 10.3))]
	var day := {"grid": {"across": 30, "down": 20}, "feet": 5, "walls": wall}
	var eri := {"id": "e", "name": "Eri", "owner": "d1", "c": 9, "r": 9}
	var view := Look.cone(wall, Look.mid(g), 0, 40.0)
	ok("her middle is behind the corner, an edge of her isn't: it could see her", not _inside(view, Look.mid(eri)) and Look.sees(day, [g, eri], g, eri, view))
	ok("…a square further back it couldn't", not Look.sees(day, [g, eri], g, eri.merged({"r": 7}, true), view))
	var thin := wall + [Walls.make(Vector2(8, 9.62), Vector2(12, 9.62))]
	ok("…nor past a wall that runs through her square", not Look.sees(day.merged({"walls": thin}, true), [g, eri], g, eri, Look.cone(thin, Look.mid(g), 0, 40.0)))

func _the_rule() -> void:
	_many_walls()
	_in_the_dark()
	var at := Vector2(10.5, 10.5)
	var open := Look.cone([], at, 0, 30.0)
	var ray := func(deg: float, far: float) -> Vector2: return at + Look.dir(deg) * far
	eq("120° wide: 59° to either side is in it, 61° isn't, nor behind", [59, -59, 0, 61, -61, 180].map(func(d): return _inside(open, ray.call(d, 9.0))), [true, true, true, false, false, false])
	var down := Look.cone([], at, 300, 30.0)
	eq("…whichever way it's turned (over the 0 too)", [300, 355, 245, 5, 120].map(func(d): return _inside(down, ray.call(d, 9.0))), [true, true, true, false, false])
	var wall := [Walls.make(Vector2(14, 5), Vector2(14, 16))]
	var cut := Look.cone(wall, at, 0, 30.0)
	ok("a wall stops it", _inside(cut, Vector2(13, 10.5)) and not _inside(cut, Vector2(16, 10.5)))
	var shut := [Walls.make(Vector2(14, 0), Vector2(14, 10)), Walls.make(Vector2(14, 10), Vector2(14, 11), "door"), Walls.make(Vector2(14, 11), Vector2(14, 20))]
	ok("a shut door too", not _inside(Look.cone(shut, at, 0, 30.0), Vector2(16, 10.5)))
	shut[1]["open"] = true
	ok("…and an open one doesn't", _inside(Look.cone(shut, at, 0, 30.0), Vector2(16, 10.5)) and not _inside(Look.cone(shut, at, 0, 30.0), Vector2(16, 14.5)))
	var star := true
	for d in range(0, 360, 15):
		var c := Look.cone(shut + [Walls.make(Vector2(5, 8), Vector2(9, 8))], at, d, 30.0)
		star = star and c.size() >= 4 and not c.has(Vector2.INF) and absf(c[1].distance_to(c[0])) > 0.0
	ok("a cone each way round, never empty", star)

	var rec := {"grid": {"across": 20, "down": 20}, "walls": [Walls.make(Vector2(5, 0), Vector2(5, 4))]}
	eq("walking turns it: right, down, and up to the left", [Look.walked(rec, Vector2(8.5, 8.5), Vector2(12.5, 8.5), 1, 90), Look.walked(rec, Vector2(8.5, 8.5), Vector2(8.5, 11.5), 1, 0),
		Look.walked(rec, Vector2(8.5, 8.5), Vector2(6.5, 6.5), 1, 0)], [0, 90, 225])
	eq("not moved: as it was", Look.walked(rec, Vector2(8.5, 8.5), Vector2(8.5, 8.5), 1, 33), 33)
	var round_corner := Look.walked(rec, Vector2(4.5, 1.5), Vector2(5.5, 1.5), 1, 90)
	ok("round the end of a wall: the way of its last step (up), not through the wall", round_corner in [270, 315, 225], round_corner)

	# Who it sees: a bandit has no darkvision, a goblin has 60 feet of it.
	var bandit := {"id": "b", "name": "Bandit", "art": "bandit", "c": 2, "r": 5, "facing": 0}
	var goblin := {"id": "g", "name": "Goblin", "art": "goblin", "c": 2, "r": 5, "facing": 0}
	var eri := {"id": "e", "name": "Eri", "owner": "d1", "c": 8, "r": 5}
	var day := {"grid": {"across": 40, "down": 20}, "feet": 5}
	var dark := day.merged({"light": "dark"})
	var look := func(r: Dictionary, g: Dictionary, p: Dictionary, hid := 0, inv := false) -> bool: return Look.sees(r, [g, p], g, p, Look.cone([], Look.mid(g), Look.facing(g), 50.0), hid, inv)
	ok("by day the bandit could see her, and not turned away", look.call(day, bandit, eri) and not look.call(day, bandit.merged({"facing": 180}, true), eri))
	ok("in the dark it couldn't; a goblin's darkvision does", not look.call(dark, bandit, eri) and look.call(dark, goblin, eri))
	ok("…not past its 60 feet", not look.call(dark, goblin, eri.merged({"c": 20}, true)))
	ok("a torch in her hand: the bandit sees her", look.call(dark, bandit, eri.merged({"light": "torch"})))
	ok("hidden with 14 over its passive 10: not seen; with 10: it is", not look.call(day, bandit, eri, 14) and look.call(day, bandit, eri, 10))
	ok("Invisible: not seen", not look.call(day, bandit, eri, 0, true))
	eq("what Stealth must reach: over the best passive Perception (the bandit's 10, the goblin's 9)", [Look.dc([goblin]), Look.dc([goblin, bandit])], [10, 11])
	eq("names", [Look.names(["Eri"]), Look.names(["Eri", "Holt"]), Look.names(["Eri", "Holt", "Sela"])], ["Eri", "Eri and Holt", "Eri, Holt and Sela"])

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	load("res://ui/map_view_3d.gd").CFG_PATH = out.path_join("view.cfg")
	create_timer(60.0).timeout.connect(func():
		print("FAIL timed out")
		quit(2))
	_the_rule()

	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.45, 0.4))
	img.save_png(out.path_join("table-guard.png"))
	var rec := {"map": out.path_join("table-guard.png"), "table": true, "grid": {"across": 20, "down": 12, "x": 0.0, "y": 0.0, "w": 0.05, "h": 1.0 / 12.0},
		"tokens": [{"id": "p1", "name": "Eri", "owner": "d1", "c": 8, "r": 1, "color": "#c86fd6"},
			{"id": "p2", "name": "Holt", "owner": "d2", "c": 1, "r": 1, "color": "#5890e0"},
			{"id": "b1", "name": "Bram (Bandit)", "art": "bandit", "c": 6, "r": 6, "hp": 11, "hp_max": 11},
			{"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "c": 15, "r": 9, "hp": 7, "hp_max": 7},
			{"id": "x1", "name": "Dead one", "art": "goblin", "c": 12, "r": 9, "hp": 0, "hp_max": 7},
			{"id": "n1", "name": "Mags", "art": "commoner", "npc": "mags", "c": 18, "r": 1}],
		"npcs": [{"id": "mags", "name": "Mags", "mood": "friendly"}]}
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [rec]}
	net.shared_file = "table-guard.png"
	net.role = "host"
	net.make_dm(net.device_id())
	for x in [[1, "d1", "Eri"], [2, "d2", "Holt"]]:
		net.peers[x[0]] = {"tcp": null, "state": "in", "device": x[1], "name": x[2], "char": x[2], "out": []}
	var mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	mv.size = Vector2(1000, 640)
	await frames(4)
	var toks: Array = mv._tokens()
	var by := func(id: String) -> Dictionary: return mv._tokens()[mv._token_index(id)]
	var px := func(id: String) -> Vector2: return mv._token_pos(mv._token_index(id), by.call(id), {})
	var card := func() -> Control: return mv.find_child("GuardCard", true, false)
	var settle := func():
		mv._canvas.queue_redraw()
		mv.guards.watch(mv._tokens())
		await frames(3)

	# ---- off, as the free rules have it ----
	ok("off until the DM turns it on: no cones, no arrows", net.house_rule("look") == "off" and mv.guards.all().is_empty() and not mv.guards.press(px.call("b1") + Vector2(0, 25)))
	mv._drop(by.call("b1"), Vector2i(7, 6))
	ok("…and a walk leaves no trace on its token", not by.call("b1").has("facing"), by.call("b1"))
	mv._drop(by.call("b1"), Vector2i(6, 6))
	var hr: Dictionary = DmDo._house_step({"rule": "guards look one way", "on": true})
	eq("the DM's wizard has the rule", [hr.get("k"), hr.get("v")], ["look", "on"])
	eq("…and how hurt they look is still its own", DmDo._house_step({"rule": "how hurt they look", "on": true}).get("k"), "hurt")
	net.set_house("look", "on")
	await settle.call()
	eq("on: the living enemies watch, not a dead one nor a friendly NPC", mv.guards.all().map(func(g): return str(mv._tokens()[g.i].id)), ["b1", "g1"])
	eq("never turned yet: down the map", mv.guards.all().map(func(g): return g.deg), [90, 90])
	ok("nobody's in sight: no card", card.call() == null)

	# ---- turning one ----
	mv._drop(by.call("b1"), Vector2i(9, 6))
	eq("walked to the right: it looks right", by.call("b1").get("facing"), 0)
	mv._drop(by.call("b1"), Vector2i(6, 6))
	eq("…and back: left", by.call("b1").get("facing"), 180)
	var arrow := func(id: String) -> Vector2:
		for g in mv.guards.all():
			if str(mv._tokens()[g.i].id) == id:
				return mv.guards._arrow_at(g)
		return Vector2(-1, -1)
	var p: Vector2 = arrow.call("b1")
	mv._down(p)
	ok("a press on its arrow takes hold of it, not of the token", mv.guards.turning() and mv._drag_token == -1)
	mv._move(mv._sq_px(Vector2(6.5, 9.5)), Vector2(20, 60))
	ok("…dragged down: the cone turns with the finger, the token isn't changed yet", mv.guards.all()[0].deg == 90 and by.call("b1").facing == 180, mv.guards.all()[0].deg)
	mv._up(mv._sq_px(Vector2(6.5, 9.5)))
	ok("…let go: it looks down, and hasn't moved", by.call("b1").facing == 90 and [int(by.call("b1").c), int(by.call("b1").r)] == [6, 6] and not mv.guards.turning(), by.call("b1"))
	p = arrow.call("b1")
	mv._down(p)
	mv._up(p)
	eq("a tap on the arrow: an eighth of the way round", by.call("b1").facing, 135)
	mv._down(px.call("b1"))
	ok("a press on the token itself still takes the token", not mv.guards.turning() and mv._drag_token == mv._token_index("b1"))
	mv._up(px.call("b1"))
	mv._sel = -1
	mv._show_token_bar()
	by.call("b1").facing = 90
	await settle.call()

	# ---- the card ----
	by.call("p1").merge({"c": 6, "r": 10}, true)
	await settle.call()
	ok("Eri walks into its sight: the DM is asked", card.call() != null and words(card.call()).has("Bram could see Eri") and words(card.call()).any(func(w): return w.contains("assive Perception 10")), words(card.call()))
	ok("…with three answers", ["Ask for Stealth", "Spotted", "Let it go"].all(func(w): return words(card.call()).has(w)), words(card.call()))
	mv.refresh()
	await frames(3)
	ok("the card stays through a refresh, and over the bar", card.call() != null and card.call().get_index() > mv._bar.get_index(), card.call())
	by.call("p2").merge({"c": 7, "r": 9}, true)
	await settle.call()
	ok("Holt too: one card for both", mv.find_children("GuardCard", "", true, false).size() == 1 and words(card.call()).has("Bram could see Eri and Holt"), words(card.call()))
	tap(card.call().find_child("LetItGo", true, false))
	await settle.call()
	ok("Let it go: gone, and nobody's told", card.call() == null and not net.combat_log.any(func(e): return str(e.get("k", "")) in ["check", "fight"]))
	by.call("p1").c = 7
	await settle.call()
	ok("still in its sight: not asked again", card.call() == null)
	by.call("p1").merge({"c": 6, "r": 1}, true)
	await settle.call()
	by.call("p1").merge({"c": 6, "r": 10}, true)
	await settle.call()
	ok("out of its sight and back: asked again, for her alone", words(card.call()).has("Bram could see Eri"), words(card.call()))
	tap(card.call().find_child("AskStealth", true, false))
	await frames(3)
	var asked: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "check")
	ok("Ask for Stealth: her phone is asked, DC 11, and it doesn't say who's watching", asked.size() == 1 and asked[0].to_dev == "d1" and asked[0].skill == "stealth" and int(asked[0].dc) == 11 and not str(asked[0]).contains("Bram"), asked)
	ok("…and the card is gone", card.call() == null)
	for x in root.get_children():
		if x.get_script() == load("res://ui/check_card.gd"):
			x.queue_free()

	by.call("p1").merge({"c": 6, "r": 1}, true)
	await settle.call()
	by.call("p1").merge({"c": 6, "r": 10, "hid": 17}, true)
	await settle.call()
	ok("hidden with 17: nothing's asked", card.call() == null, words(card.call()))
	by.call("p1").hid = 8
	await settle.call()
	ok("hidden with 8, under its 10: asked", card.call() != null)
	var sent := func() -> String: return "".join(net.peers[1].out.map(func(b): return b.get_string_from_utf8() if b is PackedByteArray else str(b)))
	net.peers[1].out = []
	tap(card.call().find_child("Spotted", true, false))
	await frames(3)
	ok("Spotted: in everyone's history, and on her phone she isn't hidden any more", net.combat_log.any(func(e): return str(e.get("text", "")) == "Bram spotted Eri.") and sent.call().contains("\"found\""), [net.combat_log.map(func(e): return e.get("text")), sent.call()])
	# Dragged by its top: it stays there, and comes up there the next time.
	by.call("p1").merge({"c": 6, "r": 1, "hid": 0}, true)
	by.call("p2").merge({"c": 1, "r": 1}, true)
	await settle.call()
	by.call("p2").merge({"c": 5, "r": 9}, true)
	await settle.call()
	var c0: Control = card.call()
	var top: Control = c0.find_children("*", "Control", true, false).filter(func(c): return c.mouse_default_cursor_shape == Control.CURSOR_MOVE)[0]
	var was_at := c0.global_position
	var c0_wide := c0.size.x
	var push := func(ev: InputEventMouse, at_: Vector2):
		ev.global_position = at_
		top.gui_input.emit(ev)
	var press := func(down: bool, at_: Vector2):
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		push.call(ev, at_)
	press.call(true, was_at + Vector2(20, 10))
	push.call(InputEventMouseMotion.new(), was_at + Vector2(-60, 210))
	press.call(false, was_at + Vector2(-60, 210))
	var put := was_at + Vector2(-80, 200)
	mv.guards.place()
	ok("the DM drags the card off a guard: it stays there", c0.global_position.distance_to(put) < 2, [was_at, c0.global_position])
	tap(c0.find_child("LetItGo", true, false))
	by.call("p2").merge({"c": 1, "r": 1}, true)
	await settle.call()
	by.call("p2").merge({"c": 5, "r": 9}, true)
	await settle.call()
	ok("…and the next one comes up there, as wide", card.call() != null and card.call() != c0 and card.call().global_position.distance_to(put) < 3 and is_equal_approx(card.call().size.x, c0_wide), [put, card.call().global_position if card.call() != null else null])
	tap(card.call().find_child("LetItGo", true, false))
	by.call("p2").merge({"c": 1, "r": 1}, true)
	await settle.call()
	by.call("p1").merge({"c": 6, "r": 1, "hid": 0}, true)
	by.call("b1")["hide"] = true
	await settle.call()
	by.call("p1").merge({"c": 6, "r": 10}, true)
	await settle.call()
	tap(card.call().find_child("Spotted", true, false))
	await frames(3)
	ok("a guard the players don't see isn't named", net.combat_log.any(func(e): return str(e.get("text", "")) == "Someone spotted Eri."), net.combat_log.map(func(e): return e.get("text")))
	by.call("b1")["hide"] = false

	# ---- a fight, and after it ----
	by.call("p2").merge({"c": 1, "r": 1}, true)
	await settle.call()
	by.call("p2").merge({"c": 7, "r": 9}, true)
	await settle.call()
	ok("(asked about Holt)", card.call() != null)
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "b1", "list": [{"id": "b1", "name": "Bram", "dev": "", "init": 12, "d": 11}, {"id": "p1", "name": "Eri", "dev": "d1", "init": 9, "d": 8}]}
	await settle.call()
	ok("a fight: they watch all around, so no cones and no card", mv.guards.all().is_empty() and card.call() == null)
	net.fight = {}
	await settle.call()
	ok("over: the cones are back, and nobody's asked about those standing there", mv.guards.all().size() == 2 and card.call() == null, words(card.call()))

	# ---- 3D ----
	mv.set_view_mode("orbit")
	await frames(6)
	var v3 = mv._view3d
	ok("3D: the cones and arrows on the floor", v3._guards_root.get_child_count() == 3 and v3._guards_root.visible, v3._guards_root.get_child_count())
	var g0: Dictionary = mv.guards.all()[0]
	var at3: Vector2 = v3.world_to_screen(Vector3(v3._guard_arrow(g0).x, 0.05, v3._guard_arrow(g0).y))
	ok("…its arrow takes a press", v3._press_guard(at3))
	mv.guards.drag(Look.mid(by.call("b1")) + Vector2(3, 0))
	mv.guards.let_go(true)
	eq("…and turns it", by.call("b1").facing, 0)
	var yaw: float = v3._figure_yaw(mv._token_index("b1"), by.call("b1"), Look.mid(by.call("b1")), mv._tokens(), true)
	ok("a figure faces the way it looks", absf(angle_difference(yaw, PI / 2.0)) < 0.01, yaw)
	mv.set_view_mode("2d")
	await frames(3)

	# ---- who else has it ----
	net._dm_tokens([{"id": "b1", "c": 6, "r": 6, "facing": 725}], [])
	eq("a DM at someone else's table: the host keeps the way it looks", by.call("b1").facing, 5)
	net.make_dm("d1")
	ok("on a screen that isn't the DM's: no cones, no arrow, no card", not net.is_dm() and mv.guards.live() == Net.is_dm_profile(mv.ch))
	mv.ch = {"id": "me", "identity": {"name": "Holt"}, "state": {}, "maps": mv.ch.maps}
	ok("…a player's: none", mv.guards.all().is_empty() and not mv.guards.press(px.call("b1") + Vector2(25, 0)))
	net.make_dm(net.device_id())
	net.set_house("use", "off")
	ok("Use house rules off: everyone watches all around", net.house_rule("look") == "off" and mv.guards.all().is_empty())
	net.role = ""
	ok("all of them ran", ran + 1 == ALL_OF_THEM, ran + 1)
	print("guard_look: %d failed" % failed)
	quit(1 if failed else 0)
