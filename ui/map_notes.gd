# The DM's notes on the map (the user, 2026-12-13: "a note tool ... use tool > note > 'put 2 bantis
# and a witch in this room' and the note stays where dragged, can be hidden by dm, never shows on
# players maps ag all"; my pick A of mockups/shots/app/map-note-options.jpg): Tools › Note, tap the
# map and type; the words stay there on the DM's map, in the theme's card. Drag a note to move it;
# tap it to change it, delete it, or hide all of them (for a screen the table can see); picking
# the Note tool shows them again. Kept with the map (rec.dm_notes, in core/map_photo.gd DM_ONLY):
# never sent, never on a player's map.
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const MP := preload("res://core/map_photo.gd")

const MOST := 60  # notes on one map
const LONG := 200  # letters in one
const HIDE := "dm_notes_hidden"

# dm_notes: [{"id": "nt…", "text": "Put 2 bandits and a witch in here", "x": 4.5, "y": 2.0 (squares)}]
static func notes(rec: Dictionary) -> Array:
	var out := []
	var seen := {}
	for n in rec.get("dm_notes", []) if rec.get("dm_notes") is Array else []:
		if not (n is Dictionary) or str(n.get("id", "")) == "" or seen.has(str(n.id)) or str(n.get("text", "")).strip_edges() == "":
			continue
		seen[str(n.id)] = true
		out.append({"id": str(n.id), "text": str(n.text).strip_edges().left(LONG), "x": float(n.get("x", 0.0)), "y": float(n.get("y", 0.0))})
		if out.size() >= MOST:
			break
	return out

static func put(rec: Dictionary, n: Dictionary) -> void:
	var list := notes(rec).filter(func(x): return x.id != str(n.get("id", "")))
	var at := notes(rec).map(func(x): return x.id).find(str(n.get("id", "")))
	if at >= 0:
		list.insert(at, n)
	else:
		list.append(n)
	rec["dm_notes"] = list
	rec["dm_notes"] = notes(rec)

static func drop(rec: Dictionary, id: String) -> void:
	rec["dm_notes"] = notes(rec).filter(func(x): return x.id != id)

static func new_id() -> String:
	return "nt%d%03d" % [Time.get_unix_time_from_system(), randi() % 1000]

static func hidden() -> bool:
	return DmDock.pref(HIDE, "0") == "1"

static func set_hidden(on: bool) -> void:
	DmDock.set_pref(HIDE, "1" if on else "0")

# The DM's own map, on the DM's device.
static func dm_here(mv) -> bool:
	if not mv.is_inside_tree() or mv.current().is_empty():
		return false
	var net = TableNet.running(mv.get_tree())
	return (net != null and net.role != "" and net.is_dm()) or TableNet.is_dm_profile(mv.ch)

# A square's spot on the map view (core: map_view.squares_at, the other way).
static func to_screen(mv, sq: Vector2) -> Vector2:
	var g: Array = mv._grid()
	return (sq * g[1] + g[0]) * mv._scale + mv._off

# The notes on the map, where they belong (each time the map is drawn). They're pictures only: the
# map's own input (map_view._down, _move, _up) takes a press on one, so a tool, the ruler, something
# being placed, two fingers, the wheel and a right-click work over a note as anywhere (Antigravity,
# 2026-12-14).
static func place(mv) -> void:
	var holder: Control = mv.get_node_or_null("DmNotes")
	var show := dm_here(mv) and not hidden()
	var list := notes(mv.current()) if show else []
	if list.is_empty():
		if holder != null:
			holder.name = "DmNotesGone"
			holder.queue_free()
		return
	if holder == null:
		holder = Control.new()
		holder.name = "DmNotes"
		K.full(holder)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.set_meta("cc_stay", true)  # the map's refresh keeps it
		mv.add_child(holder)
		mv.move_child(holder, mv._canvas.get_index() + 1)  # over the map, under the bar and the cards
	var sig := JSON.stringify([MP.map_file(mv.current()), list.map(func(x): return [x.id, x.text])])  # another map's notes may share an id
	if str(holder.get_meta("sig", "")) != sig:
		holder.set_meta("sig", sig)
		for c in holder.get_children():
			holder.remove_child(c)
			c.queue_free()
		for n in list:
			holder.add_child(_card(mv, n))
	var by := {}
	for n in list:
		by[n.id] = n
	for c in holder.get_children():
		var n: Dictionary = by.get(str(c.get_meta("note").id), {})
		if n.is_empty():
			continue
		c.set_meta("note", n)
		if c.get_meta("dragging", false):
			continue  # being dragged: where the finger is
		c.position = to_screen(mv, Vector2(n.x, n.y))

