# The DM's loot tables for this map (my pick B of mockups/shots/app/loot-table-options.jpg, from the
# user's idea as a DM, 2026-12-13: "we would also need a loot drop editor for the loot tables"):
# Loot on Prep's rail (in ••• otherwise) opens this page beside the rail. A table is a list of
# things, each with how many ("2d6" gp, "1" Potion of Healing) and a chance (Always, 75, 50, 25,
# 10 %); each row is rolled on its own. An encounter names one in its card (ui/enc_place.gd): its
# creatures beaten, the roll is in the fight's loot claim. Roll it now gives it out at the table
# (a chest opened): a record of its own in the Rewards. Kept with the map (core/map_prep.gd), never sent.
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const MapPrep := preload("res://core/map_prep.gd")
const Loot := preload("res://core/loot.gd")
const MP := preload("res://core/map_photo.gd")
const SRD := preload("res://core/srd_items.gd")
const Edition := preload("res://core/edition.gd")

# The rules year the DM's names are in: the table's, else the DM's own sheet's.
static func _year(mv) -> String:
	return Edition.of(mv.ch) if mv.ch is Dictionary else Edition.of({})

# Rows typed before the app knew "long sword" get its name when a table is saved (the user's
# yes, 2026-12-14; they were rolled by the app's name already).
static func _tidy(mv) -> void:
	var rec: Dictionary = mv.current()
	for lt in MapPrep.loot_tables(rec):
		var was := str(lt.rows)
		for x in lt.rows:
			if not (str(x.what) in MapPrep.COIN_KINDS):
				x.what = MapPrep.item_name(str(x.what), _year(mv))
		if str(lt.rows) != was:
			MapPrep.put_loot(rec, lt)

static func is_open(mv) -> bool:
	return mv.get_node_or_null("LootPage") != null

static func toggle(mv) -> void:
	var have = mv.get_node_or_null("LootPage")
	if have != null:
		have.name = "LootPageClosing"
		have.queue_free()
		return
	for other in [["DisplayPage", "res://ui/display_page.gd"], ["NotesLog", "res://ui/notes_log.gd"], ["CombatLog", "res://ui/combat_log.gd"], ["RewardsLog", "res://ui/rewards_log.gd"], ["NpcPage", "res://ui/npc_page.gd"]]:
		if mv.get_node_or_null(other[0]) != null:
			load(other[1]).toggle(mv)  # one page at a time
	var t: Dictionary = mv.t
	var dim := Control.new()
	dim.name = "LootPage"
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner := K.VB(8)
	inner.name = "LootInner"
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	sc.add_child(inner)
	var card := K.P(t.sheet, sc, [16, 12, 12, 12])
	card.name = "LootCard"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.add_child(card)
	mv.add_child(dim)
	var place := func():
		if not is_instance_valid(card):
			return
		var x: float = mv._left_x()
		var top: float = mv._dock_top()
		var w := minf(560 * K.S, mv.size.x - x - 12 * K.S)
		var sz := Vector2(w, maxf(120 * K.S, mv.size.y - top - 12 * K.S))
		card.position = Vector2(x, top)
		card.custom_minimum_size = sz  # first: a size under the old least is kept at it (a phone turned on its side; Antigravity, batch 10)
		card.size = sz
	place.call()
	mv.resized.connect(place)
	mv.rail_moved.connect(place)
	dim.tree_exiting.connect(func():
		if mv.resized.is_connected(place):
			mv.resized.disconnect(place)
		if mv.rail_moved.is_connected(place):
			mv.rail_moved.disconnect(place))
	var first: Array = MapPrep.loot_tables(mv.current())
	dim.set_meta("sel", str(first[0].id) if first.size() else "")
	fill(mv)

# The map shown changed under it (another map, or none): that map's tables, or shut; shut too when
# this device isn't the DM's any more (the host gave the DM to someone else: batch 7). A refresh of
# the same map leaves it as it is (a name being typed isn't lost to a player's move).
static func follow(mv) -> void:
	var dim = mv.get_node_or_null("LootPage")
	if dim == null:
		return
	if mv.current().is_empty() or not mv._dm_here():
		toggle(mv)
		mv._rebuild_bar.call_deferred()
	elif str(dim.get_meta("file", "")) != MP.map_file(mv.current()):
		dim.set_meta("sel", "")
		fill(mv)

