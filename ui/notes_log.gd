# The DM's list of the notes passed at the table (the user, 2026-12-08: "the DM would be notified that
# notes are being passed, and then it's a click from them to read them, but often the DM won't").
# Down the right edge, where History opens (one of them at a time). Newest first: who to whom, when,
# by which familiar; a player's note to someone else stays hidden until the DM taps it. Write a
# note from here, to everyone (it opens at once on every screen) or to one player. On top of them the
# DM's handouts (ui/handout_list.gd; the user's pick B, 2026-12-25), which are made ready at home too:
# off a table the drawer opens with only those.
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Fam := preload("res://ui/familiars.gd")

static func toggle(mv) -> void:
	var have = mv.get_node_or_null("NotesLog")
	if have != null:
		have.name = "NotesLogClosing"
		have.queue_free()
		return
	var net = TableNet.get_net(mv.get_tree())
	if mv.get_node_or_null("RewardsLog") != null:
		load("res://ui/rewards_log.gd").toggle(mv)  # one drawer at a time
	if mv.get_node_or_null("LootPage") != null:
		load("res://ui/loot_page.gd").toggle(mv)  # the loot tables too: one page at a time
	if mv.get_node_or_null("DisplayPage") != null:
		load("res://ui/display_page.gd").toggle(mv)  # nor the table display
	if mv.get_node_or_null("NpcPage") != null:
		load("res://ui/npc_page.gd").toggle(mv)  # and the NPCs
	var log_ = mv.get_node_or_null("CombatLog")
	if log_ != null:
		load("res://ui/combat_log.gd").toggle(mv)  # one drawer at a time
	var t: Dictionary = mv.t
	var dim := Control.new()
	dim.name = "NotesLog"
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := minf(380 * K.S, maxf(280 * K.S, mv.size.x * 0.45))
	var top := 52.0 * K.S
	var inner := K.VB(6)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	var card := K.P(t.sheet, sc, [14, 10, 10, 10])
	var place := func():
		var col: Rect2 = mv.column_rect() if mv.has_method("column_rect") else Rect2()
		var right: float = col.position.x - 8 * K.S if col.size.x > 0 and col.position.x > mv.size.x / 2.0 else mv.size.x
		card.position = Vector2(right - w, top)
		card.size = Vector2(w, mv.drawer_foot(right - w, right) - top)
	place.call()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.add_child(card)
	mv.add_child(dim)
	var fill := func():
		if is_instance_valid(inner):
			_fill(mv, inner, net)
	fill.call()
	dim.set_meta("fill", fill)  # ui/handout_list.gd redraw
	net.notes_changed.connect(fill)
	net.handouts_changed.connect(fill)
	var was := [str(net.role)]
	var role := func():  # a table opened or ended under it: the notes part comes or goes
		if str(net.role) != was[0]:
			was[0] = str(net.role)
			fill.call()
	net.changed.connect(role)
	mv.resized.connect(place)
	mv.strip_moved.connect(place)
	dim.tree_exiting.connect(func():
		if is_instance_valid(net) and net.notes_changed.is_connected(fill):
			net.notes_changed.disconnect(fill)
			net.handouts_changed.disconnect(fill)
			net.changed.disconnect(role)
		for sig in [mv.resized, mv.strip_moved]:
			if sig.is_connected(place):
				sig.disconnect(place))

static func _fill(mv, v: VBoxContainer, net) -> void:
	var t: Dictionary = mv.t
	for c in v.get_children():
		c.queue_free()
	var close := K.L("✕", t.fb, 16, t.text2)
	K.on_tap(close, func():
		toggle(mv)
		mv._rebuild_bar())
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	var table: bool = net.role != ""
	v.add_child(K.HB(8, [K.expand(K.L("Notes", t.fh, 19, t.accent)), close]))
	load("res://ui/handout_list.gd").dm_section(mv, v, net)
	if not table:
		return  # at home: nobody to pass a note to
	v.add_child(K.gap(4))
	v.add_child(K.L("Notes passed tonight", t.fh, 17, t.accent))
	var write := func(to: String):
		load("res://ui/note_write.gd").open(mv.get_tree(), net, to)
	var all: Control = mv._chip(K.L("To everyone", t.fb, 13, t.bg.fill2), write.bind("all"), true)
	all.name = "ToEveryone"
	var one: Control = mv._chip(K.L("To one player", t.fb, 13, t.text), write.bind(""))
	v.add_child(K.HB(8, [all, one, K.expand(K.gap(0))]))
	v.add_child(K.L("Yours to everyone opens at once on every screen.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if net.notes.is_empty():
		v.add_child(K.L("None yet. When players pass notes by familiar, they show here: tap one to read it.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var list: Array = net.notes.duplicate()
	list.reverse()
	for x in list:
		v.add_child(_row(mv, x, net))

static func _row(mv, x: Dictionary, net) -> Control:
	var t: Dictionary = mv.t
	var from := "You" if x.get("mine", false) else str(x.get("from", "?"))
	var to := str(x.get("to_name", ""))
	if to == "" or to == "?":
		to = net.note_to_name(str(x.get("to", "")))
	if not x.get("copy", false) and not x.get("mine", false):
		to = "you" if str(x.get("to", "")) != "all" else "everyone"
	var hidden: bool = x.get("copy", false) and not x.get("read", false)
	var info := K.VB(2, [K.L("%s → %s" % [from, to], t.fb, 15, t.text),
		K.L("%s · by %s" % [load("res://ui/familiar_note.gd").clock(float(x.get("at", 0))), str(x.get("fam", "raven"))], t.fb, 12, t.text2)])
	if not hidden:
		info.add_child(K.L(str(x.get("text", "")), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var right := K.L("Tap to read" if hidden else "", t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_RIGHT)
	var p := K.P({"fill": Color(t.accent, 0.08 if hidden else 0.03), "radius": 10, "border": Color(t.accent, 0.45 if hidden else 0.15), "bw": 1.0},
		K.HB(8, [K.expand(info), K.center_v(right)]), [10, 6, 10, 6])
	p.name = "Note " + str(x.get("id", ""))
	if hidden:
		K.on_tap(p, func(): net.note_read(str(x.get("id", ""))))  # PASS: a drag still scrolls the list
	return p
