# "Update needed" over every screen (ui/update_bar.gd; the user, 2027-01-01; their pick C).
#   app: the whole app, one device: nothing without an update; the card as it opens, then the bar on the list, a character
#     and the DM's screen, which start under it; no card in a fight or over an open window; the download's steps.
#   host + guest: two devices. The DM sees that the player's app is old, Remind them brings the card up there.
#   godot --headless --path . -s res://tests/update_bar_check.gd -- app
#   (host and guest: as tests/all.sh runs them)
extends SceneTree

const K := preload("res://ui/kit.gd")
const Update := preload("res://core/update.gd")
const Bar := preload("res://ui/update_bar.gd")
const Net := preload("res://core/table_net.gd")
const BackRule := preload("res://ui/back_rule.gd")
const NEW := "299912312359"

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 5) -> void:
	for i in n:
		await process_frame

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _named(n: String) -> Control:
	var all := root.find_children(n, "", true, false).filter(func(x): return not x.is_queued_for_deletion() and x.is_visible_in_tree())
	return all[-1] if all.size() else null

func _said(c: Control) -> String:
	return "" if c == null else " ".join(c.find_children("*", "Label", true, false).map(func(l): return l.text))

func _newer(up) -> void:
	up.latest = {"tag": "build-2999-12-31-2359", "digits": NEW, "apk": "http://127.0.0.1:9/x.apk"}
	up.status = "new"
	up.changed.emit()

func _run() -> void:
	if not OS.get_environment("HOME").begins_with("/tmp"):
		print("FAIL the check's HOME isn't under /tmp")
		quit(1)
		return
	var a := OS.get_cmdline_user_args()
	match a[0]:
		"app":
			await _app()
		"host":
			await _host(a[1])
		"guest":
			await _guest(a[1])
	print("update_bar %s: %d failed" % [a[0], fails])
	quit(1 if fails else 0)

