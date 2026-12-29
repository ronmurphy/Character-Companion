# The table display (core/table_display.gd, ui/display_page.gd, Pi2w/display.py): a small screen the DM sends to.
#   unit: the letters, a token's picture, what it shows (a fight, the clock, a message and its time), what the
#     players can't see, the moments, the DM's drawer
#   link DIR: a pretend Pico (tests/pico_board.py runs Pi2w/display.py itself): found on the network, what it
#     draws, the pictures whole, a tap for the last message, gone and back
#   CC_TABLE_PORTS=… CC_TABLE_CFG=… CC_TABLE_ID=aaaa godot --headless --path . -s res://tests/display_check.gd -- unit DIR
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Display := preload("res://core/table_display.gd")
const Page := preload("res://ui/display_page.gd")
const Themes := preload("res://ui/themes.gd")

var _fails := 0
var net: Node
var d: Node

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got).left(600)))
	if not good:
		_fails += 1

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return l.text) if n != null else []

func _tap(c: Control) -> void:
	if c == null:
		ok("a button to tap", false)
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	load("res://ui/dm_dock.gd").PREFS = a[1].path_join("app.cfg")
	_table(a[1])
	if a[0] == "unit":
		await _unit()
	else:
		await _link(a[1])
	print("%s: %d failed" % ["All passed" if _fails == 0 else "Some failed", _fails])
	quit(1 if _fails else 0)

# The DM hosts: Eri and Holt, a bandit in the open, one hidden by hand, one dead.
func _table(dir: String) -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.save_png(dir.path_join("m.png"))
	var toks := [{"id": "p1", "name": "Eri", "owner": "dev-eri", "color": "#c86ed2", "c": 2, "r": 2}, {"id": "p2", "name": "Holt", "owner": "dev-holt", "color": "#5a96f0", "c": 3, "r": 2},
		{"id": "g1", "name": "Bandit Captain", "art": "bandit-captain", "color": "#c83c3c", "c": 5, "r": 5, "hp": 52, "hp_max": 52}, {"id": "g2", "name": "Vampire", "art": "vampire", "hide": true, "c": 6, "r": 5, "hp": 90, "hp_max": 90},
		{"id": "g3", "name": "Bandit", "art": "bandit", "c": 7, "r": 5, "hp": 0, "hp_max": 11}]
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": dir.path_join("m.png"), "table": true, "name": "The crypt", "grid": {"across": 8, "down": 8}, "tokens": toks}]}
	net.role = "host"
	net.table_name = "Zoë’s table"
	net.shared_file = load("res://core/map_photo.gd").map_file(net.ch.maps[0])
	net.peers = {1: {"state": "in", "char": "Eri", "name": "Phone", "device": "dev-eri", "tcp": null, "out": []}, 2: {"state": "in", "char": "Holt", "name": "Phone", "device": "dev-holt", "tcp": null, "out": []}}
	var pic := Image.create(80, 120, false, Image.FORMAT_RGB8)
	pic.fill(Color(0, 0.5, 0))
	net.pics = {"dev-eri": Marshalls.raw_to_base64(pic.save_jpg_to_buffer(0.9))}
	d = Display.get_it(net)
	d.process_mode = Node.PROCESS_MODE_ALWAYS

func _fight(cur: String) -> void:
	net.fight = {"on": true, "id": "f1", "round": 3, "cur": cur, "list": [{"id": "g1", "name": "Bandit Captain", "art": "bandit-captain", "color": "#c83c3c", "init": 19}, {"id": "p1", "name": "Eri", "dev": "dev-eri", "color": "#c86ed2", "init": 15},
		{"id": "g3", "name": "Bandit", "art": "bandit", "init": 14}, {"id": "g2", "name": "Vampire", "art": "vampire", "init": 12}, {"id": "p2", "name": "Holt", "dev": "dev-holt", "color": "#5a96f0", "init": 8}]}
	net.fight_changed.emit()

func _names(list: Array) -> Array:
	return list.map(func(w): return w.name)

