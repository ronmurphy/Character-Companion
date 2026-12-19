# Renders a monster's turn in the DM's turn order (the user's pick B, 2026-12-19, with their name
# chips for a big table): the DM's laptop screen (1465 × 915), twelve players round a
# scout. Shots, into OUT: tracker-b-12 (its turn: the row open, Mira picked, Attack 1 of 2),
# tracker-b-roll (rolled at Mira, then Holt picked: the Shortsword says Move first, the roll's Send
# stays Mira's), tracker-b-flag (a 3rd attack: the flag), tracker-b-card (Card: the card under the
# list), tracker-b-cardonly (no fight: the card alone in the column). Needs a window (godot-offscreen.sh), and
# a HOME in /tmp:
#   godot-offscreen.sh 2200x1400 env HOME=/tmp/x/home XDG_DATA_HOME=/tmp/x/home/.local/share CC_TABLE_PORTS=-19070 CC_TABLE_CFG=/tmp/x/t.cfg CC_AGENT_FILES=/tmp/x/af godot --path . -s res://tests/render_tracker_b.gd -- OUT
extends SceneTree

const K := preload("res://ui/kit.gd")
const DmHome := preload("res://ui/dm_home.gd")
const DmDock := preload("res://ui/dm_dock.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 1.0  # the laptop window at 1:1 (at 1.5 the window came out 915 px, too short for the column)
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _chip_in_row(root_: Node, row_name: String, chip_text: String) -> Control:
	for l in root_.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == row_name:
			var p: Node = l
			while p != null and not (p is PanelContainer and str(p.name).begins_with("Attack")):
				p = p.get_parent()
			if p == null:
				continue
			for x in p.find_children("*", "Label", true, false):
				if x.is_visible_in_tree() and x.text == chip_text:
					var q: Node = x
					while q != null and not (q is PanelContainer):
						q = q.get_parent()
					return q
	return null

func _shot(out: String, name: String) -> void:
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("wrote ", out.path_join(name + ".png"))

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-render-tracker-b"
	DirAccess.make_dir_recursive_absolute(out)
	var dir := out.path_join("data")
	DirAccess.make_dir_recursive_absolute(dir.path_join("mon"))
	DmDock.PREFS = dir.path_join("app.cfg")
	DmHome.PATH = dir.path_join("dm.json")
	load("res://core/monsters.gd").dir = dir.path_join("mon")
	seed(11)
	var img := Image.create(840, 560, false, Image.FORMAT_RGB8)
	img.fill(Color(0.36, 0.32, 0.27))
	for x in range(0, 840, 40):
		img.fill_rect(Rect2i(x, 0, 1, 560), Color(0.3, 0.27, 0.23))
	for y in range(0, 560, 40):
		img.fill_rect(Rect2i(0, y, 840, 1), Color(0.3, 0.27, 0.23))
	img.save_jpg(dir.path_join("m.jpg"))
	var names := ["Mira", "Odo", "Holt", "Tavi", "Brenna", "Sel", "Garrick", "Lune", "Pip", "Rook", "Wren", "Kael"]
	var spots := [[7, 5], [6, 4], [11, 5], [10, 2], [14, 8], [15, 3], [16, 10], [18, 6], [19, 2], [12, 11], [20, 9], [9, 12]]
	var cols := ["#5aa3a4", "#c8785a", "#5a96f0", "#78b46e", "#aa78d2", "#d2aa5a", "#9696a0", "#6e8cc8", "#dc82a0", "#826e5a", "#64beaa", "#be6464"]
	var toks := [{"name": "Rusk", "art": "scout", "ed": "2014", "c": 6, "r": 5, "id": "s1", "hp": 16, "hp_max": 16}]
	for k in names.size():
		toks.append({"name": names[k], "c": spots[k][0], "r": spots[k][1], "id": "p%d" % k, "owner": "dev-%d" % k, "color": cols[k]})
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": dir.path_join("m.jpg"), "at": "2026-12-19 10:00:00", "grid": {"x": 0, "y": 0, "w": 1.0 / 21, "h": 1.0 / 14, "across": 21, "down": 14}, "tokens": toks}]}))
	f.close()
	root.size = Vector2i(1465, 915)
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.size = Vector2(root.size)
	root.add_child(home)
	var tu: Control = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character({}, "obsidian")
	tu.active = true
	await _frames()
	var net = load("res://core/table_net.gd").get_net(self)
	home._host()
	await _frames()
	net.process_mode = Node.PROCESS_MODE_DISABLED
	# Their sheets (the test character's, tests/test_char.gd), so their AC is known: MISS or HIT.
	var TC = load("res://tests/test_char.gd")
	var sheet: Dictionary = TC.read(TC.file()) if FileAccess.file_exists(TC.file()) else {}
	for k in names.size():
		net.peers[90 + k] = {"tcp": null, "state": "in", "device": "dev-%d" % k, "name": names[k], "char": "", "out": []}
		if not sheet.is_empty():
			net.sheets["dev-%d" % k] = sheet
	var mv: Control = home.mv
	mv._start_fight()
	await _frames()
	net.fight_op({"op": "init", "id": "s1", "total": 18})
	for k in names.size():
		net.fight_op({"op": "init", "id": "p%d" % k, "total": 17 - k})
	net.fight_op({"op": "next"})
	await _frames(12)
	await _shot(out, "tracker-b-12")
	# A roll at Mira, then Holt picked.
	var roll := _chip_in_row(tu._turn_box, "Shortsword", "Roll")
	if roll != null:
		_tap(roll)
	await _frames(8)
	var holt = tu._turn_box.find_child("Target_Holt", true, false)
	if holt != null:
		_tap(holt)
	await _frames(8)
	await _shot(out, "tracker-b-roll")
	var anyway := _chip_in_row(tu._turn_box, "Shortsword", "Roll anyway")
	if anyway != null:
		_tap(anyway)
	await _frames(8)
	var shoot := _chip_in_row(tu._turn_box, "Longbow", "Roll")
	if shoot != null:
		_tap(shoot)
	await _frames(8)
	await _shot(out, "tracker-b-flag")
	# Card on its row: the card under the list, sharing the column (as it is now).
	var cc = tu._tracker.find_child("CardChip", true, false) if is_instance_valid(tu._tracker) else null
	if cc != null:
		_tap(cc)
	await _frames(8)
	await _shot(out, "tracker-b-card")
	# Ammo counted (the table's rules → Ammunition: Count it): the Longbow asks how many, then a shot.
	net.set_house("ammo", "on")
	tu.mark_dirty()
	mv._show_token_bar()
	await _frames(8)
	await _shot(out, "tracker-b-ammo-ask")
	var twenty := _chip_in_row(tu._turn_box, "Longbow", "20")
	if twenty != null:
		_tap(twenty)
	await _frames(8)
	var shot2 := _chip_in_row(tu._turn_box, "Longbow", "Roll")
	if shot2 != null:
		_tap(shot2)
	await _frames(8)
	await _shot(out, "tracker-b-ammo")
	# The switch: THE TABLE'S RULES in the DM's table menu (Ammunition: Count it · Don't count).
	mv._table_menu()
	await _frames(6)
	var am: Node = mv.find_child("AmmoRule", true, false)
	var sc: Node = am
	while sc != null and not (sc is ScrollContainer):
		sc = sc.get_parent()
	if sc != null and am is Control:
		(sc as ScrollContainer).ensure_control_visible(am)
	await _shot(out, "tracker-b-table-rules")
	mv._close_pop()
	# Its card alone in the column (no fight): the whole card, for the layout pictures.
	net.fight_op({"op": "end"})
	await _frames(6)
	mv._sel = mv._token_index("s1")
	mv._show_token_bar()
	await _frames(8)
	await _shot(out, "tracker-b-cardonly")
	net.peers.clear()
	net.stop()
	quit(0)
