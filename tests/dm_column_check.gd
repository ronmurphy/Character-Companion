# The DM's column (the user's pick, 2026-12-09: mockups/shots/app/dm-dock-plan.png and
# dm-turn-card.png), on a table hosted from the DM screen with the turn order (ui/turn_ui.gd) as
# main.gd has it: on a laptop-sized window the turn order and the card share a column down the
# left, the turn order only as tall as its rows (up to half); Next turn opens the card of whoever's
# turn it is, a player's too; Look ▾ drops the look beside the card ("Colour" beside its colours);
# the card pops out and floats, and docks right with the turn order; the turn order popped out starts
# beside the column, off it and the card, either side (a narrow window: as near as fits, under the
# card's strip), and once dragged stays where it was put; a note over the map (an Undo) keeps clear
# of a popped-out turn order or card (no room beside: under it); a window too short, or a phone,
# has no column (the card floats; a phone's turn order folds to its bar while a card is open).
# At Fight!, aims at a player who isn't at the table are dropped.
# A legendary monster's counts (the user's pick B with D, 2026-12-12: mockups/shots/app/
# legendary-options.jpg): its legendary actions left (Use, once a round, in its lair), its breath
# Used till its d6 at its turn, Legendary Resistance after a failed save (its card's and a player's
# spell), and the nudge after another creature's turn (a tap uses one; Not now till the next round).
# A charge (the user's pick C with A, 2026-12-12: mockups/shots/app/charge-options.jpg): a 2024 boar
# walks 20 ft straight at the bandit and Gores it: the charge is added by itself (× takes it off), and
# a second Gore without moving only offers "+ Charged".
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

