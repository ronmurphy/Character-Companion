# The turn strip's actions go through the sheet on screen (ui/turn_ui.gd pick_sheet). The table view
# has two sheets: the area's, hidden while the map fills the screen, and the panel's. At the first
# game (2026-12-11) Ice Knife with no level 1 slot left said nothing: "Cast it with a higher slot?"
# opened on the hidden sheet. Run: godot --headless -s res://tests/strip_sheet_check.gd -- <D&D Beyond JSON>
extends SceneTree

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

func _seen(n: Node, text: String) -> bool:
	for c in n.find_children("*", "Label", true, false):
		if text in str(c.text) and c.is_visible_in_tree():
			return true
	return false

# The intro tour's sheet part as it would run now: its steps' marks (those on screen).
func _tour_marks(t: Dictionary) -> Array:
	var Tour = load("res://ui/tour.gd")
	var DmDock = load("res://ui/dm_dock.gd")
	DmDock.set_pref(Tour.PENDING, "player_sheet")
	Tour.opened(self, "player_sheet", t)
	var marks: Array = []
	for k in 60:
		await process_frame
		if Tour.running(self) != null and not (Tour.running(self).steps as Array).is_empty():
			break
	if Tour.running(self) != null:
		marks = Tour.running(self).steps.map(func(x): return str(x[0]))
		Tour.running(self).free()
	DmDock.set_pref(Tour.PENDING, "")
	await process_frame
	return marks

