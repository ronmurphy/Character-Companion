# The players outside a fight, between its rounds (core/table_net.gd walk_by_rounds, ui/walk_bar.gd
# _rounds_row, ui/turn_ui.gd _outside_row; the user, 2026-12-21, after Boston's phone said "Your move"
# while the DM's screen showed Bee's fight: "the fight should happen for a round, then go to the non
# combatants, letting them walk ... then eventually back to the fight in progress", and the DM, with
# the table, "a way to skip all non combat and stay with combat"; their pick B of
# mockups/shots/app/walk-in-fight-options.jpg). With Turns on: those outside wait while the round runs;
# at its end the DM is asked the first time (Their moves / Stay with the fight); they move one at a
# time, the last Done begins the next round; Stay skips them until Let them move; the DM's Next is
# Back to the fight; Undo, the fight's end and the party split; a phone hears it.
# godot --headless --path . -s res://tests/walk_rounds_check.gd -- OUT_DIR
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

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _said(n: Node, text: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l): return text in str(l.text))

func _logged(net, text: String) -> bool:
	return net.combat_log.any(func(x): return x is Dictionary and text in str(x.get("text", "")))

func _fight() -> Dictionary:
	return {"on": true, "id": "f1", "round": 1, "cur": "w", "list": [
		{"id": "w", "name": "Wolf", "dev": "", "init": 15, "tie": 12, "conds": []},
		{"id": "j", "name": "Jenna", "dev": "devJ", "init": 10, "tie": 10, "conds": []}]}

