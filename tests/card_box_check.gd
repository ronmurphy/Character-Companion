# The DM's box of cards in a fight (ui/card_box.gd, the user's pick A, 2026-12-19, of
# mockups/shots/app/card-box-options.jpg): every card opened this fight keeps a face on a strip down
# the column's outer edge; a face shows its card; ‹ folds the card away and › brings it back; folded,
# the turns don't open it again. One face per kind of monster (the user: "12 bandits and 1 bandit
# leader, in the end that's only 2 cards"): four bandits and their captain make two faces. × takes
# a card out of the box; a token gone, its face goes to another of its kind; the fight's end empties it.
# Its own ports and prefs: CC_TABLE_PORTS=-19210 CC_TABLE_CFG=DIR/t.cfg CC_AGENT_FILES=DIR/agent_files godot --headless --path app -s res://tests/card_box_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const CardBox := preload("res://ui/card_box.gd")
const Monsters := preload("res://core/monsters.gd")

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

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _strip(mv) -> Control:
	return mv._strip_node if is_instance_valid(mv._strip_node) and mv._strip_node.is_inside_tree() else null

# The faces on the strip, by token id, in order.
func _faces(mv) -> Array:
	var s := _strip(mv)
	if s == null:
		return []
	return s.find_children("BoxFace_*", "", true, false).map(func(c): return str(c.name).trim_prefix("BoxFace_"))

func _shown(mv) -> String:
	return str(mv._tokens()[mv._sel].get("id", "")) if mv._sel >= 0 and mv._sel < mv._tokens().size() and mv.card_shown() else ""

func _turn_to(net, id: String) -> void:
	for k in 12:
		if str(net.fight.get("cur", "")) == id:
			return
		net.fight_op({"op": "next"})
		await _frames(6)