func _init() -> void:
	var ch: Dictionary = load("res://tests/test_char.gd").read(OS.get_cmdline_user_args()[0])
	var TU = load("res://ui/turn_ui.gd")
	var Play = load("res://core/play.gd")
	var tb = load("res://ui/table.gd").new().setup(ch)
	root.add_child(tb)
	tb.size = Vector2(1340, 744)
	for i in 6:
		await process_frame
	ok("the map floating over the screen: the panel's sheet (the area's is hidden)", TU.pick_sheet(self, ch) == tb.panel_sheet and tb.panel_sheet.is_visible_in_tree())
	tb.mode = "left"
	tb._layout()
	await process_frame
	# The UI audit's #21, pick C (2026-12-20: mockups/shots/app/ui-audit-21-tablet-tabs.jpg): docked,
	# the area is always the map, beside the panel, which keeps its tabs; it had tabs of its own (Map,
	# Spells, Skills…), five the same as the panel's.
	ok("docked: the panel's sheet, on screen (the area's is hidden)", TU.pick_sheet(self, ch) == tb.panel_sheet and tb.panel_sheet.is_visible_in_tree() and not tb.area_sheet.is_visible_in_tree())
	# Its downside (2026-12-20): the hidden area's sheet was made again on every change of the panel's.
	var area_kids: Array = tb.area_sheet.get_children().filter(func(c): return not c.is_queued_for_deletion())
	tb.panel_sheet.play_changed.emit()
	tb.mode = "right"
	tb._layout()
	tb.mode = "left"
	tb._layout()
	await process_frame
	ok("the hidden area's sheet isn't made again (a change on the panel, a new width)", area_kids.size() > 0 and area_kids.all(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion()), area_kids.size())
	ok("#21 docked: the area is the map, beside the panel", tb.map_view.is_visible_in_tree() and tb.map_view.position.x >= tb.panel.size.x - 1.0 and absf(tb.map_view.size.x - (tb.size.x - tb.panel.size.x)) < 2.0,
		[tb.map_view.visible, tb.map_view.position, tb.map_view.size, tb.panel.size])
	ok("#21 docked: no area tabs on screen, the panel's tabs along its bottom", tb.find_children("*", "Label", true, false).filter(func(l): return str(l.text) == "Map" and l.is_visible_in_tree()).is_empty() and is_instance_valid(tb.panel_sheet._nav) and tb.panel_sheet._nav.is_visible_in_tree())
	var docked_marks: Array = await _tour_marks(tb.t)
	ok("docked: the tour's sheet part has the ‹ step (back to your characters) and the tabs", "back" in docked_marks and "tabs" in docked_marks, docked_marks)
	tb.folded = true
	tb._layout()
	await process_frame
	ok("folded to the rail: the panel's, which slides out", TU.pick_sheet(self, ch) == tb.panel_sheet and tb.panel_sheet.reveal.is_valid())
	var grid: GridContainer = tb.rail.find_child("RailTabs", true, false)
	var rail_words: Array = grid.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if grid != null else []
	# The tour's tabs step was left out when folded (the panel's tabs hidden): the rail's are marked
	# (a downside of the UI audit, 2026-12-20). And a step for the ‹ (back to your characters).
	var tour_marks: Array = await _tour_marks(tb.t)
	ok("folded: the tour's sheet part has the tabs step (the rail's tabs)", "tabs" in tour_marks, tour_marks)
	var Tour = load("res://ui/tour.gd")
	var map_hp_words := str(Tour.PARTS.player_map.filter(func(x): return x[0] == "map_hp")[0][1])
	var gear_words := str(Tour.PARTS.dm_list[1][1]) + str(Tour.PARTS.gear_dm[0][1])
	ok("the tour says no hold on the map's HP, nor Settings' gone \"asks who it attacks\"", not ("hold" in map_hp_words) and not ("asks who it attacks" in gear_words), [map_hp_words, gear_words])
	ok("#21 folded: the rail's tabs say Features (not Feats), two across", grid != null and grid.columns == 2 and "Features" in rail_words and not ("Feats" in rail_words), [grid.columns if grid else null, rail_words])
	tb._rail_tab("Spells")
	await process_frame
	ok("#21 folded, Spells slid out: the sheet shows no tabs of its own (the rail's are its tabs)", tb.slid and tb.panel_sheet.is_visible_in_tree() and tb.panel_sheet.tab == "Spells"
		and tb.panel_sheet.find_children("*", "Label", true, false).filter(func(l): return str(l.text) == "Skills" and l.is_visible_in_tree()).is_empty(), tb.panel_sheet.hide_nav)
	tb.slid = false
	tb.folded = false
	tb._layout()
	await process_frame
	ok("#21 unfolded: the panel's tabs are back", is_instance_valid(tb.panel_sheet._nav) and tb.panel_sheet._nav.is_visible_in_tree())
	# The first-open question ("No picture for your token") on the panel's sheet, not the area's,
	# which is always hidden now (it asked first, out of sight).
	var nopic: Dictionary = ch.duplicate(true)
	nopic["id"] = "strip-ask-picture"
	nopic["identity"]["avatarUrl"] = null
	nopic["display"] = {"askPicture": true}
	var tb2 = load("res://ui/table.gd").new().setup(nopic)
	root.add_child(tb2)
	tb2.size = Vector2(1340, 744)
	for i in 4:
		await process_frame
	var asks: Array = tb2.find_children("AskPicture", "", true, false)
	ok("#21 the table view: the picture question shows, once, on the panel's sheet", asks.size() == 1 and asks[0].is_visible_in_tree() and tb2.panel_sheet.is_ancestor_of(asks[0]),
		[asks.size(), asks.map(func(a): return a.is_visible_in_tree())])
	tb2.free()
	await process_frame
	tb.folded = false
	tb.mode = "float"
	tb._layout()
	await process_frame
	# A level 1 spell with its slots spent and a higher slot left: the question shows on screen.
	var sh = TU.pick_sheet(self, ch)
	# The sample is a warlock (pact slots): ordinary slots instead, level 1 and level 2.
	ch["spellSlots"] = {"standard": [{"level": 1, "max": 2, "used": 0}, {"level": 2, "max": 1, "used": 0}]}
	var at := -1
	for i in ch.spells.size():
		if int(sh.s.spells[i].level) == 1 and sh.s.spells[i].prepared and Play.cast_options(ch, i).any(func(o): return o.level > 1 and o.left > 0):
			at = i
			break
	ok("a prepared level 1 spell, with a level 2 slot left", at >= 0, at)
	if at >= 0:
		for sl in ch.spellSlots.standard:
			if int(sl.level) == 1:
				sl["used"] = int(sl.max)
		sh.rail_cast(at)
		await process_frame
		ok("no level 1 slot left: \"Cast it with a higher slot?\" is on screen", _seen(root, "Cast it with a higher slot?"))
		# A spell comes in at the top of the list before the answer (Antigravity's review, 2026-12-13):
		# the level 2 slot still casts this one, not the one that moved into its place.
		var Rules = load("res://core/engine.gd")
		var want := str(sh.s.spells[at].name)
		var extra: Dictionary = ch.spells[at].duplicate(true)
		extra["name"] = "Zz Test Spell"
		ch.spells.insert(0, extra)
		sh.s = Rules.compute(ch)
		for l in root.find_children("*", "Label", true, false):
			if str(l.text).begins_with("Cure Wounds, level 2 (") and l.is_visible_in_tree():
				var n: Node = l
				while n != null and not (n is PanelContainer):
					n = n.get_parent()
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					n.gui_input.emit(ev)
				break
		for i in 3:
			await process_frame
		# A healing spell asks who it's for first (ui/heal_pick.gd), else the cast's message: either
		# names the spell cast.
		var asked: Array = sh._toast_node.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if is_instance_valid(sh._toast_node) else []
		for w in get_nodes_in_group("cc_modal"):
			asked.append_array(w.find_children("*", "Label", true, false).map(func(l): return str(l.text)))
		ok("the list changed before the answer: the level 2 slot casts that same spell", asked.any(func(x): return x.contains(want)) and not asked.any(func(x): return x.contains("Zz Test")), [want, asked])
		for w in get_nodes_in_group("cc_modal"):
			w.free()
		for i in 3:
			await process_frame
		ch.spells.remove_at(0)
		for sl in ch.spellSlots.standard:
			sl["used"] = int(sl.max) if int(sl.level) == 1 else 0
		for x in get_nodes_in_group("cc_sheets"):
			x.s = Rules.compute(ch)
		for n in get_nodes_in_group("cc_popup"):
			n.free()
		# A phone on its side, the sheet tucked into the corner's portrait (2026-12-13, Jenna's
		# Shield of Faith from the Bonus action: the question waited on a hidden sheet).
		for n in get_nodes_in_group("cc_popup"):
			n.free()
		tb.phone = true
		tb.mode = "left"
		tb.folded = true
		tb.slid = false
		tb.rail_open = false
		tb.size = Vector2(915, 412)
		tb._layout()
		await process_frame
		ok("a phone on its side, tucked: no question on screen yet", not _seen(root, "Cast it with a higher slot?"))
		TU.pick_sheet(self, ch).rail_cast(at)
		await process_frame
		ok("the sheet comes out of the corner with the question on it", tb.rail_open and tb.slid and _seen(root, "Cast it with a higher slot?"), [tb.rail_open, tb.slid])
		# Any other question from the strip (Chromatic Orb's type, the steed, a concentration check;
		# Antigravity's review, 2026-12-13): the sheet comes out with it too.
		for n in get_nodes_in_group("cc_popup"):
			n.free()
		tb.slid = false
		tb.rail_open = false
		tb._layout()
		await process_frame
		ok("tucked again: nothing on screen", not TU.pick_sheet(self, ch).is_visible_in_tree() and not _seen(root, "Which type?"))
		TU.pick_sheet(self, ch)._info_sheet("Chromatic Orb", Color.WHITE, "Which type?", [["Fire", Color.WHITE, func(): pass]])
		await process_frame
		ok("a question from the strip on the tucked sheet: it comes out with it", tb.rail_open and tb.slid and _seen(root, "Which type?"), [tb.rail_open, tb.slid])
		await _upright(ch, at)
	quit(1 if fails else 0)

