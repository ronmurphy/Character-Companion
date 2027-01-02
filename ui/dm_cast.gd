# A monster's spells on the DM's card and in its turn (the user's pick A, 2026-12-28: mockups/shots/app/monster-cast-
# options.jpg, "The level opens"): a chip a level or a use a day; a tap opens its spells, and the last one stays open. A spell's
# button says it and its level ("Fireball, level 5", the user's words): a tap spends the slot or the use, hit or miss, then
# rolls to hit or has the save ready to ask (ui/dm_card.gd _roll). core/monster_cast.gd reads the stat block.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Cast := preload("res://core/monster_cast.gd")
const Monsters := preload("res://core/monsters.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const TableNet := preload("res://core/table_net.gd")
const U := preload("res://core/util.gd")
const Veils := preload("res://core/veils.gd")
const Zones := preload("res://core/monster_zones.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
const TurnDue := preload("res://core/turn_due.gd")
const BLUE := Color("7d8cd6")

static func _card():
	return load("res://ui/dm_card.gd")

# What the levels here count, so the card's own list of uses leaves them out (ui/dm_card.gd _day_uses): {name: true}.
static func counted(st: Dictionary) -> Dictionary:
	var out := {}
	for g in Cast.of(st):
		if g.kind == "slot":
			out[g.key] = true
		elif g.kind == "day":
			for x in g.spells:
				out[x.use] = true
	return out

# Its actions that are among its spells here, so the card has no row of their own for them: 2024's pit fiend's, which comes
# back on a d6, and a spell with an entry of its own (a stone golem's Slow).
static func rows_here(st: Dictionary) -> Array:
	return Cast.of(st).filter(func(g): return g.has("of")).map(func(g): return str(g.of))

# Spells it can cast now: a slot's or a use's left; "recharge": the use not spent (all of its spells), or what is left of the
# one it began this turn. Out of a fight nothing counts that d6.
static func _left(mv, tk: Dictionary, state: Dictionary, g: Dictionary) -> int:
	if g.kind == "slot":
		return int(g.n) - _card()._day_used(tk, g.key)
	if g.kind == "day" and g.has("own"):  # one count for all it may cast (a priest's Divine Aid)
		return int(g.n) - _card()._day_used(tk, str(g.spells[0].use))
	if g.kind != "recharge":
		return 1
	var its := _its(mv, state)
	if its.size():
		return int(its.left)
	return 0 if _card()._fight_e(mv, tk).get("spent", {}).has(g.of) else int(g.n)

# The use it began this turn, while spells of it are left: {turn, left, other: one of them wasn't its main spell}.
static func _its(mv, state: Dictionary) -> Dictionary:
	var i: Dictionary = state.its if state.get("its") is Dictionary else {}
	return i if i.size() and int(i.left) > 0 and str(i.turn) == _now(mv) else {}

# The rays left of what it cast this turn (Scorching Ray), as the same row's (of: a legendary action's name). A turn
# later they're gone: else they stood in the way of casting it anew (the review, 2026-12-30: a dragon's Fiery Rays).
static func _more(mv, state: Dictionary, g: Dictionary) -> Dictionary:
	var m: Dictionary = state.cast_more if state.get("cast_more") is Dictionary else {}
	return m if m.size() and str(m.get("turn", "")) == _now(mv) and str(m.get("of", "")) == str(g.get("of", "")) else {}

static func _now(mv) -> String:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	return str(net._turn_key()) if net != null else ""

static func box(mv, tk: Dictionary, st: Dictionary, state: Dictionary) -> Control:
	var groups := Cast.of(st)
	if groups.is_empty():
		return null
	var t: Dictionary = mv.t
	var year := Monsters.cast_year(tk)
	var col := K.VB(5)
	col.name = "Spells"
	var fl := K.flow(6, 4)
	fl.name = "SpellLevels"
	fl.add_child(K.center_v(K.L("Spells", t.fb, 12, t.text2)))
	var open := str(state.get("cast_open", groups[0].key if groups.size() == 1 and groups[0].has("own") else ""))  # (all it has: open)
	for g in groups:
		var left := _left(mv, tk, state, g)
		var on: bool = open == g.key
		var c: Control = mv._chip(K.L(g.label + (" %d/%d" % [maxi(0, left), g.n] if g.kind == "slot" or (g.kind == "day" and g.has("own")) else ""), t.fb, 12, t.bg.fill2 if on else (t.accent if left > 0 else t.text2)), func():
			state["cast_open"] = "" if on else g.key
			state.erase("cast_up")
			mv._show_token_bar(), on)
		c.set_meta("level", g.key)
		c.tooltip_text = ("Its %s: " % g.own if g.has("own") else "") + ", ".join(g.spells.map(func(x): return x.name))
		fl.add_child(c)
	col.add_child(fl)
	for r in _keeps_rows(mv, tk, st, state, year):
		col.add_child(r)
	for g in groups:
		if g.key != open:
			continue
		var spells: Array = g.spells.duplicate()
		if g.kind == "slot":
			var lower := []
			for h in groups:
				if h.kind == "slot" and int(h.level) < int(g.level):
					lower.append_array(h.spells.filter(func(x): return Cast.grows(x, year)))
			var up: bool = state.get("cast_up", false) == true
			if up:
				spells.append_array(lower)
			_rows(col, mv, tk, st, state, g, spells, year)
			col.add_child(_count_row(mv, tk, state, g, lower.size() if not up else 0))
		elif g.kind == "recharge":
			var its := _its(mv, state)
			if its.size() and its.other and str(g.main) != "":  # "It can replace one Fireball with…": one, not both
				spells = spells.filter(func(x): return str(x.name) == str(g.main))
			if _left(mv, tk, state, g) > 0:
				_rows(col, mv, tk, st, state, g, spells, year)
			col.add_child(_recharge_row(mv, tk, state, g))
		else:
			_rows(col, mv, tk, st, state, g, spells, year)
	var last := last_row(mv, tk, state, year, false)
	if last != null:
		col.add_child(last)
	return col

# A use that comes back on a d6: what one use is, then "Used · 4–6" till it's back (a tap: now), as a breath's row has it.
static func _recharge_row(mv, tk: Dictionary, state: Dictionary, g: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var fl := K.flow(6, 4)
	fl.name = "RechargeRow"
	var e: Dictionary = _card()._fight_e(mv, tk)
	var its := _its(mv, state)
	var spent: bool = e.get("spent", {}).has(g.of)
	var said := ""
	if its.size():
		said = "%d more this use" % int(its.left) + (": %s" % g.main if its.other and str(g.main) != "" else "")
	elif not spent and int(g.n) > 1:
		said = "One use: %s twice, or once with one of the others" % g.main
	if said != "":
		fl.add_child(K.L(said, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var d6 := int(e.get("rolled", {}).get(g.of, 0)) if e.get("rolled") is Dictionary and mv.is_turn_of(tk) else 0
	if d6 > 0 and its.is_empty():
		fl.add_child(K.center_v(K.L(("d6: %d, not yet" if spent else "Back · d6: %d") % d6, t.fb, 12, t.text2 if spent else t.success)))
	if spent and its.is_empty():
		var used: Control = mv._chip(K.L("Used · %s" % str(g.get("back", str(g.label).trim_prefix("Recharge "))), t.fb, 12, t.danger), func():
			var net = TableNet.running(mv.get_tree())
			if net != null:
				net.fight_op({"op": "leg", "id": str(tk.get("id", "")), "k": "back", "name": g.of})
			mv._show_token_bar())
		used.name = "Used"
		used.tooltip_text = "Its d6 comes at the start of its turn. Tap: it's back now"
		fl.add_child(used)
	return fl

# ---------- a spell that comes again on its later turns ----------
# Both years' Spiritual Weapon and Heat Metal: a minute, a bonus action each turn, no slot. state.keeps = {its name: {g, x: as
# it was cast, round, turn, fight}}; Heat Metal only while it concentrates on it. On its token too (tk.keeps, {its name: {g: the
# group's key, round, turn, fight}}): the card's state goes when the DM leaves the map or closes the app.
static func _keep_put(mv, tk: Dictionary, state: Dictionary) -> void:
	var out := {}
	for n in state.keeps:
		var k: Dictionary = state.keeps[n]
		out[n] = {"g": str(k.g.key), "round": int(k.round), "turn": str(k.turn), "fight": str(k.fight)}
		if k.has("zone"):
			out[n]["zone"] = k.zone
	tk["keeps"] = out  # ({} kept as such, as the day's counts are: a guest DM's change is sent)
	mv._changed()

static func _kept(tk: Dictionary, st: Dictionary) -> Dictionary:
	var out := {}
	var groups := Cast.of(st)
	for n in tk.keeps if tk.get("keeps") is Dictionary else {}:
		var k = tk.keeps[n]
		for g in groups if k is Dictionary else []:
			if str(g.key) != str(k.get("g", "")):
				continue
			var spells: Array = g.spells.duplicate()
			for h in groups:  # cast with a higher slot, it's in its own level's list
				if g.kind == "slot" and h.kind == "slot" and int(h.level) < int(g.level):
					spells.append_array(h.spells)
			for x in spells:
				if str(x.name) == str(n):
					out[str(n)] = {"g": g, "x": x, "round": int(U.num(k.get("round"))), "turn": str(k.get("turn", "")), "fight": str(k.get("fight", ""))}
					if k.get("zone") is Dictionary:
						out[str(n)]["zone"] = k.zone
	return out

static func _keeps_rows(mv, tk: Dictionary, st: Dictionary, state: Dictionary, year: String) -> Array:
	var out := []
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if not state.get("keeps") is Dictionary:
		state["keeps"] = _kept(tk, st)
	if net == null or not net.in_fight():
		return out
	var t: Dictionary = mv.t
	for n in state.keeps:
		var k: Dictionary = state.keeps[n]
		if k.has("zone"):
			var z := _zone_row(mv, tk, state, net, str(n))
			if z != null:
				out.append(z)
			continue
		if str(k.fight) != str(net.fight.get("id", "")) or str(k.turn) == str(net._turn_key()) or int(net.fight.get("round", 0)) - int(k.round) >= Cast.SrdSpells.rounds_of(str(Cast.SrdSpells.find(str(n), year).get("duration", ""))) \
				or (Cast.action(k.x, year, int(k.g.level)).conc and net.conc_of(str(tk.get("id", ""))) != n):
			continue
		var fl := K.flow(6, 4)
		fl.name = "Keeps"
		var c: Control = mv._chip(K.L("%s again" % n, t.fb, 13, t.bg.fill2), cast.bind(mv, tk, st, state, k.g, k.x, year, false, true), true)
		c.name = "CastAgain"
		c.tooltip_text = "Its bonus action on each later turn, for a minute: no slot"
		fl.add_child(c)
		var ty: Control = mv._chip(K.L("I rolled", t.fb, 13, t.accent), cast.bind(mv, tk, st, state, k.g, k.x, year, true, true))
		ty.name = "AgainTyped"
		fl.add_child(ty)
		fl.add_child(K.center_v(K.L("%s, no slot" % Cast.REPEATS.get(str(n), "bonus action") + (" · it moves up to 20 ft first" if Cast.action(k.x, year, int(k.g.level)).get("apart", false) else ""), t.fb, 11, t.text2)))
		fl.add_child(_over(mv, tk, state, str(n)))
		out.append(fl)
	return out

static func _over(mv, tk: Dictionary, state: Dictionary, n: String) -> Control:
	var off: Control = mv._chip(K.L("It's over", mv.t.fb, 12, mv.t.text2), func():
		state.keeps.erase(n)
		_keep_put(mv, tk, state)
		var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
		for e in load("res://core/lying.gd").lines(net) if net != null else []:  # its wall goes with it (core/spell_walls.gd)
			if e.has("wall") and str(e.name) == n and str(e.stays.get("mon", "")) == str(tk.get("id", "-")):
				net.veil_off(str(e.id))
		mv._show_token_bar())
	off.name = "KeepsOver"
	return off

# One that hurts whoever is in it (core/monster_zones.gd): the turn order has a line as somebody starts or ends a turn there;
# here, who came into it by the DM's word (a wall, a throw the map doesn't know of), and its move.
static func _zone_row(mv, tk: Dictionary, state: Dictionary, net, n: String) -> Control:
	var id := str(tk.get("id", ""))
	var on: Array = Zones.on(net).filter(func(z): return z.by == id and z.n == n)
	if on.is_empty():
		return null
	var z: Dictionary = on[0]
	var t: Dictionary = mv.t
	var fl := K.flow(6, 4)
	fl.name = "Zone"
	var none: bool = z.w.has("put") and not z.get("at") is Array  # (Control Water with no whirlpool)
	fl.add_child(K.center_v(K.L("%s." % n if none else "%s's burst. Within 5 ft of it too:" % n if z.w.has("on") else ("%s. Came into %s:" % [n, "its whirlpool" if z.w.has("put") else "it"]), t.fb, 12, t.text2)))
	for x in net.fight.get("list", []) if not none else []:
		var its: Dictionary = net.table_token(str(x.id))
		if str(x.id) == id or not Zones.hurts(net, z, x, its) or net.dids().has(TurnDue.zone_key(net._turn_key(), str(x.id), z)):
			continue
		var c: Control = mv._chip(K.L(TurnDue.Reminders.short_name(str(x.get("name", "?"))), t.fb, 12, t.accent), func():
			TurnDue.came_in(net, str(x.id), z)
			var rows: Array = TurnDue.rows(net).filter(func(r): return str(r.k) == TurnDue.zone_key(net._turn_key(), str(x.id), z) and not r.has("did"))
			if rows.size():
				load("res://ui/turn_due.gd").from_card(mv, net, rows[0]))
		c.name = "Came_" + str(x.id).validate_node_name()
		c.tooltip_text = "Once a turn: the save, or its damage, now"
		fl.add_child(c)
	if z.w.has("ft") and (str(z.w.get("moves", "")) == "action" or not z.get("at") is Array):
		var mov: Control = mv._chip(K.L("Move it · action" if z.at is Array else "Make a whirlpool" if none else "Put it on the map", t.fb, 12, t.accent), func():
			var r: Dictionary = await place_zone(mv, n, str(z.h.y), id)
			if r.has("origin") and state.get("keeps") is Dictionary and state.keeps.has(n):
				state.keeps[n].zone["at"] = [r.origin.x, r.origin.y]
				_keep_put(mv, tk, state)
				mv._show_token_bar())
		mov.name = "ZoneMove"
		if none:
			mov.tooltip_text = "25 ft round where you put it, in water at least 50 ft square and 25 ft deep. As it's cast, or its action on a later turn"
		fl.add_child(mov)
	if z.w.has("put") and not none:
		var off: Control = mv._chip(K.L("No whirlpool now", t.fb, 12, t.text2), func():
			if state.get("keeps") is Dictionary and state.keeps.has(n):
				state.keeps[n].zone.erase("at")
				_keep_put(mv, tk, state)
				mv._show_token_bar())
		off.name = "ZoneOff"
		off.tooltip_text = "Another of its effects: a flood, a trench, the flow turned. Those are yours to tell"
		fl.add_child(off)
	fl.add_child(_over(mv, tk, state, n))
	return fl

# Where it is, by the DM's hand (its radius from the rules where the spell's data has none: Moonbeam, Guardian of Faith).
static func place_zone(mv, n: String, year: String, by: String) -> Dictionary:
	var w := Zones.rule(n, year)
	var r: Dictionary = await place_veil(mv, n, year, 0, by, {"shape": "cube", "size": 2 * int(w.ft)} if w.has("sq") else {"shape": "sphere", "size": int(w.ft)})
	if w.has("sq") and r.get("area") is Dictionary and r.area.get("box") is Rect2:  # (a square's place is its middle)
		r["origin"] = (r.area.box as Rect2).get_center()
	return r

# What rolls or asks a save, a row each; the ones that only do something, their buttons together under them.
static func _rows(col: Control, mv, tk: Dictionary, st: Dictionary, state: Dictionary, g: Dictionary, spells: Array, year: String) -> void:
	var t: Dictionary = mv.t
	if g.kind == "slot" and int(g.n) - _card()._day_used(tk, g.key) <= 0:  # (its next rays are cast already)
		var more := str(_more(mv, state, g).get("said", ""))
		for x in spells.filter(func(y): return Cast.said(y, year, int(g.level)) == more):
			col.add_child(_row(mv, tk, st, state, g, x, year))
		var none := K.L("No %s-level slot left." % g.label, t.fb, 12, t.text2)
		none.name = "NoneLeft"
		col.add_child(none)
		return
	var others := K.flow(6, 4)
	others.name = "Others"
	for x in spells:
		var a := Cast.action(x, year, int(g.level))
		if a.has("hit") or a.has("dmg") or a.has("rec") or a.has("heal") or a.has("lasts") or g.kind == "day" or x.before or g.has("own"):
			col.add_child(_row(mv, tk, st, state, g, x, year))
		else:
			var said := Cast.said(x, year, int(g.level))
			var tail: Array = _when(a) + (["concentration"] if a.conc else [])
			others.add_child(_button(mv, tk, st, state, g, x, year, said, said + (" · " + ", ".join(tail) if tail.size() else ""), false))
	if others.get_child_count():
		col.add_child(others)
	else:
		others.free()

# "reaction", "bonus action", "10 minutes": when it isn't an action.
static func _when(a: Dictionary) -> Array:
	var s := str(a.time).to_lower()
	return [] if s in ["", "action", "1 action"] else [s.trim_prefix("1 ").get_slice(",", 0)]

# The button that casts it.
static func _button(mv, tk: Dictionary, st: Dictionary, state: Dictionary, g: Dictionary, x: Dictionary, year: String, said: String, text: String, rolls: bool) -> Control:
	var t: Dictionary = mv.t
	var c: Control = mv._chip(K.L(text, t.fb, 13, t.bg.fill2 if rolls else t.accent), cast.bind(mv, tk, st, state, g, x, year, false, false), rolls)
	c.name = "Cast"
	c.set_meta("cast", said)
	c.tooltip_text = "Casts it" + ("" if g.kind == "free" else ", and its use is spent till a d6 brings it back" if g.kind == "recharge" else ", and its legendary action is spent" if g.kind == "legendary" else ", and one of its %s is spent" % ("%s-level slots" % g.label if g.kind == "slot" else "uses today")) + ".\n" + Cast.words(load("res://core/srd_spells.gd").find(x.name, year))
	return c

# What it does, in a few words: "+9 to hit", "DC 17 WIS", "3d8 thunder", "half on a save", "bonus action", "concentration".
static func said_of(a: Dictionary, x: Dictionary, year: String) -> Array:
	var info := []
	if a.has("hit"):
		info.append("%s to hit" % _card().signed(int(a.hit)) + (", %d rays" % a.times if int(a.times) > 1 else ""))
	var in_it: bool = str(a.name) in Cast.IN_IT and a.has("lasts")  # (all of it said by what it does to one in it)
	if a.has("dc") and not in_it:
		info.append("DC %d %s" % [int(a.dc.n), str(a.dc.ab)])
	for d in a.get("dmg", []):
		info.append(("%s %s" % [d.dice, d.type]).strip_edges())
	if a.has("rec") and not in_it:
		if a.rec.get("half", false):
			info.append("half on a save")
		if MonsterSaves.short(a.rec) != "":
			info.append(MonsterSaves.short(a.rec))
	if a.has("heal"):
		info.append("heals %s" % a.heal)
	if a.has("lasts"):
		info.append(lasts_said(a, year))
	info.append_array(_when(a))
	if a.conc:
		info.append("concentration")
	if x.before:
		info.append("cast before the fight")
	if a.has("late") and not a.has("lasts"):  # (Control Water's is its whirlpool's, said already)
		info.append("save later: " + str(a.late))
	return info

# A spell: its button, then what it does in a line. None left: said, no button.
static func _row(mv, tk: Dictionary, st: Dictionary, state: Dictionary, g: Dictionary, x: Dictionary, year: String) -> Control:
	var t: Dictionary = mv.t
	var a := Cast.action(x, year, int(g.level))
	var said := Cast.said(x, year, int(g.level))
	var key: String = g.key if g.kind == "slot" else str(x.use)
	var left: int = _left(mv, tk, state, g) if g.kind != "day" else int(g.n) - _card()._day_used(tk, key)
	var rolls: bool = a.has("hit") or a.has("dmg") or a.has("rec") or a.has("heal")
	var info := said_of(a, x, year)
	if g.kind == "day":
		info.append("%d of %d left %s" % [maxi(0, left), g.n, "till it rests" if g.get("rest", false) else "today"])
	var btns := K.flow(6, 4)
	var more := _more(mv, state, g)
	if str(more.get("said", "")) != said:
		more = {}
	if more.size():
		var nx: Control = mv._chip(K.L("Next ray (%d left)" % int(more.left), t.fb, 13, t.bg.fill2), cast.bind(mv, tk, st, state, g, x, year, false, true), true)
		nx.name = "NextRay"
		btns.add_child(nx)
	elif left <= 0:
		var none := K.L("%s: none left" % said, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		none.name = "NoneLeft"
		btns.add_child(none)
	if left > 0 or more.size():
		if more.is_empty():
			btns.add_child(_button(mv, tk, st, state, g, x, year, said, said, rolls))
		if a.has("hit") or a.has("dmg"):
			var ty: Control = mv._chip(K.L("I rolled", t.fb, 13, t.accent), cast.bind(mv, tk, st, state, g, x, year, true, more.size() > 0))
			ty.name = "CastTyped"
			btns.add_child(ty)
	if g.kind == "day" and left < int(g.n) and more.is_empty():  # a slip seen later than its turn
		var bk: Control = mv._chip(K.L("Give one back", t.fb, 12, t.text2), func():
			_card()._day_put(mv, tk, key, maxi(0, _card()._day_used(tk, key) - 1))
			mv._show_token_bar())
		bk.name = "UseBack"
		btns.add_child(bk)
	var lines: Array[Control] = [btns]
	if info.size():
		lines.append(K.L(" · ".join(info), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if str(x.get("words", "")) != "":  # what its entry adds to the spell
		lines.append(K.L(str(x.words), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var p := K.P({"fill": Color(BLUE, 0.06), "radius": 8, "border": Color(BLUE, 0.6 if rolls else 0.25), "bw": 1.0}, K.VB(3, lines), [8, 5, 6, 5])
	p.name = "Spell"
	p.set_meta("spell", said)
	return p

# A legendary Scorching Ray's next one, this same turn (ui/dm_card.gd _legendary); null when there is none.
static func next_ray(mv, tk: Dictionary, st: Dictionary, state: Dictionary, g: Dictionary) -> Control:
	var more := _more(mv, state, g)
	if more.is_empty():
		return null
	var c: Control = mv._chip(K.L("Next ray (%d left)" % int(more.left), mv.t.fb, 13, mv.t.bg.fill2), cast.bind(mv, tk, st, state, g, g.spells[0], Monsters.year_of(tk), false, true), true)
	c.name = "NextRay"
	return c

# "3d8 radiant as a turn starts in it, half on a DC 13 WIS save".
static func lasts_said(a: Dictionary, year: String) -> String:
	var z: Dictionary = a.lasts
	var w := Zones.rule(str(a.name), year)
	var rec := Zones.leaves(str(a.name), year, int(z.dc))
	if w.has("on"):
		return "then it bursts, hit or miss: %s %s to the target and all within 5 ft, nothing on a DC %d %s save" % [z.dice, z.type, int(z.dc), str(z.ab).to_upper()]
	if rec.size():
		return "%sas a turn %ss in it or one comes in: DC %d %s, or %s" % ["its whirlpool: " if w.has("put") else "", w.at, int(z.dc), str(z.ab).to_upper(),
			" and ".join(([("%s %s" % [z.dice, z.type])] if str(z.dice) != "" else []) + ((rec.conds as Array) if (rec.conds as Array).size() else [str(rec.say).get_slice(";", 0)]))]
	var at: String = {"start": "as a turn starts in it", "end": "as a turn ends in it", "": "to a foe that moves within 10 ft of it"}[str(Zones.rule(str(a.name), year).at)]
	return "%s %s %s" % [z.dice, z.type, at] + (", no save" if z.ab == "" else ", %s on a DC %d %s save" % ["half" if z.half else "nothing", int(z.dc), str(z.ab).to_upper()])

# Under a slot level's spells: the lower ones a higher slot gives more ("Lower spells with this slot"), and its count to put
# right by hand (a scroll, a slip).
static func _count_row(mv, tk: Dictionary, state: Dictionary, g: Dictionary, lower: int) -> Control:
	var t: Dictionary = mv.t
	var used: int = _card()._day_used(tk, g.key)
	var fl := K.flow(6, 4)
	fl.name = "SlotCount"
	if lower > 0:
		var up: Control = mv._chip(K.L("Lower spells with this slot (%d) ›" % lower, t.fb, 12, t.accent), func():
			state["cast_up"] = true
			mv._show_token_bar())
		up.name = "CastUp"
		fl.add_child(up)
	fl.add_child(K.center_v(K.L("Slots left", t.fb, 12, t.text2)))
	for s in [["−", 1], ["+", -1]]:
		var n: int = clampi(used + int(s[1]), 0, int(g.n))
		var c: Control = mv._chip(K.L(str(s[0]), t.fb, 14, t.accent if n != used else t.text2), func():
			if n != used:
				_card()._day_put(mv, tk, g.key, n)
				mv._show_token_bar())
		c.name = "SlotLess" if int(s[1]) > 0 else "SlotMore"
		if int(s[1]) < 0:
			fl.add_child(K.center_v(K.L("%d of %d" % [maxi(0, int(g.n) - used), int(g.n)], t.fb, 12, t.text)))
		fl.add_child(c)
	return fl

# The spell it cast this turn, with a way back: a slip, or in 2024 a Counterspell ("the slot isn't expended"). leg: the one a
# legendary action cast, under those (ui/dm_card.gd _legendary).
static func last_row(mv, tk: Dictionary, state: Dictionary, year: String, leg: bool) -> Control:
	var c: Dictionary = state.casted if state.get("casted") is Dictionary else {}
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if c.is_empty() or c.has("leg") != leg or (net != null and str(c.turn) != str(net._turn_key())):
		return null
	var t: Dictionary = mv.t
	var fl := K.flow(6, 4)
	fl.name = "LastCast"
	fl.add_child(K.center_v(K.L("Cast: %s" % c.said, t.fb, 12, t.success)))
	var b: Control = mv._chip(K.L("Take it back", t.fb, 12, t.text), func():
		if str(c.use) != "":
			_card()._day_put(mv, tk, str(c.use), maxi(0, _card()._day_used(tk, str(c.use)) - 1))
		var saw: bool = net != null and str(c.get("seen", "")) != "" and net.conc_of(str(tk.get("id", ""))) in ["", str(c.name)]  # (it ended its Invisibility)
		if saw:
			net.fight_op({"op": "cond", "id": str(tk.get("id", "")), "n": "Invisible", "on": true, "left": -1, "by": "m:" + str(tk.get("id", "")), "spell": str(c.was), "who": str(tk.get("id", ""))})
		if net != null and (saw or (c.conc and net.conc_of(str(tk.get("id", ""))) == str(c.name))):
			net.conc_put(str(tk.get("id", "")), str(c.was))
		if c.has("leg") and net != null and c.leg.size():
			net.fight_op({"op": "leg", "id": str(tk.get("id", "")), "k": "use", "n": -int(c.leg.cost), "name": str(c.leg.of), "once": c.leg.once})
		if c.has("its"):  # one of a use that comes back on a d6
			state["its"] = c.its
			if net != null and c.its.is_empty():
				net.fight_op({"op": "leg", "id": str(tk.get("id", "")), "k": "back", "name": str(c.of)})
		if net != null and int(c.get("hid", 0)) > 0:
			_card()._hidden_op(net, str(tk.get("id", "")), int(c.hid), true)
		if state.get("keeps") is Dictionary and str(state.keeps.get(str(c.name), {}).get("turn", "-")) == str(c.turn):
			state.keeps.erase(str(c.name))
			_keep_put(mv, tk, state)
		for d in mv.monster_turn.get("done", []):  # its rolls this turn weren't made either
			if str(d.get("cast", "")) == str(c.id):
				d["gone"] = true
		if net != null and str(c.log) != "":
			net.log_put({"id": str(c.log), "k": "fight", "text": "%s's %s was taken back" % ["Something" if tk.get("hide", false) == true else str(tk.get("name", "It")), c.said], "at": Time.get_unix_time_from_system(), "cleared": true})  # (cleared: a Darkness comes off the map)
		mv.end_token_jump(str(tk.get("id", "")), str(c.name))  # a Misty Step's squares, still lit
		var shows: bool = is_same(c.get("lines"), state.lines)  # (else another attack was rolled since: its answer and its Send stay)
		for k in ["casted", "cast_more"]:
			state.erase(k)
		if shows and not state.has("sent") and not state.has("asked"):  # nothing went to a player yet: nor will it
			state.erase("send")
			state.lines = []
			state.typing = -1
		mv._show_token_bar())
	b.name = "TakeBack"
	b.tooltip_text = ("A slip, or a Counterspell stopped it: its slot isn't spent. (Countered, one it casts so many times a day still is.)" if year == "2024" else "A slip: it wasn't cast. (Countered, a 2014 spell's slot is still spent.)") + "\nWhat a player already took, Undo gives back"
	fl.add_child(b)
	return fl

# The answer showing now is this turn's cast's own (a.cast): Take it back takes it away too.
static func its_answer(state: Dictionary, a: Dictionary) -> void:
	if a.has("cast") and state.get("casted") is Dictionary and str(state.casted.id) == str(a.cast):
		state.casted["lines"] = state.lines

# Cast: the slot or the use goes, hit or miss (both years: "the slot is expended" as it's cast), its concentration starts, and
# it's rolled. again: the next ray of one already cast. typed: the DM's own dice.
static func cast(mv, tk: Dictionary, st: Dictionary, state: Dictionary, g: Dictionary, x: Dictionary, year: String, typed: bool, again: bool) -> void:
	var card = _card()
	var a := Cast.action(x, year, int(g.level))
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	# (One put on the map asks whoever it lands on, a line each in the turn order: core/turn_due.gd _zoned.)
	var puts: bool = not again and a.has("lasts") and Zones.placed(str(a.name), year) and net != null and net.is_dm() and net.in_fight() and net.map_here() and TableNet.MP.map_file(mv.current()) == net.shared_file
	var in_it: bool = a.has("lasts") and str(a.name) in Cast.IN_IT and net != null and net.in_fight()  # (no map: the same lines, with "if")
	for k in ["dmg", "dc", "rec"] if puts or in_it else []:
		a.erase(k)
	# (One with damage goes to somebody: asked who first, before its slot is spent.)
	if card.no_target(mv, tk, a.merged({"hit": 0}) if a.has("dmg") else a) or card.charm_stop(mv, tk, a) or _hushed(mv, tk, state, x, year) \
			or (not again and g.kind != "legendary" and not _when(a).any(func(w): return str(w).contains("bonus")) and card.over_stop(mv, tk, st, a)):
		return
	var near: Dictionary = {"ok": true, "lines": []}
	if a.has("hit") and not (again and a.get("apart", false)):  # (a Spiritual Weapon's later turns: it's the weapon that moves, not its caster)
		near = await card._attack_near(mv, tk, a, state)
		if not near.ok:  # it walked, and isn't there yet: nothing cast
			card._anew(mv, tk, state)
			state.lines = near.lines
			state.typing = -1
			mv._show_token_bar()
			return
	var id := str(tk.get("id", ""))
	var said := Cast.said(x, year, int(g.level))
	var spot := {}  # where a Cloudkill or a Moonbeam goes: so too
	if puts:
		spot = await place_zone(mv, str(a.name), year, id)
		if spot.has("cancel"):
			return
	var veil := {}  # Darkness, Fog Cloud, Silence: where it goes, before its slot is spent
	if not again and Veils.kind(str(a.name)) != "" and net != null and net.is_dm():
		veil = await place_veil(mv, str(a.name), year, int(a.lv), id)
		if veil.has("cancel"):
			return
	var wall := {}  # a wall: drawn, so too (core/spell_walls.gd)
	if not again and SpellWalls.has(str(a.name)) and net != null and net.is_dm() and TableNet.MP.map_file(mv.current()) == net.shared_file:
		wall = await load("res://ui/wall_place.gd").ask(mv.get_tree(), mv.t, net.ch, str(a.name), int(U.num(U.dg(Cast.SrdSpells.find(str(a.name), year), "range").get("feet"))), tk)
		if wall.has("cancel"):
			return
	var at: int = mv._token_index(id)  # (while it walked or the DM picked a place, a guest DM's tokens may have come anew)
	if at >= 0:
		tk = mv._tokens()[at]
	var heard := []
	var holds := str(x.use) if x.get("plain", false) else str(a.name)  # what it concentrates on (a 2014 hag's Invisible Passage)
	# In its turn's list, but none of its stat block's attacks (ui/dm_card.gd count_attack).
	if _when(a).any(func(w): return str(w).contains("bonus")):
		a["free"] = "Bonus"
	elif again:
		a["free"] = "Also"
	if again:
		if str(_more(mv, state, g).get("said", "")) == said:  # (else a later turn's, _keeps_rows)
			state.cast_more["left"] = int(state.cast_more.left) - 1
			if int(state.cast_more.left) <= 0:
				state.erase("cast_more")
	else:
		var hid := _heard(mv, tk, x, year)
		if hid > 0:
			heard = [["Its spoken words give it away: it isn't hidden any more", 12, mv.t.text2]]
		var use: String = "" if g.kind in ["free", "recharge", "legendary"] else (g.key if g.kind == "slot" else str(x.use))
		if use != "":
			card._day_put(mv, tk, use, card._day_used(tk, use) + 1)
		var was: String = net.conc_of(id) if net != null else ""
		var seen: String = card.shown(mv, tk, "cast", {"name": holds})
		var log_id := ""
		if net != null and net.is_dm():
			if a.conc and net.in_fight():
				net.conc_cast(id, holds)
				if x.get("itself", false) and str(a.name) == "Invisibility":  # held by its concentration, as a player's own is
					net.fight_op({"op": "cond", "id": id, "n": "Invisible", "on": true, "left": -1, "by": "m:" + id, "spell": holds, "who": id})
			if veil.has("origin"):
				log_id = TableNet.new_id()
				net.log_put(Veils.line(net, Cast.SrdSpells.find(str(a.name), year), "Something" if tk.get("hide", false) == true else str(tk.get("name", "It")), veil, {"mon": id, "conc": net.in_fight()}).merged({"id": log_id}))
			elif wall.has("wall"):
				var stood := SpellWalls.line(net, str(a.name), "Something" if tk.get("hide", false) == true else str(tk.get("name", "It")), wall.wall, bool(a.conc) and net.in_fight(), year, {"mon": id}, {"h": SpellWalls.hurt(str(a.name), year, int(x.dc), int(a.lv)), "hot": wall.get("hot", [])})
				log_id = str(stood.id)
				net.log_put(stood)
			elif spot.has("origin"):  # its effect plays where it lands, on every screen, as a player's does
				log_id = TableNet.new_id()
				var lands := Veils.line(net, Cast.SrdSpells.find(str(a.name), year), "Something" if tk.get("hide", false) == true else str(tk.get("name", "It")), {"feet": int(Zones.rule(str(a.name), year).ft)}.merged(spot, true))
				lands.erase("veil")
				net.log_put(lands.merged({"id": log_id, "put": true}))
			elif tk.get("hide", false) != true:  # (one the DM hid isn't named)
				log_id = TableNet.new_id()
				net.log_put({"id": log_id, "k": "fight", "text": ("%s turns invisible" if x.get("plain", false) else "%s casts %s") % ([str(tk.get("name", "It"))] + ([] if x.get("plain", false) else [said])), "at": Time.get_unix_time_from_system()})
		state["casted"] = {"id": TableNet.new_id(), "name": holds, "said": said, "use": use, "conc": a.conc, "was": was, "log": log_id, "turn": str(net._turn_key()) if net != null else "", "hid": hid, "seen": seen}
		if g.kind == "legendary":
			heard.push_front([card.leg_spent(mv, tk, st, str(g.of), int(g.cost), g.once), 13, mv.t.text2])
			state.casted["leg"] = {"of": g.of, "cost": g.cost, "once": g.once} if card._fight_e(mv, tk).size() else {}
		if g.kind == "recharge" and net != null and card._fight_e(mv, tk).size():
			var its := _its(mv, state)
			state.casted.merge({"its": its.duplicate(), "of": g.of})
			if its.is_empty():
				net.fight_op({"op": "leg", "id": id, "k": "spend", "name": g.of, "n": int(g.rc)})
			state["its"] = {"turn": _now(mv), "left": int(its.get("left", g.n)) - 1, "other": its.get("other", false) or str(x.name) != str(g.main)}
		if (str(a.name) in Cast.REPEATS or a.has("lasts")) and net != null and net.in_fight():
			if not state.get("keeps") is Dictionary:
				state["keeps"] = {}
			state.keeps[str(a.name)] = {"g": g, "x": x, "round": int(net.fight.get("round", 0)), "turn": str(net._turn_key()), "fight": str(net.fight.get("id", ""))}
			if a.has("lasts"):
				state.keeps[str(a.name)]["zone"] = a.lasts.merged({"at": [spot.origin.x, spot.origin.y]} if spot.has("origin") else {}).merged({"on": str(tk.get("target", ""))} if Zones.rule(str(a.name), year).has("on") else {})
			_keep_put(mv, tk, state)
			if a.has("lasts"):
				TurnDue.rows(net)  # who's in it as it's cast, before anybody moves
		state.erase("cast_more")
		if int(a.times) > 1:
			state["cast_more"] = {"said": said, "left": int(a.times) - 1, "of": str(g.get("of", "")), "turn": _now(mv)}
	# A teleport (Misty Step): its squares light, as from its token's own menu (ui/map_menu.gd).
	var jump: int = load("res://core/in_app.gd").teleport_ft(str(a.name)) if not again and at >= 0 else 0
	if jump > 0:
		mv.start_token_jump(tk, str(a.name), jump)
	if state.get("casted") is Dictionary and str(state.casted.said) == said and str(state.casted.turn) == (str(net._turn_key()) if net != null else ""):
		a["cast"] = str(state.casted.id)
	if typed or a.has("heal"):
		card._anew(mv, tk, state)
	if typed:
		state["cast_act"] = a
		state["pre"] = near.lines + heard
		state.typing = card._acts(st).size()  # (after the stat block's own: ui/dm_card.gd _result)
		state.lines = []
	else:
		state.lines = near.lines + heard + (_heal(mv, state, a, said) if a.has("heal") else card._roll(st, a, mv, state, tk))
		# What it does besides, where the roll doesn't say it all.
		if a.has("dmg") and not a.has("hit") and not a.has("rec") or a.has("hit") and (not a.has("dmg") or not again):
			state.lines.append([str(a.desc).get_slice("one target. ", 1) if a.has("hit") else str(a.desc), 11, mv.t.text2])
		elif a.has("rec") and not a.has("dmg"):
			state.lines.append([str(a.desc).substr(str(a.desc).find(". ") + 2), 11, mv.t.text2])
		# On a player: what its damage alone doesn't say (on a creature, ui/hit_card.gd _by_hp and the DM's own eyes do).
		var on_hp: Dictionary = card.target_info(mv, state)
		if str(a.name) == "Disintegrate" and on_hp.size():
			state.lines.append([str(a.rec.note), 13, mv.t.text])
		elif str(a.name) == "Power Word Kill" and year == "2024" and on_hp.size():
			state.lines.append(["%s has %d hit points: %s" % [str(state.get("target", "It")), int(on_hp.hp), "100 or fewer, so they die: no damage to send." if int(on_hp.hp) <= 100 else "more than 100, so it's the damage."], 13, mv.t.text])
		if in_it:
			state.lines.append(["The turn order asks: %s." % lasts_said(a, year), 13, mv.t.text])
		if a.has("late") and not again:
			state.lines.append(["The save it asks later: %s." % a.late, 13, mv.t.text])
		if jump > 0:
			state.lines.append(["Drag it to a lit square, up to %d ft away." % jump, 13, mv.t.text])
		if str(x.get("words", "")) != "" and not again and not x.get("plain", false):
			state.lines.append([str(x.words), 13, mv.t.text])
		state.typing = -1
	if not again and g.kind != "legendary":
		card.count_trade(mv, tk, st, a, said)
	its_answer(state, a)
	mv._show_token_bar()

# Where a Darkness, a Fog Cloud or a Silence goes, by the DM's hand on the map: ui/area_place.gd's answer, {cancel}, or {}
# with no table's map here to put it on. by: the creature casting it, "-" for nobody.
static func place_veil(mv, name: String, year: String, lv: int, by := "-", its := {}) -> Dictionary:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or not net.map_here() or TableNet.MP.map_file(mv.current()) != net.shared_file:
		return {}
	var sp: Dictionary = Cast.SrdSpells.find(name, year)
	var area: Dictionary = load("res://core/area.gd").of_spell(sp, lv) if its.is_empty() else its.merged({"range": int(U.num(U.dg(sp, "range").get("feet"))), "from_self": false})
	area.merge({"title": ("%s · %d ft square" if str(area.shape) == "cube" else "%s · %d ft round it") % [name, int(area.size)], "round": load("res://core/area.gd").goes_round(sp), "caster": by}, true)
	if by == "-":
		area["range"] = 0
	var r: Dictionary = await load("res://ui/area_place.gd").ask(mv.get_tree(), mv.t, area, 0)
	return r if r.has("origin") or r.has("cancel") else {}

# The Light tool's spell or wall by the DM's own hand (an item's, a trap's, a creature with no stat block): asked where,
# then on everyone's map. Not the strip's own wait: Tools can close while the DM looks for the place, and "Cast here" did
# nothing then (seen on the laptop, 2026-12-30). With Tools closed the map's own note says it, with an Undo.
static func by_hand(mv, name: String) -> void:
	var net = TableNet.running(mv.get_tree())
	var y := Monsters.table_year()
	var file: String = net.shared_file
	var wall: bool = not SpellWalls.kind(name).is_empty()
	var r: Dictionary = await load("res://ui/wall_place.gd").ask(mv.get_tree(), mv.t, net.ch, name, 0, {}) if wall else await place_veil(mv, name, y, 0)
	var e := {}
	if (r.has("wall") or r.has("origin")) and is_instance_valid(net) and net.role != "" and net.shared_file == file:
		e = SpellWalls.line(net, name, "The DM", r.wall, false, y, {"hand": true}, {"h": SpellWalls.hurt(name, y), "hot": r.get("hot", [])}) if wall \
			else Veils.line(net, Cast.SrdSpells.find(name, y), "The DM", r)
		net.log_put(e)
	if not is_instance_valid(mv):
		return
	var said := "" if e.is_empty() else ("%s stands on everyone's map." if wall else "%s is on everyone's map.") % name
	if is_instance_valid(mv.walls_edit):
		mv.walls_edit.put_up(said)
	elif said != "":
		mv.map_note(said, func(): net.veil_off(str(e.id)), 6.0)
	elif r.has("wall") or r.has("origin"):
		mv.map_note("The table's map changed: %s wasn't put down." % name, Callable(), 5.0)

# A spell with a spoken part ends its hiding before its own attack roll, as a player's does (both years; core/hide.gd
# voiced): the Stealth total it had, 0 when it wasn't hidden or nothing was heard.
static func _heard(mv, tk: Dictionary, x: Dictionary, year: String) -> int:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	var Hide = load("res://core/hide.gd")
	var id := str(tk.get("id", ""))
	var n: int = Hide.creature(_card()._fight_conds(net, id))
	if n <= 0 or x.get("mute", false) or not Hide.voiced(Cast.SrdSpells.find(str(x.name), year)):
		return 0
	if net.role == "guest":  # (the host's copy comes a moment later: ui/dm_card.gd _roll_used)
		_card().Fight.set_cond(net.fight, id, Hide.CREATURE + str(n), false)
	_card()._hidden_op(net, id, n, false)
	return n

# Inside a Silence: "Casting a spell that includes a verbal component is impossible there" (both years). Said once; the DM's
# second tap casts it all the same.
static func _hushed(mv, tk: Dictionary, state: Dictionary, x: Dictionary, year: String) -> bool:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or x.get("mute", false) or not net.hushed(str(tk.get("id", ""))) or not load("res://core/hide.gd").voiced(Cast.SrdSpells.find(str(x.name), year)):
		return false
	var now := "%s|%s" % [x.name, net._turn_key()]
	if str(state.get("hush_ok", "")) == now:
		return false
	state["hush_ok"] = now
	net.say("turn", "%s is inside a Silence: it can't cast %s, which has words to speak. Tap again to cast it anyway." % [str(tk.get("name", "It")), str(x.name)], 5.0)
	return true

# Healing: the number, for the DM to give (a tap on a token's hit points).
static func _heal(mv, state: Dictionary, a: Dictionary, said: String) -> Array:
	for k in ["send", "sent", "asked", "goes_sent", "also_sent", "log_id"]:
		state.erase(k)
	var r := preload("res://core/play.gd").roll(str(a.heal))
	return [[said, 12, mv.t.text2], ["Heals %d" % int(r.total), 18, mv.t.success], [str(r.text), 12, mv.t.text2], [str(a.desc), 11, mv.t.text2]]

# What a spell's save has with it, asked of a player's phone (ui/dm_card.gd _ask, ui/dm_power.gd ask).
static func also(net, send: Dictionary) -> Dictionary:
	if not send.get("cast") is Dictionary:
		return {}
	return {"ed": str(send.cast.year), "magic": true}.merged({"adv": "You're fighting its caster"} if send.get("rec", {}).get("foe", false) == true and net.in_fight() else {})

# …and what its concentration holds, once they're asked.
static func held(net, send: Dictionary, ids: Array, by: String) -> void:
	var rec: Dictionary = send.get("rec", {})
	if send.get("cast") is Dictionary and rec.get("conc", false) == true:
		net.conc_asked(ids, by, rec.get("conds", []) + rec.get("marks", []))
