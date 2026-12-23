# The turn order's ‹ Back and its condition chips (the user's pick A, 2026-12-16,
# mockups/shots/app/tracker-options.jpg: "A is PERFECT"): core/fight.gd unstep and back,
# core/table_net.gd undo_next and undo_round, ui/turn_ui.gd _marks, _back_btn and the bar's faces.
# godot --headless --path . -s res://tests/turn_back_check.gd -- OUT_DIR
extends SceneTree

const Fight := preload("res://core/fight.gd")
const TableNet := preload("res://core/table_net.gd")
const Themes := preload("res://ui/themes.gd")
const K := preload("res://ui/kit.gd")

var failed := 0
var net

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _press(c: Control, hold := false) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = Vector2(5, 5)
		c.gui_input.emit(ev)
		if down and hold:
			await create_timer(0.65).timeout

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func e(id: String) -> Dictionary:
	return Fight.entry(net.fight, id)

func left(id: String, n: String):
	for c in e(id).get("conds", []):
		if str(c.n) == n:
			return int(c.left)
	return null

func at() -> Array:
	return [int(net.fight.round), str(net.fight.cur)]

func op(o: Dictionary) -> void:
	net._fight_apply("devD", o)

func said(words: String) -> bool:
	return net.combat_log.any(func(x): return str(x.get("text", "")).contains(words))

func _fight(round := 1, cur := "w") -> Dictionary:
	return {"on": true, "id": "f1", "round": round, "cur": cur, "list": [
		{"id": "w", "name": "Wolf", "dev": "", "init": 15, "tie": 12, "conds": []},
		{"id": "j", "name": "Jenna", "dev": "devJ", "init": 12, "tie": 10, "conds": []},
		{"id": "o", "name": "Ogre", "dev": "", "init": 8, "tie": 8, "conds": []}]}

