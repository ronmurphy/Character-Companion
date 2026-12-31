# Reminders when a turn starts (the user, 2026-12-24; core/reminders.gd, ui/turn_flash.gd): the words for
# both years, who did it, never a hidden monster's name; the DM's ring and line; a held creature left
# behind (Bring along, Let go); a player's glow and line; the switch; a Prone monster gets up for half its
# speed and crawls for double, and so does a player.
#   godot --headless --path app -s res://tests/reminders_check.gd -- DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Fight := preload("res://core/fight.gd")
const Reminders := preload("res://core/reminders.gd")
const Play := preload("res://core/play.gd")

var fails := 0
var net
var mv

func ok(what: String, yes: bool, got = null) -> void:
	if yes:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got)

func eq(what: String, got, want) -> void:
	ok(what, got == want, "%s, want %s" % [got, want])

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func cond(id: String, n: String, on := true, left := -1, more := {}) -> void:
	net.fight_op({"op": "cond", "id": id, "n": n, "on": on, "left": left}.merged(more))

func words(id: String, me := false, hide := {}, what := "short") -> Array:
	return Reminders.of(net, Fight.entry(net.fight, id), me, hide).map(func(r): return r[what])

func turn(id: String) -> void:
	net.fight["cur"] = id
	net.fight["round"] = int(net.fight.round) + 1
	net.fight_changed.emit()

func labels(n: Node) -> String:
	return " | ".join(n.find_children("*", "Label", true, false).map(func(l): return l.text)) if n != null else "(none)"

func flash(of: Node, what := "turn") -> Control:
	for c in of.get_children():
		if str(c.get_meta("reminder", "")) == what and not c.is_queued_for_deletion():
			return c
	return null

