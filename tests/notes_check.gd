# Notes by familiar (core/table_net.gd send_note, ui/familiar_note.gd, ui/note_write.gd), two devices
# on one computer: the host is the DM, the guest a player.
#   - the player's /msg to the DM arrives, opened, signed; Keep puts it on the DM's Notes;
#   - the DM's note to everyone opens on the player's screen; another DM note to everyone goes ahead
#     of a note already showing, which comes back after it;
#   - a note for the player while they're gone (left, or asleep) waits, and arrives when they're back;
#   - a player's note to someone else: the DM gets a copy, hidden until read (the Notes count).
#   CC_TABLE_PORTS=800 CC_TABLE_CFG=/tmp/x/h.cfg CC_TABLE_ID=aaaa godot --headless --path app -s res://tests/notes_check.gd -- host /tmp/x &
#   CC_TABLE_PORTS=800 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=/tmp/x/g.cfg CC_TABLE_ID=bbbb godot --headless --path app -s res://tests/notes_check.gd -- guest /tmp/x
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Note := preload("res://ui/familiar_note.gd")
const Write := preload("res://ui/note_write.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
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
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _got(net, text: String, copy := false) -> Dictionary:
	for x in net.notes:
		if str(x.get("text", "")) == text and x.get("copy", false) == copy and not x.get("mine", false):
			return x
	return {}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if OS.get_environment("CC_TABLE_PORTS") == "":
		print("FAIL set CC_TABLE_PORTS=800, so this test can't join a real table")
		quit(1)
		return
	root.size = Vector2i(800, 1200)
	var net = Net.get_net(self)
	if args[0] == "host":
		await _host(net)
	else:
		await _guest(net, args[1])
	quit(1 if _fails else 0)

func _host(net) -> void:
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Gabe the Great"}, "maps": [], "state": {"notes": {"mine": "Session 1."}}}
	print("host: ", net.host(dm, func(): pass))  # never saved: nothing written outside the test
	var t0 := Time.get_ticks_msec()
	var step := 0
	var step0_done := false
	while Time.get_ticks_msec() - t0 < 60000 and step < 9:
		await process_frame
		for w in net.waiting():
			net.let_in(w.id, true)
		match step:
			0:
				var x := _got(net, "meet me by the stables")
				if not x.is_empty():
					step = 1
					ok("the DM gets the player's /msg, from Old Snag, by a familiar", str(x.from) == "Old Snag" and str(x.fam) in Net.FAMILIARS and not x.get("copy", false), x)
					await _wait(func(): return Note.showing(self) != null and Note.showing(self)._open, 5000)
					var v: Control = Note.showing(self)
					ok("it opens as a note: seal, \"A note from Old Snag\", the text, signed", v != null and "A note from Old Snag" in _labels(v) and "meet me by the stables" in _labels(v) and "— Old Snag" in _labels(v), _labels(v))
					# The DM's note to everyone goes ahead of one already showing; that one comes back after.
					Note.came(self, {"id": "z1", "from": "Dungeon Master", "to": "all", "dm": true, "text": "Roll initiative!", "fam": "owl", "at": 0}, net)
					await process_frame
					var q: Array = root.get_node("FamiliarNotes").get_meta("queue")
					ok("the DM's note to everyone shows at once, the other waits first in line", Note.showing(self) != null and Note.showing(self).n.text == "Roll initiative!" and q.size() == 1 and str(q[0].text) == "meet me by the stables", [Note.showing(self).n.text if Note.showing(self) else null, q])
					Note.showing(self).close()
					await _wait(func(): return Note.showing(self) != null and Note.showing(self).n.text == "meet me by the stables" and Note.showing(self)._open, 5000)
					v = Note.showing(self)
					ok("closed: the waiting note comes back", v != null and v.n.text == "meet me by the stables", v.n if v else null)
					if v != null:
						_tap(v.find_child("Keep", true, false))
					await _wait(func(): return Note.showing(self) == null, 3000)
					var mine := str(dm.state.notes.get("mine", ""))
					ok("Keep: onto My notes, after what was there, dated and signed", mine.begins_with("Session 1.\n\nA note from Old Snag (") and mine.ends_with("): meet me by the stables") and Note.showing(self) == null, mine)
					net.send_note("all", "The bridge is out.", "owl")
					step0_done = true
			1:
				if step0_done and not net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in"):
					step = 2  # the player left (or went quiet): a note for them now waits
					var id: String = net.send_note("bbbb", "While you were away: the goblins fled.", "rat")
					ok("a note for a player who isn't connected waits for them", id != "" and net._note_wait.get("bbbb", []).size() == 1, net._note_wait)
			2:
				var c := _got(net, "a secret for Pip", true)
				if not c.is_empty():
					step = 3
					ok("a player's note to someone else: the DM gets a copy, not opened, unread", Note.showing(self) == null and not c.get("read", true), [c, Note.showing(self)])
					ok("the Notes count on the bar says 1", net.notes_unread() == 1, net.notes_unread())
					net.note_read(str(c.id))
					ok("read: the count is back to 0", net.notes_unread() == 0, net.notes_unread())
					ok("Pip isn't at the table: the note waits for Pip", net._note_wait.get("pppp", []).size() == 1, net._note_wait.keys())
			3:
				if not _got(net, "done").is_empty():
					step = 9
					# The DM's map bar has the envelope too (the user, 2026-12-11: "the DM does not have a message icon").
					var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
					var dir: String = OS.get_cmdline_user_args()[1]
					img.save_png(dir.path_join("dm.png"))
					var mv: Control = load("res://ui/map_view.gd").new().setup({"maps": [{"map": dir.path_join("dm.png"), "grid": {"across": 8, "down": 8}, "tokens": []}]}, load("res://ui/themes.gd").get_theme("obsidian"))
					root.add_child(mv)
					# Since the UI audit #18 (the user's pick B, 2026-12-20) it's on Notes, whose drawer writes one.
					await _wait(func(): return mv.find_child("NotesChip", true, false) != null or _more_has(mv, "Notes"), 3000)
					var nch: Control = mv.find_child("NotesChip", true, false)
					ok("the DM's map bar: the envelope on Notes (or Notes in ••• when it's narrow), none of its own", ((nch != null and nch.is_visible_in_tree() and nch.find_children("*", "Control", true, false).size() >= 2) or _more_has(mv, "Notes"))
						and mv.find_child("Envelope", true, false) == null, [nch, mv.size])
					mv.queue_free()
	ok("the host saw every step", step == 9, step)

# The bar's ••• chip lists what it holds in its tooltip ("More: Notes, Send a note").
func _more_has(mv: Control, what: String) -> bool:
	for c in mv.find_children("*", "Control", true, false):
		if str(c.tooltip_text).begins_with("More: ") and what in str(c.tooltip_text):
			return true
	return false

func _guest(net, dir: String) -> void:
	var gch := {"id": "g1", "identity": {"name": "Old Snag"}, "maps": [], "spells": [{"name": "Find Familiar"}], "display": {"familiar": "cat"}}
	net.look(gch, func(): pass)
	ok("finds the table", await _wait(func(): return net.found.size() > 0, 8000), net.found)
	if net.found.is_empty():
		return
	var t: Dictionary = net.found.values()[0]
	net.join(t.ip, t.port)
	ok("let in", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	await _wait(func(): return net.dm_device() != "", 3000)
	ok("/msg with a name that isn't there says who is", Write.command(self, "/msg Gwark hello").begins_with("Who's it for?"), Write.command(self, "/msg Gwark hello"))
	var said := Write.command(self, "/msg the DM: meet me by the stables")
	ok("/msg the DM: sent, by their own familiar (Find Familiar on the sheet, a cat)", said == "Sent to the DM by a cat: \"meet me by the stables\"", said)
	var w: Control = Write.open(self, net)
	await process_frame
	ok("the panel: Everyone, The DM with their name (spaces and all); it starts on The DM", w.choices().map(func(o): return o[1]) == ["Everyone", "The DM (Gabe the Great)"] and w.to == "dm", [w.choices(), w.to])
	w.queue_free()
	# The map view (a phone on its side): the player's envelope is in the bar, and opens the panel.
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.save_png(dir.path_join("m.png"))
	var mv: Control = load("res://ui/map_view.gd").new().setup({"maps": [{"map": dir.path_join("m.png"), "grid": {"across": 8, "down": 8}, "tokens": []}]}, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mv)
	await _wait(func(): return mv.find_child("Envelope", true, false) != null, 3000)
	var env: Control = mv.find_child("Envelope", true, false)
	ok("the map's bar has the player's envelope", env != null and env.is_visible_in_tree(), env)
	if env != null:
		_tap(env)
	await process_frame
	var cl: Node = root.get_node_or_null("NoteWrite")
	ok("the map's envelope opens Send a note", cl != null and cl.get_child_count() > 0, cl)
	if cl != null:
		for k in cl.get_children():
			k.queue_free()
	mv.queue_free()
	ok("the DM's note to everyone arrives and opens", await _wait(func(): return Note.showing(self) != null and Note.showing(self).n.text == "The bridge is out." and Note.showing(self)._open, 15000), _labels(Note.showing(self)))
	var v: Control = Note.showing(self)
	ok("signed by the DM, \"to everyone\"", v != null and "A note from Gabe the Great" in _labels(v) and _labels(v).any(func(s): return s.begins_with("to everyone · brought by an owl")), _labels(v))
	if v != null:
		_tap(v.find_child("Close", true, false))
	await _wait(func(): return Note.showing(self) == null, 3000)
	# Away for a moment: a note comes for us meanwhile, and arrives when we're back.
	net.stop()
	await _wait(func(): return false, 2500)
	net.look(gch, func(): pass)
	await _wait(func(): return net.found.size() > 0, 8000)
	if net.found.size():
		t = net.found.values()[0]
		net.join(t.ip, t.port)
	ok("back at the table", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the note that came while away arrives now", await _wait(func(): return not _got(net, "While you were away: the goblins fled.").is_empty(), 15000), net.notes)
	# A note to a player who isn't here (Pip): the DM gets a copy.
	net.send_note("pppp", "a secret for Pip", "bat")
	await _wait(func(): return false, 1500)
	net.send_note("dm", "done", "bat")
	await _wait(func(): return false, 1000)
