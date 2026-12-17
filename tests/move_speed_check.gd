# Speed outside a fight (core/table_net.gd pace, ui/walk_bar.gd; the user as a DM, 2026-12-13: "a
# simple slide toggle, free / speed, and it works on either move even if turns is or is not enforced.
# the DM would set it, like turns, and the players would have to use it"). The DM's Moves: Free |
# Speed. On Speed, outside a fight a player moves up to their speed: the blue squares, a drop past
# them goes back, Reset puts them where the move started with the feet back. With Turns, a whole
# speed each time the move comes to them; without, everyone at once, again once all are Done (or the
# DM's Next). The DM is never counted; a player in a fight goes by the fight's turns.
# godot --headless --path . -s res://tests/move_speed_check.gd -- OUT_DIR
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const WalkBar := preload("res://ui/walk_bar.gd")
const Themes := preload("res://ui/themes.gd")
const MP := preload("res://core/map_photo.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _last(out: Array) -> Dictionary:
	var b := PackedByteArray()
	for x in out:
		b.append_array(x)
	var lines := b.get_string_from_utf8().strip_edges().split("\n")
	var j = JSON.parse_string(lines[-1]) if lines.size() else null
	return j if j is Dictionary else {}

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _said(n: Node, text: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l): return text in str(l.text))

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var img := Image.create(400, 240, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.36, 0.3))
	var map_path := out.path_join("speed-map.png")
	img.save_png(map_path)
	# The host is Bram's player (as at the user's table); the DM is on a phone.
	var rec := {"map": map_path, "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5},
		"tokens": [{"id": "me", "name": "Bram", "me": true, "color": "#4fb36b", "c": 2, "r": 2}, {"id": "w", "name": "Wolf", "art": "wolf", "c": 15, "r": 8}]}
	var ch := {"name": "Bram", "identity": {"name": "Bram"}, "maps": [rec]}
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = ch
	net.role = "host"
	net.shared_file = MP.map_file(rec)
	var me: String = net.device_id()
	net.dm = "devD"
	net.peers = {1: _peer("devD", "The DM"), 2: _peer("devE", "Eri"), 3: _peer("devJ", "Jenna")}
	var kit := {"walk": 30}

	# ---- the switch ----
	ok("off: moves aren't counted", not net.pace_counts() and net.free_left(kit) == -1)
	net._walk_apply("devE", "speed_on", "")
	ok("a player can't switch Speed on", not net.pace_on())
	net._walk_apply("devD", "speed_on", "")
	ok("the DM's Speed: on, a player's moves counted", net.pace_on() and net.pace_counts())
	ok("the phones hear it with the players list", _last(net.peers[2].out).get("pace", {}).get("on") == true, _last(net.peers[2].out))
	ok("your whole speed to start", net.free_left(kit) == 30)

	# ---- the map: the squares, the limit, Reset ----
	var t: Dictionary = Themes.get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	vp.add_child(mv)
	mv.size = Vector2(1200, 720)
	for i in 3:
		await process_frame
	ok("the map knows your feet", mv.my_feet_left() == 30, mv.my_feet_left())
	var tk: Dictionary = rec.tokens[0]
	mv._drop(tk, Vector2i(9, 2))  # 7 squares: 35 ft, past 30
	ok("a drop past your speed goes back", int(tk.c) == 2 and net.free_left(kit) == 30, [tk.c, net.free_left(kit)])
	mv._drop(tk, Vector2i(6, 2))  # 4 squares: 20 ft
	ok("within it: moved, 10 ft left", int(tk.c) == 6 and net.free_left(kit) == 10, [tk.c, net.free_left(kit)])
	mv._drop(tk, Vector2i(9, 2))  # 3 more: 15 ft, past 10
	ok("past what's left: back", int(tk.c) == 6 and net.free_left(kit) == 10)
	var r: Control = WalkBar.row(net, t, false, func(c: int, rr: int): mv.turn_reset_token(c, rr))
	root.add_child(r)
	ok("the bar (no Turns): Your speed, what's left, Reset and Done", _said(r, "Your speed") and _said(r, "10 of 30 ft left") and r.find_child("WalkReset", true, false) != null and _said(r, "Done"))
	tap(r.find_child("WalkReset", true, false))
	ok("Reset: back where the move started, the feet back", int(tk.c) == 2 and int(tk.r) == 2 and net.free_left(kit) == 30, [tk.c, tk.r, net.free_left(kit)])
	r.free()

	# ---- no Turns: everyone at once; all Done, everyone's speed again ----
	mv._drop(tk, Vector2i(4, 2))
	net._walk_apply(me, "pace_done", "")
	ok("Done: no more moves this round, and it says why", net.free_left(kit) == 0 and net.act_block("move") == "You're done moving: the others are still going.", net.act_block("move"))
	ok("…and no Reset after Done", net.free_reset().is_empty())
	net._walk_apply("devE", "pace_done", "")
	ok("Eri done too: still waiting for Jenna", net.free_left(kit) == 0 and net.pace.done.size() == 2)
	net._walk_apply("devJ", "pace_done", "")
	ok("all done: everyone's whole speed again", net.free_left(kit) == 30 and net.pace.done.is_empty() and net.act_block("move") == "")
	ok("…from where they stand now", net.my_free_move().get("from") == [4, 2], net.my_free_move())
	mv._drop(tk, Vector2i(6, 2))
	net._walk_apply("devE", "pace_next", "")
	ok("a player can't give everyone their speed again", net.free_left(kit) == 20)
	net._walk_apply("devD", "pace_next", "")
	ok("the DM's Next: everyone's speed again", net.free_left(kit) == 30)

	# ---- with Turns: a whole speed each time the move comes round ----
	net._walk_apply("devD", "on", "")
	ok("Turns on too: your move, your whole speed", net.walk_mover() == me and net.free_left(kit) == 30)
	mv._drop(tk, Vector2i(9, 2))
	ok("moved 15 ft: 15 left", net.free_left(kit) == 15)
	r = WalkBar.row(net, t, false, func(c: int, rr: int): mv.turn_reset_token(c, rr))
	root.add_child(r)
	ok("the bar (Turns): Your move with the feet, Reset, Done", _said(r, "Your move · 15 of 30 ft left") and r.find_child("WalkReset", true, false) != null)
	r.free()
	net._walk_apply(me, "done", "")
	net._walk_apply("devD", "give", me)
	ok("the move back to you: your whole speed again", net.free_left(kit) == 30)

	# ---- the review, 2026-12-14: the first move, the DM's drag, a fight in between ----
	net.free_turn = {}
	var c0 := int(tk.c)
	mv._drop(tk, Vector2i(c0 + 2, 2))  # the first step of this move: 10 ft
	ok("6. the first move: Reset's square is where it began", net.free_turn.get("from") == [c0, 2], net.free_turn)
	var dm_put := Vector2i(c0 + 4, 6)
	tk.c = dm_put.x  # the DM drags Bram
	tk.r = dm_put.y
	mv._drop(tk, Vector2i(dm_put.x + 1, dm_put.y))  # one more step: 5 ft
	r = WalkBar.row(net, t, false, func(c: int, rr: int): mv.turn_reset_token(c, rr))
	root.add_child(r)
	tap(r.find_child("WalkReset", true, false))
	r.free()
	ok("6. Reset after the DM's drag: where the DM put him, not before it", int(tk.c) == dm_put.x and int(tk.r) == dm_put.y, [tk.c, tk.r])
	mv._drop(tk, Vector2i(dm_put.x + 2, dm_put.y))
	net.fight = {"on": true, "id": "f0", "round": 1, "cur": "w", "list": [{"id": "w", "name": "Wolf", "dev": "", "init": 15, "tie": 12, "conds": []},
		{"id": "me", "name": "Bram", "dev": me, "init": 10, "tie": 10, "conds": []}]}
	net._fight_send()
	net.fight = {}
	net._fight_send()
	ok("6. a fight in between: a whole speed after it, from where he stands", net.free_left(kit) == 30 and net.my_free_move().get("from") == [int(tk.c), int(tk.r)], [net.free_left(kit), net.free_turn])
	net.frozen = true
	ok("4. frozen: Reset does nothing", net.free_reset().is_empty())
	net.frozen = false

	# ---- in a fight: the fight's turns, not this ----
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "w", "list": [{"id": "w", "name": "Wolf", "dev": "", "init": 15, "tie": 12, "conds": []},
		{"id": "me", "name": "Bram", "dev": me, "init": 10, "tie": 10, "conds": []}]}
	ok("in a fight: not counted here", not net.pace_counts())
	net.fight = {}
	net._walk_apply("devD", "off", "")
	net._walk_apply("devD", "speed_off", "")
	ok("Free: not counted, no bar", not net.pace_counts() and not WalkBar.shows(net))
	var mx := int(tk.c)
	var far := mx + 10 if mx + 10 < 20 else mx - 10  # ten squares, on the map (20 across; it keeps tokens on it)
	mv._drop(tk, Vector2i(far, 2))
	ok("Free: any distance", int(tk.c) == far, [mx, tk.c])

	# ---- the DM's switch on the map's bar (the host is the DM now) ----
	net.dm = me
	net.peers.erase(1)
	mv._rebuild_bar()
	await process_frame
	var sc: Control = mv.find_child("SpeedChip", true, false)
	var mvs: Control = mv.find_child("MovesChip", true, false)
	if sc == null and mvs != null:
		tap(mvs)  # on the DM's rail (ui/dm_rail.gd), Moves holds Turns and Free | Speed
		await process_frame
		sc = mv.find_child("SpeedChip", true, false)
	ok("the DM's bar (or the rail's Moves): Free | Speed", sc != null and _said(sc, "Free") and _said(sc, "Speed"))
	if sc != null:
		tap(sc)
	ok("a tap: Speed", net.pace_on())
	ok("the DM isn't counted", not net.pace_counts() and mv.my_feet_left() == -1)
	r = WalkBar.row(net, t)
	root.add_child(r)
	ok("the DM's bar: up to each one's speed, who's done, Next", _said(r, "Moves: up to each one's speed") and _said(r, "Done: 0 of 2") and _said(r, "Next"))
	r.free()

	# ---- a player's phone hears it ----
	net.role = "guest"
	net.peers = {}
	net._dm = "devD"
	net.dm = "devD"
	net._guest_message({"t": "players", "list": [{"name": "Bram", "id": "devB", "host": true}, {"name": "The DM", "id": "devD", "dm": true}, {"name": "Eri", "id": me}],
		"dm": "devD", "house": {}, "frozen": false, "walk": {}, "pace": {"on": true, "n": 40, "done": []}})
	ok("a phone: Speed heard, its moves counted", net.pace_on() and net.pace_counts() and net.free_left(kit) == 30)
	net._guest_message({"t": "players", "list": [{"name": "Bram", "id": "devB", "host": true}, {"name": "The DM", "id": "devD", "dm": true}, {"name": "Eri", "id": me}],
		"dm": "devD", "house": {}, "frozen": false, "walk": {}, "pace": {"on": true, "n": 40, "done": [me]}})
	ok("a phone: its Done heard", net.pace_done_here() and net.free_left(kit) == 0)
	net._guest_message({"t": "players", "list": [], "dm": "devD", "house": {}, "frozen": false})
	ok("a phone: Free heard", not net.pace_on() and not net.pace_counts())
	net.role = ""
	mv.free()
	net.free()
	print("move_speed_check: %d failed" % failed)
	quit(1 if failed else 0)