func press(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = at
		ev.position = at
		c.gui_input.emit(ev)

func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(45.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.36, 0.3))
	var pic := dir.path_join("rem-map.png")
	img.save_png(pic)
	var dm := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": pic, "table": true, "named": true,
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5},
		"tokens": [{"id": "g1", "name": "Kenny (Bandit)", "art": "bandit", "ed": "2014", "c": 5, "r": 5, "hp": 11},
			{"id": "p1", "name": "Eri", "owner": "dev-eri", "color": "#4fb36b", "c": 6, "r": 5},
			{"id": "p2", "name": "Mira", "owner": "dev-mira", "color": "#4f6bb3", "c": 14, "r": 9}]}]}
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = dm
	net.shared_file = load("res://core/map_photo.gd").map_file(dm.maps[0])
	var f := Fight.start(dm.maps[0].tokens, net.device_id())
	f["round"] = 1
	f["cur"] = "p2"
	for e in f.list:
		e["init"] = 10
	net.fight = f
	for d in [["dev-eri", "Eri"], ["dev-mira", "Mira"]]:
		net.peers[net.peers.size() + 90] = {"state": "in", "device": d[0], "name": d[1], "char": "", "out": []}

	# ---------- 1. The words ----------
	eq("nothing on it: no reminder", words("g1"), [])
	for y in ["2014", "2024"]:
		mv = null
		net.table_token("g1")["ed"] = y
		cond("g1", "Stunned")
		eq("Stunned, %s: the turn is lost in 2014; it can still walk in 2024" % y, words("g1"), ["Stunned: its turn is lost"] if y == "2014" else ["Stunned: no actions"])
		cond("g1", "Stunned", false)
	net.table_token("g1")["ed"] = "2014"
	cond("g1", "Paralyzed")
	cond("g1", "Poisoned")
	eq("a lost turn says only that", words("g1"), ["Paralyzed: its turn is lost"])
	cond("g1", "Paralyzed", false)
	cond("g1", "Unconscious", true, 3, {"wake": true, "by": "dev-mira", "spell": "Sleep"})
	eq("Sleep: damage wakes it", words("g1"), ["Asleep: damage wakes it"])
	cond("g1", "Unconscious", false)
	cond("g1", "Prone", false)
	cond("g1", "Charmed", true, 1, {"who": "p2"})
	eq("the worst first, two at most, the rounds left", words("g1"), ["Charmed: can't attack Mira (1 round left)", "Poisoned: attacks at disadvantage"])
	cond("g1", "Frightened", true, -1, {"who": "p1"})
	eq("three on it: the worst two", words("g1"), ["Frightened of Eri: can't go closer", "Charmed: can't attack Mira (1 round left)"])
	for n in ["Charmed", "Frightened", "Poisoned"]:
		cond("g1", n, false)
	eq("off: whose they were goes too", Fight.entry(net.fight, "g1").has("src"), false)
	cond("g1", "Charmed")
	eq("put on again and nobody says whose: no name", words("g1"), ["Charmed: can't attack the charmer"])
	cond("g1", "Charmed", false)
	cond("g1", "Restrained", true, -1, {"by": "dev-mira", "spell": "Web"})
	eq("a spell's: its name", words("g1"), ["Restrained by Web: can't move"])
	cond("g1", "Restrained", false)
	cond("g1", "Prone")
	eq("Prone", words("g1"), ["Prone: standing up takes half its speed"])
	cond("g1", "Prone", false)
	net.fight_op({"op": "mastery", "on": true, "id": "g1", "p": "Sap", "by": "p1", "name": "Eri", "uid": "u1"})
	eq("sapped (2024)", words("g1"), ["Sapped: its next attack is at disadvantage"])
	net.fight_op({"op": "mastery", "on": false, "id": "g1", "uid": "u1"})

	# ---------- 2. Who holds whom ----------
	net.log_put({"id": "gr1", "k": "grapple", "what": "Grapple", "who": "Eri", "dev": "dev-eri", "to": "Kenny (Bandit)", "to_id": "g1", "won": true, "gap": 1, "rules": "2014", "at": 1.0})
	cond("g1", "Grappled")
	eq("a player's grapple: by its line in the history", words("g1"), ["Held by Eri: can't move"])
	eq("…and the line says the way out", words("g1", false, {}, "long"), ["Held by Eri: it can't move. Escaping takes its action."])
	eq("the one holding: don't forget it", words("p1"), ["Holding Kenny: moving costs double"])
	cond("p1", "Frightened", true, 2, {"who": "g1"})
	eq("a player's own screen: you", words("p1", true, {}, "long")[0], "Frightened of Kenny: you can't move closer, and your attacks and checks have disadvantage while Kenny is in sight (2 rounds left).")
	ok("a monster this player can't see: never its name", not "Kenny" in str(words("p1", true, {"g1": {}}, "long") + words("p1", true, {"g1": {}})), words("p1", true, {"g1": {}}, "long"))
	var was_ch: Dictionary = net.ch
	net.ch = {"state": {"aura": {"no": ["Frightened"], "no_by": "Arthas"}}}
	eq("…in a paladin's Aura of Courage it does nothing", words("p1", true)[0], "Frightened: not in Arthas's aura")
	eq("…only on their own screen: the aura is on their sheet", words("p1")[0], "Frightened of Kenny: can't go closer (2 rounds left)")
	net.ch = was_ch
	cond("p1", "Frightened", false)

	# From a save they failed (core/table_net.gd take_hit → sheet_conds): the monster's name comes along.
	net._fight_apply_one("dev-mira", {"op": "sheet_conds", "names": ["Frightened"], "ds": {}, "src": {"Frightened": "g1"}})
	eq("a failed save's: frightened of the one who made them roll", words("p2"), ["Frightened of Kenny: can't go closer"])

	# ---------- 3. The DM's map ----------
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	mv = load("res://ui/map_view.gd").new().setup(dm, t)
	root.add_child(mv)
	mv.size = Vector2(1200, 720)
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character({}, "obsidian")
	tu.active = true
	tu.force_mode = "list"
	await frames(6)
	turn("g1")
	await frames(4)
	var fl := flash(mv)
	ok("its turn starts: a ring on its token with the words", fl != null and fl.id == "g1" and "Held by Eri: can't move" in labels(fl), labels(fl))
	var spot: Dictionary = mv.token_spot("g1")
	ok("…round the token itself", fl != null and not spot.is_empty() and spot.at.distance_to(mv._sq_px(Vector2(5.5, 5.5)) + mv._canvas.global_position - mv.global_position) < 2.0, spot)
	ok("…and the app's own label gives way", mv.flashing("g1"))
	ok("the words let the map's taps through", fl != null and fl.find_children("*", "Control", true, false).all(func(c): return c.mouse_filter == Control.MOUSE_FILTER_IGNORE))
	var box = tu.find_child("MonsterTurn", true, false)
	ok("a line in its row of the turn order", box != null and "Escaping takes its action" in labels(box), labels(box))
	ok("…once: the move line doesn't say it again", box != null and box.find_child("CantMove", true, false) == null)
	if fl != null:
		fl._born -= 5200
	await frames(3)
	ok("after 5 seconds the map is clear", flash(mv) == null and not mv.flashing("g1"))
	box = tu.find_child("MonsterTurn", true, false)
	ok("…the line stays", box != null and box.find_child("Reminders", true, false) != null)
	net.fight_changed.emit()
	await frames(3)
	ok("…and the same turn doesn't flash again", flash(mv) == null)
	turn("p2")
	await frames(4)
	fl = flash(mv)
	ok("a player's turn: the DM sees it too", fl != null and fl.id == "p2" and "Frightened of Kenny" in labels(fl), labels(fl))
	ok("…with the line under their row", tu._tracker.find_child("Reminders", true, false) != null)
	tu.force_mode = "bar"
	tu.mark_dirty()
	await frames(3)
	ok("the bar (a phone): the line under the faces", "can't move closer" in labels(tu._tracker.find_child("Reminders", true, false)))
	tu.force_mode = "list"

	# ---------- 4. Dragged along ----------
	eq("side by side: nobody is dragged", Reminders.dragging(net), [])
	net.table_token("p1")["c"] = 9
	await frames(2)
	net._grapple_at = -1000
	net._grapple_tick(Time.get_ticks_msec())  # as the table does, twice a second
	await frames(3)
	fl = flash(mv, "drag")
	ok("the holder walked off: said at once", fl != null and fl.id == "g1" and "Eri is dragging Kenny" in labels(fl), labels(fl))
	if fl != null:
		fl._born -= 6000
	await frames(2)
	ok("…it stays till it's settled", flash(mv, "drag") != null)
	if fl != null:
		press(fl.find_child("Bringalong", true, false))
	await frames(3)
	eq("Bring along: beside Eri, by the nearest way", [int(net.table_token("g1").c), int(net.table_token("g1").r)], [8, 5])
	ok("…and the words go", flash(mv, "drag") == null)
	ok("…still held", not Fight._cond_of(Fight.entry(net.fight, "g1"), "Grappled").is_empty())
	# A wall and somebody in the way.
	net.table_token("g1")["c"] = 3
	net.table_token("p2").merge({"c": 8, "r": 5}, true)
	var d: Dictionary = Reminders.dragging(net)[0]
	ok("somebody stands there: the next square", Reminders.beside(net, d) in [Vector2i(8, 4), Vector2i(8, 6)], Reminders.beside(net, d))
	dm.maps[0]["walls"] = [{"a": [9, 0], "b": [9, 12]}]
	ok("a wall between: the side it isn't on", Reminders.beside(net, d).x >= 9, Reminders.beside(net, d))
	dm.maps[0].erase("walls")
	net._drag_watch()
	await frames(2)
	# The fight ends with them still apart: the words go with it (the review, 2026-12-24: they stayed).
	var f_on: Dictionary = net.fight
	ok("dragged again: said again", flash(mv, "drag") != null)
	net.fight = {}
	net.fight_changed.emit()
	await frames(2)
	ok("the fight over: no more words of it", flash(mv, "drag") == null)
	net.fight = f_on
	net.fight_changed.emit()
	net._drag_watch()
	await frames(2)
	fl = flash(mv, "drag")
	if fl != null:
		press(fl.find_child("Letgo", true, false))
	await frames(3)
	eq("Let go: the grapple is over", [Fight._cond_of(Fight.entry(net.fight, "g1"), "Grappled").is_empty(), str(net.log_entry("gr1").get("ended", ""))], [true, "Eri let go"])
	# A monster's hold the DM put on by hand.
	net.table_token("g1").merge({"c": 5, "r": 5}, true)
	net.table_token("p2").merge({"c": 6, "r": 5}, true)
	cond("p2", "Grappled", true, -1, {"who": "g1"})
	ok("a monster holds a player: by the DM's word", "Held by Kenny: can't move" in words("p2"), words("p2"))
	net.table_token("g1")["c"] = 1
	eq("…and walks off with them", Reminders.dragging(net).map(func(x): return [x.id, x.by]), [["p2", "Kenny"]])
	cond("p2", "Grappled", false)

	# Who it's from, in the DM's conditions list: the one whose turn it is, on the other side.
	turn("g1")
	tu.cond_pop("p2")
	var row = tu._pop.find_child("FromRow", true, false) if is_instance_valid(tu._pop) else null
	ok("the conditions list asks who it's from", row != null and "Kenny" in labels(row), labels(row))
	eq("…the monster on its turn unless the DM says", tu._from_now(Fight.entry(net.fight, "p2")), "g1")
	eq("…and nobody on its own side", tu._from_now(Fight.entry(net.fight, "g1")), "")
	tu._close_pop()

	# ---------- 5. Prone ----------
	var gob: Dictionary = net.table_token("g1")
	gob.merge({"c": 5, "r": 9}, true)
	cond("g1", "Prone")
	turn("g1")
	await frames(3)
	eq("Prone: 30 ft crawls 15", [mv.spare_squares(gob), mv.squares_left(gob)], [6, 3])
	ok("…and its label says so", mv.reach_words(gob).ends_with("30 of 30 ft left · crawling"), mv.reach_words(gob))
	mv._drop(gob, Vector2i(9, 9))
	eq("a drop 20 ft off goes back", int(gob.c), 5)
	mv._drop(gob, Vector2i(6, 9))
	eq("crawling a square takes 10 ft", [int(gob.c), mv.spare_squares(gob)], [6, 4])
	var line: Control = load("res://ui/dm_card.gd").move_line(mv, gob)
	var su = line.find_child("StandUp", true, false)
	ok("Stand up is on its move line", su != null and "Stand up · 15 ft" in labels(su), labels(line))
	root.add_child(line)
	await frames(1)
	if su != null:
		press(su)
	line.queue_free()
	eq("up, for half its speed", [mv.is_prone(gob), mv.spare_squares(gob), mv.squares_left(gob)], [false, 1, 1])
	ok("a tap again: down, its feet back", mv.stand_up(gob, true) and mv.is_prone(gob) and mv.spare_squares(gob) == 4, mv.spare_squares(gob))
	mv.monster_turn["moved"] = 4
	ok("under half its speed left: it stays down", not mv.stand_up(gob) and mv.is_prone(gob), mv.spare_squares(gob))
	turn("p2")
	turn("g1")
	await frames(2)
	cond("g1", "Grappled")
	ok("held: it can't get up", not mv.stand_up(gob) and mv.is_prone(gob))
	var left := Node.get_orphan_node_ids().size()
	var held_box: Control = tu._turn_panel(tu._monster_now())
	held_box.free()
	await process_frame  # (an empty answer box goes at the frame's end)
	eq("held: its box in the list, and nothing left behind (its move line, not shown then)", Node.get_orphan_node_ids().size() - left, 0)
	cond("g1", "Grappled", false)
	cond("g1", "Prone", false)

	# ---------- 5b. What dragging costs ----------
	# SRD 5.1: "your speed is halved, unless the creature is two or more sizes smaller than you". SRD 5.2: "every
	# foot of movement costs it 1 extra foot unless you are Tiny or two or more sizes smaller than it".
	var mira: Dictionary = net.table_token("p2")
	net.table_token("p1").merge({"c": 18, "r": 1}, true)
	mira.merge({"c": 6, "r": 9}, true)
	gob.merge({"c": 5, "r": 9}, true)
	var again := func():
		gob.merge({"c": 5, "r": 9}, true)
		mira.merge({"c": 6, "r": 9}, true)
		turn("p2")
		turn("g1")
		await frames(2)
	cond("p2", "Grappled", true, -1, {"who": "g1"})
	for y in ["2014", "2024"]:
		gob["ed"] = y
		await again.call()
		eq("%s: 30 ft drags her 15" % y, [mv.spare_squares(gob), mv.squares_left(gob)], [6, 3])
		cond("g1", "Prone")
		eq("%s: crawling too" % y, mv.step_cost(gob), 4 if y == "2014" else 3)
		cond("g1", "Prone", false)
	gob["ed"] = "2014"
	ok("its label says whom", mv.reach_words(gob).ends_with("30 of 30 ft left · dragging Mira"), mv.reach_words(gob))
	mira["size"] = "Tiny"
	eq("two sizes smaller: no extra", mv.squares_left(gob), 6)
	gob["size"] = "Small"
	eq("2014, one size smaller: Tiny or not, it costs", mv.squares_left(gob), 3)
	gob["ed"] = "2024"
	eq("2024: a Tiny one never does", mv.squares_left(gob), 6)
	gob["ed"] = "2014"
	gob.erase("size")
	mira.erase("size")
	await again.call()
	mv._drop(gob, Vector2i(6, 10))
	eq("round her, still in reach: a plain step", [int(gob.r), mv.spare_squares(gob)], [10, 5])
	mv._drop(gob, Vector2i(2, 10))
	eq("dragging 20 ft with 25 left: back", [int(gob.c), mv.spare_squares(gob)], [6, 5])
	ok("…and why, with Let go", "dragging Mira, Kenny (Bandit) can go 10 ft" in labels(mv._note_node) and "Let go" in labels(mv._note_node), labels(mv._note_node))
	mv._drop(gob, Vector2i(4, 10))
	eq("10 ft takes 20, and she gets no opportunity attack: she comes along", [int(gob.c), mv.spare_squares(gob), mv._opp_wait], [4, 1, {}])
	eq("…she isn't beside it yet", Reminders.dragging(net).size(), 1)
	var ln: Control = load("res://ui/dm_card.gd").move_line(mv, gob)
	root.add_child(ln)
	await frames(1)
	var lg = ln.find_child("LetGo", true, false)
	ok("Let go is on its move line", lg != null and "Let go of Mira" in labels(lg), labels(ln))
	if lg != null:
		press(lg)
	ln.queue_free()
	eq("let go: it walked alone, the extra feet are back", [Fight._cond_of(Fight.entry(net.fight, "p2"), "Grappled").is_empty(), mv.spare_squares(gob), mv.squares_left(gob)], [true, 3, 3])
	var un = mv._note_node.find_child("NoteUndo", true, false)
	ok("…with an Undo", un != null)
	if un != null:
		press(un)
	eq("Undo: held as before", [Reminders.grip(net, Fight.entry(net.fight, "p2")), mv.spare_squares(gob)], [{"by_id": "g1", "gap": 1, "log": ""}, 1])
	net._drag_watch()
	Reminders.bring(net, Reminders.dragging(net)[0])
	net._drag_watch()
	mv.monster_turn["dash"] = 1
	mv._drop(gob, Vector2i(2, 10))
	eq("she's brought along; a Dash, and 10 ft more take 20", [int(gob.c), mv.spare_squares(gob)], [2, 3])
	mv.let_go(Reminders.holds(net, Fight.entry(net.fight, "g1"))[0])
	eq("let go now: only the feet since she was brought are back", mv.spare_squares(gob), 5)
	# It walks by itself (Move).
	net.table_token("p1").merge({"c": 12, "r": 9}, true)
	await again.call()
	cond("p2", "Grappled", true, -1, {"who": "g1"})
	await mv.walk_into_reach(mv._token_index("g1"), mv._token_index("p1"), 1)
	# (The first step is still beside her: a plain one.)
	eq("Move: dragging her, 15 ft and no more", [maxi(absi(int(gob.c) - 5), absi(int(gob.r) - 9)), mv.spare_squares(gob)], [3, 1])
	net.table_token("p1").merge({"c": 18, "r": 1}, true)

	# What ends a monster's hold by itself (both years): it can't act, it's down, or out of reach a turn later.
	var Hit = load("res://ui/hit_card.gd")
	var held := func() -> bool: return not Fight._cond_of(Fight.entry(net.fight, "p2"), "Grappled").is_empty()
	await again.call()
	Hit.grapple_watch(net)
	ok("beside her: it holds", held.call())
	cond("g1", "Stunned")
	Hit.grapple_watch(net)
	ok("the holder Stunned: she's free", not held.call())
	cond("g1", "Stunned", false)
	cond("p2", "Grappled", true, -1, {"who": "g1"})
	gob["hp"] = 0
	Hit.grapple_watch(net)
	ok("the holder down: free", not held.call())
	gob["hp"] = 11
	cond("p2", "Grappled", true, -1, {"who": "g1"})
	gob["c"] = 1
	turn("p2")
	Hit.grapple_watch(net)
	ok("out of reach as the turn ends: the DM may still bring her", held.call())
	turn("p1")
	Hit.grapple_watch(net)
	ok("…a turn later: free", not held.call())

	# A player lets go of a monster from their own device: only the one who holds it may.
	gob.merge({"c": 5, "r": 9}, true)
	cond("g1", "Grappled")
	net.log_put({"id": "gr2", "k": "grapple", "what": "Grapple", "who": "Mira", "dev": "dev-mira", "to": "Kenny (Bandit)", "to_id": "g1", "won": true, "gap": 1, "rules": "2014", "at": 1.0})
	net._fight_apply_one("dev-eri", {"op": "cond", "id": "g1", "n": "Grappled", "on": false, "left": -1})
	ok("Eri can't let go for Mira", not Fight._cond_of(Fight.entry(net.fight, "g1"), "Grappled").is_empty())
	net._fight_apply_one("dev-mira", {"op": "cond", "id": "g1", "n": "Prone", "on": true, "left": -1})
	ok("…and Mira can't put anything else on it", Fight._cond_of(Fight.entry(net.fight, "g1"), "Prone").is_empty())
	net._fight_apply_one("dev-mira", {"op": "cond", "id": "g1", "n": "Grappled", "on": false, "left": -1})
	ok("Mira lets go", Fight._cond_of(Fight.entry(net.fight, "g1"), "Grappled").is_empty())
	net.log_put({"id": "gr2", "ended": "Mira let go"})
	# A spell's hand holds, not its caster.
	cond("g1", "Grappled", true, -1, {"by": "dev-mira", "spell": "Arcane Hand"})
	eq("a spell's hold costs its caster nothing", Reminders.holds(net, Fight.entry(net.fight, "p2")), [])
	cond("g1", "Grappled", false)

	# ---------- 6. The switch ----------
	Reminders.set_on(false)
	cond("g1", "Poisoned")
	turn("p1")
	turn("g1")
	tu.mark_dirty()
	await frames(4)
	ok("off: no ring, no line", flash(mv) == null and tu.find_child("Reminders", true, false) == null)
	Reminders.set_on(true)
	mv._view_pop()
	await frames(2)
	ok("the switch is in the map's View menu", mv.find_child("RemindersChip", true, false) != null)
	mv.queue_free()
	tu.queue_free()
	await frames(3)

	# ---------- 7. A player's phone ----------
	var ch := {"id": "c1", "rules": "2014", "identity": {"name": "Holt", "species": "Human"}, "display": {"theme": "obsidian"},
		"abilities": {"str": {"base": 17}, "con": {"base": 14}, "dex": {"base": 13}, "wis": {"base": 11}, "int": {"base": 10}, "cha": {"base": 12}}, "hp": {"base": 44, "bonus": 0, "override": null},
		"classes": [{"name": "Fighter", "level": 5, "hitDie": 10}], "state": {}}
	Play.set_condition(ch, "Grappled", true)
	net.save_cb = func(): pass
	net.combat_log = []
	net.role = "guest"
	net._dm = "devD"
	net.ch = ch
	net.fight = {"on": true, "id": "f2", "round": 2, "cur": "k", "list": [{"id": "me", "name": "Holt", "dev": net.my_id(), "init": 14, "conds": [{"n": "Grappled", "left": -1}], "src": {"Grappled": {"id": "k", "gap": 1}}},
		{"id": "k", "name": "Kenny (Bandit)", "init": 9, "conds": [{"n": "Poisoned", "left": -1}]}]}
	var sheet: Control = load("res://ui/sheet.gd").new()
	sheet.ch = ch
	sheet.size = Vector2(412, 915)
	root.add_child(sheet)
	var pt = load("res://ui/turn_ui.gd").new()
	root.add_child(pt)
	pt.set_character(ch, "obsidian")
	pt.active = true
	await frames(6)
	ok("a monster's turn: nothing on a player's phone", flash(sheet) == null and pt.find_child("Reminders", true, false) == null)
	turn("me")
	await frames(6)
	fl = flash(sheet)
	ok("their turn: their name glows with the words", fl != null and "Held by Kenny: can't move" in labels(fl) and fl.where.call().has("rect"), labels(fl))
	ok("…and the line stays in the turn strip", "Held by Kenny: you can't move. Escaping takes your action." in labels(pt.find_child("Reminders", true, false)), labels(pt.find_child("Reminders", true, false)))
	sheet.rebuild()
	await frames(3)
	ok("the sheet built again: the glow goes on", flash(sheet) != null)
	Play.set_condition(ch, "Grappled", false)
	Play.set_condition(ch, "Prone", true)
	net.my_turn()["moved"] = 0
	net.turn_moved(2, 5)
	eq("Prone: crawling 10 ft takes 20", int(net.my_turn().moved), 20)
	Play.set_condition(ch, "Prone", false)
	net.turn_moved(1, 5)
	eq("…up: a foot is a foot", int(net.my_turn().moved), 25)
	# Holding Kenny: the turn strip's Let go, and what a step costs.
	net.combat_log = [{"id": "gr3", "k": "grapple", "what": "Grapple", "who": "Holt", "dev": net.my_id(), "to": "Kenny (Bandit)", "to_id": "k", "won": true, "gap": 1, "rules": "2014", "at": 1.0}]
	net.fight.list[1].conds.append({"n": "Grappled", "left": -1})
	net.my_turn()["moved"] = 0
	net.turn_moved(1, 5)
	eq("dragging Kenny: 5 ft takes 10", int(net.my_turn().moved), 10)
	pt._folded = false
	pt.mark_dirty()
	await frames(4)
	var plg = pt.find_child("LetGo", true, false)
	ok("Let go is on the Move tile", plg != null and "Let go of Kenny" in labels(plg), labels(plg))
	pt._folded = true
	pt.mark_dirty()
	await frames(4)
	plg = pt.find_child("LetGo", true, false)
	ok("…and on the folded strip", plg != null)
	net._out = []
	if plg != null:
		press(plg)
	eq("Let go: told to the table, the condition first", net._out.map(func(b): return JSON.parse_string(b.get_string_from_utf8())).map(func(m): return [m.t, m.get("op", {}).get("n", ""), m.get("e", {}).get("ended", "")]), [["fight_op", "Grappled", ""], ["log", "", "Holt let go"]])
	net.turn_moved(1, 5)
	eq("…then a foot is a foot again", int(net.my_turn().moved), 15)

	# A long note on a small phone wraps; a short one stays as it is (Slow's ran off the screen, 2026-12-26).
	var narrow := Control.new()
	root.add_child(narrow)
	narrow.size = Vector2(360, 780)
	var K = load("res://ui/kit.gd")
	var s0: float = K.S
	K.S = 1.0
	var note = load("res://ui/turn_flash.gd").put(narrow, load("res://ui/themes.gd").get_theme("obsidian"), func() -> Dictionary: return {"rect": Rect2(110, 20, 100, 80)},
		[{"key": "Slowed", "short": "Slowed: an action or a bonus action, not both; one attack. WIS save, DC 15 as the turn ends", "col": Color.ORANGE}, {"key": "Prone", "short": "Prone", "col": Color.ORANGE}])
	await frames(4)
	var w: Rect2 = note._words.get_rect()
	var ps: Array = note._words.get_children()
	ok("a long note fits a 360-wide phone, on more lines", w.position.x >= 8 and w.end.x <= 352 and ps[0].size.y > ps[1].size.y * 1.5 and ps[1].size.x < 120, [w, ps.map(func(q): return q.size)])
	K.S = s0
	narrow.queue_free()

	net.role = ""
	net.fight = {}
	sheet.queue_free()
	pt.queue_free()
	await frames(2)
	print("reminders_check: %d failed" % fails)
	quit(1 if fails else 0)
