# The party split: more than one fight on the map (the user as a DM, 2026-12-13: "when a combat is
# running in more than one place, put a button on the map, by the room (This Fight) and clicking on it
# swaps the combat to that room, and the DM can click at any time to different rooms"; their pick B + A
# of mockups/shots/app/split-fights-options.jpg). The DM's map shows a chip by each fight's room: the
# running one "Running · Round 3", each waiting one "This fight · Round 2", a tap there goes to it. At
# the end of a round, the next fight's round: a card with Stay here and Go (in 5 s), and Swap each
# round (its switch, off); the running chip's tap turns it off or on. No limit on how many fights (core/table_net.gd held).
# A room off screen keeps its chip at the map's edge, with an arrow (the UI audit #17).
# A paused fight (one saved on the map that the DM didn't pick up, starting another in another room; the
# user's pick B, 2026-12-21, mockups/shots/app/fight-resume-options.jpg) has a chip by its room too,
# "Paused · Round 3": a tap and it joins the fights ("clicking the chip has the paused fight join the
# fight rotation"); a hold, End it. The DM's device keeps them (core/table_net.gd fights_paused).
extends RefCounted

const K := preload("res://ui/kit.gd")
const Fight := preload("res://core/fight.gd")
const TableNet := preload("res://core/table_net.gd")
const EncPlace := preload("res://ui/enc_place.gd")

const GO_IN := 5  # seconds before Go swaps by itself

# Every fight on the table: the running one first, then the waiting ones (none: one fight or none).
static func fights(map) -> Array:
	var net = TableNet.running(map.get_tree()) if map.is_inside_tree() else null
	if net == null or not net.in_fight() or net.held.is_empty() or not map._dm_here() or not map._table_map(map.current()):
		return []  # (peeking at another map: not on its picture)
	return [net.fight] + net.held

# The paused fights of the map shown (the DM's, on the table's map).
static func paused(map) -> Array:
	var net = TableNet.running(map.get_tree()) if map.is_inside_tree() else null
	if net == null or not map._dm_here() or not map._table_map(map.current()):
		return []
	return (net.paused_here() as Array).map(func(s): return s.fight)

# kind: "run", "wait" or "paused".
static func _text(f: Dictionary, kind) -> String:
	if kind is bool:
		kind = "run" if kind else "wait"
	var r := int(f.get("round", 0))
	var when := "Round %d" % r if r > 0 else "initiative"
	return {"run": "Running · ", "wait": "This fight · ", "paused": "Paused · "}.get(kind, "") + when

