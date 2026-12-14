# Antigravity's review of the party split and Speed (2026-12-14, batch 3): each check here failed
# before its fix. The table's side: a phone let in hears the waiting fights, another room's fight
# ending leaves this player's things alone, a second fight keeps the first's arrows, Speed's Done
# and the Freeze, a phone's Turns and Speed heard once, Done counting only those still moving, the
# turn going on when the one up walks out, a fight whose room was erased, a target in another
# fight, and a table that ended taking its Turns and Speed with it.
# godot --headless --path . -s res://tests/review3_check.gd -- OUT_DIR
extends SceneTree

const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const Play := preload("res://core/play.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _peer(dev: String, nm: String, state := "in") -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": state}

func _msgs(out: Array) -> Array:
	var b := PackedByteArray()
	for x in out:
		b.append_array(x)
	var res := []
	for ln in b.get_string_from_utf8().split("\n", false):
		var j = JSON.parse_string(ln)
		if j is Dictionary:
			res.append(j)
	return res

func _e(id: String, init, dev := "") -> Dictionary:
	return {"id": id, "name": id, "dev": dev, "init": init, "tie": 10, "conds": []}

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var ra := Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(6, 5)))
	var rb := Walls.new_room(Walls.box_pts(Vector2(8, 2), Vector2(12, 5)))
	var toks := [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "jen", "name": "Jenna", "owner": "devJ", "c": 4, "r": 3},
		{"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 2},
		{"id": "bram", "name": "Bram", "owner": "devB", "c": 9, "r": 3}, {"id": "w1", "name": "Wolf", "art": "wolf", "c": 10, "r": 3},
		{"id": "kai", "name": "Kai", "c": 9, "r": 4},
		{"id": "g1", "name": "Goblin", "art": "goblin", "c": 15, "r": 12}]
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("r3.png"))
	var rec := {"map": out.path_join("r3.png"), "grid": {"across": 20, "down": 20}, "tokens": toks, "rooms": [ra, rb]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "r3.png"
	var me: String = net.device_id()
	toks[5]["owner"] = me  # Kai: this device's own token, in room B
	net.peers = {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna"), 3: _peer("devB", "Bram")}

	# ---- 3. a second fight keeps the first one's arrows ----
	toks[1]["target"] = "b1"
	net._fight_apply(me, {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}})
	var fa := str(net.fight.id)
	toks[1]["target"] = "b1"  # aimed during the fight
	net._fight_apply(me, {"op": "start", "ids": ["bram", "w1", "kai"], "area": {"room": str(rb.id)}})
	ok("two fights: room B runs, room A waits", net.held.size() == 1 and str(net.held[0].id) == fa, [net.fight.get("id"), net.held.size()])
	ok("3. starting room B's fight keeps Jenna's arrow in room A's", str(toks[1].get("target", "")) == "b1", toks[1].get("target"))

	# ---- 10. a target in another room's fight isn't this player's target ----
	toks[5]["target"] = "b1"
	ok("10. Kai aimed at room A's bandit: no target here (ask again)", net.my_target().is_empty(), net.my_target())
	toks[5]["target"] = "w1"
	ok("10. …the wolf beside him is", str(net.my_target().get("id", "")) == "w1")
	toks[5]["target"] = ""

	# ---- 1. a phone let in (or back from away) hears the waiting fights ----
	net.peers[4] = _peer("devX", "Xan", "waiting")
	net.let_in(4, true)
	var fm: Array = _msgs(net.peers[4].out).filter(func(m): return str(m.get("t", "")) == "fight")
	ok("1. let in during two fights: the waiting one comes too", fm.size() > 0 and (fm[-1].get("held", []) as Array).size() == 1, fm.map(func(m): return m.keys()))
	net.peers.erase(4)

	# ---- 9. a fight whose room was erased keeps who's in it ----
	rec.rooms = [rb]
	net._fight_follow()
	var a_now: Dictionary = net.held[0] if net.held.size() else {}
	ok("9. room A erased: its fight still has Eri and Jenna", Fight.ids_in(a_now).has("eri") and Fight.ids_in(a_now).has("jen"), Fight.ids_in(a_now))
	ok("9. …and isn't over", net.held.size() == 1 and not net.combat_log.any(func(x): return x is Dictionary and "Nobody's left" in str(x.get("text", ""))))
	ok("9. Fight.area_gone: a room not on the map", Fight.area_gone({"room": str(ra.id)}, [rb]) and not Fight.area_gone({"room": str(rb.id)}, [rb]) and not Fight.area_gone({"box": [0, 0, 2, 2]}, []))
	rec.rooms = [ra, rb]

	# ---- 8. the one up leaving: the turn goes on as Next would ----
	var f := {"on": true, "round": 2, "cur": "c", "list": [_e("a", 15, "devA"), _e("b", 10), _e("c", 5, "devC")]}
	Fight.remove(f, "c", false, ["b"])
	ok("8. the last one leaves on their turn: a new round, the first one's turn", str(f.cur) == "a" and int(f.round) == 3, [f.cur, f.round])
	f = {"on": true, "round": 2, "cur": "a", "list": [_e("a", 15, "devA"), _e("b", 10), _e("n", null, "devN"), _e("c", 5, "devC")]}
	Fight.remove(f, "a", false, ["b"])
	ok("8. …past a monster that's down and one not rolled, same round", str(f.cur) == "c" and int(f.round) == 2, [f.cur, f.round])

	# ---- 8b. the DM takes the last player out of a waiting fight: it's over ----
	var held_before: int = net.held.size()
	net._fight_apply(me, {"op": "remove", "id": "eri"})
	net._fight_apply(me, {"op": "remove", "id": "jen"})
	ok("8b. room A's last player taken out: its fight is over, not left waiting", net.held.size() == held_before - 1, net.held.size())

	# ---- 4, 7. Speed: Done, the Freeze, and Done counting only those still here ----
	net._fight_apply(me, {"op": "end"})
	net.fight = {}
	net.held = []
	net.peers = {1: _peer("devK", "Kat"), 2: _peer("devL", "Lou")}
	net._walk_apply(me, "speed_on", "")
	net._walk_apply("devK", "pace_done", "")
	ok("4. Speed: done moving, the host stops their moves", not net._may_walk("devK") and net._may_walk("devL"))
	net.peers.erase(2)  # Lou leaves the table
	net._send_players()
	ok("7. Lou left: Kat was the only one still moving and is done, so everyone moves again", not ("devK" in net.pace.done) and net._may_walk("devK"), net.pace)
	net.frozen = true
	net._walk_apply("devK", "pace_done", "")
	ok("4. frozen: no Done from a player", not ("devK" in net.pace.done), net.pace)
	net.frozen = false
	net.peers[2] = _peer("devL", "Lou")  # back: two take turns
	net._walk_apply(me, "on", "")
	net.frozen = true
	var cur_was := str(net.walk.get("cur", ""))
	net._walk_apply(cur_was, "done", "")
	ok("4. frozen: the Turns move isn't passed on by a player", str(net.walk.get("cur", "")) == cur_was)
	net.frozen = false
	net._walk_apply(me, "off", "")
	net._walk_apply(me, "speed_off", "")
	net._walk_apply(me, "off", "")
	ok("5. Turns off with Speed off: Speed stays off (nothing sent for it)", net.pace.is_empty(), net.pace)

	# ---- 2. another room's fight ending leaves this player's things alone ----
	var pc := {"name": "Kai", "identity": {"name": "Kai"}, "maps": [rec]}
	net.ch = pc
	Play.set_condition(pc, "Prone", true)
	net._my_fight_over({"on": true, "id": "fx", "list": [_e("jen", 8, "devJ")]})
	ok("2. Jenna's fight ends: Kai (not in it) is still prone", "Prone" in Play.conditions(pc), Play.conditions(pc))
	net._my_fight_over({"on": true, "id": "fy", "list": [_e("kai", 8, me)]})
	ok("2. …his own fight ending stands him up", not ("Prone" in Play.conditions(pc)), Play.conditions(pc))
	net.ch = dm

	# ---- 5. a phone hears Turns and Speed once, not on every players message ----
	net.role = "guest"
	net.peers = {}
	net._dm = "devD"
	net.dm = "devD"
	var heard := [0]
	net.walk_changed.connect(func(): heard[0] += 1)
	var msg := {"t": "players", "list": [], "dm": "devD", "house": {}, "frozen": false, "walk": {"on": true, "cur": "devK", "n": 7, "seen": ["devK"]}, "pace": {"on": true, "n": 40, "done": []}}
	for i in 3:
		net._guest_message(JSON.parse_string(JSON.stringify(msg)))
	ok("5. the same Turns three times: heard once", heard[0] == 1, heard[0])

	# ---- 11. the table ends: its Turns and Speed go too ----
	net._leave_quietly()
	ok("11. the host gone: no Turns, no Speed", net.walk.is_empty() and net.pace.is_empty() and net.free_turn.is_empty())

	net.role = ""
	net.free()
	print("review3_check: %d failed" % failed)
	quit(1 if failed else 0)
