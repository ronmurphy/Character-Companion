# A saved fight and Fight! (the user's pick B, 2026-12-21, mockups/shots/app/fight-resume-options.jpg:
# "clicking the Fight! should offer to resume, skipping players not there. a no on this click means
# everyone rolls a new initiative"; "clicking the chip has the paused fight join the fight rotation").
# Fight!'s room picker shows the saved fight, who isn't back, and Pick it up; Roll initiative in another
# room pauses it (a chip by its room: a tap, it joins the fights; a hold, End it); in its own room or the
# whole map it's over and everyone rolls.
# godot --headless --path . -s res://tests/fight_resume_check.gd -- OUT_DIR   (tests/all.sh gives it a HOME of its own)
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const Walls := preload("res://core/walls.gd")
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

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _texts(n) -> String:
	return " | ".join(n.find_children("*", "Label", true, false).map(func(l): return str(l.text))) if n != null and is_instance_valid(n) else ""

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

var net
var me := ""
var ra: Dictionary
var rb: Dictionary

# A fight in room A (Eri, Jenna, the Bandit) at round 2, saved; the app closed and opened again (nothing
# in memory), only Eri's phone back. Its id.
func _saved_fight() -> String:
	net.peers = {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna"), 3: _peer("devB", "Bram")}  # all there when it began
	net._fight_apply(me, {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}})
	net.fight.round = 2
	net.fight.cur = "b1"
	var id := str(net.fight.id)
	net._fight_save()
	net.fight = {}
	net.held = []
	net._fight_map = ""
	net.away = {}
	net._fight_offers = net.fights_saved()
	net._fight_not_now = {}
	net.alert = {}
	net.peers = {1: _peer("devE", "Eri"), 3: _peer("devB", "Bram")}  # Jenna's phone not back
	return id

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	ra = Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(6, 5)))
	rb = Walls.new_room(Walls.box_pts(Vector2(8, 2), Vector2(12, 5)))
	var toks := [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "jen", "name": "Jenna", "owner": "devJ", "c": 4, "r": 3},
		{"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 2},
		{"id": "bram", "name": "Bram", "owner": "devB", "c": 9, "r": 3}, {"id": "w1", "name": "Wolf", "art": "wolf", "c": 10, "r": 3}]
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("fr.png"))
	var rec := {"map": out.path_join("fr.png"), "grid": {"across": 20, "down": 20}, "tokens": toks, "rooms": [ra, rb]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(900, 900)
	await _frames(4)
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "fr.png"
	var file: String = net._fight_file()
	DirAccess.remove_absolute(file)
	me = net.device_id()

	# ---- 1. Fight!: the saved fight, who isn't back, Pick it up ----
	var id1 := _saved_fight()
	var fp = FightPick.open(mv)
	await _frames()
	var card: Node = mv.find_child("SavedFight", true, false)
	ok("1. Fight!: the saved fight in the room picker", card != null and _texts(card).contains("Round 2") and _texts(card).contains("Pick it up"), _texts(mv.find_child("FightBar", true, false)))
	ok("1. …Jenna isn't back: passed over", _texts(card).contains("Jenna isn't here"), _texts(card))
	var up: Node = mv.find_child("FightPickUp", true, false)
	if up != null:
		tap(up)
	await _frames()
	ok("1. Pick it up: it runs again, Jenna's spot kept", net.in_fight() and str(net.fight.get("id", "")) == id1 and net.away.has("devJ") and mv.find_child("FightBar", true, false) == null,
		[net.in_fight(), net.away.keys()])
	net._fight_apply(me, {"op": "end"})
	net._fight_save()

	# ---- 2. a new fight in another room: the saved one paused, a chip by its room ----
	var id2 := _saved_fight()
	fp = FightPick.open(mv)
	await _frames()
	fp.e.room = str(rb.id)
	fp._build_bar()
	ok("2. room B picked: Bram and the wolf", fp.picked.has("bram") and fp.picked.has("w1") and not fp.picked.has("eri"), fp.picked.keys())
	fp.go()
	await _frames()
	ok("2. Roll initiative: room B's fight runs, room A's is paused (not offered, not lost)", net.in_fight() and net.fight.list.any(func(e): return str(e.id) == "w1")
		and net.saved_here().is_empty() and net.paused_here().size() == 1 and str(net.paused_here()[0].fight.id) == id2, net.fights_paused())
	var pl: Array = FightChips.placed(mv).filter(func(it): return it[3] == "paused")
	ok("2. its chip by room A: Paused · Round 2", pl.size() == 1 and FightChips._text(pl[0][0], "paused") == "Paused · Round 2", pl.size())
	var at: String = FightChips.at(mv, (pl[0][1] as Rect2).get_center()) if pl.size() == 1 else ""
	ok("2. a tap on it finds it", at == "paused:" + id2, at)
	FightChips.tap(mv, at)
	await _frames()
	ok("2. tapped: it joins the fights (waiting, This fight by its room), no longer paused", net.held.any(func(f): return str(f.id) == id2) and net.paused_here().is_empty()
		and FightChips.placed(mv).filter(func(it): return it[3] == "wait").size() == 1, [net.held.size(), net.paused_here().size()])
	ok("2. …and the DM is told", _texts(mv).contains("is back: it waits with the others"), _texts(mv))

	# ---- 3. a hold on a paused chip: End it ----
	net._pause_saved("fr.png", {"fight": {"id": "old3", "on": true, "round": 4, "list": [{"id": "b1", "name": "Bandit", "init": 9}], "area": {"room": str(ra.id)}}, "held": []})
	pl = FightChips.placed(mv).filter(func(it): return it[3] == "paused")
	var ended := false
	if pl.size() == 1:
		ended = FightChips.hold(mv, (pl[0][1] as Rect2).get_center())
	await _frames()
	var end: Node = mv.find_child("EndPaused", true, false)
	ok("3. a hold on the paused chip: End it is offered", ended and end != null, _texts(mv._pop_node))
	if end != null:
		tap(end)
	await _frames()
	ok("3. End it: gone", net.paused_here().is_empty())
	for k in 3:
		net._fight_apply(me, {"op": "end"})
	net.held = []
	net._fight_save()

	# ---- 4. Fight! on the whole map (its tokens in it): No, everyone rolls; the saved one is over ----
	_saved_fight()
	fp = FightPick.open(mv)
	await _frames()
	fp._whole_map()
	fp.go()
	await _frames()
	ok("4. the whole map: a new fight with everyone here (Jenna's not back), the saved one over (not paused)", net.in_fight() and net.fight.list.size() == 4 and net.saved_here().is_empty()
		and net.paused_here().is_empty(), [net.fight.get("list", []).size(), net.paused_here().size()])
	net._fight_apply(me, {"op": "end"})
	net._fight_save()

	# ---- 5. its own room: the same ----
	_saved_fight()
	fp = FightPick.open(mv)
	await _frames()
	fp.e.room = str(ra.id)
	fp._build_bar()
	fp.go()
	await _frames()
	ok("5. its own room: a new fight there, the saved one over", net.in_fight() and net.paused_here().is_empty() and net.fights_saved().size() == 1, net.fights_paused())
	net._fight_apply(me, {"op": "end"})
	net._fight_save()

	# ---- 6. another map shown: nothing offered ----
	_saved_fight()
	net.shared_file = "other.png"
	ok("6. another map: no saved fight offered", net.saved_here().is_empty())
	net.shared_file = "fr.png"

	DirAccess.remove_absolute(file)
	net.role = ""
	mv.queue_free()
	await _frames()
	print("fight_resume_check: %s" % ("all passed" if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)
