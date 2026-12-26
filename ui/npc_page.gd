# The DM's NPCs for this map (my pick A of mockups/shots/app/npc-list-options.jpg, from the user's
# idea as a DM, 2026-12-13: "linked tables = encounter, loot, npc, etc. … the information tables
# specific to the map or campaign"): NPCs on Prep's rail (in ••• otherwise) opens this page beside
# the rail, as Loot does. Each NPC: a name, who they are, a stat block from the free rules, Friendly,
# Indifferent or Hostile, what the players call them, and the DM's notes. Put on the map places
# their token, named as the players know them; a tap on it shows the rest on the DM's card
# (ui/dm_card.gd npc_box). Kept with the map (core/map_prep.gd), never sent.
extends RefCounted

const K := preload("res://ui/kit.gd")
const MapPrep := preload("res://core/map_prep.gd")
const MP := preload("res://core/map_photo.gd")
const Monsters := preload("res://core/monsters.gd")

const MOOD_WORDS := {"friendly": "Friendly", "indifferent": "Indifferent", "hostile": "Hostile"}

static func mood_color(t: Dictionary, mood: String) -> Color:
	return {"friendly": t.success, "hostile": t.danger}.get(mood, t.text2)

static func is_open(mv) -> bool:
	return mv.get_node_or_null("NpcPage") != null

# sel: the NPC to show ("" the first).
static func toggle(mv, sel := "") -> void:
	var have = mv.get_node_or_null("NpcPage")
	if have != null:
		_commit(mv)  # what's being typed counts
		have.name = "NpcPageClosing"
		have.queue_free()
		return
	for other in [["DisplayPage", "res://ui/display_page.gd"], ["NotesLog", "res://ui/notes_log.gd"], ["CombatLog", "res://ui/combat_log.gd"], ["RewardsLog", "res://ui/rewards_log.gd"], ["LootPage", "res://ui/loot_page.gd"]]:
		if mv.get_node_or_null(other[0]) != null:
			load(other[1]).toggle(mv)  # one page at a time
	var t: Dictionary = mv.t
	var dim := Control.new()
	dim.name = "NpcPage"
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner := K.VB(8)
	inner.name = "NpcInner"
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	sc.add_child(inner)
	var card := K.P(t.sheet, sc, [16, 12, 12, 12])
	card.name = "NpcCard"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.add_child(card)
	mv.add_child(dim)
	var place := func():
		if not is_instance_valid(card):
			return
		var x: float = mv._left_x()
		var top: float = mv._dock_top()
		var w := minf(600 * K.S, mv.size.x - x - 12 * K.S)
		var sz := Vector2(w, maxf(120 * K.S, mv.size.y - top - 12 * K.S))
		var was_wide := _wide(card)
		card.position = Vector2(x, top)
		card.custom_minimum_size = sz
		card.size = sz
		if _wide(card) != was_wide:
			(func(): fill(mv)).call_deferred()  # one column or two, as it now fits
	place.call()
	mv.resized.connect(place)
	mv.rail_moved.connect(place)
	dim.tree_exiting.connect(func():
		if mv.resized.is_connected(place):
			mv.resized.disconnect(place)
		if mv.rail_moved.is_connected(place):
			mv.rail_moved.disconnect(place))
	var first: Array = MapPrep.npcs(mv.current())
	dim.set_meta("sel", sel if sel != "" else (str(first[0].id) if first.size() else ""))
	fill(mv)

# The list beside the NPC's card when there's room for both, else above it.
static func _wide(card: Control) -> bool:
	return card.size.x >= 500 * K.S

# The map shown changed under it: that map's NPCs, or shut (no map, or not the DM any more).
static func follow(mv) -> void:
	var dim = mv.get_node_or_null("NpcPage")
	if dim == null:
		return
	if mv.current().is_empty() or not mv._dm_here():
		toggle(mv)
		mv._rebuild_bar.call_deferred()
	elif str(dim.get_meta("file", "")) != MP.map_file(mv.current()):
		_commit(mv)  # what was being typed goes on the map it was typed for (the review, 2026-12-15)
		dim.set_meta("sel", "")
		dim.set_meta("commit", Callable())
		fill(mv)

