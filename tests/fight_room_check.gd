# A fight in one room (the user as a DM, 2026-12-13: "the dm should pick the room, then roll for the
# player and the enemies in that room"; my pick A of mockups/shots/app/fight-room-options.jpg):
# Fight! opens ui/fight_pick.gd; a tap in a room ticks who's in it, a tap on a token adds or takes it
# out, Whole map ticks everyone; Roll initiative starts the fight with them (core/fight.gd start).
# Whoever comes into the room later joins, those the DM left out stay out (follow_tokens), and the
# DM's hold menu has Into the fight / Out of the fight.
# godot --headless --path . -s res://tests/fight_room_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const Rewards := preload("res://core/rewards.gd")
const FightPick := preload("res://ui/fight_pick.gd")
const EncPlace := preload("res://ui/enc_place.gd")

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

func _toks() -> Array:
	# Room A: squares 2..5 × 2..4; room B next door: 6..9 × 2..4.
	return [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3},
		{"id": "jen", "name": "Jenna", "owner": "devJ", "c": 4, "r": 4},
		{"id": "b1", "name": "Kenny (Bandit)", "art": "bandit", "c": 5, "r": 2},
		{"id": "w1", "name": "Wolf", "art": "wolf", "c": 8, "r": 3},
		{"id": "bram", "name": "Bram", "owner": "devB", "c": 7, "r": 4}]

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var ra := Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(6, 5)))
	var rb := Walls.new_room(Walls.box_pts(Vector2(6, 2), Vector2(10, 5)))
	var rooms := [ra, rb]
	var area := {"room": str(ra.id)}
	var inside := func(tk): return Fight.in_area(area, rooms, tk)

	# ---- core/fight.gd ----
	var toks := _toks()
	ok("in the room: Eri, Jenna, the bandit; not the wolf or Bram next door", toks.filter(func(tk): return inside.call(tk)).map(func(tk): return tk.id) == ["eri", "jen", "b1"])
	ok("a box: its squares", Fight.in_area({"box": [6, 2, 4, 3]}, rooms, toks[3]) and not Fight.in_area({"box": [6, 2, 4, 3]}, rooms, toks[0]))
	ok("a Large token: by its middle", Fight.in_area(area, rooms, {"art": "ogre", "c": 4, "r": 3}) and not Fight.in_area(area, rooms, {"art": "ogre", "c": 6, "r": 3}), [Fight.in_area(area, rooms, {"art": "ogre", "c": 4, "r": 3}), load("res://core/monsters.gd").token_size({"art": "ogre"})])
	var f := Fight.start(toks, "host", ["eri", "b1"], area, ["jen"])
	ok("start: only those picked", _ids(f) == ["b1", "eri"], _ids(f))
	ok("start: the bandit rolled, Eri waits for hers", Fight.entry(f, "b1").init != null and Fight.entry(f, "eri").init == null)
	ok("start: the room and who was left out kept", f.get("area") == area and f.get("out") == ["jen"])
	ok("the next move: nobody outside joins, nor Jenna (left out)", not Fight.follow_tokens(f, toks, "host", inside) and _ids(f) == ["b1", "eri"], _ids(f))
	toks[4].c = 3  # Bram walks in
	toks[3].c = 4  # and the wolf
	ok("Bram and the wolf come into the room: both join", Fight.follow_tokens(f, toks, "host", inside) and _ids(f) == ["b1", "bram", "eri", "w1"], _ids(f))
	ok("the wolf rolled as it joined; Bram is asked", Fight.entry(f, "w1").init != null and Fight.entry(f, "bram").init == null)
	toks[3].c = 12  # the wolf runs off: still in the fight
	ok("one in the fight leaves the room: still in it", not Fight.follow_tokens(f, toks, "host", inside) and Fight.entry(f, "w1").size() > 0)
	toks.append({"id": "b2", "name": "Bandit", "art": "bandit", "c": 12, "r": 9, "join_as": "b1"})
	ok("a copy of the bandit, outside the room: joins with it", Fight.follow_tokens(f, toks, "host", inside) and Fight.entry(f, "b2").get("with", "") == "b1")
	toks.append({"id": "g1", "name": "Goblin", "art": "goblin", "c": 15, "r": 15})
	ok("a goblin put down far off: not in it", not Fight.follow_tokens(f, toks, "host", inside) and Fight.entry(f, "g1").is_empty())
	Fight.remove(f, "b1", true)
	ok("the DM takes the bandit out: it stays out", not Fight.follow_tokens(f, toks, "host", inside) and Fight.entry(f, "b1").is_empty())
	var gone := toks.filter(func(tk): return tk.id != "eri")
	Fight.follow_tokens(f, gone, "host", inside)
	ok("Eri leaves the table: out of the turns", Fight.entry(f, "eri").is_empty())
	ok("back at the table, in the room: she joins again", Fight.follow_tokens(f, toks, "host", inside) and not Fight.entry(f, "eri").is_empty())
	var fw := Fight.start(_toks(), "host")
	var more := _toks()
	more.append({"id": "g2", "name": "Goblin", "art": "goblin", "c": 15, "r": 15})
	ok("the whole map (as before): everyone, and anyone put down joins", _ids(fw).size() == 5 and Fight.follow_tokens(fw, more, "host", inside) and not Fight.entry(fw, "g2").is_empty())
	# Walking out of the room (the user as a DM, 2026-12-13: "i just moved jenna, by her map, out of the
	# room the fight was happening in. she should have left the combat, and with no players in a room,
	# then combat should have stopped for the enemies").
	var tw := _toks()
	var fo := Fight.start(tw, "host", ["eri", "jen", "b1", "bram"], area, [], inside)
	ok("start: those standing in the room marked in it; Bram, put in from next door, not", Fight.entry(fo, "jen").get("inside", false) and not Fight.entry(fo, "bram").get("inside", false))
	Fight.set_init(fo, "jen", 15)
	Fight.set_init(fo, "eri", 9)
	fo.round = 1
	fo.cur = "jen"
	tw[1].c = 12  # Jenna walks out on her turn, her first move
	var left := []
	ok("Jenna walks out of the room: out of the fight", Fight.follow_tokens(fo, tw, "host", inside, left) and Fight.entry(fo, "jen").is_empty() and left.size() == 1 and str(left[0].id) == "jen", _ids(fo))
	ok("her turn passes on", str(fo.cur) != "jen" and str(fo.cur) != "", fo.cur)
	# On her own turn she stays until it ends (the user's pick A, 2026-12-29: a horse's Dash took a rider out mid-turn).
	var fr := Fight.start(_toks(), "host", ["eri", "jen", "b1"], area, [], inside)
	for k in [["jen", 15], ["eri", 9]]:
		Fight.set_init(fr, k[0], k[1])
	fr.round = 1
	fr.cur = "jen"
	left = []
	var follow := func() -> bool: return Fight.follow_tokens(fr, tw, "host", inside, left, {}, [], "each", str(fr.cur))
	ok("on her turn: still in it, marked as outside", follow.call() and Fight.entry(fr, "jen").get("off", false) and left.is_empty() and str(fr.cur) == "jen", Fight.entry(fr, "jen"))
	ok("…said once", not follow.call())
	tw[1].c = 4
	ok("…back in before it ends: the mark is gone", follow.call() and not Fight.entry(fr, "jen").has("off"))
	tw[1].c = 12
	follow.call()
	Fight.next(fr)
	ok("…outside when it's over: out", follow.call() and Fight.entry(fr, "jen").is_empty() and left.size() == 1 and not left[0].has("off"), left)
	ok("Bram, next door all along, stays in it; players still in", not Fight.entry(fo, "bram").is_empty() and Fight.has_players(fo))
	ok("the rewards still count her", Rewards.from_fight(fo, [], tw, 0.0).who.any(func(w): return str(w.dev) == "devJ"))
	tw[1].c = 4  # back in
	ok("back into the room: in again, her initiative kept", Fight.follow_tokens(fo, tw, "host", inside) and Fight.entry(fo, "jen").get("init") == 15 and fo.get("went", []).is_empty())
	tw[2].c = 12  # the bandit chases out: a monster stays
	ok("a monster leaving the room: still in it", not Fight.follow_tokens(fo, tw, "host", inside) and not Fight.entry(fo, "b1").is_empty())
	for k in [0, 1, 4]:
		tw[k].c = 3  # Bram comes in, so he leaves when he goes
	Fight.follow_tokens(fo, tw, "host", inside)
	for k in [0, 1, 4]:
		tw[k].c = 14
	Fight.follow_tokens(fo, tw, "host", inside)
	ok("all the players walk out: only the bandit left", not Fight.has_players(fo) and _ids(fo) == ["b1"], _ids(fo))

	# ---- Fight! on the DM's map ----
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("f.png"))
	var rec := {"map": out.path_join("f.png"), "grid": {"across": 20, "down": 20}, "tokens": _toks(), "rooms": [ra, rb]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(900, 900)
	for i in 4:
		await process_frame
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	# The table menu, not at a table: nothing left behind when it closes (an empty box, replaced by the
	# list of tables, stayed until the app closed: the laptop's console, 2026-12-21, "leaked at exit").
	var roots := func() -> int:
		return Node.get_orphan_node_ids().filter(func(id): return instance_from_id(id) != null and instance_from_id(id).get_parent() == null and instance_from_id(id) != mv._picker).size()
	var orphans: int = roots.call()
	mv._table_menu()
	mv._close_pop()
	await process_frame
	await process_frame
	ok("the table menu off a table: nothing left behind", roots.call() == orphans, roots.call() - orphans)
	mv._fight_pick()
	var pl = mv.area_place
	ok("Fight!: the picker over the map, not a fight yet", pl != null and pl.get_script() == FightPick and pl.find_child("FightBar", true, false) != null and not net.in_fight())
	ok("rooms drawn: nobody ticked yet, Where's the fight?", pl.picked.is_empty() and _said(pl, "Where's the fight?"))
	tap(pl.find_child("BtnRollinitiative", true, false))
	ok("Roll initiative with nobody: nothing", not net.in_fight() and mv.area_place == pl)
	var mid: Vector2 = EncPlace._to_screen(mv, Vector2(3.5, 2.5))
	pl.press(mid)
	pl.release(mid)
	ok("a tap in room A: Eri, Jenna and the bandit ticked", _sorted(pl.picked.keys()) == ["b1", "eri", "jen"], pl.picked.keys())
	ok("the bar: 3 in it, who", _said(pl, "The fight: 3 in it") and _said(pl, "Eri, Jenna, Bandit"))
	var at := func(id: String) -> Vector2:
		var ts: Array = mv._tokens()
		for i in ts.size():
			if ts[i].id == id:
				return mv._token_pos(i, ts[i], {})
		return Vector2.ZERO
	for id in ["w1", "jen"]:
		pl.press(at.call(id))
		pl.release(at.call(id))
	ok("a tap on the wolf next door adds it; on Jenna takes her out", _sorted(pl.picked.keys()) == ["b1", "eri", "w1"], pl.picked.keys())
	await process_frame
	tap(pl.find_child("BtnRollinitiative", true, false))
	await process_frame
	ok("Roll initiative: the fight, with those three", net.in_fight() and _ids(net.fight) == ["b1", "eri", "w1"], _ids(net.fight))
	ok("its room kept, Jenna left out; the picker gone", net.fight.get("area") == {"room": str(ra.id)} and net.fight.get("out") == ["jen"] and mv.area_place == null, [net.fight.get("area"), net.fight.get("out")])
	# The DM's hold menu: Bram (outside) into the fight, the wolf out of it.
	var MapMenu = load("res://ui/map_menu.gd")
	MapMenu.open(mv, at.call("bram"))
	ok("hold Bram: Add to the fight", _menu_row(mv, "Add to the fight") != null)
	tap(_menu_row(mv, "Add to the fight"))
	await process_frame
	ok("Into the fight: Bram in it, waiting for his roll", not Fight.entry(net.fight, "bram").is_empty() and Fight.entry(net.fight, "bram").init == null)
	mv._close_pop()
	MapMenu.open(mv, at.call("w1"))
	ok("hold the wolf: Take out of the fight", _menu_row(mv, "Take out of the fight") != null)
	ok("UI audit #4: no Open its card in the DM's hold menu (a tap, or its row, opens it)", _menu_row(mv, "Open its card") == null)
	tap(_menu_row(mv, "Take out of the fight"))
	await process_frame
	ok("Out of the fight: gone from the turns, and stays out", Fight.entry(net.fight, "w1").is_empty() and "w1" in net.fight.get("out", []))
	mv._close_pop()
	net.fight_op({"op": "end"})
	# Whole map.
	mv._fight_pick()
	pl = mv.area_place
	tap(pl.find_child("BtnWholemap", true, false))
	await process_frame  # the bar made again (the old one goes at the frame's end)
	ok("Whole map: everyone ticked", pl.picked.size() == 5 and pl.find_child("BtnWholemap", true, false) == null)
	tap(pl.find_child("BtnRollinitiative", true, false))
	await process_frame
	ok("Roll initiative: everyone, no room kept (as before)", _ids(net.fight).size() == 5 and not net.fight.has("area") and not net.fight.has("out"), net.fight.keys())
	net.fight_op({"op": "end"})
	# A box dragged across room B.
	mv._fight_pick()
	pl = mv.area_place
	pl.press(EncPlace._to_screen(mv, Vector2(6.2, 2.2)))
	pl.drag(EncPlace._to_screen(mv, Vector2(9.8, 4.8)))
	pl.release(EncPlace._to_screen(mv, Vector2(9.8, 4.8)))
	ok("a box over room B: the wolf and Bram", _sorted(pl.picked.keys()) == ["bram", "w1"], pl.picked.keys())
	# Another map shown: the picker closes.
	pl._finish()
	await process_frame
	# Something else being placed (an area spell): Fight! says so.
	var other := Control.new()
	mv.add_child(other)
	mv.area_place = other
	ok("an area spell being placed: Fight! waits", FightPick.open(mv) == null and mv.area_place == other)
	mv.area_place = null
	other.free()
	# A map without rooms: everyone ticked from the start, one tap more than before.
	rec.erase("rooms")
	mv._fight_pick()
	pl = mv.area_place
	ok("no rooms: everyone ticked, Roll initiative ready", pl.picked.size() == 5 and pl.find_child("BtnWholemap", true, false) == null)
	pl._finish()
	await process_frame
	rec["rooms"] = [ra, rb]
	# An encounter's placer open: Fight! takes its place (and the other way round).
	rec["encounters"] = [{"id": "x", "name": "Ambush", "who": [{"key": "bandit", "ed": "", "n": 1}], "room": "", "box": [], "in": false}]
	var ep = EncPlace.start(mv, "x")
	mv._fight_pick()
	ok("an encounter being placed, then Fight!: the fight's picker", mv.area_place != ep and mv.area_place.get_script() == FightPick)
	ep = EncPlace.start(mv, "x")
	ok("and back: the encounter's", ep != null and mv.area_place == ep)
	ep._finish()

	# ---- the host: someone walks into the room ----
	net.fight = {}
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "f.png"
	var mons := [{"id": "b1", "name": "Bandit", "art": "bandit", "c": 3, "r": 3}, {"id": "w1", "name": "Wolf", "art": "wolf", "c": 8, "r": 3}]
	rec.tokens = mons
	net._fight_apply(net.device_id(), {"op": "start", "ids": ["b1"], "area": {"room": str(ra.id), "junk": 1}, "out": []})
	ok("the host: a fight in room A, the bandit", _ids(net.fight) == ["b1"] and net.fight.get("area") == {"room": str(ra.id)}, [_ids(net.fight), net.fight.get("area")])
	net._fight_follow()
	ok("the host: the wolf next door stays out", _ids(net.fight) == ["b1"])
	mons[1].c = 4
	net._fight_follow()
	ok("the host: the wolf walks in, and joins", _ids(net.fight) == ["b1", "w1"], _ids(net.fight))
	net._fight_apply(net.device_id(), {"op": "end"})
	net._fight_apply(net.device_id(), {"op": "start", "ids": ["b1"], "area": {"box": [1, 2, "x", -5]}})
	ok("a box from a message: whole numbers, none below 0", net.fight.get("area") == {"box": [1, 2, 0, 0]}, net.fight.get("area"))
	# The host: Jenna walks out, then Eri: the fight is over.
	var people := [{"id": "jen", "name": "Jenna", "owner": "devJ", "c": 3, "r": 3}, {"id": "eri", "name": "Eri", "owner": "devE", "c": 4, "r": 3},
		{"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 3}]
	rec.tokens = people
	for k in 2:
		net.peers[k + 1] = {"tcp": null, "out": [], "device": ["devJ", "devE"][k], "name": "phone", "char": ["Jenna", "Eri"][k], "state": "in"}
	net._fight_apply(net.device_id(), {"op": "end"})
	net._fight_apply(net.device_id(), {"op": "start", "ids": ["jen", "eri", "b1"], "area": {"room": str(ra.id)}})
	ok("the host's start: those in the room marked in it", Fight.entry(net.fight, "jen").get("inside", false) and Fight.entry(net.fight, "eri").get("inside", false))
	Fight.set_init(net.fight, "jen", 15)
	Fight.set_init(net.fight, "eri", 9)
	net.fight.round = 1
	net.fight.cur = "jen"
	people[0].c = 12
	net._fight_follow()
	ok("the host: Jenna rides out on her turn: still hers", net.in_fight() and str(net.fight.cur) == "jen" and Fight.entry(net.fight, "jen").get("off", false) and not _logged(net, "Jenna walked out of the fight."), [_ids(net.fight), net.fight.cur])
	net._fight_apply("devJ", {"op": "next"})
	ok("…her End turn: out, and the next one's turn", net.in_fight() and Fight.entry(net.fight, "jen").is_empty() and str(net.fight.cur) not in ["jen", ""], [_ids(net.fight), net.fight.cur])
	ok("History: Jenna walked out, and whose turn", _logged(net, "Jenna walked out of the fight.") and _logged(net, "'s turn."))
	net._fight_apply(net.device_id(), {"op": "undo_next"})
	ok("the DM's Back: her turn again, though she's outside", str(net.fight.cur) == "jen" and Fight.entry(net.fight, "jen").get("off", false), [_ids(net.fight), net.fight.cur])
	net._fight_follow()
	ok("…and she keeps it", str(net.fight.cur) == "jen")
	net._fight_apply("devJ", {"op": "next"})
	ok("…until she ends it", Fight.entry(net.fight, "jen").is_empty() and str(net.fight.cur) not in ["jen", ""], [_ids(net.fight), net.fight.cur])
	net._fight_apply(net.device_id(), {"op": "set_turn", "id": "b1"})
	people[1].c = 12
	net.peers[2].out.clear()
	net._fight_follow()
	ok("the last player walks out: the fight is over for the bandit", not net.in_fight() and _logged(net, "Nobody's left in the fight: it's over."))
	var last := ""
	for b in net.peers[2].out:
		last += b.get_string_from_utf8() if b is PackedByteArray else JSON.stringify(b)
	ok("…and their phone hears it was their walking out", "\"over\":[\"devE\"]" in last.replace(" ", ""), last.left(400))
	# Alone, on a horse (the user's ride, 2026-12-29): out of the area on their turn, the fight goes on till End turn.
	people[1].c = 4
	net._fight_apply(net.device_id(), {"op": "start", "ids": ["eri", "b1"], "area": {"room": str(ra.id)}})
	Fight.set_init(net.fight, "eri", 9)
	net.fight.round = 1
	net.fight.cur = "eri"
	people[1].c = 16
	net._fight_follow()
	ok("alone, riding out on her turn: the fight goes on, still her turn", net.in_fight() and str(net.fight.cur) == "eri", net.fight.get("cur"))
	net.peers[2].out.clear()
	net._fight_apply("devE", {"op": "next"})
	last = ""
	for b in net.peers[2].out:
		last += b.get_string_from_utf8() if b is PackedByteArray else JSON.stringify(b)
	ok("…her End turn: over, and her phone hears why", not net.in_fight() and "\"over\":[\"devE\"]" in last.replace(" ", ""), last.left(400))
	# The last one fighting: her End turn gives the turn back to herself, and takes her out all the same (the review,
	# 2026-12-29: rounds 2, 3 and 4, still her turn, out in the corridor).
	people[1].c = 4
	people[2]["hp"] = 0
	people[2]["hp_max"] = 11
	net._fight_apply(net.device_id(), {"op": "start", "ids": ["eri", "b1"], "area": {"room": str(ra.id)}})
	Fight.set_init(net.fight, "eri", 9)
	net.fight.round = 1
	net.fight.cur = "eri"
	people[1].c = 16
	net._fight_follow()
	ok("the bandit down, she walks out on her turn: still in it", net.in_fight() and net._down_ids() == ["b1"], [net._down_ids(), net.fight])
	net._fight_apply("devE", {"op": "next"})
	ok("…her End turn, with nobody else to go: out, and it's over", not net.in_fight(), net.fight)
	people[2].erase("hp")
	people[2].erase("hp_max")
	# Outside on her turn: another fight looked at, or the DM's Back, isn't her turn's end.
	people[1].c = 4
	people[0].c = 3
	var wolf := {"id": "w9", "name": "Wolf", "art": "wolf", "c": 8, "r": 3}
	people.append(wolf)
	net._fight_apply(net.device_id(), {"op": "start", "ids": ["w9"], "area": {"room": str(rb.id)}})
	var first := str(net.fight.id)
	net._fight_apply(net.device_id(), {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}})
	var hers := str(net.fight.id)
	for k in [["jen", 15], ["eri", 9], ["b1", 3]]:
		Fight.set_init(net.fight, k[0], k[1])
	net.fight.round = 1
	net.fight.cur = "jen"
	net._fight_apply("devJ", {"op": "next"})
	people[1].c = 16
	net._fight_follow()
	net._fight_apply(net.device_id(), {"op": "swap", "id": first})
	net._fight_follow()
	ok("the DM looks at another fight: hers waits, she's in it", net.held.size() == 1 and not Fight.entry(net.held[0], "eri").is_empty(), net.held)
	net._fight_apply(net.device_id(), {"op": "swap", "id": hers})
	ok("…and back: still her turn", str(net.fight.cur) == "eri" and Fight.entry(net.fight, "eri").get("off", false), net.fight.get("cur"))
	net._fight_undo = []
	net.fight.cur = "jen"
	net._fight_apply("devJ", {"op": "next"})
	net._fight_apply(net.device_id(), {"op": "undo_next"})
	ok("the DM's Back to Jenna: Eri, outside, stays in it", str(net.fight.cur) == "jen" and not Fight.entry(net.fight, "eri").is_empty(), _ids(net.fight))
	net._fight_apply("devJ", {"op": "next"})
	ok("…Next: her turn, not past her", str(net.fight.cur) == "eri", net.fight.cur)
	net._fight_apply("devE", {"op": "next"})
	ok("…her End turn: out", Fight.entry(net.fight, "eri").is_empty() and str(net.fight.cur) == "b1", _ids(net.fight))
	net._fight_apply(net.device_id(), {"op": "undo_round"})
	ok("the DM's Back to the round's start: in it again, as she left when her turn ended", str(net.fight.cur) == "jen" and not Fight.entry(net.fight, "eri").is_empty(), [_ids(net.fight), net.fight.cur])
	# One who walks out on another's turn isn't put back by it.
	people[1].c = 4
	net._fight_follow()
	net._fight_apply("devJ", {"op": "next"})
	net._fight_apply("devE", {"op": "next"})
	people[1].c = 16
	net._fight_follow()
	ok("out on the bandit's turn: at once", Fight.entry(net.fight, "eri").is_empty() and str(net.fight.cur) == "b1", _ids(net.fight))
	net._fight_apply(net.device_id(), {"op": "undo_round"})
	ok("…Back to the round's start: she stays out", Fight.entry(net.fight, "eri").is_empty() and str(net.fight.cur) == "jen", [_ids(net.fight), net.fight.cur])
	# …nor is one who has joined another fight since her turn ended.
	people[1].c = 4
	net._fight_follow()
	net._fight_apply("devJ", {"op": "next"})
	people[1].c = 7  # through the door, into the wolf's room
	net._fight_follow()
	net._fight_apply("devE", {"op": "next"})
	ok("out of hers, into the other", Fight.entry(net.fight, "eri").is_empty() and not Fight.entry(net.held[0], "eri").is_empty(), [_ids(net.fight), _ids(net.held[0])])
	net._fight_apply(net.device_id(), {"op": "undo_next"})
	ok("…the DM's Back: in one fight, not two", Fight.entry(net.fight, "eri").is_empty(), _ids(net.fight))
	net._fight_apply(net.device_id(), {"op": "end"})
	net._fight_apply(net.device_id(), {"op": "end"})
	people.erase(wolf)
	# A phone: its player walked out, and is told.
	net.peers = {}
	net.role = "guest"
	var mine := {"id": "me", "name": "Me", "dev": net.device_id(), "init": 12, "tie": 10, "conds": [], "inside": true}
	var band := {"id": "b1", "name": "Bandit", "dev": "", "init": 3, "tie": 10, "conds": []}
	net.fight = {"on": true, "id": "g", "round": 1, "cur": "b1", "list": [mine, band]}
	net._guest_message({"t": "fight", "f": {"on": true, "id": "g", "round": 1, "cur": "b1", "list": [band], "went": [mine]}})
	ok("a phone: walked out, and told so", str(net.alert.get("kind", "")) == "fight_left", net.alert)
	# The last one out (the user's ride, 2026-12-29: the fight ended and the phone said nothing).
	net.alert = {}
	net.fight = {"on": true, "id": "g2", "round": 1, "cur": "me", "list": [mine, band]}
	net._guest_message({"t": "fight", "f": {"on": true, "id": "g2", "round": 1, "cur": "me", "list": [mine.merged({"off": true}), band]}})
	ok("a phone on its turn, outside: told it's still in the fight till the turn ends", str(net.alert.get("kind", "")) == "fight_edge", net.alert)
	net.alert = {}
	net._guest_message({"t": "fight", "f": {"on": true, "id": "g2", "round": 1, "cur": "me", "list": [mine.merged({"off": true}), band]}})
	ok("…once", net.alert.is_empty(), net.alert)
	net._guest_message({"t": "fight", "f": {}, "held": [], "over": [net.device_id()]})
	ok("…the last player out: the fight is over, and why", str(net.alert.get("kind", "")) == "fight_left" and "the fight is over" in str(net.alert.get("text", "")), net.alert)
	net.fight = {"on": true, "id": "g3", "round": 1, "cur": "b1", "list": [mine, band]}
	net.alert = {}
	net._guest_message({"t": "fight", "f": {}, "held": []})
	ok("ended by the DM: nothing about walking out", not "left the fight's area" in str(net.alert.get("text", "")), net.alert)
	net.role = ""
	net.fight = {}
	mv.free()
	net.free()
	print("fight_room_check: %d failed" % failed)
	quit(1 if failed else 0)

func _logged(net, text: String) -> bool:
	return net.combat_log.any(func(x): return x is Dictionary and text in str(x.get("text", "")))

func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b

func _said(n: Node, text: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l): return text in str(l.text))

func _menu_row(mv, text: String) -> Control:
	var m: Node = mv.find_child("MapMenu", true, false)
	if m == null:
		return null
	for l in m.find_children("*", "Label", true, false):
		if str(l.text) == text:
			var n: Node = l
			while n != null and not (n is PanelContainer) and n != m:
				n = n.get_parent()
			return n if n is PanelContainer else null
	return null
