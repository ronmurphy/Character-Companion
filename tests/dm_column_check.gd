# The DM's column (the user's pick, 2026-12-09: mockups/shots/app/dm-dock-plan.png and
# dm-turn-card.png), on a table hosted from the DM screen with the turn order (ui/turn_ui.gd) as
# main.gd has it: on a laptop-sized window the turn order and the card share a column down the
# left, the turn order only as tall as its rows (up to half); Next turn opens the card of whoever's
# turn it is, a player's too; Token ▾ drops the look beside the card ("Colour" beside its colours);
# the card pops out and floats, and docks right with the turn order; a window too short, or a phone,
# has no column (the card floats; a phone's turn order folds to its bar while a card is open).
# Its own ports and prefs: CC_TABLE_PORTS=700 CC_TABLE_CFG=DIR/t.cfg CC_AGENT_FILES=DIR/agent_files godot --headless --path app -s res://tests/dm_column_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const DmDock := preload("res://ui/dm_dock.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)

func _resize(home: Control, w: float, h: float) -> void:
	home.set_anchors_preset(Control.PRESET_TOP_LEFT)
	home.size = Vector2(w, h)
	root.size = Vector2i(int(w), int(h))
	await _frames(6)

# Next turn until it's `who`'s (at most a round).
func _turn_to(net, who: String) -> void:
	for i in 4:
		if str(net.fight.get("cur", "")) == who:
			return
		net.fight_op({"op": "next"})
		await _frames(6)

