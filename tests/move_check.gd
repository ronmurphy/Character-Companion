# A monster's move on its turn, the DM's no-go squares, the doors on a player's map and Auto-reveal
# (the user, 2026-12-10, after the table's try): its blue squares and "N of 30 ft left" on its turn;
# Move under who it's attacking (ui/dm_card.gd move_line; on each player's row of "Who is it
# attacking?" before the UI audit #2, 2026-12-20) walks it next to them, round the walls and
# the no-go squares (a river); a door shows a player its outline only where they see it; a player
# walking into a hidden room reveals it when the DM has Auto-reveal on, and its Undo keeps it
# hidden while they stand there.
#   godot --headless --path app -s res://tests/move_check.gd -- DIR [OUT]
# With OUT and a window (godot-offscreen.sh), it saves monster-turn.png, nogo-brush.png,
# picker-beside.png, door-locked.png, picker-wall.png, door-bash.png, door-card.png,
# door-tried.png, door-hold.png and door-picked.png there.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const MonsterNamesT := preload("res://core/monster_names.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if got == want:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

# The map's note now (map_note), or "".
func _note(mv) -> String:
	var n = mv._note_node
	if not is_instance_valid(n) or n.is_queued_for_deletion():
		return ""
	return " ".join(n.find_children("*", "Label", true, false).map(func(l): return l.text))

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _names(c: Node, nm: String) -> Array:
	return c.find_children(nm, "", true, false)

# The move line's Move (ui/dm_card.gd move_line): aimed at them, then it walks into its reach.
func _move_to(mv, id: String, at: String) -> void:
	var DmC = load("res://ui/dm_card.gd")
	DmC.aim_at(mv, id, at)
	await DmC.walk_to(mv, id, at)

func _drag(mv, from: Vector2, to: Vector2) -> void:
	var a: Vector2 = mv._sq_px(from)
	var b: Vector2 = mv._sq_px(to)
	mv._down(a)
	var last := a
	for i in range(1, 9):
		var p := a.lerp(b, i / 8.0)
		mv._move(p, p - last)
		last = p
	mv._up(b)

func _shot(vp: SubViewport, mv, path: String) -> void:
	mv._canvas.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(path)

