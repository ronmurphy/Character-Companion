# Everyone sees only what's in front of them (the house rule "look": core/look.gd; the user, 2026-12-28: "if the table
# rule is on, all players and enemies have the 120 vision"): the creatures it leaves alone and the DM's word on one, a
# player's own map by day and in the dark, turning by a walk, the arrow or the table's message, Explore's fog, their own
# copy of the night, the 3D map, and all of it over in a fight or with the rule off.
# CC_TABLE_CFG=OUT/t.cfg godot --headless --path . -s res://tests/look_everyone_check.gd -- OUT_DIR
extends SceneTree

const Look := preload("res://core/look.gd")
const Walls := preload("res://core/walls.gd")
const Net := preload("res://core/table_net.gd")
const MapView := preload("res://ui/map_view.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const MapMenu := preload("res://ui/map_menu.gd")
const SeenWalls := preload("res://core/seen_walls.gd")
const TokenCopy := preload("res://core/token_copy.gd")
const Themes := preload("res://ui/themes.gd")

const Hide := preload("res://core/hide.gd")

const ALL_OF_THEM := 64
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

func _initialize() -> void:
	_run.call_deferred()

func _all_round() -> void:
	var of := func(art: String, ed: String, more := {}) -> bool: return Look.all_round({"art": art, "ed": ed}.merged(more))
	eq("many heads or no eyes: they see all round, both years", ["2014", "2024"].map(func(ed): return ["hydra", "ettin", "gray-ooze", "death-dog", "grimlock"].map(func(m): return of.call(m, ed))), [[true, true, true, true, true], [true, true, true, true, true]])
	eq("a goblin and a bandit don't, nor a token with no stat block", [of.call("goblin", "2014"), of.call("bandit", "2024"), Look.all_round({"name": "Statue"})], [false, false, false])
	eq("the DM's word comes first, either way", [of.call("goblin", "2014", {"round": true}), of.call("hydra", "2014", {"round": false})], [true, false])
	var lost := []
	for k in 36:
		var way := Look.dir(k * 10.0)
		if Look.ahead(Vector2(3, 3), 0, Vector2(3, 3) + way * 5.0) != (absf(angle_difference(way.angle(), 0.0)) <= PI / 3.0 + 0.001):
			lost.append(k * 10)
	ok("in front: 60° to either side", lost.is_empty() and Look.ahead(Vector2.ZERO, -1, Vector2(-5, 0)), lost)
	# How one that sees all round is drawn: all of what it sees, once.
	var wall := [Walls.make(Vector2(8, 0), Vector2(8, 20))]
	var eye := Walls.eye(wall, Vector2(5.5, 10.5))
	var all := Walls.sight_poly(wall, eye, 30.0)
	var got := Look.seen(all, Vector2(5.5, 10.5), {}, 5.0, false, [], eye)
	var hits := func(p: Vector2) -> int: return range(0, got.idx.size(), 3).filter(func(i): return Geometry2D.point_is_inside_triangle(p, got.pts[got.idx[i]], got.pts[got.idx[i + 1]], got.pts[got.idx[i + 2]])).size()
	eq("…each side of it, not past the wall", [Vector2(2.3, 10.1), Vector2(7.2, 9.3), Vector2(5.1, 3.2), Vector2(5.2, 17.3), Vector2(9.4, 10.2)].map(hits), [1, 1, 1, 1, 0])

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	load("res://ui/map_view_3d.gd").CFG_PATH = out.path_join("view.cfg")
	MapMenu.hint_file = out.path_join("menu.cfg")
	create_timer(60.0).timeout.connect(func():
		print("FAIL timed out")
		quit(2))
	_all_round()

	# A daylight map, 20 x 12, a wall down the middle with a door in it. Eri in the left half looks right.
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.45, 0.4))
	img.save_png(out.path_join("table-look.png"))
	var rec := {"map": out.path_join("table-look.png"), "table": true, "grid": {"across": 20, "down": 12, "x": 0.0, "y": 0.0, "w": 0.05, "h": 1.0 / 12.0},
		"walls": [Walls.make(Vector2(12, 0), Vector2(12, 5)), Walls.make(Vector2(12, 5), Vector2(12, 6), "door"), Walls.make(Vector2(12, 6), Vector2(12, 12))],
		"tokens": [{"id": "e", "name": "Eri", "me": true, "c": 6, "r": 5, "color": "#c86fd6", "facing": 0},
			{"id": "h", "name": "Holt", "owner": "d2", "c": 2, "r": 5, "color": "#5890e0"},
			{"id": "front", "name": "Grik (Goblin)", "art": "goblin", "c": 10, "r": 5, "hp": 7, "hp_max": 7},
			{"id": "back", "name": "Snag (Goblin)", "art": "goblin", "c": 1, "r": 8, "hp": 7, "hp_max": 7},
			{"id": "past", "name": "Moll (Goblin)", "art": "goblin", "c": 15, "r": 5, "hp": 7, "hp_max": 7}]}
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"id": "eri", "identity": {"name": "Eri"}, "state": {}, "maps": [rec]}
	net.shared_file = "table-look.png"
	net.role = "host"
	for x in [[1, "d9", "The DM's PC"], [2, "d2", "Holt"]]:
		net.peers[x[0]] = {"tcp": null, "state": "in", "device": x[1], "name": x[2], "char": x[2], "out": []}
	net.make_dm(net.device_id())
	net.set_house("look", "off")
	net.dm = "d9"
	var mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	mv.size = Vector2(1000, 640)
	await frames(4)
	var by := func(id: String) -> Dictionary: return mv._tokens()[mv._token_index(id)]
	var settle := func():
		mv._fog_update(mv._tokens())
		await frames(2)
	var hidden := func() -> Array: return ["e", "h", "front", "back", "past"].filter(func(id): return mv._fog_hides(mv._token_index(id)))
	var ids := func() -> Array:
		var a: Array = MapShade.hidden_ids(rec, false).keys()
		a.sort()
		return a

	# ---- off ----
	await settle.call()
	ok("(this screen is a player's)", not mv._dm_here() and mv._my_token() == 0)
	eq("off: by day they see everyone, and have no arrow", [hidden.call(), ids.call(), mv.guards.my_way(), mv.guards.arrows([]).size()], [[], [], -1, 0])

	# ---- on, by day ----
	net.house["look"] = "on"
	await settle.call()
	eq("on: the goblin behind them and the one past the wall don't show, a friend behind them does", hidden.call(), ["back", "past"])
	eq("…nor in a list with no map on the screen", ids.call(), ["back", "past"])
	var sh = mv._shade
	ok("the map behind them stays, in grey: known, not seen", sh.visible and sh.knows(Vector2(2.5, 8.5)) and not sh.sees(Vector2(2.5, 8.5)) and sh.sees(Vector2(10.5, 5.5)))
	eq("…furniture there too, and past the wall", [sh._look_at(Vector2(10.5, 5.5)), sh._look_at(Vector2(2.5, 8.5)), sh._look_at(Vector2(15.5, 5.5))], [0, 3, 3])
	var mat: ShaderMaterial = sh._light.material
	eq("…drawn so", [mat.get_shader_parameter("has_look"), mat.get_shader_parameter("look"), mat.get_shader_parameter("eye"), mat.get_shader_parameter("by_day")], [1.0, Vector2(1, 0), Vector2(6.5, 5.5), 1.0])
	eq("their own arrow, and only theirs, in their colour", mv.guards.arrows(mv.guards.all()).map(func(g): return [mv._tokens()[g.i].id, g.deg, g.col]), [["e", 0, Color("#c86fd6")]])

	# ---- turning ----
	var arrow: Vector2 = mv.guards._arrow_at(mv.guards.held()[0])
	mv._down(arrow)
	ok("a press on it takes hold of it, not of the token", mv.guards.turning() and mv._drag_token == -1)
	mv._move(mv._sq_px(Vector2(1.5, 5.5)), Vector2(-60, 0))
	await settle.call()
	ok("…as it turns, so does what they see; nothing's sent yet", mv.guards.my_way() == 180 and hidden.call() == ["front", "past"] and by.call("e").facing == 0, [mv.guards.my_way(), hidden.call()])
	ok("…and no picture is made again for it", mv._shade.remade.is_empty(), mv._shade.remade)
	mv._up(mv._sq_px(Vector2(1.5, 5.5)))
	eq("let go: they look left, and haven't moved", [by.call("e").facing, by.call("e").c, by.call("e").r], [180, 6, 5])
	mv.guards.walked(by.call("e"), Vector2(2.5, 5.5))
	eq("a walk to the right turns them that way", by.call("e").facing, 0)
	net._send_tokens()
	net._host_message(2, {"t": "move", "file": net.shared_file, "c": 2, "r": 2})
	eq("another player's walk turns theirs, on the host", by.call("h").get("facing"), 270)
	net._host_message(2, {"t": "face", "file": net.shared_file, "deg": 405})
	eq("…and so does their arrow", [by.call("h").facing, by.call("e").facing], [45, 0])
	net._host_message(2, {"t": "face", "file": "another.png", "deg": 90})
	eq("…not on a map that isn't the table's", by.call("h").facing, 45)

	# ---- the door they stand at and face, under their arrow ----
	var cards := func() -> int: return mv.find_children("DoorCard", "", true, false).filter(func(x): return not x.is_queued_for_deletion()).size()
	var shut_cards := func():
		for x in mv.find_children("DoorCard", "", true, false):
			x.queue_free()
		mv._close_pop()
		await frames(2)
	var stand := func(c: int, way: int):  # (the host turns whoever has moved since it last sent them round)
		by.call("e").merge({"c": c, "r": 5}, true)
		net._send_tokens()
		by.call("e")["facing"] = way
	stand.call(11, 0)
	await settle.call()
	var over: Vector2 = mv.guards._arrow_at(mv.guards.held()[0])
	mv._down(over)
	var took: bool = mv.guards.turning()
	mv._up(over)
	await frames(2)
	ok("a tap on it opens the door's card, and turns nobody", took and cards.call() == 1 and by.call("e").facing == 0 and not mv.guards.turning(), [took, cards.call(), by.call("e").facing])
	await shut_cards.call()
	over = mv.guards._arrow_at(mv.guards.held()[0])
	mv._down(over)
	mv._move(mv._sq_px(Vector2(11.5, 9.5)), Vector2(0, 60))
	mv._up(mv._sq_px(Vector2(11.5, 9.5)))
	eq("…a drag from there still turns them", [by.call("e").facing, cards.call()], [90, 0])
	var free_: Vector2 = mv.guards._arrow_at(mv.guards.held()[0])
	mv._down(free_)
	mv._up(free_)
	eq("…and a tap with no door there: an eighth of the way round", [by.call("e").facing, cards.call()], [135, 0])
	stand.call(6, 0)

	# ---- what a player called up ----
	rec.tokens.append({"id": "st", "name": "Steed", "of": net.my_id(), "steed": true, "art": "warhorse", "size": "Large", "c": 6, "r": 5, "hp": 9, "hp_max": 9})
	rec.tokens.append({"id": "sw", "name": "Spiritual Weapon", "of": "d2", "c": 3, "r": 5})
	var gone := []
	for way in range(0, 360, 45):
		by.call("e")["facing"] = way
		await settle.call()
		for id in ["st", "sw"]:
			if mv._fog_hides(mv._token_index(id)):
				gone.append([id, way])
	eq("the steed they ride and a friend's Spiritual Weapon show whichever way they look", gone, [])
	by.call("sw")["hide"] = true
	await settle.call()
	ok("…unless the DM hides it", mv._fog_hides(mv._token_index("sw")))
	rec.tokens.resize(5)
	by.call("e")["facing"] = 0
	await settle.call()

	# ---- who sees them hide ----
	by.call("front")["facing"] = 180
	var saw: Array = Hide.seen_by(self)
	by.call("front")["facing"] = 0
	eq("Hide: a goblin looking at them sees them, one looking away doesn't", [saw, Hide.seen_by(self)], [["Grik (Goblin)"], []])
	by.call("front").erase("facing")

	# ---- any part of one, and a map that isn't the table's ----
	by.call("back").merge({"c": 5, "r": 2}, true)
	await settle.call()
	ok("behind their shoulder: it doesn't show", not Look.ahead(Vector2(6.5, 5.5), 0, Vector2(5.5, 2.5)) and mv._fog_hides(mv._token_index("back")))
	by.call("back").merge({"c": 7, "r": 3}, true)
	by.call("e")["facing"] = 0
	await settle.call()
	ok("…only its edge in front of them, its middle just out of the 120°: it does", not Look.ahead(Vector2(6.5, 5.5), 0, Vector2(7.5, 3.5)) and not mv._fog_hides(mv._token_index("back")), hidden.call())
	by.call("back").merge({"c": 1, "r": 8}, true)
	eq("a map of their own: all round", Look.mine(rec.merged({"map": "/x/mine.png"}, true), by.call("e")), -1)

	# ---- the dark ----
	rec["light"] = "dark"
	rec["lights"] = [{"at": [3.0, 8.0], "k": "torch"}]
	await settle.call()
	ok("in the dark: the torch-lit goblin behind them doesn't show, its floor stays in grey", "back" in hidden.call() and mv._shade.knows(Vector2(2.5, 8.5)) and mv._shade._look_at(Vector2(2.5, 8.5)) == 3, hidden.call())
	ok("…past the wall it's black, as before", not mv._shade.knows(Vector2(15.5, 5.5)) and mv._shade._look_at(Vector2(15.5, 5.5)) == 4)
	net.face_me(180)
	await settle.call()
	ok("turned round: there it is", not "back" in hidden.call() and not "back" in ids.call(), [hidden.call(), ids.call()])
	net.face_me(0)
	rec.erase("light")
	rec.erase("lights")

	# ---- the 3D map ----
	mv.set_view_mode("orbit")
	await frames(6)
	var v3 = mv._view3d
	ok("3D: their arrow on the floor, and no red", v3._guards_root.get_child_count() == 1, v3._guards_root.get_child_count())
	var a3: Vector2 = v3._guard_arrow(mv.guards.held()[0])
	ok("…it takes a press", v3._press_guard(v3.world_to_screen(Vector3(a3.x, 0.05, a3.y))))
	mv.guards.drag(Vector2(6.5, 1.5))
	mv.guards.let_go(true)
	await frames(3)
	var yaw: float = v3._figure_yaw(mv._token_index("e"), by.call("e"), Look.mid(by.call("e")), mv._tokens(), false)
	ok("…turns them, and their figure looks that way", by.call("e").facing == 270 and absf(angle_difference(yaw, PI)) < 0.01, [by.call("e").facing, yaw])
	ok("…the floor has the same look", v3._light_mat.get_shader_parameter("has_look") == 1.0 and v3._light_mat.get_shader_parameter("look").is_equal_approx(Vector2(0, -1)))
	# The door under their arrow, in 3D.
	stand.call(11, 0)
	mv.set_view_mode("iso")
	await settle.call()
	a3 = v3._guard_arrow(mv.guards.held()[0])
	var on3 := Vector2.INF
	for k in 24:  # (from a side where the arrow lies over the door, and no token does)
		v3.cam_yaw = deg_to_rad(k * 15.0)
		v3._apply_camera()
		await frames(2)
		on3 = v3.world_to_screen(Vector3(a3.x, 0.05, a3.y))
		if v3.pick_door_at(on3) >= 0 and v3.pick_token_at(on3) < 0:
			break
	if v3.pick_door_at(on3) < 0 or v3.pick_token_at(on3) >= 0:
		ok("(the arrow lies over the door in 3D)", false, [v3.pick_door_at(on3), v3.pick_token_at(on3)])
	else:
		v3._pointer_down(on3)
		took = mv.guards.turning()
		v3._pointer_up(on3)
		await frames(2)
		ok("3D: a tap on the door they face opens its card, and turns nobody", took and cards.call() == 1 and by.call("e").facing == 0, [took, cards.call(), by.call("e").facing])
	await shut_cards.call()

	# First person: they look the way the camera does.
	var rest := func():
		await create_timer(0.3).timeout
		await frames(3)
	stand.call(6, 180)
	mv.set_view_mode("fps")
	await rest.call()
	ok("first person opens the way they look, and doesn't turn them", v3._fps_deg() == 180 and by.call("e").facing == 180, [v3._fps_deg(), by.call("e").facing])
	ok("…with no arrow before the camera", v3._guards_root.get_children().filter(func(x): return not x.is_queued_for_deletion()).is_empty())
	ok("…the goblin behind the camera doesn't show", mv._fog_hides(mv._token_index("front")))
	for k in 8:
		v3._orbit_drag(Vector2(-deg_to_rad(20.0) / 0.0055, 0))
	await frames(4)
	ok("they look round: it shows as it comes into view, before the camera rests", not mv._fog_hides(mv._token_index("front")) and by.call("e").facing == 180, [v3._fps_deg(), mv.guards.my_way(), by.call("e").facing])
	ok("…and a tap meanwhile is no tap on an arrow", not mv.guards.turning())
	await rest.call()
	ok("…it rests: that's the way they look, for everyone", by.call("e").facing == v3._fps_deg() and absf(absf(angle_difference(deg_to_rad(v3._fps_deg()), 0.0)) - deg_to_rad(20.0)) < 0.05, [v3._fps_deg(), by.call("e").facing])
	v3.fps_yaw = PI / 2.0
	v3.rotate_by(0.0)
	await rest.call()
	v3._fps_step(-1)
	await rest.call()
	eq("a step back: they still look ahead", [by.call("e").c, by.call("e").facing], [5, 0])
	var said := []
	net.map_changed.connect(func(): said.append(1))
	await rest.call()
	eq("…at rest nothing more is sent", said, [])
	v3.rotate_by(45.0)
	mv.set_view_mode("2d")
	await rest.call()
	eq("another view before it rests: turned all the same", [by.call("e").facing, mv.guards._turn], [v3._fps_deg(), {}])
	stand.call(6, 0)
	await settle.call()

	# ---- a phone held upright ----
	var still = load("res://ui/map_still.gd").make(net, net.ch, Themes.get_theme("obsidian"))
	root.add_child(still)
	still.size = Vector2(400, 600)
	await frames(3)
	eq("upright: the same don't show", still.toks.map(func(tk): return str(tk.id)), ["e", "h", "front"])
	still.last_tap = still.my_arrow().get("at", Vector2.INF)
	ok("…their arrow's there, just past their token, and a tap finds it", still.on_arrow() and still.token_at(still.last_tap + Vector2(4, 0)).is_empty(), still.my_arrow())
	still.queue_free()

	# ---- Explore ----
	rec.merge({"fog": true, "explore": true, "rooms": []}, true)
	rec.erase("seen")
	by.call("h").merge({"c": 15, "r": 9}, true)  # (past the wall)
	net._send_tokens()
	var lifted := func(p: Vector2) -> bool:
		var c := Walls.seen_cells(rec)
		return not c.is_empty() and c.b[int((p.y - c.r0) * Walls.SEEN_K) * int(c.w) + int((p.x - c.c0) * Walls.SEEN_K)] != 0
	eq("Explore: lifted in front of them and where they stand, not behind", [Vector2(10.2, 5.2), Vector2(6.2, 5.7), Vector2(2.2, 5.2)].map(lifted), [true, true, false])
	net.face_me(180)
	eq("…they turn round: there too", [Vector2(10.2, 5.2), Vector2(2.2, 5.2)].map(lifted), [true, true])
	rec.erase("seen")
	net.face_me(0)
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "e", "list": [{"id": "e", "name": "Eri", "dev": net.my_id(), "init": 9}]}
	net._lift_round()
	ok("a fight begins: all round them is lifted", lifted.call(Vector2(2.2, 5.2)))
	await settle.call()
	ok("…they see all round, and have no arrow", not "back" in hidden.call() and mv.guards.my_way() == -1 and mv.guards.arrows([]).is_empty(), hidden.call())
	mv.guards.walked(by.call("e"), Vector2(6.5, 1.5))
	eq("…a walk turns them all the same, for when it's over", by.call("e").facing, 90)
	net.fight = {}
	rec.erase("seen")
	net.face_me(0)
	var before: bool = lifted.call(Vector2(2.2, 5.2))
	net._house_put("look", "off")
	eq("the rule goes off: what's behind them is lifted at once", [before, lifted.call(Vector2(2.2, 5.2))], [false, true])
	net._house_put("look", "on")
	for k in ["fog", "explore", "rooms", "seen"]:
		rec.erase(k)

	# ---- their own copy of the night ----
	var sides := func(way: int) -> Array:
		var box := [Walls.make(Vector2(2, 2), Vector2(2, 9)), Walls.make(Vector2(11, 2), Vector2(11, 9))]
		var s = SeenWalls.new()
		s.look({"map": "x.png", "grid": rec.grid, "walls": box, "tokens": []}, {"id": "e", "me": true, "c": 6, "r": 5}, 0, way)
		s.step()
		return [2.0, 11.0].map(func(x): return s.out().walls.any(func(w): return absf(Walls.a_of(w).x - x) < 0.01))
	eq("their copy keeps the wall they looked at; all round, both", [sides.call(0), sides.call(180), sides.call(-1)], [[false, true], [true, false], [true, true]])

	# ---- the DM ----
	by.call("h").merge({"c": 2, "r": 5, "facing": 90}, true)
	by.call("e")["owner"] = "d1"
	net.peers[3] = {"tcp": null, "state": "in", "device": "d1", "name": "Eri", "char": "Eri", "out": []}
	by.call("e").erase("me")
	net.make_dm(net.device_id())
	net.house["look"] = "on"
	mv.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": mv.ch.maps}
	await settle.call()
	var arrows: Array = mv.guards.arrows(mv.guards.all())
	eq("the DM sees which way each player looks too", arrows.map(func(g): return mv._tokens()[g.i].id), ["front", "back", "past", "e", "h"])
	eq("…and turns only the enemies", mv.guards.held().map(func(g): return mv._tokens()[g.i].id), ["front", "back", "past"])
	MapMenu.open(mv, mv._token_pos(mv._token_index("back"), by.call("back"), {}))
	await frames(2)
	var row = mv.find_child("Menu_Round", true, false)
	ok("an enemy's hold menu: Sees all round", row != null)
	MapMenu.sees_round(mv, by.call("back"), true)
	var g: Dictionary = mv.guards.all().filter(func(x): return mv._tokens()[x.i].id == "back")[0]
	ok("…it does: all round it is red, it has no arrow, and Eri far behind it is seen", g.deg == -1 and Geometry2D.is_point_in_polygon(Vector2(1.6, 2.5), g.poly) and Geometry2D.is_point_in_polygon(Vector2(9.5, 10.5), g.poly) and mv.guards.held().size() == 2 and ["back", "e"] in mv.guards.pairs(), g.deg)
	net._dm_tokens([{"id": "front", "c": 10, "r": 5, "round": true}], [])
	eq("a DM at someone else's table: the host keeps it", by.call("front").get("round"), true)
	ok("a copy has it too", "round" in TokenCopy.KEEP)
	net.set_house("look", "off")
	ok("the rule off: nobody has an arrow", mv.guards.arrows(mv.guards.all()).is_empty())
	net.role = ""
	ok("all of them ran", ran + 1 == ALL_OF_THEM, ran + 1)
	print("look_everyone: %d failed" % failed)
	quit(1 if failed else 0)
