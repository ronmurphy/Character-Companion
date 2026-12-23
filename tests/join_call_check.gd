# The table finds the player (ui/table_call.gd, core/table_net.gd watch), two devices on one computer: the
# real app (main.gd) with a character open, and a host that does what the player's side asks of it (files in
# the folder). Upright: the card comes up by itself, Not now leaves the bar, the dice are asked once, let in
# the map opens; last week's map never shows before the table's own. Wide: the map's place is covered, an old
# map is there on purpose only, back after a long sleep it's covered till the map is here again.
#   CC_TABLE_ID=aaaa godot --headless --path . -s res://tests/join_call_check.gd -- host /tmp/dir &
#   CC_TABLE_ID=cccc CC_TABLE_ASK=127.0.0.1 godot … -s res://tests/join_call_check.gd -- guest /tmp/dir
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Call := preload("res://ui/table_call.gd")
const TableMap := preload("res://ui/table_map.gd")
const TPanel := preload("res://ui/table_panel.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const K := preload("res://ui/kit.gd")

var _fails := 0
var dir := ""
var _said := 0
var main: Control

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		_fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _until(cond: Callable, ms := 6000) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	dir = args[1]
	if OS.get_environment("CC_TABLE_PORTS") == "":
		print("FAIL set CC_TABLE_PORTS, so this test can't meet a real table")
		quit(1)
		return
	if args[0] == "host":
		await _host()
	else:
		await _guest()
		_do("quit")
		print("join_call: ", "all passed" if _fails == 0 else "%d failed" % _fails)
		quit(1 if _fails else 0)

# ---------- the host ----------

func _map(name: String, col: Color) -> String:
	var p := dir + "/" + name
	var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
	img.fill(col)
	img.save_jpg(p)
	return p

func _host() -> void:
	var net = Net.get_net(self)
	net.maps_dir = dir + "/host"
	var ch := {"id": "h1", "identity": {"name": "Morrow"}, "classes": [], "abilities": {}, "items": [], "spells": [], "maps": []}
	var n := 1
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 100000:
		await process_frame
		if not FileAccess.file_exists(dir + "/do-%d" % n):
			continue
		var what := FileAccess.get_file_as_string(dir + "/do-%d" % n)
		n += 1
		print("host: ", what)
		match what:
			"open":
				print("host: ", net.host(ch, func(): pass))
			"let in", "no":
				await _until(func(): return net.waiting().size() > 0)
				for w in net.waiting():
					net.let_in(w.id, what == "let in")
			"map":
				ch["maps"] = [{"map": _map("tonight.jpg", Color(0.4, 0.3, 0.2)), "at": "2026-12-23 18:00:00", "grid": {"across": 8, "down": 6}, "tokens": []}]
				net.share(ch.maps[0])
			"dm":
				net.make_dm("cccc")
			"not dm":
				net.make_dm("aaaa")
			"stop":
				net.stop()
			"quit":
				net.stop()
				break
	quit(0)

func _do(what: String) -> void:
	_said += 1
	var f := FileAccess.open(dir + "/do.tmp", FileAccess.WRITE)
	f.store_string(what)
	f.close()
	DirAccess.rename_absolute(dir + "/do.tmp", dir + "/do-%d" % _said)

class Strip extends Control:  # ui/turn_ui.gd's, for how much of the bottom it has
	func covered_top(_over: Rect2) -> float:
		return 700.0

# ---------- the player ----------

func _call() -> Control:
	for n in main.find_children("TableCall", "", true, false):
		if not n.is_queued_for_deletion():
			return n
	return null

func _text(n: Node) -> String:
	if n == null:
		return ""
	return "\n".join(n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and not l.is_queued_for_deletion()).map(func(l): return l.text))

func _btn(name: String) -> Control:
	var c := _call()
	if c == null:
		return null
	for n in c.find_children(name, "", true, false):
		if n.is_visible_in_tree() and not n.is_queued_for_deletion() and not n.get_parent().is_queued_for_deletion():
			return n
	return null