# The DM's record of a map by its file: the one shown, else from the maps list ({} if gone).
static func _rec_of(mv, file: String) -> Dictionary:
	if MP.map_file(mv.current()) == file:
		return mv.current()
	for r in mv.ch.get("maps", []) if mv.ch is Dictionary and mv.ch.get("maps") is Array else []:
		if r is Dictionary and MP.map_file(r) == file:
			return r
	return {}

# What's typed in the boxes, saved (a name, a line, what the players call them, the notes): each
# box saves when it's left, and this before a button acts or the page shuts.
static func _commit(mv) -> void:
	var dim = mv.get_node_or_null("NpcPage")
	if dim == null:
		return
	var fn = dim.get_meta("commit", Callable())
	if fn is Callable and fn.is_valid():
		fn.call()

# Drawn again after each change.
static func fill(mv) -> void:
	var dim = mv.get_node_or_null("NpcPage")
	if dim == null:
		return
	var v: VBoxContainer = dim.find_child("NpcInner", true, false)
	var card: Control = dim.find_child("NpcCard", true, false)
	if v == null:
		return
	dim.set_meta("commit", Callable())
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var t: Dictionary = mv.t
	var rec: Dictionary = mv.current()
	dim.set_meta("file", MP.map_file(rec))
	var list := MapPrep.npcs(rec)
	var sel := str(dim.get_meta("sel", ""))
	if MapPrep.npc(rec, sel).is_empty():
		sel = str(list[0].id) if list.size() else ""
		dim.set_meta("sel", sel)
	var redo := func(): (func(): fill(mv)).call_deferred()
	var save := func():
		mv._changed()
		redo.call()
	var close := K.L("✕", t.fb, 16, t.text2)
	close.name = "NpcClose"
	K.on_tap(close, func():
		toggle(mv)
		mv._rebuild_bar())
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(K.HB(8, [K.expand(K.L("NPCs on this map", t.fh, 19, t.accent)), close]))
	# The list: one row each, + An NPC under it.
	var rows := K.VB(6)
	rows.name = "NpcList"
	for n in list:
		rows.add_child(_row(mv, n, n.id == sel, func():
			_commit(mv)
			dim.set_meta("sel", str(n.id))
			redo.call()))
	var add: Control = mv._chip(K.L("+ An NPC", t.fb, 13, t.accent), func():
		_commit(mv)
		if MapPrep.npcs(mv.current()).size() >= MapPrep.NPC_MOST:
			mv.map_note("That's %d NPCs on this map: the most." % MapPrep.NPC_MOST, Callable(), 4.0)
			return
		var nn := MapPrep.new_npc(mv.current(), Monsters.table_year())
		MapPrep.put_npc(mv.current(), nn)
		dim.set_meta("sel", str(nn.id))
		save.call())
	add.name = "NpcNew"
	rows.add_child(add)
	if sel == "":
		v.add_child(K.L("The people the party meets here: a name, who they are, a stat block from the free rules, Friendly, Indifferent or Hostile, and your notes. Only you see this list; the players see the name on the token. Make one with + An NPC.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		v.add_child(K.HB(0, [_detach(add), K.expand(K.gap(0))]))
		rows.queue_free()
		return
	var ed := _editor(mv, MapPrep.npc(rec, sel), save, redo)
	if card != null and _wide(card):
		rows.custom_minimum_size.x = 190 * K.S
		var body := K.HB(14, [rows, K.expand(ed)])
		body.alignment = BoxContainer.ALIGNMENT_BEGIN
		rows.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		ed.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		v.add_child(body)
	else:
		v.add_child(rows)
		v.add_child(K.gap(0, 2))
		v.add_child(ed)

static func _detach(c: Control) -> Control:
	if c.get_parent() != null:
		c.get_parent().remove_child(c)
	return c

# A stat block's picture in a ring of the NPC's mood (its letter when it has none).
static func pic(mv, key: String, mood: String, sz: float) -> Control:
	var t: Dictionary = mv.t
	var tex: Texture2D = mv.monster_pic(key)
	var ring := mood_color(t, mood)
	var c := K.drawn(Vector2(sz, sz), func(c: Control):
		var r := c.size.x / 2.0
		var mid := c.size / 2.0
		if tex != null:
			var pts := K.frame_points("circle", mid, r - 1.0 * K.S)
			var uvs := PackedVector2Array()
			for q in pts:
				uvs.append(Vector2(0.5, 0.5) + (q - mid) / (2.0 * r))
			c.draw_colored_polygon(pts, Color.WHITE, uvs, tex)
		else:
			c.draw_circle(mid, r - 1.0 * K.S, Color(t.accent, 0.22))
		c.draw_arc(mid, r - 1.2 * K.S, 0, TAU, 40, ring, 2.2 * K.S, true))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.name = "NpcPic"
	return c

# One row of the list: the picture, the name, who they are; a tap shows their card.
static func _row(mv, n: Dictionary, on: bool, fn: Callable) -> Control:
	var t: Dictionary = mv.t
	var nm := K.L(str(n.name) if str(n.name) != "" else "(no name)", t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	nm.name = "NpcRowName"
	var who := K.L(str(n.who) if str(n.who) != "" else MV_name(str(n.key)), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	who.name = "NpcRowWho"
	var words := K.VB(0, [nm, who])
	var row := K.P({"fill": Color(t.accent, 0.22) if on else Color(t.text, 0.04), "radius": 10, "border": t.accent if on else Color(t.text, 0.1), "bw": 1.0},
		K.HB(8, [K.center_v(pic(mv, str(n.key), str(n.mood), 34)), K.expand(words)]), [6, 4, 8, 4])
	row.name = "NpcRow_" + str(n.id)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(row, fn)
	return row

static func MV_name(key: String) -> String:
	var n := str(Monsters.stats(key).get("name", ""))
	return n if n != "" else key.replace("-", " ").capitalize()

# A stat block's line: "Commoner · HP 4 · AC 10".
static func block_line(key: String, year: String) -> String:
	var st := Monsters.stats(key, year)
	if st.is_empty():
		return MV_name(key)
	return "%s · HP %d · AC %d" % [str(st.get("name", MV_name(key))), int(st.get("hp", 0)), int(st.get("ac", 0))]

# The people stat blocks of a year (humanoids, the DM's own too), weakest first.
static func blocks(year: String) -> Array:
	var out := []
	var all: Dictionary = Monsters.all(year)
	for key in all:
		var st = all[key]
		if st is Dictionary and str(st.get("type", "")).to_lower().begins_with("humanoid"):
			out.append({"key": str(key), "name": str(st.get("name", key)), "cr": float(st.get("cr", 0))})
	out.sort_custom(func(a, b): return a.name < b.name if a.cr == b.cr else a.cr < b.cr)
	return out

# Any creature of a year whose name has the words typed (at most 24), by name.
const FIND_MOST := 24
static func find_blocks(year: String, text: String) -> Array:
	var q := text.strip_edges().to_lower()
	var out := []
	var all: Dictionary = Monsters.all(year)
	for key in all:
		var st = all[key]
		if st is Dictionary and str(st.get("name", key)).to_lower().contains(q):
			out.append({"key": str(key), "name": str(st.get("name", key)), "cr": float(st.get("cr", 0))})
	out.sort_custom(func(a, b): return a.name < b.name)
	return out.slice(0, FIND_MOST)

# The NPC's card on the page.
static func _editor(mv, n: Dictionary, save: Callable, redo: Callable) -> Control:
	var t: Dictionary = mv.t
	var dim = mv.get_node_or_null("NpcPage")
	var id := str(n.id)
	var file := MP.map_file(mv.current())
	var v := K.VB(8)
	v.name = "NpcEditor"
	# The boxes.
	var nm := K.field(LineEdit.new(), t, 15, 8)
	nm.name = "NpcName"
	nm.text = str(n.name)
	nm.placeholder_text = "Their name"
	nm.max_length = 40
	var who := K.field(LineEdit.new(), t, 14, 8)
	who.name = "NpcWho"
	who.text = str(n.who)
	who.placeholder_text = "Who they are (Innkeeper, the Rusty Flagon)"
	who.max_length = 80
	var shown := K.field(LineEdit.new(), t, 14, 8)
	shown.name = "NpcShown"
	shown.text = str(n.shown)
	shown.placeholder_text = "Their name (%s), or what they're called (The innkeeper)" % (str(n.name) if str(n.name) != "" else "Mara")
	shown.max_length = 40
	var notes := TextEdit.new()
	notes.name = "NpcNotes"
	notes.text = str(n.notes)
	notes.placeholder_text = "Your notes: what they know, what they want, what they'll say"
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.custom_minimum_size.y = 96 * K.S
	notes.scroll_fit_content_height = true
	_style(notes, t)
	# Saved when a box is left, and before any button acts (the commit): only into the map it was
	# made for (another may show now), and only when the NPC is still there (deleted: nothing).
	var commit := func():
		var rec: Dictionary = _rec_of(mv, file)  # the map it was typed for, even when another shows now
		if rec.is_empty():
			return
		var cur := MapPrep.npc(rec, id)
		if cur.is_empty() or not is_instance_valid(nm):
			return
		var was := str(cur)
		var new_name := nm.text.strip_edges().left(40)
		if new_name != "":
			cur.name = new_name
		cur.who = who.text.strip_edges().left(80)
		cur.shown = shown.text.strip_edges().left(40)
		cur.notes = notes.text.left(2000)
		if str(cur) == was:
			return
		var old_shown := MapPrep.shown_name(MapPrep.npc(rec, id))
		MapPrep.put_npc(rec, cur)
		# Their token on the map takes the new name the players know (a token the DM renamed itself
		# keeps the DM's name).
		var at := MapPrep.npc_token(rec, id)
		if at >= 0 and str(rec.tokens[at].get("name", "")) == old_shown and MapPrep.shown_name(cur) != old_shown:
			rec.tokens[at]["name"] = MapPrep.shown_name(cur)
		mv._changed()
		# The list's row says it at once (no redraw: a tap that moved the focus here still lands).
		var row = dim.find_child("NpcRow_" + id, true, false) if dim != null else null
		if row != null:
			row.find_child("NpcRowName", true, false).text = str(cur.name)
			row.find_child("NpcRowWho", true, false).text = str(cur.who) if str(cur.who) != "" else MV_name(str(cur.key))
	if dim != null:
		dim.set_meta("commit", commit)
	for le in [nm, who, shown]:
		le.text_submitted.connect(func(_s): commit.call())
		le.focus_exited.connect(commit)
	notes.focus_exited.connect(commit)
	# A name from the app's own list (none on this map has it).
	var again: Control = mv._chip(K.L("A name", t.fb, 12, t.text2), func():
		var got := MapPrep.npc_name(mv.current())
		if got == "":
			mv.map_note("Every name on the list is taken on this map: type one.", Callable(), 4.0)
			return
		nm.text = got
		commit.call()
		redo.call())
	again.name = "NpcAName"
	again.tooltip_text = "A name from the app's own list, one no one on this map has"
	v.add_child(K.HB(6, [K.expand(nm), K.center_v(again)]))
	v.add_child(who)
	# The stat block: a tap shows the people of the free rules to pick from.
	v.add_child(K.L("STAT BLOCK", t.fb, 11, t.text2))
	var year := str(n.ed) if str(n.ed) != "" else Monsters.table_year()
	var open_list: bool = dim != null and dim.get_meta("blocks_open", "") == id
	var blk := K.HB(8, [K.center_v(pic(mv, str(n.key), "", 26)), K.center_v(K.L(block_line(str(n.key), year), t.fb, 14, t.text)),
		K.center_v(K.L("▴" if open_list else "▾", t.fb, 12, t.text2))])
	var blk_chip: Control = mv._chip(blk, func():
		commit.call()
		if dim != null:
			dim.set_meta("blocks_open", "" if open_list else id)
		redo.call())
	blk_chip.name = "NpcBlock"
	blk_chip.tooltip_text = "Their stat block: the free rules' people (Commoner, Noble, Guard, Spy…)"
	v.add_child(K.HB(0, [blk_chip, K.expand(K.gap(0))]))
	if open_list:
		# The people first; a name typed finds any creature of the year (a dragon in disguise).
		var find := K.field(LineEdit.new(), t, 13, 6)
		find.name = "NpcBlockFind"
		find.placeholder_text = "Any creature: type its name (Dragon, Hag, Wolf…)"
		v.add_child(find)
		var flow := HFlowContainer.new()
		flow.name = "NpcBlocks"
		flow.add_theme_constant_override("h_separation", int(6 * K.S))
		flow.add_theme_constant_override("v_separation", int(6 * K.S))
		var pick_block := func(key: String):
			commit.call()
			var cur := MapPrep.npc(mv.current(), id)
			if cur.is_empty():
				return
			cur.key = key
			cur.ed = year
			MapPrep.put_npc(mv.current(), cur)
			# Their token on the map takes it too, with the new stat block's hit points.
			var at := MapPrep.npc_token(mv.current(), id)
			if at >= 0:
				var tk: Dictionary = mv.current().tokens[at]
				tk["art"] = key
				tk["ed"] = year
				# Set, not erased: a key that's gone isn't sent, and the host would keep the old ones.
				var hp := maxi(1, int(Monsters.stats(key, year).get("hp", 1)))
				tk["hp"] = hp
				tk["hp_max"] = hp
			if dim != null:
				dim.set_meta("blocks_open", "")
			save.call()
		var show := func(text: String):
			for c in flow.get_children():
				flow.remove_child(c)
				c.queue_free()
			var list := blocks(year) if text.strip_edges().length() < 2 else find_blocks(year, text)
			if list.is_empty():
				flow.add_child(K.L("No creature by that name in the %s rules." % year, t.fb, 12, t.text2))
			for b in list:
				var on: bool = b.key == str(n.key)
				var c: Control = mv._chip(K.HB(6, [K.center_v(pic(mv, b.key, "", 22)), K.center_v(K.L(b.name, t.fb, 12, t.bg.fill2 if on else t.text))]), pick_block.bind(b.key), on)
				c.name = "NpcBlock_" + b.key
				flow.add_child(c)
		find.text_changed.connect(show)
		show.call("")
		v.add_child(flow)
	# Their mood: Friendly, Indifferent or Hostile (the free rules' words for an NPC's attitude).
	var moods := K.HB(6)
	moods.name = "NpcMoods"
	for m in MapPrep.MOODS:
		var on: bool = str(n.mood) == m
		var col := mood_color(t, m)
		var lab := K.L(MOOD_WORDS[m], t.fb, 12, col if on else t.text)
		var mc := K.P({"fill": Color(col, 0.18) if on else Color(t.text, 0.06), "radius": 13, "border": col if on else Color(t.text, 0.12), "bw": 1.2 if on else 1.0}, lab, [12, 4, 12, 4])
		mc.name = "NpcMood_" + m
		mc.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(mc, func():
			commit.call()
			var cur := MapPrep.npc(mv.current(), id)
			if cur.is_empty() or cur.mood == m:
				return
			cur.mood = m
			MapPrep.put_npc(mv.current(), cur)
			save.call())
		moods.add_child(mc)
	v.add_child(moods)
	v.add_child(K.L("WHAT THE PLAYERS SEE ON THE TOKEN", t.fb, 11, t.text2))
	v.add_child(shown)
	v.add_child(notes)
	# Put on the map, or find them there.
	var at := MapPrep.npc_token(mv.current(), id)
	var put: Control
	if at < 0:
		put = mv._chip(K.L("Put on the map", t.fb, 14, t.bg.fill2), func():
			commit.call()
			var cur := MapPrep.npc(mv.current(), id)
			if cur.is_empty() or MapPrep.npc_token(mv.current(), id) >= 0:
				return
			if MapPrep.shown_name(cur) == "":
				mv.map_note("Give them a name first.", Callable(), 3.0)
				return
			put_on_map(mv, cur)
			redo.call(), true)
		put.name = "NpcPut"
	else:
		put = mv._chip(K.L("Off the map", t.fb, 14, t.text), func():
			commit.call()
			var i := MapPrep.npc_token(mv.current(), id)
			if i < 0:
				return
			mv.remove_token(i)
			redo.call())
		put.name = "NpcOff"
		put.tooltip_text = "Take their token off the map (they stay on this list)"
	var del := K.L("Delete", t.fb, 12, t.text2)
	del.name = "NpcDelete"
	del.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(del, func():
		commit.call()  # what's typed counts: its Undo brings it back as it was
		var was := MapPrep.npc(mv.current(), id)
		if was.is_empty():
			return  # a second tap before it's drawn again: its Undo stays the real one
		MapPrep.drop_npc(mv.current(), id)
		save.call()
		mv.map_note("%s deleted from the list%s." % [str(was.name) if str(was.name) != "" else "The NPC", " (their token stays on the map)" if MapPrep.npc_token(mv.current(), id) >= 0 else ""], func():
			MapPrep.put_npc(mv.current(), was)
			mv._changed()
			fill(mv), 6.0))
	var where := K.L("On the map: a tap on their token shows this on your card." if at >= 0 else "Not on the map yet.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	where.name = "NpcWhere"
	v.add_child(K.gap(0, 2))
	v.add_child(K.HB(8, [put, K.expand(K.center_v(where)), K.center_v(del)]))
	return v

# Their token, on the next free square in the middle of the map that shows beside the page.
static func put_on_map(mv, n: Dictionary) -> void:
	var card = mv.find_child("NpcCard", true, false)
	var mid: Vector2 = mv.size / 2.0
	if card != null and card.is_visible_in_tree():
		var right: float = card.position.x + card.size.x
		if mv.size.x - right > 80 * K.S:
			mid.x = (right + mv.size.x) / 2.0
	var g: Dictionary = mv.current().get("grid", {}) if mv.current().get("grid") is Dictionary else {}
	var sq: Vector2i = mv._square_at(mid)
	if int(g.get("across", 0)) > 0:
		sq.x = clampi(sq.x, 0, int(g.across) - 1)
	if int(g.get("down", 0)) > 0:
		sq.y = clampi(sq.y, 0, int(g.down) - 1)
	mv._place_at = sq
	mv._place_token(str(n.key), str(n.ed), {"name": MapPrep.shown_name(n), "npc": str(n.id)})
	if is_open(mv):
		# Its card would open over the page (the DM's card docks where the page is): the page stays
		# in front, and a tap on the token opens the card (seen in the render, 2026-12-15).
		mv._sel = -1
		mv._show_token_bar()
		mv._canvas.queue_redraw()
	mv.map_note("%s is on the map: drag them where they stand." % MapPrep.shown_name(n), Callable(), 4.0)

static func _style(te: TextEdit, t: Dictionary) -> void:
	var f: Dictionary = t.get("field", {"fill": Color(0, 0, 0, 0.3), "border": Color(1, 1, 1, 0.2), "bw": 1.0, "radius": 10})
	var sb := StyleBoxFlat.new()
	sb.bg_color = f.fill
	sb.border_color = f.border
	sb.set_border_width_all(int(maxf(1, float(f.get("bw", 1.0)) * K.S)))
	sb.set_corner_radius_all(int(float(f.get("radius", 10)) * K.S))
	sb.set_content_margin_all(8 * K.S)
	var focus := sb.duplicate()
	focus.border_color = t.accent
	te.add_theme_stylebox_override("normal", sb)
	te.add_theme_stylebox_override("read_only", sb)
	te.add_theme_stylebox_override("focus", focus)
	te.add_theme_font_override("font", t.fb)
	te.add_theme_font_size_override("font_size", int(14 * K.S))
	te.add_theme_color_override("font_color", t.text)
	te.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))