static func _card(mv, n: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var w := clampf(t.fb.get_string_size(str(n.text), HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * K.S)).x + 2 * K.S, 40 * K.S, 200 * K.S)
	var l := K.L(str(n.text), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	l.custom_minimum_size.x = w
	var card := K.P({"fill": Color(t.sheet.fill, 0.95), "radius": 8, "border": t.accent, "bw": 1.5, "shadow": true}, l, [9, 5, 9, 6])
	card.name = "Note_" + str(n.id)
	card.set_meta("note", n)
	# The map takes the press (at, drag, let_go): nothing in the card may catch it, or it goes to the
	# card's parents (the map view) and never reaches the map's canvas.
	mv._let_through(card)
	return card

static func _card_of(mv, id: String) -> Control:
	var holder: Node = mv.get_node_or_null("DmNotes")
	if holder == null or holder.is_queued_for_deletion():
		return null
	var c: Node = holder.get_node_or_null("Note_" + id)
	return c if c is Control and not c.is_queued_for_deletion() else null

const TIP := "Your note (only you see it): drag to move, tap to change"

# The note's card at a map-view point, the top one first, or null.
static func under(mv, p: Vector2) -> Control:
	var holder: Node = mv.get_node_or_null("DmNotes")
	if holder == null or holder.is_queued_for_deletion():
		return null
	for i in range(holder.get_child_count() - 1, -1, -1):
		var c: Control = holder.get_child(i)
		if not c.is_queued_for_deletion() and Rect2(c.position, c.size).has_point(p):
			return c
	return null

# The note under a press: its id (and it's taken hold of), or "".
static func at(mv, p: Vector2) -> String:
	var c := under(mv, p)
	if c == null:
		return ""
	c.set_meta("grab", p - c.position)
	c.set_meta("drag_at", c.position)
	return str(c.get_meta("note").id)

# Being dragged: it follows the finger.
static func drag(mv, id: String, p: Vector2) -> void:
	var c := _card_of(mv, id)
	if c != null:
		c.set_meta("dragging", true)
		c.position = p - (c.get_meta("grab", Vector2.ZERO) as Vector2)

# Let go: moved there, or a tap: its card.
static func let_go(mv, id: String, moved: bool) -> void:
	var c := _card_of(mv, id)
	if c == null:
		return
	c.remove_meta("dragging")
	if not moved:
		edit(mv, id)
		return
	var sq: Vector2 = mv.squares_at(c.position)
	var cur := notes(mv.current()).filter(func(x): return x.id == id)
	if cur.size():
		cur[0].x = snappedf(sq.x, 0.05)
		cur[0].y = snappedf(sq.y, 0.05)
		put(mv.current(), cur[0])
		c.set_meta("note", cur[0])
		mv._changed()
	mv._canvas.queue_redraw()

# A second finger came (the map zooms): the note goes back where it was.
static func cancel(mv, id: String) -> void:
	var c := _card_of(mv, id)
	if c != null:
		c.remove_meta("dragging")
		c.position = c.get_meta("drag_at", c.position)

# Its card: the words, Save, Cancel; an old one also Delete (with Undo) and Hide all my notes.
# id "": a new one at sq.
static func edit(mv, id: String, sq := Vector2.ZERO) -> void:
	var rec: Dictionary = mv.current()
	var t: Dictionary = mv.t
	var have := notes(rec).filter(func(x): return x.id == id)
	var n: Dictionary = have[0] if have.size() else {"id": new_id(), "text": "", "x": snappedf(sq.x, 0.05), "y": snappedf(sq.y, 0.05)}
	var v := K.VB(8, [K.L("A note" if have.is_empty() else "Your note", t.fh, 19, t.text),
		K.L("Only you see it: never on the players' maps.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	v.name = "NoteEdit"
	var box := K.field(LineEdit.new(), t, 15, 8)
	box.name = "NoteText"
	box.max_length = LONG
	box.text = str(n.text)
	box.placeholder_text = "Put 2 bandits and a witch in this room"
	v.add_child(box)
	var save := func():
		var s := box.text.strip_edges()
		if s == "":
			if have.size():
				drop(mv.current(), id)  # the map shown now: the host's copy may have replaced the record
		else:
			if have.is_empty() and notes(mv.current()).size() >= MOST:
				mv._close_pop()
				mv.map_note("That's %d notes on this map: the most." % MOST, Callable(), 4.0)
				return
			n.text = s.left(LONG)
			put(mv.current(), n)
		mv._changed()
		mv._close_pop()
		mv._canvas.queue_redraw()
	box.text_submitted.connect(func(_s): save.call())
	var btn := func(text: String, main: bool, fn: Callable) -> Control:
		var b := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 10, "border": t.accent if main else t.text2, "bw": 1.5},
			K.L(text, t.fb, 15, t.bg.fill2 if main else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
		b.name = "Btn" + text.replace(" ", "")
		K.on_tap(b, fn)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		return b
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_END
	row.add_theme_constant_override("h_separation", int(8 * K.S))
	row.add_theme_constant_override("v_separation", int(6 * K.S))
	if have.size():
		row.add_child(btn.call("Hide all my notes", false, func():
			set_hidden(true)
			mv._close_pop()
			mv._canvas.queue_redraw()
			mv.map_note("Your notes are hidden. The Note tool (in Tools) shows them again.", func():
				set_hidden(false)
				mv._canvas.queue_redraw(), 6.0)))
		row.add_child(btn.call("Delete", false, func():
			var was: Dictionary = n.duplicate()
			drop(mv.current(), id)
			mv._changed()
			mv._close_pop()
			mv._canvas.queue_redraw()
			mv.map_note("The note is deleted.", func():
				put(mv.current(), was)  # the note's Undo goes with another map (map_view._refresh_body)
				mv._changed()
				mv._canvas.queue_redraw(), 6.0)))
	row.add_child(btn.call("Cancel", false, func(): mv._close_pop()))
	row.add_child(btn.call("Save", true, save))
	v.add_child(row)
	var at: Vector2 = to_screen(mv, Vector2(n.x, n.y)) / K.S + Vector2(12, 12)
	at.x = clampf(at.x, 12.0, maxf(12.0, mv.size.x / K.S - 340))
	at.y = clampf(at.y, 52.0, maxf(52.0, mv.size.y / K.S - 220))
	mv._pop(v, at, 220.0)
	box.grab_focus.call_deferred()