# Drawn again after each change.
static func fill(mv) -> void:
	var dim = mv.get_node_or_null("LootPage")
	if dim == null:
		return
	var v: VBoxContainer = dim.find_child("LootInner", true, false)
	if v == null:
		return
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var t: Dictionary = mv.t
	var rec: Dictionary = mv.current()  # to draw it; each action looks up the map shown then (a record the host sent can replace it)
	dim.set_meta("file", MP.map_file(rec))
	var tables := MapPrep.loot_tables(rec)
	var sel := str(dim.get_meta("sel", ""))
	if MapPrep.loot_table(rec, sel).is_empty():
		sel = str(tables[0].id) if tables.size() else ""
		dim.set_meta("sel", sel)
	var redo := func(): (func(): fill(mv)).call_deferred()
	var save := func():
		_tidy(mv)
		mv._changed()
		redo.call()
	var close := K.L("✕", t.fb, 16, t.text2)
	close.name = "LootClose"
	K.on_tap(close, func():
		toggle(mv)
		mv._rebuild_bar())
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(K.HB(8, [K.expand(K.L("Loot on this map", t.fh, 19, t.accent)), close]))
	# The tables, one chip each; + makes another.
	var tabs := HFlowContainer.new()
	tabs.name = "LootTabs"
	tabs.add_theme_constant_override("h_separation", int(6 * K.S))
	tabs.add_theme_constant_override("v_separation", int(6 * K.S))
	for lt in tables:
		var on: bool = lt.id == sel
		var c: Control = mv._chip(K.L(str(lt.name), t.fb, 13, t.bg.fill2 if on else t.text), func():
			dim.set_meta("sel", str(lt.id))
			redo.call(), on)
		c.name = "LootTab_" + str(lt.id)
		tabs.add_child(c)
	var add_t: Control = mv._chip(K.L("+ A table", t.fb, 13, t.accent), func():
		if tables.size() >= MapPrep.LOOT_MOST:
			mv.map_note("That's %d tables on this map: the most." % MapPrep.LOOT_MOST, Callable(), 4.0)
			return
		var nt := MapPrep.new_loot(mv.current())
		MapPrep.put_loot(mv.current(), nt)
		dim.set_meta("sel", str(nt.id))
		save.call())
	add_t.name = "LootNew"
	tabs.add_child(add_t)
	v.add_child(tabs)
	if sel == "":
		v.add_child(K.L("A table is a list of things this map's creatures or chests hold, each with how many (2d6 gp, 1 Potion of Healing) and a chance (Always, 50%…). Make one with + A table.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		return
	var lt: Dictionary = MapPrep.loot_table(rec, sel)
	# Its name: typed in place.
	var nm := K.field(LineEdit.new(), t, 15, 8)
	nm.name = "LootName"
	nm.text = str(lt.name)
	nm.placeholder_text = "Its name (Bandit stash, The captain's chest)"
	var rename := func():
		var s := nm.text.strip_edges().left(40)
		var cur := MapPrep.loot_table(mv.current(), sel)
		if s != "" and not cur.is_empty() and s != str(cur.name):
			cur.name = s
			MapPrep.put_loot(mv.current(), cur)
			save.call()
	nm.text_submitted.connect(func(_s): rename.call())
	nm.focus_exited.connect(rename)
	v.add_child(nm)
	# Each on its own | Pick one (the user's pick A, 2026-12-14: mockups/shots/app/loot-weights-options.jpg).
	var picking := str(lt.get("pick", "")) != ""
	var how: Control = mv._slide_chip("Each on its own", "Pick one", picking, func():
		var cur := MapPrep.loot_table(mv.current(), sel)
		if cur.is_empty():
			return
		if str(cur.get("pick", "")) != "":
			cur.erase("pick")
		else:
			cur["pick"] = "1"
		MapPrep.put_loot(mv.current(), cur)
		save.call())
	how.name = "LootHow"
	var how_row := K.HB(8, [how])
	if picking:
		var picks: Control = mv._chip(K.L("%s %s" % [str(lt.pick), "pick" if str(lt.pick) == "1" else "picks"], t.fb, 13, t.text), func():
			var cur := MapPrep.loot_table(mv.current(), sel)
			if cur.is_empty() or str(cur.get("pick", "")) == "":
				return
			cur.pick = MapPrep.PICKS[(MapPrep.PICKS.find(str(cur.pick)) + 1) % MapPrep.PICKS.size()]
			MapPrep.put_loot(mv.current(), cur)
			save.call())
		picks.name = "LootPicks"
		picks.tooltip_text = "How many rows one roll picks: 1, 2, 3 or 1d3 (each row once at most)"
		how_row.add_child(K.center_v(picks))
	how_row.add_child(K.expand(K.gap(0)))
	how_row.add_child(K.center_v(_sort_button(mv, redo)))
	v.add_child(how_row)
	v.add_child(K.L("One roll picks a row by its weight: ×3 is three times as likely as ×1 (its share beside it). Tap a weight to change it." if picking
		else "Each row is rolled on its own: its chance, then how many. Tap a chance to change it.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for i in _order(lt):
		v.add_child(_row(mv, lt, i, save))
	if lt.rows.is_empty():
		v.add_child(K.L("Nothing in it yet.", t.fb, 13, t.text2))
	# Rows typed in a line: "2d6 gp, Potion of Healing, 1d4 Arrows".
	var le := K.field(LineEdit.new(), t, 14, 8)
	le.name = "LootRows"
	le.placeholder_text = "2d6 gp, Potion of Healing, 1d4 Arrows"
	var add := func():
		var got := MapPrep.parse_rows(le.text, _year(mv))
		if got.is_empty():
			return
		var cur := MapPrep.loot_table(mv.current(), sel)
		if cur.is_empty():  # deleted a moment ago (a double tap): nothing to add to
			return
		cur.rows = (cur.rows + got).slice(0, MapPrep.ROWS_MOST)
		MapPrep.put_loot(mv.current(), cur)
		save.call()
	le.text_submitted.connect(func(_s): add.call())
	var ok: Control = mv._chip(K.L("Add", t.fb, 13, t.bg.fill2), add, true)
	ok.name = "LootRowsAdd"
	v.add_child(K.HB(6, [K.expand(le), ok]))
	_suggest(mv, v, le)
	# Who rolls it.
	var by := MapPrep.loot_used_by(rec, sel)
	v.add_child(K.L(("Rolled when they're beaten: " + ", ".join(by.map(func(e): return str(e.name)))) if by.size()
		else "No encounter rolls it yet: pick it in an encounter's card (+ Token, Encounters, then the encounter).", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# Roll it now (a chest at the table), or a try that gives nothing.
	var now: Control = mv._chip(K.L("Roll it now: give it out", t.fb, 14, t.bg.fill2), func():
		rename.call()  # a name still being typed counts
		var cur := MapPrep.loot_table(mv.current(), sel)
		if cur.is_empty():
			return
		if cur.rows.is_empty():
			mv.map_note("There's nothing in it yet.", Callable(), 3.0)
			return
		var net = TableNet.running(mv.get_tree())  # now: a table hosted or joined since it opened counts
		var id := ""
		if net != null and net.role != "" and net.is_dm():
			id = net.reward_found(cur)
		if id == "":
			mv.map_note("It goes to the players at the table: host or join one first, with players in.", Callable(), 5.0)
			return
		if is_open(mv):
			toggle(mv)  # (the Rewards opening for it may have shut it already)
		mv._rebuild_bar(), true)
	now.name = "LootRollNow"
	var try_: Control = mv._chip(K.L("A try", t.fb, 14, t.text), func():
		rename.call()
		var cur := MapPrep.loot_table(mv.current(), sel)
		if cur.is_empty():
			return
		var got := MapPrep.roll_loot(cur, null, _year(mv))
		var r := {"pool": [], "loot": []}
		mv.map_note("A try of %s: %s. Nothing was given." % [str(cur.name), Loot.add_roll(r, got, str(cur.name))], Callable(), 6.0))
	try_.name = "LootTry"
	var del := K.L("Delete this table", t.fb, 12, t.text2)
	del.name = "LootDelete"
	del.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(del, func():
		var was := MapPrep.loot_table(mv.current(), sel)
		if was.is_empty():  # a second tap before it's drawn again: its Undo stays the real one
			return
		var encs := MapPrep.loot_used_by(mv.current(), sel).map(func(e): return str(e.id))
		MapPrep.drop_loot(mv.current(), sel)
		save.call()
		mv.map_note("%s deleted." % str(was.get("name", "The table")), func():
			MapPrep.put_loot(mv.current(), was)
			for e in MapPrep.encounters(mv.current()):
				if str(e.id) in encs:
					e["loot"] = str(was.id)
					MapPrep.put_encounter(mv.current(), e)
			mv._changed()
			fill(mv), 6.0))
	v.add_child(K.gap(0, 2))
	v.add_child(K.HB(8, [now, try_, K.expand(K.gap(0)), K.center_v(del)]))

# An item only the other rules year has (Oathbow (Longbow) at a 2024 table): a player on this
# table's rules gets its name with no stats, so it says so (the user's yes, 2026-12-14). Else nothing.
static func _only_in(mv, what: String) -> Control:
	var year := _year(mv)
	var other := "2024" if year == "2014" else "2014"
	if what in MapPrep.COIN_KINDS or not SRD.find(what, year).is_empty() or SRD.find(what, other).is_empty():
		return K.gap(0)
	var t: Dictionary = mv.t
	var tag := K.P({"fill": Color(t.text, 0.08), "radius": 8}, K.L("%s only" % other, t.fb, 11, t.text2), [7, 1, 7, 1])
	tag.name = "OtherYear"
	tag.tooltip_text = "Only in the %s rules: a player on %s rules gets its name, with no stats" % [other, year]
	tag.mouse_filter = Control.MOUSE_FILTER_PASS
	return tag

# The rows' order on the page (the user's idea, 2026-12-14: "the more common items are shown at the
# top by a sort icon button ... most weight first, rarest first, and then as built"): by weight in
# Pick one, by chance otherwise; a tie stays as added. Only the page's order: rolls don't care.
const SORTS := [["sort_built", "As added"], ["sort_most", "Most likely first"], ["sort_rare", "Rarest first"]]
static var sort_by := 0  # (while the app runs)

static func _order(lt: Dictionary) -> Array:
	var order := range(lt.rows.size())
	if sort_by == 0:
		return order
	var picking := str(lt.get("pick", "")) != ""
	var odds := order.map(func(i): return MapPrep.weight(lt.rows[i]) if picking else int(lt.rows[i].chance))
	order.sort_custom(func(a, b):
		if odds[a] == odds[b]:
			return a < b
		return odds[a] > odds[b] if sort_by == 1 else odds[a] < odds[b])
	return order

# The sort icon (no menu): a tap, the next order, said for a moment on the map (a phone has no
# hover text).
static func _sort_button(mv, redo: Callable) -> Control:
	var t: Dictionary = mv.t
	var b: Control = mv._chip(K.glyph(SORTS[sort_by][0], t.text if sort_by == 0 else t.accent, 18), func():
		sort_by = (sort_by + 1) % SORTS.size()
		mv.map_note("Loot rows: %s." % SORTS[sort_by][1].to_lower(), Callable(), 2.5)
		redo.call())
	b.name = "LootSort"
	b.tooltip_text = "%s (tap: %s)" % [SORTS[sort_by][1], SORTS[(sort_by + 1) % SORTS.size()][1].to_lower()]
	return b

# A thing's picture: one of the app's items', or a plain word's ("arrows"). Not a name cut short:
# "Longsword, +" or "Spell Scroll (3" would get the Longsword's or the scroll's (the picture's
# name drops what's after a comma or a bracket; Antigravity, batch 10).
static func _art(what: String, year: String) -> String:
	if SRD.known(what, year) == "" and (what.contains("(") or what.contains(",") or what.contains("+")):
		return ""
	return Loot.art_of(what)

# One of the app's items with no picture of its own yet: its first letter on a plain disc, so it
# isn't taken for a ? (the user's yes, 2026-12-14).
static func _no_pic(t: Dictionary, nm: String, sz: float) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.22), "radius": sz / 2.0}, K.L(nm.strip_edges().left(1).to_upper(), t.fb, roundi(sz * 0.5), t.text, HORIZONTAL_ALIGNMENT_CENTER), [0, 0, 0, 0])
	p.custom_minimum_size = Vector2(sz, sz) * K.S
	p.name = "NoPicture"
	p.tooltip_text = "One of the app's items (no picture of it yet)"
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p

# The app's items matching what's being typed (the part after the last comma, without its how-many),
# under the box: a tap, Tab or Enter puts the top one in (the user's idea and pick A, 2026-12-14:
# mockups/shots/app/loot-typing-options.jpg; Enter too, their yes the same day). With no match
# shown, Enter adds the line as typed. The list floats over the page, so nothing under it moves.
const LEAD := "(?i)^\\s*(\\d+(?:d\\d+(?:\\s*[+-]\\s*\\d+)?)?\\s*[x×]?\\s+)?(.*)$"

# Where the thing being typed starts: after the last comma, or the one before it when the two
# together begin one of the app's names ("Lantern, h" is Lantern, hooded's start; Antigravity,
# batch 8). Commas inside brackets don't count ("Ball Bearings (bag of 1,000)").
static func _part_at(text: String, year: String) -> int:
	var cuts := [-1]
	var depth := 0
	for i in text.length():
		if text[i] == "(":
			depth += 1
		elif text[i] == ")":
			depth = maxi(depth - 1, 0)
		elif text[i] == "," and depth == 0:
			cuts.append(i)
	var last: int = cuts[-1]
	if cuts.size() >= 2 and text.substr(last + 1).strip_edges() != "":
		var m := RegEx.create_from_string(LEAD).search(text.substr(cuts[-2] + 1))
		var bare := m.get_string(2).strip_edges() if m != null else ""
		var both := SRD._key(bare)
		if both.length() >= 2:
			for e in SRD.search(bare, 6, year):
				if SRD._key(str(e.name)).begins_with(both):
					return cuts[-2] + 1
	return last + 1

static func _suggest(mv, v: VBoxContainer, le: LineEdit) -> void:
	var t: Dictionary = mv.t
	var list := K.VB(2)
	var box := K.P({"fill": Color(t.bg.fill2, 0.97), "radius": 10, "border": t.accent, "bw": 1.5, "shadow": true}, list, [4, 4, 4, 4])
	box.name = "LootSuggest"
	box.visible = false
	box.top_level = true  # over the page, not in it: the rows below don't move (the user's yes, 2026-12-14)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(box)
	var year := _year(mv)
	var found := [[], false]  # the names shown, the top one first; what's typed is an item already
	var take := func(nm: String) -> void:
		var at := _part_at(le.text, year)
		var before := le.text.substr(0, at) + (" " if at > 0 else "")
		var m := RegEx.create_from_string(LEAD).search(le.text.substr(at))
		var lead := m.get_string(1).strip_edges() if m != null else ""
		le.text = before + (lead + " " if lead != "" else "") + nm + ", "
		le.caret_column = le.text.length()
		le.grab_focus()
		le.text_changed.emit(le.text)
	# Under the box, as wide as its row, wherever the page has scrolled it to; over the box when
	# there's no room under it (a long table scrolled to its end); shut when the box is scrolled out
	# of the page (Antigravity, batch 9: it went off the bottom of the screen).
	var row_of: Control = le.get_parent() if le.get_parent() is Control else le
	var sc: Node = le.get_parent()
	while sc != null and not (sc is ScrollContainer):
		sc = sc.get_parent()
	var place := func():
		if not is_instance_valid(box) or not box.visible or not row_of.is_inside_tree():
			return
		var r := row_of.get_global_rect()
		if sc != null and not (sc as Control).get_global_rect().has_point(r.get_center()):
			box.visible = false
			return
		var view: Rect2 = (sc as Control).get_global_rect() if sc != null else box.get_viewport_rect()  # the page's own room
		var key := [r, view, list.get_child_count()]
		if box.get_meta("placed", []) == key:
			return  # (as it was: nothing to do this frame)
		box.set_meta("placed", key)
		# Under the box when it all fits there; else over it, up to the window's top; else on the
		# roomier side with fewer matches. Never over the box itself (Antigravity, batch 10: a short
		# phone on its side).
		var rows := list.get_children()
		for c in rows:
			c.visible = true
		var below := view.end.y - (r.end.y + 4 * K.S)
		var above := r.position.y - 4 * K.S - box.get_viewport_rect().position.y
		var h := box.get_combined_minimum_size().y
		var down := h <= below or below >= above
		var k := rows.size()
		while h > (below if down else above) and k > 1:
			k -= 1
			rows[k].visible = false
			h = box.get_combined_minimum_size().y
		box.global_position = Vector2(r.position.x, r.end.y + 4 * K.S if down else r.position.y - 4 * K.S - h)
		box.size = Vector2(r.size.x, h)
	var tree: SceneTree = mv.get_tree()
	tree.process_frame.connect(place)
	box.tree_exiting.connect(func():
		if tree.process_frame.is_connected(place):
			tree.process_frame.disconnect(place))
	var update := func(text: String) -> void:
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		found[0] = []
		var m := RegEx.create_from_string(LEAD).search(text.substr(_part_at(text, year)))
		var part := m.get_string(2).strip_edges() if m != null else ""
		# "1d4 arrows" are arrows (with their picture), "long sword" a Longsword: Enter adds them as
		# typed, and doesn't make them Arrows (20) (Antigravity, batch 9). Tab or a tap still can.
		found[1] = SRD.known(part, year) != "" or _art(part, year) != ""
		if part.length() < 2 or part.to_lower().trim_suffix(".") in MapPrep.COIN_KINDS:
			box.visible = false
			return
		# "long s" finds Longsword (spaces don't count, as when it's added: srd_items.known), and the
		# plain item before its magic ones (Longsword, then Longsword, +1 and Defender (Longsword)).
		var hits := []
		var seen := {}
		for q in [part.replace(" ", ""), part]:
			for e in SRD.search(q, 12, year):
				if not seen.has(str(e.name)):
					seen[str(e.name)] = true
					hits.append(e)
		var plain := hits.filter(func(e): return not (str(e.name).contains("(") or str(e.name).contains(", +")))
		hits = (plain + hits.filter(func(e): return not (e in plain))).slice(0, 4)
		if hits.size() and str(hits[0].name).to_lower() == part.to_lower():
			hits = []  # typed in full already
		for e in hits:
			var nm := str(e.name)
			found[0].append(nm)
			var top: bool = found[0].size() == 1
			var words := K.VB(0, [K.L(nm, t.fb, 14, t.text), K.L(str(e.get("line", e.get("type", ""))), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
			var art := Loot.art_of(nm)
			var kids: Array = [K.center_v(load("res://ui/rewards_log.gd")._item_pic(t, art, 26) if art != "" else _no_pic(t, nm, 26)), K.expand(words)]
			if top:
				kids.append(K.center_v(K.P({"fill": Color(t.text, 0.08), "radius": 8}, K.L("Tab" if found[1] else "Enter", t.fb, 11, t.text2), [7, 1, 7, 1])))
			var row := K.P({"fill": Color(t.accent, 0.16) if top else Color(0, 0, 0, 0), "radius": 8}, K.HB(10, kids), [8, 4, 8, 4])
			row.name = "Suggest_" + nm.replace(" ", "").replace(",", "")
			row.mouse_filter = Control.MOUSE_FILTER_STOP
			K.on_tap(row, take.bind(nm))
			list.add_child(row)
		box.visible = hits.size() > 0
		box.set_meta("placed", [])
		place.call()
	le.text_changed.connect(update)
	le.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and (ev.keycode == KEY_TAB or (ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and not found[1])) and box.visible and found[0].size() > 0:
			take.call(found[0][0])
			le.accept_event())
	# Gone when the DM goes elsewhere, so it never sits over a button: another box, a press or a
	# wheel turn anywhere but on it (a button, the map, the rail), or Escape (that one Escape only
	# shuts it). A press in the box being typed in keeps it.
	le.focus_exited.connect(func():
		if is_instance_valid(box):
			box.visible = false)
	var watch: Node = load("res://ui/press_watch.gd").new()
	watch.fn = func(ev: InputEvent):
		if not is_instance_valid(box) or not box.visible:
			return
		if ev is InputEventKey:
			box.visible = false
			box.get_viewport().set_input_as_handled()
			return
		var at: Vector2 = ev.position
		var wheel: bool = ev is InputEventMouseButton and not (ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE])
		if box.get_global_rect().has_point(at) or (not wheel and le.get_global_rect().has_point(at)):
			return
		box.visible = false
	box.add_child(watch)

# One row: its picture, what and how many, its chance (a tap: the next one), ✕.
static func _row(mv, lt: Dictionary, i: int, save: Callable) -> Control:
	var t: Dictionary = mv.t
	var x: Dictionary = lt.rows[i]
	var coin: bool = str(x.what) in MapPrep.COIN_KINDS
	if not coin:
		x = x.duplicate()
		x.what = MapPrep.item_name(str(x.what), _year(mv))  # rows typed before the app knew "long sword" (rolled the same way)
	var art := "coin-pouch" if coin else _art(str(x.what), _year(mv))
	var pic: Control
	if art != "":
		pic = load("res://ui/rewards_log.gd")._item_pic(t, art, 26)
	elif SRD.known(str(x.what), _year(mv)) == "":
		# Not one of the app's items: given as typed, with no picture and no stats (the user, 2026-12-14:
		# "no token art shown = the app does not know what it is"). 1d4 Arrows have a picture, so aren't.
		pic = K.P({"radius": 13, "border": Color(t.text2, 0.7), "bw": 1.5}, K.L("?", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [0, 0, 0, 0])
		pic.custom_minimum_size = Vector2(26, 26) * K.S
		pic.name = "Unknown"
		pic.tooltip_text = "Not one of the app's items: given as typed (no picture, no stats)"
		pic.mouse_filter = Control.MOUSE_FILTER_PASS
	else:
		pic = _no_pic(t, str(x.what), 26)
	var ch := int(x.chance)
	var picking := str(lt.get("pick", "")) != ""
	var wt := MapPrep.weight(x)
	var chance: Control = mv._chip(K.L(("×%d" % wt) if picking else ("Always" if ch >= 100 else "%d%%" % ch), t.fb, 12, t.bg.fill2 if ch >= 100 and not picking else t.text), func():
		var cur := MapPrep.loot_table(mv.current(), str(lt.id))
		if i >= cur.get("rows", []).size():
			return  # gone already (a double tap)
		if str(cur.get("pick", "")) != "":
			cur.rows[i]["w"] = MapPrep.WEIGHTS[(MapPrep.WEIGHTS.find(MapPrep.weight(cur.rows[i])) + 1) % MapPrep.WEIGHTS.size()]
		else:
			var at := MapPrep.CHANCES.find(int(cur.rows[i].chance))
			cur.rows[i].chance = MapPrep.CHANCES[(at + 1) % MapPrep.CHANCES.size()]
		MapPrep.put_loot(mv.current(), cur)
		save.call(), ch >= 100 and not picking)
	chance.name = "Weight" if picking else "Chance"
	var share: Control = K.gap(0) if not picking else null  # one or the other (a spacer replaced was left behind)
	if picking:
		share = K.L("%d%%" % MapPrep.share(lt, i), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_RIGHT)
		share.name = "Share"
	var gone := K.L("✕", t.fb, 14, t.text2)
	gone.name = "RowGone"
	gone.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(gone, func():
		var cur := MapPrep.loot_table(mv.current(), str(lt.id))
		if i >= cur.get("rows", []).size():
			return  # gone already (a double tap)
		cur.rows.remove_at(i)
		MapPrep.put_loot(mv.current(), cur)
		save.call())
	var row := K.P({"fill": Color(t.text, 0.04), "radius": 10, "border": Color(t.text, 0.1), "bw": 1.0},
		K.HB(10, [K.center_v(pic), K.expand(K.center_v(K.L(MapPrep.row_text(x), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))), K.center_v(_only_in(mv, str(x.what))), K.center_v(share), K.center_v(chance), K.center_v(gone)]), [8, 4, 8, 4])
	row.name = "LootRow%d" % i
	return row
