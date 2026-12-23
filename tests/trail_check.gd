# The debug log (core/trail.gd; the user, 2026-12-21: "let's add the debugger log for the builds next,
# if Linux is reporting issues then Android most likely is, we just never see it"), and the first
# screen a frame later (main.gd _first_screen): the phone's log showed going back to a table after a
# restart failing ("Parent node is busy setting up children": the table never joined the app).
# 1. The app starts with a seat kept: the table is in the app and going back (no "busy" error).
# 2. Taps and drags in the trail, by name and words, never a text box's typing.
# 3. Errors in cc-errors.log: the time, the backtrace, the taps before it; repeats counted, a cap.
# 4. A run that stopped suddenly is noted; one that went to the background isn't.
# 5. History lines (recent ones only) and the table's status in the trail.
# 6. A problem report carries the errors since the last one.
# 7. The file cut at 1 MB from a run's start.
# Run through tests/all.sh (trail), in its own HOME.
extends SceneTree

const Trail := preload("res://core/trail.gd")
const Report := preload("res://core/report.gd")

var fails := 0

class Catch extends Logger:
	var errs: Array = []
	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		errs.append(code + " " + rationale)
	func _log_message(_message: String, _error: bool) -> void:
		pass

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _mouse(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	root.push_input(ev, true)  # the app's units (the test window is scaled to a phone's 412 × 915)

func _file() -> String:
	return FileAccess.get_file_as_string(Trail.FILE)

func _last_crumb() -> String:
	return str(Trail._crumbs.back()) if not Trail._crumbs.is_empty() else ""

# An engine error raised from a script: its backtrace names this function.
func _engine_error_here() -> void:
	var n := Node.new()
	n.add_child(null)
	n.free()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var catch := Catch.new()
	OS.add_logger(catch)

	# ---- 1. the app starts with a seat kept (a restart mid-game) ----
	var eri := {"format": "dndv-character", "id": "er", "identity": {"name": "Eri"}, "classes": [], "abilities": {}, "items": [], "spells": []}
	load("res://core/storage.gd").new().save(eri)
	var cf := ConfigFile.new()
	cf.set_value("app", "last", "er")
	cf.save("user://app.cfg")
	var tc := ConfigFile.new()
	tc.set_value("table", "seat", {"ip": "127.0.0.1", "port": 1, "id": "t1", "table": "Test table", "char": "er", "at": Time.get_unix_time_from_system()})
	tc.save("user://table.cfg")
	var main = load("res://main.gd").new()
	root.add_child(main)
	await _frames(4)
	var net = root.get_node_or_null("TableNet")
	ok("1. started with a seat kept: the table is in the app, going back to it", net != null and net.is_inside_tree() and net.role == "guest" and Trail._crumbs.any(func(c): return "table: Getting back to Test table" in str(c)),
		[net != null, str(net.role) if net != null else "", str(net.status) if net != null else ""])
	ok("1. …no \"busy setting up children\" error", not catch.errs.any(func(e): return "busy setting up children" in e), catch.errs)
	ok("1. …and Eri's sheet open", main.current_ch is Dictionary and str(main.current_ch.get("id", "")) == "er")
	if net != null:
		net.process_mode = Node.PROCESS_MODE_DISABLED
	ok("1. the file: this run's line with the build", _file().contains("the app started · build "), _file().left(300))
	ok("1. …the table's status in the trail", Trail._crumbs.any(func(c): return "table: Getting back to Test table" in str(c)), Trail._crumbs)

	# ---- 2. taps and drags ----
	var b := Button.new()
	b.name = "TrailTestBtn"
	b.text = "Tap me"
	b.position = Vector2(20, 20)
	b.size = Vector2(160, 60)
	main.add_child(b)
	var le := LineEdit.new()
	le.name = "TrailBox"
	le.text = "secret words"
	le.position = Vector2(20, 120)
	le.size = Vector2(200, 50)
	main.add_child(le)
	await _frames(2)
	_mouse(Vector2(60, 40), true)
	_mouse(Vector2(60, 40), false)
	await _frames(1)
	ok("2. a tap (no mouse move first): the button's name and words", _last_crumb().contains("tap TrailTestBtn \"Tap me\""), _last_crumb())
	_mouse(Vector2(60, 40), true)
	_mouse(Vector2(150, 140), false)
	await _frames(1)
	ok("2. a drag: \"drag to\" where it ended", _last_crumb().contains("drag to "), _last_crumb())
	_mouse(Vector2(60, 140), true)
	_mouse(Vector2(60, 140), false)
	await _frames(1)
	ok("2. a text box: never what's typed in it", _last_crumb().contains("TrailBox \"a text box\"") and not _last_crumb().contains("secret"), _last_crumb())
	var lb := Label.new()
	lb.text = "Roll initiative"
	var pc := PanelContainer.new()
	pc.name = "BtnRollinitiative"
	pc.add_child(lb)
	ok("2. a panel button: the label inside it", Trail.describe(pc) == "BtnRollinitiative \"Roll initiative\"", Trail.describe(pc))
	pc.free()
	# An icon button with no name on a screen (the list's gear, on the emulator: "tap Main (roster)"):
	# its icon and screen, not the names above the screen.
	var top := Control.new()
	top.name = "MainT"
	var scr: Control = load("res://ui/roster.gd").new()
	scr.name = "Roster"
	top.add_child(scr)
	var row := HBoxContainer.new()
	scr.add_child(row)
	var gear := Control.new()
	gear.tooltip_text = "No agent set up"
	row.add_child(gear)
	gear.add_child(load("res://ui/kit.gd").icon("gear", Color.WHITE, 22))
	ok("2. an icon button with no name: its icon and its screen, not Main's name", Trail.describe(gear) == "Control \"icon gear\" (roster)", Trail.describe(gear))
	gear.get_child(0).free()
	ok("2. …no icon: its tooltip", Trail.describe(gear) == "Control \"No agent set up\" (roster)", Trail.describe(gear))
	top.free()

	# ---- 3. errors in the file ----
	Trail.add("before the error")
	push_error("trail check boom")
	var t := _file()
	var at := t.find("ERROR: trail check boom")
	ok("3. push_error: in the file with the date and time", at >= 20 and t.substr(at - 20, 20).begins_with(Time.get_date_string_from_system() + " "), t.substr(maxi(0, at - 40), 80))
	ok("3. …with the taps before it", t.substr(at).contains("Before it:") and t.substr(at).contains("before the error") and t.substr(at).contains("tap TrailTestBtn"), t.substr(at, 600))
	_engine_error_here()
	t = _file()
	at = t.find("Required object \"p_child\" is null")
	ok("3. an engine error from a script: its backtrace", at > 0 and t.substr(at).contains("_engine_error_here"), t.substr(maxi(0, at), 500))
	for i in 150:
		push_error("trail check same")
	push_error("trail check other")
	t = _file()
	ok("3. the same error 150 times: written once, then counted", t.count("ERROR: trail check same") == 1 and t.contains("(the same again: 100 times so far)") and t.contains("(the same again: 149 times)"), t.count("ERROR: trail check same"))
	Trail._written = Trail.RUN_MAX - 1
	for i in 3:
		push_error("trail check many %d" % i)
	t = _file()
	ok("3. past the cap: one more, then one line saying so", t.contains("trail check many 0") and not t.contains("trail check many 1") and t.count("More than %d errors" % Trail.RUN_MAX) == 1, t.right(400))
	Trail._written = 0

	# ---- 4. the run before stopped suddenly ----
	var prev := "user://logs/godot2099-12-31T23.59.59.log"
	var pf := FileAccess.open(prev, FileAccess.WRITE)
	pf.store_string("Godot Engine\nCC 20:00:00 tap Something\nCCFPS 20:00:10 60 mem\n")
	pf.close()
	ok("4. the run before ended on a tap: stopped suddenly", Trail._ended_suddenly() == prev.get_file(), Trail._ended_suddenly())
	pf = FileAccess.open(prev, FileAccess.WRITE)
	pf.store_string("Godot Engine\nCC 20:00:00 tap Something\nCC 20:00:05 app to the background\n")
	pf.close()
	ok("4. …ended in the background: not sudden", Trail._ended_suddenly() == "")
	pf = FileAccess.open(prev, FileAccess.WRITE)
	pf.store_string("Godot Engine\nan older build, no trail\n")
	pf.close()
	ok("4. …an older build's log (no trail): nothing said", Trail._ended_suddenly() == "")
	# The question at the next start: about an error of this build, not of one updated since (the user,
	# 2026-12-21: "the laptop is showing 'report a problem' again", for an error already fixed).
	for x in [["this build's error: asked", Trail.build(), prev.get_file()], ["an older build's: not asked", "2026-12-01 10:00", ""], ["a build with no line in its log: not asked", "", ""]]:
		pf = FileAccess.open(prev, FileAccess.WRITE)
		pf.store_string("Godot Engine\n%sSCRIPT ERROR: Invalid call.\nCC 20:00:05 app closing\n" % ((Trail.BUILD + str(x[1]) + "\n") if x[1] != "" else ""))
		pf.close()
		ok("4. %s" % x[0], Report.last_run_trouble() == x[2], Report.last_run_trouble())
	ok("4. this run's own log says its build", FileAccess.get_file_as_string("user://logs/godot.log").contains(Trail.BUILD + Trail.build()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(prev))

	# ---- 5. history lines and the table ----
	if net != null:
		net._log_merge({"id": "h1", "k": "fight", "text": "Gruk's turn.", "at": Time.get_unix_time_from_system()})
		ok("5. a history line: in the trail", _last_crumb().contains("history: Gruk's turn."), _last_crumb())
		net._log_merge({"id": "h2", "k": "fight", "text": "Long ago.", "at": Time.get_unix_time_from_system() - 3600})
		ok("5. …one from long ago (the history sent at joining): not", not _last_crumb().contains("Long ago"), _last_crumb())
		net._log_merge({"id": "h3", "k": "hit", "from": "Eri", "to": "Goblin", "n": 7, "dev": "abc", "at": Time.get_unix_time_from_system()})
		ok("5. …one without words: its fields, not its device", _last_crumb().contains("\"to\":\"Goblin\"") and not _last_crumb().contains("abc"), _last_crumb())

	# ---- 6. a problem report ----
	var rep := Report.build("test", [], true)
	ok("6. a report: the errors since the last one", rep.contains("== Errors since the last report") and rep.contains("trail check boom"), rep.length())
	Report.logs_reported()
	push_error("trail check after the report")
	rep = Report.build("test", [], true)
	var part := rep.substr(rep.find("== Errors since the last report"))
	ok("6. …the next report: only what came after", part.contains("trail check after the report") and not part.contains("trail check boom"), part.left(300))

	# ---- 7. the file cut at 1 MB ----
	var big := FileAccess.open(Trail.FILE, FileAccess.WRITE)
	var line := "x".repeat(99) + "\n"
	for r in 12:
		big.store_string("\n=== run %d ===\n" % r)
		for i in 1000:
			big.store_string(line)
	big.close()
	Trail._trim()
	t = _file()
	ok("7. over 1 MB: the newest half, from a run's start", t.length() <= Trail.KEEP_BYTES + 32 and t.begins_with("(older runs cut)\n=== run ") and t.contains("=== run 11 ==="), [t.length(), t.left(40)])

	# ---- 8. on the map: the square and the token (the laptop's log, 2026-12-21: "tap Control (map_view)") ----
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	var map_png := ProjectSettings.globalize_path("user://trail_map.png")
	img.save_png(map_png)
	var rec := {"map": map_png, "grid": {"across": 20, "down": 20}, "named": true, "tokens": [  # named: or the map gives the wolf a name of its own when it's slow to open
		{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3},
		{"id": "w1", "name": "Wolf", "art": "wolf", "c": 8, "r": 3}]}
	var mv = load("res://ui/map_view.gd").new().setup({"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}, load("res://ui/themes.gd").get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(400, 400)
	await _frames(4)
	var tok_at := func(i: int) -> Vector2:
		return mv._canvas.get_global_transform_with_canvas() * mv._token_pos(i, mv._tokens()[i], {})
	var eri_at: Vector2 = tok_at.call(0)
	_mouse(eri_at, true)
	await _frames(2)
	for k in 6:
		var mm := InputEventMouseMotion.new()
		mm.position = eri_at + Vector2(14 * (k + 1), 0)
		mm.global_position = mm.position
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(mm, true)
		await _frames(1)
	_mouse(eri_at + Vector2(84, 0), false)
	await _frames(1)
	ok("8. a drag on the map: the square and token it started on, and where it ended", _last_crumb().contains("drag to Map2D (map_view) from square 3,3 · Eri to square "), _last_crumb())
	var wolf_at: Vector2 = tok_at.call(1)
	_mouse(wolf_at, true)
	_mouse(wolf_at, false)
	await _frames(1)
	ok("8. a tap on a token: its square and name", _last_crumb().contains("tap Map2D (map_view) at square 8,3 · Wolf"), _last_crumb())
	# Reading the play test's code takes half a second and more, and the first tap on every map did (2026-12-22).
	ok("8. a map with no play test on it: its taps never load the play test's code", not ResourceLoader.has_cached("res://core/play_test.gd"))
	mv.set_view_mode("orbit")
	await _frames(4)
	var v3 = mv._view3d
	var w3: Vector2 = v3.get_global_transform_with_canvas() * v3.world_to_screen(Vector3(8.5, 0.25, 3.5))
	ok("8. in 3D: the floor square and the token there", Trail.where(v3, w3) == "square 8,3 · Wolf", Trail.where(v3, w3))
	mv.queue_free()

	main.queue_free()
	await _frames(2)
	print("trail_check: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)
