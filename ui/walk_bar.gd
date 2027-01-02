# Turns outside a fight (core/table_net.gd walk; the user as a DM, 2026-12-13: "players can always only
# move on their turn, even in free play"; their pick: "a combo of A and C. the players take turns, and
# the dm is allowed to move without needing to take their speed or movement in to account"): who's
# taking turns, whose move it is, and Done. On the map (ui/map_view.gd) it floats at the bottom, over
# the turn strip; on the upright phone's Map screen (ui/table_map.gd) it's a line under the top. The
# DM taps a name to give them the move, and Next passes it on.
extends Control

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Fight := preload("res://core/fight.gd")
const Rules := preload("res://core/engine.gd")
const Steed := preload("res://core/steed.gd")

var mv
var _panel: Control  # the box on the screen
var _next: Control  # its replacement: laid out out of sight, swapped in by _process

# The map's bar: there while it shows, taken away when it doesn't (Turns off, or this player in the
# fight). The one that's there stays, and makes its line again only when what it shows changed (the
# map's top bar is built again for all sorts of reasons, and each time the box flashed big for a frame:
# the user, 2026-12-13, "a modal flash").
static func put(map) -> void:
	var net = TableNet.running(map.get_tree()) if map.is_inside_tree() else null
	var want: bool = shows(net) and map._table_map(map.current())
	var bar = null
	for c in map.get_children():
		if c.has_meta("cc_walk") and not c.is_queued_for_deletion():
			if want and bar == null:
				bar = c
			else:
				c.queue_free()
	if not want:
		return
	if bar == null:
		bar = load("res://ui/walk_bar.gd").new()
		bar.set_meta("cc_walk", true)
		bar.name = "WalkBar"
		bar.mv = map
		map.add_child(bar)
	bar.refresh()

# Whether this device sees it: Turns or Speed on (core/table_net.gd pace), and the DM, or a player
# outside a fight.
static func shows(net) -> bool:
	if net == null or net.role == "" or not (net.walk_on() or net.pace_on()):
		return false
	return net.is_dm() or net.device_id() in net.walk_order()

# What the line shows, to build it again when it changes (a move, Reset, Done).
static func state_key(net) -> String:
	var fk := [net.fight.get("id", ""), net.fight.get("round", 0), net.fight.get("cur", "")] if net.walk_by_rounds() else []
	return JSON.stringify([net.walk, net.pace, net.free_turn.get("key", ""), net.free_turn.get("moved", 0), net.walk_order(), net.walk_order(false), net.is_dm(), fk, net.porder, _steed_does(net)])

# Your steed's button here (the user, 2026-12-30: "add in to the bottom turn move if a steed is active, a dismount steed
# button"): "off" while you ride it, "on" beside it, as the turn bar has in a fight (ui/turn_ui.gd _steed_chips), else "".
static func _steed_does(net) -> String:
	if net.is_dm() or Steed.of(net.ch).is_empty():
		return ""
	if Steed.riding(net.ch):
		return "off"
	var sh = load("res://ui/turn_ui.gd").pick_sheet(net.get_tree(), net.ch)
	return "on" if sh != null and sh._steed_gap() in [0, 1] else ""

