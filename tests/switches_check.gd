# The DM's switches, kept for next time (core/table_net.gd switches_saved; the user, 2026-12-31: "any switches the dm
# flips … is saved on being switch, and loaded and applied on start up"): Turns, Free | Speed, All targets and Swap each
# round, for each DM, on the host and on the DM's own device. Not the Freeze.
# CC_TABLE_CFG=<dir>/t.cfg godot --headless --path . -s res://tests/switches_check.gd
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const FightChips := preload("res://ui/fight_chips.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const ALL_HERE := 49

var failed := 0
var ran := 0
var net

func ok(name: String, cond: bool, got = null) -> void:
	ran += 1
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

func _sent(out: Array) -> Array:
	var b := PackedByteArray()
	for x in out:
		b.append_array(x)
	return Array(b.get_string_from_utf8().strip_edges().split("\n", false)).map(func(l): return JSON.parse_string(l))

# [Turns, Speed, All targets, Swap each round] as they are now.
func _now() -> Array:
	return [net.walk_on(), net.pace_on(), net.aims_now() == "all", net.swap_rounds]

# The app closed and opened again: nothing in memory, the same DM hosts.
func _again(dm: Dictionary) -> String:
	net.peers = {}  # (these have no connection to close)
	net.stop()
	net.swap_rounds = true
	net.free()
	net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	return net.host(dm, func(): pass)

func _initialize() -> void:
	create_timer(40).timeout.connect(func():
		print("FAIL switches: stopped partway")
		quit(1))
	_run.call_deferred()

func _run() -> void:
	var dm := {"kind": "dm", "id": "dm", "identity": {"name": "Gabe"}, "maps": [], "state": {}}
	net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	ok("a table", net.host(dm, func(): pass) == "", net.status)
	var me: String = net.my_id()
	ok("nothing kept yet: as always, and no word about it", _now() == [false, false, false, true] and net.alert.is_empty(), [_now(), net.alert])
	# Flipped, each kept.
	net.walk_op("on")
	net.walk_op("speed_on")
	net.show_aims("all")
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	root.add_child(mv)
	var sw: Control = FightChips._swap_switch(mv, net, func(): pass)
	root.add_child(sw)
	tap(sw)
	sw.free()
	mv.free()
	net.set_frozen(true)
	ok("flipped", _now() == [true, true, true, false] and net.frozen, _now())
	_again(dm)
	ok("the app opened again: all four as they were left", _now() == [true, true, true, false], _now())
	ok("…the Freeze isn't: it's for the moment", not net.frozen)
	ok("…and the DM is told", str(net.alert.get("text", "")) == "As you left it: the players move one at a time and up to their speed.", net.alert)
	# Turns, with nobody there yet: the first to come has the move, and keeps it.
	ok("nobody there: nobody's move", net.walk_mover() == "")
	net.peers = {1: _peer("devJ", "Jenna")}
	net._send_players()
	ok("the first to come has it", net.walk_mover() == "devJ" and str(net.walk.cur) == "devJ" and _sent(net.peers[1].out)[-1].walk.cur == "devJ", net.walk)
	net.peers[2] = _peer("devE", "Eri")
	net.porder = ["devE", "devJ"]
	net._send_players()
	ok("…and keeps it as one before them in the order joins", net.walk_mover() == "devJ" and net.walk_order() == ["devE", "devJ"], [net.walk_mover(), net.walk_order()])
	# A player's own arrow for 5 seconds, then everyone's again.
	net._host_message(1, {"t": "show_aim", "who": "t1"})
	ok("a player's own arrow", net.aims_now() == "t1", net.aims_now())
	net._host_message(1, {"t": "show_aim", "who": ""})
	ok("…gone: everyone's are back", net.aims_now() == "all", net.aims_now())
	net._host_message(1, {"t": "walk", "op": "speed_off"})
	# The host stalled as the 5 seconds ran out, and a redraw asked what's shown before the timer did.
	net._set_aim_show("t1", 60)
	OS.delay_msec(90)
	ok("a stall: the arrow is gone by the clock", net.aims_now() == "", net.aims_now())
	await create_timer(0.2).timeout
	ok("…and everyone's still come back", net.aims_now() == "all", net.aims_now())
	net._set_aim_show("t1", 60)
	net._set_aim_show("t2", 5000)
	await create_timer(0.2).timeout
	ok("an arrow's end doesn't take a later one", net.aims_now() == "t2", net.aims_now())
	net._host_message(1, {"t": "show_aim", "who": ""})
	ok("the box at the bottom: everyone's only with an arrow to see, a player's own always", [MapView.aim_says("all", false), MapView.aim_says("all", true), MapView.aim_says("t1", false), MapView.aim_says("", true)] == [false, true, true, false])
	ok("a player's word changes nothing, and isn't kept", net.pace_on() and TableNet.switches_saved(me).get("speed") == true, TableNet.switches_saved(me))
	# Off is kept too.
	net.walk_op("off")
	net.show_aims("")
	ok("off", _now() == [false, true, false, false], _now())
	_again(dm)
	ok("off is kept too", _now() == [false, true, false, false], _now())
	ok("…only what's on is said", str(net.alert.get("text", "")) == "As you left it: the players move up to their speed.", net.alert)
	# Another DM at this table: theirs, as they left them.
	net.peers = {1: _peer("devD", "The other DM"), 2: _peer("devE", "Eri")}
	net.make_dm("devD")
	ok("a DM new here: the switches stay as they are", _now() == [false, true, false, false] and str(net.alert.text) == "The other DM is the DM now.", [_now(), net.alert.text])
	net._host_message(1, {"t": "walk", "op": "speed_off"})
	net._host_message(1, {"t": "walk", "op": "on"})
	net._host_message(1, {"t": "show_aim", "who": "all"})
	ok("they flip three", _now() == [true, false, true, false], _now())
	net.make_dm(me)
	ok("back to the first DM: as that one had them", _now() == [false, true, false, false] and str(net.alert.text).ends_with("is the DM now, with their own switches."), [_now(), net.alert.text])
	net.make_dm("devD")
	ok("…and to the other: as they had them", _now() == [true, false, true, false], _now())
	# Flipped at another table since: their device tells its whole set as they become the DM, over the older one here.
	net.make_dm(me)
	net.make_dm("devD")
	net._host_message(2, {"t": "switches", "s": {"turns": false, "speed": false, "aims": false}})
	ok("a player's set is no one's", _now() == [true, false, true, false], _now())
	net._host_message(1, {"t": "switches", "s": {"turns": true, "speed": true, "aims": false, "swap": true}})
	ok("the DM's own set, from their device: all of it, over the host's older copy", _now() == [true, true, false, false], _now())
	ok("…and kept here", TableNet.switches_saved("devD", true) == {"turns": true, "speed": true, "aims": false, "swap": false}, TableNet.switches_saved("devD", true))
	net._host_message(1, {"t": "switches", "s": {"speed": 0, "walls": true}})
	net._host_message(1, {"t": "switches", "s": 3})
	ok("…only what is a switch", _now() == [true, true, false, false], _now())
	net._host_message(1, {"t": "walk", "op": "speed_off"})
	# All targets off while a phone was away: it hears so as it's back.
	net.peers[3] = _peer("devA", "Ann")
	net.peers[3].state = "waiting"
	net.let_in(3, true)
	ok("a phone back at the table hears that no arrows show", _sent(net.peers[3].out).filter(func(m): return m.t == "show_aim").map(func(m): return m.who) == [""], _sent(net.peers[3].out).map(func(m): return m.t))
	net.peers.erase(3)
	net._host_message(1, {"t": "walk", "op": "off"})
	net._walk_apply("devD", "on", "")  # (a change that wasn't their flip)
	net.make_dm("devD")
	ok("made the DM again while they are (their phone woke up): nothing's touched", net.walk_on())
	# A saved fight picked up brings its own Turns and Speed: the DM's of now hold.
	net.make_dm(me)
	net.shared_file = "inn.jpg"
	var f := {"on": true, "id": "f1", "round": 2, "cur": "", "map": "inn.jpg", "list": [{"id": "w", "name": "Wolf", "dev": "", "init": 15, "tie": 12, "conds": []}, {"id": "e", "name": "Eri", "dev": "devE", "init": 10, "tie": 10, "conds": []}]}
	net._fight_back_in({"at": 1, "fight": f, "held": [], "walk": {"on": true, "cur": "devD", "n": 5, "btw": {"f": "f1", "cur": "e", "r": 2, "ask": false, "left": ["devD"]}}, "pace": {}, "swap": true, "log": []}, false)
	ok("a fight picked up: Turns off and Speed on, as the DM has them now", _now() == [false, true, false, false], _now())
	ok("…and the fight goes on from whose turn it was", net.in_fight() and str(net.fight.cur) == "e", net.fight.get("cur"))
	net.fight = {}
	# A DM with nothing kept here picks one up: the fight's own, not the last DM's.
	net.make_dm("devE")
	net._walk_apply("devE", "speed_off", "")
	net._fight_back_in({"at": 1, "fight": f.duplicate(true), "held": [], "walk": {"on": true, "cur": "devD", "n": 5}, "pace": {}, "swap": true, "log": []}, false)
	ok("a DM new here picks up a fight: its own Turns and Speed", TableNet.switches_saved("devE", true).is_empty() and net.walk_on() and not net.pace_on(), _now())
	net.fight = {}
	# …and one whose switches were as the table's when they came: theirs, not the fight's.
	net.make_dm(me)
	net.peers[4] = _peer("devQ", "A fourth DM")
	net.make_dm("devQ")
	var at_table: Array = _now().slice(0, 2)
	net._host_message(4, {"t": "switches", "s": {"turns": false, "speed": true}})
	ok("(theirs, as the table has them)", at_table == [false, true] and _now().slice(0, 2) == at_table, [at_table, _now()])
	net._fight_back_in({"at": 1, "fight": f.duplicate(true), "held": [], "walk": {"on": true, "cur": "devD", "n": 5}, "pace": {}, "swap": true, "log": []}, false)
	ok("a DM who told theirs picks up a fight: theirs", _now().slice(0, 2) == [false, true], _now())
	net.fight = {}
	net.peers.erase(4)
	# Another DM's were flipped last here, and the table opens with the host's own, all off. A third DM starts from the
	# table, not from the last one's set.
	net.make_dm("devD")
	net._host_message(1, {"t": "show_aim", "who": "all"})
	net._host_message(1, {"t": "walk", "op": "off"})
	net._host_message(1, {"t": "walk", "op": "on"})
	net.make_dm(me)
	ok("(the host's own: no arrows, no Turns)", _now().slice(0, 3) == [false, true, false], _now())
	net.peers[4] = _peer("devT", "A third DM")
	net.make_dm("devT")
	net._set_aim_show("t1", 60)
	await create_timer(0.2).timeout
	ok("a third DM, nothing kept: a player's arrow goes, and everyone's don't come on", net.aims_now() == "", net.aims_now())
	net._host_message(4, {"t": "walk", "op": "speed_off"})
	ok("…their first flip is kept with the rest as the table has it", TableNet.switches_saved("devT", true) == {"turns": false, "speed": false, "aims": false, "swap": false}, TableNet.switches_saved("devT", true))
	net.peers.erase(4)
	# A player's device hosts with Turns kept on, and the DM is the first to join: the move is the host's, and stays.
	net.make_dm(me)
	net.walk_op("on")
	_again({"id": "b", "identity": {"name": "Bram"}, "maps": [], "state": {}})
	net.peers = {5: _peer("devD", "The other DM")}
	net.peers[5].state = "waiting"
	net.let_in(5, true, true)
	var lists := _sent(net.peers[5].out).filter(func(m): return m.t == "players")
	ok("let in as the DM: never a player on the list, nor given the move", lists.size() > 0 and lists.all(func(m): return m.dm == "devD" and m.get("walk", {}).get("cur", "") != "devD"), lists.map(func(m): return [m.dm, m.get("walk")]))
	net._walk_apply("devD", "on", "")
	net._send_players()
	ok("the host has the move", net.walk_mover() == me and str(net.walk.cur) == me, net.walk)
	net.peers[6] = _peer("devJ", "Jenna")
	net._send_players()
	net.peers[7] = _peer("devE", "Eri")
	net._send_players()
	ok("…and keeps it as others join", net.walk_mover() == me, net.walk)
	net._walk_apply("devD", "give", "devE")
	net.make_dm("devE")
	var next: String = net.walk_mover()
	ok("the one whose move it is becomes the DM: it's passed on for good", next != "" and next != "devE" and str(net.walk.cur) == next, net.walk)
	net.peers.erase(6)
	net.peers[6] = _peer("devJ", "Jenna")
	net._send_players()
	ok("…a player back again doesn't move it", net.walk_mover() == next, net.walk)
	net.walk.cur = TableNet.TEST_DEV + "1"
	net._send_players()
	ok("a test player's, gone with the test: passed on too", not TableNet.is_tester(str(net.walk.cur)) and str(net.walk.cur) != "", net.walk)
	# The DM at a table someone else hosts: kept on their own device, and it goes with them.
	net.peers = {}
	net.stop()
	net.free()
	DirAccess.remove_absolute(OS.get_environment("CC_TABLE_CFG"))
	net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.ch = dm
	net.save_cb = func(): pass
	net.role = "guest"
	net._tcp = StreamPeerTCP.new()
	net._out = []
	me = net.my_id()
	var list := {"t": "players", "list": [{"name": "Bram", "id": "devB", "host": true}, {"name": "Gabe", "id": me, "dm": true}], "dm": me, "house": {}, "frozen": false}
	net._guest_message(list)
	ok("the DM at another's table, nothing kept: nothing sent", _sent(net._out).filter(func(m): return m.t in ["walk", "show_aim", "switches"]).is_empty(), _sent(net._out))
	net.walk_op("on")
	net.walk_op("speed_on")
	net.show_aims("all")
	ok("their flips are kept on their own device", TableNet.switches_saved(me, true) == {"turns": true, "speed": true, "aims": true, "swap": true}, TableNet.switches_saved(me, true))
	net._dm = ""
	net._out = []
	net._guest_message(list)
	ok("the DM at a new table: theirs go with them", _sent(net._out).filter(func(m): return m.t in ["walk", "show_aim", "switches"]) == [{"t": "switches", "s": {"turns": true, "speed": true, "aims": true}}], _sent(net._out))
	net._out = []
	net._guest_message(list.merged({"walk": {"on": true, "cur": "devB", "n": 3}, "pace": {"on": true, "n": 4, "done": []}}))
	ok("…once, not at every word from the host", _sent(net._out).is_empty(), _sent(net._out))
	net.aim_show = "all"
	net.show_aims("")  # (on, as the host said: still so here, till it says off)
	net._dm = ""
	net._out = []
	net._guest_message(list.merged({"walk": {"on": true, "cur": "devB", "n": 3}, "pace": {"on": true, "n": 4, "done": []}}))
	ok("…the whole set, also what the table has the same so far", _sent(net._out).filter(func(m): return m.t in ["walk", "show_aim", "switches"]) == [{"t": "switches", "s": {"turns": true, "speed": true, "aims": false}}], [TableNet.switches_saved(me, true), _sent(net._out)])
	net._dm = "devB"
	net.walk_op("done")
	net.walk_op("speed_off")
	ok("no longer the DM: nothing of theirs is kept as a DM's", TableNet.switches_saved(me, true).get("speed") == true and TableNet.switches_saved("devB", true).is_empty(), TableNet.switches_saved("devB", true))
	net._tcp = null
	net.role = ""
	net.free()
	if ran != ALL_HERE:
		print("FAIL %d checks ran, not %d: one crashed on the way" % [ran, ALL_HERE])
		failed += 1
	print("switches: %d failed" % failed)
	quit(1 if failed else 0)
