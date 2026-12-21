# Turns outside a fight (core/table_net.gd walk, ui/walk_bar.gd; the user as a DM, 2026-12-13:
# "players can always only move on their turn, even in free play"; their pick, a combo of A and C of
# mockups/shots/app/move-turns-options.jpg: "the players take turns, and the dm is allowed to move
# without needing to take their speed or movement in to account"). The DM's Turns: the players at the
# table move one at a time in the players' order; Done passes it on; the DM gives anyone the move and
# is never stopped; a player in a fight goes by the fight's turns; only moves wait.
# godot --headless --path . -s res://tests/walk_turns_check.gd -- OUT_DIR
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const WalkBar := preload("res://ui/walk_bar.gd")
const Themes := preload("res://ui/themes.gd")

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

# The last message queued for a peer.
func _last(out: Array) -> Dictionary:
	var b := PackedByteArray()
	for x in out:
		b.append_array(x)
	var lines := b.get_string_from_utf8().strip_edges().split("\n")
	var j = JSON.parse_string(lines[-1]) if lines.size() else null
	return j if j is Dictionary else {}

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _initialize() -> void:
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"name": "Bram", "maps": []}
	net.role = "host"
	var me: String = net.device_id()
	net.dm = "devD"
	net.peers = {1: _peer("devD", "The DM"), 2: _peer("devE", "Eri"), 3: _peer("devJ", "Jenna")}
	ok("the players taking turns: the host's player, Eri, Jenna (not the DM)", net.walk_order() == [me, "devE", "devJ"], net.walk_order())
	ok("off: everyone moves as before", net._may_walk("devE") and net.act_block("move") == "")
	net._walk_apply("devE", "on", "")
	ok("a player can't switch Turns on", not net.walk_on())
	net._walk_apply("devD", "on", "")
	ok("the DM's Turns: on, the first player's move", net.walk_on() and net.walk_mover() == me)
	var sent := _last(net.peers[2].out)
	ok("the players' phones hear it with the players list", sent.get("t") == "players" and sent.get("walk", {}).get("cur") == me, sent)
	ok("the one moving may; the others wait; the DM never does", net._may_walk(me) and not net._may_walk("devE") and net._may_walk("devD"))
	net._walk_apply("devE", "done", "")
	ok("Done from someone else: nothing", net.walk_mover() == me)
	net._walk_apply(me, "done", "")
	ok("Done: Eri's move", net.walk_mover() == "devE" and net._may_walk("devE") and not net._may_walk(me))
	ok("here: a move waits, and says whose", net.act_block("move") == "Not your move: Eri is up.", net.act_block("move"))
	ok("only moves wait: an attack, a spell, a bonus action don't", net.act_block("attack") == "" and net.act_block("cast") == "" and net.act_block("bonus") == "")
	net._walk_apply("devE", "give", me)
	ok("a player can't give the move", net.walk_mover() == "devE")
	net._walk_apply("devD", "give", "devJ")
	ok("the DM gives Jenna the move", net.walk_mover() == "devJ")
	net._walk_apply("devD", "done", "")
	ok("the DM's Next: round again to the first", net.walk_mover() == me)
	# A fight in one room with Jenna in it: she goes by the fight's turns, the others by Turns.
	net._walk_apply("devD", "give", "devJ")
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "w", "list": [{"id": "w", "name": "Wolf", "dev": "", "init": 15, "tie": 12, "conds": []},
		{"id": "j", "name": "Jenna", "dev": "devJ", "init": 10, "tie": 10, "conds": []}]}
	# The others wait for the fight's round to end (the user's pick B, 2026-12-21: tests/walk_rounds_check.gd).
	ok("Jenna in the fight: out of Turns; the others wait for the fight's round", net.walk_order() == [me, "devE"] and net.walk_mover() == "" and not net._may_walk(me) and not net._may_walk("devE"), [net.walk_order(), net.walk_mover()])
	ok("in the fight: Jenna waits for the fight's turn (the wolf's now)", not net._may_walk("devJ"))
	net.fight.cur = "j"
	ok("her turn in the fight: she moves", net._may_walk("devJ"))
	net.fight = {}
	# A player who leaves the table: the move goes on to the next.
	net._walk_apply("devD", "give", "devE")
	net.peers.erase(2)
	ok("Eri leaves the table: Jenna's move", net.walk_mover() == "devJ", net.walk_mover())
	net.peers[2] = _peer("devE", "Eri")
	# The bar: the one moving has Done; the DM's has Next and names to tap.
	var t: Dictionary = Themes.get_theme("obsidian")
	net._walk_apply("devD", "give", me)
	var r: Control = WalkBar.row(net, t)
	root.add_child(r)
	ok("your move: Your move, and Done", _said(r, "Your move") and r.find_child("WalkDone", true, false) != null and _said(r, "Done"))
	r.free()
	ok("the bar shows for a player taking turns", WalkBar.shows(net))
	net.dm = me  # the host is the DM now
	net._walk_apply(me, "give", "devE")
	r = WalkBar.row(net, t)
	root.add_child(r)
	ok("the DM's: Eri's move, Next", _said(r, "Eri's move") and _said(r, "Next"))
	var jc: Control = r.find_child("Walk_devJ", true, false)
	ok("the DM's: a name to tap", jc != null)
	if jc != null:
		tap(jc)
	ok("a tap on Jenna: her move", net.walk_mover() == "devJ")
	r.free()
	net._walk_apply(me, "off", "")
	ok("Turns off: everyone moves again", not net.walk_on() and net._may_walk("devE") and not WalkBar.shows(net))
	await _bar_check(net, me, t)
	# A player's phone hears it.
	net.role = "guest"
	net.peers = {}
	net._dm = "devD"
	net._guest_message({"t": "players", "list": [{"name": "Bram", "id": "devB", "host": true}, {"name": "The DM", "id": "devD", "dm": true}, {"name": "Eri", "id": me}],
		"dm": "devD", "house": {}, "frozen": false, "walk": {"on": true, "cur": "devB"}})
	ok("a phone: Turns heard, Bram's move", net.walk_on() and net.walk_mover() == "devB")
	ok("a phone: its own move waits, and says whose", net.act_block("move") == "Not your move: Bram is up.", net.act_block("move"))
	net._tcp = StreamPeerTCP.new()
	net._out = []
	net.walk_op("done")
	ok("a phone's Done goes to the host", _last(net._out).get("t") == "walk" and _last(net._out).get("op") == "done", _last(net._out))
	net._guest_message({"t": "players", "list": [], "dm": "devD", "house": {}, "frozen": false})
	ok("a phone: Turns off heard", not net.walk_on() and net.act_block("move") == "")
	net.role = ""
	net.free()
	print("walk_turns_check: %d failed" % failed)
	quit(1 if failed else 0)

