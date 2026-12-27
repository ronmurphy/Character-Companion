# A door's card (the user's picks, 2026-12-10, mockups/shots/app/door-check-options.jpg).
#   C, a player: tap a door's outline for what you can do there (data/checks.json, core/checks.gd):
#     open or shut it, lock it (a bonus action in a fight), pick the lock (Sleight of Hand, with
#     Thieves' Tools), force it open (Athletics). Beside the door only; in a fight, on your turn and
#     at its cost. The roll's result shows on the card, and the history gets the line (its DC only
#     on the DM's screen, with an Undo there).
#   Y, the DM: a monster's walk stops at a locked door and bashes it (Strength (Athletics) against
#     the door's DC): the roll comes first, then the DM picks what happens, the dice's answer ticked
#     green (the user: "if a check is passed on the options, put a green tick mark on it, this gives
#     the dm the channce to override it").
extends RefCounted

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const Checks := preload("res://core/checks.gd")
const TableNet := preload("res://core/table_net.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const MP := preload("res://core/map_photo.gd")

# Tests: answer the DM's bash card without it (1: it bursts, 0: it holds, 2: as the dice say).
static var auto := -1

# The locked doors this device's player has tried (Open it answered "It's locked."): until then a
# door locked from the other side looks shut to them (the user, 2026-12-10). Map file|ends → when.
# Kept on the device, so a restart doesn't forget them (the user: "save it in the map, yes").
static var found := {}
static var found_file := "user://doors_found.json"  # tests: their own
static var _read := false

static func _found() -> Dictionary:
	if not _read:
		_read = true
		var d = JSON.parse_string(FileAccess.get_file_as_string(found_file)) if FileAccess.file_exists(found_file) else null
		if d is Dictionary:
			found.merge(d)
	return found

static func _keep() -> void:
	if found.size() > 400:  # the oldest go: a long campaign's doors
		var ks := found.keys()
		ks.sort_custom(func(x, y): return float(found[x]) < float(found[y]))
		for k in ks.slice(0, found.size() - 300):
			found.erase(k)
	var f := FileAccess.open(found_file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(found))

# Waits for the DM's pick on the bash card (or the card closing: the dice's answer).
class Wait extends RefCounted:
	signal done(ok: bool)
	var said := false
	func say(ok: bool) -> void:
		if not said:
			said = true
			done.emit(ok)

# The door whose outline is near p (a player's map: a door they can see), else -1. reach: in
# squares; the map's menu looks a little wider, for a door beside the token held.
static func door_near(mv, p: Vector2, reach := 0.5) -> int:
	var walls: Array = Walls.of(mv.current())
	if walls.is_empty():
		return -1
	var look: String = Walls.door_tex(mv.current())
	var q: Vector2 = mv.squares_at(p)
	var best := -1
	var best_d := reach  # squares: the outline is a third of a square across; a finger is wider
	for k in walls.size():
		var w = walls[k]
		if not (w is Dictionary) or str(w.get("k", "")) != "door" or Walls.secret_shut(w, look):
			continue
		var d := q.distance_to(Geometry2D.get_closest_point_to_segment(q, Walls.a_of(w), Walls.b_of(w)))
		if d < best_d and seen(mv, w):
			best = k
			best_d = d
	return best

# Whether the player sees a side of the door: as its outline is drawn (ui/fx/map_shade.gd).
static func seen(mv, w: Dictionary) -> bool:
	return MapShade.door_seen(mv._shade if is_instance_valid(mv._shade) else null, w)

# A door, by its map and its ends (either way round), for what this player has found out about it.
static func _key(mv, w: Dictionary) -> String:
	var a: Vector2 = Walls.a_of(w).snapped(Vector2(0.01, 0.01))
	var b: Vector2 = Walls.b_of(w).snapped(Vector2(0.01, 0.01))
	if b.x < a.x or (is_equal_approx(b.x, a.x) and b.y < a.y):
		var x := a
		a = b
		b = x
	return "%s|%s|%s" % [MP.map_file(mv.current()), a, b]

# The door as the player takes it to be, from p (core/checks.gd door_state): a lock on the other
# side looks "shut" until they've tried it.
static func looks(mv, w: Dictionary, p: Vector2) -> String:
	var st := Checks.door_state(w, p)
	if st != "locked":
		if _found().erase(_key(mv, w)):  # opened or unlocked since: if it's locked again, it's news again
			_keep()
		return st
	return st if _found().has(_key(mv, w)) else "shut"

# The door's state in a word, for the map's menu ("The door…  shut").
static func state_word(mv, w: Dictionary) -> String:
	var me: int = mv._my_token()
	var p: Vector2 = _mid(mv, mv._tokens()[me]) if me >= 0 else Vector2(-1e6, -1e6)
	return {"open": "open", "shut": "shut", "mine": "locked from your side", "locked": "locked"}[looks(mv, w, p)]

# The middle of a token, in squares.
static func _mid(mv, tk: Dictionary) -> Vector2:
	return Vector2(int(tk.get("c", 0)), int(tk.get("r", 0))) + Vector2.ONE * mv._span(tk) / 2.0

static func _rect(mv, tk: Dictionary) -> Rect2i:
	return Rect2i(int(tk.get("c", 0)), int(tk.get("r", 0)), mv._span(tk), mv._span(tk))

# Beside the door's middle, on its right (else its left), as the map's menu sits.
static func _at(mv, w: Dictionary) -> Vector2:
	var mid: Vector2 = mv._sq_px((Walls.a_of(w) + Walls.b_of(w)) / 2.0)
	var wd: float = 324 * K.S
	var half: float = mv._grid()[1].x * mv._scale / 2.0
	var at := Vector2(mid.x + half + 8 * K.S, clampf(mid.y - 30 * K.S, 8 * K.S, maxf(8 * K.S, mv.size.y - 200 * K.S)))
	if at.x + wd > mv.size.x:
		at.x = maxf(8 * K.S, mid.x - half - 8 * K.S - wd)
	return at / K.S

# ---------- C: a player's card ----------

# Why a player can't do it now ("" if they can): not beside the door, not their turn, its cost spent.
static func why_not(mv, w: Dictionary, c: Dictionary) -> String:
	var need := Checks.missing(mv.ch, c)
	if need != "":
		return "needs " + need  # nothing to pick it with (the user, 2026-12-10)
	var me: int = mv._my_token()
	if me < 0:
		return "Your token isn't on this map."
	if not Walls.beside(w, _rect(mv, mv._tokens()[me])):
		return "Walk up to the door first."
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null:
		return ""
	# Outside the fight (none on, or one this player isn't in): when they may walk, they may open it
	# (the walking turns, Turns: their move; between the fight's rounds; the DM's Pause). It said "On
	# your turn." to a player outside the fight (the user's test, 2026-12-21: Boston couldn't open a door
	# on his move between the rounds).
	if not _fighting(net):
		return net.act_block("move")
	if not net.is_my_turn():
		return "On your turn."
	var tu: Dictionary = net.my_turn()
	match cost_now(net, c):
		"action":
			if tu.get("action", false) == true or int(tu.get("attacks", 0)) > 0:
				return "Your action is used this turn."
		"bonus":
			if tu.get("bonus", false) == true:
				return "Your bonus action is used this turn."
	return ""

# A door opened or shut is the turn's one free object (both years; the turn's "obj", as ui/turn_ui.gd _gear_used
# counts it): a second object that turn takes the action.
static func cost_now(net, c: Dictionary) -> String:
	var cost := str(c.get("cost", "free"))
	if cost == "free" and not c.is_empty() and net != null and _fighting(net) and net.is_my_turn() and str(net.my_turn().get("obj", "")) != "":
		return "action"
	return cost

# This device's player is in the fight on now (not outside it, or in another room's waiting one).
static func _fighting(net) -> bool:
	return net.in_fight() and not net.my_entry().is_empty()

# The card for door k. said: a roll's result to show at its top ({title, sum, text, ok, line}).
static func open(mv, k: int, said := {}) -> void:
	var walls: Array = Walls.of(mv.current())
	if k < 0 or k >= walls.size():
		return
	var t: Dictionary = mv.t
	var w: Dictionary = walls[k]
	var me: int = mv._my_token()
	var p: Vector2 = _mid(mv, mv._tokens()[me]) if me >= 0 else Vector2(-1e6, -1e6)
	var st := looks(mv, w, p)
	var v := K.VB(4)
	v.name = "DoorCard"
	var state_l: Array = {"open": ["Open", t.text2], "shut": ["Shut", t.text2], "mine": ["Locked from your side", t.accent], "locked": ["Locked", t.danger]}[st]
	v.add_child(K.P({"fill": Color(0, 0, 0, 0)}, K.HB(8, [K.expand(K.L("Door", t.fh, 17, t.text)), K.center_v(K.L(state_l[0], t.fb, 13, state_l[1]))]), [8, 2, 8, 4]))
	if not said.is_empty():
		var col: Color = said.get("col", t.success if said.get("ok", false) else t.danger)
		var line: Array = [K.expand(K.center_v(K.L(str(said.get("text", "")), t.fb, 15, col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))]
		if str(said.get("total", "")) != "":
			line.push_front(K.center_v(K.L(str(said.total), t.fh, 26, col)))
		var box := K.VB(2, [K.L(str(said.get("title", "")), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.HB(8, line)])
		if str(said.get("sum", "")) != "":
			box.add_child(K.L(str(said.sum), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if str(said.get("line", "")) != "":
			box.add_child(K.L(str(said.line), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var res := K.P({"fill": Color(col, 0.1), "radius": 8, "border": Color(col, 0.6), "bw": 1.0}, box, [10, 6, 10, 8])
		res.name = "DoorResult"
		v.add_child(res)
	var acts := Checks.door_acts(w, p, st)
	var stop := why_not(mv, w, {})  # not on the map, not beside it, not your turn: said once, the rows greyed
	if stop != "":
		v.add_child(K.P({"fill": Color(0, 0, 0, 0)}, K.L(stop, t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), [8, 2, 8, 4]))
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var fight: bool = net != null and _fighting(net)  # its cost (bonus action) only for one in the fight
	for c in acts:
		var why := why_not(mv, w, c)
		var second: bool = cost_now(net, c) != str(c.get("cost", "free"))
		c = c.merged({"cost": cost_now(net, c)}, true)
		var sub := Checks.skill_name(str(c.get("skill", ""))) if c.get("roll", false) == true else ""
		if fight and Checks.cost_said(c) != "":
			sub = (sub + " · " if sub != "" else "") + Checks.cost_said(c) + (" (a second object)" if second else "")
		if why != "" and why != stop:
			sub = why
		v.add_child(_row(mv, c, sub, why == "", func(): act(mv, w.a, w.b, c)))
	mv._pop(v, _at(mv, w))

static func _row(mv, c: Dictionary, sub: String, live: bool, fn: Callable) -> Control:
	var t: Dictionary = mv.t
	var col: Color = (t.danger if str(c.get("id", "")) == "force_door" else t.text) if live else Color(t.text2, 0.7)
	var parts: Array = [K.expand(K.L(str(c.name), t.fb, 15, col))]
	if sub != "":
		parts.append(K.center_v(K.L(sub, t.fb, 12, t.text2)))
	var p := K.P({"fill": Color(t.text, 0.04 if live else 0.02), "radius": 8}, K.HB(8, parts), [10, 9, 10, 9])
	p.name = "Door_" + str(c.get("id", ""))
	if live:
		K.on_tap(p, func():
			mv._close_pop()
			fn.call())
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# The player does it: the roll (their sheet; their own d20 with real dice), then the door changes
# on their map and the host's, the turn spends its cost, the history gets the line, and the card
# comes back with the result.
static func act(mv, a, b, c: Dictionary) -> void:
	var walls: Array = Walls.of(mv.current())
	var k := Checks.find_door(walls, a, b)
	var me: int = mv._my_token()
	if k < 0 or me < 0:
		return
	var t: Dictionary = mv.t
	var w: Dictionary = walls[k]
	var side := Walls.side_of(w, _mid(mv, mv._tokens()[me]))
	var ch: Dictionary = mv.ch
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var who := TableNet.char_name(ch)
	var was := Checks.door_was(w)
	var does := str(c.get("does", ""))
	if does in ["open", "lock"] and Checks.door_state(w, _mid(mv, mv._tokens()[me])) == "locked":
		_tried(mv, w, c, net, who)  # a lock they hadn't found yet: no roll, no cost
		return
	var r := {}
	if c.get("roll", false) == true:
		var dcn := Checks.dc(w, c)
		var d20 := -1
		var luck := ""  # a halfling's 1 typed and rolled again: what to say
		# Allies' Help on my next check (core/fight.gd help_checks): one for this check's skill, its
		# tool, or (2014) its ability: a door is a task.
		# In a fight or out of one (core/help_out.gd).
		var hc: Dictionary = load("res://core/help_out.gd").got(net, ch, Checks.skill_name(str(c.get("skill", ""))), str(c.get("ability", "")), str(c.get("tool", "")), true)
		if RollPad.real_dice():
			var pb := Checks.player_bonus(ch, c)
			var how: Dictionary = Checks.player_mode(ch, pb, str(hc.get("name", "")))
			var note := ("%s: roll two d20s and keep the %s. (%s)" % ["Advantage" if how.mode == "adv" else "Disadvantage", "higher" if how.mode == "adv" else "lower", how.why]) if how.mode != "" else str(how.why)
			var got: Dictionary = await RollPad.ask(mv.get_tree(), t, str(c.name), "d20", int(pb.bonus) - int(how.minus), note)
			# A halfling's 1: rolled again, and the new roll counts (core/play.gd lucky).
			if got.has("n") and int(got.n) == 1 and is_instance_valid(mv) and mv.is_inside_tree():
				got = await RollPad.lucky_again(mv.get_tree(), t, str(c.name), int(pb.bonus), got, load("res://core/play.gd").lucky(ch), str(how.mode))
			if got.has("cancel") or not is_instance_valid(mv) or not mv.is_inside_tree():
				return
			d20 = int(got.get("n", -1))
			luck = str(got.get("luck", ""))
		r = Checks.roll_player(ch, c, dcn, d20, str(hc.get("name", "")))
		if luck != "":
			r.line = luck
		await _again(mv, t, ch, c, r, d20 >= 1)
		if not is_instance_valid(mv) or not mv.is_inside_tree():
			return
		if hc.get("out", false) == true:
			net.help_out_done(hc.bys)
		else:
			for by in hc.get("bys", []):
				net.fight_op({"op": "help_used", "id": str(hc.id), "kind": "check", "by": str(by)})
		if not r.ok:
			does = ""
	var fight: bool = net != null and net.is_my_turn() and Checks.cost_said(c) != ""
	if fight:
		net.turn_use("action" if str(c.cost) == "action" else "bonus", str(c.name))
	elif net != null and _fighting(net) and net.is_my_turn():
		net.my_turn()["obj"] = "a door"
	if does != "":
		walls = Walls.of(mv.current())  # found again: the host's may have come in meanwhile
		k = Checks.find_door(walls, a, b)
		if k >= 0:
			Checks.apply(walls[k], does, side, not (net != null and net.is_dm()))
			mv.walls_saved()
			if net != null and net.role == "guest":
				net.door_do(a, b, does, side)
	var text := str(c.get("ok", "")) if r.is_empty() or r.ok else str(c.get("fail", ""))
	if net != null and net.role != "" and (not r.is_empty() or does in ["lock", "unlock"]):
		var e := {"k": "check", "who": who, "what": str(c.name), "a": a, "b": b, "dev": net.device_id(), "said": text, "at": Time.get_unix_time_from_system()}
		if fight:
			e["cost"] = Checks.cost_said(c)
		if not r.is_empty():
			e.merge({"total": int(r.total), "dc": int(r.dc), "ok": r.ok == true, "d": int(r.d)})
			# The roll log (ui/combat_log.gd): advantage's words, then the d20 and bonus; its DC the DM's.
			var CL = load("res://ui/combat_log.gd")
			e["rolls"] = ([CL.roll("", str(r.line))] if str(r.get("line", "")) != "" else []) + [CL.d20(str(r.get("label", "")), int(r.d), int(r.total), "DC %d" % int(r.dc)) if (r.get("plus", []) as Array).is_empty() else CL.roll(str(r.get("label", "")), "d20 " + Checks.sum_said(r), "DC %d" % int(r.dc))]
		if does != "":
			e["was"] = was
		net.log_put(e)
	if r.is_empty():
		mv.map_note(text, Callable(), 3.0)
		return
	if int(r.d) == 20 or int(r.d) == 1:
		load("res://core/sfx.gd").natural(mv.get_tree(), int(r.d))
	open(mv, k if k >= 0 else Checks.find_door(Walls.of(mv.current()), a, b), {"ok": r.ok, "total": int(r.total), "text": text,
		"title": "%s · %s" % [who, str(c.name)], "sum": "%s: d20 %s" % [str(r.label), Checks.sum_said(r)], "line": str(r.line)})

# What can still help the check (core/again.gd: Tactical Mind, Stroke of Luck, a bard's die…), when it failed and can
# still be turned: r (core/checks.gd roll_player) becomes what it came to.
static func _again(mv, t: Dictionary, ch: Dictionary, c: Dictionary, r: Dictionary, own: bool) -> void:
	var Again = load("res://core/again.gd")
	var Hold = load("res://ui/hold_turn.gd")
	var tree: SceneTree = mv.get_tree()
	var hold: Node = Hold.start(mv)
	var q := {"kind": "check", "host": mv, "hidden": true, "title": str(c.name), "what": str(r.get("label", "")), "d": int(r.d), "dice": r.dice, "bonus": int(r.bonus), "minus": int(r.minus),
		"might": load("res://core/class_play.gd").might(ch, "check", str(Checks.player_bonus(ch, c).ab)), "dc": int(r.dc), "real": own}
	if not load("res://core/item_play.gd").chosen(ch, "Guidance", Checks.skill_name(str(c.get("skill", "")))).is_empty():  # 2024's, on its skill
		q["plus"] = [[load("res://core/play.gd").roll("1d4").total, "Guidance"]]
	await load("res://ui/again.gd").offer(tree, t, ch, q)
	Hold.let_go(hold)
	if (q.used as Array).is_empty() and (q.plus as Array).is_empty():
		return
	r.d = int(q.d)
	r["plus"] = q.plus
	r.total = Again.total(q)
	r.ok = int(r.total) >= int(r.dc)
	r.line = "; ".join(([str(r.line)] if str(r.line) != "" else []) + q.notes)
	load("res://ui/dice_moment.gd").save(tree, ch)  # what it cost
	tree.call_group("cc_sheets", "outside_hit", 0)

# The player tried the handle of a door locked from the other side: "It's locked.", on their card
# (now with Pick the lock and Force it open) and in the history. Trying it costs nothing.
static func _tried(mv, w: Dictionary, c: Dictionary, net, who: String) -> void:
	_found()[_key(mv, w)] = Time.get_unix_time_from_system()
	_keep()
	var text := "It's locked."
	if net != null and net.role != "":
		net.log_put({"k": "check", "who": who, "what": str(c.name), "a": w.a, "b": w.b, "dev": net.device_id(), "said": text, "at": Time.get_unix_time_from_system()})
	open(mv, Checks.find_door(Walls.of(mv.current()), w.a, w.b), {"ok": false, "col": mv.t.accent, "text": text, "title": "%s · %s" % [who, str(c.name)]})

# ---------- Y: the DM's pick on a monster's bash ----------

# The monster's bash was rolled (r: core/checks.gd roll_monster): the DM picks what happens, the
# dice's answer ticked green; a tap outside the card goes with the dice. True: the door bursts open.
static func dm_bash(mv, tk: Dictionary, w: Dictionary, r: Dictionary) -> bool:
	if auto >= 0:
		return r.ok == true if auto == 2 else auto == 1
	var t: Dictionary = mv.t
	var c := Checks.of("bash_door")
	var v := K.VB(6)
	v.name = "BashCard"
	v.add_child(K.L("%s bashes the door" % str(tk.get("name", "It")), t.fh, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("%s: %s vs DC %d" % [Checks.said(c), Checks.sum_said(r), int(r.dc)], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	return await _dm_pick(mv, v, r, [[true, str(c.get("ok", "It bursts open.")), "it walks on"], [false, str(c.get("fail", "The door holds.")), "it stops at the door"]], _at(mv, w), "Bash_")

# A monster searches for a player who's hidden (core/hide.gd; ui/dm_card.gd search_for), the same way. True: found.
static func dm_search(mv, tk: Dictionary, who: String, r: Dictionary, at: Vector2) -> bool:
	if auto >= 0:
		return r.ok == true if auto == 2 else auto == 1
	var t: Dictionary = mv.t
	var c := Checks.of("search")
	var v := K.VB(6)
	v.name = "SearchCard"
	v.add_child(K.L("%s searches for %s" % [str(tk.get("name", "It")), who], t.fh, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("%s: %s vs %s's %d" % [Checks.said(c), Checks.sum_said(r), who, int(r.dc)] + ((" (%s)" % str(r.why)) if str(r.get("why", "")) != "" else ""), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	return await _dm_pick(mv, v, r, [[true, Checks.on_name(str(c.ok), who) + ".", "not hidden any more"], [false, Checks.on_name(str(c.fail), who) + ".", "still hidden"]], at, "Search_")

# The two ways it can go, the dice's ticked; the DM's tap, or the dice's own when the card is closed.
static func _dm_pick(mv, v: Control, r: Dictionary, opts: Array, at: Vector2, tag: String) -> bool:
	var t: Dictionary = mv.t
	var wait := Wait.new()
	for opt in opts:
		var dice: bool = opt[0] == (r.ok == true)
		var col: Color = t.success if opt[0] else t.danger
		var mark: Control = K.glyph("check", t.success, 20) if dice else K.drawn(Vector2(20, 20), func(cc: Control):
			cc.draw_arc(cc.size / 2.0, 7 * K.S, 0, TAU, 20, Color(t.text2, 0.6), 1.5 * K.S, true))
		var words := K.VB(0, [K.L(str(opt[1]), t.fb, 15, col), K.L(str(opt[2]) + (" · the dice" if dice else ""), t.fb, 12, t.text2)])
		var row := K.P({"fill": Color(t.success, 0.12) if dice else Color(t.text, 0.04), "radius": 8, "border": Color(t.success, 0.8) if dice else Color(t.text, 0.12), "bw": 1.5 if dice else 1.0},
			K.HB(10, [K.center_v(mark), K.expand(words)]), [10, 8, 10, 8])
		row.name = tag + ("open" if opt[0] else "holds")
		var pick: bool = opt[0]
		K.on_tap(row, func():
			wait.say(pick)
			mv._close_pop())
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		v.add_child(row)
	v.add_child(K.L("Tap one: your call.", t.fb, 12, t.text2))
	v.tree_exiting.connect(func(): wait.say(r.ok == true))
	mv._pop(v, at)
	var ok: bool = await wait.done
	return ok

# What a monster's walk did at a locked door (map_view walk_into_reach's "bash"), in a sentence:
# "Bashes the door (16 vs DC 15): it bursts open." The bash is its action.
static func bash_said(b: Dictionary) -> String:
	var c := Checks.of("bash_door")
	var how := "%d vs DC %d" % [int(b.get("total", 0)), int(b.get("dc", 0))]
	if (b.get("ok") == true) != (b.get("dice") == true):
		how += ", the DM's call"
	return "Bashes the door (%s): %s" % [how, (str(c.get("ok", "It bursts open.")) if b.get("ok") == true else str(c.get("fail", "The door holds."))).to_lower()]