static func _steed_chip(net, t: Dictionary, names: Control) -> void:
	var does := _steed_does(net)
	if does == "":
		return
	var c := K.P({"fill": Color(t.text, 0.06), "radius": 12, "border": t.accent, "bw": 1.0},
		K.L("Get off your steed" if does == "off" else "Ride your steed", t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	c.name = "WalkSteed"
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.tooltip_text = "Outside a fight it costs no feet"
	K.on_tap(c, func():
		var sh = load("res://ui/turn_ui.gd").pick_sheet(net.get_tree(), net.ch)
		if sh != null:
			sh._steed_ride(does == "on"))
	names.add_child(c)

# Speed outside a fight: "25 of 30 ft left" (Speed on, this device counted), else "".
static func feet_line(net) -> String:
	if not net.pace_counts():
		return ""
	if net.pace_done_here():
		return "Done moving"
	var kit: Dictionary = Fight.turn_kit(net.ch, Rules.compute(net.ch))
	return "%d of %d ft left" % [net.free_left(kit), TableNet.free_speed(kit)]

# Reset (as on a fight turn): back where this move started, the feet back. put_back(c, r) moves the
# token on this screen's map.
static func _reset_chip(net, t: Dictionary, put_back: Callable) -> Control:
	var rs := K.P({"fill": Color(t.text, 0.06), "radius": 10, "border": t.accent, "bw": 1.0}, K.L("Reset", t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 6, 12, 6])
	rs.name = "WalkReset"
	rs.mouse_filter = Control.MOUSE_FILTER_STOP
	rs.tooltip_text = "Back where this move started, your feet back"
	K.on_tap(rs, func():
		var sq: Array = net.free_reset()
		if sq.size() == 2 and put_back.is_valid():
			put_back.call(int(sq[0]), int(sq[1])))
	return rs

# Your move with the DM's Turns: the whole box is gold until Done (the user's pick D, 2027-01-02,
# mockups/shots/app/your-turn-options.jpg), its words and buttons dark. gold(t): a theme for what's in it.
static func mine(net) -> bool:
	return net.my_walk()

static func gold(t: Dictionary) -> Dictionary:
	var g := t.duplicate()
	# The theme's own dark (or, on a light theme, pale) colour, unless white or black reads better on its gold.
	var ink: Color = t.bg.fill2
	for c in [Color.WHITE, Color("#140f08")]:
		if reads(ink, t.accent) < 4.5 and reads(c, t.accent) > reads(ink, t.accent):
			ink = c
	g["text"] = ink
	g["text2"] = Color(ink, 0.82) if reads(Color(t.accent).blend(Color(ink, 0.82)), t.accent) >= 4.5 else ink
	g["accent"] = ink
	g["bg"] = (t.bg as Dictionary).merged({"fill2": t.accent}, true)
	return g

# How well one colour reads on the other (WCAG's contrast: 4.5 for small print).
static func reads(a: Color, b: Color) -> float:
	var x := a.srgb_to_linear().get_luminance() + 0.05
	var y := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(x, y) / minf(x, y)

static func box_style(net, t: Dictionary, radius: int) -> Dictionary:
	if mine(net):
		return {"fill": t.accent, "radius": radius, "border": Color(t.accent).lightened(0.35), "bw": 1.5}
	return {"fill": Color(t.sheet.fill, 0.96), "radius": radius, "border": t.accent, "bw": 1.5}

# Away (their phone asleep, another app): a small z after the name, as their token has on the map.
static func _name(net, d: String) -> String:
	return net.walk_name(d) + (" z" if net.walk_away(d) else "")

# "Eri's move", "Eri's move · away".
static func _whose(net, now: String) -> String:
	return "%s's move%s" % [net.walk_name(now), " · away" if net.walk_away(now) else ""]

const AWAY_DM := "They're away for a moment. The move waits for them; Next passes it on."

# The line itself: the names (the one moving in gold), "Your move" or whose, Done or Next.
static func row(net, t: Dictionary, narrow := false, put_back := Callable()) -> Control:
	if mine(net):
		t = gold(t)
	if not net.walk_on():
		return _pace_row(net, t, narrow, put_back)
	if net.walk_by_rounds():
		return _rounds_row(net, t, narrow, put_back)
	var dm: bool = net.is_dm()
	var me: String = net.device_id()
	var now: String = net.walk_mover()
	var names := K.flow(6, 4)
	for d in net.walk_order():
		var on: bool = d == now
		var c := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 12, "border": t.accent if on else Color(t.text2, 0.5), "bw": 1.0},
			K.L(_name(net, d), t.fb, 12, t.bg.fill2 if on else t.text2), [9, 2, 9, 2])
		c.name = "Walk_" + d.left(12)
		if dm and not on:
			c.mouse_filter = Control.MOUSE_FILTER_STOP
			c.tooltip_text = "Give %s the move" % net.walk_name(d)
			K.on_tap(c, func(): net.walk_op("give", d))
		names.add_child(c)
	_steed_chip(net, t, names)
	if dm:
		names.add_child(_order_chip(net, t))
	var said := "Nobody to take turns" if now == "" else ("Your move" if now == me else _whose(net, now))
	var sub := "Tap Done when you're there." if now == me else (AWAY_DM if dm and now != "" and net.walk_away(now) else "Tap a name to give them the move." if dm else "Moves wait for your turn.")
	var feet := feet_line(net) if now == me else ""
	if feet != "":
		said += " · " + feet  # the DM's Speed: up to your speed this move
	elif dm and net.pace_on():
		sub += " Each moves up to their speed."
	var words := K.VB(1, [K.L(said, t.fh, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	if not narrow:
		words.add_child(K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var out := K.HB(10, [K.expand(K.VB(4, [words, names]))])
	if now != "" and (now == me or dm):
		var b := K.P({"fill": t.accent, "radius": 10}, K.L("Done" if now == me else "Next", t.fb, 14, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
		b.name = "WalkDone"
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.tooltip_text = "Done moving: the next one's move" if now == me else "The next one's move"
		K.on_tap(b, func(): net.walk_op("done"))
		if now == me and net.pace_counts() and int(net.free_turn.get("moved", 0)) > 0:
			out.add_child(K.center_v(_reset_chip(net, t, put_back)))
		out.add_child(K.center_v(b))
	return out

# The DM's: the party's order box (ui/party_order.gd), after the names.
static func _order_chip(net, t: Dictionary) -> Control:
	var c := K.P({"fill": Color(0, 0, 0, 0), "radius": 12, "border": Color(t.accent, 0.7), "bw": 1.0}, K.L("Order ›", t.fb, 12, t.accent), [9, 2, 9, 2])
	c.name = "WalkOrder"
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.tooltip_text = "Set the party's order"
	K.on_tap(c, func(): load("res://ui/party_order.gd").open(net.get_tree(), t, net))
	return c

# "Bee", "Bee and Eri", "Bee, Eri and Kheldar".
static func _and(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, -1)) + " and " + str(names[-1])

# A button on the bar: gold (the main one) or outlined.
static func _btn(t: Dictionary, text: String, gold: bool, nm: String, tip: String, fn: Callable) -> Control:
	var b: Control
	if gold:
		b = K.P({"fill": t.accent, "radius": 10}, K.L(text, t.fb, 14, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
	else:
		b = K.P({"fill": Color(t.text, 0.06), "radius": 10, "border": t.accent, "bw": 1.0}, K.L(text, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 6, 12, 6])
	b.name = nm
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.tooltip_text = tip
	K.on_tap(b, fn)
	return b

# Turns with a fight begun (core/table_net.gd walk_by_rounds; the user's pick B, 2026-12-21,
# mockups/shots/app/walk-in-fight-options.jpg): the players outside it wait for its round's end, then
# move one at a time, then the fight's next round. The DM: the first time, Their moves or Stay with
# the fight; while they move, Next and Back to the fight; after Stay, Let them move.
static func _rounds_row(net, t: Dictionary, narrow: bool, put_back: Callable) -> Control:
	var dm: bool = net.is_dm()
	var me: String = net.device_id()
	var btw: bool = net.between_on()
	var ask: bool = btw and net.walk.btw.get("ask", false) == true
	var now: String = net.walk_mover()
	var left: Array = net.between_left() if btw else net.walk_order()
	var who := _and(net.walk_order().map(func(d): return net.walk_name(d)))
	var r: int = int(net.walk.btw.get("r", 1)) if btw else int(net.fight.get("round", 1))
	var said := ""
	var sub := ""
	var btns := []
	if net.walk_stay():
		said = "Staying with the fight"
		sub = ("The players outside it (%s) wait until it's over." % who) if dm else "The table chose to stay with the fight: you move when it's over, or when the DM adds you."
		if dm:
			btns.append(_btn(t, "Let them move", false, "WalkLet", "Their moves again, after this round", func(): net.walk_op("out_let")))
	elif ask:
		said = "Round %d is over" % (r - 1)
		if dm:
			sub = "%s %s outside the fight. Their moves now, one at a time? Ask the table first." % [who, "is" if net.walk_order().size() == 1 else "are"]
			btns.append(_btn(t, "Stay with the fight", false, "WalkStay", "Skip the players outside the fight until it's over", func(): net.walk_op("out_stay")))
			btns.append(_btn(t, "Their moves", true, "WalkGo", "The players outside the fight move, one at a time", func(): net.walk_op("out_go")))
		else:
			sub = "The DM is asking the table: your moves now, or stay with the fight?"
	elif btw:
		said = "Your move" if now == me else (_whose(net, now) if now != "" else "Their moves")
		var after: Array = left.filter(func(d): return d != now).map(func(d): return net.walk_name(d))
		sub = ("Then %s, then round %d." % [_and(after), r]) if after.size() else ("Then round %d of the fight." % r)
		if now == me:
			sub = "Tap Done when you're there. " + sub
			var feet := feet_line(net)
			if feet != "":
				said += " · " + feet
			if net.pace_counts() and int(net.free_turn.get("moved", 0)) > 0:
				btns.append(_reset_chip(net, t, put_back))
			btns.append(_btn(t, "Done", true, "WalkDone", "Done moving: the next one's move", func(): net.walk_op("done")))
		elif dm:
			if now != "" and net.walk_away(now):
				sub = AWAY_DM + " " + sub
			btns.append(_btn(t, "Back to the fight", false, "WalkBack", "Their moves are over: the fight's next round", func(): net.fight_op({"op": "next"})))
			if now != "":
				btns.append(_btn(t, "Next", true, "WalkDone", "The next one's move", func(): net.walk_op("done")))
	else:
		if dm:
			said = "Moves outside: after round %d" % maxi(1, r)
			sub = "%s %s when the fight's round is over." % [who, "moves" if net.walk_order().size() == 1 else "move"]
		else:
			said = "Waiting: round %d of %s" % [maxi(1, r), Fight.label(net.fight)]
			var cur: String = net.turn_name(Fight.entry(net.fight, str(net.fight.get("cur", ""))), true, "")
			sub = ("%s's turn. " % cur if cur != "" else "") + "Your move comes after the round."
	var names := K.flow(6, 4)
	for d in net.walk_order():
		var on: bool = d == now
		var still: bool = d in left
		var c := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 12, "border": t.accent if on else Color(t.text2, 0.5 if still or not btw else 0.25), "bw": 1.0},
			K.L(("✓ " if btw and not still else "") + _name(net, d), t.fb, 12, t.bg.fill2 if on else t.text2), [9, 2, 9, 2])
		c.name = "Walk_" + d.left(12)
		if dm and btw and not ask and not on and still:
			c.mouse_filter = Control.MOUSE_FILTER_STOP
			c.tooltip_text = "Give %s the move" % net.walk_name(d)
			K.on_tap(c, func(): net.walk_op("give", d))
		names.add_child(c)
	_steed_chip(net, t, names)
	if dm:
		names.add_child(_order_chip(net, t))
	var words := K.VB(1, [K.L(said, t.fh, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	if not narrow or ask or net.walk_stay():
		words.add_child(K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var col := K.VB(4, [words, names])
	var out := K.HB(10, [K.expand(col)])
	if btns.size() >= 2:
		# Two answers (the DM's question, Back and Next): their own row, under the words.
		var bar := K.HB(8, [K.expand(K.gap(0))])
		for b in btns:
			bar.add_child(b)
		col.add_child(bar)
	else:
		for b in btns:
			out.add_child(K.center_v(b))
	return out

# Speed without Turns: everyone moves at once, up to their speed. A player: what's left, Reset and
# Done; the DM: who's done, and Next (everyone's speed again). All done: everyone's again by itself.
static func _pace_row(net, t: Dictionary, narrow: bool, put_back: Callable) -> Control:
	var dm: bool = net.is_dm()
	var done: Array = net.pace.get("done", [])
	var names := K.flow(6, 4)
	for d in net.walk_order():
		var did: bool = d in done
		var c := K.P({"fill": Color(t.accent, 0.18) if did else Color(0, 0, 0, 0), "radius": 12, "border": t.accent if did else Color(t.text2, 0.5), "bw": 1.0},
			K.L(("✓ " if did else "") + _name(net, d), t.fb, 12, t.text if did else t.text2), [9, 2, 9, 2])
		c.name = "Walk_" + d.left(12)
		names.add_child(c)
	_steed_chip(net, t, names)
	var said := "Moves: up to each one's speed" if dm else ("Done: the others are still moving" if net.pace_done_here() else "Your speed · " + feet_line(net))
	var sub := ("Done: %d of %d. Next gives everyone their speed again." % [done.size(), net.walk_order(false).size()]) if dm \
		else ("Everyone moves again once they're all done." if net.pace_done_here() else "Move up to your speed, then tap Done. Reset puts you back.")
	var words := K.VB(1, [K.L(said, t.fh, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	if not narrow:
		words.add_child(K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var out := K.HB(10, [K.expand(K.VB(4, [words, names]))])
	if not dm and not net.pace_done_here() and int(net.free_turn.get("moved", 0)) > 0:
		out.add_child(K.center_v(_reset_chip(net, t, put_back)))
	if dm or not net.pace_done_here():
		var b := K.P({"fill": t.accent, "radius": 10}, K.L("Next" if dm else "Done", t.fb, 14, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
		b.name = "WalkDone"
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.tooltip_text = "Everyone's speed again" if dm else "Done moving this round"
		K.on_tap(b, func(): net.walk_op("pace_next" if dm else "pace_done"))
		out.add_child(K.center_v(b))
	return out

# What the box shows, and how (the narrow one has no second line), to make it again when it changes.
func _want_key(net) -> String:
	return state_key(net) + ("|narrow" if mv.size.y < 560 * K.S else "")

# The line again if what it shows changed, or if there's no box yet.
func refresh() -> void:
	var net = TableNet.running(get_tree())
	if net != null and (not (is_instance_valid(_panel) or is_instance_valid(_next)) or _want_key(net) != _key):
		_build()

# A new box, not seen yet. Its wrapped lines are measured before the box has its width, so for the
# first frame it is very tall (the user, 2026-12-13: "a modal flash", the box big over the map, then
# down at the bottom). It's laid out out of sight, and _process puts it where it goes next frame,
# when it has its real size; the one on the screen stays until then.
func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var net = TableNet.running(get_tree())
	var t: Dictionary = mv.t
	var narrow: bool = mv.size.y < 560 * K.S
	_key = _want_key(net)
	var m = mv
	if is_instance_valid(_next):
		_next.queue_free()
	_next = K.P(box_style(net, t, 14).merged({"shadow": true}), row(net, t, narrow, func(c: int, r: int): m.turn_reset_token(c, r)), [12, 6, 12, 6])
	_next.name = "WalkPanel"
	_next.mouse_filter = Control.MOUSE_FILTER_STOP
	_next.modulate.a = 0.0
	add_child(_next)
	_place(_next)  # its width now: the lines wrap to it while it's laid out

# At the bottom of the map, over the turn strip and the tracker, clear of a floating sheet.
func _place(panel: Control) -> void:
	if not is_instance_valid(panel) or not is_instance_valid(mv):
		return
	# Beside a floating sheet, the DM's rail and column where they reach the bottom (map_view.free_span).
	var bot := _bottom()
	var span: Vector2 = mv.free_span(Vector2(bot - panel.get_combined_minimum_size().y, bot))
	var left := span.x
	var right := span.y
	var w := minf(right - left - 24 * K.S, 520.0 * K.S)
	panel.custom_minimum_size.x = w
	panel.reset_size()
	panel.position = Vector2(left + (right - left - w) / 2.0, _bottom() - panel.get_combined_minimum_size().y)

func _bottom() -> float:
	var bottom: float = mv.size.y - 12 * K.S
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		if tu.has_method("covered_top") and tu.is_visible_in_tree():
			bottom = minf(bottom, tu.covered_top(mv.get_global_rect()) - mv.global_position.y - 8 * K.S)
	return bottom

var _was := []
var _key := ""
func _process(_d: float) -> void:
	if not is_instance_valid(mv):
		return
	if is_instance_valid(_next):
		# Laid out since it was built: its lines have their width, so it measures right. Placed, seen,
		# and it takes the old box's place.
		_place(_next)
		_next.modulate.a = 1.0
		if is_instance_valid(_panel):
			_panel.queue_free()
		_panel = _next
		_next = null
	# Turns and Speed off, the table gone, or this player in a fight now: no bar.
	if not shows(TableNet.running(get_tree())):
		queue_free()
		return
	# A move, Reset or Done: the line again (feet left, who's done).
	refresh()
	if not is_instance_valid(_panel):
		return
	var bot := _bottom()
	# The rail or the column came, went or grew down into the bar's band (Prep to Play: batch 7).
	var now := [mv.size, mv.avoid, _panel.get_combined_minimum_size(), bot, mv.free_span(Vector2(bot - _panel.get_combined_minimum_size().y, bot))]
	if now != _was:
		_was = now
		_place(_panel)