func _app() -> void:
	K.S = 1.0
	root.size = Vector2i(412, 915)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(8)
	var bar = main.get_node("UpdateBar")
	var up = Update.get_up(self)
	ok("the checks never ask GitHub by themselves", Bar.asks == false and up._http == null)
	bar._since = -10000  # the opening's moment is over
	bar.look()
	await _frames()
	ok("no update: no bar, no card, the screen at the top", _named("UpdateStrip") == null and _named("UpdateCard") == null and main.offset_top == 0.0 and K.top_bar == 0.0)
	# A new version: the card, whatever is on screen, once nothing else is open.
	var other := Control.new()
	BackRule.claim(other, func(): pass)
	root.add_child(other)
	_newer(up)
	await _frames()
	ok("a window is open: the bar, and the card waits", _named("UpdateStrip") != null and _named("UpdateCard") == null)
	other.free()
	bar.look()
	await _frames()
	ok("it's closed: the card", _named("UpdateCard") != null)
	ok("…it says it doesn't update by itself", _said(_named("UpdateCard")).contains("doesn't update by itself"), _said(_named("UpdateCard")))
	ok("…Back is its Not now", BackRule.top(self) == _named("UpdateCard"))
	_tap(_named("UpdateCardNo"))
	await _frames()
	bar.look()
	await _frames()
	ok("Not now: the card goes and stays away", _named("UpdateCard") == null)
	# The bar on each screen, which starts under it and still ends at the window's bottom.
	var ch := {"id": "er", "identity": {"name": "Eri"}, "classes": [], "abilities": {}, "items": [], "spells": []}
	for w in [Vector2i(412, 915), Vector2i(1465, 915), Vector2i(915, 412)]:
		root.size = w
		await _frames()
		for s in ["list", "character", "dm"]:
			match s:
				"list":
					main.show_list()
				"character":
					main.open_sheet(ch.duplicate(true))
				"dm":
					main.show_dm()
			await _frames(8)
			bar.look()
			await _frames()
			var b := _named("UpdateStrip")
			var win: Vector2 = root.get_visible_rect().size
			var r: Rect2 = main.screen.get_global_rect()
			ok("%s, %d × %d: the bar across the top, the screen under it" % [s, w.x, w.y], b != null and is_equal_approx(b.size.x, win.x) and b.size.y >= 36.0 and b.size.y < 40.0
				and absf(r.position.y - b.size.y) < 0.6 and absf(r.end.y - win.y) < 0.6, [b.get_global_rect() if b else null, r, win])
			ok("…its button is whole and on it", b != null and b.get_global_rect().grow(0.5).encloses(_named("UpdateGo").get_global_rect()), _named("UpdateGo").get_global_rect() if b else null)
			ok("…and no card again", _named("UpdateCard") == null)
	# The turn order's bar and the strip stay inside the app's screen.
	var tu = main.turn_ui
	var area: Rect2 = tu._place()[0]
	ok("the turn bar's room starts under the bar", absf(area.position.y - K.top_bar) < 0.6 or area.position.y > K.top_bar, area)
	ok("…and ends above the window's bottom", area.end.y <= root.get_visible_rect().size.y + 0.6, area)
	# In a fight: never the card.
	root.size = Vector2i(412, 915)
	var net = Net.get_net(self)
	await _frames()
	net.fight = {"on": true, "id": "f", "round": 1, "cur": "", "list": []}
	bar.wanted = true
	bar.look()
	await _frames()
	ok("a fight: only the bar", _named("UpdateCard") == null and _named("UpdateStrip") != null)
	net.fight = {}
	bar.look()
	await _frames()
	ok("…the card once it's over", _named("UpdateCard") != null)
	net.fight = {"on": true, "id": "f2", "round": 1, "cur": "", "list": []}
	bar.look()
	await _frames()
	ok("a fight starts under the card: it steps aside", _named("UpdateCard") == null)
	net.fight = {}
	bar.look()
	await _frames()
	ok("…and comes back once that's over", _named("UpdateCard") != null)
	if _named("UpdateCard") != null:
		_tap(_named("UpdateCardNo"))
	await _frames()
	# An app that's been away for hours opens anew; a minute isn't that.
	bar.wanted = false
	bar._left_at = Time.get_unix_time_from_system() - 60
	bar._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	ok("back after a minute: no card again", bar.wanted == false)
	bar._left_at = Time.get_unix_time_from_system() - 4 * 3600
	bar._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	ok("back after four hours: the card again", bar.wanted == true)
	# As the engine sends it, GitHub asked (here: nobody's there): the card can't be put in the tree in the middle of that
	# (the review: it was made, never seen, and no reminder brought one again).
	bar.wanted = false
	up.api = "http://127.0.0.1:9/none"
	Bar.asks = true
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	bar._left_at = Time.get_unix_time_from_system() - 4 * 3600
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frames()
	ok("…really on the screen", _named("UpdateCard") != null and _named("UpdateCard").is_inside_tree())
	if _named("UpdateCard") != null:
		_tap(_named("UpdateCardNo"))
	await _wait(func(): return up.status != "checking", 5000)
	# The DM's reminder, when GitHub was asked a minute ago and had nothing: asked again now.
	up.latest = {"tag": "build-x", "digits": up.mine()}
	up.status = "none"
	up.check(true)
	ok("by itself: not within 10 minutes of the last", up.status == "none", up.status)
	net.update_asked += 1
	bar.look()
	ok("the DM's reminder: GitHub asked at once", up.status == "checking", up.status)
	await _wait(func(): return up.status != "checking", 5000)
	Bar.asks = false
	bar.wanted = false
	_newer(up)
	# A phone asleep (its connection closed): still its own build, and the DM's reminder waits for it.
	var me: String = up.mine()
	net.role = "host"
	net.peers[77] = {"tcp": StreamPeerTCP.new(), "state": "in", "device": "cccc", "char": "Ann", "name": "Phone", "b": me, "away": true}
	net._drop(77)
	ok("asleep with this very build: not called an old app", net.players().any(func(p): return p.id == "cccc" and p.get("away", false)) and net.old_apps(me).is_empty(), net.old_apps(me))
	var old: Array = net.old_apps(NEW)
	ok("…with an older one than the newest: named, and can be reminded", old.size() == 1 and old[0].name == "Ann" and old[0].tell == true, old)
	net.remind_update(["cccc"])
	ok("…the reminder waits for the phone", net._note_wait.get("cccc", []).any(func(m): return m.t == "update_ask"), net._note_wait)
	net.away["cccc"].erase("b")  # a spot kept by a saved fight: nobody knows its build
	ok("a spot kept for someone not here yet: nothing said", net.old_apps(NEW).is_empty(), net.old_apps(NEW))
	net.away = {}
	net._note_wait = {}
	net.role = ""
	await _frames()
	# The download's steps, as on Android.
	up.os_name = "Android"
	up.status = "downloading"
	up.changed.emit()
	await _frames()
	ok("downloading: said, nothing to tap", _said(_named("UpdateStrip")).begins_with("Downloading") and _named("UpdateGo") == null, _said(_named("UpdateStrip")))
	bar.wanted = true  # (as go() leaves it)
	var apk := ProjectSettings.globalize_path("user://CharacterCompanion-build-2999-12-31-2359.apk")
	var f := FileAccess.open(apk, FileAccess.WRITE)
	f.store_string("x")
	f.close()
	up.file = apk
	up.status = "downloaded"
	up.changed.emit()
	await _frames()
	ok("downloaded: the card says how to install it", _said(_named("UpdateCard")).contains("CharacterCompanion-build-2999-12-31-2359.apk") and _said(_named("UpdateCard")).contains("Open the folder"), _said(_named("UpdateCard")))
	_tap(_named("UpdateCardNo"))
	await _frames()
	ok("…and the bar keeps Open the folder", _said(_named("UpdateStrip")).contains("Open the folder"), _said(_named("UpdateStrip")))
	up.status = "checking"  # GitHub asked meanwhile, or no internet
	up.changed.emit()
	await _frames()
	ok("a check under way doesn't take the bar away", _said(_named("UpdateStrip")).contains("Open the folder"))
	up.status = "error"
	up.changed.emit()
	await _frames()
	ok("nor no internet", _said(_named("UpdateStrip")).contains("Open the folder"))
	DirAccess.remove_absolute(apk)
	up.file = ""
	up.fails = 1
	up.changed.emit()
	await _frames()
	ok("a download that stopped: Try again", _said(_named("UpdateStrip")).contains("Try again"), _said(_named("UpdateStrip")))
	up.fails = 2
	up.changed.emit()
	await _frames()
	ok("…twice: the browser", _said(_named("UpdateStrip")).contains("Use the browser"), _said(_named("UpdateStrip")))
	up.fails = 0
	up.latest = {"tag": "build-x", "digits": up.mine()}
	up.status = "none"
	up.changed.emit()
	await _frames()
	ok("updated: no bar, the screen at the top again", _named("UpdateStrip") == null and main.offset_top == 0.0 and K.top_bar == 0.0)
	main.queue_free()
	await _frames()