func _run() -> void:
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		print("FAIL set CC_TABLE_PORTS and CC_AGENT_FILES, so this check meets no real table and keeps out of the app's own chats")
		quit(1)
		return
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-card-box"
	DirAccess.make_dir_recursive_absolute(dir)
	DmDock.PREFS = dir.path_join("app.cfg")
	DmHome.PATH = dir.path_join("dm.json")
	Monsters.dir = dir.path_join("mon")
	DirAccess.make_dir_recursive_absolute(dir.path_join("mon"))
	var img := Image.create(240, 160, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	img.save_jpg(dir.path_join("m.jpg"))
	var toks := []
	for k in 4:
		toks.append({"name": "Bandit %d" % (k + 1), "art": "bandit", "ed": "2014", "c": 2 + k, "r": 2, "id": "b%d" % (k + 1), "hp": 11, "hp_max": 11})
	toks.append({"name": "Bandit Captain", "art": "bandit-captain", "ed": "2014", "c": 3, "r": 5, "id": "cap", "hp": 65, "hp_max": 65})
	toks.append({"name": "Holt", "c": 9, "r": 3, "id": "ho", "owner": "dev-ho", "color": "#5a96f0"})
	toks.append({"name": "Mira", "c": 10, "r": 5, "id": "mi", "owner": "dev-mi", "color": "#5aa3a4"})
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": dir.path_join("m.jpg"), "at": "2026-12-19 10:00:00", "grid": {"across": 14, "down": 8}, "tokens": toks}]}))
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
	net.process_mode = Node.PROCESS_MODE_DISABLED  # no real phones to poll (as move_check)
	for k in 2:
		net.peers[90 + k] = {"tcp": null, "state": "in", "device": ["dev-ho", "dev-mi"][k], "name": ["Holt", "Mira"][k], "char": "", "out": []}

	ok("one kind per stat block: the four bandits one, the captain another, each player their own",
		CardBox.kind(toks[0]) == CardBox.kind(toks[3]) and CardBox.kind(toks[0]) != CardBox.kind(toks[4]) and CardBox.kind(toks[5]) != CardBox.kind(toks[6]),
		toks.map(func(x): return CardBox.kind(x)))
	# Outside a fight: a card in the column as before, no strip.
	mv._sel = mv._token_index("b1")
	mv._show_token_bar()
	await _frames(4)
	ok("outside a fight: the card, no strip of faces", mv.card_shown() and _strip(mv) == null, [mv.card_shown(), _strip(mv)])
	mv._sel = -1
	mv._show_token_bar()

	mv._start_fight()
	await _frames()
	# Turn order: Bandit 1, Holt, Bandit 2, the captain, Mira, Bandit 3, Bandit 4.
	for p in [["b1", 20], ["ho", 18], ["b2", 16], ["cap", 14], ["mi", 12], ["b3", 10], ["b4", 8]]:
		net.fight_op({"op": "init", "id": p[0], "total": p[1]})
	net.fight_op({"op": "next"})  # Begin: Bandit 1
	await _frames(10)
	ok("Bandit 1's turn: its card, and a strip with its face, ringed (shown)", _shown(mv) == "b1" and _faces(mv) == ["b1"], [_shown(mv), _faces(mv)])
	var col: Rect2 = mv.column_rect()
	var sr: Rect2 = _strip(mv).get_global_rect() if _strip(mv) != null else Rect2()
	var cr: Rect2 = mv._card_node.get_global_rect()
	var tr: Rect2 = tu._tracker.get_global_rect() if is_instance_valid(tu._tracker) else Rect2()
	ok("the strip on the column's outer edge (docked left: list, card, then the strip), from the top",
		absf(sr.end.x - col.end.x) < 2 and sr.position.x >= cr.end.x and cr.position.x >= tr.end.x and absf(sr.position.y - col.position.y) < 2 and sr.size.y < col.size.y,
		[sr, cr, tr, col])

	await _turn_to(net, "ho")
	ok("Holt's turn: his card; his face next", _shown(mv) == "ho" and _faces(mv) == ["b1", "ho"], [_shown(mv), _faces(mv)])
	await _turn_to(net, "b2")
	ok("Bandit 2's turn: still one bandit face (one card for the four), now Bandit 2's, where Bandit 1's was",
		_shown(mv) == "b2" and _faces(mv) == ["b2", "ho"], [_shown(mv), _faces(mv)])
	ok("…and it counts the four", CardBox.count(mv, CardBox.kind(mv._tokens()[mv._token_index("b2")])) == 4)
	await _turn_to(net, "cap")
	ok("the captain's turn: a face of its own (another kind)", _shown(mv) == "cap" and _faces(mv) == ["b2", "ho", "cap"], [_shown(mv), _faces(mv)])

	# A face shows its card.
	var face = _strip(mv).find_child("BoxFace_ho", true, false) if _strip(mv) != null else null
	if face != null:
		_tap(face)
	await _frames(4)
	ok("a tap on Holt's face: his card", _shown(mv) == "ho", _shown(mv))

	# Fold: the card goes, the list and the strip stay; the map gets the card's room back.
	var wide: float = mv.column_rect().size.x
	var fold = _strip(mv).find_child("BoxFold", true, false) if _strip(mv) != null else null
	if fold != null:
		_tap(fold)
	await _frames(6)
	ok("‹ folds the card away; the faces stay", _shown(mv) == "" and _faces(mv) == ["b2", "ho", "cap"] and CardBox.folded(mv), [_shown(mv), _faces(mv)])
	ok("folded: the column is the list and the strip only", absf(mv.column_rect().size.x - (DmDock.W + CardBox.W + CardBox.GAP)) < 1 and wide > mv.column_rect().size.x + DmDock.W,
		[mv.column_rect(), wide])
	ok("…the turn order still at the column's edge", is_instance_valid(tu._tracker) and absf(tu._tracker.get_global_rect().position.x - mv.column_rect().position.x) < 2,
		[tu._tracker.get_global_rect() if is_instance_valid(tu._tracker) else null, mv.column_rect()])
	# Folded, the turns go on without opening it: the face follows.
	await _turn_to(net, "mi")
	await _turn_to(net, "b3")
	ok("folded: Mira's and Bandit 3's turns don't open it; Mira gets a face, the bandit face is Bandit 3's",
		_shown(mv) == "" and _faces(mv) == ["b3", "ho", "cap", "mi"], [_shown(mv), _faces(mv)])
	fold = _strip(mv).find_child("BoxFold", true, false) if _strip(mv) != null else null
	ok("…and the arrow says it brings them back", fold != null and fold.tooltip_text == "Show the cards again", fold.tooltip_text if fold != null else null)
	# A note over the map (the first-time hint, an Undo, a face's name) moves aside when the column
	# widens under it (the render, 2026-12-19: the hint was left under the card).
	mv.map_note("A note over the map", Callable(), 30.0)
	await _frames(2)
	var note_was: Rect2 = mv._note_node.get_global_rect()
	_tap(fold)
	await _frames(6)
	var note_now: Rect2 = mv._note_node.get_global_rect() if is_instance_valid(mv._note_node) else Rect2()
	ok("a note placed beside the folded box moves clear of it when the card opens", note_was.position.x >= mv.global_position.x + DmDock.W + CardBox.W
		and note_now.position.x >= mv.global_position.x + mv.column_rect().end.x - 1, [note_was, note_now, mv.column_rect()])
	ok("› brings back the card whose turn came last (Bandit 3)", _shown(mv) == "b3" and not CardBox.folded(mv), _shown(mv))

	# A token taken off the map (not on its turn, which would move the turn on): its kind's face goes
	# to another of its kind.
	mv._sel = mv._token_index("b1")
	mv._show_token_bar()
	await _frames(4)
	ok("Bandit 1's card opened: the bandit face is Bandit 1's", _faces(mv) == ["b1", "ho", "cap", "mi"], _faces(mv))
	mv.remove_token(mv._token_index("b1"))
	await _frames(4)
	ok("Bandit 1 removed: the bandit face is another bandit's, in its place", str(net.fight.get("cur", "")) == "b3" and _faces(mv).size() == 4
		and _faces(mv)[0] in ["b2", "b3", "b4"] and _faces(mv).slice(1) == ["ho", "cap", "mi"], [net.fight.get("cur"), _faces(mv)])

	# × on a card: out of the box.
	mv._sel = mv._token_index("cap")
	mv._show_token_bar()
	await _frames(4)
	var x_chip: Control = null
	for l in mv._card_node.find_children("*", "Label", true, false):
		if l.text == "×":
			var p: Node = l
			while p != null and not (p is PanelContainer):
				p = p.get_parent()
			x_chip = p
			break
	if x_chip != null:
		_tap(x_chip)
	await _frames(4)
	ok("× on the captain's card: closed, and its face left the strip", _shown(mv) == "" and not ("cap" in _faces(mv)) and _faces(mv).size() == 3, [_shown(mv), _faces(mv)])

	# The fight ends: the box empties, the strip goes.
	net.fight_op({"op": "end"})
	await _frames(8)
	ok("the fight's end: no strip, the box emptied", _strip(mv) == null and mv.card_box.is_empty(), [_strip(mv), mv.card_box])
	ok("…the column gone (nothing docked)", mv.column_rect().size.x == 0, mv.column_rect())

	net.peers.clear()  # the made-up phones have no connection to close
	net.stop()
	print("card box: %d failed" % fails)
	quit(1 if fails else 0)
