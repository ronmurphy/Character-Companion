# The fight kept on the host's storage (2026-12-14): every change saved under its map; the app
# closed and hosting that map again asks to pick it up; Pick it up brings back both fights, the
# turn, Turns and Speed and the History, and keeps a spot for the players not back yet (else the
# fight saw them gone and ended); a new fight drops the old question; No and a fight that ends
# take the save with them, another map's stays.
# godot --headless --path . -s res://tests/fight_save_check.gd -- OUT_DIR
extends SceneTree

const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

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

# The app closed and opened again: nothing of the fight in memory; hosting reads the saves, and
# the map shared again asks.
func _reopen(net, rec: Dictionary, back: Dictionary) -> void:
	net.fight = {}
	net.held = []
	net.combat_log = []
	net.walk = {}
	net.pace = {}
	net.away = {}
	net.alert = {}
	net.peers = back
	net.shared_file = ""
	net._fight_map = ""  # nothing of the fight in memory
	net._fight_offers = net.fights_saved()  # as host() does
	net.share(rec)

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var ra := Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(6, 5)))
	var rb := Walls.new_room(Walls.box_pts(Vector2(8, 2), Vector2(12, 5)))
	var toks := [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "jen", "name": "Jenna", "owner": "devJ", "c": 4, "r": 3},
		{"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 2},
		{"id": "bram", "name": "Bram", "owner": "devB", "c": 9, "r": 3}, {"id": "w1", "name": "Wolf", "art": "wolf", "c": 10, "r": 3}]
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("fs.png"))
	var rec := {"map": out.path_join("fs.png"), "grid": {"across": 20, "down": 20}, "tokens": toks, "rooms": [ra, rb]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "fs.png"
	var file: String = net._fight_file()
	DirAccess.remove_absolute(file)
	var me: String = net.device_id()
	net.peers = {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna"), 3: _peer("devB", "Bram")}

	# ---- 1. a fight's changes are saved, under its map ----
	net._fight_apply(me, {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}})
	net._fight_apply(me, {"op": "start", "ids": ["bram", "w1"], "area": {"room": str(rb.id)}})
	for e in net.fight.list:
		e["init"] = 12 if str(e.id) == "w1" else 8
	net.fight["round"] = 2
	net.fight["cur"] = "w1"
	net.pace = {"on": true, "n": 40, "done": []}
	net.log_put({"k": "fight", "text": "Bram hits the wolf", "at": Time.get_unix_time_from_system()})
	net._fight_save()
	var saved: Dictionary = net.fights_saved().get("fs.png", {})
	ok("1. saved under its map: round 2, the wolf's turn, the waiting fight, Speed, the History",
		int(saved.get("fight", {}).get("round", 0)) == 2 and str(saved.fight.get("cur", "")) == "w1" and (saved.get("held", []) as Array).size() == 1
		and saved.get("pace", {}).get("on", false) == true and (saved.get("log", []) as Array).any(func(x): return "Bram hits" in str(x.get("text", ""))),
		saved.keys())
	ok("1. read back as whole numbers (JSON gives 2.0)", typeof(saved.fight.round) == TYPE_INT, typeof(saved.fight.round))
	var fight_was: String = JSON.stringify(net.fight)

	# ---- 2. the app closed: hosting that map again asks ----
	_reopen(net, rec, {1: _peer("devE", "Eri")})  # only Eri's phone is back yet
	ok("2. the map shared again: the host is asked", str(net.alert.get("kind", "")) == "fight_saved", net.alert)
	var said := str(net.alert.get("text", ""))
	ok("2. …in plain words: whose fight, the round and the turn, the one waiting",
		"Pick up Bram's fight where it stopped?" in said and "Round 2, Wolf's turn" in said and "1 more fight waiting" in said and not ("Saved" in said), said)

	# ---- 3. while asked, nothing wipes the save ----
	net._send_players()
	net._fight_save()
	ok("3. no fight yet, still asked: the save stays", net.fights_saved().has("fs.png"))
	net.say("back", "Eri is back at the table.", 4)
	net.dismiss()
	net._fight_ask()
	ok("3. another message came and went: asked again", str(net.alert.get("kind", "")) == "fight_saved", net.alert)

	# ---- 4. Pick it up ----
	net.fight_resume()
	ok("4. the fight as it stopped: round 2, the wolf's turn", net.in_fight() and int(net.fight.round) == 2 and str(net.fight.cur) == "w1" and typeof(net.fight.round) == TYPE_INT, [net.fight.get("round"), net.fight.get("cur")])
	ok("4. …room A's fight waiting again", net.held.size() == 1 and Fight.ids_in(net.held[0]).has("eri"), net.held.size())
	ok("4. …Speed and the History back", net.pace.get("on", false) == true and net.combat_log.any(func(x): return "Bram hits" in str(x.get("text", ""))))
	ok("4. …the question gone, saved again", str(net.alert.get("kind", "")) != "fight_saved" and net._fight_offers.is_empty())
	ok("4. Jenna and Bram not back yet: their spot kept (away), Eri's phone is here", net.away.has("devJ") and net.away.has("devB") and not net.away.has("devE"), net.away.keys())
	var fm: Array = _msgs(net.peers[1].out).filter(func(m): return str(m.get("t", "")) == "fight")
	ok("4. Eri's phone hears the fight and the waiting one", fm.size() > 0 and int(fm[-1].f.get("round", 0)) == 2 and (fm[-1].get("held", []) as Array).size() == 1)
	net._fight_follow()
	ok("4. the fight goes on while Bram's phone reconnects (not over: nobody left)", net.in_fight() and Fight.ids_in(net.fight).has("bram") and net.held.size() == 1 and Fight.ids_in(net.held[0]).has("jen"),
		[net.in_fight(), Fight.ids_in(net.fight).keys(), net.held.size()])
	net._fight_save()

	# ---- 5. a new fight while asked: the old question goes, the new fight is saved ----
	_reopen(net, rec, {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna"), 3: _peer("devB", "Bram")})
	ok("5. asked again after another close", str(net.alert.get("kind", "")) == "fight_saved")
	net._fight_apply(me, {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}})
	net._fight_save()
	var s5: Dictionary = net.fights_saved().get("fs.png", {})
	ok("5. the DM started a new fight instead: no question, the new one saved",
		str(net.alert.get("kind", "")) != "fight_saved" and net._fight_offers.is_empty() and Fight.ids_in(s5.get("fight", {})).has("b1") and (s5.get("held", []) as Array).is_empty(),
		[net.alert.get("kind"), Fight.ids_in(s5.get("fight", {})).keys()])

	# ---- 6. the fight ends: its save goes; another map's stays ----
	var all: Dictionary = net.fights_saved()
	all["other.png"] = {"at": 1, "fight": {"on": true, "list": [{"id": "x", "name": "Orc"}], "round": 1}}
	net._fights_write(all)
	net._fight_apply(me, {"op": "end"})
	net._fight_save()
	ok("6. the fight over: its save gone, the other map's kept", not net.fights_saved().has("fs.png") and net.fights_saved().has("other.png"), net.fights_saved().keys())

	# ---- 7. No ----
	net.fight = JSON.parse_string(fight_was)
	net._fight_save()
	_reopen(net, rec, {})
	ok("7. asked about this map's fight, not the other map's", str(net.alert.get("kind", "")) == "fight_saved" and "Bram's fight" in str(net.alert.get("text", "")))
	net.fight_forget()
	ok("7. No: the question gone and the save with it", str(net.alert.get("kind", "")) != "fight_saved" and not net.fights_saved().has("fs.png") and not net.in_fight())

	# ---- 8. one from another night says when ----
	var t8: String = net.fight_back_text({"at": Time.get_unix_time_from_system() - 2 * 86400, "fight": {"on": true, "round": 0, "list": [{"id": "x", "name": "Orc"}]}})
	ok("8. from two days ago: the day and time", " Saved " in t8 and " at " in t8 and "Rolling initiative" in t8, t8)

	DirAccess.remove_absolute(file)
	net.role = ""
	net.free()
	print("fight_save_check: %d failed" % failed)
	quit(1 if failed else 0)