func _host(dir: String) -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.save_png(dir.path_join("m.png"))
	var net = Net.get_net(self)
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "state": {}, "maps": [{"map": dir.path_join("m.png"), "grid": {"across": 8, "down": 8}, "tokens": []}]}
	net.host(dm, func(): pass)
	net.shared_file = "m.png"
	root.size = Vector2i(1465, 915)
	var app := Control.new()
	K.full(app)
	root.add_child(app)
	var bar = Bar.new().setup(app)
	app.add_child(bar)
	var in_ := func(): return net.peers.values().any(func(p): return str(p.device) == "bbbb" and p.state == "in")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000 and not in_.call():
		for w in net.waiting():
			net.let_in(w.id, true)
		await process_frame
	ok("the player is in", in_.call())
	var me: String = Update.mine()
	ok("their app told its build", net.players().any(func(p): return p.id == "bbbb" and p.b == me), net.players())
	ok("the same build as the newest: nothing to say", net.old_apps(me).is_empty())
	ok("nothing known about a newest: nothing to say", net.old_apps("").is_empty())
	var old: Array = net.old_apps(NEW)
	ok("a newer one is out: theirs is old, and can be reminded", old.size() == 1 and old[0].name == "Eri" and old[0].tell == true, old)
	for p in net.peers.values():
		p.b = ""
	ok("an app that tells no build: old, and can't be reminded", net.old_apps(me).size() == 1 and net.old_apps(me)[0].tell == false, net.old_apps(me))
	for p in net.peers.values():
		p.b = "202601010000"
	# This device is up to date, by a release as new as itself; the player's is older.
	bar.up.latest = {"tag": "build-x", "digits": me}
	bar.up.status = "none"
	bar.look()
	await _frames()
	ok("the DM's bar names them", _said(_named("UpdateStrip")).contains("Eri has an old version") and _said(_named("UpdateStrip")).contains("Remind them"), _said(_named("UpdateStrip")))
	# Once the player has put away the card that came with joining (the DM's asking while it's up is answered with it).
	ok("the player's ready", await _wait(func(): return FileAccess.file_exists(dir.path_join("ready")), 20000))
	_tap(_named("UpdateGo"))
	await _frames()
	ok("…Remind them: done, said for a moment", _said(_named("UpdateStrip")).begins_with("Reminded"), _said(_named("UpdateStrip")))
	bar._reminded = 0
	bar.look()
	await _frames()
	ok("…then the bar goes", _named("UpdateStrip") == null and app.offset_top == 0.0)
	await _wait(func(): return not in_.call(), 15000)  # the player has seen it, and leaves
	net.stop()

func _guest(dir: String) -> void:
	var net = Net.get_net(self)
	root.size = Vector2i(412, 915)
	var app := Control.new()
	K.full(app)
	root.add_child(app)
	var bar = Bar.new().setup(app)
	app.add_child(bar)
	bar._since = -10000
	_newer(bar.up)
	await _frames()
	_tap(_named("UpdateCardNo"))
	await _frames()
	net.look({"id": "g1", "identity": {"name": "Eri"}, "classes": [{"name": "Fighter", "level": 5}], "maps": [], "items": []}, func(): pass)
	ok("finds the table", await _wait(func(): return net.found.size() > 0, 12000))
	if net.found.is_empty():
		return
	var t: Dictionary = net.found.values()[0]
	net.join(t.ip, t.port)
	ok("let in", await _wait(func(): return net.status.begins_with("At "), 12000), net.status)
	ok("joining a table brings the card up again", await _wait(func(): return _named("UpdateCard") != null, 4000))
	if _named("UpdateCard") != null:
		_tap(_named("UpdateCardNo"))
	await _frames()
	FileAccess.open(dir.path_join("ready"), FileAccess.WRITE).store_string("x")
	ok("the DM asks: the card once more", await _wait(func(): return net.update_asked == 1 and _named("UpdateCard") != null, 12000), net.update_asked)
	net.stop()
	await _frames(20)