# Where a monster's attacks are on its turn: its row in the turn order (ui/turn_ui.gd _turn_panel,
# the user's pick B, 2026-12-19), else its card.
func _atk_node(mv) -> Node:
	for tu in root.get_tree().get_nodes_in_group("cc_turn_ui"):
		if is_instance_valid(tu._turn_box) and tu._turn_box.is_inside_tree():
			return tu._turn_box
	return mv._card_node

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
	# "named": its once-over done (ui/map_view.gd _name_old_map), so the plain "Goblin" stays.
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": dir.path_join("m.jpg"), "at": "2026-12-11 20:00:00", "named": true, "grid": {"across": 8, "down": 6}, "tokens": [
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
	# A note over the map beside the list alone (the first-time hint, an Undo): it moves clear when the
	# card opens beside the list (the render, 2026-12-19: the hint was left under the card).
	mv.map_note("A note over the map", Callable(), 30.0)
	await _frames(2)
	var note_was: Rect2 = mv._note_node.get_global_rect()
	var col_was: Rect2 = mv.column_rect()
	net.fight_op({"op": "next"})  # Begin: the highest (the player, 30) goes first
	await _frames(8)
	# The card waits for its row's Card chip (the user's test, 2026-12-20: "the dm tools rail, tracker,
	# then the card is over 50% of the screen ... make it a button at the right end of the tracker").
	ok("Begin: the player's token picked, no card, the column only the list's", mv._sel >= 0 and str(mv._tokens()[mv._sel].get("id", "")) == "p1" and not mv.card_shown()
		and absf(mv.column_rect().size.x - col_was.size.x) < 1, [mv._sel, mv.card_shown(), mv.column_rect(), col_was])
	var p1_chip: Control = tu._tracker.find_child("CardChip_p1", true, false) if is_instance_valid(tu._tracker) else null
	ok("…a Card chip at the right end of each row", p1_chip != null and tu._tracker.find_child("CardChip_g1", true, false) != null
		and p1_chip.get_global_rect().end.x > tu._tracker.get_global_rect().end.x - 40)
	if p1_chip != null:
		_tap(p1_chip)
	await _frames(8)
	var note_now: Rect2 = mv._note_node.get_global_rect() if is_instance_valid(mv._note_node) else Rect2()
	ok("a note beside the list moves clear of the card opening beside it", note_was.position.x < mv.global_position.x + mv.column_rect().end.x
		and note_now.position.x >= mv.global_position.x + mv.column_rect().end.x - 1 and mv.column_rect().size.x > col_was.size.x, [note_was, note_now, col_was, mv.column_rect()])
	ok("round 1 begins on the player", str(net.fight.get("cur", "")) == "p1", net.fight.get("cur"))

	# A player's turn: their card, beside the turn order (the user, 2026-12-19: card-beside-options.jpg A).
	ok("its Card chip opens the player's card", mv._sel >= 0 and str(mv._tokens()[mv._sel].get("id", "")) == "p1" and "Player card" in _labels(mv._card_node), _labels(mv._card_node) if is_instance_valid(mv._card_node) else "no card")
	var col: Rect2 = mv.column_rect()
	var tr: Rect2 = tu._tracker.get_global_rect() if is_instance_valid(tu._tracker) else Rect2()
	var cr: Rect2 = mv._card_node.get_global_rect()
	ok("the column is down the left (right of the DM's rail): the turn order's 330 and the card's 330 beside it", col.size.x > 0 and absf(col.position.x - mv._left_x()) < 1 and absf(col.size.x - (DmDock.W * 2 + 8)) < 1, [col, mv.rail_rect()])
	ok("the turn order is at the top of the column, at its left edge, 330 wide", absf(tr.position.x - col.position.x) < 2 and absf(tr.size.x - DmDock.W) < 2 and absf(tr.position.y - col.position.y) < 2, [tr, col])
	ok("three in the fight: the turn order takes only what it needs (well under half)", tr.size.y < col.size.y * 0.4 and tr.size.y > 100 and tr.size.y <= tu._tracker.get_combined_minimum_size().y + 2, [tr.size.y, tu._tracker.get_combined_minimum_size().y, col.size.y])
	ok("the card is beside it (on its right), from the top, as tall as it needs", cr.position.x >= tr.end.x and absf(cr.end.x - col.end.x) < 2 and absf(cr.position.y - col.position.y) < 2 and cr.end.y <= col.end.y + 1, [cr, tr, col])
	ok("the map's own part is beside the column (Fit fits there)", mv._view_area().position.x >= col.end.x, [mv._view_area(), col])
	await create_timer(0.4).timeout  # the glide
	var ts: Vector2 = Vector2(mv._tex.get_size()) * mv._scale
	ok("the fight's column came: the whole map glided out from under it, still whole", mv._off.x >= col.end.x - 1 and mv._off.x + ts.x <= mv.size.x + 1, [mv._off, ts, col])

	# A monster's turn: its row opens in the turn order (the user's pick B, 2026-12-19), the column
	# all its; Card on its row brings its card.
	await _turn_to(net, "g1")
	ok("Next turn to the Goblin opens its row in the turn order and picks it; the player's card closed, the Goblin's waits", is_instance_valid(tu._turn_box) and mv._sel >= 0 and str(mv._tokens()[mv._sel].get("id", "")) == "g1"
		and not mv.card_shown(), [mv._sel, mv.card_shown()])
	var g1_chip: Control = tu._tracker.find_child("CardChip_g1", true, false)
	if g1_chip != null:
		_tap(g1_chip)
	await _frames(8)
	ok("…its Card chip brings its card, beside the list; the chip lit, a second tap closes it", "Monster card" in _labels(mv._card_node) and mv.card_shown() and _chip_lit(tu, "g1"),
		[_labels(mv._card_node) if is_instance_valid(mv._card_node) else "no card"])
	_tap(tu._tracker.find_child("CardChip_g1", true, false))
	await _frames(8)
	ok("…closed: no card, the Goblin still picked", not mv.card_shown() and mv._sel >= 0 and str(mv._tokens()[mv._sel].get("id", "")) == "g1" and not _chip_lit(tu, "g1"))
	_tap(tu._tracker.find_child("CardChip_g1", true, false))
	await _frames(8)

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
	ok("typed and sent: renamed, a heading again", str(mv._tokens()[mv._sel].get("name", "")) == "Goblin boss" and name_box != null and not name_box.visible and "Goblin boss" in _labels(mv._card_node) and pencil.visible, [mv._tokens()[mv._sel].get("name"), name_box.visible if name_box != null else null, pencil.visible if pencil != null else null, name_box.is_inside_tree() if name_box != null else null, _labels(mv._card_node)])

	# Look ▾ ("Token ▾" till the UI audit #7, 2026-12-20): the look beside the card, "Colour" beside its colours.
	var look: Control = null
	for l in mv._card_node.find_children("*", "Label", true, false):
		if l.text == "Look ▾":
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
	ok("Look ▾ opens the look, \"Colour\" beside the colours", popped and colour_row, [popped, _labels(pop) if popped else []])
	# The UI audit #7 (the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-07-raise-lower.jpg): colour
	# and frame only; Raise, Lower and Remove are the hold menu's ("Over / under").
	ok("UI audit #7: Look ▾ has no Raise, Lower or Remove, and says where they are", popped and not _labels(pop).any(func(x): return x in ["Raise", "Lower", "Remove"])
		and pop.find_child("LayerHint", true, false) != null, _labels(pop) if popped else [])
	var pr: Rect2 = pop.get_child(0).get_global_rect() if popped else Rect2()
	ok("…beside the card, over the map (the card stays in view)", popped and pr.position.x >= mv._card_node.get_global_rect().end.x, [pr, mv._card_node.get_global_rect()])
	mv._close_pop()
	await _frames()

	# The UI audit #11 (the user's pick D, 2026-12-20): one Dock ▾ in words, on the column's first
	# strip (the turn order's in a fight); the card's strip none; no icon buttons.
	var tdock: Control = tu._tracker.find_child("DockMenu", true, false) if is_instance_valid(tu._tracker) else null
	ok("UI audit #11: Dock ▾ on the turn order's strip only; no icons", tdock != null and "Dock ▾" in _labels(tdock) and mv._card_node.find_child("DockMenu", true, false) == null
		and not (tu._tracker.find_children("*", "Control", true, false) + mv._card_node.find_children("*", "Control", true, false)).any(func(c): return str(c.tooltip_text) in ["Dock left", "Pop out", "Dock right"]))
	if tdock != null:
		_tap(tdock)
	await _frames()
	var dmenu: Node = mv._pop_node.find_child("DockMenuCard", true, false) if is_instance_valid(mv._pop_node) else null
	ok("UI audit #11: …its menu: Column on the left (now), on the right, Pop out the turn order, Pop out the card", dmenu != null
		and ["DockLeft", "DockRight", "PopTurn", "PopCard"].all(func(n): return dmenu.find_child(n, true, false) != null) and "Column on the left" in _labels(dmenu) and "Pop out the card" in _labels(dmenu))
	# …just under the chip, over the turn order (the user's test, 2026-12-20, a 1779 × 877 window: on
	# the right it opened at the top left, over the rail; on the left under the whole list).
	var at_chip: Array = _menu_at_chip(mv, tdock)
	ok("…the menu opens just under the Dock ▾ chip, lined up with it, over the turn order: the column on the left", at_chip[0], at_chip[1])
	# Pop the card out (from the menu): it floats; the turn order may take the whole column.
	var popc: Control = dmenu.find_child("PopCard", true, false) if dmenu != null else null
	if popc != null:
		_tap(popc)
	else:
		mv._dock_mode("float", "card")
	await _frames(8)
	cr = mv._card_node.get_global_rect()
	ok("popped out: the card floats, off the column", mv._card_float and cr.position.x > col.end.x, [mv._card_float, cr])
	ok("popped out: its strip has the grip line", "Drag to move" in _labels(mv._card_node), _labels(mv._card_node))
	ok("popped out: the turn order may have the whole column", float(tu._dock.get("max_h", 0)) > col.size.y * 0.9, tu._dock)
	# A note over the map (an Undo) keeps clear of the popped-out card, beside it (2026-12-20).
	mv.map_note("A note over the map", func(): pass, 30.0)
	await _frames(4)
	var nc: Array = _note_clear_of(mv, [cr])
	ok("a note with Undo keeps clear of the popped-out card", nc[0], nc[1])
	var dock_it: Control = mv._card_node.find_child("DockIt", true, false)
	ok("UI audit #11: popped out, the card's strip has Dock it (no menu)", dock_it != null and "Dock it" in _labels(dock_it) and mv._card_node.find_child("DockMenu", true, false) == null)
	if dock_it != null:
		_tap(dock_it)
	await _frames(8)
	ok("UI audit #11: …Dock it: back in the column, on its side", not mv._card_float and not DmDock.floats("card") and DmDock.side() == "left")
	mv._dock_mode("float", "card")
	await _frames(8)

	# Dock right: the card goes back in, and the column (the turn order too) is down the right.
	mv._zoom(2.0, mv.size / 2)  # zoomed in: the zoom is kept when the column moves
	var zoomed: float = mv._scale
	mv._dock_mode("right", "card")
	await _frames(8)
	await create_timer(0.4).timeout
	col = mv.column_rect()
	tr = tu._tracker.get_global_rect() if is_instance_valid(tu._tracker) else Rect2()
	cr = mv._card_node.get_global_rect()
	ok("dock right: the column is down the right", col.position.x > mv.size.x / 2.0 - DmDock.W and absf(col.end.x - (mv.size.x - 8)) < 2 and not mv._card_float, [col, mv.size])
	ok("dock right: the turn order went too", tr.position.x > 1000, tr)
	ok("dock right: the turn order at the right edge, the card on its left", absf(tr.end.x - col.end.x) < 2 and absf(cr.position.x - col.position.x) < 2 and cr.end.x <= tr.position.x + 1, [cr, tr, col])
	ok("dock right: the map's part is left of it", mv._view_area().end.x <= col.position.x, [mv._view_area(), col])
	ok("dock right, zoomed in: the zoom is kept, the map fills the part beside the column", is_equal_approx(mv._scale, zoomed) and mv._off.x <= mv._view_area().position.x + 1 and mv._off.x + mv._tex.get_width() * mv._scale >= col.position.x - 1, [mv._scale, zoomed, mv._off, col])
	ok("the choice is kept on the device", DmDock.side() == "right" and not DmDock.floats("card"), [DmDock.side(), DmDock.floats("card")])
	var rdock: Control = tu._tracker.find_child("DockMenu", true, false) if is_instance_valid(tu._tracker) else null
	if rdock != null:
		_tap(rdock)
	await _frames()
	at_chip = _menu_at_chip(mv, rdock)
	ok("…the menu opens just under the Dock ▾ chip, lined up with it, over the turn order: the column on the right", at_chip[0], at_chip[1])
	mv._close_pop()
	# The turn order popped out: the card's strip has the Dock ▾, and its menu opens under it there too.
	mv._dock_mode("float", "turn")
	await _frames(8)
	var cdock: Control = mv._card_node.find_child("DockMenu", true, false) if is_instance_valid(mv._card_node) else null
	if cdock != null:
		_tap(cdock)
	await _frames()
	at_chip = _menu_at_chip(mv, cdock)
	ok("…and under the card's Dock ▾ when the turn order is popped out", cdock != null and at_chip[0], at_chip[1])
	mv._close_pop()
	# Popped out and never dragged, it starts beside the column on the map's side, at the top, inside
	# the window: off the column, the card and the rail (the user's bug, 2026-12-20: it started on the
	# column's own spot, over the column and the card).
	await _frames(4)
	var fl: Array = _float_clear(mv, tu)
	ok("popped out, the column on the right: the turn order starts beside it on its left, at the top, over neither the column, the card nor the rail", fl[0], fl[1])
	# A note with Undo over the map keeps clear of the popped-out list, on the side with the most room
	# (2026-12-20: beside the list, the note's right end and its Undo went under it).
	mv.map_note("A note over the map", func(): pass, 30.0)
	await _frames(4)
	nc = _note_clear_of(mv, [tu._tracker.get_global_rect()])
	ok("a note with Undo keeps clear of the popped-out turn order (the column on the right)", nc[0], nc[1])
	mv._dock_mode("left", "card")  # the column moves; the turn order stays out
	await _frames(8)
	fl = _float_clear(mv, tu)
	ok("…the column on the left: beside it on its right", fl[0], fl[1])
	nc = _note_clear_of(mv, [tu._tracker.get_global_rect()])
	ok("…the note moves clear again when the list moves (the column on the left)", nc[0], nc[1])
	# A window too narrow for both: as far toward the map as the window lets it (the least of the
	# column covered), never over the rail or past the window's edge, under the card's strip.
	await _resize(home, 720, 915)
	await _frames(4)
	fl = _float_clear(mv, tu, true)
	ok("a narrow window, the column on the left: at the window's right edge, the least of the column covered, under the card's strip", fl[0], fl[1])
	mv.map_note("A note over the map", func(): pass, 30.0)
	await _frames(4)
	nc = _note_clear_of(mv, [tu._tracker.get_global_rect()])
	ok("…no room beside the list: the note goes under it", nc[0] and mv._note_node.get_global_rect().position.y >= tu._tracker.get_global_rect().end.y, nc[1])
	mv._dock_mode("right", "card")
	await _frames(8)
	fl = _float_clear(mv, tu, true)
	ok("…the column on the right: just right of the rail, the least of the column covered, under the card's strip", fl[0], fl[1])
	nc = _note_clear_of(mv, [tu._tracker.get_global_rect()])
	ok("…the note under the list there too", nc[0] and mv._note_node.get_global_rect().position.y >= tu._tracker.get_global_rect().end.y, nc[1])
	mv._note_node.queue_free()
	await _resize(home, 1465, 915)
	await _frames(4)
	# Dragged by its strip, it stays where the DM drops it (over the column, if that's where), built
	# again or the column moved.
	var grip: Control = null
	for l in tu._tracker.find_children("*", "Label", true, false) if is_instance_valid(tu._tracker) else []:
		if l.text == "Drag to move":
			grip = l
	while grip != null and grip.mouse_default_cursor_shape != Control.CURSOR_MOVE:
		grip = grip.get_parent() as Control
	var want: Vector2 = mv.global_position + mv.column_rect().position + Vector2(40, 60)
	var dropped := Vector2(-1, -1)
	var grabbed := grip != null  # the grip is built again with the list: freed, it reads as null
	if grabbed:
		var from: Vector2 = grip.get_global_rect().get_center()
		var to: Vector2 = from + want - tu._tracker.position
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.global_position = from
		grip.gui_input.emit(press)
		var mo := InputEventMouseMotion.new()
		mo.global_position = to
		grip.gui_input.emit(mo)
		var rel := InputEventMouseButton.new()
		rel.button_index = MOUSE_BUTTON_LEFT
		rel.global_position = to
		grip.gui_input.emit(rel)
		await _frames(2)
		dropped = tu._tracker.position
	tu._dirty = true
	await _frames(8)
	ok("dragged by its strip: it stays where it was dropped (over the column), built again", grabbed and dropped.distance_to(want) < 2 and tu._tracker.position.distance_to(dropped) < 2, [want, dropped, tu._tracker.position])
	mv._dock_mode("left", "card")
	await _frames(8)
	ok("…and the column moving to the other side leaves it there", tu._tracker.position.distance_to(dropped) < 2 and DmDock.side() == "left", [dropped, tu._tracker.position])
	DmDock.set_pref("dm_float_at_turn", "")  # not dragged again for what follows
	mv._dock_mode("right", "turn")
	await _frames(8)
	# Who it's attacking: one picker, the name chips, on its card too (the UI audit #1, the user's pick
	# C, 2026-12-20; the "Who is it attacking?" pop-up went): a player who isn't here comes last,
	# faded, after Nobody.
	mv.open_card(1)  # the Bandit
	await _frames(4)
	# Eri is in no fight (not at the table when it started): not a face at all (the user's test,
	# 2026-12-20: players out of the fight were listed). In the fight but off the map: faded, last.
	ok("who it's attacking: Eri, in no fight, isn't a face", root.find_children("Target_Eri", "", true, false).filter(func(n): return n is Control and n.is_visible_in_tree()).is_empty()
		and root.find_children("Target_Nobody", "", true, false).any(func(n): return n is Control and n.is_visible_in_tree()))
	net.fight.list.append({"id": "e1", "name": "Eri", "dev": "dev-eri", "init": 1, "tie": 1, "conds": []})
	mv._show_token_bar()
	await _frames(4)
	var eri_chip: Control = null
	for n in root.find_children("Target_Eri", "", true, false):
		if n is Control and n.is_visible_in_tree():
			eri_chip = n
	var nob: Node = eri_chip.get_parent().get_node_or_null("Target_Nobody") if eri_chip != null else null
	# Faces only (the user's pick D, 2026-12-20): her name in its tooltip ("Eri · not on the map").
	ok("who it's attacking: Eri, not here, is a face after Nobody", eri_chip != null and eri_chip.tooltip_text == "Eri · not on the map" and _labels(eri_chip).is_empty() and nob != null and nob.get_index() < eri_chip.get_index(),
		[eri_chip, eri_chip.tooltip_text if eri_chip != null else "", _labels(eri_chip) if eri_chip != null else []])
	net.fight.list = net.fight.list.filter(func(e): return str(e.get("id", "")) != "e1")
	ok("no \"Who is it attacking?\" pop-up or Not here row", not _labels(mv).any(func(x): return x == "Who is it attacking?" or x.begins_with("Not here (")), _labels(mv))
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
	mv.open_card(g0)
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
	# = sets its hit points to the number typed (Gabe, 2026-12-11: "edit on the fly a monsters hp");
	# past its most, the most goes up too.
	var eq_b: Control = mv._card_node.find_child("HpSet", true, false)
	var amt: LineEdit = eq_b.get_parent().get_parent().find_children("*", "LineEdit", true, false)[0] if eq_b != null else null
	var found := amt != null
	if found:
		amt.text = "40"
		_tap(eq_b)
		await _frames(4)
	ok("its card's = sets its HP to 40, its most too", found and int(mv._tokens()[g0].get("hp", 0)) == 40 and int(mv._tokens()[g0].get("hp_max", 0)) == 40, [mv._tokens()[g0].get("hp"), mv._tokens()[g0].get("hp_max")])
	# "-5" (or junk) and =: not 0 HP, the monster isn't dropped (the review, 2026-12-17).
	eq_b = mv._card_node.find_child("HpSet", true, false)
	amt = eq_b.get_parent().get_parent().find_children("*", "LineEdit", true, false)[0] if eq_b != null else null
	if eq_b != null and amt != null:
		amt.text = "-5"
		_tap(eq_b)
		await _frames(4)
	ok("its card's = with \"-5\": still 40 HP, not dropped", eq_b != null and int(mv._tokens()[g0].get("hp", 0)) == 40, mv._tokens()[g0].get("hp"))
	# The wizard in the bar's Ask button while the column is down the right: no hat on the map.
	var ask: Control = home.get_node_or_null("DmAsk")
	if ask != null:
		ask._set_on(true)
		ask._show_hat()
		await _frames(4)
	ok("dock right: the wizard's hat leaves the map", ask != null and is_instance_valid(ask._hat) and not ask._hat.visible, ask._hat.visible if ask != null and is_instance_valid(ask._hat) else "no hat")
	ok("dock right: the wizard is in the bar's Ask button (on the DM's rail)", is_instance_valid(mv._bar) and (mv._bar.find_child("AskInBar", true, false) != null or (is_instance_valid(mv._rail) and mv._rail.find_child("AskInBar", true, false) != null)), _labels(mv._bar) if is_instance_valid(mv._bar) else "no bar")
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
	mv.open_card(-1)
	await _frames(6)
	mv.phone = false
	mv._show_token_bar()
	await _frames(6)

	await _turn_to(net, "b1")
	mv.open_card(-1)
	await _frames(6)
	# An opportunity attack while the list is up: it's rolled on the goblin's card, which must come up by itself. It was
	# picked only, as a tap on the map does, and the DM saw nothing at all (the walkthrough, 2027-01-02).
	ok("the list is back, no card open", tu.list_mode() and mv.card_by_button() and not mv.card_shown(), [tu.list_mode(), mv.card_shown()])
	var goblin: Dictionary = mv._tokens()[mv._token_index("g1")]
	load("res://ui/opp_card.gd").open(self, net, {"id": "q9", "mover": "Cuprum", "mover_id": "p1", "foe": "Goblin", "foe_id": "g1", "at": [int(goblin.c) - 1, int(goblin.r)]})
	await _frames(6)
	var opp = root.get_node_or_null("OppCard")
	ok("Cuprum leaves the Goblin's reach: the DM is asked", opp != null and opp.find_child("OppAttack0", true, false) != null, opp)
	if opp != null and opp.find_child("OppAttack0", true, false) != null:
		_tap(opp.find_child("OppAttack0", true, false))
		await _frames(8)
		ok("...its attack picked: the Goblin's card comes up with the roll on it", mv.card_shown() and "Monster card" in _labels(mv._card_node) and mv._card_node.find_child("RollResult", true, false) != null,
			[mv.card_shown(), mv._sel, mv._tokens()[mv._token_index("p1")].get("target", "")])
	mv.open_card(-1)
	await _frames(4)

	# The same for a player's card: "Attacking: Goblin ›" opens the Goblin's.
	net.sheets["dev-cu"] = load("res://tests/mastery_check.gd").hero()
	mv._tokens()[mv._token_index("p1")]["target"] = "g1"
	mv.open_card(mv._token_index("p1"))
	await _frames(6)
	var aimed: Control = null
	for l in mv._card_node.find_children("*", "Label", true, false):
		if l.text.begins_with("Attacking: Goblin"):
			aimed = l
	while aimed != null and not (aimed is PanelContainer):
		aimed = aimed.get_parent()
	ok("Cuprum's card says who they're attacking", aimed != null, _labels(mv._card_node))
	if aimed != null:
		_tap(aimed)
		await _frames(6)
		ok("...a tap opens the Goblin's card", mv.card_shown() and "Monster card" in _labels(mv._card_node), [mv.card_shown(), mv._sel])
	mv.open_card(-1)
	net.sheets.erase("dev-cu")
	await _frames(4)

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
	mv.open_card(gi)
	mv._canvas.queue_redraw()
	await _frames(6)
	await create_timer(0.4).timeout
	col = mv.column_rect()
	var gat: Vector2 = mv._token_pos(gi, mv._tokens()[gi], mv._bench())
	ok("no fight: the card opened on a token at the edge, the map moved it out from under the card", col.size.x > 0 and gat.x > col.end.x and is_equal_approx(mv._scale, sc0), [gat, col, mv._scale, sc0])
	var off0: Vector2 = mv._off
	mv.open_card(-1)
	await _frames(4)
	for i in mv._tokens().size():
		if str(mv._tokens()[i].get("id", "")) == "b1":
			mv._sel = i
			mv.card_for = "b1"
	mv._show_token_bar()
	mv._canvas.queue_redraw()
	await _frames(6)
	await create_timer(0.4).timeout
	ok("no fight: a card on a token away from the column leaves the map where it is", mv._off.is_equal_approx(off0), [mv._off, off0])

	await _legendary(net, mv)
	await _charge(net, mv)

	net.stop()
	tu.queue_free()
	home.queue_free()
	await _frames()
	print("dm column: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)

# The card (or anything) holding a label with this text, up to its tappable panel.
func _panel_of(root_: Node, text: String) -> Control:
	if root_ == null:
		return null
	for l in root_.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == text:
			var p: Node = l
			while p != null and not (p is PanelContainer):
				p = p.get_parent()
			return p
	return null

# In the row (an attack's or a legendary action's panel) whose name is row_name, the chip saying chip_text.
func _chip_in_row(root_: Node, row_name: String, chip_text: String) -> Control:
	for l in root_.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == row_name:
			var p: Node = l
			while p != null and not (p is PanelContainer and p.find_children("*", "Label", true, false).any(func(x): return x.text == chip_text)):
				p = p.get_parent()
			if p != null:
				return _panel_of(p, chip_text)
	return null

func _entry(net, id: String) -> Dictionary:
	for e in net.fight.get("list", []):
		if str(e.get("id", "")) == id:
			return e
	return {}

func _nudge(mv: Control) -> Control:
	for c in mv.get_children():
		if c.has_meta("cc_leg_nudge") and not c.is_queued_for_deletion():
			return c
	return null

func _legendary(net, mv: Control) -> void:
	# A 2024 adult red dragon (Arvo) and a kobold join the map; a new fight (the monsters only: a
	# player with no device leaves the fight at the next token change): the bandit 20, the goblin 18,
	# Arvo 15, the kobold 5.
	mv._tokens().append({"name": "Arvo", "art": "adult-red-dragon", "ed": "2024", "c": 4, "r": 0, "id": "d1"})
	mv._tokens().append({"name": "Kobold", "art": "kobold", "c": 0, "r": 5, "id": "k1"})
	mv._changed()
	mv._start_fight()
	await _frames(4)
	for pair in [["b1", 20], ["g1", 18], ["d1", 15], ["k1", 5]]:
		net.fight_op({"op": "init", "id": pair[0], "total": pair[1]})
	net.fight_op({"op": "next"})
	await _frames(6)
	ok("legendary: a new fight begins on the bandit, Arvo in it", str(net.fight.get("cur", "")) == "b1" and not _entry(net, "d1").is_empty(), [net.fight.get("cur"), net.fight.get("list")])
	var di: int = mv._token_index("d1")
	var dk: Dictionary = mv._tokens()[di]
	mv.open_card(di)
	await _frames(4)
	var labs := _labels(mv._card_node)
	ok("Arvo's card: 3 of 3 legendary actions left, Legendary Resistance 3 of 3 today, its lair box not ticked",
		"LEGENDARY ACTIONS · 3 of 3 left" in labs and "Legendary Resistance: 3 of 3 left today" in labs and "In its lair (4 a round)" in labs and not ("✓" in labs) and "Pounce" in labs, labs)
	# Use (1) on Fiery Rays: counted in the fight, and it's once a round.
	var use := _chip_in_row(mv._card_node, "Fiery Rays", "Use (1)")
	if use != null:
		_tap(use)
	await _frames(4)
	var de := _entry(net, "d1")
	labs = _labels(mv._card_node)
	ok("Use (1) on Fiery Rays: 2 of 3 left, it says Used this round, in the history", int(de.get("leg", 0)) == 1 and de.get("leg_once", []) == ["Fiery Rays"]
		and "LEGENDARY ACTIONS · 2 of 3 left" in labs and "Used this round" in labs
		and net.combat_log.any(func(x): return str(x.get("text", "")) == "Arvo: Fiery Rays (a legendary action)."), [de, labs])
	# In its lair: 4 a round, 4 Legendary Resistance a day.
	var lair := _panel_of(mv._card_node, "In its lair (4 a round)")
	if lair != null:
		_tap(lair)
	await _frames(4)
	labs = _labels(mv._card_node)
	ok("in its lair: 3 of 4 left, Legendary Resistance 4 of 4", dk.get("lair", false) == true and "LEGENDARY ACTIONS · 3 of 4 left" in labs and "Legendary Resistance: 4 of 4 left today" in labs and "In its lair (4 a round)" in labs and "✓" in labs, labs)
	# Fire Breath rolled: Used · 5–6 on its row.
	var breath := _chip_in_row(mv._card_node, "Fire Breath", "Roll")
	if breath != null:
		_tap(breath)
	await _frames(6)
	de = _entry(net, "d1")
	ok("Fire Breath rolled: spent in the fight, \"Used · 5–6\" on its row", de.get("spent", {}) == {"Fire Breath": 5} and "Used · 5–6" in _labels(mv._card_node), [de.get("spent"), _labels(mv._card_node)])
	# The bandit's turn ends: no pop-up asks (the user, 2026-12-12: "yes to no reminder"); Arvo's card
	# lists what it can still take, each with Use.
	net.fight_op({"op": "next"})
	await _frames(6)
	ok("the bandit's turn ended: no legendary pop-up", _nudge(mv) == null, _labels(_nudge(mv)) if _nudge(mv) != null else [])
	mv.open_card(di)
	await _frames(3)
	var pounce := _chip_in_row(mv._card_node, "Pounce", "Use (1)")
	dk["target"] = "k1"  # the kobold, 3 squares off: Pounce walks up to half its Speed (4 squares) first
	var was := Vector2i(int(dk.c), int(dk.r))
	if pounce != null:
		_tap(pounce)
	await create_timer(1.2).timeout
	await _frames(6)
	var ak: Dictionary = mv._tokens()[mv._token_index("d1")]
	ok("Pounce off its turn: it walks into its Rend's reach of the kobold (half its Speed at most), still the goblin's turn",
		Vector2i(int(ak.c), int(ak.r)) != was and _labels(mv._card_node).any(func(x): return x.begins_with("Moves ") and x.ends_with(" to Kobold.")) and str(net.fight.cur) == "g1"
		and mv.reaches(ak, mv._tokens()[mv._token_index("k1")], 2), [ak, _labels(mv._card_node)])
	de = _entry(net, "d1")
	labs = _labels(mv._card_node)
	ok("Use on Pounce: used (2 now), Arvo's card says so", int(de.get("leg", 0)) == 2 and str(mv._tokens()[mv._sel].get("id", "")) == "d1"
		and labs.any(func(x): return x.begins_with("Arvo: Pounce, a legendary action · 2 of 4 left")), [de.get("leg"), labs])
	ok("…and its \"makes one Rend attack\" rolls its Rend", labs.any(func(x): return x.begins_with("Moves up to half its Speed")) and labs.any(func(x): return x.begins_with("Hit: "))
		and str(load("res://ui/dm_card.gd")._state(mv, dk).get("send", {}).get("attack", "")) == "Rend", labs)
	ak.c = was.x  # back where it was (the boar's charge later runs along row 3)
	ak.r = was.y
	ak.erase("target")
	mv._changed()
	# "one Claw or Tail attack" (the user's pick A, 2026-12-12): the 2024 Tarrasque's Onslaught lights
	# its Claw and Tail rows (tagged Onslaught); a roll of one is the attack, and the lights go.
	mv._tokens().append({"name": "Tarrasque", "art": "tarrasque", "ed": "2024", "c": 0, "r": 0, "id": "tq"})
	mv._changed()
	mv.open_card(mv._token_index("tq"))
	await _frames(3)
	var DmC = load("res://ui/dm_card.gd")
	var tq: Dictionary = mv._tokens()[mv._sel]
	var tst: Dictionary = load("res://core/monsters.gd").of(tq)
	var ons: Dictionary = (tst.get("legendary", []) as Array).filter(func(x): return str(x.name) == "Onslaught")[0]
	await DmC.leg_use(mv, tq, tst, ons, DmC._state(mv, tq))
	await _frames(3)
	var lit_rows: Array = mv._card_node.find_children("*", "PanelContainer", true, false).filter(func(c): return c.has_meta("lit") and c.is_visible_in_tree())
	var lit_names: Array = lit_rows.map(func(c): return _labels(c)[0] if _labels(c).size() else "")
	labs = _labels(mv._card_node)
	ok("Onslaught: its Claw and Tail rows lit (tagged Onslaught), not Bite; the card says roll one",
		lit_names == ["Claw", "Tail"] and lit_rows.all(func(c): return "Onslaught" in _labels(c)) and labs.any(func(x): return x.begins_with("Roll its Claw or Tail, lit above.")), [lit_names, labs])
	var claw_roll: Control = null
	for l in lit_rows[0].find_children("*", "Label", true, false) if lit_rows.size() else []:
		if l.text == "Roll":
			claw_roll = l
	while claw_roll != null and not (claw_roll is PanelContainer):
		claw_roll = claw_roll.get_parent()
	if claw_roll != null:
		_tap(claw_roll)
	await _frames(4)
	labs = _labels(mv._card_node)
	ok("…its Claw rolled: the lights go", mv._card_node.find_children("*", "PanelContainer", true, false).filter(func(c): return c.has_meta("lit") and c.is_visible_in_tree()).is_empty()
		and labs.any(func(x): return x.begins_with("Hit: ")) and str(DmC._state(mv, tq).get("send", {}).get("attack", "")) == "Claw", labs)
	mv._tokens().remove_at(mv._token_index("tq"))
	mv._sel = mv._token_index("d1")
	mv.card_for = "d1"
	mv._changed()
	mv._show_token_bar()
	await _frames(3)
	# Arvo's own turn: no nudge for it; its legendary actions back; its breath's d6 rolled (for the DM only).
	net.fight_op({"op": "next"})
	await _frames(6)
	de = _entry(net, "d1")
	var rech: Array = net.combat_log.filter(func(x): return str(x.get("what", "")) == "Fire Breath recharge")
	ok("Arvo's turn: no nudge, its legendary actions back, Fire Breath's d6 rolled for the DM only",
		str(net.fight.cur) == "d1" and _nudge(mv) == null and not de.has("leg") and not de.has("leg_once") and rech.size() == 1 and rech[0].get("dm_only", false)
		and (de.has("spent") != rech[0].get("ok", false)), [de, rech])
	mv.open_card(mv._token_index("d1"))  # its row in the turn order has its attacks; its card, by Card
	await _frames(4)
	ok("…its card shows 4 of 4 again", "LEGENDARY ACTIONS · 4 of 4 left" in _labels(mv._card_node), _labels(mv._card_node))
	var d6 := int(rech[0].get("total", 0)) if rech.size() else 0
	ok("…and Fire Breath's row says what its d6 rolled", (("d6: %d, not yet" % d6) if de.has("spent") else ("Back · d6: %d" % d6)) in _labels(_atk_node(mv)), [d6, _labels(_atk_node(mv))])
	# Its own turn ending asks nothing, and nor does the kobold's.
	net.fight_op({"op": "next"})
	await _frames(6)
	ok("Arvo's own turn ended: no nudge", _nudge(mv) == null, _labels(_nudge(mv)) if _nudge(mv) != null else [])
	var sel_was: int = mv._sel
	mv.open_card(mv._token_index("d1"))
	await _frames(3)
	ok("…and its card's breath row drops the d6 line (its own turn only)", not _labels(mv._card_node).any(func(x): return str(x).begins_with("d6: ") or str(x).begins_with("Back · d6")), _labels(mv._card_node))
	mv.open_card(sel_was)
	await _frames(3)
	net.fight_op({"op": "next"})
	await _frames(6)
	net.fight_op({"op": "next"})
	await _frames(6)
	ok("the kobold's and the bandit's turns ended: no pop-up, round 2 on the goblin", _nudge(mv) == null and int(net.fight.round) == 2 and str(net.fight.cur) == "g1", [_nudge(mv), net.fight.round, net.fight.cur])
	# A save on its card: Succeed instead with Legendary Resistance.
	mv._sel = mv._token_index("d1")
	mv.card_for = "d1"
	var cs: Dictionary = load("res://ui/dm_card.gd")._state(mv, dk)
	cs["checks"] = true
	mv._show_token_bar()
	await _frames(4)
	var dex: Control = null
	for l in mv._card_node.find_children("*", "Label", true, false):
		if l.text.begins_with("DEX save "):
			dex = l
	while dex != null and not (dex is PanelContainer):
		dex = dex.get_parent()
	if dex != null:
		_tap(dex)
	await _frames(4)
	var lrc := _panel_of(mv._card_node, "Succeed instead · Legendary Resistance (4 left)")
	ok("a DEX save on its card offers Legendary Resistance (4 left)", lrc != null, _labels(mv._card_node))
	if lrc != null:
		_tap(lrc)
	await _frames(4)
	labs = _labels(mv._card_node)
	ok("Succeed instead: one used (3 of 4 left today), said on the card, New day to give them back", int(dk.get("lr", 0)) == 1 and "Legendary Resistance: 3 of 4 left today" in labs
		and labs.any(func(x): return x.begins_with("Arvo uses Legendary Resistance: succeeds instead")) and "New day" in labs, labs)
	# A player's spell it fails the save against (DC 40): the DM's card offers Legendary Resistance too.
	var HitCard = load("res://ui/hit_card.gd")
	HitCard.player_attack(self, mv.t, {"to_id": "d1", "save": true, "save_ab": "DEX", "dc": 40, "dmg": 30, "type": "cold", "attack": "Ice Storm", "who": "Eri", "dev": "dev-eri"}, net)
	await _frames(4)
	var cards: Node = root.get_node_or_null("HitCards")
	var lr_opt := _panel_of(cards, "Legendary Resistance (3 left): 15")
	ok("a player's Ice Storm, its save failed: Legendary Resistance (3 left) is one of the DM's choices", lr_opt != null, _labels(cards) if cards != null else [])
	if lr_opt != null:
		_tap(lr_opt)
	await _frames(4)
	ok("picked: it succeeds instead, half damage, one more used", int(dk.get("lr", 0)) == 2 and "Arvo succeeds instead" in _labels(cards), [dk.get("lr"), _labels(cards) if cards != null else []])
	var fail_opt := _panel_of(cards, "It fails the save: 30")
	if fail_opt != null:
		_tap(fail_opt)
	await _frames(4)
	ok("the DM changes the call back to a fail: that one's given back", int(dk.get("lr", 0)) == 1, dk.get("lr"))
	if cards != null:
		cards.queue_free()
	mv._show_token_bar()
	await _frames(4)
	var nday := _panel_of(mv._card_node, "New day")
	if nday != null:
		_tap(nday)
	await _frames(4)
	ok("New day: all 4 back", int(dk.get("lr", 0)) == 0 and "Legendary Resistance: 4 of 4 left today" in _labels(mv._card_node), _labels(mv._card_node))
	net.fight_op({"op": "end"})
	await _frames(4)

func _charge(net, mv: Control) -> void:
	var DmCard = load("res://ui/dm_card.gd")
	for x in mv._tokens():
		if str(x.get("id", "")) == "b1":
			x.c = 5
			x.r = 3
	mv._tokens().append({"name": "Tusker", "art": "boar", "ed": "2024", "c": 0, "r": 3, "id": "x1", "target": "b1"})
	mv._changed()
	mv._start_fight()
	await _frames(4)
	for pair in [["x1", 25], ["b1", 20], ["g1", 18], ["d1", 15], ["k1", 5]]:
		net.fight_op({"op": "init", "id": pair[0], "total": pair[1]})
	net.fight_op({"op": "next"})
	await _frames(6)
	var boar: Dictionary = mv._tokens()[mv._token_index("x1")]
	ok("charge: the boar's turn, its trail starts where it stands", str(net.fight.get("cur", "")) == "x1" and mv.monster_turn.get("trail", []) == [Vector2i(0, 3)], [net.fight.get("cur"), mv.monster_turn])
	var st: Dictionary = {}
	for attempt in 3:  # a natural 1 misses: back to the start and again
		mv.open_card(mv._token_index("x1"))
		await _frames(2)
		# Out of reach: Move first (the user's pick B, 2026-12-19; the one Move under who it's attacking
		# since the UI audit #2, 2026-12-20), then Roll where it stands.
		var ml: Node = _atk_node(mv).find_child("MoveLine", true, false)
		var go: Control = ml.find_child("Move", true, false) if ml != null else null
		if go != null:
			_tap(go)
		await create_timer(1.4).timeout  # it walks up, a step at a time
		await _frames(4)
		var gore := _chip_in_row(_atk_node(mv), "Gore", "Roll")
		if gore != null:
			_tap(gore)
		await _frames(4)
		st = DmCard._state(mv, boar)
		if not st.get("send", {}).get("miss", false):
			break
		boar.c = 0
		mv.monster_turn.moved = 0  # its feet back too, or the next try stands still (a natural 1 failed the check, 2027-01-02)
		mv.monster_turn["extra"] = 0
		mv.trail_reset(boar)
	var c: Dictionary = st.get("charge", {})
	var send: Dictionary = st.get("send", {})
	var labs := _labels(_atk_node(mv))
	ok("Roll on Gore: it walked 20 ft straight up to the bandit and charged by itself, Prone with it",
		int(boar.c) == 4 and c.get("on", false) == true and str(c.get("auto", "")) == "moved 20 ft straight" and str(send.get("cond", "")) == "Prone"
		and "It charged: moved 20 ft straight  ×" in labs and "Bandit is Prone" in labs and labs.any(func(x): return x.begins_with("Charge: 1d6") or (send.get("crit", false) and x.begins_with("Charge: 2d6"))), [boar.c, c, send, labs])  # a natural 20 doubles it
	var with_charge := int(send.get("dmg", 0))
	var chip := _panel_of(_atk_node(mv), "It charged: moved 20 ft straight  ×")
	if chip != null:
		_tap(chip)
	await _frames(4)
	labs = _labels(_atk_node(mv))
	ok("× takes the charge off: its damage and Prone gone, \"+ Charged\" to put it back", int(send.get("dmg", 0)) == with_charge - int(c.get("delta", 0)) and not send.has("cond")
		and "+ Charged: 1d6 piercing, Prone" in labs and not ("Bandit is Prone" in labs), [send, labs])
	# A second Gore with no move since the first: no charge by itself, only the chip.
	for attempt in 3:
		var again := _chip_in_row(_atk_node(mv), "Gore", "Roll")
		if again != null:
			_tap(again)
		await create_timer(0.3).timeout
		await _frames(2)
		st = DmCard._state(mv, boar)
		if not st.get("send", {}).get("miss", false):
			break
	c = st.get("charge", {})
	labs = _labels(_atk_node(mv))
	ok("a second Gore without moving: not a charge, \"+ Charged\" offered", c.get("on", true) == false and str(c.get("auto", "x")) == "" and "+ Charged: 1d6 piercing, Prone" in labs, [c, labs])
	var plus := _panel_of(_atk_node(mv), "+ Charged: 1d6 piercing, Prone")
	var before := int(st.get("send", {}).get("dmg", 0))
	if plus != null:
		_tap(plus)
	await _frames(4)
	ok("+ Charged puts it on: more damage, Prone", c.get("on", false) == true and int(st.get("send", {}).get("dmg", 0)) > before and str(st.get("send", {}).get("cond", "")) == "Prone"
		and "Charged  ×" in _labels(_atk_node(mv)), [c, st.get("send")])
	# I rolled (the DM's own dice): a box for the charge's die too; + Charged uses what was typed.
	var typed := _chip_in_row(_atk_node(mv), "Gore", "I rolled")
	if typed != null:
		_tap(typed)
	await create_timer(0.3).timeout
	await _frames(2)
	var boxes := {}
	for e in _atk_node(mv).find_children("*", "LineEdit", true, false):
		boxes[e.name if str(e.name) == "ChargeDie" else e.placeholder_text] = e
	ok("I rolled on Gore: a box for the charge's 1d6", boxes.has("ChargeDie") and "1d6 if it charged" in _labels(_atk_node(mv)), [boxes.keys(), _labels(_atk_node(mv))])
	if boxes.has("ChargeDie") and boxes.has("d20"):
		boxes.d20.text = "15"
		for k in boxes:
			if k != "d20" and k != "ChargeDie":
				boxes[k].text = "4"
		boxes.ChargeDie.text = "5"
		var done := _panel_of(_atk_node(mv), "Done ›")
		if done != null:
			_tap(done)
	await _frames(4)
	st = DmCard._state(mv, boar)
	before = int(st.get("send", {}).get("dmg", 0))
	plus = _panel_of(_atk_node(mv), "+ Charged: 1d6 piercing, Prone")
	if plus != null:
		_tap(plus)
	await _frames(4)
	c = st.get("charge", {})
	ok("…+ Charged adds the 5 typed (\"your dice\"), not a roll of its own", c.get("on", false) == true and int(c.get("delta", 0)) == 5 and int(st.get("send", {}).get("dmg", 0)) == before + 5
		and _labels(_atk_node(mv)).any(func(x): return x.begins_with("Charge: 1d6 (5, your dice) = 5 piercing")), [c, st.get("send"), _labels(_atk_node(mv))])
	net.fight_op({"op": "end"})
	await _frames(4)

# The Dock menu's card just under `chip`: its top a few units below the chip's bottom, its right edge
# on the chip's (or a little right of it, kept clear of the DM's rail), on the map, and on top there:
# the window's pointer over its first row finds the row, not the turn order under it. [good, seen]
func _menu_at_chip(mv, chip: Control) -> Array:
	var pop: Control = mv._pop_node
	if chip == null or not is_instance_valid(pop) or not pop.is_inside_tree() or pop.find_child("DockMenuCard", true, false) == null:
		return [false, ["no menu", chip]]
	var cr: Rect2 = pop.get_child(0).get_global_rect()
	var ch: Rect2 = chip.get_global_rect()
	var mr: Rect2 = mv.get_global_rect()
	var row: Control = pop.find_child("DockLeft", true, false)
	var hover := InputEventMouseMotion.new()
	hover.position = row.get_global_rect().get_center()
	hover.global_position = hover.position
	root.push_input(hover, true)
	var top: Control = root.gui_get_hovered_control()
	var good: bool = cr.position.y >= ch.end.y - 1 and cr.position.y <= ch.end.y + 12 \
		and cr.position.x <= ch.position.x and cr.end.x >= ch.end.x - 1 and cr.end.x <= ch.end.x + 30 \
		and mr.encloses(cr) and cr.position.x >= mr.position.x + mv._left_x() - 1 \
		and top != null and (top == row or row.is_ancestor_of(top))
	return [good, {"menu": cr, "chip": ch, "map": mr, "left_x": mv._left_x(), "on_top": top}]

# The popped-out turn order where it starts, never dragged: inside the map, clear of the DM's rail;
# at the top, beside the column on the map's side, off the column and the card. narrow: a window too
# narrow for both, pushed as far toward the map as the window lets it, over less than all the column,
# and under the card's strip (its title and Dock ▾ in reach).
func _float_clear(mv, tu, narrow := false) -> Array:
	if not is_instance_valid(tu._tracker) or str(tu._dock.get("mode", "")) != "float":
		return [false, ["not floating", tu._dock]]
	var tr: Rect2 = tu._tracker.get_global_rect()
	var mr: Rect2 = mv.get_global_rect()
	var g: Vector2 = mv.global_position
	var top: float = g.y + mv._dock_top()
	var col: Rect2 = mv.column_rect()
	col.position += g
	var rail: Rect2 = mv.rail_rect()
	rail.position += g
	var card: Rect2 = mv._card_node.get_global_rect() if mv.card_shown() else Rect2()
	var strip: Control = mv._card_node.find_child("DockMenu", true, false) if mv.card_shown() else null
	while strip != null and not (strip is PanelContainer and is_equal_approx(strip.custom_minimum_size.y, DmDock.STRIP_H)):
		strip = strip.get_parent() as Control
	var sr: Rect2 = strip.get_global_rect() if strip != null else Rect2()
	var left := DmDock.side() == "left"
	var good: bool = col.size.x > 0 and card.size.x > 0 and rail.size.x > 0 and mr.encloses(tr) and not tr.intersects(rail) \
		and Rect2(Vector2.ZERO, Vector2(root.size)).encloses(tr)
	if narrow:
		var fits: bool = mv.size.x >= mv._left_x() + DmDock.W * 2 + 16
		good = good and not fits and tr.intersection(col).size.x < col.size.x - 1 \
			and (absf(tr.end.x - (mr.end.x - 8)) < 2 if left else absf(tr.position.x - (g.x + mv._left_x())) < 2) \
			and sr.size.y > 0 and not tr.intersects(sr) and tr.position.y >= sr.end.y and tr.position.y < top + 60
	else:
		good = good and not tr.intersects(col) and not tr.intersects(card) and absf(tr.position.y - top) < 2 \
			and (tr.position.x >= col.end.x and tr.position.x <= col.end.x + 20 if left else tr.end.x <= col.position.x and tr.end.x >= col.position.x - 20)
	return [good, {"side": DmDock.side(), "turn": tr, "column": col, "card": card, "card_strip": sr, "rail": rail, "map": mr, "top": top}]

# The map's note (with its Undo) where it is now: inside the map, off the rail and the column, and
# off each of `over` (global rects: a popped-out turn order or card), its Undo too.
func _note_clear_of(mv, over: Array) -> Array:
	var n: Control = mv._note_node
	if not is_instance_valid(n) or n.is_queued_for_deletion():
		return [false, "no note"]
	var nr: Rect2 = n.get_global_rect()
	var u: Control = n.find_child("NoteUndo", true, false)
	var ur: Rect2 = u.get_global_rect() if u != null else Rect2()
	var col: Rect2 = mv.column_rect()
	col.position += mv.global_position
	var rail: Rect2 = mv.rail_rect()
	rail.position += mv.global_position
	var good: bool = u != null and mv.get_global_rect().encloses(nr) and nr.encloses(ur) and not nr.intersects(col) and not nr.intersects(rail) \
		and over.all(func(r: Rect2): return r.size.x > 0 and not nr.intersects(r) and not ur.intersects(r))
	return [good, {"note": nr, "undo": ur, "over": over, "column": col, "rail": rail}]

# The row's Card chip lit (its card open).
func _chip_lit(tu, id: String) -> bool:
	var c: Control = tu._tracker.find_child("CardChip_" + id, true, false) if is_instance_valid(tu._tracker) else null
	return c != null and c.tooltip_text == "Close the card"