# Where a fight's chip sits on screen: on the top wall of its room or box (the whole map: its top
# left corner), the same size at any zoom.
static func _rect(map, f: Dictionary, kind) -> Rect2:
	if kind is bool:
		kind = "run" if kind else "wait"
	var a: Dictionary = f.get("area", {}) if f.get("area") is Dictionary else {}
	var pts := EncPlace._outline(map.current(), {"room": str(a.get("room", "")), "box": a.get("box", []) if a.get("box") is Array else []})
	var lo := Vector2.ZERO
	if not pts.is_empty():
		lo = pts[0]
		for p in pts:
			lo = lo.min(p)
	var at: Vector2 = EncPlace._to_screen(map, lo) + Vector2(6, -14) * K.S
	var fs := int(13 * K.S)
	var w: float = map.t.fb.get_string_size(_text(f, kind), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (24 if kind == "run" else 40) * K.S
	return Rect2(at, Vector2(w, 28 * K.S))

# Every fight's chip as drawn: [the fight, its rect, the arrow's way or ZERO]. A room off screen
# (zoomed in) keeps its chip in sight at the map's edge, with an arrow to the room (the UI audit #17,
# the user's pick D, 2026-12-20: the turn order's "more fights" chips went); kept apart, not stacked.
static func placed(map) -> Array:
	var out := []
	var area: Rect2 = map._view_area().grow(-8 * K.S)
	var list := fights(map)
	var kinds := []
	for i in list.size():
		kinds.append("run" if i == 0 else "wait")
	for f in paused(map):
		list.append(f)
		kinds.append("paused")
	for i in list.size():
		var f: Dictionary = list[i]
		var r := _rect(map, f, kinds[i])
		var dir := Vector2.ZERO
		if area.size.x > r.size.x + 20 * K.S and area.size.y > r.size.y and not area.encloses(r):
			var corner := r.position + Vector2(-6, 14) * K.S  # the room's top left (_rect)
			var off := not area.has_point(corner)
			if off:
				r.size.x += 18 * K.S  # room for the arrow
			r.position = Vector2(clampf(r.position.x, area.position.x, area.end.x - r.size.x), clampf(r.position.y, area.position.y, area.end.y - r.size.y))
			if off:
				dir = (corner - r.get_center()).normalized()
		var up := r.get_center().y > area.get_center().y  # in the lower half: stacked upwards, kept on screen
		for _k in out.size():
			var hit := false
			for o in out:
				var orr: Rect2 = o[1]
				if orr.grow(3 * K.S).intersects(r):
					r.position.y = orr.position.y - r.size.y - 6 * K.S if up else orr.end.y + 6 * K.S
					hit = true
			if not hit:
				break
		out.append([f, r, dir, kinds[i]])
	return out

static func draw(map, c: Control) -> void:
	var list := placed(map)
	for i in list.size():
		var f: Dictionary = list[i][0]
		var kind: String = list[i][3]
		var running := kind == "run"
		var r: Rect2 = list[i][1]
		var dir: Vector2 = list[i][2]
		var gold: Color = map.t.accent
		var sb := StyleBoxFlat.new()
		sb.bg_color = gold if running else Color(map.t.bg.fill2, 0.92)
		sb.border_color = gold if kind != "paused" else Color(map.t.text2, 0.8)
		sb.set_border_width_all(int(maxf(1.0, 2.0 * K.S)))
		sb.set_corner_radius_all(int(14 * K.S))
		c.draw_style_box(sb, r)
		var tx := r.position.x + 12 * K.S
		if kind == "paused":  # two bars: paused
			var m := Vector2(r.position.x + 16 * K.S, r.position.y + r.size.y / 2)
			for dx in [-3.0, 3.0]:
				c.draw_rect(Rect2(m + Vector2(dx * K.S - 1.5 * K.S, -6 * K.S), Vector2(3 * K.S, 12 * K.S)), map.t.text2)
			tx = r.position.x + 28 * K.S
		elif not running:  # a play triangle: go there
			var m := Vector2(r.position.x + 16 * K.S, r.position.y + r.size.y / 2)
			var s := 6.0 * K.S
			c.draw_colored_polygon(PackedVector2Array([m + Vector2(-s * 0.6, -s), m + Vector2(-s * 0.6, s), m + Vector2(s, 0)]), gold)
			tx = r.position.x + 28 * K.S
		c.draw_string(map.t.fb, Vector2(tx, r.position.y + r.size.y / 2 + 5 * K.S), _text(f, kind), HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * K.S),
			map.t.bg.fill2 if running else (map.t.text2 if kind == "paused" else map.t.text))
		if dir != Vector2.ZERO:  # off screen: an arrow at its end, to the room
			var m := Vector2(r.end.x - 13 * K.S, r.position.y + r.size.y / 2)
			var s := 6.0 * K.S
			var n := Vector2(-dir.y, dir.x)
			c.draw_colored_polygon(PackedVector2Array([m + dir * s, m - dir * s * 0.7 + n * s * 0.8, m - dir * s * 0.7 - n * s * 0.8]),
				map.t.bg.fill2 if running else gold)