func _initialize() -> void:
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"name": "Bram", "maps": []}
	net.role = "host"
	var me: String = net.device_id()
	net.dm = "devD"
	net.peers = {1: _peer("devD", "The DM"), 2: _peer("devE", "Eri"), 3: _peer("devJ", "Jenna")}
	var t: Dictionary = Themes.get_theme("obsidian")
	net._walk_apply("devD", "on", "")
	net.fight = _fight()
	ok("a fight begun, Turns on: by rounds", net.walk_by_rounds() and net.walk_order() == [me, "devE"])

	# ---- the fight's round: those outside wait ----
	ok("the round runs: nobody outside moves", net.walk_mover() == "" and not net._may_walk(me) and not net._may_walk("devE"))
	ok("…and the lock says why", net.act_block("move").begins_with("Waiting: round 1 of") and "Wolf's turn" in net.act_block("move"), net.act_block("move"))
	var r: Control = WalkBar.row(net, t)
	root.add_child(r)
	ok("the bar: Waiting, not Your move", _said(r, "Waiting: round 1") and _said(r, "Your move comes after the round") and not _said(r, "Your move ·"))
	r.free()
	net._fight_apply("devD", {"op": "next"})
	ok("the DM's Next: Jenna's turn", str(net.fight.cur) == "j" and int(net.fight.round) == 1)

	# ---- the round's end: the DM's question ----
	net._fight_apply("devJ", {"op": "next"})
	ok("Jenna's End turn ends round 1: the moves outside, the fight waits", net.between_on() and str(net.fight.cur) == "" and int(net.fight.round) == 2, [net.walk, net.fight.cur])
	ok("…the first time the DM is asked, nobody moves yet", net.walk.btw.ask == true and net.walk_mover() == "" and not net._may_walk(me))
	ok("…History says so", _logged(net, "Round 1 is over. The moves outside the fight: ") and _logged(net, ", Eri."))
	ok("…a player can't Next the fight now", (func():
		net._fight_apply("devJ", {"op": "next"})
		return str(net.fight.cur) == "").call())
	var sent: Dictionary = _last(net.peers[2].out, "players")
	ok("the phones hear it with the players list", sent.get("walk", {}).get("btw", {}).get("ask") == true, sent.get("walk"))
	net._walk_apply("devE", "out_go", "")
	ok("a player can't answer the DM's question", net.walk.btw.ask == true)
	net._walk_apply("devD", "out_go", "")
	ok("Their moves: Bram's first (the order), and he may", net.walk_mover() == me and net._may_walk(me) and not net._may_walk("devE") and net.act_block("move") == "")
	r = WalkBar.row(net, t)
	root.add_child(r)
	ok("his bar: Your move, then Eri, then round 2, and Done", _said(r, "Your move") and _said(r, "Then Eri, then round 2.") and r.find_child("WalkDone", true, false) != null)
	tap(r.find_child("WalkDone", true, false))
	r.free()
	ok("Done: Eri's move", net.walk_mover() == "devE" and not net._may_walk(me))
	net._walk_apply("devE", "done", "")
	ok("the last Done: round 2 begins, the Wolf's turn", not net.between_on() and str(net.fight.cur) == "w" and int(net.fight.round) == 2 and _logged(net, "Round 2. Wolf's turn."))
	ok("…and those outside wait again", net.walk_mover() == "" and not net._may_walk("devE"))

	# ---- asked once: the next round's end, straight to their moves; the DM's Next is Back to the fight ----
	net._fight_apply("devD", {"op": "next"})
	net._fight_apply("devD", {"op": "next"})
	ok("round 2 over: not asked again, Bram's move", net.between_on() and net.walk.btw.ask == false and net.walk_mover() == me)
	net._fight_apply("devD", {"op": "next"})
	ok("the DM's Next: back to the fight, round 3", not net.between_on() and str(net.fight.cur) == "w" and int(net.fight.round) == 3)

	# ---- the DM's Undo of the Next that ended the round: no moves outside left behind ----
	net._fight_apply("devD", {"op": "next"})
	net._fight_apply("devD", {"op": "next"})
	ok("round 3 over: their moves", net.between_on())
	net._fight_apply("devD", {"op": "undo_next"})
	ok("Undo: Jenna's turn again, round 3, no moves outside", not net.between_on() and str(net.fight.cur) == "j" and int(net.fight.round) == 3, [net.walk.get("btw"), net.fight.cur, net.fight.round])
	ok("…History: the round's end taken back, Jenna's turn again", _logged(net, "The DM took back the end of round 3: Jenna's turn again."))

	# ---- Stay with the fight, then Let them move ----
	net._fight_apply("devD", {"op": "next"})
	ok("round 3 over again: their moves", net.between_on())
	net._walk_apply("devE", "out_stay", "")
	ok("a player can't Stay", net.between_on() and not net.walk_stay())
	net._walk_apply("devD", "out_stay", "")
	ok("Stay with the fight: round 4 begins at once", not net.between_on() and net.walk_stay() and str(net.fight.cur) == "w" and int(net.fight.round) == 4)
	ok("…the lock says the table is staying", net.act_block("move").begins_with("The table is staying with the fight"), net.act_block("move"))
	r = WalkBar.row(net, t)
	root.add_child(r)
	ok("the bar: Staying with the fight", _said(r, "Staying with the fight") and r.find_child("WalkLet", true, false) == null)
	r.free()
	net._fight_apply("devD", {"op": "next"})
	net._fight_apply("devD", {"op": "next"})
	ok("Stay: round 4's end goes straight on to round 5", not net.between_on() and int(net.fight.round) == 5 and str(net.fight.cur) == "w")
	net._walk_apply("devD", "out_let", "")
	net._fight_apply("devD", {"op": "next"})
	net._fight_apply("devD", {"op": "next"})
	ok("Let them move: after round 5, their moves again", net.between_on() and int(net.fight.round) == 6 and net.walk_mover() == me)

	# ---- the DM's bar and the turn order's row (the DM's device) ----
	await process_frame  # the tree runs: the list's Undo chip has its timer
	net.dm = me
	net.walk["btw"]["ask"] = true
	r = WalkBar.row(net, t)
	root.add_child(r)
	ok("the DM's bar, asked: Their moves and Stay with the fight", r.find_child("WalkGo", true, false) != null and r.find_child("WalkStay", true, false) != null and _said(r, "Round 5 is over"))
	r.free()
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = t
	tu.net = net
	root.add_child(tu)
	var lst: Control = tu._list(net.fight)
	tu.add_child(lst)
	var orow: Control = lst.find_child("OutsideRow", true, false)
	ok("the turn order: the Outside row, with the question", orow != null and _said(orow, "Outside: ") and _said(orow, ", Eri") and orow.find_child("OutsideGo", true, false) != null)
	ok("…the round's line and Back to the fight", _said(lst, "Round 5 over · moves outside") and _said(lst, "Back to the fight ›"))
	tap(orow.find_child("OutsideGo", true, false))
	ok("its Their moves answers it (the host is the DM now: Eri's move)", net.walk.btw.ask == false and net.walk_mover() == "devE")
	lst.free()
	net._walk_apply(me, "out_stay", "")
	lst = tu._list(net.fight)
	tu.add_child(lst)
	orow = lst.find_child("OutsideRow", true, false)
	ok("after Stay: Skipped, and Let them move", orow != null and _said(orow, "Skipped") and orow.find_child("OutsideLet", true, false) != null and _said(lst, "Next turn ›"))
	tap(orow.find_child("OutsideLet", true, false))
	ok("Let them move from the row", not net.walk_stay())
	lst.free()
	tu.free()
	net.dm = "devD"

	# ---- the fight ends during their moves: back to plain Turns ----
	net._fight_apply("devD", {"op": "next"})
	net._fight_apply("devD", {"op": "next"})
	ok("round 6 over: their moves", net.between_on())
	net._fight_apply("devD", {"op": "end"})
	ok("End: no moves between rounds left, Turns as before", not net.in_fight() and not net.walk.has("btw") and not net.walk_by_rounds() and net.walk_mover() != "")

	# ---- the party split: their moves once every fight has had its round ----
	net._walk_apply("devD", "out_stay", "")
	net.fight = _fight()
	net.held = [{"on": true, "id": "f2", "round": 1, "cur": "b", "list": [{"id": "b", "name": "Bandit", "dev": "", "init": 12, "tie": 11, "conds": []}]}]
	net.walk.erase("stay")
	net.walk.erase("rd")
	net._fight_apply("devD", {"op": "next"})
	net._fight_apply("devD", {"op": "next"})
	ok("split: this fight's round over, the other's not yet: no moves", not net.between_on() and int(net.fight.round) == 2)
	net._fight_apply("devD", {"op": "next"})
	net._fight_apply("devD", {"op": "next"})
	ok("split: this fight's second round (the DM stayed here): their moves", net.between_on(), net.walk.get("rd"))
	net._fight_apply("devD", {"op": "swap", "id": "f2"})
	ok("a swap to the other fight ends their moves; the first fight's round begun", not net.between_on() and str(net.fight.id) == "f2" and str(net.held[0].cur) == "w")
	net.fight = {}
	net.held = []

	# ---- Speed without Turns: their whole speed again each new round of the fight ----
	net._walk_apply("devD", "off", "")
	net._walk_apply("devD", "speed_on", "")
	net.fight = _fight()
	var n0 := int(net.pace.n)
	net._fight_apply("devD", {"op": "next"})
	net._fight_apply("devD", {"op": "next"})
	ok("Speed, no Turns: a new round of the fight gives everyone outside their speed again", int(net.pace.n) == n0 + 1)
	net.fight = {}
	net._walk_apply("devD", "speed_off", "")

	# ---- a phone hears it ----
	net.role = "guest"
	net.peers = {}
	net._dm = "devD"
	net.fight = _fight()
	net.fight.round = 2
	net.fight.cur = ""
	net._guest_message({"t": "players", "list": [{"name": "Bram", "id": "devB", "host": true}, {"name": "The DM", "id": "devD", "dm": true}, {"name": "Eri", "id": me}, {"name": "Jenna", "id": "devJ"}],
		"dm": "devD", "house": {}, "frozen": false, "walk": {"on": true, "cur": "devB", "btw": {"f": "f1", "cur": "w", "r": 2, "ask": false, "left": ["devB", me]}}})
	ok("a phone: their moves heard; Bram's", net.between_on() and net.walk_mover() == "devB" and net.act_block("move") == "Not your move: Bram is up.", [net.walk_mover(), net.act_block("move")])
	net._guest_message({"t": "players", "list": [{"name": "Bram", "id": "devB", "host": true}, {"name": "The DM", "id": "devD", "dm": true}, {"name": "Eri", "id": me}, {"name": "Jenna", "id": "devJ"}],
		"dm": "devD", "house": {}, "frozen": false, "walk": {"on": true, "cur": me, "stay": true}})
	ok("a phone: Stay heard", net.walk_stay() and net.act_block("move").begins_with("The table is staying"))
	net.fight = {}
	net.role = ""
	net.free()
	print("walk_rounds_check: %d failed" % failed)
	quit(1 if failed else 0)

# The last message of kind tt queued for a peer.
func _last(out: Array, tt: String) -> Dictionary:
	var b := PackedByteArray()
	for x in out:
		b.append_array(x)
	var found := {}
	for line in b.get_string_from_utf8().strip_edges().split("\n"):
		var j = JSON.parse_string(line)
		if j is Dictionary and j.get("t") == tt:
			found = j
	return found
