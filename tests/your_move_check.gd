# "Your move" for everybody, and your turn's bar on a phone held upright (the user's picks D and B, 2027-01-02:
# mockups/shots/app/your-turn-options.jpg, action-bar-options.jpg; game night, 2027-01-01): big words, a soft sound
# and a buzz once for each move outside a fight, again after 30 s and back from another app; the move bar gold until
# Done, a gold line with the map's button on the sheet; the turn's bar opens as the turn begins, folds while the
# token is picked up, and folded by hand stays shut for that turn only.
#   godot --headless --path . -s res://tests/your_move_check.gd -- OUT_DIR   (all.sh: CC_TABLE_CFG, CC_TABLE_ID=dev-holt)
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Call := preload("res://ui/turn_call.gd")
const Sfx := preload("res://core/sfx.gd")
const Buzz := preload("res://core/buzz.gd")
const WalkBar := preload("res://ui/walk_bar.gd")
const Themes := preload("res://ui/themes.gd")
const Fight := preload("res://core/fight.gd")
const K := preload("res://ui/kit.gd")
const Who := preload("res://tests/help_out_check.gd")

var fails := 0
var net
var ch: Dictionary

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

func frames(n := 3) -> void:
	for i in n:
		await process_frame

func texts(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if n != null else []

func press(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func find(n: Node, path: String) -> Node:
	if n.get_script() != null and n.get_script().resource_path == path and not n.is_queued_for_deletion():
		return n
	for c in n.get_children():
		var f = find(c, path)
		if f != null:
			return f
	return null

# The big words now on the screen ([] for none), and taken away again.
func called() -> Array:
	var c = Call.showing(self)
	var out := texts(c) if c != null else []
	if c != null:
		c.free()
	return out

func walk_to(dev: String, n: int) -> void:
	net.walk = {"on": true, "cur": dev, "n": n}
	net._walk_here()

# An upright phone's screen, 360 by 760.
func screen() -> Control:
	var vp := SubViewport.new()
	vp.size = Vector2i(720, 1520)
	root.add_child(vp)
	var c := Control.new()
	vp.add_child(c)
	c.size = Vector2(720, 1520)
	return c

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var toks := [{"id": "p1", "name": "Holt", "owner": "dev-holt", "me": true, "color": "#5a96f0", "c": 9, "r": 12}, {"id": "p2", "name": "Eri", "owner": "dev-eri", "c": 7, "r": 10},
		{"id": "g1", "name": "Bandit", "c": 11, "r": 11}]
	ch = Who.new().who("Holt", "2024", {"display": {"theme": "obsidian"}})
	var pic := Image.create(480, 480, false, Image.FORMAT_RGB8)
	var file := OS.get_cmdline_user_args()[0].path_join("map.png")
	pic.save_png(file)
	ch["maps"] = [{"map": file, "table": true, "named": true, "name": "Shop", "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 24, "h": 1.0 / 24, "across": 24, "down": 24, "feet": 5}, "tokens": toks}]
	ch["speeds"] = {"walk": 30}
	net.role = "guest"
	net.status = "At Morrow's table"
	net.table_name = "Morrow's table"
	net._dm = "dev-dm"
	net._guest_players = [{"name": "Morrow", "id": "dev-dm", "dm": true, "host": true}, {"name": "Holt", "id": "dev-holt"}, {"name": "Eri", "id": "dev-eri"}]
	net.ch = ch
	net.shared_file = file.get_file()
	net.map_in = true
	net.map_there = true
	_calls()
	_back()
	await _gold()
	await _bar()
	net.role = ""
	print("your_move: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# ---------- the words, the sound, the buzz ----------

func _calls() -> void:
	ok("the words are on unless switched off, on every device", Call.on())
	Sfx.last = []
	Buzz.last = ""
	walk_to("dev-eri", 1)
	ok("Eri's move: nothing here", called().is_empty() and Sfx.last.is_empty() and Buzz.last == "", Sfx.last)
	walk_to("dev-holt", 2)
	var w := called()
	ok("your move: the big words, and whose", w.has("Your move") and w.has("Holt, when you're ready"), w)
	ok("…with the soft sound and the buzz", Sfx.last == ["move"] and Buzz.last == "turn", [Sfx.last, Buzz.last])
	ok("…and no small line saying it twice", str(net.alert.get("kind", "")) != "walk", net.alert)
	net._walk_here()
	ok("once for each move: the players list again says nothing", called().is_empty() and Sfx.last == ["move"], Sfx.last)
	# 30 seconds with nobody touching the phone.
	net._input_ms = 0
	var t0: int = net._turn_ms
	net._remind_tick(t0 + 29000)
	ok("29 s: not yet", called().is_empty())
	net._remind_tick(t0 + 31000)
	w = called()
	ok("30 s: once more, the table is waiting", w.has("Your move") and w.has("The table is waiting for Holt") and Sfx.last == ["move", "move"] and str(net.alert.get("text", "")).begins_with("Your move!"), [w, Sfx.last, net.alert])
	net._remind_tick(net._turn_ms + 99000)
	ok("…and no third time", called().is_empty())
	# The words go with the move.
	walk_to("dev-holt", 3)
	var c = Call.showing(self)
	c.set_process(false)
	c._process(0.5)
	net.walk.cur = "dev-eri"
	c._process(0.1)
	c._process(0.6)
	ok("Done, or the DM's Next: the words and the glow go", Call.showing(self) == null)
	walk_to("dev-eri", 4)
	ok("…and the line at the top with them", str(net.alert.get("kind", "")) != "walk", net.alert)
	# Switched off: the small line, as before, with the sound.
	Call.set_on(false)
	Sfx.last = []
	walk_to("dev-holt", 5)
	ok("switched off: the small line instead, and the sound", called().is_empty() and str(net.alert.get("text", "")).begins_with("Your move. Tap Done") and Sfx.last == ["move"], net.alert)
	Call.set_on(true)
	# Nobody else to move.
	var all: Array = net._guest_players
	net._guest_players = all.slice(0, 2)
	Sfx.last = []
	walk_to("dev-holt", 6)
	net._remind_tick(net._turn_ms + 31000)
	ok("alone in the order: no big words each time, no sound, no reminder", called().is_empty() and Sfx.last.is_empty(), Sfx.last)
	net._guest_players = all
	# The DM isn't called.
	net._dm = "dev-holt"
	walk_to("dev-holt", 7)
	ok("the DM's own device: never", called().is_empty() and not net.my_walk())
	net._dm = "dev-dm"
	# Between a fight's rounds.
	net.fight = {"on": true, "id": "f1", "round": 2, "cur": "", "list": [{"id": "p2", "name": "Eri", "dev": "dev-eri", "init": 12}, {"id": "g1", "name": "Bandit", "dev": "", "init": 9}]}
	net.walk = {"on": true, "cur": "dev-holt", "n": 8, "btw": {"f": "f1", "cur": "p2", "r": 2, "ask": true, "left": ["dev-holt"]}}
	net._walk_here()
	ok("between a fight's rounds, the DM still asking: nothing yet", called().is_empty())
	# (Alone outside it, but the fight waits for this move: said all the same.)
	net.walk = {"on": true, "cur": "dev-holt", "n": 9, "btw": {"f": "f1", "cur": "p2", "r": 2, "ask": false, "left": ["dev-holt"]}}
	net._walk_here()
	ok("…their moves now: your move, the fight is waiting for it", called().has("Your move"), net.alert)
	net._remind_tick(net._turn_ms + 31000)
	ok("…and the reminder too", called().has("The table is waiting for Holt"))
	# That fight ends: the move is the same one again, and it's said again (the review, 2027-01-02).
	net.walk = {"on": true, "cur": "dev-holt", "n": 9, "stay": true}
	net._walk_here()
	ok("the fight's round: nobody's move", called().is_empty() and not net.my_walk())
	net.fight = {}
	net.walk = {"on": true, "cur": "dev-holt", "n": 9}
	net._walk_here()
	ok("the fight over, your move as before it: called again", called().has("Your move"), net.alert)
	net._remind_tick(net._turn_ms + 31000)
	ok("…with its reminder", called().has("The table is waiting for Holt"))
	# The one moving leaves the table: the next one's called, though Turns itself says nothing new.
	net.walk = {"on": true, "cur": "dev-eri", "n": 10, "seen": ["dev-holt", "dev-eri", "dev-mira"]}
	net._guest_players = all + [{"name": "Mira", "id": "dev-mira"}]
	net._walk_here()
	called()
	net._guest_players = net._guest_players.filter(func(p): return p.id != "dev-eri")
	net.walk.seen = ["dev-mira", "dev-eri", "dev-holt"]
	net._remind_tick(net._turn_ms + 10)
	ok("the one moving leaves the table: the next one's called at once", net.my_walk() and called().has("Your move"), net.walk_mover())
	# Off the table for a moment (the Wi-Fi): not a change, so not called again for it.
	net._retry = {"at": 0}
	net._guest_players = []
	net._remind_tick(net._turn_ms + 20)
	net._guest_players = all
	net._retry = {}
	net.walk = {"on": true, "cur": "dev-holt", "n": 10}
	net._remind_tick(net._turn_ms + 30)
	ok("the Wi-Fi drops and comes back on the same move: not called twice", net.my_walk() and called().is_empty())
	net.walk = {}

# ---------- back from another app ----------

func _back() -> void:
	net._tcp = StreamPeerTCP.new()
	net._retry = {}
	walk_to("dev-holt", 20)
	called()
	net._called_ms = 1000
	net._woke_ms = 50000
	net._back_ms = 50000
	net._input_ms = 1 << 40
	net._remind_tick(50500)
	ok("just back: it listens to the table first", called().is_empty() and net._back_ms > 0)
	net._retry = {"at": 0}
	net._remind_tick(60000)
	net._retry = {}
	net._remind_tick(60500)
	ok("joining again first: still waiting", called().is_empty() and net._back_ms > 0)
	Sfx.last = []
	net._remind_tick(61300)
	var w := called()
	ok("back, and it's still your move: said again", w.has("Your move") and w.has("Holt: the table is waiting") and Sfx.last == ["move"], [w, Sfx.last])
	net._remind_tick(70000)
	ok("…once", called().is_empty())
	net._called_ms = 80100
	net._woke_ms = 80000
	net._back_ms = 80000
	net._remind_tick(82000)
	ok("your move came as you came back: not twice", called().is_empty() and net._back_ms == 0)
	net.walk.cur = "dev-eri"
	net._called_ms = 1000
	net._back_ms = 80000
	net._remind_tick(82000)
	ok("somebody else's move by then: nothing", called().is_empty())
	# A fight's turn, the same.
	net.walk = {}
	net.fight = {"on": true, "id": "f2", "round": 3, "cur": "p1", "list": [{"id": "p1", "name": "Holt", "dev": "dev-holt", "init": 12}, {"id": "g1", "name": "Bandit", "dev": "", "init": 9}]}
	net._back_ms = 80000
	Sfx.last = []
	net._remind_tick(82000)
	ok("your turn in a fight: said again, with its own sound", called().has("Your turn") and Sfx.last == ["turn"], Sfx.last)
	net.fight = {}
	net._tcp = null
	net._input_ms = 0

# ---------- gold, on the map's bar and on the sheet ----------

func _gold() -> void:
	for theme in Themes.IDS + Themes.DM_IDS:
		var t: Dictionary = Themes.get_theme(theme)
		var g: Dictionary = WalkBar.gold(t)
		var small := WalkBar.reads(Color(t.accent).blend(g.text2), t.accent)
		ok("%s: the gold box's words stand out" % theme, small >= 4.5, small)
	var t: Dictionary = Themes.get_theme("obsidian")
	net.walk = {"on": true, "cur": "dev-eri", "n": 30}
	ok("Eri's move: the bar as it was", not WalkBar.mine(net) and WalkBar.box_style(net, t, 12).fill != t.accent)
	net.walk.cur = "dev-holt"
	ok("yours: gold", WalkBar.mine(net) and WalkBar.box_style(net, t, 12).fill == t.accent)
	var r: Control = WalkBar.row(net, t)
	root.add_child(r)
	var d: Control = r.find_child("WalkDone", true, false)
	ok("…with Done", d != null and texts(r).has("Your move"), texts(r))
	net.walk = {}
	net.pace = {"on": true, "n": 1, "done": []}
	ok("Speed without Turns: everybody moves, so not gold", WalkBar.shows(net) and not WalkBar.mine(net))
	net.pace = {}
	r.free()
	# The sheet, upright.
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	K.S = 2.0
	var holder := screen()
	holder.add_child(sh)
	sh.size = holder.size
	await frames(4)
	var ui = load("res://ui/turn_ui.gd").new()
	holder.add_child(ui)
	ui.size = holder.size
	ui.set_character(ch, "obsidian")
	ui.active = true
	await frames(4)
	ok("nobody's move: no line on the sheet", not is_instance_valid(ui._line))
	net.walk = {"on": true, "cur": "dev-holt", "n": 31}
	await frames(4)
	ok("your move: a gold line on the sheet, with the map's button", is_instance_valid(ui._line) and texts(ui._line) == ["Your move", "Open the map"], texts(ui._line) if is_instance_valid(ui._line) else null)
	if not is_instance_valid(ui._line):
		return
	var lr: Rect2 = ui._line.get_global_rect()
	ok("…over the tabs, inside the screen", lr.end.y <= 1520 - 50 * K.S and lr.position.x >= 0 and lr.end.x <= 720, lr)
	ok("…and messages and the Ask button keep clear of it", ui.covered_top(Rect2(0, 0, 720, 1520)) == lr.position.y and ui.order_at_foot() == lr
		and not Rect2(sh._pill.global_position, sh._pill.size).intersects(lr), [lr, sh._pill.get_global_rect()])
	# In a fight's pause too, over the turn order.
	net.fight = {"on": true, "id": "f1", "round": 2, "cur": "", "list": [{"id": "p2", "name": "Eri", "dev": "dev-eri", "init": 12}, {"id": "g1", "name": "Bandit", "dev": "", "init": 9}]}
	net.walk = {"on": true, "cur": "dev-holt", "n": 32, "btw": {"f": "f1", "cur": "p2", "r": 2, "ask": false, "left": ["dev-holt"]}}
	net.fight_changed.emit()
	await frames(6)
	ok("between a fight's rounds: still there, clear of the turn order", is_instance_valid(ui._line) and is_instance_valid(ui._tracker) and not ui._line.get_global_rect().intersects(ui._tracker.get_global_rect()),
		[ui._line, ui._tracker])
	net.fight = {}
	net.walk = {"on": true, "cur": "dev-holt", "n": 33}
	net.fight_changed.emit()
	await frames(4)
	ok("the fight over: the order goes, the line stays", is_instance_valid(ui._line) and not is_instance_valid(ui._tracker))
	press(ui._line)
	await frames(6)
	var tm = find(holder, "res://ui/table_map.gd")
	ok("a tap: the map, the line gone", tm != null and not is_instance_valid(ui._line))
	ok("…your token picked up already", tm != null and tm._moving)
	if tm != null:
		tm.close()
	await frames(4)
	ok("back on the sheet: the line again", is_instance_valid(ui._line))
	# Its feet, with Speed on: not worked out each frame.
	net.pace = {"on": true, "n": 1, "done": []}
	await frames(4)
	ok("Speed on: the feet left on it", is_instance_valid(ui._line) and texts(ui._line).has("Your move · 30 of 30 ft left"), texts(ui._line))
	var at: int = ui._line_feet[2]
	await frames(5)
	ok("…not read again each frame", ui._line_feet[2] == at or Time.get_ticks_msec() - at > 1000)
	net.free_turn["moved"] = 10
	await frames(3)
	ok("…moved 10 ft: at once", texts(ui._line).has("Your move · 20 of 30 ft left"), texts(ui._line))
	net.pace = {}
	net.walk.cur = "dev-eri"
	await frames(3)
	ok("the move passes: it goes", not is_instance_valid(ui._line))
	# A card open on the sheet as the move comes: its buttons stay free.
	var card: Control = sh._sheet(K.L("Cast it?", t.fb, 16, t.text))
	await frames(4)
	net.walk.cur = "dev-holt"
	await frames(4)
	ok("a card open: the line waits for it to close", not is_instance_valid(ui._line))
	card.queue_free()
	await frames(4)
	ok("…closed: there it is", is_instance_valid(ui._line))
	card = sh._sheet(K.L("Cast it?", t.fb, 16, t.text))
	await frames(6)
	ok("a card opened after it: above the line", is_instance_valid(ui._line) and sh._lift.get_child(0).get_global_rect().end.y <= ui._line.get_global_rect().position.y, [sh._lift.get_child(0).get_global_rect(), ui._line])
	card.queue_free()
	await frames(2)
	net.walk = {}
	holder.get_parent().queue_free()
	await frames(2)

# ---------- your turn's bar, upright ----------

func _bar() -> void:
	var holder := screen()
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	holder.add_child(sh)
	sh.size = holder.size
	await frames(4)
	var ui = load("res://ui/turn_ui.gd").new()
	holder.add_child(ui)
	ui.size = holder.size
	ui.set_character(ch, "obsidian")
	ui.active = true
	net.fight = {"on": true, "id": "f5", "round": 1, "cur": "g1", "list": [{"id": "p1", "name": "Holt", "dev": "dev-holt", "init": 18, "conds": []}, {"id": "g1", "name": "Bandit", "dev": "", "init": 9, "conds": []}]}
	net.fight_changed.emit()
	await frames(3)
	var tm = load("res://ui/table_map.gd").open(sh, Themes.get_theme("obsidian"))
	await frames(6)
	var open := func() -> bool: return is_instance_valid(ui._strip) and texts(ui._strip).has("Reaction")
	ok("somebody else's turn: no bar", not is_instance_valid(ui._strip))
	net.fight.cur = "p1"
	net.fight_changed.emit()
	await frames(6)
	ok("the Map open, your turn begins: the bar is open", open.call(), texts(ui._strip) if is_instance_valid(ui._strip) else null)
	var tall: float = tm._pic.size.y
	tm._on_tap(Vector2i(9, 12), {"id": "p1"})
	await frames(6)
	var row: Array = texts(ui._strip)
	ok("your token picked up: folded to Actions, the heart and End turn", row.has("▴ Actions") and row.has("End turn") and not open.call(), row)
	ok("…the map is taller for it, and every lit square is in view", tm._pic.size.y > tall + 60 and tm._reach.size() > 0 and tm._reach.keys().all(func(q): return Rect2(Vector2.ZERO, tm._pic.size).encloses(
		Rect2(tm._pic._off + (tm._pic.g0 + Vector2(q) * tm._pic.sq) * tm._pic._scale, tm._pic.sq * tm._pic._scale))), [tall, tm._pic.size, tm._reach.size()])
	var b: Control = ui._strip.find_child("OpenActions", true, false)
	ok("…Actions is a real button, tall enough for a thumb", b != null and b.size.y >= 36 * K.S and b.size.x >= 90 * K.S, b.size if b != null else null)
	tm._on_tap(Vector2i(9, 10), {})
	await frames(6)
	ok("moved: open again, the feet spent", open.call() and int(net.my_turn().moved) == 10 and not tm._moving, [texts(ui._strip), net.my_turn()])
	var me := Vector2(tm._pic._off + (tm._pic.g0 + Vector2(9.5, 10.5) * tm._pic.sq) * tm._pic._scale)
	ok("…and your token is in view", Rect2(Vector2.ZERO, tm._pic.size).has_point(me), [me, tm._pic.size])
	# Actions while it's picked up: open, the squares still lit.
	tm._on_tap(Vector2i(9, 10), {"id": "p1"})
	await frames(4)
	b = ui._strip.find_child("OpenActions", true, false)
	press(b)
	await frames(4)
	ok("Actions tapped: the bar opens, the squares stay lit", open.call() and tm._moving)
	tm._on_tap(Vector2i(0, 0), {})
	await frames(4)
	ok("put down again: still open", open.call() and not tm._moving)
	# Folded by hand.
	var title: Label = null
	for l in ui._strip.find_children("*", "Label", true, false):
		if str(l.text).ends_with("▾ fold"):
			title = l
	ok("the title folds it", title != null)
	if title == null:
		return
	press(title)
	await frames(4)
	ok("folded by hand", not open.call())
	tm._on_tap(Vector2i(9, 10), {"id": "p1"})
	await frames(4)
	tm._on_tap(Vector2i(0, 0), {})
	await frames(4)
	ok("…it stays shut for that turn, a move later too", not open.call() and is_instance_valid(ui._strip))
	net.fight.cur = "g1"
	net.fight_changed.emit()
	await frames(4)
	ok("End turn: it goes", not is_instance_valid(ui._strip))
	net.fight.round = 2
	net.fight.cur = "p1"
	net.fight_changed.emit()
	await frames(4)
	ok("your next turn: open again", open.call())
	# End turn with the token still up, or the token tapped out of turn: the next one opens all the same.
	tm._on_tap(Vector2i(9, 10), {"id": "p1"})
	await frames(3)
	net.fight.cur = "g1"
	net.fight_changed.emit()
	await frames(3)
	ok("End turn with your token picked up: it's put down", not tm._moving)
	tm._on_tap(Vector2i(9, 10), {"id": "p1"})
	await frames(3)
	net.fight.round = 3
	net.fight.cur = "p1"
	net.fight_changed.emit()
	await frames(4)
	ok("tapped on somebody else's turn, then yours begins: open", open.call() and not tm._moving, texts(ui._strip))
	# A view moved by hand keeps its middle as the bar comes and goes; the map closed with the token up lets go.
	tm._pic._zoom(2.0, tm._pic.size / 2.0)
	var mid: Vector2 = (tm._pic.size / 2.0 - tm._pic._off) / tm._pic._scale
	var s0: float = tm._pic._scale
	ui._folded = true
	ui.mark_dirty()
	await frames(5)
	ok("a view zoomed by hand keeps its zoom and its middle", is_equal_approx(tm._pic._scale, s0) and ((tm._pic.size / 2.0 - tm._pic._off) / tm._pic._scale).distance_to(mid) < 1.0, [s0, tm._pic._scale])
	ui._folded = false
	tm._on_tap(Vector2i(9, 10), {"id": "p1"})
	await frames(4)
	tm.close()
	await frames(4)
	ok("the map closed with the token picked up: the bar is open on the sheet", open.call())
	# A card open on the sheet as your turn begins: it moves up, clear of the bar, and down again after.
	net.fight.cur = "g1"
	net.fight_changed.emit()
	await frames(4)
	sh._sheet(K.L("Cast it?", Themes.get_theme("obsidian").fb, 16, Color.WHITE))
	await frames(5)
	net.fight.round = 4
	net.fight.cur = "p1"
	net.fight_changed.emit()
	await frames(6)
	var box := func() -> Rect2: return sh._lift.get_child(0).get_global_rect()
	ok("a card open as your turn begins: above the bar and the order", box.call().end.y <= ui._tracker.get_global_rect().position.y, [box.call(), ui._tracker.get_global_rect()])
	# The Reaction tile first thing on your turn, to set one up (Friday's game, 2027-01-01): it says how it goes, and marks nothing.
	var tile := func() -> Control:
		for l in ui._strip.find_children("*", "Label", true, false):
			if str(l.text).to_lower() == "reaction":
				var c: Node = l.get_parent()
				while c != ui._strip and c.gui_input.get_connections().is_empty():
					c = c.get_parent()
				return c
		return null
	var ban: Control = load("res://ui/table_banner.gd").new()
	root.add_child(ban)
	net.reaction_used = false
	press(tile.call())
	await frames(4)
	ok("Reaction, Ready, tapped: nothing to react to yet, and it's still ready", not net.reaction_used and str(net.alert.get("kind", "")) == "react" and str(net.alert.get("text", "")).begins_with("Nothing to react to yet"), net.alert)
	var mine = ban.find_child("ReactUsed", true, false)
	ok("…with a button for one the app didn't see", mine != null)
	press(mine)
	await frames(4)
	ok("…tapped: used, the message gone", net.reaction_used and net.alert.is_empty(), net.alert)
	press(tile.call())
	await frames(4)
	ok("Reaction, Used, tapped: given back, no message", not net.reaction_used and net.alert.is_empty(), net.alert)
	net.turn = {"key": "f5:%d" % int(net.fight.round), "did": ["Ready"], "ready": "attack"}
	net.fight.cur = "g1"
	net.fight_changed.emit()
	await frames(4)
	ui._react_tap()
	ok("…an action readied: it says what the reaction waits for", net.readied() and str(net.alert.get("text", "")).begins_with("You have an action readied") and not net.reaction_used, [net.turn, net.alert])
	net.dismiss()
	net.turn = {}
	ban.queue_free()
	net.fight.cur = "p1"
	net.fight_changed.emit()
	await frames(4)
	# Surprised: nothing to fold.
	Fight.entry(net.fight, "p1")["surp"] = "2014"
	net.fight_changed.emit()
	await frames(4)
	if net.turn_lost():
		ok("surprised: no word of folding", not texts(ui._strip).any(func(x): return x.contains("fold")), texts(ui._strip))
	else:
		print("(not surprised that way: ", net.my_entry(), ")")
	holder.get_parent().queue_free()
	net.fight = {}
	await frames(2)
