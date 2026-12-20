# The downsides of 2026-12-13, fixed 2026-12-14 (the user: "we need to address the downsides
# also"): a monster's target in another room's fight goes; a phone in a waiting fight shows its own
# fight, greyed, "Waiting ·"; the DM's turn order lists the fights waiting, a tap goes there; the
# round's card turns swapping off; Speed outside a fight counts a flying speed. And the host's
# saved-fight question isn't the player's "The DM is back with your fight" (same name at first).
# godot --headless --path . -s res://tests/downsides_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const FightChips := preload("res://ui/fight_chips.gd")
const TableNet := preload("res://core/table_net.gd")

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

func _said(n: Node, text: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l): return text in str(l.text))

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _tu(net, mv, on_map: bool):
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = mv.t
	tu.net = net
	tu._map = mv if on_map else null
	tu._on_map = on_map
	root.add_child(tu)
	return tu

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var ra := Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(6, 5)))
	var rb := Walls.new_room(Walls.box_pts(Vector2(8, 2), Vector2(12, 5)))
	var toks := [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "jen", "name": "Jenna", "owner": "devJ", "c": 4, "r": 3},
		{"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 2},
		{"id": "bram", "name": "Bram", "owner": "devB", "c": 9, "r": 3}, {"id": "w1", "name": "Wolf", "art": "wolf", "c": 10, "r": 3}]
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
	net.peers = {1: _peer("devE", "Eri"), 2: _peer("devJ", "Jenna"), 3: _peer("devB", "Bram")}
	var me: String = net.device_id()
	net._fight_apply(me, {"op": "start", "ids": ["eri", "jen", "b1"], "area": {"room": str(ra.id)}})
	var fa := str(net.fight.id)
	net._fight_apply(me, {"op": "start", "ids": ["bram", "w1"], "area": {"room": str(rb.id)}})
	var fb := str(net.fight.id)

	# ---- 1. a target in another room's fight: the arrow goes ----
	toks[2]["target"] = "eri"  # room A's bandit at Eri
	toks[4]["target"] = "bram"  # room B's wolf at Bram
	toks[0].c = 9  # Eri runs into room B
	toks[0].r = 4
	net._send_tokens()
	ok("1. Eri ran into room B: she's in its fight now", Fight.ids_in(net.fight).has("eri") and not Fight.ids_in(net.held[0]).has("eri"), Fight.ids_in(net.fight).keys())
	ok("1. …room A's bandit no longer aims at her (the old dot stayed)", str(toks[2].get("target", "")) == "", toks[2].get("target"))
	ok("1. …the wolf still aims at Bram, in its own fight", str(toks[4].get("target", "")) == "bram")

	# ---- 2. the fights waiting: the rooms' chips only (the UI audit #17, the user's pick D,
	# 2026-12-20: the turn order's list and bar had chips of their own; a room off screen keeps its
	# chip at the map's edge instead) ----
	var tu = _tu(net, mv, true)
	var lst: Control = tu._list(net.fight)
	tu.add_child(lst)
	var bar: Control = tu._bar(net.fight, false)
	tu.add_child(bar)
	ok("UI audit #17: 2. no waiting-fight chips in the turn order's list or bar", lst.find_children("WaitingFight*", "", true, false).is_empty()
		and bar.find_children("WaitingFight*", "", true, false).is_empty() and not _said(lst, "1 MORE FIGHT WAITING"))
	tu.free()
	# Ten fights waiting, in no room (the whole map's corner): their chips apart, not on top of each other.
	var many: Array = []
	for i in 9:
		many.append({"on": true, "id": "x%d" % i, "round": 1, "list": [{"id": "m%d" % i, "name": "Orc %d" % i, "dev": ""}]})
	var held_was: Array = net.held
	net.held = held_was + many
	var pl: Array = FightChips.placed(mv)
	var apart := true
	for i in pl.size():
		for j in range(i + 1, pl.size()):
			if (pl[i][1] as Rect2).intersects(pl[j][1]):
				apart = false
	ok("UI audit #17: 2. eleven fights: eleven chips, none on top of another", pl.size() == 11 and apart, pl.size())
	net.held = held_was

	# ---- 3. the round's card: its Swap each round switch turns swapping off (the UI audit #17: it
	# was "Always stay here (no more swaps)") ----
	net.fight.round = 1
	FightChips.watch(mv)
	net.fight.round = 2
	FightChips.watch(mv)
	var card: Control = mv.find_child("RoundOver", true, false)
	var always: Control = card.find_child("SwapRounds", true, false) if card != null else null
	ok("3. the round's card has the Swap each round switch, on", always != null and _said(card, "Swap each round") and card.find_child("RoundAlways", true, false) == null)
	if always != null:
		tap(always)
	await process_frame
	ok("3. …a tap: swapping off, the card gone, the DM told how to turn it on", not net.swap_rounds and mv.find_child("RoundOver", true, false) == null and str(net.alert.get("kind", "")) == "swap_off")
	net.fight.round = 3
	FightChips.watch(mv)
	ok("3. …and the next round brings no card", mv.find_child("RoundOver", true, false) == null)
	net.swap_rounds = true

	# ---- 5. Speed outside a fight: the faster of walking and flying ----
	ok("5. a flier: 60 ft, not their 30 walking", TableNet.free_speed({"walk": 30, "fly": 60}) == 60 and TableNet.free_speed({"walk": 25, "fly": 0}) == 25 and TableNet.free_speed({"walk": 0}) == 30)

	# ---- 4. a phone in a waiting fight: its own fight's order, greyed, Waiting ----
	var f_run: Dictionary = net.fight.duplicate(true)
	var f_wait: Dictionary = net.held[0].duplicate(true)
	f_wait.list.append({"id": "mine", "name": "Me", "dev": me, "init": 9, "tie": 10, "conds": []})
	f_wait.list.append({"id": "x2", "name": "Orc", "dev": "", "init": 3, "tie": 10, "conds": []})
	f_wait["round"] = 2
	net.fight = {}
	net.held = []
	net.peers = {}
	net.role = "guest"
	net.dm = "devD"
	net._guest_message({"t": "fight", "f": f_run, "held": [f_wait]})
	ok("4. the phone's fight waits", net.fight_waits())
	tu = _tu(net, mv, false)
	tu.ch = {}
	tu._area = Rect2(0, 0, 900, 900)
	tu._build()
	ok("4. its turn order: its own fight (%d), not the running one (%d)" % [f_wait.list.size(), f_run.list.size()], is_instance_valid(tu._inner) and tu._inner.get_child_count() == f_wait.list.size(),
		tu._inner.get_child_count() if is_instance_valid(tu._inner) else null)
	ok("4. …\"Waiting · Round 2\", greyed", _said(tu, "Waiting · Round 2") and tu._tracker.modulate.a == 1.0 and tu._tracker.get_children().any(func(c): return c is MarginContainer and c.modulate.a < 0.9))
	tu.free()

	# ---- 6. the banner: the host's saved fight asks; a player's "back with your fight" doesn't ----
	var bn = load("res://ui/table_banner.gd").new()
	root.add_child(bn)
	net.say("fight_back", "The DM is back with your fight.", 6.0)
	bn._build(net.alert)
	ok("6. a player's \"The DM is back with your fight\": no Pick it up", bn.find_child("FightBackYes", true, false) == null)
	net.role = "host"
	net.say("fight_saved", "Pick up Bram's fight where it stopped? Round 2, Wolf's turn.")
	bn._build(net.alert)
	ok("6. the host's saved fight: Pick it up and No", bn.find_child("FightBackYes", true, false) != null and bn.find_child("FightBackNo", true, false) != null)
	# The UI audit's #13 C: one name for leaving, "Leave the table" (it was "Leave" here).
	net.role = "guest"
	net.say("lost", "Lost the table. Trying to get back in…")
	bn._build(net.alert)
	ok("6. the table lost: its button says Leave the table", _said(bn, "Leave the table") and not bn.find_children("*", "Label", true, false).any(func(l): return l.text == "Leave"))
	net.role = "host"
	bn.free()

	net.role = ""
	mv.free()
	net.free()
	print("downsides_check: %d failed" % failed)
	quit(1 if failed else 0)
