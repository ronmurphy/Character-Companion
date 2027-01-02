# A player who's away for a moment keeps their turn (game night, 2027-01-01, the user: "when faiths was
# marked as not there (android, in another app) she lost her turn. i think the same for charlie, for
# windows ... prior to that they just got the "Z" marker by their head to keep connectivity, but their
# turn still came around"). Turns outside a fight and between its rounds (core/table_net.gd walk_order,
# between_left): someone away keeps their place and the move comes to them, the DM's Next passes it on.
# Speed without Turns doesn't wait for them. A PC gone quiet keeps its place in the fight past 3 minutes
# (_spot_kept). The bar (ui/walk_bar.gd) shows their name, marked.
# godot --headless --path . -s res://tests/away_turns_check.gd -- OUT_DIR
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const Fight := preload("res://core/fight.gd")
const WalkBar := preload("res://ui/walk_bar.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

class Pipe:
	func disconnect_from_host() -> void:
		pass

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": Pipe.new(), "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _said(n: Node, text: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l): return text in str(l.text))

func _fight() -> Dictionary:
	return {"on": true, "id": "f1", "round": 1, "cur": "w", "list": [
		{"id": "j", "name": "Jenna", "dev": "devJ", "init": 20, "tie": 10, "conds": []},
		{"id": "w", "name": "Wolf", "dev": "", "init": 15, "tie": 12, "conds": []}]}

func _initialize() -> void:
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"name": "Bram", "maps": []}
	net.role = "host"
	var me: String = net.device_id()
	net.dm = "devD"
	net.porder = [me, "devE", "devF"]
	net._porder_read = true
	net.peers = {1: _peer("devD", "The DM"), 2: _peer("devE", "Eri"), 3: _peer("devF", "Fay"), 4: _peer("devJ", "Jenna")}
	net.peers[4]["state"] = "new"  # (joins for the fight)
	var t: Dictionary = Themes.get_theme("obsidian")

	# ---- Turns, no fight ----
	net._walk_apply("devD", "on", "")
	ok("three take turns", net.walk_order() == [me, "devE", "devF"] and net.walk_mover() == me, net.walk_order())
	net.peers[2]["away"] = true  # Eri looks at another app
	ok("away: she keeps her place", net.walk_order() == [me, "devE", "devF"], net.walk_order())
	net._walk_apply(me, "done", "")
	ok("the move comes to her while she's away", net.walk_mover() == "devE", net.walk_mover())
	net._walk_apply("devF", "done", "")
	ok("nobody else's Done passes it on", net.walk_mover() == "devE", net.walk_mover())
	net.peers[2]["away"] = false
	ok("back: it's still her move", net.walk_mover() == "devE" and net._may_walk("devE"), net.walk_mover())
	net.peers[2]["away"] = true
	net._walk_apply("devD", "done", "")
	ok("the DM's Next passes her by", net.walk_mover() == "devF", net.walk_mover())
	net._walk_apply("devD", "give", "devE")
	ok("the DM gives her the move while she's away", net.walk_mover() == "devE", net.walk_mover())

	# ---- the bar: her name, marked ----
	var bar: Control = WalkBar.row(net, t)
	root.add_child(bar)
	ok("the bar has all three names", _said(bar, net.walk_name(me)) and _said(bar, "Eri") and _said(bar, "Fay"))
	ok("the bar says she's away", _said(bar, "Eri's move · away"), bar.find_children("*", "Label", true, false).map(func(l): return l.text))
	var chip: Control = bar.find_child("Walk_devE", true, false)
	ok("her name has the z", chip != null and _said(chip, "Eri z"), chip)
	bar.free()

	# ---- her app dropped (the connection gone): the same ----
	net._drop(2)
	ok("dropped: still her move", net.walk_mover() == "devE" and net.walk_order() == [me, "devE", "devF"], [net.walk_mover(), net.walk_order()])
	net.away.clear()
	ok("gone for good: the next one in the party's order", net.walk_mover() == "devF", [net.walk_mover(), net.walk_order()])
	net.peers[2] = _peer("devE", "Eri")

	# ---- between a fight's rounds ----
	net._walk_apply("devD", "give", me)
	net.peers[4]["state"] = "in"
	net.fight = _fight()
	net.walk["asked"] = true
	net.peers[2]["away"] = true  # as the round ends
	net._fight_apply("devD", {"op": "next"})
	ok("the round over: she's among those still to move", net.between_left() == [me, "devE", "devF"], net.between_left())
	net._walk_apply(me, "done", "")
	ok("between rounds: the move comes to her", net.walk_mover() == "devE", net.walk_mover())
	net._walk_apply("devD", "give", "devF")
	net._walk_apply("devF", "done", "")
	ok("another's Done doesn't lose hers", net.between_left() == ["devE"] and net.walk_mover() == "devE", [net.between_left(), net.walk_mover()])
	ok("the fight's next round waits for her", str(net.fight.cur) == "", net.fight.cur)
	net.peers[2]["away"] = false
	net._walk_apply("devE", "done", "")
	ok("back, Done: the round begins", str(net.fight.cur) == "j" and not net.between_on(), net.fight.cur)

	net.fight = {}
	net.walk = {}

	# ---- Speed without Turns: nobody waits for her, and she moves on coming back ----
	net._walk_apply("devD", "speed_on", "")
	net.peers[2]["away"] = true
	var n0 := int(net.pace.n)
	for d in [me, "devF", "devJ"]:
		net._walk_apply(d, "pace_done", "")
	ok("Speed: the others' Done is enough", int(net.pace.n) == n0 + 1 and net.pace.done.is_empty(), net.pace)
	net._walk_apply("devD", "speed_off", "")

	# ---- a PC gone quiet, in the fight ----
	net.fight = _fight()
	net._drop(4)
	ok("quiet: marked away", net.away.has("devJ") and not net.away.devJ.said)
	net.away.devJ.until = 0  # 3 minutes on
	net._away_tick(Time.get_ticks_msec())
	ok("in the fight: her spot is kept past 3 minutes", net.away.has("devJ") and int(net.away.devJ.until) > 0, net.away)
	net.away.devJ.until = 0
	net.away.devJ.most = 0  # half an hour on
	net._away_tick(Time.get_ticks_msec())
	ok("…but not for good", not net.away.has("devJ"), net.away)
	net.fight = {}
	net.peers[4] = _peer("devJ", "Jenna")
	net._drop(4)
	net.away.devJ.until = 0
	net._away_tick(Time.get_ticks_msec())
	ok("nothing going on: 3 minutes, as before", not net.away.has("devJ"), net.away)

	print("away_turns: %s" % ("ok" if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)
