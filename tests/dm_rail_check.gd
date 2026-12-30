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
const DmAsk := preload("res://ui/dm_ask.gd")
const MapPrep := preload("res://core/map_prep.gd")
const EncPlace := preload("res://ui/enc_place.gd")

# The DM screen, as far as the wizard (ui/dm_ask.gd) needs it.
class FakeHome extends Control:
	var t: Dictionary
	var dm: Dictionary
	func _save() -> void:
		pass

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
	ok("1. the table's button says At the table · N (the UI audit's #13 C), not Hosting or Table · N", _labels(mv._bar).any(func(x): return x.begins_with("At the table · ")) and not _labels(mv._bar).any(func(x): return x.begins_with("Hosting") or x.begins_with("Table · ")), _labels(mv._bar))
	ok("1. the map fitted beside the rail, not under it", rail != null and mv._off.x >= mv.rail_rect().end.x - 1, [mv._off, mv.rail_rect()])
	# The UI audit #6 (the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-06-table-menu.jpg): Call a
	# save and Hurt / heal on the rail, the turn order's names; the table menu keeps the people, its
	# rules and Stop hosting (before: "Call for a save (a trap, a fall…)" and "Hurt or heal a player" there).
	ok("UI audit #6: Play's rail: Call a save and Hurt / heal", rail != null and rail.find_child("CallSave", true, false) != null and rail.find_child("HurtHealMenu", true, false) != null
		and _said(rail, "Call a save") and _said(rail, "Hurt / heal"), _labels(rail) if rail != null else null)
	var cs6: Control = rail.find_child("CallSave", true, false) if rail != null else null
	if cs6 != null:
		tap(cs6)
	await _frames()
	ok("UI audit #6: Call a save opens the save call", root.find_child("SaveCall", true, false) != null)
	# The audit's names (2026-12-20, mockups/shots/app/ui-audit-names.jpg): the window says what its
	# button says (it said "Call for a save").
	var scw: Node = root.find_child("SaveCall", true, false)
	ok("UI audit names: the save call's title is Call a save", scw != null and _said(scw, "Call a save") and not _said(scw, "Call for a save"))
	for n in root.find_children("SaveCall", "", true, false):
		var top: Node = n
		while top.get_parent() != root and top.get_parent() != null:
			top = top.get_parent()
		top.queue_free()
	await _frames()
	var hh6: Control = rail.find_child("HurtHealMenu", true, false) if rail != null else null
	if hh6 != null:
		tap(hh6)
	await _frames()
	var hhw: Node = null
	for n in root.find_children("*", "", true, false):
		if n.get_script() == preload("res://ui/hurt_heal.gd"):
			hhw = n
	ok("UI audit names: Hurt / heal's window says Hurt / heal", hhw != null and _said(hhw, "Hurt / heal") and not _said(hhw, "Hurt or heal a player"))
	if hhw != null:
		var top6: Node = hhw
		while top6.get_parent() != root and top6.get_parent() != null:
			top6 = top6.get_parent()
		top6.queue_free()
	await _frames()
	mv._table_menu()
	await _frames()
	var tm6: Array = _labels(mv)
	ok("UI audit #6: the table menu: Stop hosting, no Call for a save or Hurt or heal a player", tm6.has("Stop hosting") and not tm6.has("Call for a save (a trap, a fall…)") and not tm6.has("Hurt or heal a player"),
		tm6.filter(func(x): return x.length() < 40))
	mv._close_table()
	mv._rebuild_bar()
	await _frames()
	rail = _rail(mv)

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

	# ---- 1c. Notes has the envelope; no Send a note of its own (the UI audit #18) ----
	var nc: Control = _rail(mv).find_child("NotesChip", true, false) if _rail(mv) != null else null
	ok("1c. Notes on the rail with the envelope; no Send a note in •••", nc != null and nc.find_children("*", "Control", true, false).size() >= 2 and not ("Send a note" in _more(mv))
		and mv.find_child("Envelope", true, false) == null, [nc, _more(mv)])
	rail = _rail(mv)
	ok("1. + Token and Tools on it too (monsters mid-fight, the fog room by room); Fit round, under + and − (the UI audit #14)", _said(rail, "+ Token") and rail.find_child("WallsChip", true, false) != null
		and not ("Fit" in _more(mv)), _more(mv))
	ok("1. the rail sits under the bar, down the left", rail != null and rail.position.x < 40 and rail.position.y >= mv._bar.size.y, rail.position if rail else null)

	# ---- 2. Prep: setting up's ----
	tap(mv._bar.find_child("RailSwitch", true, false))
	await _frames()
	rail = _rail(mv)
	ok("2. Prep: + Token, Tools and Loot on the rail (Fit is round now), Turns gone from it", rail != null and _said(rail, "+ Token") and _said(rail, "Loot") and not _said(rail, "Fit") and rail.find_child("WallsChip", true, false) != null
		and rail.find_child("TurnsChip", true, false) == null, rail != null)
	ok("2. …Moves and History in •••", "Moves" in _more(mv) and "History" in _more(mv), _more(mv))
	ok("2. …and it's kept (the next time: Prep)", DmRail.mode(net) == "prep")

	# ---- 3. a fight: its buttons by itself; the column right of the rail ----
	net._fight_apply(me, {"op": "start", "ids": ["eri", "b1"]})
	await _frames()
	rail = _rail(mv)
	ok("3. a fight: the bar says so; the rail has All targets, History, Notes", _said(mv._bar, "In a fight") and rail != null and _said(rail, "All targets")
		and _said(rail, "History") and _said(rail, "Notes") and not _said(rail, "Fit"), rail != null)
	ok("UI audit #6: in a fight too: Call a save and Hurt / heal on the rail", rail != null and _said(rail, "Call a save") and _said(rail, "Hurt / heal"))
	ok("UI audit odd controls: in a fight the rail's Fight! says Another fight…", rail != null and _said(rail, "Another fight…") and not _said(rail, "Fight!"), _labels(rail) if rail != null else null)
	var col: Rect2 = mv.column_rect()
	ok("3. …the DM's column (its turn order) right of the rail", col.size.x > 0 and rail != null and col.position.x >= mv.rail_rect().end.x, [col, mv.rail_rect()])
	net._fight_apply(me, {"op": "end"})
	await _frames()
	ok("3. the fight over: back to Prep, as the switch was", _rail(mv) != null and _said(_rail(mv), "Loot") and mv._bar.find_child("RailSwitch", true, false) != null)

	# ---- 4. a phone, or a short window: the bar as before ----
	DmRail.set_mode("play")
	mv._fit()
	var beside: float = mv._off.x
	mv.phone = true
	mv._rebuild_bar()
	await _frames()
	ok("4. a phone: no rail", _rail(mv) == null)
	# The UI audit #18 (the user's pick B, 2026-12-20): a phone's bar has one Notes chip with the
	# envelope on it, not the envelope and Notes side by side.
	var pn: Control = mv._bar.find_child("NotesChip", true, false)
	ok("UI audit #18: a phone: Notes with the envelope on it, no envelope of its own", (pn != null and pn.find_children("*", "Control", true, false).size() >= 2 or "Notes" in _more(mv))
		and mv.find_child("Envelope", true, false) == null and not ("Send a note" in _more(mv)), [_labels(mv._bar), _more(mv)])
	# The UI audit #12 (the user's pick B, 2026-12-20): one Moves chip on a phone too, not a Turns chip
	# and a Free | Speed slide; it opens the rail's card under it; in a fight it's in •••.
	var pm: Control = mv._bar.find_child("MovesChip", true, false)
	ok("UI audit #12: a phone's bar: one Moves chip, no Turns chip or Free | Speed slide", pm != null and _said(pm, "free")
		and mv._bar.find_child("TurnsChip", true, false) == null and mv._bar.find_child("SpeedChip", true, false) == null, _labels(mv._bar))
	if pm != null:
		tap(pm)
		await _frames()
	var mcard: Node = mv._pop_node.get_child(0) if is_instance_valid(mv._pop_node) and mv._pop_node.get_child_count() else null
	ok("UI audit #12: …a tap opens Turns and Free | Speed, under the bar", mcard != null and mv._pop_node.find_child("TurnsChip", true, false) != null
		and mv._pop_node.find_child("SpeedChip", true, false) != null and mcard.global_position.y >= mv._bar.get_global_rect().end.y - 4, mcard.global_position if mcard else null)
	mv._close_pop()
	net._fight_apply(me, {"op": "start", "ids": ["eri", "b1"]})
	await _frames()
	ok("UI audit #12: …in a fight, Moves is in ••• (it's for outside one)", mv._bar.find_child("MovesChip", true, false) == null and "Moves" in _more(mv), _more(mv))
	net._fight_apply(me, {"op": "end"})
	await _frames()
	ok("UI audit #12: …the fight over, back on the bar", mv._bar.find_child("MovesChip", true, false) != null)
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
	# Its size is the screen's (the user, 2026-12-20: zoomed in, the "Not here" box grew with the map).
	var bench_r0: float = mv._bench_r()
	var keep_z: float = mv._scale
	mv._scale *= 3.0
	ok("5. zoomed in 3×: the bench's tokens (and its box) the same size", is_equal_approx(mv._bench_r(), bench_r0), [bench_r0, mv._bench_r()])
	mv._scale = keep_z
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
	# Another card in its place (a player knocks: the Table menu; a monster's target), then shut: the
	# next redraw (a player moving) doesn't bring the Moves card back (batch 7).
	mv._moves_pop()
	await _frames()
	mv._pop(K.L("Someone at the door", mv.t.fb, 15, mv.t.text), Vector2(12, 52))
	await _frames()
	mv._close_pop()
	await _frames()
	mv._net_map_changed()
	await _frames()
	var back: Node = mv.find_child("TurnsChip", true, false)
	ok("5. the Moves card replaced by another card, that one shut: a redraw doesn't bring Moves back", back == null or back.is_queued_for_deletion())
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


	# ---- 6. the wizard's hat and drawer, the rail and the column (Antigravity's batch 7) ----
	mv.size = Vector2(1100, 760)
	DmDock.set_pref("dm_side", "left")
	DmRail.set_mode("prep")
	mv._rebuild_bar()
	await _frames()
	var fh := FakeHome.new()
	fh.t = mv.t
	fh.dm = dm
	dm["display"] = {"ask_hat": true}
	root.add_child(fh)
	fh.size = mv.size
	var da = DmAsk.new().setup(fh, mv)
	fh.add_child(da)
	await _frames(4)
	var hs: float = DmAsk.HAT * K.S
	var hat_to := func(x: float, y: float) -> void:  # where a drag left it (kept as the gap to the corner)
		dm.display["ask_hat_at"] = [(da.size.x - hs - x) / K.S, (da.size.y - hs - y) / K.S]
		da._place()
	var clear := func(r: Rect2) -> bool:
		return not Rect2(da._hat.position, Vector2(hs, hs)).intersects(r)
	# Prep's rail is short: the hat left below it, then Play's longer rail grows down to it.
	var prr: Rect2 = da._rail()
	hat_to.call(20.0, prr.end.y + 40)
	ok("6. (the hat below Prep's rail, at the left edge)", is_instance_valid(da._hat) and da._hat.position.x < prr.end.x and clear.call(prr), [da._hat.position if is_instance_valid(da._hat) else null, prr])
	tap(mv._bar.find_child("RailSwitch", true, false))
	await _frames(4)
	var grr: Rect2 = da._rail()
	ok("6. Prep to Play, the rail grown down to the hat: the hat moves clear of it", grr.end.y > prr.end.y and clear.call(grr), [da._hat.position, grr])
	# A fight, the column down the left: the hat dragged onto the rail waits right of both.
	net._fight_apply(me, {"op": "start", "ids": ["eri", "b1"]})
	await _frames(4)
	var lcol: Rect2 = da._column()
	var lcl := Rect2(lcol.position - da.global_position, lcol.size)
	hat_to.call(20.0, 200.0)
	await _frames()
	ok("6. the column down the left, the hat dragged onto the rail: clear of the rail and the column", lcol.size.x > 0 and clear.call(da._rail()) and clear.call(lcl), [da._hat.position, da._rail(), lcl])
	net._fight_apply(me, {"op": "end"})
	await _frames()
	# A narrow window (720) with the column down the right: the chat's drawer stops at the rail (batch 5).
	DmDock.set_pref("dm_side", "right")
	mv.size = Vector2(720, 760)
	fh.size = mv.size
	await _frames(4)
	net._fight_apply(me, {"op": "start", "ids": ["eri", "b1"]})
	await _frames(4)
	var nr: Rect2 = da._rail()
	ok("6. 720 across, the column down the right: the chat's drawer stops at the rail", nr.size.x > 0 and da._col_right() and da._right() - da._drawer_w() >= nr.end.x,
		[nr, da._right(), da._drawer_w(), da._col_right()])
	net._fight_apply(me, {"op": "end"})
	DmDock.set_pref("dm_side", "left")
	fh.free()

	# ---- 7. the bars over the map follow the rail as it changes (Antigravity's batch 7) ----
	var ov := func(a: Control, r: Rect2) -> bool:  # a bar over the rail (r in the map's frame)
		return a.get_global_rect().intersects(Rect2(mv.global_position + r.position, r.size))
	mv.size = Vector2(1100, 600)  # short: Play's rail reaches down to the bottom bars
	DmRail.set_mode("prep")
	mv._rebuild_bar()
	await _frames(4)
	net.walk_op("on")
	mv._rebuild_bar()
	await _frames(6)
	var wb: Node = mv.find_child("WalkBar", true, false)
	var wp: Control = wb._panel if wb != null else null
	ok("7. (Turns on in Prep: the Turns bar, clear of the short rail)", wp != null and not ov.call(wp, mv.rail_rect()), [wp.get_global_rect() if wp else null, mv.rail_rect()])
	tap(mv._bar.find_child("RailSwitch", true, false))
	await _frames(6)
	wb = mv.find_child("WalkBar", true, false)
	wp = wb._panel if wb != null else null
	ok("7. Prep to Play, the rail grown down beside the Turns bar: the bar moves clear of it", wp != null and not ov.call(wp, mv.rail_rect()), [wp.get_global_rect() if wp else null, mv.rail_rect()])
	net.walk_op("off")
	await _frames()
	# Placing an encounter, then a DM's card floats in on the right (mv.avoid): the bar moves out of its way.
	mv.size = Vector2(900, 760)
	await _frames(4)
	var en7 := MapPrep.new_encounter(mv.current())
	en7.who = [{"key": "bandit", "ed": "", "n": 2}]
	en7.box = [12, 12, 2, 2]
	MapPrep.put_encounter(mv.current(), en7)
	var pl7 = EncPlace.start(mv, str(en7.id))
	await _frames(4)
	var card7 := Rect2(mv.size.x - 420, 0, 420, mv.size.y)
	mv.avoid = card7
	await _frames(4)
	ok("7. placing an encounter, a DM's card comes in on the right: the bar moves clear of it", pl7 != null and is_instance_valid(pl7._bar) and pl7._bar.get_global_rect().end.x <= card7.position.x + 1,
		[pl7._bar.get_global_rect() if pl7 != null and is_instance_valid(pl7._bar) else null, card7])
	mv.avoid = Rect2()
	if pl7 != null and is_instance_valid(pl7):
		pl7._finish()
	DmDock.set_pref("dm_side", "left")
	mv.size = Vector2(1100, 760)
	await _frames()

	await _pins(mv, net)
	net.peers = {}
	net.role = ""
	mv.free()
	net.free()
	print("dm_rail_check: %d failed" % failed)
	quit(1 if failed else 0)