# What WalkBar.put needs of the map.
class FakeMap extends Control:
	var t := {}
	var avoid := Rect2()
	func current() -> Dictionary:
		return {}
	func _table_map(_rec) -> bool:
		return true
	func free_span(_band := Vector2(-INF, INF)) -> Vector2:  # ui/map_view.gd's: no rail, no column here
		return Vector2(avoid.end.x, size.x) if avoid.size.x > 0 and avoid.position.x < size.x / 2.0 else Vector2(0, avoid.position.x if avoid.size.x > 0 else size.x)
	func turn_reset_token(_c: int, _r: int) -> void:
		pass

func _walk_bars(map: Control) -> Array:
	return map.get_children().filter(func(c): return c.has_meta("cc_walk") and not c.is_queued_for_deletion())

# The boxes in a bar: the one seen, and the next one while it's made.
func _boxes(bar: Node) -> Array:
	return bar.get_children().filter(func(c): return c is PanelContainer and not c.is_queued_for_deletion())

# The DM's bar on the map (the user, 2026-12-13: "i will briefly see a modal flash"): a new box was
# measured before it had its width, so it showed big over the map for a frame. Now a new box comes in
# out of sight and is seen the frame after; the one that's there stays, and is swapped for the new line
# only once that is ready; with nothing changed, put leaves it alone.
func _bar_check(net, me: String, t: Dictionary) -> void:
	await process_frame  # the tree is running: nodes are in it
	net._walk_apply(me, "on", "")
	var map := FakeMap.new()
	map.t = t
	map.size = Vector2(1200, 800)
	root.add_child(map)
	WalkBar.put(map)
	var bars: Array = _walk_bars(map)
	var first: Control = _boxes(bars[0])[0] if bars.size() == 1 and _boxes(bars[0]).size() == 1 else null
	ok("Turns on: one bar, its box not seen yet", first != null and first.modulate.a == 0.0, bars.size())
	for i in 3:
		await process_frame
	ok("a frame on: it's seen, at its own height, low on the map", first != null and first.modulate.a == 1.0 and first.size.y < 200 and first.position.y > 600, [first.modulate.a, first.size, first.position] if first != null else "none")
	WalkBar.put(map)
	await process_frame
	ok("put again, nothing changed: the same bar and box, no new one", _walk_bars(map) == bars and _boxes(bars[0]) == [first])
	net._walk_apply(me, "give", "devE")
	WalkBar.put(map)
	var boxes: Array = _boxes(bars[0])
	ok("the move passed on: the old box stays seen while the new one is made", boxes.size() == 2 and first.modulate.a == 1.0 and boxes[1].modulate.a == 0.0, boxes.map(func(b): return b.modulate.a))
	for i in 3:
		await process_frame
	boxes = _boxes(bars[0])
	ok("a frame on: the new box is seen and the old one gone", boxes.size() == 1 and boxes[0] != first and boxes[0].modulate.a == 1.0 and _said(boxes[0], "Eri's move"), boxes.size())
	net._walk_apply(me, "off", "")
	WalkBar.put(map)
	await process_frame
	ok("Turns off: the bar goes", _walk_bars(map).is_empty())
	map.free()

func _said(n: Node, text: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l): return text in str(l.text))