func _run() -> void:
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		print("FAIL set CC_TABLE_PORTS and CC_AGENT_FILES, so this check meets no real table and keeps out of the app's own chats")
		quit(1)
		return
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-dm-column"
	DirAccess.make_dir_recursive_absolute(dir)
	DmDock.PREFS = dir.path_join("app.cfg")  # never the app's own
	DmHome.PATH = dir.path_join("dm.json")
	load("res://core/monsters.gd").dir = dir.path_join("mon")
	var img := Image.create(240, 160, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	img.save_jpg(dir.path_join("m.jpg"))
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": dir.path_join("m.jpg"), "at": "2026-12-11 20:00:00", "grid": {"across": 8, "down": 6}, "tokens": [
			{"name": "Goblin", "art": "goblin", "c": 3, "r": 2, "id": "g1", "hp": 7},
			{"name": "Bandit", "art": "bandit", "c": 5, "r": 3, "id": "b1", "hp": 11},
			{"name": "Cuprum", "c": 1, "r": 1, "id": "p1", "owner": "dev-cu", "color": "#56bea8"}]}]}))
	f.close()
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.size = Vector2(1465, 915)
	root.size = Vector2i(1465, 915)
	root.add_child(home)
	var tu: Control = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character({}, "obsidian")
	tu.active = true
	await _frames()
	var net = load("res://core/table_net.gd").get_net(self)
	home._host()
	await _frames()
	var mv: Control = home.mv
	ok("a laptop-sized window: the column fits", mv.dock_ok(), [mv.size, mv.phone])

	# The fight: everyone has initiative (the player's typed by the DM), Begin.
	mv._start_fight()
	await _frames()
	# The player isn't really at this table (no device): their place in the fight, as joining gives it.
	net.fight.list.push_front({"id": "p1", "name": "Cuprum", "dev": "dev-cu", "init": 30, "d": 20, "conds": []})
	net.fight_op({"op": "next"})  # Begin: the highest (the player, 30) goes first
	await _frames(8)
	ok("round 1 begins on the player", str(net.fight.get("cur", "")) == "p1", net.fight.get("cur"))

	# A player's turn: their card, in the column under the turn order.
	ok("the player's turn opens their card", mv._sel >= 0 and str(mv._tokens()[mv._sel].get("id", "")) == "p1" and "Player card" in _labels(mv._card_node), _labels(mv._card_node) if is_instance_valid(mv._card_node) else "no card")
	var col: Rect2 = mv.column_rect()
	var tr: Rect2 = tu._tracker.get_global_rect() if is_instance_valid(tu._tracker) else Rect2()
	var cr: Rect2 = mv._card_node.get_global_rect()
	ok("the column is down the left, 330 wide", col.size.x > 0 and col.position.x < 20 and absf(col.size.x - DmDock.W) < 1, col)
	ok("the turn order is at the top of the column, its width", absf(tr.position.x - col.position.x) < 2 and absf(tr.size.x - col.size.x) < 2 and absf(tr.position.y - col.position.y) < 2, [tr, col])
	ok("three in the fight: the turn order takes only what it needs (well under half)", tr.size.y < col.size.y * 0.4 and tr.size.y > 100 and tr.size.y <= tu._tracker.get_combined_minimum_size().y + 2, [tr.size.y, tu._tracker.get_combined_minimum_size().y, col.size.y])
	ok("the card fills the column under it", cr.position.y >= tr.end.y and cr.position.y - tr.end.y < 12 and absf(cr.end.y - col.end.y) < 2 and absf(cr.position.x - col.position.x) < 2, [cr, tr, col])
	ok("the map's own part is beside the column (Fit fits there)", mv._view_area().position.x >= col.end.x, [mv._view_area(), col])

	# A monster's turn: its card follows.
	await _turn_to(net, "g1")
	ok("Next turn to the Goblin opens its card", mv._sel >= 0 and str(mv._tokens()[mv._sel].get("id", "")) == "g1" and "Monster card" in _labels(mv._card_node), _labels(mv._card_node) if is_instance_valid(mv._card_node) else "no card")

	# Token ▾: the look beside the card, "Colour" beside its colours.
	var look: Control = null
	for l in mv._card_node.find_children("*", "Label", true, false):
		if l.text == "Token ▾":
			look = l
	var lp: Control = look
	while lp != null and not (lp is PanelContainer):
		lp = lp.get_parent()
	if lp != null:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.global_position = lp.get_global_rect().get_center()
			lp.gui_input.emit(ev)
	await _frames()
	var pop: Control = mv._pop_node
	var popped := is_instance_valid(pop) and pop.is_inside_tree()
	var colour_row := false
	if popped:
		for l in pop.find_children("*", "Label", true, false):
			if l.text == "Colour":
				var up: Node = l.get_parent()
				for k in 3:
					if up is HBoxContainer and up.get_child_count() >= 2:
						colour_row = true
					up = up.get_parent()
	ok("Token ▾ opens the look, \"Colour\" beside the colours", popped and colour_row, [popped, _labels(pop) if popped else []])
	var pr: Rect2 = pop.get_child(0).get_global_rect() if popped else Rect2()
	ok("…beside the card, over the map (the card stays in view)", popped and pr.position.x >= mv._card_node.get_global_rect().end.x, [pr, mv._card_node.get_global_rect()])
	mv._close_pop()
	await _frames()

	# Pop the card out: it floats; the turn order may take the whole column.
	mv._dock_mode("float", "card")
	await _frames(8)
	cr = mv._card_node.get_global_rect()
	ok("popped out: the card floats, off the column", mv._card_float and cr.position.x > col.end.x, [mv._card_float, cr])
	ok("popped out: its strip has the grip line", "Drag to move" in _labels(mv._card_node), _labels(mv._card_node))
	ok("popped out: the turn order may have the whole column", float(tu._dock.get("max_h", 0)) > col.size.y * 0.9, tu._dock)

	# Dock right: the card goes back in, and the column (the turn order too) is down the right.
	mv._dock_mode("right", "card")
	await _frames(8)
	col = mv.column_rect()
	tr = tu._tracker.get_global_rect() if is_instance_valid(tu._tracker) else Rect2()
	cr = mv._card_node.get_global_rect()
	ok("dock right: the column is down the right", col.position.x > 1000 and not mv._card_float, col)
	ok("dock right: the turn order went too", tr.position.x > 1000, tr)
	ok("dock right: the card is under it", absf(cr.position.x - col.position.x) < 2 and cr.position.y >= tr.end.y, [cr, tr])
	ok("dock right: the map's part is left of it", mv._view_area().end.x <= col.position.x, [mv._view_area(), col])
	ok("the choice is kept on the device", DmDock.side() == "right" and not DmDock.floats("card"), [DmDock.side(), DmDock.floats("card")])
	DmDock.set_mode("card", "left")

	# A window too short for the column: no column; the card floats (no dock buttons).
	await _resize(home, 1465, 600)
	mv._show_token_bar()
	await _frames(6)
	ok("a short window: no column", not mv.dock_ok() and mv.column_rect().size.x == 0, [mv.dock_ok(), mv.column_rect()])
	ok("a short window: the card floats", mv._card_float, mv._card_float)
	await _resize(home, 1465, 915)

	# A phone: no column; while a card is open its turn order is the bar.
	mv.phone = true
	mv._show_token_bar()
	await _frames(6)
	ok("a phone: no column, the card floats", not mv.dock_ok() and mv._card_float, [mv.dock_ok(), mv._card_float])
	ok("a phone: the turn order folds to its bar while the card is open", not tu.list_mode(), tu.list_mode())
	mv._sel = -1
	mv._show_token_bar()
	await _frames(6)
	mv.phone = false

	net.fight = {}
	net.stop()
	tu.queue_free()
	home.queue_free()
	await _frames()
	print("dm column: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)
