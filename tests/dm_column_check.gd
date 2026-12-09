# The DM's column (the user's pick, 2026-12-09: mockups/shots/app/dm-dock-plan.png and
# dm-turn-card.png), on a table hosted from the DM screen with the turn order (ui/turn_ui.gd) as
# main.gd has it: on a laptop-sized window the turn order and the card share a column down the
# left, the turn order only as tall as its rows (up to half); Next turn opens the card of whoever's
# turn it is, a player's too; Token ▾ drops the look beside the card ("Colour" beside its colours);
# the card pops out and floats, and docks right with the turn order; a window too short, or a phone,
# has no column (the card floats; a phone's turn order folds to its bar while a card is open).
# At Fight!, aims at a player who isn't at the table are dropped.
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

# A tap as a finger gives it: down and up on the control.
func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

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
	DirAccess.make_dir_recursive_absolute(dir.path_join("mon"))
	var img := Image.create(240, 160, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	img.save_jpg(dir.path_join("m.jpg"))
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": dir.path_join("m.jpg"), "at": "2026-12-11 20:00:00", "grid": {"across": 8, "down": 6}, "tokens": [
			{"name": "Goblin", "art": "goblin", "c": 3, "r": 2, "id": "g1", "hp": 2, "target": "e1"},
			{"name": "Bandit", "art": "bandit", "c": 5, "r": 3, "id": "b1", "hp": 11, "target": "g1"},
			{"name": "Eri", "c": 6, "r": 4, "id": "e1", "owner": "dev-eri", "color": "#c05050"},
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
	# Aims left from last session on a player who isn't here tonight are dropped; the rest kept.
	var aims := {}
	for x in mv._tokens():
		aims[str(x.get("id", ""))] = str(x.get("target", ""))
	ok("Fight!: the Goblin no longer aims at Eri (not at the table); the Bandit's aim is kept", aims.get("g1") == "" and aims.get("b1") == "g1", aims)

	# Before Begin: "Goblin starts hurt" (2 of 7 HP, from before), Full HP or Keep; asked once.
	await _frames(6)
	ok("before Begin: the turn order says the Goblin starts hurt", is_instance_valid(tu._tracker) and "Goblin starts hurt" in _labels(tu._tracker) and "Goblin 2/7" in _labels(tu._tracker), _labels(tu._tracker) if is_instance_valid(tu._tracker) else "no list")
	var full: Control = null
	for l in tu._tracker.find_children("*", "Label", true, false):
		if l.text == "Full HP":
			full = l
	while full != null and not (full is PanelContainer):
		full = full.get_parent()
	if full != null:
		_tap(full)
	await _frames(6)
	var gob: Dictionary = mv._tokens().filter(func(x): return str(x.get("id", "")) == "g1")[0]
	ok("Full HP: the Goblin is at 7/7, the line is gone", int(gob.get("hp", 0)) == 7 and not ("Goblin starts hurt" in _labels(tu._tracker)), [gob.get("hp"), _labels(tu._tracker)])
	gob["hp"] = 3  # hurt again before Begin: not asked again
	tu._dirty = true
	await _frames(6)
	ok("asked once: hurt again, no line", not ("Goblin starts hurt" in _labels(tu._tracker)), _labels(tu._tracker))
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
	await create_timer(0.4).timeout  # the glide
	var ts: Vector2 = Vector2(mv._tex.get_size()) * mv._scale
	ok("the fight's column came: the whole map glided out from under it, still whole", mv._off.x >= col.end.x - 1 and mv._off.x + ts.x <= mv.size.x + 1, [mv._off, ts, col])

	# A monster's turn: its card follows.
	await _turn_to(net, "g1")
	ok("Next turn to the Goblin opens its card", mv._sel >= 0 and str(mv._tokens()[mv._sel].get("id", "")) == "g1" and "Monster card" in _labels(mv._card_node), _labels(mv._card_node) if is_instance_valid(mv._card_node) else "no card")

	# The name is a heading, not a box to type in (a stray tap brought the keyboard up); its pencil
	# makes it one, and what's typed renames the token.
	var name_box: LineEdit = null
	var pencil: Control = null
	for c in mv._card_node.find_children("*", "", true, false):
		if c is LineEdit and c.text == "Goblin":
			name_box = c
		if c is Control and c.tooltip_text == "Rename":
			pencil = c
	ok("the Goblin's name is a heading, its box hidden, a pencil beside it", name_box != null and not name_box.visible and pencil != null and "Goblin" in _labels(mv._card_node), [name_box, pencil])
	if pencil != null:
		_tap(pencil)
		await _frames()
	ok("the pencil opens the box to type in", name_box != null and name_box.visible and name_box.has_focus() and not pencil.visible, [name_box.visible if name_box else null])
	if name_box != null:
		name_box.text = "Goblin boss"
		name_box.text_submitted.emit("Goblin boss")
		await _frames()
	ok("typed and sent: renamed, a heading again", str(mv._tokens()[mv._sel].get("name", "")) == "Goblin boss" and name_box != null and not name_box.visible and "Goblin boss" in _labels(mv._card_node) and pencil.visible, [mv._tokens()[mv._sel].get("name"), _labels(mv._card_node)])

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
	mv._zoom(2.0, mv.size / 2)  # zoomed in: the zoom is kept when the column moves
	var zoomed: float = mv._scale
	mv._dock_mode("right", "card")
	await _frames(8)
	await create_timer(0.4).timeout
	col = mv.column_rect()
	tr = tu._tracker.get_global_rect() if is_instance_valid(tu._tracker) else Rect2()
	cr = mv._card_node.get_global_rect()
	ok("dock right: the column is down the right", col.position.x > 1000 and not mv._card_float, col)
	ok("dock right: the turn order went too", tr.position.x > 1000, tr)
	ok("dock right: the card is under it", absf(cr.position.x - col.position.x) < 2 and cr.position.y >= tr.end.y, [cr, tr])
	ok("dock right: the map's part is left of it", mv._view_area().end.x <= col.position.x, [mv._view_area(), col])
	ok("dock right, zoomed in: the zoom is kept, the map fills the part beside the column", is_equal_approx(mv._scale, zoomed) and mv._off.x <= mv._view_area().position.x + 1 and mv._off.x + mv._tex.get_width() * mv._scale >= col.position.x - 1, [mv._scale, zoomed, mv._off, col])
	ok("the choice is kept on the device", DmDock.side() == "right" and not DmDock.floats("card"), [DmDock.side(), DmDock.floats("card")])
	# "Who is it attacking?": players who aren't here are one "Not here (N)" row that opens in place.
	mv._sel = 1  # the Bandit
	load("res://ui/dm_card.gd")._pick_target(mv, {})
	await _frames(4)
	var nh: Control = null
	for l in mv.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text.begins_with("Not here ("):
			nh = l
	ok("the attack choice: Eri (not here) is folded into a Not here row", nh != null and not ("Eri" in _labels(mv)), _labels(mv))
	while nh != null and not (nh is PanelContainer):
		nh = nh.get_parent()
	if nh != null:
		_tap(nh)
	await _frames(4)
	ok("the attack choice: a tap on Not here shows Eri right there", "Eri" in _labels(mv), _labels(mv))
	mv._close_pop()
	await _frames(2)
	# A monster at 0 HP stays on the map: tap it, and its card's + brings it back into the fight
	# (the user, 2026-12-09: the DM adjusts a downed enemy's HP on its card).
	var g0 := -1
	for i in mv._tokens().size():
		if str(mv._tokens()[i].get("id", "")) == "g1":
			g0 = i
	mv._tokens()[g0]["hp"] = 0
	mv._canvas.queue_redraw()
	await _frames(2)
	var gat0: Vector2 = mv._token_pos(g0, mv._tokens()[g0], mv._bench())
	ok("a monster at 0 HP can still be tapped on the map", mv._token_at(gat0) == g0, [mv._token_at(gat0), g0])
	mv._sel = g0
	mv._show_token_bar()
	await _frames(4)
	var plus: Control = null
	for l in mv._card_node.find_children("*", "Label", true, false):
		if l.text == "+" and l.is_visible_in_tree():
			plus = l.get_parent()
	while plus != null and not (plus is PanelContainer):
		plus = plus.get_parent()
	if plus != null:
		_tap(plus)
	await _frames(4)
	var g_e: Dictionary = {}
	for e in net.fight.get("list", []):
		if str(e.get("id", "")) == "g1":
			g_e = e
	ok("its card's + gives it 1 HP: no longer down in the turn order", int(mv._tokens()[g0].get("hp", 0)) == 1 and not g_e.is_empty() and not tu._down(g_e), [mv._tokens()[g0].get("hp"), g_e])
	# The wizard in the bar's Ask button while the column is down the right: no hat on the map.
	var ask: Control = home.get_node_or_null("DmAsk")
	if ask != null:
		ask._set_on(true)
		ask._show_hat()
		await _frames(4)
	ok("dock right: the wizard's hat leaves the map", ask != null and is_instance_valid(ask._hat) and not ask._hat.visible, ask._hat.visible if ask != null and is_instance_valid(ask._hat) else "no hat")
	ok("dock right: the wizard is in the bar's Ask button", is_instance_valid(mv._bar) and mv._bar.find_child("AskInBar", true, false) != null, _labels(mv._bar) if is_instance_valid(mv._bar) else "no bar")
	# Ask in the bar opens the chat, beside the column, not over the card.
	if ask != null:
		mv.ask_tap.call()
		await _frames(6)
	var chat_r: Rect2 = ask._card.get_global_rect() if ask != null and ask.is_open() else Rect2()
	ok("dock right: Ask opens the wizard's chat beside the column", chat_r.size.x > 200 and chat_r.end.x <= col.position.x and chat_r.position.y < 200, [chat_r, col])
	if ask != null:
		ask.close_chat()
	# The column back on the left: the hat comes back to the map, Ask is plain again.
	mv._dock_mode("left", "card")
	await _frames(8)
	ok("dock left: the wizard's hat is back on the map", ask != null and is_instance_valid(ask._hat) and ask._hat.visible and mv._bar.find_child("AskInBar", true, false) == null, [ask._hat.visible if ask != null and is_instance_valid(ask._hat) else "no hat"])
	if ask != null:
		ask.put_away()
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

	# Outside a fight: a card opened on a token near the left edge moves the map just enough that
	# the card doesn't hide it (the zoom kept); one away from the column doesn't move it.
	net.fight = {}
	DmDock.set_mode("card", "left")
	mv._fit(true)
	await _frames(6)
	var gi := -1
	for i in mv._tokens().size():
		if str(mv._tokens()[i].get("id", "")) == "g1":
			gi = i
	mv._tokens()[gi]["c"] = 0
	var sc0: float = mv._scale
	mv._sel = gi
	mv._show_token_bar()
	mv._canvas.queue_redraw()
	await _frames(6)
	await create_timer(0.4).timeout
	col = mv.column_rect()
	var gat: Vector2 = mv._token_pos(gi, mv._tokens()[gi], mv._bench())
	ok("no fight: the card opened on a token at the edge, the map moved it out from under the card", col.size.x > 0 and gat.x > col.end.x and is_equal_approx(mv._scale, sc0), [gat, col, mv._scale, sc0])
	var off0: Vector2 = mv._off
	mv._sel = -1
	mv._show_token_bar()
	await _frames(4)
	for i in mv._tokens().size():
		if str(mv._tokens()[i].get("id", "")) == "b1":
			mv._sel = i
	mv._show_token_bar()
	mv._canvas.queue_redraw()
	await _frames(6)
	await create_timer(0.4).timeout
	ok("no fight: a card on a token away from the column leaves the map where it is", mv._off.is_equal_approx(off0), [mv._off, off0])

	net.stop()
	tu.queue_free()
	home.queue_free()
	await _frames()
	print("dm column: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)
