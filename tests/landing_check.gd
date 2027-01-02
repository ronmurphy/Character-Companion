# A teleport that needs sight goes only where you see (core/landing.gd; game night, 2027-01-01, the user: "ok so I misty
# stepped around a corner down the hallway. so misty step needs to evaluate line of sight"). Both years: "up to 30 feet to
# an unoccupied space (that) you can see". The squares (corner, wall, door, window, dark, fog, a Fog Cloud, Blinded), the
# drop on the flat map, the 3D map's squares, the tap on a phone held upright, the DM's monster (told, never stopped), and
# Dimension Door, which needs no sight.
# godot --headless --path . -s res://tests/landing_check.gd -- OUT_DIR
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const Landing := preload("res://core/landing.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func wall(a: Array, b: Array, k := "wall", more := {}) -> Dictionary:
	return {"a": a, "b": b, "k": k}.merged(more)

# A hallway along row 5 that turns down column 10 at its end.
func hall() -> Array:
	return [wall([0, 5], [11, 5]), wall([0, 6], [10, 6]), wall([10, 6], [10, 15]), wall([11, 5], [11, 15])]

func rec_of(walls: Array, more := {}) -> Dictionary:
	return {"grid": {"across": 20, "down": 20, "x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "feet": 5}, "walls": walls, "tokens": []}.merged(more, true)

func _initialize() -> void:
	_run.call_deferred()

func _squares() -> void:
	var tk := {"id": "p1", "name": "Eri", "me": true, "c": 6, "r": 5}
	var eyes := {"dark": 0, "only": 0}
	var on := func(walls: Array, more := {}, e := eyes, how := {"dark": true}) -> Dictionary:
		return Landing.squares(rec_of(walls, more), [tk], tk, 30, e, how)
	var got: Dictionary = on.call([])
	ok("open ground: every square within 30 ft, not her own", got.size() == 13 * 12 - 1 and got.has(Vector2i(12, 11)) and not got.has(Vector2i(13, 5)) and not got.has(Vector2i(6, 5)), got.size())
	got = on.call(hall())
	ok("the hallway: along it, yes", got.has(Vector2i(10, 5)) and got.has(Vector2i(0, 5)), got.keys())
	ok("…round its corner, no (the user's own)", range(6, 12).all(func(y): return not got.has(Vector2i(10, y))), got.keys())
	ok("…nor through its walls", got.keys().all(func(q): return q.y == 5), got.keys())
	var cross := func(k: String, more := {}) -> bool:
		return on.call([wall([9, 0], [9, 20], k, more)]).has(Vector2i(10, 5))
	ok("a wall and a shut door stop it; an open door, a window and a grate don't", [cross.call("wall"), cross.call("door"), cross.call("door", {"open": true}), cross.call("window"), cross.call("door", {"tex": "grate"})] == [false, false, true, true, true],
		[cross.call("wall"), cross.call("door"), cross.call("door", {"open": true}), cross.call("window"), cross.call("door", {"tex": "grate"})])
	got = on.call([], {"light": "dark"})
	ok("in the dark without darkvision: nowhere", got.is_empty(), got.keys())
	got = on.call([], {"light": "dark"}, {"dark": 60, "only": 0})
	ok("…with darkvision: all 30 ft", got.size() == 155, got.size())
	got = on.call([], {"light": "dark"}, {"dark": 10, "only": 0})
	ok("…no farther than it reaches", got.has(Vector2i(8, 5)) and not got.has(Vector2i(9, 5)), got.keys())
	got = on.call([], {"light": "dark", "lights": [{"at": [10.5, 5.5], "k": "candle"}]})
	ok("…a candle down the hall: round it, yes, beside her, no", got.has(Vector2i(10, 5)) and not got.has(Vector2i(5, 5)), got.keys())
	ok("…the DM's light switched off for the table: the dark doesn't count", on.call([], {"light": "dark"}, eyes, {}).size() == 155)
	var lamps := range(200).map(func(i): return {"at": [120.5 + i, 5.5], "k": "torch"})
	got = on.call([], {"light": "dark", "lights": [{"at": [10.5, 5.5], "k": "candle"}] + lamps})
	ok("…200 torches far off change nothing", got.has(Vector2i(10, 5)) and not got.has(Vector2i(5, 5)), got.keys())
	var fogged := {"fog": true, "rooms": [{"id": "r1", "pts": [[8, 0], [20, 0], [20, 20], [8, 20]], "shown": false}]}
	got = on.call([], fogged)
	ok("a room the DM hasn't shown: not there", got.has(Vector2i(7, 5)) and not got.has(Vector2i(9, 5)), got.keys())
	ok("…nothing to the DM's monster", on.call([], fogged, eyes, {"dm": true}).has(Vector2i(9, 5)))
	var cloud := {"veils": [{"id": "v1", "k": "fog", "ft": 10, "at": [10.0, 5.0], "by": "", "who": "Orc"}]}
	got = on.call([], cloud)
	ok("a Fog Cloud: not into it, nor past it", not got.has(Vector2i(10, 5)) and not got.has(Vector2i(12, 5)) and got.has(Vector2i(6, 9)), got.keys())
	ok("Blinded: nowhere, but for blindsight's 10 ft", on.call([], {}, eyes, {"blind": true}).is_empty() and on.call([], {}, {"dark": 10, "only": 0, "blindsight": 10}, {"blind": true}).size() == 24)
	var ogre := {"id": "g1", "name": "Ogre", "art": "ogre", "c": 2, "r": 2}
	got = Landing.squares(rec_of([wall([6, 0], [6, 20])]), [ogre], ogre, 30, {}, {"dm": true})
	ok("a Large one: its whole space seen", got.has(Vector2i(4, 4)) and not got.has(Vector2i(5, 4)) and not got.has(Vector2i(6, 4)), got.keys())

func _maps() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var pic := out.path_join("floor.png")
	Image.create(640, 640, false, Image.FORMAT_RGB8).save_png(pic)
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var toks := [{"id": "p1", "name": "Eri", "me": true, "c": 6, "r": 5}, {"id": "g1", "name": "Mage", "art": "archmage", "c": 2, "r": 5, "hp": 99, "hp_max": 99}]
	var rec := rec_of(hall(), {"map": pic, "table": true, "tokens": toks})
	net.ch = {"id": "eri", "identity": {"name": "Eri"}, "state": {}, "maps": [rec]}
	net.shared_file = pic.get_file()
	net.role = "host"
	net.dm = "d9"
	rec = net.host_rec()
	var t: Dictionary = Themes.get_theme("obsidian")
	var me: Dictionary = net.table_tokens()[0]
	var mage: Dictionary = net.table_tokens()[1]
	var at := func(tk: Dictionary) -> Vector2i: return Vector2i(int(tk.c), int(tk.r))
	net.start_jump("Dimension Door", 500)
	ok("Dimension Door waits without sight, Misty Step with it", net.jump_now().sight == false)
	net.start_jump("Misty Step", 30)
	ok("…Misty Step", net.jump_now().sight == true)
	net.start_jump("Blink Away", 30, "in range, seen or not")
	ok("…a spell of your own, as the wizard was told", net.jump_now().sight == false)
	# The flat map.
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, t)
	root.add_child(mv)
	for i in 4:
		await process_frame
	net.start_jump("Misty Step", 30)
	mv._drop(me, Vector2i(10, 8))
	ok("dropped round the corner: she stays, and it still waits", at.call(me) == Vector2i(6, 5) and not net.jump.is_empty(), [at.call(me), net.jump])
	ok("…told why", mv.find_children("*", "Label", true, false).any(func(l): return str(l.text).contains("You can't see that square")), mv.find_children("*", "Label", true, false).map(func(l): return str(l.text)))
	ok("the 3D map lights the same squares", mv.landing(me, net.jump_now()).keys().all(func(q): return q.y == 5) and mv.landing(me, net.jump_now()).size() == 10, mv.landing(me, net.jump_now()).keys())
	var v3 = load("res://ui/map_view_3d.gd").new()
	v3.mv = mv
	root.add_child(v3)
	var lit: Dictionary = v3._compute_active_reach(rec, net.table_tokens()).get("inside", {})
	ok("…as it draws them", lit.has(Vector2i(10, 5)) and not lit.has(Vector2i(10, 8)) and not lit.has(Vector2i(6, 8)), lit.keys())
	v3.queue_free()
	# A way out of it: the note's button walks there instead, and with no square in sight her feet are still hers.
	rec["light"] = "dark"
	ok("in the dark: no square in sight", mv.landing(me, net.jump_now()).is_empty(), mv.landing(me, net.jump_now()).keys())
	mv._drop(me, Vector2i(5, 5))
	var walk: Array = mv._note_node.find_children("*", "Label", true, false).filter(func(l): return str(l.text) == "Walk there")
	ok("…the note has a way to walk there", at.call(me) == Vector2i(6, 5) and walk.size() == 1, mv._note_node.find_children("*", "Label", true, false).map(func(l): return str(l.text)))
	for l in walk:
		var n: Node = l
		while n != null and not (n is Control and n.gui_input.get_connections().size()):
			n = n.get_parent()
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = (n as Control).size / 2.0
			n.gui_input.emit(e)
	ok("…tapped: she walks, and the teleport is let go", at.call(me) == Vector2i(5, 5) and net.jump.is_empty(), [at.call(me), net.jump])
	rec.erase("light")
	me.c = 6
	net.start_jump("Misty Step", 30)
	mv._drop(me, Vector2i(10, 5))
	ok("down the hall: there, and it's used", at.call(me) == Vector2i(10, 5) and net.jump.is_empty(), [at.call(me), net.jump])
	me.c = 6
	net.start_jump("Dimension Door", 500)
	mv._drop(me, Vector2i(10, 8))
	ok("Dimension Door: round the corner it goes", at.call(me) == Vector2i(10, 8), at.call(me))
	me.c = 6
	me.r = 5
	ok("no square to go to: the label says so", mv.jump_words({"what": "Misty Step", "ft": 30, "sight": true}, "your token", false) == "Misty Step · no square in sight to go to")
	# A phone held upright.
	var up = load("res://ui/table_map.gd").new()
	up.t = t
	root.add_child(up)
	up._pic = load("res://ui/map_still.gd").new()
	up._pic.t = t
	up.add_child(up._pic)
	net.start_jump("Misty Step", 30)
	up._start(net, false)
	ok("the phone: the same squares lit", up._moving and up._reach.has(Vector2i(10, 5)) and up._reach.keys().all(func(q): return q.y == 5), up._reach.keys())
	up._on_tap(Vector2i(10, 8), {})
	ok("…a tap round the corner: told why, still waiting for a square", at.call(me) == Vector2i(6, 5) and up._moving and not net.jump.is_empty() and str(net.alert.text).contains("You can't see that square"), [at.call(me), up._moving, net.alert])
	up._on_tap(Vector2i(10, 5), {})
	ok("…a lit one: there", at.call(me) == Vector2i(10, 5) and net.jump.is_empty(), [at.call(me), net.jump])
	me.c = 6
	net.start_jump("Misty Step", 30)
	up._start(net, false)
	up._on_tap(Vector2i(10, 6), {})
	var first: bool = at.call(me) == Vector2i(6, 5) and not net.jump.is_empty() and str(net.alert.text).contains("Tap there again to walk")
	up._on_tap(Vector2i(10, 6), {})
	ok("…the same unseen square twice: she walks there, the teleport let go", first and at.call(me) == Vector2i(10, 6) and net.jump.is_empty(), [first, at.call(me), net.jump, net.alert])
	me.c = 6
	me.r = 5
	up.queue_free()
	# The DM's monster: told, never stopped.
	net.dm = net.device_id()
	mv.start_token_jump(mage, "Misty Step", 30)
	ok("the DM's: only the squares it sees are lit", mv.landing(mage, mv.token_jump_now()).keys().all(func(q): return q.y == 5) and mv.token_jump_now().sight, mv.landing(mage, mv.token_jump_now()).keys())
	mv._drop(mage, Vector2i(2, 9))
	ok("…dropped elsewhere: it goes, and the DM is told", at.call(mage) == Vector2i(2, 9) and mv.token_jump.is_empty() and mv.find_children("*", "Label", true, false).any(func(l): return str(l.text).contains("Mage can't see that square")), [at.call(mage), mv.token_jump])
	mv._note_node.free()
	mv.start_token_jump(mage, "Misty Step", 30)
	mv._drop(mage, Vector2i(3, 9))
	ok("…a square it sees: nothing said", at.call(mage) == Vector2i(3, 9) and not is_instance_valid(mv._note_node))
	mv.queue_free()

func _run() -> void:
	_squares()
	await _maps()
	await process_frame
	print("landing: %d failed" % failed)
	quit(1 if failed else 0)
