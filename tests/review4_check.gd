# Antigravity's review of 2026-12-14 (batch 4: the saved fight 4a8b17b, the downsides 817e0e2), its
# ten findings fixed: a phone let go of a fight that's over; the save kept under its fight's map;
# the question gone with the table; Pick it up keeps the History, no dead Undo, old lines quiet;
# the DM's map put up again keeps its players; a waiting phone rolls, taps and sends its conditions;
# the DM's bar fits; aims across fights go; the map reads a new speed; no stripes from another fight.
# godot --headless --path . -s res://tests/review4_check.gd -- OUT_DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const TableNet := preload("res://core/table_net.gd")
const MP := preload("res://core/map_photo.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _said(n: Node, text: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l): return text in str(l.text))

func _peer(dev: String, nm: String, state := "in") -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": state}

func _msgs(out: Array, t := "") -> Array:
	var b := PackedByteArray()
	for x in out:
		b.append_array(x)
	var res := []
	for ln in b.get_string_from_utf8().split("\n", false):
		var j = JSON.parse_string(ln)
		if j is Dictionary and (t == "" or str(j.get("t", "")) == t):
			res.append(j)
	return res

func _tu(net, mv, on_map: bool):
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = mv.t
	tu.net = net
	tu._map = mv if on_map else null
	tu._on_map = on_map
	root.add_child(tu)
	return tu

func _e(id: String, nm: String, init, dev := "") -> Dictionary:
	return {"id": id, "name": nm, "dev": dev, "init": init, "tie": 10, "conds": []}

# The app closed and opened again: nothing of the fight in memory; hosting reads the saves.
func _reopen(net, peers: Dictionary) -> void:
	net.fight = {}
	net.held = []
	net.combat_log = []
	net._came = {}
	if "_fight_map" in net:
		net._fight_map = ""
	net._fight_undo = []
	net.walk = {}
	net.pace = {}
	net.away = {}
	net.alert = {}
	net.peers = peers
	net._fight_offers = net.fights_saved()

func _tok(rec: Dictionary, id: String) -> Dictionary:
	for tk in rec.tokens:
		if str(tk.get("id", "")) == id:
			return tk
	return {}

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var ra := Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(6, 5)))
	var rb := Walls.new_room(Walls.box_pts(Vector2(8, 2), Vector2(12, 5)))
	var toks := [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "jen", "name": "Jenna", "owner": "devJ", "c": 4, "r": 3},
		{"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 2},
		{"id": "bram", "name": "Bram", "owner": "devB", "c": 9, "r": 3}, {"id": "w1", "name": "Wolf", "art": "wolf", "c": 10, "r": 3},
		{"id": "o1", "name": "Orc", "art": "orc", "c": 16, "r": 16}]
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("d.png"))
	var rec := {"map": out.path_join("d.png"), "grid": {"across": 20, "down": 20}, "tokens": toks, "rooms": [ra, rb]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(900, 900)
	for i in 4:
		await process_frame
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "d.png"
	var file: String = net._fight_file()
	DirAccess.remove_absolute(file)
	var me: String = net.device_id()
	var three := func(): return {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna"), 3: _peer("devB", "Bram")}
	var start_a := {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}}
	var start_b := {"op": "start", "ids": ["bram", "w1"], "area": {"room": str(rb.id)}}

	# ---- 1. no fight: a phone let in lets go of the one it kept; the host's No tells every phone ----
	net.peers = {1: _peer("devE", "Eri", "waiting")}
	net.let_in(1, true)
	var f1: Array = _msgs(net.peers[1].out, "fight")
	ok("1. no fight on: a phone let in hears so (it kept one from before the host closed)", f1.size() == 1 and (f1[0].f as Dictionary).is_empty(), f1)
	net._fight_offers = {"d.png": {"fight": {"on": true, "round": 1, "list": [_e("bram", "Bram", 9, "devB")]}}}
	net.peers[2] = _peer("devB", "Bram", "waiting")
	net.let_in(2, true)
	ok("1. …while the host is asked to pick it up: nothing said yet", _msgs(net.peers[2].out, "fight").is_empty())
	net.fight_forget()
	var f1b: Array = _msgs(net.peers[2].out, "fight")
	ok("1. No: every phone lets it go, quietly (no rewards)", f1b.size() == 1 and (f1b[0].f as Dictionary).is_empty() and f1b[0].get("dropped", false) == true
		and _msgs(net.peers[1].out, "fight").size() == 2, f1b)

	# ---- 2. another map shown mid-fight: the save stays under the fight's own map ----
	net.peers = three.call()
	var other := {"at": 1, "fight": {"on": true, "round": 1, "list": [{"id": "x", "name": "Orc"}]}}
	net._fights_write({"other.png": other})
	net._fight_offers = {"other.png": other}  # found at hosting: asked when that map is up
	net._fight_apply(me, start_a)
	net._fight_save()
	net.shared_file = "other.png"  # the DM shows the other map
	net.fight["round"] = 2
	net._fight_save()
	var s2: Dictionary = net.fights_saved()
	ok("2. the other map shown: the fight saved under its own map, the other map's save untouched",
		int(s2.get("d.png", {}).get("fight", {}).get("round", 0)) == 2 and Fight.ids_in(s2.get("other.png", {}).get("fight", {})).has("x") and net._fight_offers.has("other.png"),
		[s2.keys(), s2.get("d.png", {}).get("fight", {}).get("round")])
	net._fight_apply(me, {"op": "end"})
	net._fight_save()
	s2 = net.fights_saved()
	ok("2. …the fight ends while it's shown: the fight's save goes, the other map's stays", not s2.has("d.png") and s2.has("other.png"), s2.keys())
	net.shared_file = "d.png"
	net._fights_write({})

	# ---- 4. Pick it up: the saved History and the lines since; no dead Undo; old lines quiet ----
	_reopen(net, three.call())
	net._fight_apply(me, start_a)
	net.fight["undo_n"] = 1
	net.fight["undo_at"] = Time.get_ticks_msec()
	net.log_put({"k": "fight", "text": "Eri hits the bandit", "at": Time.get_unix_time_from_system()})
	var hit_id := str(net.combat_log[-1].id)
	net._fight_save()
	_reopen(net, three.call())
	net.shared_file = ""
	net.share(rec)  # hosting again, the map up: asked
	net.log_put({"k": "check", "text": "Jenna rolls Perception", "at": Time.get_unix_time_from_system()})  # before the host answered
	net.fight_resume()
	var texts: Array = net.combat_log.map(func(x): return str(x.get("text", "")))
	ok("4. Pick it up: the saved History back, with the line that came first", net.in_fight() and texts.any(func(x): return "Eri hits" in x) and texts.any(func(x): return "Jenna rolls" in x), texts)
	ok("4. …no ‹ Undo from before the app closed", not net.fight.has("undo_n") and not net.fight.has("undo_at"), net.fight.keys())
	var hit: Dictionary = net.log_entry(hit_id)
	ok("4. …its lines came long ago: their effects and sounds don't play again", not hit.is_empty() and net.line_age(hit) > 3600, net.line_age(hit) if not hit.is_empty() else null)
	net._fight_apply(me, {"op": "end"})
	net._fight_save()

	# ---- 8. aims across two fights go ----
	# A. Eri, alone in room A's fight, runs into room B's: the bandit's aim at her goes.
	_reopen(net, three.call())
	var jen: Dictionary = _tok(rec, "jen")
	jen.c = 16
	jen.r = 2  # out of room A for this one
	net._fight_apply(me, {"op": "start", "ids": ["eri", "b1"], "area": {"room": str(ra.id)}})
	net._fight_apply(me, start_b)
	_tok(rec, "b1")["target"] = "eri"
	var eri: Dictionary = _tok(rec, "eri")
	eri.c = 9
	eri.r = 4
	net._send_tokens()
	ok("8. Eri alone ran into room B's fight: hers is over, the bandit no longer aims at her",
		Fight.ids_in(net.fight).has("eri") and net.held.is_empty() and str(_tok(rec, "b1").get("target", "")) == "", [net.held.size(), _tok(rec, "b1").get("target")])
	net._fight_apply(me, {"op": "end"})
	eri.c = 3
	eri.r = 3
	jen.c = 4
	jen.r = 3
	# B. A fight begun with one the other fight's bandit aimed at: that aim goes.
	net._fight_apply(me, start_a)
	_tok(rec, "b1")["target"] = "bram"
	net._fight_apply(me, start_b)
	ok("8. a second fight begun with Bram: the first fight's bandit no longer aims at him", str(_tok(rec, "b1").get("target", "")) == "", _tok(rec, "b1").get("target"))
	# C. Into the fight: the orc joins room B's; the bandit's aim at it goes.
	_tok(rec, "b1")["target"] = "o1"
	net._fight_apply(me, {"op": "join", "id": "o1"})
	ok("8. the orc brought into room B's fight: the bandit no longer aims at it", Fight.ids_in(net.fight).has("o1") and str(_tok(rec, "b1").get("target", "")) == "",
		[Fight.ids_in(net.fight).has("o1"), _tok(rec, "b1").get("target")])

	# ---- 10. the wolf's turn: no danger stripes round those in room A's fight ----
	for e in net.fight.list:
		e["init"] = 20 if str(e.id) == "w1" else 5
	net.fight["round"] = 1
	net.fight["cur"] = "w1"
	mv.monster_turn = {}
	var rz: Array = mv.risk_zones(mv._tokens(), {})
	ok("10. the wolf's turn: stripes round Bram only, not round Eri and Jenna in the other fight", rz.size() == 1, rz.size())

	# ---- 7. the DM's bar with ten in the fight and one waiting: End on screen ----
	for i in 7:
		net.fight.list.append(_e("z%d" % i, "Zombie %d" % i, 3))
	var tu = _tu(net, mv, true)
	tu.force_mode = "bar"
	tu._area = Rect2(0, 0, 700, 900)
	tu._build()
	tu._layout()
	var room: float = tu._area.size.x - 16 * K.S
	# (No waiting fight's chip since the UI audit #17, 2026-12-20: the room's chip on the map has it.)
	ok("7. the bar fits the screen (its faces scroll), End on it",
		tu._tracker.get_combined_minimum_size().x <= room + 0.5 and _said(tu._tracker, "End"),
		[tu._tracker.get_combined_minimum_size().x, room])
	tu.free()
	net._fight_apply(me, {"op": "end"})
	net._fight_apply(me, {"op": "end"})
	net._fight_save()

	# ---- 5. the DM's map put up again (the host closed): Pick it up finds its players ----
	_reopen(net, {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna")})
	var gimg := Image.create(320, 320, false, Image.FORMAT_RGB8)
	var data := Marshalls.raw_to_base64(gimg.save_png_to_buffer())
	var drec := {"file": "g.png", "grid": {"across": 20, "down": 20}, "rooms": [ra, rb], "tokens": [{"id": "bg", "name": "Bandit", "art": "bandit", "c": 5, "r": 2}]}
	net._dm_map({"rec": drec, "data": data})
	var grec: Dictionary = net.host_rec()
	var pids := {}
	for tk in grec.get("tokens", []):
		if str(tk.get("owner", "")) == "devE":
			tk.c = 3
			tk.r = 3
			pids[str(tk.id)] = true
		elif str(tk.get("owner", "")) == "devJ":
			tk.c = 4
			tk.r = 3
			pids[str(tk.id)] = true
	net._fight_apply(me, {"op": "start", "ids": pids.keys() + ["bg"], "area": {"room": str(ra.id)}})
	net._fight_save()
	_reopen(net, {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna")})
	net.shared_file = "d.png"  # hosting again, another map up first
	net._dm_map({"rec": drec, "data": data})
	net.fight_resume()
	var back := Fight.ids_in(net.fight)
	ok("5. the DM put the map up again: Pick it up keeps Eri and Jenna in the fight", net.in_fight() and pids.keys().all(func(x): return back.has(x)) and pids.size() == 2,
		[net.in_fight(), back.keys(), pids.keys()])
	net._fight_apply(me, {"op": "end"})
	net._fight_save()
	net.ch.maps.erase(net.host_rec())
	net.shared_file = "d.png"

	# ---- 3. Stop hosting while asked: the question goes with the table ----
	net.peers = {}
	net.say("fight_saved", "Pick up Bram's fight where it stopped? Round 2, Wolf's turn.")
	net.stop()
	ok("3. Stop hosting while asked: the question goes with the table", str(net.alert.get("kind", "")) != "fight_saved", net.alert)

	# ---- 6. a phone in the waiting fight: asked to roll, its order tappable, its conditions sent ----
	net.role = "guest"
	net.dm = "devD"
	net._dm = "devD"
	net.ch = {"name": "Mira", "identity": {"name": "Mira"}}
	var f_run := {"on": true, "id": "fb", "round": 2, "cur": "w1", "list": [_e("w1", "Wolf", 15), _e("bram", "Bram", 12, "devB")]}
	var f_wait := {"on": true, "id": "fa", "round": 1, "cur": "eri", "list": [_e("eri", "Eri", 14, "devE"), _e("b1", "Bandit", 11), _e("mine", "Mira", null, me)]}
	net._guest_message({"t": "fight", "f": f_run, "held": [f_wait]})
	var tp = _tu(net, mv, false)
	tp.ch = {}
	tp._area = Rect2(0, 0, 900, 900)
	tp._build()
	ok("6. waiting, not rolled yet: still asked for initiative", net.fight_waits() and is_instance_valid(tp._strip) and _said(tp._strip, "Roll for initiative"))
	tp._detail("eri")
	ok("6. a tap on Eri in its own fight's order: her card", tp._pop != null)
	tp.free()
	net._out = []
	net._conds_at = -100000
	net._conds_sent = ""
	net._fight_tick()
	ok("6. …its sheet's conditions go to its fight", _msgs(net._out, "fight_op").any(func(m): return str(m.op.get("op", "")) == "sheet_conds"), _msgs(net._out))
	net._out = []

	# The guest DM: a fight over gives its rewards; one the host said No to doesn't.
	net.ch = dm
	net._dm = me
	net.shared_file = "d.png"
	_tok(rec, "b1")["hp"] = 0
	var gone := {"on": true, "id": "g1", "round": 3, "cur": "eri", "list": [_e("eri", "Eri", 14, "devE"), _e("b1", "Bandit", 11)]}
	net.fight = {}  # the waiting phone's fights above aren't this one's
	net.held = []
	var n0: int = net.rewards().size()
	net._guest_message({"t": "fight", "f": gone.duplicate(true), "held": []})
	net._guest_message({"t": "fight", "f": {}, "held": []})
	var n1: int = net.rewards().size()
	net._guest_message({"t": "fight", "f": gone.duplicate(true), "held": []})
	net._guest_message({"t": "fight", "f": {}, "held": [], "dropped": true})
	ok("1. the guest DM: a fight over, its rewards; the host's No, none", n1 == n0 + 1 and net.rewards().size() == n1, [n0, n1, net.rewards().size()])
	_tok(rec, "b1").erase("hp")

	# ---- 9. the map reads a new speed: a flier's move capped by its flying speed ----
	net.role = ""
	net._dm = ""
	var prec := {"map": out.path_join("d.png"), "table": true, "grid": {"across": 20, "down": 12, "feet": 5},
		"tokens": [{"id": "me", "name": "Bram", "me": true, "c": 2, "r": 2}]}
	var pch := {"name": "Bram", "identity": {"name": "Bram"}, "speeds": {"walk": 30}, "maps": [prec]}
	net.ch = pch
	net.role = "host"
	net.dm = "devD"
	net.shared_file = MP.map_file(prec)
	net.peers = {1: _peer("devD", "The DM")}
	net._walk_apply("devD", "speed_on", "")
	var pv = MapView.new().setup(pch, Themes.get_theme("obsidian"))
	root.add_child(pv)
	pv.size = Vector2(1200, 720)
	for i in 3:
		await process_frame
	ok("9. Speed on: 30 ft to walk", pv.my_feet_left() == 30, pv.my_feet_left())
	pch.speeds["fly"] = 60  # Fly, wings, a Wild Shape
	var tk: Dictionary = prec.tokens[0]
	pv._drop(tk, Vector2i(12, 2))  # 50 ft
	ok("9. …a flying speed of 60 since: a 50 ft move goes, 10 ft left", int(tk.c) == 12 and pv.my_feet_left() == 10, [tk.c, pv.my_feet_left()])
	pv.free()

	DirAccess.remove_absolute(file)
	net.peers = {}
	net.role = ""
	mv.free()
	net.free()
	print("review4_check: %d failed" % failed)
	quit(1 if failed else 0)