# A finger's tap on a control (K.on_tap: down, then up in the same place).
func _press(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = at
		ev.position = at
		c.gui_input.emit(ev)

func _tap(mv, sq: Vector2) -> void:
	var p: Vector2 = mv._sq_px(sq)
	mv._down(p)
	mv._up(p)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "/tmp"
	var out: String = args[1] if args.size() > 1 else ""
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(120.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))

	# 1. The walk itself: no-go squares are gone round like a wall, by a big token too.
	var nogo := {}
	for y in range(0, 9):
		nogo[Vector2i(5, y)] = true  # a river down column 5, a ford at row 9
	var got := Walls.reach([], Vector2i(2, 2), 6, 20, 12, 1, nogo)
	eq("reach: no square in the river, none past it within 6", [got.has(Vector2i(5, 2)), got.has(Vector2i(6, 2)), got.has(Vector2i(4, 2))], [false, false, true])
	eq("walk_steps round the river by the ford", Walls.walk_steps([], Vector2i(2, 5), Vector2i(8, 5), 20, 12, 1, nogo), 8)
	var ap := Fight.approach(Vector2i(2, 5), 1, Rect2i(8, 5, 1, 1), 1, [], [], 20, 12, 20, [], nogo)
	eq("approach: round by the ford, never in the river", [ap.reached, ap.path.any(func(q): return nogo.has(q)), ap.path.any(func(q): return q.y == 9)], [true, false, true])
	eq("a 2-square token doesn't stand half in it", Walls.nogo_hits(nogo, Vector2i(4, 3), 2), true)
	eq("clean_nogo: numbers only, no repeats, none below 0", Walls.clean_nogo([[1, 2], [1, 2], ["a", 3], [-1, 0], [3.0, 4.0], "x"]), [[1, 2], [3, 4]])

	# 2. The DM's map at the table: the goblin's turn.
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.36, 0.3))
	var map_path := dir.path_join("move-map.png")
	img.save_png(map_path)
	# "named": a map that has had its once-over (ui/map_view.gd _name_old_map), so "Bandit 5" stays.
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": map_path, "table": true, "named": true,
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5},
		"tokens": [{"id": "g1", "name": "Bandit 5", "art": "bandit", "c": 2, "r": 5, "hp": 11},
			{"id": "p1", "name": "Eri", "owner": "dev-eri", "color": "#4fb36b", "c": 14, "r": 5}]}]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(ch.maps[0])
	var f := Fight.start(ch.maps[0].tokens, net.device_id())
	f["round"] = 1
	f["cur"] = "g1"
	net.fight = f
	net.peers[99] = {"state": "in", "device": "dev-eri", "name": "Eri", "char": "", "out": []}  # Eri's phone at the table
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	vp.add_child(mv)
	# Find Steed (core/steed.gd, 2026-12-13): Eri's steed put beside her: a creature with its picture,
	# hit points and AC, hers ("of"), not a monster; gone again.
	net._summon_in("dev-eri", {"t": "summon", "op": "put", "file": net.shared_file, "id": "sd1", "name": "Warhorse (celestial steed)", "c": 15, "r": 5,
		"target": "", "steed": true, "art": "warhorse", "hp": 19, "hp_max": 19, "ac": 11})
	var stk: Dictionary = net.table_token("sd1")
	eq("a steed's token: its picture, 19 HP, AC 11, Eri's, not a monster", [str(stk.get("art", "")), int(stk.get("hp", 0)), int(stk.get("ac", 0)), str(stk.get("of", "")), stk.get("steed", false), mv._is_monster(stk)],
		["warhorse", 19, 11, "dev-eri", true, false])
	net._summon_in("dev-eri", {"t": "summon", "op": "gone", "file": net.shared_file, "id": "sd1"})
	eq("dismissed: its token gone", net.table_token("sd1").is_empty(), true)
	mv.size = Vector2(vp.size)
	await frames(4)
	var gob: Dictionary = mv._tokens()[mv._token_index("g1")]
	eq("its turn on the DM's map: the bandit's squares are drawn (30 ft: 6)", [mv._turn_monster_index(net), mv.squares_left(gob)], [mv._token_index("g1"), 6])
	mv._canvas.queue_redraw()
	await frames(2)
	if out != "":
		await _shot(vp, mv, out.path_join("monster-turn.png"))

	# Move under who it's attacking (the UI audit #2, the user's pick C, 2026-12-20: one Move, on the
	# line under the name chips, in the turn list and on its card).
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = t
	tu.net = net
	tu._map = mv
	tu._on_map = true
	root.add_child(tu)
	var DmT = load("res://ui/dm_card.gd")
	var rows: Control = DmT.target_chips(mv, gob, Callable())
	tu.add_child(rows)
	eq("the name chips: Eri, not in reach", [rows.find_child("Target_Eri", true, false) != null, rows.find_child("Target_Eri", true, false).get_meta("near", true) if rows.find_child("Target_Eri", true, false) != null else true], [true, false])
	rows.queue_free()
	DmT.aim_at(mv, "g1", "p1")
	var ml: Control = DmT.move_line(mv, gob)
	tu.add_child(ml)
	eq("aimed at Eri (11 squares off): Move on its move line", _names(ml, "Move").size(), 1)
	ml.queue_free()
	await _move_to(mv, "g1", "p1")
	eq("Move: aimed at Eri, walked its 30 ft toward her, 0 left", [str(gob.get("target", "")), int(gob.c), mv.squares_left(gob)], ["p1", 8, 0])
	ml = DmT.move_line(mv, gob)
	tu.add_child(ml)
	eq("no feet left: no Move", _names(ml, "Move").size(), 0)
	ml.queue_free()

	# Next round, the river between: it goes round by the ford.
	gob.c = 2
	gob.r = 5
	mv.monster_turn.moved = 0
	var river := []
	for y in range(0, 11):
		river.append([5, y])
	mv.current()["nogo"] = river
	mv.current().tokens[1].c = 8
	await _move_to(mv, "g1", "p1")
	var went: Array = [int(gob.c), int(gob.r)]
	eq("with a river in the way: it goes round by the ford (row 11), never into it", [went != [2, 5], river.has(went), int(gob.r) > 5], [true, false, true])
	mv.current().erase("nogo")

	# The DM's drag on its turn: held to its squares, as a player's (the user, 2026-12-11: "the dm
	# can't drag past it"); Dash on its card gives its speed again.
	gob.c = 2
	gob.r = 2
	mv.monster_turn.moved = 0
	mv._drop(gob, Vector2i(9, 2))  # 7 squares: past its 6
	eq("its turn: a drop past its 30 ft goes back", [int(gob.c), int(gob.r), mv.squares_left(gob)], [2, 2, 6])
	mv._drop(gob, Vector2i(6, 2))
	eq("…inside them it moves, its feet counted", [int(gob.c), mv.squares_left(gob)], [6, 2])
	var mrow: Control = load("res://ui/dm_card.gd").move_line(mv, gob)
	vp.add_child(mrow)
	var mlabs: Array = mrow.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)
	eq("its move line: the feet left, Move, Dash, More (nobody beside it, and it's no sneak: Disengage and Hide are under More)", [mlabs[0] if mlabs.size() else "", mlabs.slice(-3)], ["10 of 30 ft left", ["Move", "Dash", "More ›"]])
	for c in mrow.find_children("*", "", true, false):
		if c is Label and c.text == "Dash":
			var chip: Node = c
			while chip != null and not (chip is PanelContainer):
				chip = chip.get_parent()
			for down in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = down
				ev.position = Vector2(4, 4)
				chip.gui_input.emit(ev)
	mrow.queue_free()
	eq("Dash: its speed again", [int(mv.monster_turn.get("dash", 0)), mv.squares_left(gob)], [1, 8])
	mv._drop(gob, Vector2i(13, 2))
	eq("…and it goes on", [int(gob.c), mv.squares_left(gob)], [13, 1])
	mv.monster_turn.erase("dash")
	mv.monster_turn.moved = 0

	# Held: a monster's speed is 0 too, as a player's (found drawing the reminders' options, 2026-12-24:
	# a grappled bandit still had "30 of 30 ft left").
	var ed0 = gob.get("ed")
	var cond := func(n: String, on: bool): net.fight_op({"op": "cond", "id": "g1", "n": n, "on": on, "left": -1})
	var spot := Vector2i(int(gob.c), int(gob.r))
	for n in ["Grappled", "Restrained", "Paralyzed", "Petrified", "Unconscious"]:
		for y in ["2014", "2024"]:
			gob["ed"] = y
			cond.call(n, true)
			mv.monster_turn["dash"] = 1
			eq("%s, %s: a monster has no squares, with a Dash neither" % [n, y], [mv.held_by(gob), mv.squares_left(gob)], [n, 0])
			mv.monster_turn.erase("dash")
			cond.call(n, false)
			if n == "Unconscious":
				cond.call("Prone", false)
	for y in ["2014", "2024"]:
		gob["ed"] = y
		cond.call("Stunned", true)
		eq("Stunned stops it moving in 2014 only: %s" % y, mv.squares_left(gob), 0 if y == "2014" else 6)
		cond.call("Stunned", false)
	cond.call("Grappled", true)
	mv._drop(gob, spot + Vector2i(1, 0))
	eq("held, on its turn: a drop goes back", Vector2i(int(gob.c), int(gob.r)), spot)
	eq("…and the map says why", mv.no_move_text(gob).ends_with("· Grappled: can't move"), true)
	var hrow: Control = load("res://ui/dm_card.gd").move_line(mv, gob)
	eq("…and its card, with no Dash to tap", [hrow.find_child("CantMove", true, false) != null, hrow.find_child("Dash", true, false) != null], [true, false])
	hrow.queue_free()
	cond.call("Grappled", false)
	eq("let go: its 30 ft are back", [mv.held_by(gob), mv.squares_left(gob)], ["", 6])
	if ed0 == null:
		gob.erase("ed")
	else:
		gob["ed"] = ed0
	mv.monster_turn.moved = 0

	# Opportunity attacks (the user's pick A, 2026-12-11): the bandit runs past Eri on its turn.
	var oeri: Dictionary = mv._tokens()[mv._token_index("p1")]
	var oeri_was := [int(oeri.c), int(oeri.r)]
	oeri.c = 8
	oeri.r = 5
	gob.c = 7
	gob.r = 6
	net.peers[99].out = []
	mv._drop(gob, Vector2i(11, 6))  # (8, 6), (9, 6) in her reach; (10, 6) out of it
	eq("leaving Eri's reach: it stops on the last square in it", [int(gob.c), int(gob.r), mv.squares_left(gob)], [9, 6, 4])
	var obytes := PackedByteArray()
	for part in net.peers[99].out:
		obytes.append_array(part)
	var asks: Array = Array(obytes.get_string_from_utf8().split("\n", false)).map(func(l): return JSON.parse_string(l)).filter(func(m): return m is Dictionary and str(m.get("t", "")) == "relayed" and str(m.m.get("t", "")) == "opp_ask")
	eq("…Eri's phone is asked", [asks.size(), str(asks[0].m.q.mover) if asks.size() else "", str(asks[0].m.q.foe_id) if asks.size() else ""], [1, "Bandit 5", "p1"])
	mv._drop(gob, Vector2i(11, 6))
	eq("…and the next drag waits for her", [int(gob.c), int(gob.r)], [9, 6])
	net._combat_in("dev-eri", {"t": "opp_said", "id": str(asks[0].m.q.id) if asks.size() else "", "yes": false})
	eq("she lets it go: no more waiting", mv._opp_wait.is_empty(), true)
	mv._drop(gob, Vector2i(11, 6))
	eq("…and it goes on, inside its squares", [int(gob.c), mv.squares_left(gob)], [11, 2])
	gob.c = 7
	gob.r = 6
	mv.monster_turn.moved = 0
	mv.monster_turn["disengage"] = true
	mv._drop(gob, Vector2i(11, 6))
	eq("after Disengage: no stop", [int(gob.c), mv._opp_wait.is_empty()], [11, true])
	# Risk stripes (the user's pick A, 2026-12-12): on the bandit's turn the DM's map stripes Eri's
	# reach round her (8, 5), none after Disengage; on her turn her phone would stripe the bandit's.
	eq("risk stripes after Disengage: none", mv.risk_zones(mv._tokens(), {}).size(), 0)
	mv.monster_turn.erase("disengage")
	var rz: Array = mv.risk_zones(mv._tokens(), {})
	eq("risk stripes: Eri's reach, 3 × 3 with her square", [rz.size(), rz[0].size() if rz.size() else 0, rz[0].has(Vector2i(9, 6)) if rz.size() else false,
		rz[0].has(Vector2i(10, 6)) if rz.size() else true, rz[0].has(Vector2i(8, 5)) if rz.size() else false], [1, 9, true, false, true])
	oeri["hp"] = 0
	var rz_down: int = mv.risk_zones(mv._tokens(), {}).size()
	oeri.erase("hp")
	eq("risk stripes: none for a player at 0 HP", rz_down, 0)
	# Her reaction spent, said by her phone (use_reaction sends "reacted" from her device): the DM's
	# map stops striping her reach; given back by hand ("on": false), the stripes are back. Another
	# player's device can't spend it for her.
	net._fight_apply("dev-ann", {"op": "reacted", "id": "p1"})
	var rz_other: int = mv.risk_zones(mv._tokens(), {}).size()
	net._fight_apply("dev-eri", {"op": "reacted", "id": "p1"})
	var rz_used: int = mv.risk_zones(mv._tokens(), {}).size()
	var asked_used: Dictionary = mv._opp_check(gob, Vector2i(7, 6), Vector2i(11, 6))
	net._fight_apply("dev-eri", {"op": "reacted", "id": "p1", "on": false})
	eq("her reaction used on her phone: no stripes, no question; given back, the stripes again; not by another",
		[rz_other, rz_used, asked_used.is_empty(), mv.risk_zones(mv._tokens(), {}).size()], [1, 0, true, 1])
	# A walk on its own (Move ›, its card's Roll; 2026-12-12, a downside of the Pounce walk): leaving
	# Eri's reach on the way it stops on the last square in it and she's asked, as a drag; walking
	# again waits for her answer; let go, it walks on and isn't asked again.
	gob.c = 8
	gob.r = 6
	mv.monster_turn.moved = 0
	var tam := {"id": "p9", "name": "Tam", "color": "#5080e0", "c": 14, "r": 6}  # a plain token (no phone: never benched)
	mv.current().tokens.append(tam)
	net.peers[99].out = []
	var w1: Dictionary = await mv.walk_into_reach(mv._token_index("g1"), mv._token_index("p9"), 1)
	eq("its walk to Tam leaves Eri's reach: it stops on (9, 6) and she's asked", [int(gob.c), int(gob.r), int(w1.moved), str(w1.get("opp", "")), (mv._opp_wait.get("asks", {}) as Dictionary).size()], [9, 6, 1, "Eri", 1])
	var w2: Dictionary = await mv.walk_into_reach(mv._token_index("g1"), mv._token_index("p9"), 1)
	eq("…walking again waits for her", [int(gob.c), str(w2.get("waiting", ""))], [9, "Eri"])
	var wk: Array = (mv._opp_wait.get("asks", {}) as Dictionary).keys()
	net._combat_in("dev-eri", {"t": "opp_said", "id": str(wk[0]) if wk.size() else "", "yes": false})
	var w3: Dictionary = await mv.walk_into_reach(mv._token_index("g1"), mv._token_index("p9"), 1)
	eq("…she lets it go: it walks on to Tam, not asked again", [int(gob.c), w3.reached, w3.has("opp"), mv._opp_wait.is_empty()], [13, true, false, true])
	# Off its turn only a move of its own asks (a legendary Pounce: own_move); a shove the DM drags doesn't.
	net.fight["cur"] = "p1"
	var off_plain: Dictionary = mv._opp_check(gob, Vector2i(8, 6), Vector2i(11, 6))
	var off_own: Dictionary = mv._opp_check(gob, Vector2i(8, 6), Vector2i(11, 6), [], true)
	net.fight["cur"] = "g1"
	eq("off its turn: a drag doesn't ask, its own move (Pounce) does", [off_plain.is_empty(), off_own.get("at", Vector2i(-1, -1))], [true, Vector2i(9, 6)])
	# Only "a creature that you can see" (Codex's SRD check, 2026-12-17): a blinded Eri isn't asked, nor
	# is anyone when the goblin leaving is invisible.
	var fe := {}
	for x in net.fight.get("list", []):
		fe[str(x.get("id", ""))] = x
	var c_eri = fe.get("p1", {}).get("conds")
	var c_gob = fe.get("g1", {}).get("conds")
	fe.get("p1", {})["conds"] = [{"n": "Blinded"}]
	var opp_blind: Dictionary = mv._opp_check(gob, Vector2i(8, 6), Vector2i(11, 6))
	fe.get("p1", {})["conds"] = c_eri if c_eri != null else []
	fe.get("g1", {})["conds"] = [{"n": "Invisible"}]
	var opp_invis: Dictionary = mv._opp_check(gob, Vector2i(8, 6), Vector2i(11, 6))
	fe.get("g1", {})["conds"] = c_gob if c_gob != null else []
	var opp_seen: Dictionary = mv._opp_check(gob, Vector2i(8, 6), Vector2i(11, 6))
	eq("a blinded Eri: not asked; an invisible goblin: no one asked; seen again: asked", [fe.has("p1") and fe.has("g1"), opp_blind.is_empty(), opp_invis.is_empty(), opp_seen.get("at", Vector2i(-1, -1))],
		[true, true, true, Vector2i(9, 6)])
	# A Pounce off its turn stopped by Eri's reach: its attack's row lit with the feet left (half its
	# Speed, 3 squares, less the 1 walked), so rolling it there walks the rest (the card says so).
	net.fight["cur"] = "p1"
	gob.c = 8
	gob.r = 6
	gob["target"] = "p9"
	mv._opp_done = {}
	var DmC = load("res://ui/dm_card.gd")
	var pst := {"speed": "30 ft.", "actions": [{"name": "Scimitar", "desc": "Melee Weapon Attack: +4 to hit, reach 5 ft., one target.", "hit": 4, "dmg": "1d6+2"}],
		"legendary": [{"name": "Pounce", "desc": "The goblin moves up to half its speed, and it makes one Scimitar attack."}]}
	var pstate := {}
	await DmC.leg_use(mv, gob, pst, pst.legendary[0], pstate)
	var plit: Dictionary = pstate.get("lit", {})
	eq("Pounce stopped by Eri's reach: Scimitar lit with 2 squares left; the card says roll it again",
		[int(gob.c), plit.get("names", []), int(plit.get("move", -1)), (pstate.get("lines", []) as Array).any(func(l): return str(l[0]).contains("Then roll Scimitar again: it walks the rest (up to 10 ft more)"))],
		[9, ["Scimitar"], 2, true])
	mv._opp_wait = {}
	gob.erase("target")
	net.fight["cur"] = "g1"
	mv.current().tokens.erase(tam)
	mv._opp_done = {}
	mv.monster_turn.moved = 0
	# Name the monsters (the DM's map menu, for a map saved before names came in): "Bandit 5" and a
	# plain "Bandit" get a name each; a name the DM typed, "Captain Vex", stays.
	var nm_toks: Array = mv._tokens()
	nm_toks.append({"id": "v1", "name": "Captain Vex", "art": "bandit", "c": 0, "r": 0})
	nm_toks.append({"id": "b2", "name": "Bandit", "art": "bandit", "c": 1, "r": 0})
	var nm_before: Array = mv.unnamed_monsters().map(func(x): return str(x.id))
	var nm_count: int = mv.name_all()
	var b2: Dictionary = nm_toks[mv._token_index("b2")]
	eq("Name the monsters: the numbered and the plain ones, not Vex", [nm_before, nm_count, str(gob.name).ends_with(" (Bandit)"), str(b2.name).ends_with(" (Bandit)"),
		str(nm_toks[mv._token_index("v1")].name), mv.unnamed_monsters().size(), MonsterNamesT.short(str(gob.name)).substr(0, 1) != MonsterNamesT.short(str(b2.name)).substr(0, 1)],
		[["g1", "b2"], 2, true, true, "Captain Vex", 0, true])
	nm_toks.remove_at(mv._token_index("v1"))
	nm_toks.remove_at(mv._token_index("b2"))
	# The UI audit #16 (the user's pick B, 2026-12-20): no "Name the monsters" in the hold menu; an
	# old map's monsters get names once, as it loads; a name given later stays.
	gob.name = "Bandit 5"
	var nrec: Dictionary = mv.current()
	nrec.erase("named")
	mv._name_old_map()
	eq("UI audit #16: an old map: its Bandit 5 gets a name as it loads", [str(gob.name).ends_with(" (Bandit)"), nrec.get("named", false)], [true, true])
	gob.name = "Bandit 5"
	mv._name_old_map()
	eq("UI audit #16: …once only: a name the DM gives later stays", str(gob.name), "Bandit 5")
	# …and the card's "New name" is a die in the pencil's box: hidden until the pencil, then a tap on it
	# gives another name from the list.
	mv.open_card(mv._token_index("g1"))
	await frames(3)
	var ndie: Control = mv.find_child("NameDie", true, false)
	var npen: Control = null
	if is_instance_valid(mv._card_node):
		for c in mv._card_node.find_children("*", "Control", true, false):
			if str(c.tooltip_text) == "Rename":
				npen = c
	var die_hid: bool = ndie != null and not ndie.visible
	if npen != null:
		_press(npen)
		await frames(2)
	var die_shown: bool = ndie != null and is_instance_valid(ndie) and ndie.visible
	if die_shown:
		_press(ndie)
		await frames(3)
	eq("UI audit #16: the die: hidden, shown in the pencil's box, a tap names it; no New name chip",
		[die_hid, die_shown, str(gob.name) != "Bandit 5" and str(gob.name).ends_with(" (Bandit)"), mv.find_child("NewName", true, false) == null], [true, true, true, true])
	mv.open_card(-1)
	gob.name = "Bandit 5"
	mv._changed()
	# The downsides, fixed the same night (2026-12-11). a: her glaive (Reach), from her sheet as the
	# DM's device has it: 10 ft., so the stop comes a square later.
	net.sheets["dev-eri"] = {"identity": {"name": "Eri"}, "hp": {"base": 20}, "items": [{"name": "Glaive", "equipped": true, "weapon": {"properties": ["Heavy", "Reach", "Two-Handed"],
		"attack": "melee", "damage": "1d10", "damageType": "Slashing", "category": "martial"}}]}
	gob.c = 7
	gob.r = 6
	mv.monster_turn.moved = 0
	mv._drop(gob, Vector2i(12, 6))
	eq("her glaive's reach (10 ft): it stops a square later", [int(gob.c), (mv._opp_wait.get("asks", {}) as Dictionary).size()], [10, 1])
	net.sheets.erase("dev-eri")
	# b: no answer in 90 s: the next drag goes on, and isn't stopped there again.
	mv._opp_wait.at = Time.get_ticks_msec() - mv.OPP_WAIT_MS - 1
	mv._drop(gob, Vector2i(12, 6))
	eq("no answer in time: on it goes, not asked again", [int(gob.c), mv._opp_wait.is_empty()], [12, true])
	# c: leaving two players' reach at once (Eri and Kip, each on their phone): both asked; it waits
	# for both answers.
	net.peers[98] = {"state": "in", "device": "dev-kip", "name": "Kip", "char": "", "out": []}
	var kip := {"id": "p2", "name": "Kip", "owner": "dev-kip", "c": 8, "r": 7}
	mv.current().tokens.append(kip)
	gob.c = 7
	gob.r = 6
	mv.monster_turn.moved = 0
	net.peers[99].out = []
	net.peers[98].out = []
	mv._drop(gob, Vector2i(11, 6))
	var both: Array = (mv._opp_wait.get("asks", {}) as Dictionary).keys()
	eq("two reaches left at once: both asked", [int(gob.c), (mv._opp_wait.get("asks", {}) as Dictionary).values().map(func(x): return str(x.foe))], [9, ["Eri", "Kip"]])
	net._combat_in("dev-eri", {"t": "opp_said", "id": str(both[0]), "yes": false})
	mv._drop(gob, Vector2i(11, 6))
	eq("…Eri lets it go: it still waits for Kip", [int(gob.c), _note(mv).contains("Kip")], [9, true])
	net._combat_in("dev-kip", {"t": "opp_said", "id": str(both[1]), "yes": false})
	mv._drop(gob, Vector2i(11, 6))
	eq("…Kip too: on it goes", [int(gob.c), mv._opp_wait.is_empty()], [11, true])
	# d: Ann's phone is away (asleep; her token stays on the map, marked): no question that would go
	# nowhere; asked out loud, and the next drag goes on.
	kip.merge({"id": "p3", "name": "Ann", "owner": "dev-ann"}, true)
	net.away["dev-ann"] = {"char": "Ann", "name": "Ann's phone", "until": Time.get_ticks_msec() + 600000}
	oeri.c = 18
	gob.c = 7
	gob.r = 6
	mv.monster_turn.moved = 0
	mv._drop(gob, Vector2i(11, 6))
	eq("Ann's phone away: it stops, no wait, said out loud", [int(gob.c), mv._opp_wait.is_empty(), _note(mv).contains("Ann's phone is away")], [9, true, true])
	mv._drop(gob, Vector2i(11, 6))
	eq("…and the next drag goes on", int(gob.c), 11)
	# e: a player's token with no phone (the game, 2026-12-11: the DM dragged, nothing was asked):
	# it stops, asked out loud, and the next drag goes on.
	kip.merge({"id": "p4", "name": "Wren", "owner": ""}, true)
	kip.erase("owner")
	kip["color"] = "#4f8fd9"
	gob.c = 7
	gob.r = 6
	mv.monster_turn.moved = 0
	mv._drop(gob, Vector2i(11, 6))
	eq("Wren (no phone): it stops, no wait, asked out loud", [int(gob.c), mv._opp_wait.is_empty(), _note(mv).contains("Wren has no phone here")], [9, true, true])
	mv._drop(gob, Vector2i(11, 6))
	eq("…and the next drag goes on", int(gob.c), 11)
	mv.current().tokens.erase(kip)
	net.peers.erase(98)
	net.away.erase("dev-ann")
	oeri.c = 8
	# The other way: Eri's phone asks the DM (here), whose card offers the bandit's melee attacks.
	gob.c = 9
	gob.r = 5
	mv.monster_turn.moved = 0
	net.peers[99].out = []
	net._combat_in("dev-eri", {"t": "opp_ask", "q": {"id": "q1", "mover": "Eri", "mover_id": "p1", "foe": "Bandit 5", "foe_id": "g1", "foe_art": "bandit"}})
	await frames(2)
	var oc: Node = root.get_node_or_null("OppCard")
	var oc_words: Array = oc.find_children("*", "Label", true, false).map(func(l): return l.text) if oc != null else []
	eq("the DM's card: Eri leaving the bandit's reach, its Scimitar", [oc != null, "Eri is leaving Bandit 5's reach" in oc_words, oc_words.any(func(w): return str(w) == "Scimitar")], [true, true, true])
	if oc != null:
		var orow: Node = oc.find_child("OppAttack0", true, false)
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.position = Vector2(4, 4)
			orow.gui_input.emit(ev)
		await frames(2)
	var osaid := PackedByteArray()
	for part in net.peers[99].out:
		osaid.append_array(part)
	var back: Array = Array(osaid.get_string_from_utf8().split("\n", false)).map(func(l): return JSON.parse_string(l)).filter(func(m): return m is Dictionary and str(m.get("t", "")) == "relayed" and str(m.m.get("t", "")) == "opp_said")
	eq("Scimitar: yes back to Eri's phone, the bandit's card open on her with the roll", [back.size(), back[0].m.yes if back.size() else null, mv._sel == mv._token_index("g1"), str(gob.get("target", "")),
		(mv.DmCard._state(mv, gob).lines as Array).size() > 0], [1, true, true, "p1", true])
	eq("…its reaction used, in the fight for every device: a second ask isn't shown", [Fight.entry(net.fight, "g1").get("reacted", false),
		load("res://ui/opp_card.gd").open(self, net, {"id": "q2", "mover": "Eri", "mover_id": "p1", "foe": "Bandit 5", "foe_id": "g1"}) == null], [true, true])
	eq("…History: its opportunity attack", net.combat_log.any(func(e): return str(e.get("text", "")) == "Bandit 5 makes an opportunity attack on Eri."), true)
	mv._opp_used.clear()
	Fight.entry(net.fight, "g1").erase("reacted")
	# Two questions at once (Eri leaving two bandits' reach): one card, then the next.
	var g2 := {"id": "g2", "name": "Bandit 6", "art": "bandit", "c": 9, "r": 7, "hp": 11}
	mv.current().tokens.append(g2)
	mv.open_card(-1)
	net._combat_in("dev-eri", {"t": "opp_ask", "q": {"id": "q3", "mover": "Eri", "mover_id": "p1", "foe": "Bandit 5", "foe_id": "g1", "foe_art": "bandit"}})
	net._combat_in("dev-eri", {"t": "opp_ask", "q": {"id": "q4", "mover": "Eri", "mover_id": "p1", "foe": "Bandit 6", "foe_id": "g2", "foe_art": "bandit"}})
	await frames(2)
	var oc3: Node = root.get_node_or_null("OppCard")
	eq("two at once: one card up, the other waiting", [oc3 != null and str(oc3.q.id) == "q3", oc3.later.size() if oc3 != null else -1], [true, 1])
	if oc3 != null:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.position = Vector2(4, 4)
			oc3.find_child("OppNo", true, false).gui_input.emit(ev)
		await frames(2)
	var oc4: Node = root.get_node_or_null("OppCard")
	eq("…Let it go: the next one comes up, and History says so", [oc4 != null and str(oc4.q.id) == "q4",
		net.combat_log.any(func(e): return str(e.get("text", "")) == "Bandit 5 lets Eri go: no opportunity attack.")], [true, true])
	if oc4 != null:
		oc4._answer(false, false)
	await frames(2)
	mv.current().tokens.erase(g2)
	# A player's card aims their token at the one leaving (mover_id), not at themselves (foe_id: the
	# 2026-12-11 test, Kheldar's opportunity attack went at Kheldar).
	var mine := {"id": "me1", "name": "Morrow", "me": true, "c": 1, "r": 1}
	mv.current().tokens.append(mine)
	var pc = load("res://ui/opp_card.gd").new()
	pc.net = net
	pc.q = {"id": "q5", "mover": "Bandit 5", "mover_id": "g1", "foe": "Morrow", "foe_id": "me1"}
	pc._aim_at_mover()
	eq("a player's card: their token aims at the one leaving", [str(mine.get("target", "")), str(net.my_target().get("id", ""))], ["g1", "g1"])
	pc.free()
	mv.current().tokens.erase(mine)
	mv.open_card(-1)
	oeri.c = oeri_was[0]
	oeri.r = oeri_was[1]
	mv.monster_turn.moved = 0

	# 3. A door on a player's map: outlined where they see it, not under the fog.
	var rec: Dictionary = mv.current()
	rec["walls"] = []
	var pts := PackedVector2Array([Vector2(10, 2), Vector2(16, 2), Vector2(16, 8), Vector2(10, 8)])
	var room := Walls.new_room(pts)
	rec["rooms"] = [room]
	Walls.outline(rec.walls, pts, str(room.id))
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(10, 5)]), "door", true)
	rec["fog"] = true
	var shade = MapShade.new()
	vp.add_child(shade)
	var me := {"id": "pp", "name": "Eri", "me": true, "c": 6, "r": 5}
	shade.renew(rec, [me], mv._tex, Vector2.ZERO, Vector2(20, 12), false, me, 0)
	shade.visible = true
	eq("the room hidden: inside unseen, outside seen", [shade.sees(Vector2(13, 5)), shade.sees(Vector2(8, 5))], [false, true])
	var drawn := []
	var px := func(q: Vector2) -> Vector2:
		drawn.append(q)
		return q * 10.0
	var cv := Control.new()
	vp.add_child(cv)
	cv.draw.connect(func(): MapShade.draw_doors(cv, rec.walls, px, Color.GOLD, shade))
	cv.queue_redraw()
	await frames(2)
	eq("the door on the hidden room's outer wall: outlined (seen from outside)", drawn.size() > 0, true)
	# A door between two hidden rooms: not drawn.
	var pts2 := PackedVector2Array([Vector2(16, 2), Vector2(19, 2), Vector2(19, 8), Vector2(16, 8)])
	var room2 := Walls.new_room(pts2)
	rec.rooms.append(room2)
	rec["walls"] = []
	Walls.outline(rec.walls, pts, str(room.id))
	Walls.outline(rec.walls, pts2, str(room2.id))
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(16, 5)]), "door", true)
	shade.renew(rec, [me], mv._tex, Vector2.ZERO, Vector2(20, 12), false, me, 0)
	drawn.clear()
	cv.queue_redraw()
	await frames(2)
	eq("a door between two hidden rooms: no outline (it would give them away)", drawn.size(), 0)
	Walls.reveal(rec, 0, true)
	shade.renew(rec, [me], mv._tex, Vector2.ZERO, Vector2(20, 12), false, me, 0)
	drawn.clear()
	cv.queue_redraw()
	await frames(2)
	eq("one of them revealed: outlined", drawn.size() > 0, true)
	cv.queue_free()
	shade.queue_free()

	# 4. Auto-reveal on the DM's device.
	rec["rooms"] = [Walls.new_room(pts)]
	rec["walls"] = []
	Walls.outline(rec.walls, pts, str(rec.rooms[0].id))
	var eri: Dictionary = rec.tokens[1]
	eri.c = 12
	eri.r = 5
	mv.set_auto_reveal(false)
	mv._auto_key = []
	mv._canvas.queue_redraw()
	await frames(3)
	eq("Auto-reveal off (as it starts): Eri in the hidden room, it stays hidden", rec.rooms[0].get("shown", false), false)
	mv.set_auto_reveal(true)
	mv._auto_key = []
	mv._canvas.queue_redraw()
	await frames(3)
	eq("on: revealed for everyone, a note with Undo", [rec.rooms[0].get("shown", false), is_instance_valid(mv._note_node)], [true, true])
	var undo: Array = mv._note_node.find_children("*", "Control", true, false).filter(func(c): return c is Control and c.find_children("*", "Label", true, false).any(func(l): return l.text == "Undo"))
	# Undo: hidden again, and it stays hidden while she's in it.
	for id in mv._auto_no.keys():
		mv._auto_no.erase(id)
	Walls.reveal(rec, 0, false)
	mv._auto_no[str(rec.rooms[0].id)] = true
	mv._canvas.queue_redraw()
	await frames(3)
	eq("Undo: hidden again while she stands in it", rec.rooms[0].get("shown", false), false)
	eri.c = 4
	mv._canvas.queue_redraw()
	await frames(2)
	eri.c = 12
	mv._canvas.queue_redraw()
	await frames(3)
	eq("out and in again: revealed", rec.rooms[0].get("shown", false), true)
	mv.set_auto_reveal(false)
	eq("(the note had an Undo)", undo.size() > 0, true)

	# 5. The DM's No-go brush (the user's pick A): drag paints whole squares; Erase; 3 × 3; Undo;
	# Clear all; the table gets them; only drawn while the tool is picked.
	var DmStrip = load("res://ui/dm_strip.gd")
	DmStrip._pref_set("dm_strip", "right,-1")
	DmStrip.toggle(mv)
	await frames(3)
	var st = mv.get_node_or_null("DmStrip")
	st.pick("nogo")
	await frames(2)
	eq("No-go picked: it draws, a drag paints, its bar", [mv._drawing(), st.drags(), st._fog_bar != null and st._fog_bar.find_child("NogoPaint", true, false) != null], [true, true, true])
	rec["nogo"] = []
	net.peers[99].out = []
	_drag(mv, Vector2(1.5, 1.5), Vector2(1.5, 6.5))
	var ng: Dictionary = Walls.nogo_of(rec)
	eq("a drag down column 1: rows 1 to 6 painted, nothing else", [ng.size(), ng.has(Vector2i(1, 1)), ng.has(Vector2i(1, 6)), ng.has(Vector2i(2, 3))], [6, true, true, false])
	var bytes := PackedByteArray()
	for part in net.peers[99].out:
		bytes.append_array(part)
	var sent: Array = Array(bytes.get_string_from_utf8().split("\n", false)).map(func(l): return JSON.parse_string(l)).filter(func(m): return m is Dictionary and str(m.get("t", "")) == "walls")
	eq("the table told once, with the squares", [sent.size(), (sent[-1].get("nogo", []) as Array).size() if sent.size() else -1], [1, 6])
	eq("the bar counts them", st._fog_bar.find_child("NogoCount", true, false).text, "6 squares")
	st._nogo_size(3)
	_tap(mv, Vector2(5.5, 5.5))
	eq("3 × 3 tapped: nine more", Walls.nogo_of(rec).size(), 15)
	st._nogo_mode(true)
	st._nogo_size(1)
	_drag(mv, Vector2(1.5, 1.5), Vector2(1.5, 3.5))
	eq("Erase: dragged over three, they go", [Walls.nogo_of(rec).size(), Walls.nogo_of(rec).has(Vector2i(1, 2))], [12, false])
	st.undo()
	eq("Undo: back", Walls.nogo_of(rec).size(), 15)
	st._nogo_clear()
	eq("Clear all: none; Undo brings them back", [Walls.nogo_of(rec).size(), (func(): st.undo(); return Walls.nogo_of(rec).size()).call()], [0, 15])
	_drag(mv, Vector2(19.5, 11.5), Vector2(25.5, 14.5))
	eq("off the map's edge: nothing past it", Walls.nogo_of(rec).keys().all(func(q): return q.x < 20 and q.y < 12), true)
	mv._canvas.queue_redraw()
	await frames(2)
	if out != "":
		st.press = Vector2(4.5, 8.5)
		st.now = Vector2(4.5, 8.5)
		st.nogo_brush = 3
		await _shot(vp, mv, out.path_join("nogo-brush.png"))
		st.cancel()
	st.pick("nogo")  # off again
	eq("the tool put away: the map's drags move tokens again", [mv._drawing()], [false])
	DmStrip.toggle(mv)
	await frames(2)

	# 6. The wizard's map tool (the user, 2026-12-10: "could it check the map for any unconnected
	# rooms"): a room with a door, one closed in, a loose wall.
	var AT = load("res://core/agent_tools.gd")
	rec["walls"] = []
	rec["nogo"] = [[0, 0], [0, 1]]
	var r1 := Walls.new_room(PackedVector2Array([Vector2(2, 2), Vector2(6, 2), Vector2(6, 6), Vector2(2, 6)]))
	var r2 := Walls.new_room(PackedVector2Array([Vector2(10, 2), Vector2(14, 2), Vector2(14, 6), Vector2(10, 6)]))
	rec["rooms"] = [r1, r2]
	Walls.outline(rec.walls, Walls.pts_of(r1), str(r1.id))
	Walls.outline(rec.walls, Walls.pts_of(r2), str(r2.id))
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(4.5, 6)]), "door", true)
	rec.walls.append(Walls.make(Vector2(8, 8), Vector2(8, 10)))
	var t0 := Time.get_ticks_msec()
	var txt: String = AT.DmTools.map_text(ch)
	var took := Time.get_ticks_msec() - t0
	eq("the wizard's map: room 2 closed in, the loose wall's two ends, the door between room 1 and outside, the no-go count; quick",
		[txt.contains("Room 2 is closed in"), txt.contains("Room 1 is closed in"), txt.contains("loose wall end at (8, 8)"), txt.contains("loose wall end at (8, 10)"),
		txt.contains("between room 1 and outside") or txt.contains("between outside and room 1"), txt.contains("No-go squares: 2"), took < 1500], [true, false, true, true, true, true, true])
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(12.5, 6)]), "door", true)
	rec.walls = rec.walls.filter(func(w): return not (Walls.a_of(w) == Vector2(8, 8)))
	txt = AT.DmTools.map_text(ch)
	eq("a door in room 2 and the loose wall gone: nothing wrong", txt.contains("Nothing looks wrong"), true)
	if not txt.contains("Nothing looks wrong"):
		print(txt)
	eq("the DM's wizard has the map tool; the relay's tools too", [AT.list_for(ch).any(func(x): return x.name == "map"), AT.relay_list(ch).any(func(x): return x.name == "map")], [true, true])
	# A big map stays quick: 60 × 40 squares, 12 rooms.
	var big := {"map": map_path, "grid": {"across": 60, "down": 40}, "walls": [], "rooms": []}
	for k in 12:
		var o := Vector2(2 + (k % 6) * 9, 2 + (k / 6) * 15)
		var rr := Walls.new_room(PackedVector2Array([o, o + Vector2(7, 0), o + Vector2(7, 10), o + Vector2(0, 10)]))
		big.rooms.append(rr)
		Walls.outline(big.walls, Walls.pts_of(rr), str(rr.id))
	t0 = Time.get_ticks_msec()
	var ar: Dictionary = Walls.areas(big.walls, 60, 40)
	took = Time.get_ticks_msec() - t0
	var ids := {}
	for q in ar:
		ids[ar[q]] = true
	print("areas on 60 x 40 with 12 rooms: %d ms" % took)
	eq("60 × 40, 12 closed rooms: 13 areas, under 3 s", [ids.size(), took < 3000], [13, true])

	# 7. Walls and doors on a monster's walk (the user, 2026-12-10: two bandits attacked Eri from "the
	# other side of the wall"; "check through a door and to use it / walk through").
	rec["walls"] = []
	rec["nogo"] = []
	rec["fog"] = false
	var hall := PackedVector2Array([Vector2(10, 2), Vector2(16, 2), Vector2(16, 9), Vector2(10, 9)])
	var hroom := Walls.new_room(hall)
	rec["rooms"] = [hroom]
	Walls.outline(rec.walls, hall, str(hroom.id))
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(10, 6)]), "door", true)
	var di := -1
	for k in rec.walls.size():
		if str(rec.walls[k].get("k", "")) == "door":
			di = k
	var d0 := int(minf(Walls.a_of(rec.walls[di]).y, Walls.b_of(rec.walls[di]).y))  # the door's top: squares (9, d0) | (10, d0)
	eri = mv.current().tokens[1]
	eri.c = 10
	eri.r = d0 - 2
	gob.c = 9
	gob.r = d0 - 2
	eq("side by side across the wall: not in reach; with no wall, it would be", [Walls.in_reach(rec.walls, Rect2i(9, d0 - 2, 1, 1), Rect2i(10, d0 - 2, 1, 1), 1), Walls.in_reach([], Rect2i(9, d0 - 2, 1, 1), Rect2i(10, d0 - 2, 1, 1), 1), mv.reaches(gob, eri, 1)], [false, true, false])
	var ap2 := Fight.approach(Vector2i(9, d0 - 2), 1, Rect2i(10, d0 - 2, 1, 1), 1, [], [], 20, 12, 20, rec.walls, {}, true)
	var inside := func(q: Vector2i) -> bool: return q.x >= 10 and q.x < 16 and q.y >= 2 and q.y < 9
	eq("approach: in through the door (opened before step 2), 4 steps, ends inside beside her", [ap2.reached, ap2.path.size(), ap2.doors, inside.call(ap2.path[-1])], [true, 4, [[2, di]], true])
	var ap3 := Fight.approach(Vector2i(9, d0 - 2), 1, Rect2i(10, d0 - 2, 1, 1), 1, [], [], 20, 12, 20, rec.walls)
	eq("without opening doors (a shut one stops it): no way in, not 'in reach' by the wall", [ap3.reached, ap3.path.any(func(q): return inside.call(q))], [false, false])
	mv.monster_turn.moved = 0
	gob["target"] = "p1"
	rows = DmC.target_chips(mv, gob, Callable())
	tu.add_child(rows)
	var labels := rows.find_children("*", "Label", true, false).map(func(l): return l.text)
	ml = DmC.move_line(mv, gob)
	tu.add_child(ml)
	eq("aimed at Eri: 'behind a wall', with Move", [labels.any(func(x): return x.begins_with("Eri") and x.ends_with("behind a wall")), labels.any(func(x): return x.ends_with("in reach")), _names(ml, "Move").size()], [true, false, 1])
	rows.queue_free()
	ml.queue_free()
	await _move_to(mv, "g1", "p1")
	eq("Move: through the door (now open), inside beside her, 20 ft used", [rec.walls[di].get("open", false), inside.call(Vector2i(int(gob.c), int(gob.r))), mv.reaches(gob, eri, 1), mv.squares_left(gob)], [true, true, true, 2])
	# The attack's walk-in on its card does the same, and says so.
	rec.walls[di]["open"] = false
	gob.c = 9
	gob.r = d0 - 2
	gob["target"] = "p1"
	mv.monster_turn.moved = 0
	var DmCard = load("res://ui/dm_card.gd")
	var ci: Dictionary = await DmCard._close_in(mv, gob, {"name": "Scimitar", "desc": "Melee Weapon Attack: +4 to hit, reach 5 ft., one target."}, {})
	var said: Array = ci.lines.map(func(x): return str(x[0]))
	eq("Scimitar on its card: 'Opens the door.', 'Moves 20 ft to Eri.', rolls", [said.has("Opens the door."), said.has("Moves 20 ft to Eri."), ci.ok], [true, true, true])
	# Already at the shut door, Eri just inside it: it opens the door and attacks, no step.
	rec.walls[di]["open"] = false
	gob.c = 9
	gob.r = d0
	eri.c = 10
	eri.r = d0
	var ap4 := Fight.approach(Vector2i(9, d0), 1, Rect2i(10, d0, 1, 1), 1, [], [], 20, 12, 20, rec.walls, {}, true)
	eq("at the shut door: no step, the door opens for the attack", [ap4.reached, ap4.path.size(), ap4.doors], [true, 0, [[0, di]]])
	# A locked door (the DM's map menu on its knob): the bandit doesn't open it; a wolf opens none.
	var MapMenu = load("res://ui/map_menu.gd")
	gob.c = 3  # off the doorway: a token over the knob gets its own menu, as a tap does
	eri.c = 13
	var knob: Vector2 = mv._sq_px((Walls.a_of(rec.walls[di]) + Walls.b_of(rec.walls[di])) / 2.0)
	eq("the knob is found under the DM's finger", mv.door_at(knob), di)
	MapMenu.open(mv, knob)
	await frames(1)
	var lock_row = mv.find_child("Menu_Lockthedoor", true, false)
	eq("hold the knob: 'Lock the door' in the map menu", lock_row != null, true)
	mv._close_pop()
	rec.walls[di]["lock_side"] = 1  # a player's bolt from before (Antigravity's review, 2026-12-11)
	mv.lock_door(di, true)
	eq("the DM's lock is a lock, not that player's bolt", rec.walls[di].has("lock_side"), false)
	if out != "":
		await _shot(vp, mv, out.path_join("door-locked.png"))
	eq("locked: shut, and kept through the network's clean", [rec.walls[di].get("open", true), Walls.locked(Walls.clean(rec.walls)[di])], [false, true])
	var ap5 := Fight.approach(Vector2i(9, d0 - 2), 1, Rect2i(10, d0 - 2, 1, 1), 1, [], [], 20, 12, 20, rec.walls, {}, true)
	eq("locked: no way in, no door opened", [ap5.reached, ap5.doors, ap5.path.any(func(q): return inside.call(q))], [false, [], false])
	MapMenu.open(mv, knob)
	await frames(1)
	eq("locked: the menu says 'Unlock the door'", mv.find_child("Menu_Unlockthedoor", true, false) != null, true)
	mv._close_pop()
	mv._door_tap(knob)
	eq("the DM's tap opens it, and that unlocks it", [rec.walls[di].get("open", false), Walls.locked(rec.walls[di])], [true, false])
	rec.walls[di]["open"] = false
	var MapView = load("res://ui/map_view.gd")
	eq("a wolf opens no door; a bandit does", [MapView.opens_doors({"art": "wolf"}), MapView.opens_doors({"art": "bandit"})], [false, true])
	# The knob wins over a token standing in the doorway (a tap opens the door, a hold its menu).
	eri.c = 10
	eri.r = d0
	# 2 px inside her token, as a finger presses: the knob itself is exactly her radius from her middle,
	# so float rounding decided it (it flipped when the DM's rail widened, the UI audit #6).
	var ek: int = mv._token_index(str(eri.get("id", "")))
	var kp: Vector2 = knob.move_toward(mv._token_pos(ek, eri, mv._bench()), 2.0)
	eq("Eri on the doorway: a press on the knob is the door's", [mv._token_at(kp) >= 0, mv.on_knob(kp)], [true, true])
	MapMenu.open(mv, kp)
	await frames(1)
	eq("…and its hold menu is the door's (Lock the door)", mv.find_child("Menu_Lockthedoor", true, false) != null, true)
	mv._close_pop()
	# 5e's cover: a line from any corner of yours to any of theirs; a window lets an arrow through.
	var cw := [Walls.make(Vector2(5, 0), Vector2(5, 5))]  # a wall's end at (5, 5)
	eq("just past a wall's end: seen (a corner's line passes; the middles' line doesn't); straight through it: not",
		[Walls.sees(cw, Rect2i(4, 4, 1, 1), Rect2i(5, 5, 1, 1)), Walls.in_reach(cw, Rect2i(4, 4, 1, 1), Rect2i(5, 5, 1, 1), 1), Walls.sees(cw, Rect2i(4, 2, 1, 1), Rect2i(6, 2, 1, 1))], [true, false, false])
	# Big bodies and walls (Duet's code check and patch, 2026-12-17): each square of a Large, Huge or
	# Gargantuan body takes the step, and it can't end straddling a wall.
	var longw := [Walls.make(Vector2(0, 5), Vector2(20, 5))]
	eq("a Large body can't step across a wall", Walls.blocks(longw, Vector2i(5, 3), Vector2i(5, 4), 2), true)
	eq("a Large or Gargantuan body's walk stops at the wall (its lowest row 4)",
		[Walls.reach(longw, Vector2i(5, 0), 8, 0, 0, 2).keys().any(func(p): return p.y + 1 >= 5), Walls.reach(longw, Vector2i(5, 0), 8, 0, 0, 4).keys().any(func(p): return p.y + 3 >= 5)], [false, false])
	var stub := [Walls.make(Vector2(4, 0), Vector2(4, 1))]
	eq("a Huge body doesn't straddle a short wall", Walls.reach(stub, Vector2i(0, 0), 4, 0, 0, 3).has(Vector2i(2, 0)), false)
	eq("a Medium step is as before (beside the wall, not through it)", [Walls.blocks(longw, Vector2i(5, 3), Vector2i(5, 4), 1), Walls.blocks(longw, Vector2i(5, 4), Vector2i(5, 5), 1)], [false, true])
	# An area spell's range by the table's count (a diagonal step is one square), to the area's point;
	# a cube to its nearest face (Duet: Shatter 47 ft away said 67).
	var AreaS = load("res://core/area.gd")
	eq("Shatter on the diagonal: 48 ft, not 67; a cube to its nearest face: 53; a Large caster from its nearest square: 45",
		[AreaS.feet_from({"c": 0, "r": 0}, {"shape": "sphere", "at": Vector2(10, 10)}, 5), AreaS.feet_from({"c": 0, "r": 0}, {"shape": "cube", "box": Rect2(11, 0, 4, 4)}, 5),
		AreaS.feet_from({"c": 0, "r": 0}, {"shape": "sphere", "at": Vector2(10.5, 1.5)}, 5, 2)], [48, 53, 45])
	var win := [Walls.make(Vector2(5, 0), Vector2(5, 10), "window")]
	eq("a window: an arrow or a spell sees through, a melee reach doesn't", [Walls.sees(win, Rect2i(3, 4, 1, 1), Rect2i(7, 4, 1, 1), true), Walls.sees(win, Rect2i(3, 4, 1, 1), Rect2i(7, 4, 1, 1))], [true, false])
	# A monster's crossbow at Eri behind the shut door: total cover, no roll.
	rec.walls[di]["open"] = false
	gob.c = 3
	gob.r = d0 - 2
	eri.c = 12
	eri.r = d0 - 2
	DmCard._state(mv, gob).erase("blocked")
	var bow := {"name": "Light Crossbow", "desc": "Ranged Weapon Attack: +3 to hit, range 80/320 ft., one target."}
	var cb: Dictionary = await DmCard._close_in(mv, gob, bow, {})
	eq("a crossbow at Eri behind the wall: no roll, 'total cover'", [cb.ok, cb.lines.size() > 0 and str(cb.lines[0][0]).contains("total cover")], [false, true])
	rec.walls[di]["open"] = true
	gob.r = d0  # in line with the doorway
	eri.r = d0
	cb = await DmCard._close_in(mv, gob, bow, {})
	eq("…the door open and her in sight through it: it shoots", cb.ok, true)
	if not cb.ok:
		print(cb.lines)
	rec.walls[di]["open"] = false
	# A room with no door: it can't get in, and the card says she's behind a wall.
	rec.walls.remove_at(di)
	Walls.outline(rec.walls, hall, str(hroom.id))
	gob.c = 9
	gob.r = d0 - 2
	eri.c = 10
	eri.r = d0 - 2
	mv.monster_turn.moved = 0
	DmCard._state(mv, gob).erase("blocked")
	ci = await DmCard._close_in(mv, gob, {"name": "Scimitar", "desc": "Melee Weapon Attack: +4 to hit, reach 5 ft., one target."}, {})
	said = ci.lines.map(func(x): return str(x[0]))
	eq("no door: no roll, 'behind a wall, with no way round'", [ci.ok, said.any(func(x): return x.begins_with("Eri is behind a wall, with no way round"))], [false, true])
	if ci.ok or not said.any(func(x): return x.begins_with("Eri is behind a wall")):
		print(said)

	# 8. An enemy beside you while your target is far (the user, 2026-12-10: Eri's Fire Bolt went to a
	# far one; "if their target moved, and another enemy got in range, then to show the target
	# picker again").
	var TargetPick = load("res://ui/target_pick.gd")
	rec["walls"] = []
	var toks: Array = mv.current().tokens
	toks.append({"id": "me1", "name": "Lia", "me": true, "c": 1, "r": 10})
	toks.append({"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 2, "r": 10, "hp": 7})
	gob.c = 12
	gob.r = 2
	await frames(2)
	eq("your target far, Goblin 2 beside you: it's the threat", str(TargetPick.threat_near(self, "g1").get("id", "")), "g2")
	eq("your target is Goblin 2: no threat", TargetPick.threat_near(self, "g2").is_empty(), true)
	toks[-1].hp = 0
	eq("Goblin 2 down at 0 HP: no threat", TargetPick.threat_near(self, "g1").is_empty(), true)
	toks[-1].hp = 7
	rec.walls.append(Walls.make(Vector2(2, 9), Vector2(2, 12)))
	eq("Goblin 2 across a wall: no threat", TargetPick.threat_near(self, "g1").is_empty(), true)
	rec.walls = []
	TargetPick.told("g1", "g2")
	eq("asked once (the far one kept on purpose): not asked again for the same two", TargetPick.threat_near(self, "g1").is_empty(), true)
	TargetPick._told = {}

	# 9. The picker: says why, drags by its top, and opens where it was put (the user, 2026-12-10:
	# "needs to be able to be dragged and then remember where it was put at").
	var pk = TargetPick.new()
	pk._why = "Goblin 2 is right beside you."
	eq("the picker opens", pk.setup(self, t, "Fire Bolt", 120), true)
	root.add_child(pk)
	await frames(4)
	var card: Control = pk.find_child("Card", true, false)
	var head: Control = pk.find_child("Grip", true, false)
	var why: Label = pk.find_child("Why", true, false)
	eq("its line says who's beside you", why.text if why != null else "", "Goblin 2 is right beside you.")
	if out != "":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("picker-beside.png"))
	var was: Vector2 = card.global_position
	var at0: Vector2 = head.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at0
	press.global_position = at0
	head.gui_input.emit(press)  # straight to its top (a headless window routes no mouse)
	for k in range(1, 6):
		var mm := InputEventMouseMotion.new()
		mm.position = at0 + Vector2(-20, 14) * k
		mm.global_position = mm.position
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		head.gui_input.emit(mm)
	var rel := press.duplicate()
	rel.pressed = false
	rel.position = at0 + Vector2(-100, 70)
	rel.global_position = rel.position
	head.gui_input.emit(rel)
	await frames(2)
	var vsz: Vector2 = card.get_viewport_rect().size
	var want: Vector2 = (was + Vector2(-100, 70)).clamp(Vector2.ZERO, (vsz - card.size).max(Vector2.ZERO)) - was  # on screen whole (a narrow window: the left edge)
	eq("dragged by its top: moved 100 left (to the edge at most), 70 down", (card.global_position - was).distance_to(want) < 0.5, true)
	if (card.global_position - was).distance_to(want) >= 0.5:
		print("moved ", card.global_position - was, " want ", want)
	var cf := ConfigFile.new()
	cf.load("user://app.cfg")
	eq("its place kept on this device", cf.has_section_key("places", "pick"), true)
	var put: Vector2 = card.global_position
	pk._finish({"cancel": true})
	await frames(2)
	var pk2 = TargetPick.new()
	pk2.setup(self, t, "Longsword", 5)
	root.add_child(pk2)
	await frames(4)
	var card2: Control = pk2.find_child("Card", true, false)
	eq("the next one opens where it was put", card2.global_position.distance_to(put) < 2.0, true)
	if card2.global_position.distance_to(put) >= 2.0:
		print("put ", put, " opened ", card2.global_position)
	eq("no enemy beside you: no line", pk2.find_child("Why", true, false), null)
	pk2._finish({"cancel": true})
	# Your target behind a wall (the user, 2026-12-10: Eri's Fire Bolt flew out of her room at an
	# old target that had moved): asked again, its row says so.
	await frames(2)
	toks[-2]["target"] = "g1"  # Lia's
	gob.c = 6
	gob.r = 10
	rec.walls.append(Walls.make(Vector2(4, 8), Vector2(4, 12)))
	eq("Fire Bolt's 120 ft reaches Bandit 5, but a wall is between: can't reach (asks again)", [TargetPick.can_reach(self, "g1", 120), TargetPick.can_reach(self, "g2", 5)], [false, true])
	var pk3 = TargetPick.new()
	pk3.setup(self, t, "Fire Bolt", 120)
	root.add_child(pk3)
	await frames(3)
	if out != "":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("picker-wall.png"))
	var l3: Array = pk3.find_children("*", "Label", true, false).map(func(l): return l.text)
	eq("its row: 'behind a wall', 'A wall is between you and Bandit 5…'", [l3.has("behind a wall"), l3.any(func(x): return x.begins_with("A wall is between you and Bandit 5"))], [true, true])
	pk3._finish({"cancel": true})
	rec.walls = []
	eq("an upright phone: the picker is four fifths of the width", [K.pick_width(Vector2(412, 900)) < 340.0, K.pick_width(Vector2(1200, 720))], [true, 380.0])
	# The heal picker ("Who is it for?") keeps the same place.
	eq("the heal picker uses the same drag", FileAccess.get_file_as_string("res://ui/heal_pick.gd").contains("K.drag_keep(card, head, \"pick\")"), true)
	toks.pop_back()
	toks.pop_back()

	# 10. Door checks (the user's picks C and Y, 2026-12-10: mockups/shots/app/door-check-options.jpg):
	# the file (data/checks.json), the engine (core/checks.gd), the DM's pick on a monster's bash with
	# the dice's answer ticked, the door's DC on its knob, and a player's card on the door's outline.
	var Checks = load("res://core/checks.gd")
	var DoorCard = load("res://ui/door_card.gd")
	var CombatLog = load("res://ui/combat_log.gd")
	var Mon = load("res://core/monsters.gd")
	eq("the file: Pick the lock is Dexterity (Sleight of Hand), DC 15, an action; Lock it a bonus action",
		[Checks.said(Checks.of("pick_lock")), int(Checks.of("pick_lock").dc), Checks.cost_said(Checks.of("pick_lock")), Checks.cost_said(Checks.of("lock")), Checks.cost_said(Checks.of("open"))],
		["Dexterity (Sleight of Hand)", 15, "action", "bonus action", ""])
	rec["walls"] = []
	Walls.outline(rec.walls, hall, str(hroom.id))
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(10, 6)]), "door", true)
	for k in rec.walls.size():
		if str(rec.walls[k].get("k", "")) == "door":
			di = k
	var out_p := Vector2(9.5, d0 + 0.5)  # beside the doorway, outside
	var in_p := Vector2(10.5, d0 + 0.5)  # and inside
	var acts := func(p: Vector2) -> Array: return Checks.door_acts(rec.walls[di], p).map(func(c): return str(c.id))
	eq("a shut door: Open it, Lock it", acts.call(out_p), ["open", "lock"])
	var in_side: int = Walls.side_of(rec.walls[di], in_p)
	Checks.apply(rec.walls[di], "lock", in_side)
	eq("locked from inside: inside, Unlock it; outside, Pick the lock and Force it open", [acts.call(in_p), acts.call(out_p)], [["unlock"], ["pick_lock", "force_door"]])
	rec.walls[di]["dc"] = 20
	var cl: Dictionary = Walls.clean(rec.walls)[di]
	eq("its lock's side and its DC kept through the network's clean", [cl.get("locked"), cl.get("lock_side"), cl.get("dc")], [true, in_side, 20])
	rec.walls[di].erase("dc")
	Checks.apply(rec.walls[di], "burst")
	eq("burst: open and unlocked; then Shut it", [rec.walls[di].open, Walls.locked(rec.walls[di]), rec.walls[di].has("lock_side"), acts.call(out_p)], [true, false, false, ["shut"]])
	Checks.apply(rec.walls[di], "shut")
	eq("beside: by the doorway, or at its corner; not a square off", [Walls.beside(rec.walls[di], Rect2i(9, d0, 1, 1)), Walls.beside(rec.walls[di], Rect2i(9, d0 - 1, 1, 1)), Walls.beside(rec.walls[di], Rect2i(8, d0, 1, 1))], [true, true, false])
	var lia := {"identity": {"name": "Lia"}, "abilities": {"str": {"base": 10.0}, "dex": {"base": 16.0}, "con": {"base": 12.0}, "int": {"base": 10.0}, "wis": {"base": 10.0}, "cha": {"base": 10.0}},
		"classes": [{"name": "Rogue", "level": 4, "hitDie": 8.0}], "modifiers": [{"type": "proficiency", "subType": "thieves-tools"}]}
	var pb: Dictionary = Checks.player_bonus(lia, Checks.of("pick_lock"))
	eq("Thieves' Tools, not Sleight of Hand: DEX + proficiency (3 + 2), no advantage", [pb.bonus, pb.label, pb.adv], [5, "Thieves' Tools", ""])
	lia.modifiers.append({"type": "proficiency", "subType": "sleight-of-hand"})
	pb = Checks.player_bonus(lia, Checks.of("pick_lock"))
	eq("both: Sleight of Hand's +5, and in 2014 no more than that", [pb.bonus, pb.adv], [5, ""])
	pb = Checks.player_bonus(lia.merged({"meta": {"rules": "2024", "rulesSet": true}}), Checks.of("pick_lock"))
	eq("…with advantage in 2024", [pb.bonus, pb.adv], [5, "Sleight of Hand and Thieves' Tools"])
	var rp: Dictionary = Checks.roll_player(lia, Checks.of("pick_lock"), 15, 12)
	eq("her own d20, 12: 17 against 15 works", [rp.total, rp.ok, Checks.sum_said(rp)], [17, true, "12 + 5 = 17"])
	var bashc: Dictionary = Checks.of("bash_door")
	eq("a monster's Athletics: a gladiator's +10; an ogre's STR, +4", [Checks.monster_bonus(Mon.stats("gladiator"), bashc), Checks.monster_bonus(Mon.stats("ogre"), bashc)], [10, 4])
	eq("who bashes: a bandit and a brown bear (Large); not a wolf or an ooze",
		[Checks.can_bash({"art": "bandit"}), Checks.can_bash({"art": "brown-bear"}), Checks.can_bash({"art": "wolf"}), Checks.can_bash({"art": "gray-ooze"})], [true, true, false, false])

	# Y: the bandit outside the locked door, Eri just inside it, across the wall.
	var lock_up := func():
		rec.walls[di]["open"] = false
		rec.walls[di]["locked"] = true
		rec.walls[di].erase("lock_side")
		gob.c = 9
		gob.r = d0 - 2
		eri.c = 10
		eri.r = d0 - 2
		mv.monster_turn.moved = 0
		DmCard._state(mv, gob).erase("blocked")
	lock_up.call()
	net.combat_log = []
	DoorCard.auto = 1
	await _move_to(mv, "g1", "p1")
	var bl: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "check")
	eq("the DM lets it burst: open, unlocked, the bandit inside beside her", [rec.walls[di].get("open", false), Walls.locked(rec.walls[di]), mv.reaches(gob, eri, 1)], [true, false, true])
	eq("the history: Bandit 5, Bash the door, the DM's pick, the door as it was",
		[bl.size(), str(bl[0].get("who", "")) if bl.size() else "", str(bl[0].get("what", "")) if bl.size() else "", bl[0].get("call") if bl.size() else null, bl[0].get("was") if bl.size() else null],
		[1, "Bandit 5", "Bash the door", true, {"open": false, "locked": true}])
	if bl.size():
		eq("its words: the DC on the DM's screen only", [CombatLog.words(bl[0], t, true)[1].contains("DC 15"), CombatLog.words(bl[0], t)[1].contains("DC")], [true, false])
		CombatLog.undo_door(mv, net, bl[0])
		eq("the DM's Undo: shut and locked again, the line marked", [rec.walls[di].get("open", false), Walls.locked(rec.walls[di]), net.log_entry(str(bl[0].id)).get("undone", false)], [false, true, true])
	lock_up.call()
	DoorCard.auto = 0
	await _move_to(mv, "g1", "p1")
	eq("the DM says it holds: still locked; the bandit outside at the door, not at her", [Walls.locked(rec.walls[di]), int(gob.c) < 10, Walls.beside(rec.walls[di], Rect2i(int(gob.c), int(gob.r), 1, 1)), mv.reaches(gob, eri, 1)], [true, true, true, false])
	lock_up.call()
	DoorCard.auto = 1
	ci = await DmCard._close_in(mv, gob, {"name": "Scimitar", "desc": "Melee Weapon Attack: +4 to hit, reach 5 ft., one target."}, {})
	said = ci.lines.map(func(x): return str(x[0]))
	eq("its attack's walk-in: 'Bashes the door (…): it bursts open.', then no roll (its action)",
		[said.any(func(x): return x.begins_with("Bashes the door") and x.ends_with("it bursts open.")), said.any(func(x): return x.begins_with("Its action went on the door")), ci.ok], [true, true, false])
	# The real card: the roll first, two choices, the dice's ticked; the DM taps one.
	lock_up.call()
	DoorCard.auto = -1
	_move_to(mv, "g1", "p1")
	for k in 60:  # it walks to the door first, a square every 0.14 s
		if mv.find_child("BashCard", true, false) != null:
			break
		await create_timer(0.05).timeout
	await frames(2)
	var bc = mv.find_child("BashCard", true, false)
	var bc_l: Array = bc.find_children("*", "Label", true, false).map(func(l): return l.text) if bc != null else []
	eq("the DM's card: '… bashes the door', the roll against DC 15, both choices, one ticked as the dice's",
		[bc != null, bc_l.any(func(x): return x.contains("vs DC 15")), mv.find_child("Bash_open", true, false) != null, mv.find_child("Bash_holds", true, false) != null, bc_l.filter(func(x): return x.ends_with(" · the dice")).size()],
		[true, true, true, true, 1])
	if out != "":
		await _shot(vp, mv, out.path_join("door-bash.png"))
	var hold_row = mv.find_child("Bash_holds", true, false)
	if hold_row != null:
		_press(hold_row)
	for k in 40:
		if not mv._walking:
			break
		await create_timer(0.05).timeout
	eq("the DM tapped 'The door holds': locked, the walk over", [Walls.locked(rec.walls[di]), mv._walking], [true, false])
	# History: a door that held is told to all, a shut secret one to the DM alone (the review, 2026-12-27).
	var Log := load("res://ui/combat_log.gd")
	var bashes := func() -> Array: return net.combat_log.filter(func(e): return str(e.get("what", "")) == "Bash the door")
	var told0: Array = bashes.call()
	lock_up.call()
	rec.walls[di]["tex"] = "secret"
	DoorCard.auto = 0
	_move_to(mv, "g1", "p1")
	for k in 60:
		if bashes.call().size() > told0.size() and not mv._walking:
			break
		await create_timer(0.05).timeout
	var told1: Array = bashes.call()
	eq("the door that held is in the players' History, the secret one that held only in the DM's",
		[told0.size() > 0 and Log.shown(told0[-1], false), told1.size() - told0.size(), Log.shown(told1[-1], false), Log.shown(told1[-1], true), Walls.locked(rec.walls[di])], [true, 1, false, true, true])
	rec.walls[di].erase("tex")
	DoorCard.auto = -1
	# The door's DC, on its knob's menu.
	gob.c = 3
	eri.c = 13
	var knob2: Vector2 = mv._sq_px((Walls.a_of(rec.walls[di]) + Walls.b_of(rec.walls[di])) / 2.0)
	MapMenu.open(mv, knob2)
	await frames(1)
	var dc20 = mv.find_child("DC_20", true, false)
	eq("the knob's menu: How hard to open, DC 10 15 20 25", [mv.find_child("DC_10", true, false) != null, dc20 != null, mv.find_child("DC_25", true, false) != null], [true, true, true])
	if dc20 != null:
		_press(dc20)
	eq("DC 20 picked: the door's own, for picking and bashing", [rec.walls[di].get("dc"), Checks.dc(rec.walls[di], bashc), Checks.dc(rec.walls[di], Checks.of("pick_lock"))], [20, 20, 20])
	rec.walls[di].erase("dc")

	# C: a player's card. Lia's map on her own device, beside the door outside.
	var keep_role: String = net.role
	var keep_fight: Dictionary = net.fight
	net.role = ""
	net.fight = {}
	var pch: Dictionary = lia.duplicate(true)
	pch["maps"] = [{"map": map_path, "grid": rec.grid.duplicate(), "walls": rec.walls.duplicate(true), "tokens": [{"id": "me1", "name": "Lia", "me": true, "c": 9, "r": d0}]}]
	var vp2 := SubViewport.new()
	vp2.size = Vector2i(1200, 720)
	vp2.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp2)
	var pv = load("res://ui/map_view.gd").new().setup(pch, t)
	vp2.add_child(pv)
	pv.size = Vector2(vp2.size)
	await frames(4)
	pv._fit()  # its own view: the DM's of this map (beside the DM's rail and column) is kept for its size, smaller
	var pw: Array = pv.current().walls
	Checks.apply(pw[di], "unlock")
	Checks.apply(pw[di], "shut")
	var dmid: Vector2 = (Walls.a_of(pw[di]) + Walls.b_of(pw[di])) / 2.0
	eq("not the DM's map: no knobs; the door's outline is found under her finger", [pv._dm_here(), DoorCard.door_near(pv, pv._sq_px(dmid))], [false, di])
	_tap(pv, dmid)
	await frames(2)
	eq("Lia taps the door's outline: its card, with Open it and Lock it",
		[pv.find_child("DoorCard", true, false) != null, pv.find_child("Door_open", true, false) != null, pv.find_child("Door_lock", true, false) != null], [true, true, true])
	if out != "":
		await _shot(vp2, pv, out.path_join("door-card.png"))
	var lock_btn = pv.find_child("Door_lock", true, false)
	if lock_btn != null:
		_press(lock_btn)
	await frames(1)
	var out_side: int = Walls.side_of(pw[di], out_p)
	eq("Lock it: locked from her side, outside; from there the card offers Unlock it", [Walls.locked(pw[di]), int(pw[di].get("lock_side", 0)), Checks.door_acts(pw[di], out_p).map(func(c): return str(c.id))], [true, out_side, ["unlock"]])
	Checks.apply(pw[di], "lock", -out_side)  # now bolted from inside
	DoorCard.found_file = dir.path_join("doors_found.json")
	DoorCard._read = true
	DoorCard.found.clear()
	DoorCard.open(pv, di)
	await frames(1)
	var rl: Array = pv.find_children("*", "Label", true, false).map(func(l): return l.text)
	eq("bolted from inside, not tried yet: it looks shut (Open it), no Pick the lock yet",
		[rl.has("Shut"), rl.has("Locked"), pv.find_child("Door_open", true, false) != null, pv.find_child("Door_pick_lock", true, false) != null], [true, false, true, false])
	pv._close_pop()
	await DoorCard.act(pv, pw[di].a, pw[di].b, Checks.of("open"))
	await frames(1)
	rl = pv.find_children("*", "Label", true, false).map(func(l): return l.text)
	eq("Open it: 'It's locked.' (the door as it was), and now Pick the lock and Force it open", [rl.has("It's locked."), rl.has("Locked"), Walls.locked(pw[di]), pw[di].get("open", false),
		pv.find_child("Door_pick_lock", true, false) != null, pv.find_child("Door_force_door", true, false) != null], [true, true, true, false, true, true])
	var subs := func(n: String) -> Array:
		var row = pv.find_child(n, true, false)
		return [] if row == null else row.find_children("*", "Label", true, false).map(func(l): return l.text)
	DoorCard.found.clear()
	DoorCard._read = false
	eq("found locks kept on the device: after a restart it still looks locked to her", [DoorCard.looks(pv, pw[di], out_p), FileAccess.file_exists(DoorCard.found_file)], ["locked", true])
	eq("no Thieves' Tools in her bag: Pick the lock greyed, 'needs Thieves' Tools'; Force it open still there", [subs.call("Door_pick_lock").has("needs Thieves' Tools"), subs.call("Door_force_door").has("Athletics")], [true, true])
	if out != "":
		await _shot(vp2, pv, out.path_join("door-tried.png"))
	pv._close_pop()
	pv.ch["items"] = [{"name": "Thieves’ Tools", "quantity": 1}]
	DoorCard.open(pv, di)
	await frames(1)
	eq("with them in her bag (the sheet's own apostrophe): Pick the lock, Sleight of Hand", subs.call("Door_pick_lock"), ["Pick the lock", "Sleight of Hand"])
	pv._close_pop()
	# The door from the map's menu: her token stands in the doorway, so a tap there is hers.
	var MM = load("res://ui/map_menu.gd")
	MM.open(pv, pv._sq_px(Vector2(9.5, d0 + 0.5)))
	await frames(1)
	var drow = pv.find_child("Menu_Thedoor…", true, false)
	eq("held on her token by the door: The door… (locked), in the menu", [drow != null, subs.call("Menu_Thedoor…")], [true, ["The door…", "locked"]])
	if out != "":
		await _shot(vp2, pv, out.path_join("door-hold.png"))
	if drow != null:
		_press(drow)
	await frames(1)
	eq("…opens the door's card", pv.find_child("DoorCard", true, false) != null, true)
	pv._close_pop()
	MM.open(pv, pv._sq_px(Vector2(6.5, d0 + 0.5)))
	await frames(1)
	eq("held three squares off: no door in the menu", pv.find_child("Menu_Thedoor…", true, false) == null, true)
	pv._close_pop()
	await DoorCard.act(pv, pw[di].a, pw[di].b, Checks.of("pick_lock"))
	await frames(2)
	rl = pv.find_children("*", "Label", true, false).map(func(l): return l.text)
	var gave: bool = rl.has("Click. The lock gives.")
	eq("the roll's result on her card, and the door as it says", [pv.find_child("DoorResult", true, false) != null, gave or rl.has("The lock holds."), Walls.locked(pw[di]) != gave], [true, true, true])
	if out != "":
		await _shot(vp2, pv, out.path_join("door-picked.png"))
	pv._close_pop()
	pv.current().tokens[0].c = 6
	DoorCard.open(pv, di)
	await frames(1)
	rl = pv.find_children("*", "Label", true, false).map(func(l): return l.text)
	eq("three squares off: 'Walk up to the door first.'", rl.has("Walk up to the door first."), true)
	pv._close_pop()
	pv.current().tokens[0].c = 9
	# A fight she's in (outside one, the door goes by the walking rule: tests/door_turn_check.gd).
	net.fight = keep_fight.duplicate(true)
	DoorCard.open(pv, di)
	await frames(1)
	rl = pv.find_children("*", "Label", true, false).map(func(l): return l.text)
	eq("a fight she isn't in: not 'On your turn.'", rl.has("On your turn."), false)
	pv._close_pop()
	net.fight.list.append({"id": "me1", "name": "Lia", "dev": net.device_id(), "init": 3, "d": 1, "tie": 10, "conds": []})
	DoorCard.open(pv, di)
	await frames(1)
	rl = pv.find_children("*", "Label", true, false).map(func(l): return l.text)
	eq("in a fight, someone else's turn: 'On your turn.'", rl.has("On your turn."), true)
	pv._close_pop()
	net.fight = keep_fight
	# The network: a guest's act goes to the host, and the host's map changes (then every screen's).
	net.role = "guest"
	net._out.clear()
	net.door_do(pw[di].a, pw[di].b, "burst", 0)
	eq("a guest's act goes to the host", net._out.any(func(x): return x.get_string_from_utf8().contains("\"door_do\"")), true)
	net._out.clear()
	net.role = "host"
	rec.walls[di]["locked"] = true
	rec.walls[di]["open"] = false
	net._door_in({"file": net.shared_file, "a": pw[di].a, "b": pw[di].b, "does": "burst", "side": 0})
	eq("the host's map: that door bursts open", [rec.walls[di].get("open", false), Walls.locked(rec.walls[di])], [true, false])
	eq("a line of a player's check, for the DM and for the players", [CombatLog.words({"k": "check", "who": "Lia", "what": "Pick the lock", "total": 17, "dc": 15, "ok": true, "said": "Click. The lock gives."}, t, true).slice(0, 2),
		CombatLog.words({"k": "check", "who": "Lia", "what": "Pick the lock", "total": 17, "dc": 15, "ok": true, "said": "Click. The lock gives."}, t).slice(0, 2)],
		[["Lia: Pick the lock", "17 · Click. The lock gives. · DC 15"], ["Lia: Pick the lock", "17 · Click. The lock gives."]])
	net.role = keep_role
	vp2.queue_free()
	DoorCard.auto = -1

	net.role = ""
	net.shared_file = ""
	net.fight = {}
	net.peers.erase(99)
	vp.queue_free()
	tu.queue_free()
	await frames(2)
	print("move_check: %d failed" % fails)
	quit(1 if fails else 0)