# A phone held upright at a table, the Map screen (ui/table_map.gd) open over the sheet (2026-12-13,
# Jenna: Bonus action > Shield of Faith > Cast showed nothing on the map; ‹ found the question
# waiting on the sheet under it): the question, and a roll message, come over the map.
func _upright(ch: Dictionary, at: int) -> void:
	for n in get_nodes_in_group("cc_popup"):
		n.free()
	for n in get_nodes_in_group("cc_sheets"):
		n.get_parent().remove_child(n)
		n.free()
	var TU = load("res://ui/turn_ui.gd")
	var TableMap = load("res://ui/table_map.gd")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.status = "At Morrow's table"
	net.ch = ch
	var scr := Control.new()
	scr.size = Vector2(412, 915)
	root.add_child(scr)
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	scr.add_child(sh)
	sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 3:
		await process_frame
	var m: Control = TableMap.open(sh, sh.t)
	await process_frame
	ok("upright: the Map screen is open over the sheet", TableMap.open_by(sh) == m and m.get_index() > sh.get_index())
	ok("upright: the strip's actions go through this sheet", TU.pick_sheet(self, ch) == sh)
	ok("upright: the map's over the sheet, so no glow round a name that isn't there", sh.remind([{"short": "Frightened of Prue: can't go closer", "key": "Frightened", "col": Color.RED}]) == false
		and not sh.get_children().any(func(c): return c.has_meta("reminder")))
	# The turn lock on the Spells page: there as the page is drawn, and it follows the table, after any number of redraws
	# (every second one lost the timer: walkthrough, 2027-01-02).
	var locked := func() -> Array: return [sh._locks.size(), sh._locks.filter(func(x): return is_instance_valid(x.c) and not x.c.is_queued_for_deletion() and x.c.modulate.a < 0.9).size()]
	var was_tab: String = sh.tab
	sh.tab = "Spells"
	for n in 2:
		net.frozen = true
		sh.rebuild()
		var at_once: Array = locked.call()
		await process_frame
		net.frozen = false
		await create_timer(0.6).timeout
		var opened: Array = locked.call()
		net.frozen = true
		await create_timer(0.6).timeout
		var shut: Array = locked.call()
		ok("redraw %d: the spells are locked at once, open when the table goes on, and lock again" % (n + 1), at_once[1] > 0 and opened[0] > 0 and opened[1] == 0 and shut[1] == shut[0], [at_once, opened, shut])
	net.frozen = false
	sh.tab = was_tab
	sh.rebuild()
	await process_frame
	# A cast's message goes up, and then the strip grows its concentration line: the message is lifted with it (until the
	# walkthrough of 2027-01-02 the strip lay over "Concentrating on Flaming Sphere").
	var tu = TU.new()
	root.add_child(tu)
	tu.set_process(false)
	tu._strip = PanelContainer.new()
	tu.add_child(tu._strip)
	tu._strip.size = Vector2(412, 200)
	tu._strip.position = Vector2(0, 715)
	tu._foot_said()
	sh._toast_now("Flaming Sphere · level 2 slot", "Concentrating on Flaming Sphere", "", 60.0)
	for i in 3:
		await process_frame
	var said_at := func() -> float: return sh._toast_node.get_child(0).get_global_rect().end.y
	var low: float = said_at.call()
	tu._strip.size = Vector2(412, 290)
	tu._strip.position = Vector2(0, 625)
	tu._foot_said()
	for i in 3:
		await process_frame
	ok("a message up as the strip grows: it's lifted over it", low <= 715.0 and low > 625.0 and said_at.call() <= 625.0, [low, said_at.call()])
	sh._toast_node.free()
	tu.free()
	# The top (the user, 2026-12-14): the round back arrow and your HP, no Leave (players took it for
	# "leave the map"). A tap on the HP: the HP pad; a change shows at once. No hold: it was Take a rest,
	# hidden, and Rest is on the sheet's header (the UI audit's odd controls, 2026-12-20, row 6).
	var labels_of := func(n: Node) -> Array: return n.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	var hpc: Control = m.find_child("HpChip", true, false)
	var hp0: Dictionary = sh.s.hitPoints
	ok("upright top: the back arrow, your HP, no Leave", m.find_child("Back", true, false) != null and hpc != null
		and str(hp0.current) in labels_of.call(hpc) and not ("Leave" in labels_of.call(m)), labels_of.call(m))
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = Vector2(4, 4)
		hpc.gui_input.emit(ev)
	await process_frame
	var pad := get_nodes_in_group("cc_modal").filter(func(x): return x.get_script() == load("res://ui/hp_pad.gd"))
	ok("upright top: a tap on the HP opens the HP pad", pad.size() == 1)
	for x in pad:
		x.queue_free()
	await process_frame
	var hold := InputEventMouseButton.new()
	hold.button_index = MOUSE_BUTTON_RIGHT  # as a hold (K.on_hold)
	hold.pressed = true
	hpc.gui_input.emit(hold)
	await process_frame
	ok("upright top: holding the HP does nothing (no hidden Take a rest), and its tip says only the tap", not ("Take a rest" in labels_of.call(m.pops())) and not ("Take a rest" in labels_of.call(sh))
		and hpc.tooltip_text == "Hit points: tap to change them", [labels_of.call(m.pops()), hpc.tooltip_text])
	for c in m.pops().get_children():
		c.queue_free()
	ch.state["damage"] = int(ch.get("state", {}).get("damage", 0)) + 2
	sh._changed()
	await process_frame
	await process_frame
	hpc = m.find_child("HpChip", true, false)
	ok("upright top: 2 damage shows on the HP at once", hpc != null and str(int(sh.s.hitPoints.current)) in labels_of.call(hpc) and int(sh.s.hitPoints.current) == int(hp0.current) - 2,
		labels_of.call(hpc) if hpc != null else "none")
	TU.pick_sheet(self, ch).rail_cast(at)
	await process_frame
	var q: Array = m.find_children("*", "Label", true, false).filter(func(l): return "Cast it with a higher slot?" in str(l.text))
	ok("upright: \"Cast it with a higher slot?\" is over the map, not under it on the sheet", q.size() == 1 and m.pops().get_index() == m.get_child_count() - 1, q.size())
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	ok("upright: Back closes the question first, the map stays", is_instance_valid(m) and not m.is_queued_for_deletion() and get_nodes_in_group("cc_popup").is_empty())
	sh._toast("Shield of Faith", "Cast.", "")
	ok("upright: a roll message shows over the map too", m.pops().find_children("*", "Label", true, false).any(func(l): return l.text == "Cast."))
	# Antigravity's review (2026-12-13): Leave? goes with them, so Back cancels it, not the map; and
	# Escape leaves a window over the map (Wild Shape, a light, the tour) alone. Since the UI audit's
	# #13 C, Leave the table is on the title's card (table_card).
	m.table_card()
	await process_frame
	ok("upright: Leave? over the map", m.pops().find_children("*", "Label", true, false).any(func(l): return str(l.text).begins_with("Leave")))
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	ok("upright: Back cancels Leave?, the map stays", is_instance_valid(m) and not m.is_queued_for_deletion() and not m.pops().find_children("*", "Label", true, false).any(func(l): return str(l.text).begins_with("Leave")))
	var win := Control.new()
	win.add_to_group("cc_modal")
	m.add_child(win)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	m._unhandled_input(esc)
	await process_frame
	ok("upright: Escape with a window over the map leaves the map", is_instance_valid(m) and not m.is_queued_for_deletion())
	win.free()
	# Antigravity's review (2026-12-14): Back takes what's on top. The turn order's card, drawn over
	# the map's own question, closes first; then the question; a question left open on the sheet
	# under the map isn't on screen, so it stays when the map closes.
	var left := ColorRect.new()
	left.add_to_group("cc_popup")
	sh.add_child(left)
	m.table_card()
	var card := Control.new()
	load("res://ui/back_rule.gd").claim(card, card.queue_free)
	scr.add_child(card)  # after the map, as main.gd keeps the turn order
	await process_frame
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)  # Android 16 sends each Back twice in one frame
	await process_frame
	var leave_up := func(): return m.pops().find_children("*", "Label", true, false).any(func(l): return str(l.text).begins_with("Leave"))
	ok("upright: Back (twice in a frame, as Android 16 sends it) closes the turn order's card over the map, only that", not is_instance_valid(card) and leave_up.call())
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	ok("upright: …then Leave?, the map stays", not leave_up.call() and is_instance_valid(m) and not m.is_queued_for_deletion())
	m._unhandled_input(esc)
	await process_frame
	ok("upright: Escape, nothing over it: back to the sheet", not is_instance_valid(m) or m.is_queued_for_deletion())
	ok("upright: …and the question left on the sheet stays for it", is_instance_valid(left) and not left.is_queued_for_deletion())
	scr.free()
	net.free()