# ---- 8. Tools pinned to the column (the user's pick A, 2026-12-30: mockups/shots/app/dm-quick-tools-options.jpg) ----
func _pins(mv, net) -> void:
	var DmStrip = load("res://ui/dm_strip.gd")
	var held := func(c: Control) -> void:  # a right-click: the mouse's hold (ui/kit.gd on_hold)
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = true
		if c != null:
			c.gui_input.emit(ev)
		await _frames()
	var pin := func(k: String) -> Control: return _rail(mv).find_child("Pin" + k, true, false) if _rail(mv) != null else null
	var strip := func(): return mv.walls_edit if is_instance_valid(mv.walls_edit) else null
	if net.in_fight():
		net._fight_apply(mv.ch, {"op": "end"})
	DmRail.set_mode("play")
	mv.size = Vector2(1100, 900)
	if strip.call() != null:
		DmStrip.toggle(mv)
	mv._rebuild_bar()
	await _frames()
	ok("8. nothing pinned: no pins in the column", _rail(mv).find_children("Pin*", "", true, false).is_empty())
	DmStrip.toggle(mv)
	await _frames()
	await held.call(strip.call().find_child("ToolLight", true, false))
	ok("8. Light held in Tools: in the column, right after Fight!", pin.call("Light") != null and pin.call("Light").get_index() == _rail(mv).find_child("FightChip", true, false).get_index() + 1 if _rail(mv).find_child("FightChip", true, false) != null else pin.call("Light") != null, _labels(_rail(mv)))
	ok("8. …and Tools says where", _said(strip.call(), "Light is pinned: one tap in the column on the left, with Tools closed too. Hold it again to take it off."), _labels(strip.call()._tip) if is_instance_valid(strip.call()._tip) else null)
	await held.call(strip.call().find_child("ToolUndo", true, false))
	ok("8. Undo can't be pinned", DmStrip.pins() == ["light"], DmStrip.pins())
	await held.call(strip.call().find_child("ToolFog", true, false))
	DmStrip.toggle(mv)
	mv._rebuild_bar()
	await _frames()
	ok("8. two of them, in the order they were pinned", pin.call("Fog") != null and pin.call("Fog").get_index() == pin.call("Light").get_index() + 1)
	tap(pin.call("Light"))
	await _frames()
	ok("8. Tools closed, a tap: the Light tool", strip.call() != null and strip.call().tool == "light")
	tap(pin.call("Fog"))
	await _frames()
	ok("8. …the other: the Fog tool", strip.call() != null and strip.call().tool == "fog")
	tap(pin.call("Fog"))
	await _frames()
	ok("8. …again: Tools are closed as before", strip.call() == null)
	DmStrip.toggle(mv)
	await _frames()
	tap(pin.call("Fog"))
	await _frames()
	tap(pin.call("Fog"))
	await _frames()
	ok("8. Tools opened by hand stay open, with nothing picked", strip.call() != null and strip.call().tool == "")
	for k in ["Door", "Note", "Erase"]:
		await held.call(strip.call().find_child("Tool" + k, true, false))
	ok("8. four at most, and it says so", DmStrip.pins() == ["light", "fog", "door", "note"] and _labels(strip.call()).any(func(x): return x.begins_with("4 tools are pinned")), DmStrip.pins())
	DmStrip.toggle(mv)
	# A short screen: as many as there's room for, the rest in •••.
	var shown := func() -> int: return _rail(mv).find_children("Pin*", "", true, false).size() if _rail(mv) != null else -1
	var was := 9
	for h in [900, 760, 680, 600]:
		mv.size = Vector2(1100, h)
		mv._rebuild_bar()
		await _frames()
		mv._rebuild_bar()
		await _frames()
		var n: int = shown.call()
		var more: Array = _more(mv).trim_prefix("More: ").split(", ")
		var out: int = ["Light", "Fog", "Doors", "Map note"].filter(func(x): return x in more).size()
		ok("8. %d high: %d in the column, on the screen, the others in •••" % [h, n], n + out == 4 and n <= was and (n == 0 or _rail(mv).position.y + _rail(mv).size.y <= h), [n, out, _rail(mv).position.y + _rail(mv).size.y, more])
		was = n
	ok("8. …fewer on the shortest than on the tallest", was < 4, was)
	mv.size = Vector2(520, 900)
	mv._rebuild_bar()
	await _frames()
	ok("8. a phone has no column: all four in •••, by their own names", _rail(mv) == null and ["Light", "Fog", "Doors", "Map note"].all(func(x): return x in Array(_more(mv).trim_prefix("More: ").split(", "))), _more(mv))
	mv.size = Vector2(1100, 900)
	mv._rebuild_bar()
	await _frames()
	await held.call(pin.call("Fog"))
	ok("8. held in the column: off it, and a note with an Undo", pin.call("Fog") == null and DmStrip.pins() == ["light", "door", "note"] and is_instance_valid(mv._note_node))
	var undo = mv._note_node.find_child("NoteUndo", true, false)
	if undo != null:
		tap(undo)
	await _frames()
	ok("8. …Undo: back", pin.call("Fog") != null and DmStrip.pins().size() == 4, DmStrip.pins())
	for k in DmStrip.pins():
		DmStrip.pin_set(mv, k, false)
	await _frames()
	ok("8. all off: the column as it was", _rail(mv).find_children("Pin*", "", true, false).is_empty())
