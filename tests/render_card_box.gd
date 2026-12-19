# Renders the DM's box of cards in a fight (ui/card_box.gd, the user's pick A, 2026-12-19, of
# mockups/shots/app/card-box-options.jpg), on the DM's laptop screen (1465 × 915): a scout, four bandits
# and their captain round five players. Shots, into OUT: card-box-open (a bandit's turn, the cards
# opened so far as faces down the strip, one for the four bandits with its count), card-box-folded
# (‹: the list and the strip only). Needs a window (godot-offscreen.sh), and a HOME in /tmp:
#   godot-offscreen.sh 2200x1400 env HOME=/tmp/x/home XDG_DATA_HOME=/tmp/x/home/.local/share CC_TABLE_PORTS=-19070 CC_TABLE_CFG=/tmp/x/t.cfg CC_AGENT_FILES=/tmp/x/af godot --path . -s res://tests/render_card_box.gd -- OUT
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
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-render-card-box"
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
	var names := ["Mira", "Odo", "Holt", "Tavi", "Brenna"]
	var spots := [[13, 5], [14, 7], [16, 5], [15, 3], [17, 8]]
	var cols := ["#5aa3a4", "#c8785a", "#5a96f0", "#78b46e", "#aa78d2"]
	var toks := [{"name": "Rusk", "art": "scout", "ed": "2014", "c": 12, "r": 5, "id": "s1", "hp": 16, "hp_max": 16},
		{"name": "Bandit Captain", "art": "bandit-captain", "ed": "2014", "c": 18, "r": 4, "id": "cap", "hp": 65, "hp_max": 65}]
	for k in 4:
		toks.append({"name": "Bandit %d" % (k + 1), "art": "bandit", "ed": "2014", "c": 15 + k, "r": 10, "id": "b%d" % (k + 1), "hp": 11, "hp_max": 11})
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
	var TC = load("res://tests/test_char.gd")
	var sheet: Dictionary = TC.read(TC.file()) if FileAccess.file_exists(TC.file()) else {}
	for k in names.size():
		net.peers[90 + k] = {"tcp": null, "state": "in", "device": "dev-%d" % k, "name": names[k], "char": "", "out": []}
		if not sheet.is_empty():
			net.sheets["dev-%d" % k] = sheet
	var mv: Control = home.mv
	mv._start_fight()
	await _frames()
	# Rusk, Mira, the captain, Holt, then the bandits.
	for p in [["s1", 22], ["p0", 20], ["cap", 18], ["p2", 16], ["b1", 14], ["b2", 13], ["b3", 12], ["b4", 11], ["p1", 9], ["p3", 8], ["p4", 6]]:
		net.fight_op({"op": "init", "id": p[0], "total": p[1]})
	for k in 7:
		net.fight_op({"op": "next"})
		await _frames(6)
	await _frames(12)
	await _shot(out, "card-box-open")
	var fold = mv._strip_node.find_child("BoxFold", true, false) if is_instance_valid(mv._strip_node) else null
	if fold != null:
		_tap(fold)
	await _frames(10)
	await create_timer(0.7).timeout  # the map's glide into the room given back
	await _shot(out, "card-box-folded")
	await create_timer(2.0).timeout
	await _shot(out, "card-box-folded-late")
	net.peers.clear()
	net.stop()
	quit(0)
