# The party's order (core/table_net.gd party_list, set_party_order, last_roll; ui/party_order.gd;
# core/fight.gd party_first; the user, 2026-12-21: "a small modal with the player tokens, and a number
# per player, sequential, the DM can click to assign the order"; their pick B of
# mockups/shots/app/party-order-options.jpg, with each player's last roll and By their rolls; and the
# DM's Initiative: Roll | Order, "do we use the party order as combat inititive"). The DM sets it, the
# host keeps and saves it, the phones hear it, Turns go by it; with Order the party goes first at Fight!.
# godot --headless --path . -s res://tests/party_order_check.gd -- OUT_DIR
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const Fight := preload("res://core/fight.gd")
const Themes := preload("res://ui/themes.gd")
const PartyOrder := preload("res://ui/party_order.gd")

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

func _initialize() -> void:
	await process_frame  # the tree runs: the box's nodes are in it
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"name": "The DM", "maps": []}
	net.role = "host"
	var me: String = net.device_id()
	net.dm = me  # the host is the DM
	net.peers = {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna"), 3: _peer("devB", "Bee")}
	var cf0 := ConfigFile.new()  # a run before this one saved its order here: none to start with
	cf0.load(net._cfg())
	if cf0.has_section_key("table", "porder"):
		cf0.erase_section_key("table", "porder")
		cf0.save(net._cfg())
	ok("no order set: the players as they joined, not the DM", net.party_list() == ["devE", "devJ", "devB"], net.party_list())

	# ---- the DM sets it: the host keeps, saves and sends it; Turns go by it ----
	net.set_party_order(["devB", "devE", "devJ"])
	ok("the DM's order: Bee, Eri, Jenna", net.party_list() == ["devB", "devE", "devJ"] and net.walk_order() == ["devB", "devE", "devJ"], net.party_list())
	var cf := ConfigFile.new()
	cf.load(net._cfg())
	ok("saved for the next game", cf.get_value("table", "porder", []) == ["devB", "devE", "devJ"])
	ok("the phones hear it with the players list", _last(net.peers[1].out, "players").get("porder", []) == ["devB", "devE", "devJ"])
	net._walk_apply(me, "on", "")
	ok("Turns: Bee moves first", net.walk_mover() == "devB")
	net._walk_apply(me, "off", "")
	net.peers[4] = _peer("devK", "Kheldar")
	ok("one who joins later goes last", net.party_list() == ["devB", "devE", "devJ", "devK"], net.party_list())
	net.peers.erase(4)

	# ---- the box ----
	var t: Dictionary = Themes.get_theme("obsidian")
	var now := Time.get_unix_time_from_system()
	net.combat_log = [{"id": "r1", "k": "check", "who": "Eri", "what": "Dexterity check", "total": 17, "dev": "devE", "at": now - 30},
		{"id": "r0", "k": "check", "who": "Bee", "what": "Dexterity check", "total": 19, "dev": "devB", "at": now - 900},
		{"id": "r2", "k": "check", "who": "Jenna", "what": "Initiative", "total": 6, "dev": "devJ", "at": now - 10}]
	ok("a roll in the last 5 minutes counts, an older one doesn't", net.last_roll("devE").get("total") == 17 and net.last_roll("devB").is_empty())
	var box: Control = PartyOrder.open(self, t, net)
	await process_frame
	ok("the box: a face for each player, numbers 1 to 3", box.find_child("Face_devB", true, false) != null and box.find_child("Face_devJ", true, false) != null and box.find_child("Num_3", true, false) != null and box.find_child("Num_4", true, false) == null)
	var rolled := func(d: String) -> String:
		var l: Label = box.find_child("Rolled_" + d, true, false)
		return l.text if l != null else "none"
	ok("…their rolls under them: Eri 17, Jenna 6, Bee none (too old)", rolled.call("devE") == "rolled 17" and rolled.call("devJ") == "rolled 6" and rolled.call("devB") == " ", [rolled.call("devE"), rolled.call("devJ"), rolled.call("devB")])
	ok("…as set: Bee 1, Eri 2, Jenna 3", box.order_now() == ["devB", "devE", "devJ"])
	tap(box.find_child("Num_1", true, false))
	ok("a number with nobody tapped: nothing", box.order_now() == ["devB", "devE", "devJ"])
	tap(box.find_child("Face_devJ", true, false))
	await process_frame
	tap(box.find_child("Num_1", true, false))
	await process_frame
	ok("Jenna, then 1: Jenna first, Bee takes her old place (3)", box.order_now() == ["devJ", "devE", "devB"], box.order_now())
	tap(box.find_child("ByRolls", true, false))
	await process_frame
	ok("By their rolls: Eri (17), Jenna (6), then Bee (no roll)", box.order_now() == ["devE", "devJ", "devB"], box.order_now())
	tap(box.find_child("OrderDone", true, false))
	await process_frame
	ok("Done: the table's order, and the box closes", net.party_list() == ["devE", "devJ", "devB"] and root.get_node_or_null("PartyOrder") == null)

	# ---- a player can't set it; the DM at someone else's table can ----
	net.dm = "devE"  # Eri's phone is the DM's now; the host is a player
	net.set_party_order(["devJ", "devB", "devE"])
	ok("not the DM: no change", net.porder == ["devE", "devJ", "devB"], net.porder)
	net._host_message(2, {"t": "porder", "list": ["devB", "devJ", "devE"]})
	ok("a player's phone asking: no change", net.porder == ["devE", "devJ", "devB"], net.porder)
	net._host_message(1, {"t": "porder", "list": ["devB", "devJ", me]})
	ok("the DM's phone asking: the host sets it", net.porder == ["devB", "devJ", me] and net.party_list() == ["devB", "devJ", me], net.party_list())
	net.dm = me

	# ---- Initiative: Order: the party first, in its order, then the monsters ----
	var f := {"on": true, "id": "f1", "round": 0, "cur": "", "list": []}
	Fight._insert(f, {"id": "g1", "name": "Goblin", "dev": "", "init": 14, "d": 12, "tie": 14, "conds": []})
	Fight._insert(f, {"id": "g2", "name": "Wolf", "dev": "", "init": 9, "d": 7, "tie": 15, "conds": []})
	Fight._insert(f, {"id": "e1", "name": "Eri", "dev": "devE", "init": null, "d": 0, "tie": 10, "conds": []})
	Fight._insert(f, {"id": "j1", "name": "Jenna", "dev": "devJ", "init": null, "d": 0, "tie": 10, "conds": []})
	Fight.party_first(f, ["devJ", "devE"])
	ok("party_first: Jenna, Eri, then the Goblin and the Wolf", f.list.map(func(e): return str(e.id)) == ["j1", "e1", "g1", "g2"], f.list.map(func(e): return str(e.id)))
	ok("…no rolls waiting; their places 1 and 2", Fight.waiting(f).is_empty() and int(f.list[0].ord) == 1 and int(f.list[1].ord) == 2)
	var TurnUI = load("res://ui/turn_ui.gd")
	ok("the turn order shows #1 for a place, the number for a roll", TurnUI._init_text(f.list[0]) == "#1" and TurnUI._init_text(f.list[2]) == "14")
	Fight.set_init(f, "e1", 20, 18)
	ok("one who rolls after all: their number, not a place", not f.list[0].has("ord") and str(f.list[0].id) == "e1" and TurnUI._init_text(f.list[0]) == "20")
	# Fight! with the house rule (off a table here: the map's tokens passed in).
	net.role = ""
	net.dm = ""
	net.house = {"init": "order"}
	net.set_party_order(["devJ", "devB", "devE"])
	var toks := [{"id": "e1", "name": "Eri", "owner": "devE", "c": 1, "r": 1}, {"id": "j1", "name": "Jenna", "owner": "devJ", "c": 2, "r": 1},
		{"id": "b1", "name": "Bee", "owner": "devB", "c": 3, "r": 1}, {"id": "g1", "name": "Goblin", "art": "goblin", "c": 5, "r": 5}]
	net._fight_apply(me, {"op": "start"}, toks)
	ok("Fight! with Initiative: Order: Jenna, Bee, Eri, then the Goblin; nobody asked to roll", net.in_fight() and net.fight.list.map(func(e): return str(e.id)) == ["j1", "b1", "e1", "g1"] and Fight.waiting(net.fight).is_empty(),
		net.fight.list.map(func(e): return [str(e.id), e.init]))
	net.fight = {}
	net.house = {"init": "roll"}
	net._fight_apply(me, {"op": "start"}, toks)
	ok("Initiative: Roll (as always): the players roll", Fight.waiting(net.fight).size() == 3)
	net.fight = {}
	net.role = ""
	net.free()
	print("party_order_check: %d failed" % failed)
	quit(1 if failed else 0)
