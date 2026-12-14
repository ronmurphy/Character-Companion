# The DM's notes on the map (ui/map_notes.gd; my pick A of mockups/shots/app/map-note-options.jpg,
# the user's idea, 2026-12-13): Tools › Note, a tap and words; only the DM's map shows them; drag
# to move, tap to change, delete, or hide them all; the Note tool shows them again; never sent.
# godot --headless --path . -s res://tests/map_notes_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")
const MapNotes := preload("res://ui/map_notes.gd")
const DmStrip := preload("res://ui/dm_strip.gd")
const MPh := preload("res://core/map_photo.gd")
const FamNote := preload("res://ui/familiar_note.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

# A press, a move, a let-go on the map (the notes are pictures: the map takes them, as from a finger).
func _mouse(mv, down: bool, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	mv._canvas.gui_input.emit(ev)

func _move(mv, at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	mv._canvas.gui_input.emit(ev)

# Through the window, as the real mouse: whatever is on top at that point gets it. In the root's own
# units (true): the window's are stretched, so a press given in those would land elsewhere.
func _push(ev: InputEventMouse, at: Vector2) -> void:
	ev.position = at
	ev.global_position = at
	root.push_input(ev, true)

# A wheel turn, as the real mouse sends it: a press and a release.
func _wheel(button: MouseButton, at: Vector2) -> void:
	for down in [true, false]:
		var w := InputEventMouseButton.new()
		w.button_index = button
		w.pressed = down
		_push(w, at)

func _card(mv) -> Control:
	var h: Node = mv.get_node_or_null("DmNotes")
	if h == null or h.is_queued_for_deletion() or h.get_child_count() == 0:
		return null
	return h.get_child(0)

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]

	# ---- 1. kept tidy, and never sent ----
	var rec := {"map": out.path_join("n.png"), "grid": {"across": 20, "down": 20}, "tokens": [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}],
		"dm_notes": [{"id": "a", "text": "  Put 2 bandits and a witch in here  ", "x": 4, "y": 5}, {"id": "b", "text": "   "}, {"id": "a", "text": "twice"}, {"text": "no id"}]}
	ok("1. the empty, the repeated and the nameless left out; spaces trimmed", MapNotes.notes(rec) == [{"id": "a", "text": "Put 2 bandits and a witch in here", "x": 4.0, "y": 5.0}], MapNotes.notes(rec))
	MapNotes.put(rec, {"id": "c", "text": "x".repeat(400), "x": 1.0, "y": 1.0})
	ok("1. at most %d letters" % MapNotes.LONG, MapNotes.notes(rec)[1].text.length() == MapNotes.LONG)
	MapNotes.drop(rec, "c")
	ok("1. never sent: the players' copy of the map has no notes", not MPh.table_record(rec).has("dm_notes") and rec.has("dm_notes"))

	# ---- 2. the DM's map on a laptop, hosting with Eri: the note shows ----
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(rec.map)
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "n.png"
	net.peers = {1: {"tcp": null, "out": [], "device": "devE", "name": "Eri's phone", "char": "Eri", "state": "in"}}
	MapNotes.set_hidden(false)
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(1100, 760)
	await _frames(4)
	mv._canvas.queue_redraw()
	await _frames()
	var c := _card(mv)
	var want: Vector2 = MapNotes.to_screen(mv, Vector2(4, 5))
	ok("2. the DM's map: the note, at its square", c != null and c.position.distance_to(want) < 1.0 and str(c.find_children("*", "Label", true, false)[0].text) == "Put 2 bandits and a witch in here",
		[c.position if c else null, want])

	# ---- 3. Tools › Note: a tap, words, Save ----
	DmStrip.toggle(mv)
	await _frames()
	var st = mv.get_node("DmStrip")
	st.pick("note")
	ok("3. the Note tool takes the map's taps", mv._drawing() and not st.drags())
	var p: Vector2 = MapNotes.to_screen(mv, Vector2(10.5, 12.5))
	st.tap(p)
	await _frames()
	var ed: Node = mv.find_child("NoteEdit", true, false)
	ok("3. a tap: a new note's card", ed != null and ed.find_child("BtnDelete", true, false) == null)
	var box: LineEdit = ed.find_child("NoteText", true, false)
	box.text = "Trapdoor under the rug (DC 15)"
	box.text_submitted.emit(box.text)
	await _frames()
	var list: Array = MapNotes.notes(rec)
	ok("3. saved where the tap was", list.size() == 2 and list[1].text == "Trapdoor under the rug (DC 15)" and absf(list[1].x - 10.5) < 0.06 and absf(list[1].y - 12.5) < 0.06, list)
	ok("3. …and shown", mv.get_node("DmNotes").get_child_count() == 2)
	st.pick("note")  # the tool off again

	# ---- 4. drag a note ----
	c = _card(mv)
	var from: Vector2 = c.global_position + Vector2(10, 10)
	_mouse(mv, true, from)
	_move(mv, from + Vector2(40, 0))
	_move(mv, from + Vector2(90, 30))
	_mouse(mv, false, from + Vector2(90, 30))
	await _frames()
	var moved: Dictionary = MapNotes.notes(rec)[0]
	var sq: Vector2 = mv.squares_at(MapNotes.to_screen(mv, Vector2(4, 5)) + Vector2(90, 30))
	ok("4. dragged: it stays where it was let go", absf(moved.x - sq.x) < 0.06 and absf(moved.y - sq.y) < 0.06 and mv.find_child("NoteEdit", true, false) == null, [moved, sq])

	# ---- 5. a tap: its card; change it; Hide all; the Note tool shows them again ----
	c = _card(mv)
	_mouse(mv, true, c.global_position + Vector2(5, 5))
	_mouse(mv, false, c.global_position + Vector2(5, 5))
	await _frames()
	ed = mv.find_child("NoteEdit", true, false)
	ok("5. a tap: its card, with Delete and Hide all my notes", ed != null and ed.find_child("BtnDelete", true, false) != null and ed.find_child("BtnHideallmynotes", true, false) != null)
	box = ed.find_child("NoteText", true, false)
	box.text = "2 bandits, a witch and her cat"
	tap(ed.find_child("BtnSave", true, false))
	await _frames()
	ok("5. changed", MapNotes.notes(rec)[0].text == "2 bandits, a witch and her cat" and MapNotes.notes(rec).size() == 2)
	c = _card(mv)
	_mouse(mv, true, c.global_position + Vector2(5, 5))
	_mouse(mv, false, c.global_position + Vector2(5, 5))
	await _frames()
	tap(mv.find_child("NoteEdit", true, false).find_child("BtnHideallmynotes", true, false))
	await _frames()
	ok("5. Hide all my notes: none on the map", MapNotes.hidden() and _card(mv) == null)
	st.pick("note")
	mv._canvas.queue_redraw()
	await _frames()
	ok("5. the Note tool: they're back", not MapNotes.hidden() and _card(mv) != null)
	st.pick("note")

	# ---- 6. Delete (Undo) ----
	c = _card(mv)
	var gone_id: String = str(c.get_meta("note").id)
	_mouse(mv, true, c.global_position + Vector2(5, 5))
	_mouse(mv, false, c.global_position + Vector2(5, 5))
	await _frames()
	tap(mv.find_child("NoteEdit", true, false).find_child("BtnDelete", true, false))
	await _frames()
	ok("6. Delete: gone", MapNotes.notes(rec).size() == 1 and not MapNotes.notes(rec).any(func(x): return x.id == gone_id))

	# ---- 6b. over a note, the map still works (Antigravity, batch 6): a tool, the wheel ----
	root.size = Vector2i(1100, 760)  # the window the size of the map, so a pushed press lands on it
	mv._fit()
	rec.dm_notes[0].x = 3.0  # in sight
	rec.dm_notes[0].y = 3.0
	mv._canvas.queue_redraw()
	await _frames()
	c = _card(mv)
	var mid: Vector2 = c.global_position + c.size / 2.0
	var sc0: float = mv._scale
	var hov := InputEventMouseMotion.new()
	_push(hov, mid)
	await _frames()
	ok("6b. the mouse over a note: its tip (drag to move, tap to change)", mv._canvas.tooltip_text == MapNotes.TIP, mv._canvas.tooltip_text)
	var off := InputEventMouseMotion.new()
	_push(off, mid + Vector2(0, c.size.y + 40))
	await _frames()
	ok("6b. …and off it, none", mv._canvas.tooltip_text == "", mv._canvas.tooltip_text)
	_push(hov, mid)
	await _frames()
	_wheel(MOUSE_BUTTON_WHEEL_UP, mid)
	await _frames()
	ok("6b. the wheel over a note zooms the map", mv._scale > sc0 * 1.05, [sc0, mv._scale])
	# The bar's empty middle (its note for a few seconds fills it): the wheel there zooms the map too (batch 7).
	var bn: Control = mv._bar.find_child("BarNote", true, false)
	if bn == null:  # (before it had a name: the box round the bar's cut-short note)
		for l in mv._bar.find_children("*", "Label", true, false):
			if l.clip_text and l.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS:
				bn = l.get_parent()
	var sc1: float = mv._scale
	if bn != null:
		_wheel(MOUSE_BUTTON_WHEEL_UP, bn.get_global_rect().get_center())
		await _frames()
	ok("6b. the wheel over the bar's empty middle zooms the map", bn != null and bn.size.x > 40 and mv._scale > sc1 * 1.05, [bn.get_global_rect() if bn else null, sc1, mv._scale])
	if bn != null:  # back as it was (the drag below measures in squares)
		_wheel(MOUSE_BUTTON_WHEEL_DOWN, bn.get_global_rect().get_center())
		await _frames()
	mv._canvas.queue_redraw()
	await _frames()
	c = _card(mv)
	mid = c.global_position + c.size / 2.0
	st.pick("box")
	await _frames()
	ok("6b. (the press below is on the note)", MapNotes.under(mv, mv._canvas.get_global_transform().affine_inverse() * mid) != null)
	for down in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		_push(b, mid)
	await _frames()
	ok("6b. the Box tool on: a tap on a note is the tool's, not the note's card", mv.find_child("NoteEdit", true, false) == null)
	st.pick("box")
	mv._close_pop()
	await _frames()
	# No tool: a tap and a drag through the window, as a real mouse (the note's own words once took
	# them, so the map never had them: Build 13:22).
	for down in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		_push(b, mid)
	await _frames()
	ok("6b. a real tap on a note: its card", mv.find_child("NoteEdit", true, false) != null)
	mv._close_pop()
	await _frames()
	var before: Vector2 = _card(mv).position
	var pr := InputEventMouseButton.new()
	pr.button_index = MOUSE_BUTTON_LEFT
	pr.pressed = true
	_push(pr, mid)
	for step in [Vector2(30, 0), Vector2(70, 20)]:
		var mm := InputEventMouseMotion.new()
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		_push(mm, mid + step)
	var rl := InputEventMouseButton.new()
	rl.button_index = MOUSE_BUTTON_LEFT
	_push(rl, mid + Vector2(70, 20))
	await _frames()
	mv._canvas.queue_redraw()
	await _frames()
	ok("6b. a real drag on a note: it moves", _card(mv).position.distance_to(before + Vector2(70, 20)) < 2.0, [before, _card(mv).position])
	# Moved on another device (the same id and words): where the record says now.
	var keep_id: String = str(MapNotes.notes(rec)[0].id)
	rec.dm_notes[0].x = float(rec.dm_notes[0].x) + 3.0
	mv._canvas.queue_redraw()
	await _frames()
	c = _card(mv)
	ok("6b. the note's place changed in the record: it's drawn there", c != null and c.position.distance_to(MapNotes.to_screen(mv, Vector2(MapNotes.notes(rec)[0].x, MapNotes.notes(rec)[0].y))) < 1.0,
		[c.position if c else null])
	# Deleted, then the record replaced (the host's copy): Undo brings it back to the map shown.
	_mouse(mv, true, c.global_position + Vector2(5, 5))
	_mouse(mv, false, c.global_position + Vector2(5, 5))
	await _frames()
	tap(mv.find_child("NoteEdit", true, false).find_child("BtnDelete", true, false))
	await _frames()
	var rec3: Dictionary = rec.duplicate(true)
	dm.maps[0] = rec3
	tap(mv.find_child("NoteUndo", true, false))
	await _frames()
	ok("6b. its record replaced: Undo puts the note in the map shown now", MapNotes.notes(rec3).any(func(x): return x.id == keep_id), MapNotes.notes(rec3))
	# Its card open, then the record replaced: Delete takes it from the map shown now (Antigravity, batch 7).
	mv._canvas.queue_redraw()
	await _frames()
	c = _card(mv)
	_mouse(mv, true, c.global_position + Vector2(5, 5))
	_mouse(mv, false, c.global_position + Vector2(5, 5))
	await _frames()
	var rec4: Dictionary = rec3.duplicate(true)
	dm.maps[0] = rec4
	tap(mv.find_child("NoteEdit", true, false).find_child("BtnDelete", true, false))
	await _frames()
	ok("6b. its card open, the record replaced: Delete takes it from the map shown now", not MapNotes.notes(rec4).any(func(x): return x.id == keep_id), MapNotes.notes(rec4))

	# ---- 7. a player's map: no notes, even with them in its record ----
	mv.free()
	net.peers = {}
	net.role = ""
	net.ch = {}
	var prec: Dictionary = rec.duplicate(true)
	MapNotes.put(prec, {"id": "p1", "text": "The witch is upstairs", "x": 2.0, "y": 2.0})  # the DM's notes left in it (none are left above)
	var me := {"identity": {"name": "Eri"}, "maps": [prec]}
	var pv = MapView.new().setup(me, Themes.get_theme("obsidian"))
	root.add_child(pv)
	pv.size = Vector2(1100, 760)
	await _frames(4)
	pv._canvas.queue_redraw()
	await _frames()
	ok("7. a player's map: no notes", pv.get_node_or_null("DmNotes") == null)
	pv.free()

	# ---- 8. a familiar's note (ui/familiar_note.gd) while it flies: unseen, its buttons take no taps (batch 7) ----
	FamNote.came(self, {"id": "f1", "from": "Eri", "fam": "raven", "text": "Meet me by the stables", "at": 0}, null)
	await _frames()
	var fv: Control = FamNote.showing(self)
	var reply: Control = fv._card.find_child("Reply", true, false) if fv != null else null
	var quiet: bool = fv != null and ([fv._card] + fv._card.find_children("*", "Control", true, false)).all(func(x): return x.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	ok("8. a familiar's note on its way: nothing in its unseen card takes a press", fv != null and not fv._open and quiet)
	await create_timer(0.3).timeout  # a moment into its flight (it unfolds at 1.65 s)
	ok("8. …and a moment into its flight, the card is still unseen", fv != null and not fv._open and fv._card.modulate.a < 0.05, fv._card.modulate.a if fv else null)
	if reply != null:
		for down in [true, false]:
			var b3 := InputEventMouseButton.new()
			b3.button_index = MOUSE_BUTTON_LEFT
			b3.pressed = down
			_push(b3, reply.get_global_rect().get_center())
	await _frames()
	ok("8. …a tap where its Reply will be opens the note now (not Reply)", reply != null and fv._open and FamNote.showing(self) == fv, [reply != null, fv._open if fv else null])
	await create_timer(0.45).timeout  # its unfold (0.32 s)
	ok("8. …and open, its buttons take taps again, the card all there", reply != null and reply.mouse_filter == Control.MOUSE_FILTER_STOP and fv._card.mouse_filter == Control.MOUSE_FILTER_STOP
		and fv._card.modulate.a > 0.99 and fv._card.scale.is_equal_approx(Vector2.ONE), [fv._card.modulate.a, fv._card.scale] if fv else null)
	fv.close()
	await _frames()
	net.free()
	print("map_notes_check: %d failed" % failed)
	quit(1 if failed else 0)
