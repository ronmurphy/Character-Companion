# The party split: more than one fight at once (core/table_net.gd held, ui/fight_chips.gd; the user
# as a DM, 2026-12-13: "the DM needs a way to run multiple combat sessions, in multiple rooms. i would
# suggest alternating, and when a combat is running in more than one place, put a button on the map,
# by the room (This Fight)"; their pick B + A of mockups/shots/app/split-fights-options.jpg; "we have
# had as many as 12 fights, each in a different room ... this does not need to have a max fight code
# limit"). One fight runs, the others wait as they stopped; the DM swaps; a round's end offers the
# next fight; players in a waiting fight wait; a token is in one fight at most.
# godot --headless --path . -s res://tests/split_fights_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const FightChips := preload("res://ui/fight_chips.gd")
const FightPick := preload("res://ui/fight_pick.gd")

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

func _ids(f: Dictionary) -> Array:
	var a: Array = f.get("list", []).map(func(e): return str(e.id))
	a.sort()
	return a

func _logged(net, text: String) -> bool:
	return net.combat_log.any(func(x): return x is Dictionary and text in str(x.get("text", "")))

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	# Room A: squares 2..5 × 2..4; room B: 8..11 × 2..4; a hall between and below.
	var ra := Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(6, 5)))
	var rb := Walls.new_room(Walls.box_pts(Vector2(8, 2), Vector2(12, 5)))
	var toks := [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "jen", "name": "Jenna", "owner": "devJ", "c": 4, "r": 3},
		{"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 2},
		{"id": "bram", "name": "Bram", "owner": "devB", "c": 9, "r": 3}, {"id": "w1", "name": "Wolf", "art": "wolf", "c": 10, "r": 3},
		{"id": "g1", "name": "Goblin", "art": "goblin", "c": 15, "r": 12}]
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("s.png"))
	var rec := {"map": out.path_join("s.png"), "grid": {"across": 20, "down": 20}, "tokens": toks, "rooms": [ra, rb]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(900, 900)
	for i in 4:
		await process_frame
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "s.png"
	net.peers = {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna"), 3: _peer("devB", "Bram")}
	var me: String = net.device_id()

	# ---- two fights: the second waits the first ----
	net._fight_apply(me, {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}})
	var fa := str(net.fight.id)
	ok("a fight in room A", _ids(net.fight) == ["b1", "eri", "jen"] and net.held.is_empty())
	Fight.set_init(net.fight, "eri", 15)
	Fight.set_init(net.fight, "jen", 8)
	net.fight.round = 2
	net.fight.cur = "jen"
	net._fight_apply(me, {"op": "start", "ids": ["bram", "w1", "eri"], "area": {"room": str(rb.id)}})
	ok("Fight! in room B: a fight of its own; Eri, in A's, isn't taken", _ids(net.fight) == ["bram", "w1"], _ids(net.fight))
	ok("room A's fight waits as it stopped: round 2, Jenna's turn", net.held.size() == 1 and str(net.held[0].id) == fa and int(net.held[0].round) == 2 and str(net.held[0].cur) == "jen")
	ok("History: another fight begins", _logged(net, "Another fight begins"))
	ok("the players in the waiting fight can't move; the running one's go by its turns", not net._may_walk("devE") and not net._may_walk("devJ") and net._may_walk(me))
	ok("the players taking turns outside a fight: none of them", net.walk_order() == [me] or not net.walk_order().has("devE"), net.walk_order())
	ok("its name: by its players", Fight.label(net.held[0]) == "Eri and Jenna's fight" and Fight.label(net.fight) == "Bram's fight", [Fight.label(net.held[0]), Fight.label(net.fight)])
	# A player in the waiting fight rolls: it goes to their fight.
	net._fight_apply("devB", {"op": "init", "id": "bram", "total": 11})
	ok("Bram's roll: in his fight (running)", Fight.entry(net.fight, "bram").init == 11)
	net.held[0].list.append(Fight.entry_for({"id": "x9", "name": "Eri's hawk", "owner": "devE"}, me))
	net._fight_apply("devE", {"op": "init", "id": "x9", "total": 4})
	ok("a roll for an entry in the waiting fight: there, not in the running one", Fight.entry(net.held[0], "x9").init == 4 and Fight.entry(net.fight, "x9").is_empty())
	Fight.remove(net.held[0], "x9")

	# ---- the DM swaps ----
	net._fight_apply(me, {"op": "swap", "id": fa})
	ok("This fight: room A's runs again, as it was; room B's waits", str(net.fight.id) == fa and int(net.fight.round) == 2 and str(net.fight.cur) == "jen" and net.held.size() == 1 and _ids(net.held[0]) == ["bram", "w1"])
	ok("History: the DM went to it", _logged(net, "The DM went to Eri and Jenna's fight: round 2, Jenna's turn."))
	net._fight_apply("devE", {"op": "swap", "id": str(net.held[0].id)})
	ok("a player can't swap", str(net.fight.id) == fa)

	# ---- tokens: one fight at most ----
	toks[4].c = 4  # the DM drags the wolf (in B's fight) into room A
	net._fight_follow()
	ok("the wolf in room A: still in B's fight only", Fight.entry(net.fight, "w1").is_empty() and not Fight.entry(net.held[0], "w1").is_empty())
	toks[4].c = 10
	net._fight_apply(me, {"op": "join", "id": "bram"})
	ok("Into the fight for Bram (in the waiting fight): no", Fight.entry(net.fight, "bram").is_empty())
	toks[0].c = 9  # Eri walks from room A into room B
	net._fight_follow()
	ok("Eri walks into room B: out of A's fight, into B's (waiting)", Fight.entry(net.fight, "eri").is_empty() and not Fight.entry(net.held[0], "eri").is_empty(), [_ids(net.fight), _ids(net.held[0])])
	ok("her place in B's fight: waiting for her roll", Fight.entry(net.held[0], "eri").init == null)
	# The DM takes the wolf out of the waiting fight (the hold menu's Out of the fight).
	net._fight_apply(me, {"op": "remove", "id": "w1"})
	ok("Out of the fight on one in the waiting fight: out of that one", Fight.entry(net.held[0], "w1").is_empty() and "w1" in net.held[0].get("out", []))

	# ---- ending: the next one runs; a waiting one its last player left is over ----
	net._fight_apply(me, {"op": "end"})
	ok("End: room B's fight runs now", net.in_fight() and _ids(net.fight) == ["bram", "eri"] and net.held.is_empty(), _ids(net.fight))
	ok("History: which is over, and on to which", _logged(net, "Jenna and Eri's fight is over.") and _logged(net, "On to Bram and Eri's fight"), net.combat_log.map(func(x): return x.get("text", "")))
	# A second fight around the goblin, then everyone walks out of room B: B's ends, the goblin's runs.
	net._fight_apply(me, {"op": "start", "ids": ["g1"], "area": {"box": [14, 11, 3, 3]}})
	ok("a third: the goblin's (no players)", _ids(net.fight) == ["g1"] and net.held.size() == 1)
	toks[0].c = 16
	toks[0].r = 16
	toks[3].c = 16
	toks[3].r = 17
	net._fight_follow()
	ok("the last players walk out of the waiting fight: it's over", net.held.is_empty() and _ids(net.fight) == ["g1"] and _logged(net, "Nobody's left in Eri and Bram's fight"), [net.held.size(), net.combat_log.map(func(x): return x.get("text", "")).slice(-3)])
	net._fight_apply(me, {"op": "end"})
	ok("the last fight ends: no fight, none waiting", not net.in_fight() and net.held.is_empty())

	# ---- no limit: 13 fights ----
	var many := []
	for k in 13:
		many.append({"id": "m%d" % k, "name": "Goblin", "art": "goblin", "c": k, "r": 18})
	rec.tokens = many
	for k in 13:
		net._fight_apply(me, {"op": "start", "ids": ["m%d" % k], "area": {"box": [k, 18, 1, 1]}})
	ok("13 fights at once: one runs, 12 wait", net.in_fight() and net.held.size() == 12 and _ids(net.fight) == ["m12"])
	net._fight_apply(me, {"op": "swap", "id": str(net.held[0].id)})
	ok("and the DM can go to the first", _ids(net.fight) == ["m0"] and net.held.size() == 12 and _ids(net.held[-1]) == ["m12"])
	for k in 13:
		net._fight_apply(me, {"op": "end"})
	ok("each ended in turn: none left", not net.in_fight() and net.held.is_empty())

	# ---- the DM's map: a chip by each room, a tap swaps; the round's end ----
	rec.tokens = toks
	toks[0].c = 3
	toks[0].r = 3
	toks[3].c = 9
	toks[3].r = 3
	net._fight_apply(me, {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}})
	fa = str(net.fight.id)
	net.fight.round = 1
	net._fight_apply(me, {"op": "start", "ids": ["bram", "w1"], "area": {"room": str(rb.id)}})
	var fb := str(net.fight.id)
	net.fight.round = 1
	ok("the map: two chips", FightChips.fights(mv).size() == 2)
	var placed: Array = FightChips.placed(mv)
	var r_held: Rect2 = placed[1][1] if placed.size() > 1 else Rect2()
	ok("a tap on the waiting fight's chip finds it", FightChips.at(mv, r_held.get_center()) == fa)
	# The UI audit #17 (the user's pick D, 2026-12-20): zoomed in, with both rooms off screen, their
	# chips wait at the map's edge, in sight and apart, each with an arrow; a tap still goes there.
	var keep_off: Vector2 = mv._off
	mv._off = Vector2(4000, 4000)  # the map far down and right: every room off screen
	var area: Rect2 = mv._view_area()
	var edge: Array = FightChips.placed(mv)
	ok("UI audit #17: rooms off screen: their chips at the edge, apart, arrows down and right", edge.size() == 2
		and edge.all(func(it): return area.encloses(it[1]) and (it[2] as Vector2).x > 0 and (it[2] as Vector2).y > 0)
		and not (edge[0][1] as Rect2).intersects(edge[1][1]), edge.map(func(it): return [it[1], it[2]]))
	ok("UI audit #17: …a tap on the waiting one's edge chip finds it", edge.size() == 2 and FightChips.at(mv, (edge[1][1] as Rect2).get_center()) == fa)
	mv._off = keep_off
	FightChips.tap(mv, FightChips.at(mv, r_held.get_center()))
	ok("…and goes there", str(net.fight.id) == fa and str(net.held[0].id) == fb)
	FightChips.tap(mv, str(net.fight.id))
	var sw: Control = mv.find_child("SwapRounds", true, false)
	ok("the running chip: its card, Swap each round on", sw != null and net.swap_rounds)
	mv._close_pop()
	# Fight! with both on: those in a fight can't be picked.
	mv._fight_pick()
	var pl = mv.area_place
	ok("Fight! again: only the goblin can be picked", pl != null and pl._choosable().map(func(tk): return str(tk.id)) == ["g1"], pl._choosable().map(func(tk): return str(tk.id)) if pl != null else null)
	pl._finish()
	await process_frame
	# The round ends: the next fight's round.
	FightChips.watch(mv)
	net.fight.round = 2
	FightChips.watch(mv)
	var card: Control = mv.find_child("RoundOver", true, false)
	ok("round 1 over here: the card, the next fight named", card != null and _said(card, "Round 1 is over here.") and _said(card, "Next: Bram's fight, round 1."))
	# The review, 2026-12-14: a map refresh during the countdown, and the DM's Undo.
	mv._refresh_body()
	await process_frame
	ok("12. a map refresh during the countdown keeps the card", mv.find_child("RoundOver", true, false) != null)
	net.fight.round = 1  # Undo takes the round back
	FightChips.watch(mv)
	await process_frame
	ok("12. Undo: the round back, the card goes (no swap when it runs out)", mv.find_child("RoundOver", true, false) == null)
	net.fight.round = 2
	FightChips.watch(mv)
	card = mv.find_child("RoundOver", true, false)
	tap(card.find_child("RoundStay", true, false))
	await process_frame
	ok("Stay here: the card goes, the fight stays", mv.find_child("RoundOver", true, false) == null and str(net.fight.id) == fa)
	net.fight.round = 3
	FightChips.watch(mv)
	card = mv.find_child("RoundOver", true, false)
	tap(card.find_child("RoundGo", true, false))
	await process_frame
	ok("Go: to the next fight", str(net.fight.id) == fb and mv.find_child("RoundOver", true, false) == null)

	# ---- who to attack: only those in its own fight (the user, 2026-12-13: Ivo's "Who is it
	# attacking?" listed Eri, fighting in another room) ----
	ok("fighting elsewhere: the wolf's are room A's", net.elsewhere_ids("w1").has("eri") and net.elsewhere_ids("w1").has("b1") and not net.elsewhere_ids("w1").has("bram"))
	ok("…the bandit's are room B's; a token in no fight: none", net.elsewhere_ids("b1").has("bram") and not net.elsewhere_ids("b1").has("jen") and net.elsewhere_ids("g1").is_empty())
	net.fight.cur = "w1"
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = mv.t
	tu.net = net
	tu._map = mv
	tu._on_map = true
	root.add_child(tu)
	# Its name chips (ui/dm_card.gd target_chips: the one picker, in the turn list and on its card,
	# since the UI audit #1, 2026-12-20).
	var DmC = load("res://ui/dm_card.gd")
	var arows: Control = DmC.target_chips(mv, tu._monster_now().tk, Callable())
	tu.add_child(arows)
	# Faces only since the user's pick D (2026-12-20): each chip is named Target_<who>.
	var has := func(n: Node, who: String) -> bool: return n.find_child("Target_" + who, true, false) != null
	ok("the wolf's chips: Bram, not Eri or Jenna", has.call(arows, "Bram") and not has.call(arows, "Eri") and not has.call(arows, "Jenna"))
	tu.free()
	var bchips: Control = DmC.target_chips(mv, toks[2], Callable())  # the bandit, in room A's (waiting) fight
	root.add_child(bchips)
	ok("the bandit's chips: Eri and Jenna, not Bram", has.call(bchips, "Eri") and has.call(bchips, "Jenna") and not has.call(bchips, "Bram"))
	bchips.free()
	mv._sel = -1
	toks[3].owner = me  # Bram's player picks a target: room B's wolf, not room A's bandit
	var tp = load("res://ui/target_pick.gd").new()
	var tp_ok: bool = tp.setup(self, mv.t, "Longsword", 5)
	ok("a player's Who are you attacking?: the wolf, not the bandit", tp_ok and _said(tp, "Wolf") and not _said(tp, "Bandit"))
	tp.free()
	toks[3].owner = "devB"
	net.swap_rounds = false
	net.fight.round = 2
	FightChips.watch(mv)
	ok("Swap each round off: no card", mv.find_child("RoundOver", true, false) == null)
	net.swap_rounds = true

	# ---- End with another fight waiting (the UI audit #8, 2026-12-20): its targets go, the other's stay ----
	for x in toks:
		if str(x.id) == "w1":
			x["target"] = "bram"
		if str(x.id) == "b1":
			x["target"] = "eri"
	var keep_run: Dictionary = net.fight.duplicate(true)
	var keep_held: Array = net.held.duplicate(true)
	var tu8 = load("res://ui/turn_ui.gd").new()
	tu8.t = mv.t
	tu8.net = net
	tu8._map = mv
	tu8._on_map = true
	root.add_child(tu8)
	var w1_in: bool = Fight.ids_in(net.fight).has("w1") and not Fight.ids_in(net.fight).has("b1")
	tu8._end_now(false)
	var tg := func(id: String) -> String:
		for x in toks:
			if str(x.id) == id:
				return str(x.get("target", ""))
		return "?"
	ok("UI audit #8: End on the wolf's fight: the wolf's target gone, the bandit's (the waiting fight) kept", w1_in and tg.call("w1") == "" and tg.call("b1") == "eri", [w1_in, tg.call("w1"), tg.call("b1")])
	tu8.free()
	net.fight = keep_run
	net.held = keep_held
	for x in toks:
		x.erase("target")
	# The party split with one fight only (the user's test, 2026-12-20): Bram and the wolf fight, Eri
	# and Jenna are in no fight. The wolf's faces: Bram only.
	var one_held: Array = net.held
	net.held = []
	net.fight = keep_run if Fight.ids_in(keep_run).has("w1") else keep_held[0]
	var one: Control = DmC.target_chips(mv, toks.filter(func(x): return str(x.id) == "w1")[0], Callable())
	root.add_child(one)
	ok("one fight, the others in none: the wolf's faces are Bram only", has.call(one, "Bram") and not has.call(one, "Eri") and not has.call(one, "Jenna"))
	one.free()
	# …and Bram's "Who are you attacking?": the wolf, not the bandit or the goblin, in no fight now
	# (the user's test, 2026-12-20: Bee's list had every bandit on the map).
	toks[3].owner = me
	var tp1 = load("res://ui/target_pick.gd").new()
	var tp1_ok: bool = tp1.setup(self, mv.t, "Longsword", 5)
	ok("one fight: Bram's Who are you attacking? is the wolf only, not those in no fight", tp1_ok and _said(tp1, "Wolf") and not _said(tp1, "Bandit") and not _said(tp1, "Goblin"))
	tp1.free()
	toks[3].owner = "devB"
	net.fight = keep_run
	net.held = one_held

	# ---- a player's phone in the waiting fight ----
	var f_run: Dictionary = net.fight.duplicate(true)
	var f_wait: Dictionary = net.held[0].duplicate(true)
	net.fight = {}
	net.held = []
	net.peers = {}
	net.role = "guest"
	f_wait.list.append({"id": "mine", "name": "Me", "dev": me, "init": 9, "tie": 10, "conds": []})
	net.dm = "devD"
	net._guest_message({"t": "fight", "f": f_run, "held": [f_wait]})
	ok("a phone in the waiting fight: it waits, and is told", net.fight_waits() and str(net.alert.get("kind", "")) == "fight_wait")
	ok("its moves and actions wait", net.act_block("move") == "Your fight waits: the DM is with the others." and net.act_block("attack") != "")
	net._guest_message({"t": "fight", "f": f_wait, "held": [f_run]})
	ok("the DM comes back to it: told, and no longer waiting", not net.fight_waits() and str(net.alert.get("kind", "")) == "fight_back")
	net._guest_message({"t": "fight", "f": {}, "held": []})
	ok("every fight over: none waiting", not net.in_fight() and net.held.is_empty())
	net.role = ""
	mv.free()
	net.free()
	print("split_fights_check: %d failed" % failed)
	quit(1 if failed else 0)

func _said(n: Node, text: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l): return text in str(l.text))