# The fight whose chip is under a tap, or "" ("paused:<id>" for a paused one).
static func at(map, p: Vector2) -> String:
	for it in placed(map):
		if (it[1] as Rect2).grow(6 * K.S).has_point(p):
			return ("paused:" if it[3] == "paused" else "") + str((it[0] as Dictionary).get("id", ""))
	return ""

# A tap on a chip: a waiting fight, go there; the running one, its card (the swap after each round).
static func tap(map, id: String) -> void:
	var net = TableNet.running(map.get_tree())
	if net == null:
		return
	if id.begins_with("paused:"):  # it joins the fights (or runs, when none does)
		var f: Dictionary = {}
		for x in paused(map):
			if "paused:" + str(x.get("id", "")) == id:
				f = x
		var lbl := Fight.label(f)
		var others: bool = net.in_fight()
		net.fight_unpause(id.trim_prefix("paused:"))
		map.map_note("%s is back: %s." % [lbl.substr(0, 1).to_upper() + lbl.substr(1),
			"it waits with the others; This fight by its room goes there" if others else "it runs again"], Callable(), 6.0)
		map._rebuild_bar()
		map._canvas.queue_redraw()
		return
	if id != str(net.fight.get("id", "")):
		net.fight_op({"op": "swap", "id": id})
		return
	var t: Dictionary = map.t
	var n: int = 1 + net.held.size()
	var v := K.VB(8, [K.L("%d fights at once" % n, t.fh, 19, t.accent),
		K.L("Tap This fight by a room to go there. The fight you leave waits as it stopped: the same round and turn.", t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	# "Swap each round", a switch here and on the round's card: one name (the UI audit #17).
	var row := K.HB(10)
	var flip := func(self_ref: Callable):
		for c in row.get_children():
			c.queue_free()
		var ch: Control = _swap_switch(map, net, func(): self_ref.call(self_ref))
		row.add_child(K.expand(K.L("Swap each round", t.fb, 14, t.text)))
		row.add_child(K.center_v(ch))
	flip.call(flip)
	v.add_child(row)
	v.add_child(K.L("On: at the end of each round, the next fight's round (Stay here keeps you).", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	map._pop(v, Vector2(maxf(12, (map.size.x / K.S - 360) / 2), 52), 260.0)

# A hold on a paused fight's chip: End it, or keep it. true when the hold was on one.
static func hold(map, p: Vector2) -> bool:
	var id := at(map, p)
	if not id.begins_with("paused:"):
		return false
	var net = TableNet.running(map.get_tree())
	var t: Dictionary = map.t
	var f: Dictionary = {}
	for x in paused(map):
		if "paused:" + str(x.get("id", "")) == id:
			f = x
	var v := K.VB(8, [K.L("A paused fight", t.fh, 19, t.accent),
		K.L("%s, %s. Tap its chip and it joins the fights." % [Fight.label(f), TableNet.fight_at_text({"fight": f}).to_lower()], t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var end: Control = map._chip(K.L("End it", t.fb, 14, t.text), func():
		map._close_pop()
		if net != null:
			net.fight_end_paused(id.trim_prefix("paused:"))
		map._canvas.queue_redraw())
	end.name = "EndPaused"
	v.add_child(K.HB(8, [end, map._chip(K.L("Keep it", t.fb, 14, t.text2), map._close_pop)]))
	map._pop(v, Vector2(maxf(12, (map.size.x / K.S - 360) / 2), 52), 220.0)
	return true

# The switch: Off | On, named SwapRounds. then: after a flip.
static func _swap_switch(map, net, then: Callable) -> Control:
	var ch: Control = map._slide_chip("Off", "On", net.swap_rounds, func():
		net.swap_rounds = not net.swap_rounds
		then.call())
	ch.name = "SwapRounds"
	ch.tooltip_text = "At the end of each round, the next fight's round"
	return ch

# ---------- the swap after each round ----------

# The fight changed: a new round in the running one, with others waiting: the card (the DM's).
static func watch(map) -> void:
	var net = TableNet.running(map.get_tree()) if map.is_inside_tree() else null
	if net != null and net.between_on():
		return  # the players outside the fights move first: the card comes after (the round seen then)
	var seen: Array = map.get_meta("fc_seen", ["", 0])
	var id := str(net.fight.get("id", "")) if net != null and net.in_fight() else ""
	var r := int(net.fight.get("round", 0)) if id != "" else 0
	map.set_meta("fc_seen", [id, r])
	var card: Control = map.get_node_or_null("RoundOver")
	if card != null and (str(card.get_meta("fight", "")) != id or r < int(card.get_meta("round", 0))):
		card.queue_free()  # the DM went elsewhere, the fight ended, or Undo took the round back
		card = null
	if id == "" or id != str(seen[0]) or r <= int(seen[1]) or int(seen[1]) <= 0 or fights(map).is_empty() or not net.swap_rounds:
		return
	if card != null:
		card.queue_free()
	_round_over(map, net, int(seen[1]))

static func _round_over(map, net, was_round: int) -> void:
	var t: Dictionary = map.t
	var nxt: Dictionary = net.held[0]
	var go_l := K.L("Go (%d)" % GO_IN, t.fb, 15, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER)
	var stay := K.P({"fill": Color(t.text, 0.06), "radius": 12, "border": t.accent, "bw": 1.0}, K.L("Stay here", t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_CENTER), [16, 8, 16, 8])
	stay.name = "RoundStay"
	var gob := K.P({"fill": t.accent, "radius": 12}, go_l, [16, 8, 16, 8])
	gob.name = "RoundGo"
	var r := int(nxt.get("round", 0))
	# Swapping off from here too, not only behind the Running chip (the downside of 2026-12-13): its
	# switch, by the same name (the UI audit #17: it was "Always stay here (no more swaps)").
	var card_ref := [null]
	var always := _swap_switch(map, net, func():
		if not net.swap_rounds:
			net.say("swap_off", "Swap each round is off. Tap the Running chip to turn it on again.", 5.0)
		if is_instance_valid(card_ref[0]):
			card_ref[0].queue_free())
	var v := K.VB(6, [K.L("Round %d is over here." % was_round, t.fh, 18, t.text),
		K.L("Next: %s, %s." % [Fight.label(nxt), "round %d" % r if r > 0 else "initiative"], t.fb, 14, t.text2),
		K.HB(10, [stay, gob]), K.center(K.HB(8, [K.center_v(K.L("Swap each round", t.fb, 12, t.text2)), K.center_v(always)]))])
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 14, "border": t.accent, "bw": 2.0, "shadow": true}, v, [16, 12, 16, 12])
	card.name = "RoundOver"
	card_ref[0] = card
	card.custom_minimum_size.x = minf(380.0 * K.S, map.size.x - 24 * K.S)
	card.set_meta("fight", str(net.fight.get("id", "")))
	card.set_meta("round", int(net.fight.get("round", 0)))
	card.set_meta("cc_stay", true)  # through a map refresh (a move during the countdown)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var left := [GO_IN]
	var go := func():
		if is_instance_valid(card) and not card.is_queued_for_deletion():
			card.queue_free()
			if net.in_fight() and net.held.any(func(h): return str(h.get("id", "")) == str(nxt.get("id", ""))):
				net.fight_op({"op": "swap", "id": str(nxt.get("id", ""))})
	K.on_tap(stay, func(): card.queue_free())
	K.on_tap(gob, go)
	map.add_child(card)
	card.reset_size()
	var area: Rect2 = map._view_area()
	card.position = Vector2(area.position.x + (area.size.x - card.size.x) / 2.0, area.position.y + 56 * K.S)
	var tm := Timer.new()
	tm.wait_time = 1.0
	card.add_child(tm)
	tm.timeout.connect(func():
		left[0] -= 1
		go_l.text = "Go (%d)" % maxi(0, left[0])
		if left[0] <= 0:
			go.call())
	tm.start()
