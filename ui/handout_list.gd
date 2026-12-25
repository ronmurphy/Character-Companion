# The two lists of handouts (core/handouts.gd; the user's picks, 2026-12-25):
#   the DM's, on top of Notes (ui/notes_log.gd; B of mockups/shots/app/handout-dm-options.jpg): made
#   ready ahead with + Picture and + Letter, then Show at the right moment. Each row says who has been
#   shown it and how many opened it. A tap on a row changes it (ui/handout_edit.gd);
#   the player's, on the sheet's Notes tab: everything they were shown, newest first, to look at again.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Handouts := preload("res://core/handouts.gd")
const View := preload("res://ui/handout_view.gd")
const TableNet := preload("res://core/table_net.gd")

const INK := Color(0.243, 0.165, 0.094)
const PARCH := Color(0.925, 0.87, 0.737)

# A small picture of it: the picture, or a scrap of parchment with the letter's first words.
static func thumb(h: Dictionary, sz: Vector2) -> Control:
	var box: PanelContainer
	if str(h.get("kind", "")) == "picture":
		var tr := TextureRect.new()
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box = K.P({"fill": Color(0.5, 0.5, 0.5, 0.18), "radius": 5}, tr, 0)
		box.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		# Read once it's in the tree, each a moment after the last: a long list opens at once.
		if Handouts.path_of(h) != "":
			tr.ready.connect(func():
				tr.create_tween().tween_callback(func(): tr.texture = Handouts.texture(h, 256)).set_delay(0.01 + 0.03 * (tr.get_instance_id() % 7)))
	else:
		var words := str(h.get("text", "")).left(80)
		var lora: Font = load("res://fonts/Lora.ttf")
		var fs := int(8 * K.S)
		box = K.P({"fill": PARCH, "radius": 4}, K.drawn(Vector2.ZERO, func(c: Control):
			c.draw_multiline_string(lora, Vector2(0, lora.get_ascent(fs)), words, HORIZONTAL_ALIGNMENT_LEFT, c.size.x, fs, maxi(1, int(c.size.y / lora.get_height(fs))), INK)), 5)
	box.custom_minimum_size = sz * K.S
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box

static func pill(t: Dictionary, text: String, fn: Callable, filled := false) -> Control:
	var p := K.P({"fill": t.accent if filled else Color(t.accent, 0.1), "radius": 15, "border": Color(t.accent, 0.8), "bw": 1.2},
		K.L(text, t.fb, 13, t.bg.fill2 if filled else t.accent, HORIZONTAL_ALIGNMENT_CENTER), [11, 6, 11, 6])
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP  # a button in a row that takes taps itself
	return p

# ---------- the DM's ----------

# The windows that change the list (ui/handout_edit.gd) can outlast the map under them (the tablet
# turned, the DM went back): saved all the same, and the drawer drawn again if it's still there.
static func kept(map: WeakRef, on_save: Callable, c: Dictionary) -> void:
	keep(c, on_save)
	redraw(map)

# The screen that opened it saves; when that screen is gone (a turned phone builds the sheet again),
# the character is written straight to the device (the review, 2026-12-25).
static func keep(c: Dictionary, saved: Callable) -> void:
	if saved.is_valid():
		saved.call()
	else:
		TableNet.keep_char(c)

static func redraw(map: WeakRef) -> void:
	var mv = map.get_ref()
	var d: Node = mv.get_node_or_null("NotesLog") if mv != null else null
	if d != null:
		(d.get_meta("fill") as Callable).call()

# On top of the Notes drawer.
static func dm_section(mv, v: Control, net) -> void:
	var t: Dictionary = mv.t
	var save := kept.bind(weakref(mv), mv.on_save, mv.ch)
	var edit := func(h: Dictionary, kind: String):
		load("res://ui/handout_edit.gd").open(mv, net, h, kind, save)
	var pic := pill(t, "+ Picture", func(): load("res://ui/handout_edit.gd").pick(mv, net, save))
	pic.name = "AddPicture"
	var let_ := pill(t, "+ Letter", edit.bind({}, "letter"))
	let_.name = "AddLetter"
	v.add_child(K.HB(6, [K.expand(K.center_v(K.L("Handouts", t.fh, 17, t.accent))), pic, let_]))
	var list: Array = Handouts.dm_list(mv.ch).duplicate()
	if list.is_empty():
		v.add_child(K.L("Make a letter or a picture ready here, then show it to the players at the right moment.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	list.reverse()  # the last one made first
	for h in list:
		if h is Dictionary:
			v.add_child(_dm_row(mv, h, net, edit))

static func _dm_row(mv, h: Dictionary, net, edit: Callable) -> Control:
	var t: Dictionary = mv.t
	var shown: bool = h.get("shown") is Array and h.shown.size() > 0
	var st := K.L(Handouts.status(h), t.fb, 12, t.success if shown else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	st.name = "Status"
	var show := pill(t, "Show  ›", func(): load("res://ui/handout_edit.gd").show_to(mv, net, h, redraw.bind(weakref(mv))), not shown)
	show.name = "Show"
	var row := K.P({"fill": Color(t.accent, 0.05), "radius": 10, "border": Color(t.accent, 0.25), "bw": 1.0},
		K.HB(10, [thumb(h, Vector2(44, 52)), K.expand(K.center_v(K.VB(2, [K.L(Handouts.name_of(h), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), st]))), show]), [8, 7, 8, 7])
	row.name = "Handout " + str(h.get("id", ""))
	K.on_tap(row, edit.bind(h, str(h.get("kind", "letter"))))  # PASS: a drag still scrolls the list
	return row

# ---------- the player's ----------

# On the Notes tab, over the pages; nothing before the first one came. saved: keeps the character.
static func player_section(c: Dictionary, t: Dictionary, tree: SceneTree, saved: Callable, again: Callable) -> Control:
	var list := Handouts.list(c)
	if list.is_empty():
		return null
	var v := K.VB(8, [K.L("Handouts", t.fh, 18, t.accent), K.L("What the DM has shown you. Tap one to look again.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	for h in list:
		if not (h is Dictionary):
			continue
		var fresh: bool = h.get("seen", false) != true
		var words := K.VB(2, [K.L(Handouts.name_of(h), t.fh, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			K.L(("New · " if fresh else "") + "%s · from %s" % [Handouts.day(float(h.get("at", 0))), str(h.get("from", "the DM"))], t.fb, 12, t.accent if fresh else t.text2)])
		var text := str(h.get("text", "")).replace("\n", " ")
		if text != "" and str(h.get("title", "")) != "":
			words.add_child(K.L(text if text.length() <= 80 else text.left(79).strip_edges() + "…", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var row := K.P({"fill": Color(t.accent, 0.06), "radius": 12, "border": Color(t.accent, 0.7 if fresh else 0.3), "bw": 1.0}, K.HB(12, [thumb(h, Vector2(58, 64)), K.expand(K.center_v(words))]), [10, 9, 12, 9])
		row.name = "Handout " + str(h.get("id", ""))
		K.on_tap(row, func():
			var net = TableNet.running(tree)
			var kept_ := func():
				keep(c, saved)
				if again.is_valid():
					again.call()
				elif net != null:
					net.handouts_changed.emit()  # the sheet built since
			View.open(tree, h, c, {"net": net if net != null and net.role != "" and is_same(net.ch, c) else null, "saved": kept_, "remove": func():
				Handouts.remove(c, str(h.get("id", "")))
				kept_.call()}))
		v.add_child(row)
	var box := K.P(t.card, v, [14, 12, 14, 12])
	box.name = "Handouts"
	return box