func _initialize() -> void:
	net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await process_frame
	net.ch = {"name": "Bram", "maps": []}
	net.role = "host"
	net.dm = "devD"
	net.peers = {1: _peer("devD", "The DM"), 3: _peer("devJ", "Jenna")}

	# ---- a turn back: only what that Next changed ----
	net.fight = _fight()
	op({"op": "cond", "id": "w", "n": "Poisoned", "on": true, "left": 1})
	op({"op": "cond", "id": "w", "n": "Frightened", "on": true, "left": 3})
	op({"op": "next"})
	ok("Next: Jenna's turn, the Wolf's Poisoned wore off, Frightened 2 left", at() == [1, "j"] and left("w", "Poisoned") == null and left("w", "Frightened") == 2, e("w"))
	op({"op": "cond", "id": "o", "n": "Prone", "on": true, "left": -1})
	op({"op": "cond", "id": "w", "n": "Restrained", "on": true, "left": 2})
	op({"op": "undo_next"})
	ok("Back: the Wolf's turn, Poisoned back, Frightened 3 again", at() == [1, "w"] and left("w", "Poisoned") == 1 and left("w", "Frightened") == 3, e("w"))
	ok("…and what was put on since stays: Prone, Restrained 2", left("o", "Prone") == -1 and left("w", "Restrained") == 2, net.fight.list)
	op({"op": "next"})
	op({"op": "cond", "id": "w", "n": "Frightened", "on": false})
	op({"op": "undo_next"})
	ok("Back: what was taken off since stays off", left("w", "Frightened") == null and left("w", "Poisoned") == 1, e("w"))
	ok("History says so", said("The DM took back the turn change: Wolf's turn again, not Jenna's."))
	ok("nothing before: Back does nothing", (func():
		op({"op": "undo_next"})
		return at() == [1, "w"]).call(), at())

	# ---- a monster's legendary actions and a new one in the fight ----
	net.fight = _fight(1, "j")
	net._fight_undo = []
	e("o")["leg"] = 2
	op({"op": "next"})
	ok("the Ogre's turn: its legendary actions are back", at() == [1, "o"] and not e("o").has("leg"))
	net.fight.list.append({"id": "n", "name": "Newcomer", "dev": "", "init": 5, "tie": 5, "conds": []})
	op({"op": "undo_next"})
	ok("Back: spent again, and the one who came since is still in", int(e("o").get("leg", 0)) == 2 and not e("n").is_empty(), e("o"))

	# ---- held: the round's start ----
	net.fight = _fight()
	net._fight_undo = []
	for k in 5:
		op({"op": "next"})
	ok("five Nexts: round 2, the Ogre", at() == [2, "o"], at())
	op({"op": "undo_round"})
	ok("held: round 2's start, the Wolf's turn", at() == [2, "w"], at())
	ok("History: back to the start of round 2", said("The DM went back to the start of round 2: Wolf's turn."))
	op({"op": "undo_round"})
	ok("held again at its start: round 1's", at() == [1, "w"], at())
	op({"op": "undo_round"})
	ok("…and no further", at() == [1, "w"], at())
	for k in 60:
		op({"op": "next"})
	for k in 60:
		op({"op": "undo_next"})
	ok("20 rounds can go back, a turn at a time", at() == [1, "w"], at())

	# ---- nothing kept (the app was closed since): back in the order ----
	net.fight = _fight(3, "j")
	net._fight_undo = []
	op({"op": "cond", "id": "o", "n": "Prone", "on": true, "left": 2})
	op({"op": "undo_next"})
	ok("nothing kept: the one before", at() == [3, "w"], at())
	op({"op": "undo_next"})
	ok("…past the first: the last one of the round before, its rounds left up by one", at() == [2, "o"] and left("o", "Prone") == 3, [at(), e("o")])
	op({"op": "undo_round"})
	ok("…held: that round's start", at() == [2, "w"], at())
	ok("a player can't go back", (func():
		net._fight_apply("devJ", {"op": "undo_next"})
		return at() == [2, "w"]).call(), at())

	# ---- begun: back to the initiative rolls ----
	net.fight = _fight(0, "")
	net._fight_undo = []
	op({"op": "next"})
	op({"op": "undo_next"})
	ok("back from the first turn: the initiative rolls", at() == [0, ""] and said("The DM went back to the initiative rolls."), at())

	# ---- the phones say what they concentrate on, and their exhaustion ----
	net.fight = _fight()
	net._fight_apply("devJ", {"op": "sheet_conds", "names": ["Prone"], "ds": {}, "shape": "", "conc": "Bless", "exh": 2.0})
	ok("Jenna's phone: Prone, Bless, Exhaustion 2", left("j", "Prone") == -1 and e("j").conc == "Bless" and int(e("j").exh) == 2, e("j"))
	var tu: Control = load("res://ui/turn_ui.gd").new()
	tu.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(tu)
	tu.t = Themes.get_theme("obsidian")
	tu.net = net
	tu._area = Rect2(0, 0, 412, 800)
	tu._on_map = true
	op({"op": "cond", "id": "j", "n": "Stunned", "on": true, "left": 1})
	op({"op": "cond", "id": "j", "n": "Charmed", "on": true, "left": 4})
	var ms: Array = tu._marks(e("j"))
	ok("the worst first: Stunned, then what hinders, Charmed, Bless last", ms.map(func(m): return m.n) == ["Stunned", "Prone", "Exhaustion 2", "Charmed", "Bless"], ms.map(func(m): return m.n))
	var dots: Control = tu._mark_dots(e("j"))
	ok("the bar: three chips, then +2 with the rest in its words", dots.find_children("Mark_*", "", true, false).size() == 3 and dots.get_child(3).text == "+2"
		and dots.get_child(3).tooltip_text == "Charmed: 4 rounds left\nConcentrating on Bless", dots.get_children().map(func(c): return c.name))
	ok("a face with nothing on it is as tall", tu._mark_dots(e("w")).custom_minimum_size.y == dots.custom_minimum_size.y)
	net.dm = net.device_id()
	net.ch = {"kind": "dm", "identity": {"name": "DM"}, "maps": []}
	var lst: Control = tu._list(net.fight)
	root.add_child(lst)
	var words := lst.find_children("Mark_*", "", true, false).map(func(p): return p.find_children("*", "Label", true, false)[0].text)
	ok("the list: each with its word and its rounds", words == ["Stunned 1", "Prone", "Exhaustion 2", "Charmed 4", "Bless"], words)
	net._fight_apply("devJ", {"op": "sheet_conds", "names": [], "ds": {}, "shape": "", "conc": "", "exh": 0})
	ok("all gone from the sheet: no chips", tu._marks(e("j")).is_empty(), e("j"))
	lst.free()

	# ---- the button: always there, a tap and a hold ----
	net.fight = _fight()
	net._fight_undo = []
	var b: Control = tu._back_btn(net.fight, true)
	ok("at the first turn: there, dim, does nothing", b.name == "TurnBack" and b.get_meta("can") == false)
	b.free()
	for k in 4:
		net._fight_apply(net.device_id(), {"op": "next"})
	var bar: Control = tu._bar(net.fight, false)
	root.add_child(bar)
	b = bar.find_child("TurnBack", true, false)
	ok("on the bar's left, before the round", b != null and b.get_meta("can") == true and b.get_index() == 0)
	await _press(b)
	ok("a tap: a turn back", at() == [2, "w"], at())
	net._fight_apply(net.device_id(), {"op": "next"})
	net._fight_apply(net.device_id(), {"op": "next"})
	await _press(b, true)
	ok("held: the round's start, and not a turn more on letting go", at() == [2, "w"], at())
	bar.free()
	# A phone's bar: narrow, the round in two lines.
	var nb: Control = tu._bar(net.fight, false)
	root.add_child(nb)
	ok("a phone: Round over its number", nb.find_children("*", "Label", true, false).any(func(l): return l.text == "Round") and nb.find_children("*", "Label", true, false).any(func(l): return l.text == "2"))
	ok("whose turn it is is the face kept in view", is_instance_valid(tu._cur_face) and tu._cur_face.get_index() == 0)
	nb.free()
	# A player: no Back.
	net.dm = "devD"
	var pb: Control = tu._bar(net.fight, false)
	ok("a player's bar has no Back", pb.find_child("TurnBack", true, false) == null)
	pb.free()
	print("turn_back: all passed" if failed == 0 else "turn_back: %d failed" % failed)
	quit(1 if failed else 0)
