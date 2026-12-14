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

static func is_open(mv) -> bool:
	return mv.get_node_or_null("LootPage") != null

static func toggle(mv) -> void:
	var have = mv.get_node_or_null("LootPage")
	if have != null:
		have.name = "LootPageClosing"
		have.queue_free()
		return
	for other in [["NotesLog", "res://ui/notes_log.gd"], ["CombatLog", "res://ui/combat_log.gd"], ["RewardsLog", "res://ui/rewards_log.gd"]]:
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
		card.position = Vector2(x, top)
		card.size = Vector2(w, maxf(120 * K.S, mv.size.y - top - 12 * K.S))
		card.custom_minimum_size = card.size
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
	v.add_child(K.L("Each row is rolled on its own: its chance, then how many. Tap a chance to change it.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for i in lt.rows.size():
		v.add_child(_row(mv, lt, i, save))
	if lt.rows.is_empty():
		v.add_child(K.L("Nothing in it yet.", t.fb, 13, t.text2))
	# Rows typed in a line: "2d6 gp, Potion of Healing, 1d4 Arrows".
	var le := K.field(LineEdit.new(), t, 14, 8)
	le.name = "LootRows"
	le.placeholder_text = "2d6 gp, Potion of Healing, 1d4 Arrows"
	var add := func():
		var got := MapPrep.parse_rows(le.text)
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
		var got := MapPrep.roll_loot(cur)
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

# One row: its picture, what and how many, its chance (a tap: the next one), ✕.
static func _row(mv, lt: Dictionary, i: int, save: Callable) -> Control:
	var t: Dictionary = mv.t
	var x: Dictionary = lt.rows[i]
	var coin: bool = str(x.what) in MapPrep.COIN_KINDS
	if not coin:
		x = x.duplicate()
		x.what = MapPrep.item_name(str(x.what))  # rows typed before the app knew "long sword" (rolled the same way)
	var art := "coin-pouch" if coin else Loot.art_of(str(x.what))
	var pic: Control = load("res://ui/rewards_log.gd")._item_pic(t, art, 26)
	var ch := int(x.chance)
	var chance: Control = mv._chip(K.L("Always" if ch >= 100 else "%d%%" % ch, t.fb, 12, t.bg.fill2 if ch >= 100 else t.text), func():
		var cur := MapPrep.loot_table(mv.current(), str(lt.id))
		if i >= cur.get("rows", []).size():
			return  # gone already (a double tap)
		var at := MapPrep.CHANCES.find(int(cur.rows[i].chance))
		cur.rows[i].chance = MapPrep.CHANCES[(at + 1) % MapPrep.CHANCES.size()]
		MapPrep.put_loot(mv.current(), cur)
		save.call(), ch >= 100)
	chance.name = "Chance"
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
		K.HB(10, [K.center_v(pic), K.expand(K.center_v(K.L(MapPrep.row_text(x), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))), K.center_v(chance), K.center_v(gone)]), [8, 4, 8, 4])
	row.name = "LootRow%d" % i
	return row