func _hit(id: String, more: Dictionary) -> void:
	net.log_put({"id": id, "k": "hit", "at": Time.get_unix_time_from_system()}.merged(more, true))

func _unit() -> void:
	ok("the letters a small font has", Display.plain("Zoë’s “Æther” — 5 × ok…🎲") == "Zoe's \"Aether\" - 5 x ok...", Display.plain("Zoë’s “Æther” — 5 × ok…🎲"))
	var red := Image.create(100, 60, false, Image.FORMAT_RGBA8)
	red.fill(Color.RED)
	var px: PackedByteArray = Display.pic_bytes(red, 26)
	ok("a token's picture: two bytes a dot, red in the middle, nothing in the corner", px.size() == 26 * 26 * 2 and px[(13 * 26 + 13) * 2] == 0xF8 and px[(13 * 26 + 13) * 2 + 1] == 0 and px[0] == 0xF8 and px[1] == 0x1F, px.slice(0, 4))
	var mag := Image.create(26, 26, false, Image.FORMAT_RGBA8)
	mag.fill(Color(1, 0, 1))
	px = Display.pic_bytes(mag, 26)
	ok("a picture's own dot is never the see-through one", px[(13 * 26 + 13) * 2 + 1] != 0x1F)

	# What it shows.
	var f: Dictionary = d.frame()
	ok("the map's name is the DM's alone", not JSON.stringify(f).contains("crypt"), f)
	ok("no fight: the clock, the table and who plays", f.show == "clock" and f.title == "Zoe's table" and _names(f.who) == ["Eri", "Holt"] and f.who[0].color == "#c86ed2", f)
	_fight("g1")
	f = d.frame()
	ok("a fight: whose turn, who's next; the dead one is skipped, the hidden one a ?", f.show == "turns" and f.round == 3 and f.now.name == "Bandit Captain" and _names(f.next) == ["Eri", "?", "Holt"], f)
	ok("…and nothing says who the hidden one is", not JSON.stringify(f).to_lower().contains("vampire"), f)
	_fight("g2")
	f = d.frame()
	ok("its own turn: a ? too, with no picture", f.now.name == "?" and not f.now.has("art"), f.now)
	# A lit room behind a wall: the captain (5, 5) is in it, Eri and Holt (row 2) are not.
	var rec: Dictionary = net.host_rec()
	var Walls = load("res://core/walls.gd")
	rec["light"] = "dark"
	rec["lights"] = [{"at": [5.5, 5.5], "k": "torch"}]
	_fight("g1")
	ok("a torch on it, nothing between: they see the captain", d.frame().now.name == "Bandit Captain", d.frame().now)
	rec["walls"] = [Walls.make(Vector2(0, 4), Vector2(8, 4))]
	ok("behind a wall, in a lit room: a ?", d.frame().now.name == "?" and not d.frame().now.has("art"), d.frame().now)
	net.table_token("p2")["r"] = 5
	ok("…till one of them stands inside", d.frame().now.name == "Bandit Captain", d.frame().now)
	net.table_token("p2")["r"] = 2
	for k in ["light", "lights", "walls"]:
		rec.erase(k)
	_fight("g1")
	net.fight["cur"] = ""
	ok("between the rounds: the clock", d.frame().show == "clock")
	_fight("p1")
	d.show_message("  Pizza’s here!  ")
	f = d.frame()
	ok("a message is over the turns", f.show == "message" and f.text == "Pizza's here!" and d.mode() == "message", f)
	d.message.until = Time.get_ticks_msec() - 1
	ok("…its time over: the turns again", d.frame().show == "turns" and d.mode() == "turns")
	d.set_minutes(0)
	d.show_message("Stay")
	ok("till I change it", int(d.message.until) == 0 and d.frame().show == "message")
	d.show_base("clock")
	ok("The clock, in a fight too; the message is gone", d.frame().show == "clock" and d.mode() == "clock")
	d.show_message("   ")
	ok("no words: nothing", d.mode() == "clock")
	d.show_base("turns")
	d.set_minutes(1)

	# The moments.
	d.on = true
	d._moments.clear()
	# As the hit card writes it (ui/hit_card.gd _dm_log): by_dev, "Scimitar (Eri)", the rolls through clean_rolls.
	var Log = load("res://ui/combat_log.gd")
	var twenty := {"from": "Scimitar (Eri)", "by_dev": "dev-eri", "dev": "", "monster": true, "to": "Bandit Captain", "rolls": Log.clean_rolls([Log.roll("to hit", "To hit: d20 (20) + 5 = 25  natural 20!").merged({"d": 20})])}
	_hit("h1", twenty)
	f = d.frame()
	ok("a player's natural 20 to hit", f.show == "moment" and f.what == "nat20" and f.who.name == "Eri", f)
	_hit("h1", {"taken": 9})
	ok("…once, though its line changes", d._moments.size() == 1)
	d._moments.clear()
	_hit("c1", {"k": "roll", "who": "Eri", "dev": "dev-eri", "rolls": [{"t": "Stealth d20 (20) + 7 = 27, natural 20!", "d": 20}]})
	ok("…a check's too", d._moments.size() == 1 and d._moments[0].who.name == "Eri", d._moments)
	d._moments.clear()
	ok("a name that isn't at the table now: the line's", load("res://core/naturals.gd").name_of(net, "dev-gone", "Fire Bolt (Mira)") == "Mira")
	_hit("h2", twenty.merged({"dev": net.my_id(), "by_dev": net.my_id(), "from": "Vampire"}, true))
	_hit("h3", twenty.merged({"dm_only": true}, true))
	_hit("h4", {"from": "Eri", "dev": "dev-eri", "rolls": [{"t": "to hit d20 (19) + 5 = 24", "d": 19}, {"t": "CON save d20 (20) = 20", "dm": true, "d": 20}]})
	ok("not the DM's dice, nor what's the DM's alone", d._moments.is_empty(), d._moments)
	_hit("h5", {"from": "Bandit Captain", "to": "Holt", "to_dev": "dev-holt", "taken": 5})
	ok("a hit isn't a fall", d._moments.is_empty())
	_hit("h5", {"down": true})
	ok("a player goes down (the hit's line says so later)", d._moments.size() == 1 and d._moments[0].what == "down" and d._moments[0].who.name == "Holt", d._moments)
	_hit("h5b", {"from": "Bandit", "to": "Holt", "to_dev": "dev-holt", "taken": 3, "down": true})
	ok("hit again while down: not a second fall", d._moments.size() == 1, d._moments)
	net.sheets["dev-holt"] = {"hitPoints": {"current": 4, "max": 20}}
	d._fell["dev-holt"] = Time.get_ticks_msec() - 5000
	d._got_up()
	ok("…back up: the next fall is a new one", d._fell.is_empty())
	net.sheets.erase("dev-holt")
	d._moments[0].until = Time.get_ticks_msec() - 1
	ok("…for a moment, then the turns", d.frame().show == "turns")
	Display.set_by_itself("nat20", false)
	_hit("h6", twenty)
	ok("switched off: no 20", d._moments.is_empty())
	Display.set_by_itself("nat20", true)
	net.log_put({"id": "old", "k": "hit", "at": Time.get_unix_time_from_system() - 9000}.merged(twenty))
	d.turn_off()

	# A d20 the DM puts on it (the user's pick C, 2026-12-26).
	d._moments.clear()
	d.on = true
	d.show_base("turns")
	d.state = "on"
	d._hello = {"hello": "display"}
	d.ask_roll()
	ok("a display with an older program: no die", not d.can_roll() and d.roll.is_empty() and d.frame().show == "turns")
	d._hello = {"hello": "display", "d20": 1}
	d.show_message("Stay")
	d.ask_roll()
	f = d.frame()
	var id := str(f.get("id", ""))
	ok("the die, over the message, for a tap", f.show == "roll" and f.n == 0 and id != "" and d.mode() == "roll", f)
	d.ask_roll()
	ok("pressed again while it waits: the same die", d.frame().id == id, d.frame())
	for wrong in [{"rolled": 25, "id": id}, {"rolled": 0, "id": id}, {"rolled": "20", "id": id}, {"rolled": [7], "id": id}, {"rolled": 7, "id": "other"}, {"rolled": 7}]:
		d._came(JSON.parse_string(JSON.stringify(wrong)), 0)
	ok("no number a d20 hasn't got, and none for another die", d.frame().n == 0 and d.last_roll.is_empty(), d.frame())
	var lines: int = net.combat_log.size()
	net.alert = {}
	d._moment("down", {"name": "Holt", "color": "#5a96f0", "letter": "H"})  # one that comes while it tumbles
	d._came({"rolled": 17.0, "id": id}, 0)
	f = d.frame()
	ok("tapped: the number, on it and in the panel", f.show == "roll" and f.n == 17 and d.last_roll.n == 17, [f, d.last_roll])
	var said: Dictionary = net.combat_log.back()
	ok("…in the DM's History alone, and over the DM's map", net.combat_log.size() == lines + 1 and str(said.text).contains("17") and said.dm_only == true and not load("res://ui/combat_log.gd").shown(said, false) and str(net.alert.get("text", "")).contains("17"), [said, net.alert])
	d._came({"rolled": 3.0, "id": id}, 0)
	ok("one roll a die: the first number stays", d.frame().n == 17 and d.last_roll.n == 17 and net.combat_log.size() == lines + 1)
	_hit("h9", twenty)
	ok("a moment meanwhile waits for the number to go", d.frame().show == "roll" and d._moments.size() == 2 and int(d._moments[1].until) >= int(d.roll.until) + Display.MOMENT_MS, d._moments)
	ok("…and the one from while it tumbled has its time after the number, before the other", int(d._moments[0].until) == int(d.roll.until) + Display.MOMENT_MS and int(d._moments[1].until) == int(d._moments[0].until) + Display.MOMENT_MS, [d._moments, d.roll])
	d.roll.until = Time.get_ticks_msec() - 1
	ok("…then it comes", d.frame().show == "moment" and d.frame().who.name == "Holt" and d.roll.is_empty(), d.frame())
	d._moments.clear()
	ok("…and what it showed before", d.frame().show == "message", d.frame())
	net.alert = {"kind": "rest_ask", "text": "Holt rested", "n": 99, "until": 0}
	d.ask_roll()
	ok("the next one is another die", d.frame().id != id, d.frame())
	d._came({"rolled": 1.0, "id": d.roll.id}, 0)
	ok("a question to the DM stays up: the roll's words don't cover it", net.alert.kind == "rest_ask", net.alert)
	d._look()
	ok("…nor later, while it's there", net.alert.kind == "rest_ask", net.alert)
	net.alert = {}
	d._look()
	ok("…and once it's gone, the roll's words come", net.alert.get("kind", "") == "display" and str(net.alert.text).contains("natural 1"), net.alert)
	net.alert = {}
	d._look()
	ok("…once", net.alert.is_empty(), net.alert)
	for how in ["opened", "late", "off"]:
		net.alert = {"kind": "turn", "text": "Your turn, DM", "n": 100, "until": 0}
		d.state = "on"
		d.roll = {}
		d.ask_roll()
		d._came({"rolled": 9.0, "id": d.roll.id}, 0)
		if how == "opened":
			d.eager = true
			d._look()
			d.eager = false
		elif how == "late":
			d._unsaid.until = Time.get_ticks_msec() - 1
		else:
			d.turn_off()
			d.on = true
			d.state = "on"
		net.alert = {}
		d._look()
		ok({"opened": "the panel opened meanwhile, with the number: not said again", "late": "a minute later it's old news", "off": "the display turned off: not said"}[how], net.alert.is_empty(), net.alert)
	d.show_message("Stay")
	d.state = "looking"
	d.roll = {"id": "aa", "n": 0, "until": 0}
	d._came({"hello": "display"}, 0)
	ok("a die waits, and a display with an older program comes: no die for it", d.roll.is_empty() and d.frame().show == "message", d.frame())
	Display.DmDock.set_pref("display_on", "")  # (the hello had it come on by itself next time)
	d._hello = {"hello": "display", "d20": 1}
	net.alert = {}
	d.ask_roll()
	d.take_roll_back()
	ok("taken back", d.mode() == "message" and d.frame().show == "message", d.frame())
	d.ask_roll()
	d.show_base("turns")
	ok("The turns: the die is gone", d.frame().show == "turns" and d.roll.is_empty(), d.frame())
	d.ask_roll()
	d.last_roll = {}
	d.turn_off()
	ok("off: no die left for next time", d.roll.is_empty())

	# The DM's drawer.
	var mv: Control = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	mv.size = Vector2(1100, 800)
	await _wait(func(): return false, 300)
	ok("Display is on the rail in every part of the night", ["prep", "play", "fight"].all(func(m): return "Display" in load("res://ui/dm_rail.gd").ON[m]) and mv.find_child("DisplayChip", true, false) != null)
	ok("nothing looks for a display till it's asked to", not d.on)
	load("res://ui/notes_log.gd").toggle(mv)
	_tap(mv.find_child("DisplayChip", true, false))
	await _wait(func(): return false, 100)
	var pg: Node = mv.get_node_or_null("DisplayPage")
	ok("the button opens the drawer and shuts Notes; it looks for one", pg != null and mv.get_node_or_null("NotesLog") == null and d.on and d.state == "looking" and "●  Looking for it…" in _labels(pg), _labels(pg))
	var words: LineEdit = pg.find_child("Words", true, false)
	words.text = "Back in 5"
	d.changed.emit()
	ok("the words being typed stay as it changes", is_instance_valid(words) and pg.find_child("Words", true, false) == words and words.text == "Back in 5")
	var ad: LineEdit = pg.find_child("Address", true, false)
	ad.text = "192.168.1.5O"
	d.changed.emit()
	ok("the address being typed stays too", pg.find_child("Address", true, false) == ad and ad.text == "192.168.1.5O" and ad.is_visible_in_tree())
	_tap(pg.find_child("UseAddress", true, false))
	ok("one that isn't an address isn't tried (looking a name up stops the app), and it says so", d.address == "" and str(pg.find_child("AddressSays", true, false).text).begins_with("That isn't an address"), d.address)
	await _wait(func(): return d._udp != null, 3000)
	var had: int = d._udp.get_local_port() if d._udp != null else 0
	net._udp = PacketPeerUDP.new()
	net._bind_answers()
	ok("the table's own search gets the port the answers come to", had == Net.ANSWER_PORT and net._udp.get_local_port() == Net.ANSWER_PORT, [had, net._udp.get_local_port()])
	net._udp.close()
	net._udp = null
	_tap(pg.find_child("ShowIt", true, false))
	ok("Show it", d.mode() == "message" and d.shown.text == "Back in 5", d.shown)
	_tap(pg.find_child("ShowTurns", true, false))
	ok("The turns", d.mode() == "turns" and d.shown.show == "turns", d.shown)
	ok("no display found: no die to roll", pg.find_child("ShowRoll", true, false) == null)
	d.set_process(false)
	d.state = "on"
	d._hello = {}
	d.changed.emit()
	ok("an older program there: what to do, not a button", pg.find_child("ShowRoll", true, false) == null and _labels(pg).any(func(l): return l.contains("display.py")), _labels(pg))
	d._hello = {"d20": 1}
	d.changed.emit()
	_tap(pg.find_child("ShowRoll", true, false))
	ok("A d20 to roll", d.mode() == "roll" and d.shown.show == "roll" and pg.find_child("RollBack", true, false) != null, d.shown)
	net.alert = {}
	d._came({"rolled": 12.0, "id": d.roll.id}, 0)
	ok("its number is in the panel, which is open: nothing over the map", pg.find_child("Rolled", true, false) != null and pg.find_child("Rolled", true, false).text == "12" and net.alert.is_empty(), net.alert)
	_tap(pg.find_child("RollAgain", true, false))
	ok("Roll again: a die that waits", int(d.roll.n) == 0 and d.shown.n == 0, d.roll)
	_tap(pg.find_child("RollBack", true, false))
	ok("Take it back: the turns", d.mode() == "turns" and d.shown.show == "turns", d.shown)
	d._hello = {}
	d.state = "looking"
	d.set_process(true)
	d.changed.emit()
	_tap(pg.find_child("ReadyNew", true, false))
	ok("+ My words: a ready one more", Display.ready_ones().back() == "Back in 5" and Display.ready_ones().size() == Display.READY.size() + 1, Display.ready_ones())
	_tap(pg.find_child("Ready1", true, false))
	ok("a ready one, in one tap", d.shown.get("text", "") == "Short rest" and pg.find_child("Words", true, false).text == "Back in 5", d.shown)
	_tap(pg.find_child("ReadyDrop", true, false))
	_tap(pg.find_child("Ready0", true, false))
	_tap(pg.find_child("ReadyDone", true, false))
	ok("one taken away", not ("Roll initiative!" in Display.ready_ones()) and d.shown.get("text", "") == "Short rest", Display.ready_ones())
	_tap(pg.find_child("Self_down", true, false))
	ok("a moment switched off", not Display.by_itself("down"))
	load("res://ui/combat_log.gd").toggle(mv)
	await _wait(func(): return false, 100)
	ok("History opens: this one shuts; none was found, so it stops looking", mv.get_node_or_null("DisplayPage") == null and not d.on)
	load("res://ui/display_page.gd").toggle(mv)
	ok("open once more, for the DM", mv.get_node_or_null("DisplayPage") != null and d.on)
	net.dm = "dev-eri"
	await _wait(func(): return not d.on, 1000)
	ok("someone else is the DM: off, and the drawer shuts", not d.on and mv.get_node_or_null("DisplayPage") == null)
	await _wait(func(): return false, 100)
	mv._rebuild_bar()
	await _wait(func(): return false, 100)
	ok("the DM's alone: a player has no Display button", mv.find_child("DisplayChip", true, false) == null)
	Display.DmDock.set_pref("display_on", "1")
	Display.again(net)
	ok("…nor does theirs look for one, though it was used before", not d.on)
	Display.DmDock.set_pref("display_on", "")
	# At home: no table, the DM's own map open.
	net.dm = ""
	net.role = ""
	net.ch = {}
	load("res://ui/display_page.gd").toggle(mv)
	await _wait(func(): return false, 200)
	ok("at home it looks for one too, and stays open", d.on and mv.get_node_or_null("DisplayPage") != null and d.allowed())
	Display.DmDock.set_pref("display_on", "1")
	mv.queue_free()
	ok("the map shut at home: no more asking, though one was found before", await _wait(func(): return not d.on and d._udp == null, 1500))
	Display.DmDock.set_pref("display_on", "")
	await process_frame