func _tap(name: String) -> void:
	var c := _btn(name)
	ok("there's %s to tap" % name, c != null, _text(_call()))
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = Vector2(6, 6)
		ev.global_position = c.global_position + Vector2(6, 6)
		c.gui_input.emit(ev)
	await _frames()

func _card() -> Control:
	var c = _call()
	return c._card if c != null and is_instance_valid(c._card) and not c._card.is_queued_for_deletion() else null

func _cover() -> Control:
	var c = _call()
	return c._cover if c != null and is_instance_valid(c._cover) and not c._cover.is_queued_for_deletion() else null

func _bar() -> Control:
	var c = _call()
	return c._bar if c != null and is_instance_valid(c._bar) and not c._bar.is_queued_for_deletion() else null

func _inside(what: String, n: Control) -> void:
	var r := n.get_global_rect()
	ok(what, root.get_visible_rect().grow(1).encloses(r), [r, root.get_visible_rect()])

func _guest() -> void:
	var store = load("res://core/storage.gd").new()
	var old := {"map": _map("table-old.jpg", Color(0.2, 0.5, 0.2)), "table": "Morrow's table", "at": "2026-12-18 22:41:00", "grid": {"across": 8, "down": 6},
		"tokens": [{"id": "m1", "name": "Holt", "me": true, "c": 2, "r": 2}]}
	var ch: Dictionary = load("res://core/maker.gd").make({"year": "2024", "class": "Fighter", "species": "Human", "background": "Soldier", "name": "Holt", "level": 4, "id": "holt"})
	ch["maps"] = [old]
	store.save(ch)
	var app := ConfigFile.new()  # no tour, no swipe hint
	app.set_value("app", "swipe_hint", true)
	app.save("user://app.cfg")
	root.size = Vector2i(412, 915)
	main = load("res://main.gd").new()
	K.full(main)  # as main.tscn has it
	root.add_child(main)
	await _frames(6)
	var net = Net.get_net(self)
	net.maps_dir = dir + "/guest"
	main.open_sheet(store.get_character("holt"))
	await _frames(6)
	var sheet = main.screen
	# ---- nothing on the Wi-Fi: nothing said ----
	await _until(func(): return _call() != null and _call()._age > 2.0)
	ok("no table: no card, no bar", _call() != null and _card() == null and _bar() == null)
	ok("…it's asking the Wi-Fi", net._udp != null and net._ask_every() == 1000)
	net._watch_since -= 61000
	ok("…every five seconds after a minute", net._ask_every() == 5000)
	net.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ok("…not with the screen off", net._udp == null)
	net.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frames(2)
	ok("…and again when it's back on", net._udp != null and net._ask_every() == 1000)
	net._watch_since -= 61000
	# ---- a list a player opens: tables first, Host last, and not in gold ----
	var list := TPanel.join_list(net, sheet.ch, sheet.t, func(): pass, func(): pass)
	ok("…every second while a list is open", net._ask_every() == 1000)
	var words: Array = list.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("the list: the tables first, Host last", words.find("TABLES ON THIS WI-FI") > 0 and words.find("Host this table") > words.find("NO TABLE YET?") and words.find("NO TABLE YET?") > words.find("TABLES ON THIS WI-FI"), words)
	list.free()
	var dms := TPanel.join_list(net, {"id": "d", "kind": "dm", "identity": {"name": "DM"}}, sheet.t, func(): pass, func(): pass)
	words = dms.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("…the DM's: Host first", words.find("Host this table") < words.find("TABLES ON THIS WI-FI"), words)
	dms.free()
	net.ch = sheet.ch
	net.stop_looking()
	ok("…closed: still watching", net._udp != null)
	net._watch_since = Time.get_ticks_msec()
	# ---- a table opens: the card by itself, once the sheet's own question (a picture for Holt?) is answered ----
	_do("open")
	await _until(func(): return net.calls().size() > 0)
	await _frames()
	ok("not over another question", get_nodes_in_group("cc_popup").size() == 1 and _card() == null, get_nodes_in_group("cc_popup"))
	load("res://ui/back_rule.gd").close_top(self)
	await _until(func(): return _card() != null)
	ok("the card comes up by itself", _text(_card()).contains("Morrow's table is open") and _text(_card()).contains("Morrow (DM) is there.") and _text(_card()).contains("Join as Holt"), _text(_call()))
	if _card() == null:
		return
	await _frames()
	_inside("…all of it on the screen", _btn("NotNow"))
	var up := _card()
	ok("…a buzz with it", Call._buzzed.size() == 1)
	for k in net.found:
		net.found[k].who = ["Morrow (DM)", "Sela"]
		net.found[k].players = 2
	await _frames(2)
	ok("someone comes in: the same card says so (no new one, no new buzz)", _card() == up and _text(up).contains("Morrow (DM) and Sela are there."), _text(_call()))
	# ---- Not now: the bar, above Ask, under any window ----
	await _tap("NotNow")
	ok("Not now: the bar in its place", _card() == null and _bar() != null and _text(_bar()).contains("Morrow's table is open"), _text(_call()))
	await _frames(3)
	ok("…above Ask", _bar() != null and _bar().get_global_rect().end.y <= sheet._pill.get_global_rect().position.y + 1 and _bar().size.y > 20, [_bar().get_global_rect() if _bar() != null else "", sheet._pill.get_global_rect()])
	var pop: Control = sheet._sheet(K.L("Something", sheet.t.fb, 14, sheet.t.text))
	await _frames()
	ok("…gone while a window is open", _bar() == null)
	pop.queue_free()
	await _frames()
	ok("…and back", _bar() != null)
	await create_timer(1.5).timeout
	ok("…no card again by itself", _card() == null and _bar() != null)
	for k in net.passed:
		net.passed[k] -= 9 * 3600.0
	ok("…next week it asks again, on an app that stayed open", net.calls().size() == 1 and net.passed_calls().is_empty())
	for k in net.passed:
		net.passed[k] += 9 * 3600.0
	sheet._open_map_photo()
	await _frames()
	ok("under a map's photo too, and Back closes that", _bar() == null and load("res://ui/back_rule.gd").close_top(self))
	await _frames()
	ok("…and only that", _bar() != null and main.screen == sheet)
	net._dm = net.my_id()  # they ran the last table
	# ---- the bar joins; the dice once; let in, the map opens by itself ----
	var c := _bar()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)
	await _until(func(): return str(net.status).begins_with("Waiting") and _card() != null)
	await _frames()
	ok("asking: who lets you in, and the dice", _text(_card()).contains("Joining Morrow's table") and _text(_card()).contains("Morrow lets you in, then the map opens by itself.") and _text(_card()).contains("your dice tonight?"), _text(_call()))
	var strip := Strip.new()  # a fight on: its strip has the bottom of the screen
	strip.add_to_group("cc_turn_ui")
	root.add_child(strip)
	await _frames(2)
	ok("…above a fight's strip", _btn("OwnDice").get_global_rect().end.y < 700 and _btn("CancelJoin").get_global_rect().end.y < 700, _btn("CancelJoin").get_global_rect())
	strip.free()
	await _tap("OwnDice")
	ok("…my own dice, kept; not asked twice", RollPad.real_dice() and RollPad.chosen() and _card() != null and not _text(_card()).contains("dice"), _text(_call()))
	_do("let in")
	await _until(func(): return TableMap.open_by(sheet) != null)
	var tm = TableMap.open_by(sheet)
	await _frames()
	ok("let in: the map's screen by itself", tm != null and _card() == null and str(net.status) == "At Morrow's table", net.status)
	ok("…never last week's map", tm != null and tm._pic == null and _text(tm).contains("The DM hasn't put a map on the table yet."), _text(tm))
	_do("map")
	await _until(func(): return net.map_in)
	await _frames()
	ok("…the table's own when it comes", tm != null and is_instance_valid(tm._pic) and tm._pic != null and net.shared_file.contains("tonight"), net.shared_file)
	# ---- a long sleep with the Map screen open: covered there too ----
	net.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	net._paused_wall -= 90.0
	net.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	ok("the Map screen after a long sleep: not the old map", not is_instance_valid(tm._pic) or tm._pic == null or tm._pic.is_queued_for_deletion(), _text(tm))
	await _frames(1)
	ok("…it says one's coming", net.map_in or _text(tm).contains("The table's map is on the way.") or _text(tm).contains("again") or _text(tm).contains("back"), _text(tm))
	await _until(func(): return net.map_in)
	await _frames()
	ok("…and it comes", is_instance_valid(tm._pic) and tm._pic != null)
	# ---- left on purpose: no card, the bar ----
	net.stop()
	await _until(func(): return _bar() != null)
	ok("left by choice: the bar, not the card", _card() == null and _bar() != null and TableMap.open_by(sheet) == null, _text(_call()))
	# ---- the wide layout ----
	root.size = Vector2i(1280, 800)
	await _until(func(): return main._wide and _cover() != null)
	await _frames()
	var table = main.screen
	ok("turned wide: still watching", net._watcher != 0 and net._udp != null)
	ok("the map's place is covered: Join, or an old map", not table.map_view.visible and _text(_cover()).contains("Morrow's table is open") and _text(_cover()).contains("Join as Holt") and _text(_cover()).contains("The last one: Wednesday, Dec 23"), _text(_call()))
	_inside("…all of it on the screen", _btn("OldMap"))
	ok("…beside the floating sheet, not under it", not _btn("JoinTable").get_global_rect().intersects(table.panel.get_global_rect()), [_btn("JoinTable").get_global_rect(), table.panel.get_global_rect()])
	await _tap("OldMap")
	ok("an old map on purpose, and it says so", table.map_view.visible and _cover() == null and _text(_bar()).contains("An old map: Morrow's table, Wednesday, Dec 23") and _btn("JoinTable") != null, _text(_call()))
	table._layout()
	ok("…still there after a resize", table.map_view.visible)
	await _tap("CloseOld")
	ok("…Close covers it again", not table.map_view.visible and _cover() != null)
	table._layout()
	ok("…and a resize doesn't show it", not table.map_view.visible)
	await _tap("OldMap")
	ok("a way to join from there", _btn("JoinTable") != null)
	_call()._join(net.found.values()[0])
	_call()._process(0.0)  # before the host can answer: it knows this player
	ok("joining from there: covered", not table.map_view.visible and _text(_cover()).contains("Joining Morrow's table") and not _text(_cover()).contains("dice"), _text(_call()))
	await _until(func(): return net.map_in)
	await _frames()
	ok("a player known here is straight in, on the table's map", table.map_view.visible and _cover() == null and str(table.map_view.current().get("map", "")).contains("tonight") and _call()._bar == null, [net.status, _text(_call())])
	ok("…for a month", Net.KNOWN_DAYS == 30)
	# ---- a short loss keeps the map; a long sleep covers it till it's here again ----
	net._lost()
	await _frames()
	ok("a short loss of the Wi-Fi: the map stays", table.map_view.visible and _cover() == null, _text(_call()))
	await _until(func(): return str(net.status).begins_with("At "))
	net.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	net._paused_wall -= 90.0
	net.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frames(2)
	ok("back after a long sleep: covered", not table.map_view.visible or net.map_in, _text(_call()))
	ok("…it was", not net.map_in or table.map_view.visible)
	await _until(func(): return net.map_in and table.map_view.visible)
	ok("…till the table's map is here", net.map_in and table.map_view.visible, [net.status, net.map_in])
	net._wall_at -= 90.0  # a laptop's sleep, which nothing announces
	await process_frame
	await process_frame
	ok("a laptop that slept: covered too", not table.map_view.visible or net.map_in, [net.map_in, net.status])
	ok("…it was covered", net._retry.size() > 0 or not net.map_in, net._retry)
	await _until(func(): return net.map_in and table.map_view.visible)
	ok("…till the map is here", net.map_in and table.map_view.visible, [net.status, net.map_in])
	# ---- the DM is never covered ----
	_do("dm")
	await _until(func(): return net.is_dm())
	net.map_in = false
	await _frames()
	ok("made the DM: never covered", table.map_view.visible and _cover() == null)
	_do("not dm")
	await _until(func(): return not net.is_dm())
	await _frames()
	ok("…a player again, without the map: covered", not table.map_view.visible and _text(_cover()).contains("You're at Morrow's table"), _text(_call()))
	_call()._tried = true  # Join was tapped; let in, and the table ends before it had a map
	await _frames(2)
	ok("let in with no map yet: nothing left to say of the joining", not net.map_in and not _call()._tried)
	# ---- the table ends; a No ----
	_do("stop")
	await _until(func(): return net.role == "")
	ok("the table ended: not offered again", net.found.is_empty(), net.found)
	await _until(func(): return _btn("HostTable") != null)
	ok("the table ended: No table open yet", _text(_cover()).contains("No table open yet") and _text(_cover()).contains("Host a table") and _text(_cover()).contains("Playing from another place?"), _text(_call()))
	await _tap("TypeAddress")
	ok("…the address, when asked for", _btn("Address") is LineEdit, _text(_call()))
	_btn("Address").text = "nobody.invalid"
	_btn("Address").text_submitted.emit("nobody.invalid")
	await _frames()
	ok("…an address that isn't one: said over the box, which keeps it", _text(_cover()).contains("Couldn't reach nobody.invalid") and _btn("Address").text == "nobody.invalid", _text(_call()))
	ok("…and no asking every second for ever", not net._list_open)
	Net.forget_known()
	net.passed.clear()
	# A map of their own is theirs to look at: not covered, and the bar when a table opens.
	table.ch.maps[0].erase("table")
	_call()._typing = false
	_call()._tried = false
	table.map_view.refresh()
	root.get_viewport().gui_release_focus()
	await _frames()
	ok("a map of their own: not covered", table.map_view.visible and _cover() == null, _text(_call()))
	table.ch["maps"] = []
	table.map_view.refresh()
	await _frames()
	ok("no maps: a way to add one", _text(_cover()).contains("A map of your own"), _text(_call()))
	await _tap("OldMap")
	ok("…the map's own card for that", table.map_view.visible and _text(table.map_view).contains("Map from a photo"), _text(table.map_view).left(300))
	Call.looking_back = false
	net.found["9.9.9.9:1"] = {"name": "Try's table", "device": "x", "players": 5, "ip": "9.9.9.9", "port": 1, "at": Time.get_ticks_msec(), "v": 1, "id": "zz", "test": true, "who": []}
	ok("the DM's own try with a test party calls nobody", net.calls().is_empty() and net.passed_calls().is_empty())
	await _frames()
	ok("…and says what's going on", _text(_cover()).contains("Try's table is trying an adventure out."), _text(_call()))
	net.found.clear()
	ok("who's there, in words", [Call._who_line({"who": ["Sela", "Tamsin", "Gabe (DM)"], "players": 3}), Call._who_line({"who": ["A", "B", "C", "D", "E", "F"], "players": 8}), Call._who_line({"who": [], "device": "Laptop", "players": 1})]
		== ["Sela, Tamsin and Gabe (DM) are there.", "A, B, C, D, E, F and 2 more are there.", "Laptop · 1 player"])
	# ---- the character closed: no more asking ----
	main.show_list()
	await _frames()
	ok("back on the list: it stops asking", net._watcher == 0 and net._udp == null, [net._watcher, net._udp])
	# ---- opened wide with no table about: as wide as there's room for (the review: a column a letter wide) ----
	main.open_sheet(store.get_character("holt"))
	await _until(func(): return _btn("HostTable") != null)
	await _frames()
	ok("opened on a tablet: the words have their width", _btn("HostTable").size.x >= 399 * K.S, _btn("HostTable").size)
	_inside("…all of it on the screen", _btn("TypeAddress"))
	print("PASS reached its end")
