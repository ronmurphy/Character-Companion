# The DM's rail (ui/dm_rail.gd; the user's pick C, 2026-12-14: mockups/shots/app/dm-rail-how-it-works.jpg):
# on a tablet or a computer the DM's buttons for this part of the night stand down the left; the bar
# keeps the way back, the map, Prep | Play, Freeze and the table's button (the DM chip, which opened
# the same menu, goes); the rest are in •••. A fight switches the rail by itself and gives it back.
# The DM's column moves over, right of it. A phone, or a window too short, keeps the bar as before.
# godot --headless --path . -s res://tests/dm_rail_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")
const DmRail := preload("res://ui/dm_rail.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const DmStrip := preload("res://ui/dm_strip.gd")
const K := preload("res://ui/kit.gd")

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

func _said(n: Node, text: String) -> bool:
	return n != null and n.find_children("*", "Label", true, false).any(func(l): return str(l.text) == text)

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _rail(mv) -> Control:
	for c in mv.get_children():
		if c.has_meta("cc_rail") and not c.is_queued_for_deletion():
			return c
	return null

func _more(mv) -> String:
	for c in mv._bar.find_children("*", "", true, false):
		if c is Control and str(c.tooltip_text).begins_with("More: "):
			return str(c.tooltip_text)
	return ""

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text))

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var img := Image.create(1280, 640, false, Image.FORMAT_RGB8)  # wide: fitted across, it would sit under the rail
	img.save_png(out.path_join("r.png"))
	var toks := [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 3}]
	var rec := {"map": out.path_join("r.png"), "grid": {"across": 40, "down": 20}, "tokens": toks}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "r.png"
	net.peers = {1: _peer("devE", "Eri")}
	var me: String = net.device_id()
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(1100, 760)  # a laptop's window
	await _frames(4)
	mv._rebuild_bar()
	await _frames()

	# ---- 1. Play (the first time): exploring's buttons on the rail ----
	var rail := _rail(mv)
	ok("1. the DM's map on a laptop: the rail", rail != null)
	ok("1. Play: Moves, Fight!, History and Notes on it",
		rail != null and rail.find_child("MovesChip", true, false) != null
		and _said(rail, "Fight!") and _said(rail, "History") and _said(rail, "Notes"))
	ok("1. the bar: Prep | Play and Freeze; no DM chip (the table's button opens the same menu)",
		mv._bar.find_child("RailSwitch", true, false) != null and mv._bar.find_child("FreezeChip", true, false) != null and not _said(mv._bar, "DM")
		and mv._bar.find_child("TurnsChip", true, false) == null)
	ok("1. the table's button says Table · N, not Hosting (it's the DM's menu too now)", _labels(mv._bar).any(func(x): return x.begins_with("Table · ")) and not _labels(mv._bar).any(func(x): return x.begins_with("Hosting")), _labels(mv._bar))
	ok("1. the map fitted beside the rail, not under it", rail != null and mv._off.x >= mv.rail_rect().end.x - 1, [mv._off, mv.rail_rect()])

	# ---- 1b. Moves: one button for Turns and Free | Speed (the rail was 11 long) ----
	var mc: Control = rail.find_child("MovesChip", true, false) if rail != null else null
	ok("1b. Moves says what's on: free", mc != null and _said(mc, "Moves") and _said(mc, "free") and rail.find_child("TurnsChip", true, false) == null)
	if mc != null:
		tap(mc)
	await _frames()
	var tc: Control = mv.find_child("TurnsChip", true, false)
	var sc: Control = mv.find_child("SpeedChip", true, false)
	ok("1b. a tap: Turns and Free | Speed, beside the rail", tc != null and sc != null and tc.get_global_rect().position.x >= mv.rail_rect().end.x,
		[tc, sc, tc.get_global_rect() if tc else null])
	if tc != null:
		tap(tc)
	await _frames()
	mc = _rail(mv).find_child("MovesChip", true, false) if _rail(mv) != null else null
	ok("1b. Turns on: the card stays, and Moves says turns · free", net.walk_on() and mv.find_child("TurnsChip", true, false) != null and mc != null and _said(mc, "turns · free"),
		[net.walk_on(), mc != null and _labels(mc)])
	sc = mv.find_child("SpeedChip", true, false)
	if sc != null:
		tap(sc)
	await _frames()
	mc = _rail(mv).find_child("MovesChip", true, false) if _rail(mv) != null else null
	ok("1b. Speed too: turns · speed", net.pace_on() and mc != null and _said(mc, "turns · speed"), mc != null and _labels(mc))
	net.walk_op("speed_off")
	net.walk_op("off")
	mv._close_pop()
	mv._rebuild_bar()
	await _frames()

	# ---- 1c. Notes has the envelope; Send a note itself in ••• ----
	var nc: Control = _rail(mv).find_child("NotesChip", true, false) if _rail(mv) != null else null
	ok("1c. Notes on the rail with the envelope; Send a note in •••", nc != null and nc.find_children("*", "Control", true, false).size() >= 2 and "Send a note" in _more(mv)
		and _rail(mv).find_child("Envelope", true, false) == null, [nc, _more(mv)])
	rail = _rail(mv)
	ok("1. + Token and Tools on it too (monsters mid-fight, the fog room by room); Fit in •••", _said(rail, "+ Token") and rail.find_child("WallsChip", true, false) != null and "Fit" in _more(mv), _more(mv))
	ok("1. the rail sits under the bar, down the left", rail != null and rail.position.x < 40 and rail.position.y >= mv._bar.size.y, rail.position if rail else null)

	# ---- 2. Prep: setting up's ----
	tap(mv._bar.find_child("RailSwitch", true, false))
	await _frames()
	rail = _rail(mv)
	ok("2. Prep: + Token, Tools and Fit on the rail, Turns gone from it", rail != null and _said(rail, "+ Token") and _said(rail, "Fit") and rail.find_child("WallsChip", true, false) != null
		and rail.find_child("TurnsChip", true, false) == null, rail != null)
	ok("2. …Moves and History in •••", "Moves" in _more(mv) and "History" in _more(mv), _more(mv))
	ok("2. …and it's kept (the next time: Prep)", DmRail.mode(net) == "prep")

	# ---- 3. a fight: its buttons by itself; the column right of the rail ----
	net._fight_apply(me, {"op": "start", "ids": ["eri", "b1"]})
	await _frames()
	rail = _rail(mv)
	ok("3. a fight: the bar says so; the rail has All targets, History, Notes", _said(mv._bar, "In a fight") and rail != null and _said(rail, "All targets")
		and _said(rail, "History") and _said(rail, "Notes") and not _said(rail, "Fit"), rail != null)
	var col: Rect2 = mv.column_rect()
	ok("3. …the DM's column (its turn order) right of the rail", col.size.x > 0 and rail != null and col.position.x >= mv.rail_rect().end.x, [col, mv.rail_rect()])
	net._fight_apply(me, {"op": "end"})
	await _frames()
	ok("3. the fight over: back to Prep, as the switch was", _rail(mv) != null and _said(_rail(mv), "Fit") and mv._bar.find_child("RailSwitch", true, false) != null)

	# ---- 4. a phone, or a short window: the bar as before ----
	DmRail.set_mode("play")
	mv._fit()
	var beside: float = mv._off.x
	mv.phone = true
	mv._rebuild_bar()
	await _frames()
	ok("4. a phone: no rail; Turns back on the bar or in •••", _rail(mv) == null and (mv._bar.find_child("TurnsChip", true, false) != null or "Turns" in _more(mv)))
	ok("4. …the map, not moved since its fit, fitted across again (not left beside a rail that's gone)", mv._off.x < beside - 20, [mv._off.x, beside])
	mv.phone = false
	mv._rebuild_bar()
	await _frames()
	ok("4. the rail back: the map fitted beside it again", _rail(mv) != null and mv._off.x >= mv.rail_rect().end.x - 1, [mv._off, mv.rail_rect()])
	# The DM's own zoom: smaller, its left edge under the rail. The rail coming back: it's kept, and slides clear.
	var zs: float = mv._scale * 0.8
	mv.phone = true
	mv._rebuild_bar()
	await _frames()
	mv._scale = zs
	mv._off = Vector2(0, 60)
	mv._keep()
	mv.phone = false
	mv._rebuild_bar()
	await _frames()
	ok("4. a DM's zoom kept when the rail is built again; the map slid out from under it", is_equal_approx(mv._scale, zs) and mv._off.x >= mv.rail_rect().end.x - 1 and is_equal_approx(mv._off.y, 60.0),
		[mv._scale, zs, mv._off, mv.rail_rect()])
	var zb: float = mv._scale * 2.5
	mv.phone = true
	mv._rebuild_bar()
	await _frames()
	mv._scale = zb
	mv._off = Vector2(-400, 60)
	mv._keep()
	mv.phone = false
	mv._rebuild_bar()
	await _frames()
	ok("4. zoomed in past the screen: left as it is", is_equal_approx(mv._scale, zb) and is_equal_approx(mv._off.x, -400.0), [mv._scale, mv._off])
	mv._fit()
	mv.phone = true
	mv._rebuild_bar()
	await _frames()
	mv.phone = false
	mv.size = Vector2(1100, 500)
	await _frames()
	ok("4. a window too short: no rail", _rail(mv) == null)
	mv.size = Vector2(1100, 760)
	await _frames()
	ok("4. tall again: the rail is back", _rail(mv) != null)

	# ---- 5. what sits beside the rail (Antigravity's review, 2026-12-14) ----
	await _frames()
	var rr: Rect2 = mv.rail_rect()
	var far := Rect2(mv.size.x - 338, 0, 330, 0)  # the DM's column down the right
	ok("5. the map's part beside a column down the right: right of the rail too", mv._area_beside(far).position.x >= rr.end.x and mv._area_beside(far).end.x <= far.position.x,
		[mv._area_beside(far), rr])
	DmDock.set_pref("dm_side", "right")
	net._fight_apply(me, {"op": "start", "ids": ["eri", "b1"]})
	await _frames()
	var fcol: Rect2 = mv.column_rect()
	ok("5. …in a fight, the column down the right: Fit fits between the rail and the column", fcol.position.x > mv.size.x / 2 and mv._view_area().position.x >= mv.rail_rect().end.x
		and mv.turn_area().position.x - mv.global_position.x >= mv.rail_rect().end.x, [fcol, mv._view_area(), mv.rail_rect()])
	net._fight_apply(me, {"op": "end"})
	DmDock.set_pref("dm_side", "left")
	await _frames()
	rr = mv.rail_rect()
	mv._off.x = rr.end.x - 40  # the map's left edge under the rail
	ok("5. the away players' bench right of the rail, not behind it", mv._bench_x() - mv._bench_r() >= rr.end.x, [mv._bench_x(), mv._bench_r(), rr])
	mv._fit()
	ok("5. the clear part across: right of the rail where it reaches, all of it below the rail", mv.has_method("free_span") and mv.free_span(Vector2(rr.position.y, rr.position.y + 40)).x >= rr.end.x
		and mv.free_span(Vector2(rr.end.y + 10, rr.end.y + 50)).x == 0.0, rr)
	# A note on a narrower window (720 across): centred, it went over the rail.
	mv.size = Vector2(720, 760)
	await _frames()
	mv.map_note("The fog is lifted in the hall.", func(): pass, 5.0)
	var nn: Control = mv.find_child("MapNote", true, false)
	var rn: Control = _rail(mv)
	ok("5. a note over the map on a 720-wide window: right of the rail", nn != null and rn != null and nn.position.x >= rn.position.x + rn.size.x, [nn.position if nn else null, rn.get_rect() if rn else null])
	# The rail goes (a window too narrow): the tools docked down the left come back to the edge.
	DmStrip._pref_set("dm_strip", "left,-1")
	DmStrip.toggle(mv)
	await _frames()
	var st = mv.get_node_or_null("DmStrip")
	var sx: float = st._strip.position.x if st != null else -1.0
	mv.size = Vector2(680, 760)
	await _frames()
	ok("5. the rail gone (680 across): the DM's tools back at the left edge, not where it was", st != null and _rail(mv) == null and sx > mv.rail_rect().end.x - 1 and st._strip.position.x <= DmStrip.EDGE * K.S + 1,
		[sx, st._strip.position.x if st != null else null])
	if st != null:
		DmStrip.toggle(mv)
	DmStrip._pref_set("dm_strip", "right,-1")
	mv.size = Vector2(1100, 760)
	await _frames()
	# The rail built again the same (a tap, a turn): the DM's pan stays, even under the rail.
	mv._fit()
	mv._scale *= 0.6
	mv._off.x = mv.rail_rect().end.x - 30
	var panned: Vector2 = mv._off
	mv._keep()
	mv._rebuild_bar()
	await _frames()
	mv._rebuild_bar()
	await _frames()
	ok("5. the rail built again the same: the DM's pan kept, not snapped clear (Antigravity's batch 6)", mv._off.is_equal_approx(panned), [mv._off, panned])
	# A dying rail isn't placed again.
	var dying: Control = mv._rail
	dying.position = Vector2(77, 77)
	dying.queue_free()
	mv._place_rail()
	ok("5. a rail on its way out isn't placed again", dying.position == Vector2(77, 77))
	await _frames()
	mv._rebuild_bar()
	await _frames()
	# The Moves card, the map drawn again (at someone else's table the host's answer does it): back (batch 6).
	mv._moves_pop()
	await _frames()
	mv._net_map_changed()
	await _frames(4)
	var mtc: Node = mv.find_child("TurnsChip", true, false)
	ok("5. the map drawn again with the Moves card open: it's open again", mtc != null and not mtc.is_queued_for_deletion() and is_instance_valid(mv._pop_node) and not mv._pop_node.is_queued_for_deletion())
	mv._close_pop()
	await _frames()
	ok("5. …shut by the DM: it stays shut through the next redraw", (func():
		mv._net_map_changed()
		return true).call() and mv.find_child("TurnsChip", true, false) == null or mv.find_child("TurnsChip", true, false).is_queued_for_deletion())
	# The wizard (Ask): on Prep's rail too, and in •••, a row that puts it away (its hold on the bar).
	var put_away := [false]
	mv.on_ask = func(): put_away[0] = true
	mv.ask_tap = func(): pass
	mv.ask_bar = func(): return K.HB(6, [K.L("Ask", mv.t.fb, 13, mv.t.text)])
	mv.ask_on = true
	DmRail.set_mode("prep")
	mv._rebuild_bar()
	await _frames()
	ok("5. Prep: Ask on the rail too", _rail(mv) != null and _said(_rail(mv), "Ask") and not ("Ask" in _more(mv)), _more(mv))
	mv.phone = true
	mv.size = Vector2(420, 760)
	await _frames()
	mv._rebuild_bar()
	await _frames()
	var dots: Control = null
	for c in mv._bar.find_children("*", "", true, false):
		if c is Control and str(c.tooltip_text).begins_with("More: "):
			dots = c
	if dots != null:
		tap(dots)
		await _frames()
	var row: Control = mv.find_child("More_Putthewizardaway", true, false)
	if row != null:
		tap(row)
	ok("5. a phone, Ask in •••: a row there puts the wizard away", "Ask" in _more(mv) and row != null and put_away[0], [_more(mv), row != null])
	mv.phone = false

	net.peers = {}
	net.role = ""
	mv.free()
	net.free()
	print("dm_rail_check: %d failed" % failed)
	quit(1 if failed else 0)