func _near(a: Color, b: Color) -> bool:  # (the screen has 5 or 6 bits a colour)
	return absf(a.r - b.r) < 0.06 and absf(a.g - b.g) < 0.06 and absf(a.b - b.b) < 0.06

func _pages(dir: String) -> Array:
	return Array(FileAccess.get_file_as_string(dir.path_join("pages.txt")).split("\n", false)).map(func(l): return JSON.parse_string(l))

func _link(dir: String) -> void:
	var board := dir.path_join("board")
	var last := func() -> Dictionary:
		var p := _pages(board)
		return p.back() if p.size() and p.back() is Dictionary else {}
	ok("the display waits for the app", await _wait(func(): return str(last.call().get("words", "")).begins_with("Waiting"), 8000), last.call())
	_fight("g1")
	d.turn_on()
	ok("found, and it said its name", await _wait(func(): return d.state == "on", 8000) and d.display_name == "Table display", d.state)
	ok("it draws the turns", await _wait(func(): return last.call().get("show", "") == "turns" and last.call().now.name == "Bandit Captain", 4000), last.call())
	ok("no device or creature's key goes to it", not JSON.stringify(last.call()).contains("dev-") and not JSON.stringify(last.call()).contains("\"art\""), last.call())
	ok("in the DM's colours", _near(Image.load_from_file(board.path_join("screen.png")).get_pixel(2, 2), Color(str(d.colors().bg))), d.colors())
	ok("its clock is the app's", await _wait(func(): return FileAccess.file_exists(board.path_join("clock.txt")), 2000) and int(JSON.parse_string(FileAccess.get_file_as_string(board.path_join("clock.txt")))[0]) == int(Time.get_datetime_dict_from_system().year))
	await _wait(func(): return d._lines.is_empty() and d._going.is_empty(), 5000)
	await _wait(func(): return false, 700)
	var img := Image.load_from_file(board.path_join("screen.png"))
	var face := img.get_pixel(38, 363)
	ok("Eri's picture is on the small token (green), whole", face.g > 0.4 and face.r < 0.15 and img.get_pixel(38, 373).g > 0.4, face)
	var seen := {}
	for y in range(80, 205, 5):
		for x in range(100, 220, 5):
			seen[img.get_pixel(x, y).to_html()] = true
	ok("the captain's picture is on the big one", seen.size() > 60, seen.size())
	DirAccess.copy_absolute(board.path_join("screen.png"), dir.path_join("turns.png"))
	var other := StreamPeerTCP.new()  # someone else on the Wi-Fi
	other.connect_to_host("127.0.0.1", Display.PORT)
	ok("while the DM has it, nobody else gets in", await _wait(func():
		other.poll()
		return other.get_status() in [StreamPeerTCP.STATUS_NONE, StreamPeerTCP.STATUS_ERROR], 4000) and d.state == "on", [other.get_status(), d.state])
	d.show_message("Pizza is here! Back in 20 min")
	ok("a message", await _wait(func(): return last.call().get("text", "") == "Pizza is here! Back in 20 min", 3000), last.call())
	await _wait(func(): return false, 300)
	DirAccess.copy_absolute(board.path_join("screen.png"), dir.path_join("message.png"))
	d.show_base("turns")
	await _wait(func(): return last.call().get("show", "") == "turns", 3000)
	FileAccess.open(board.path_join("tap"), FileAccess.WRITE).close()
	ok("a tap on it: the last message again", await _wait(func(): return last.call().get("title", "") == "The DM said", 3000), last.call())
	FileAccess.open(board.path_join("tap"), FileAccess.WRITE).close()
	ok("another: back, with the app's page", await _wait(func(): return last.call().get("show", "") == "turns", 3000), last.call())
	# The die: a tap rolls it on the board, once, and the app has the same number.
	var finger := func(): FileAccess.open(board.path_join("tap"), FileAccess.WRITE).close()
	ok("it said a die can be rolled on it", d.can_roll(), d._hello)
	d.ask_roll()
	ok("the die waits on it", await _wait(func(): return last.call().get("show", "") == "roll", 3000) and int(last.call().n) == 0, last.call())
	await _wait(func(): return false, 300)
	DirAccess.copy_absolute(board.path_join("screen.png"), dir.path_join("die.png"))
	net.ch["display"] = {"theme": "vellum"}
	ok("the DM's colours change: the waiting die's too", await _wait(func(): return _near(Image.load_from_file(board.path_join("screen.png")).get_pixel(2, 2), Color(str(d.colors().bg))) and Color(str(d.colors().bg)).get_luminance() > 0.5, 4000), d.colors())
	net.ch.erase("display")
	var die_id := str(d.roll.id)
	finger.call()
	ok("a tap rolls it, and the app has the number", await _wait(func(): return not d.last_roll.is_empty(), 6000) and int(last.call().n) == int(d.last_roll.n) and int(d.last_roll.n) >= 1 and int(d.last_roll.n) <= 20, [last.call(), d.last_roll])
	var parts := FileAccess.get_file_as_string(board.path_join("parts.txt")).split("\n", false)
	ok("while it tumbles only the die's part of the screen is sent, not the whole", parts.size() >= 2 and Array(parts).all(func(p): return p == "242 x 262"), parts.slice(0, 3))
	var came_to: int = int(d.last_roll.get("n", 0))
	await _wait(func(): return false, 500)
	DirAccess.copy_absolute(board.path_join("screen.png"), dir.path_join("rolled.png"))
	finger.call()
	await _wait(func(): return not FileAccess.file_exists(board.path_join("tap")), 3000)
	await _wait(func(): return false, 1500)
	ok("another tap doesn't roll it again", last.call().show == "roll" and int(last.call().n) == came_to and int(d.roll.n) == came_to, [last.call(), d.roll])
	# As if the app never heard it: the same die, still waiting there.
	d.last_roll = {}
	d.roll = {"id": die_id, "n": 0, "until": 0}
	d._look()
	ok("not heard: the board says the same number again", await _wait(func(): return not d.last_roll.is_empty(), 4000) and int(d.last_roll.n) == came_to, [came_to, d.last_roll])
	d.show_base("turns")
	ok("The turns: the die is off it", await _wait(func(): return last.call().get("show", "") == "turns", 3000), last.call())
	d._history()
	_hit("n1", {"from": "Eri", "dev": "dev-eri", "rolls": [{"t": "to hit", "d": 20}]})
	ok("a natural 20", await _wait(func(): return last.call().get("what", "") == "nat20", 3000), last.call())
	await _wait(func(): return false, 900)
	DirAccess.copy_absolute(board.path_join("screen.png"), dir.path_join("moment.png"))
	d.show_base("clock")
	await _wait(func(): return last.call().get("show", "") == "clock", 3000)
	await _wait(func(): return false, 900)
	DirAccess.copy_absolute(board.path_join("screen.png"), dir.path_join("clock.png"))
	FileAccess.open(board.path_join("tap"), FileAccess.WRITE).close()
	ok("a tap on the clock: the last message", await _wait(func(): return last.call().get("title", "") == "The DM said", 3000), last.call())
	var tapped := Time.get_ticks_msec()
	d.turn_off()
	ok("off: it says it waits", await _wait(func(): return last.call().get("show", "") == "waiting", 4000), last.call())
	# Someone else on the Wi-Fi, while no app is there: lines it can't use, then a tap. (The review, 2026-12-26: the tap stopped it.)
	var rude := StreamPeerTCP.new()
	rude.connect_to_host("127.0.0.1", Display.PORT)
	await _wait(func():
		rude.poll()
		return rude.get_available_bytes() > 0, 4000)
	rude.put_data("{\"look\": {\"bg\": \"red\"}}\n{\"show\": \"message\", \"title\": \"T\", \"text\": \"Hi\"}\n".to_utf8_buffer())
	ok("a colour that isn't one is left out: the next page is drawn", await _wait(func(): return last.call().get("text", "") == "Hi", 3000), last.call())
	rude.put_data("{\"show\": \"roll\"}\n".to_utf8_buffer())
	await _wait(func(): return false, 300)
	finger.call()
	ok("a die with no name, then a tap: it goes on", await _wait(func(): return not FileAccess.file_exists(board.path_join("tap")), 3000) and last.call().get("text", "") == "Hi", last.call())
	rude.disconnect_from_host()
	ok("…and waits for the app again", await _wait(func(): return last.call().get("show", "") == "waiting", 4000), last.call())
	await _wait(func(): return Time.get_ticks_msec() - tapped > 11000, 12000)  # the tapped message's 10 seconds end with no app to go back to
	d.set_address("127.0.0.1")
	d.turn_on()
	ok("still running after that; by its address, without asking", await _wait(func(): return d.state == "on" and last.call().get("show", "") == "clock", 6000), d.state)
	FileAccess.open(board.path_join("stop"), FileAccess.WRITE).close()
	ok("unplugged: the app looks for it again", await _wait(func(): return d.state == "looking", 14000), d.state)
