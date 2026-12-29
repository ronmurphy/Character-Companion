# Fight!: where is it? (the user as a DM, 2026-12-13: "in a map with 3 rooms and the players are only
# fighting in one room, the other two rooms would not know. so when rolling inititive, the dm should
# pick the room, then roll for the player and the enemies in that room"; my pick A of
# mockups/shots/app/fight-room-options.jpg). The DM taps a room (or drags a box): it lights up, with
# a tick on each token in it; a tap on a token adds or takes it out (one in the doorway, an archer
# next door). Whole map ticks everyone. Roll initiative starts the fight with those ticked; the room
# is kept, so whoever comes into it later joins (core/fight.gd follow_tokens), and those in it the
# DM left out stay out. A map without rooms starts with everyone ticked: one more tap than before.
# The room and box picking are the encounter placer's (ui/enc_place.gd).
# A fight saved on this map (the DM's device keeps it; core/table_net.gd saved_here) shows here, its room
# outlined, with Pick it up (the user's pick B, 2026-12-21, mockups/shots/app/fight-resume-options.jpg:
# "clicking the Fight! should offer to resume, skipping players not there. a no on this click means
# everyone rolls a new initiative"). Roll initiative instead: with any of its tokens in the new fight
# (its room, the whole map) it's over; elsewhere it's paused, a chip by its room (ui/fight_chips.gd).
extends "res://ui/enc_place.gd"

const Fight := preload("res://core/fight.gd")
const Bodies := preload("res://core/bodies.gd")

var picked := {}  # token id → true
var surprised := ""  # who's caught by surprise: "", "party" or "monsters" (one alone: the conditions list in the turn order)
var _area_was := ""

static func open(map) -> Control:
	var was = map.area_place
	if was != null and is_instance_valid(was):
		if not is_instance_of(was, load("res://ui/enc_place.gd")):
			map._close_pop()
			map.map_note("Place or cancel the spell's area first.", Callable(), 4.0)
			return null
		was._finish()  # an encounter's placer, or this one: this one instead
	map._close_pop()
	if map.fight_elsewhere():
		map.map_note("Your players are on another map, and a fight is on theirs. Show them this one first.", map.show_to_table, 8.0, "Show to the table")
		return null
	var p = load("res://ui/fight_pick.gd").new()
	p.name = "FightPick"
	p.mv = map
	p.rec = map.current()
	p.t = map.t
	p.e = {"id": "", "name": "The fight", "who": [], "room": "", "box": [], "in": false}
	map.add_child(p)
	p._start()
	return p

func _start() -> void:
	for tk in mv._tokens():
		if tk is Dictionary and str(tk.get("id", "")) == "":
			tk["id"] = load("res://core/table_net.gd").new_id()  # each can be ticked
	if Walls.rooms_of(rec).is_empty():
		for tk in _choosable():
			picked[str(tk.id)] = true
	_area_was = _area_key()
	super._start()
	# The fight came another way (the banner's Pick it up): nothing left to ask here.
	var net = _net()
	if net != null and not net.in_fight():
		net.fight_changed.connect(_begun, CONNECT_DEFERRED)

func _begun() -> void:
	var net = _net()
	if _over or net == null or not net.in_fight():
		return
	var map = mv
	_finish()
	map._rebuild_bar()

# The tokens that can be in a fight: on the map (not a player away from the table, on the strip
# beside it), with an id, not a summoned weapon, and not in a fight already (the party split: a
# second fight in another room).
func _choosable() -> Array:
	var out := []
	var bench: Dictionary = mv._bench()
	var toks: Array = mv._tokens()
	var net = load("res://core/table_net.gd").running(mv.get_tree()) if mv.is_inside_tree() else null
	var busy: Dictionary = net._busy_ids() if net != null and net.in_fight() else {}
	for i in toks.size():
		var tk = toks[i]
		if tk is Dictionary and not bench.has(i) and str(tk.get("id", "")) != "" and not tk.has("of") and tk.has("c") and not busy.has(str(tk.id)) \
				and not Bodies.fallen(tk):  # the dead fight nobody
			out.append(tk)
	return out

func _net():
	return load("res://core/table_net.gd").running(mv.get_tree()) if mv.is_inside_tree() else null

# The fight saved on this map, for the DM ({} if none, or one runs now: "Another fight…").
func saved() -> Dictionary:
	var net = _net()
	return net.saved_here() if net != null and not net.in_fight() else {}

# Where the saved fight was: its room's name, or "".
func _saved_room(s: Dictionary) -> String:
	var a: Dictionary = s.fight.get("area", {}) if s.fight.get("area") is Dictionary else {}
	for rm in Walls.rooms_of(rec):
		if str(rm.get("id", "")) != "" and str(rm.get("id", "")) == str(a.get("room", "")):
			return str(rm.get("name", ""))
	return ""

# Whether the new fight takes in any of the saved one's tokens (then it's the same place: it's over).
func _overlaps(s: Dictionary) -> bool:
	for f in [s.fight] + (s.get("held", []) if s.get("held") is Array else []):
		for e in (f.get("list", []) if f is Dictionary else []):
			if e is Dictionary and picked.has(str(e.get("id", ""))):
				return true
	return false

func pick_up() -> void:
	var net = _net()
	var map = mv
	_finish()
	if net != null:
		net.fight_resume()
	map._rebuild_bar()

func _area() -> Dictionary:
	if str(e.room) != "":
		return {"room": str(e.room)}
	if e.box.size() == 4:
		return {"box": e.box.duplicate()}
	return {}

func _area_key() -> String:
	return JSON.stringify(_area())

func _inside() -> Array:
	var area := _area()
	if area.is_empty():
		return []
	var rooms := Walls.rooms_of(rec)
	return _choosable().filter(func(tk): return Fight.in_area(area, rooms, tk))

# ---------- taps: a token in or out, a room ----------

func release(p: Vector2) -> void:
	if not _moved and not _two:
		var i: int = mv._token_at(p)
		if i >= 0 and not mv._bench().has(i):
			var tk: Dictionary = mv._tokens()[i]
			var id := str(tk.get("id", ""))
			if id != "" and not tk.has("of") and _choosable().has(tk):
				if picked.has(id):
					picked.erase(id)
				else:
					picked[id] = true
				_build_bar()
				mv._canvas.queue_redraw()
				return
	super.release(p)

# Everyone on the map, in the fight wherever they stand (as Fight! was before).
func _whole_map() -> void:
	e.room = ""
	e.box = []
	_area_was = _area_key()
	picked.clear()
	for tk in _choosable():
		picked[str(tk.id)] = true
	_build_bar()
	mv._canvas.queue_redraw()

# ---------- drawing: the area lit, a tick on each one in the fight ----------

func draw_on(c: Control) -> void:
	if not is_same(mv.current(), rec):
		return
	# Every room the DM drew, faint, so it's clear where to tap (they show only with Tools out).
	for rm in Walls.rooms_of(rec):
		if str(rm.get("id", "")) == str(e.room):
			continue
		var pts := Walls.pts_of(rm)
		for k in pts.size():
			c.draw_dashed_line(_to_screen(mv, pts[k]), _to_screen(mv, pts[(k + 1) % pts.size()]), Color(t.text, 0.55), 2.0 * K.S, 8 * K.S)
	_draw_area(mv, c, rec, e, true, false)
	var kept := _saved_pts()
	for k in kept.size():
		c.draw_line(_to_screen(mv, kept[k]), _to_screen(mv, kept[(k + 1) % kept.size()]), _saved_col(), 3.0 * K.S, true)
	var bench: Dictionary = mv._bench()
	var toks: Array = mv._tokens()
	var sq: float = mv._grid()[1].x * mv._scale
	for i in toks.size():
		if bench.has(i) or not picked.has(str(toks[i].get("id", ""))):
			continue
		var at: Vector2 = mv._token_pos(i, toks[i], bench)
		var r: float = mv._token_r(toks[i], sq)
		var rad := maxf(8.0 * K.S, r * 0.32)
		draw_tick(c, at + Vector2(r * 0.72, -r * 0.72), rad)

func draw_tick(c: Control, mid: Vector2, rad: float) -> void:
	c.draw_circle(mid, rad, t.accent)
	c.draw_polyline(PackedVector2Array([mid + Vector2(-0.5, 0.0) * rad, mid + Vector2(-0.12, 0.4) * rad, mid + Vector2(0.55, -0.42) * rad]), t.bg.fill2, maxf(2.0, rad * 0.3), true)

# The room of the fight saved on this map: its corners, or [].
func _saved_pts() -> PackedVector2Array:
	var sv := saved()
	if sv.is_empty():
		return PackedVector2Array()
	var a: Dictionary = sv.fight.get("area", {}) if sv.fight.get("area") is Dictionary else {}
	var pts := _outline(rec, {"room": str(a.get("room", "")), "box": a.get("box", []) if a.get("box") is Array else []})
	return pts if pts.size() >= 3 else PackedVector2Array()

func _saved_col() -> Color:
	return Color(t.get("danger", Color(0.88, 0.4, 0.38)), 0.9)

func look_3d() -> Dictionary:
	var l := super.look_3d()
	if not is_same(mv.current(), rec):
		return l
	var rooms := []
	for rm in Walls.rooms_of(rec):
		if str(rm.get("id", "")) != str(e.room):
			rooms.append([Walls.pts_of(rm), Color(t.text, 0.55), true])
	l.lines = rooms + l.lines
	var kept := _saved_pts()
	if kept.size():
		l.lines.append([kept, _saved_col(), false])
	l.ticks = picked.keys()
	return l

# ---------- the bar ----------

func _who_line() -> String:
	var players := []
	var mons := {}
	var order := []
	for tk in _choosable():
		if not picked.has(str(tk.id)):
			continue
		if str(tk.get("owner", "")) != "" or tk.get("me", false) or not mv.is_monster(str(tk.get("art", ""))):
			players.append(str(tk.get("name", "?")))
		else:
			var nm: String = mv.monster_name(str(tk.get("art", "")))
			if not mons.has(nm):
				mons[nm] = 0
				order.append(nm)
			mons[nm] += 1
	var parts: Array = players.duplicate()
	for nm in order:
		parts.append(nm if mons[nm] == 1 else "%s × %d" % [nm, mons[nm]])
	return ", ".join(parts)

# A token on the party's side: a player's, one that isn't a monster, an NPC the DM made friendly.
func _party(tk: Dictionary) -> bool:
	if str(tk.get("owner", "")) != "" or tk.get("me", false) or not mv.is_monster(str(tk.get("art", ""))):
		return true
	var MapPrep = load("res://core/map_prep.gd")
	return str(tk.get("npc", "")) != "" and str(MapPrep.npc(rec, str(tk.npc)).get("mood", "")) == "friendly"

# The ids of those surprised: the side the chip says, of those ticked.
func surprised_ids() -> Array:
	if surprised == "":
		return []
	return _choosable().filter(func(tk): return picked.has(str(tk.id)) and _party(tk) == (surprised == "party")).map(func(tk): return str(tk.id))

# What it does, by the years of those surprised (core/fight.gd: 2014's rule, 2024's).
func _surprise_words() -> String:
	var net = _net()
	var ids := surprised_ids()
	if ids.is_empty():
		return ""
	if net == null:
		net = load("res://core/table_net.gd").get_net(mv.get_tree())
	var years := {}
	for tk in _choosable():
		if str(tk.id) in ids:
			years[net._surprise_year(net.device_id() if tk.get("me", false) else str(tk.get("owner", "")))] = true
	var w14 := "no move, action or reaction until their first turn is over"
	var w24 := "disadvantage on their initiative"
	if surprised == "party" and net.house_rule("init") == "order":
		w24 = "no change, the party goes first at your table"
	if years.size() > 1:
		return "Surprised: by 2014's rules %s; by 2024's, %s." % [w14, w24]
	return "Surprised: %s." % (w24 if years.has("2024") else w14)

func _surprise_chip() -> Control:
	var on := surprised != ""
	var col: Color = load("res://ui/dm_card.gd")._amber(t)
	var c := K.P({"fill": Color(col, 0.18) if on else Color(0, 0, 0, 0), "radius": 10, "border": col if on else t.text2, "bw": 1.5},
		K.L("Surprised: %s" % {"": "nobody", "party": "the party", "monsters": "the monsters"}[surprised], t.fb, 15, col if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
	c.name = "SurpriseChip"
	c.tooltip_text = "Who didn't see the fight coming? A tap: the party, the monsters, nobody"
	K.on_tap(c, func():
		surprised = {"": "party", "party": "monsters", "monsters": ""}[surprised]
		_build_bar())
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c

# The house rule for the enemies' initiative, right where they're rolled (the user, 2026-12-22: "a slide
# toggle in the 'roll initiative'"): by kind (the free rules), one d20 for all (the user's way) or each its
# own (Gabe's). It's the same rule as in the House rules window, so it's kept. Only with two enemies or
# more ticked, and house rules on.
func _enemies() -> int:
	return _choosable().filter(func(tk): return picked.has(str(tk.id)) and str(tk.get("owner", "")) == "" and not tk.get("me", false) and str(tk.get("npc", "")) == "" and mv.is_monster(str(tk.get("art", "")))).size()

func _init_chip() -> Control:
	var net = _net()
	if net == null:
		net = load("res://core/table_net.gd").get_net(mv.get_tree())
	if net.house_rule("use") == "off" or _enemies() < 2:
		return null
	var cur: String = net.house_rule("mon_init")
	var c := K.P({"fill": Color(0, 0, 0, 0), "radius": 10, "border": t.text2, "bw": 1.5},
		K.L("Enemies roll: %s" % {"group": "by kind", "all": "one d20 for all", "each": "each its own"}[cur], t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
	c.name = "EnemyInitChip"
	c.tooltip_text = "The enemies' initiative: one roll for each kind (the rules), one d20 for all of them with their own bonuses, or each its own"
	K.on_tap(c, func():
		net.set_house("mon_init", {"group": "all", "all": "each", "each": "group"}[cur])
		_build_bar())
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c

func _build_bar() -> void:
	mv.mark_3d_dirty()  # what it shows changed (look_3d)
	if _area_key() != _area_was:
		# A room tapped or a box dragged: who's in it, ticked (and only them).
		_area_was = _area_key()
		picked.clear()
		for tk in _inside():
			picked[str(tk.id)] = true
	if is_instance_valid(_bar):
		_bar.queue_free()
	var short := _short
	var n := picked.size()
	var who := _who_line()
	var has_rooms := not Walls.rooms_of(rec).is_empty()
	var area := _area()
	var where := ""
	if area.is_empty() and n > 0:
		where = "Everyone on the map. Tap a token to take it out%s." % (", or tap a room" if has_rooms else ", or drag a box around the fight")
	elif area.is_empty():
		where = "Tap the room where the fight is, or drag a box. Whole map: everyone."
	else:
		where = "Tap a token to add or take it out. Another room, or drag a box."
	var v := K.VB(2)
	var sv := saved()
	if not sv.is_empty():
		var net = _net()
		var room := _saved_room(sv)
		var miss: Array = net.fight_missing(sv) if net != null else []
		var words := "A fight is saved here%s: %s." % [(" (" + room + ")") if room != "" else "", load("res://core/table_net.gd").fight_at_text(sv)]
		if not miss.is_empty():
			words += " %s %s here: passed over until back." % [" and ".join(miss) if miss.size() <= 2 else "%d players" % miss.size(), "isn't" if miss.size() == 1 else "aren't"]
		var up := _btn("Pick it up", true, func(): pick_up())
		up.name = "FightPickUp"
		var sc := K.P({"fill": Color(t.get("danger", t.accent), 0.14), "radius": 10, "border": Color(t.get("danger", t.accent), 0.7), "bw": 1.5},
			K.HB(10, [K.expand(K.L(words, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.center_v(up)]), [10, 6, 8, 6])
		sc.name = "SavedFight"
		v.add_child(sc)
		v.add_child(K.L("Or a new fight: everyone rolls. In its room, it's over; in another room, it's paused there.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		v.add_child(K.gap(0, 4))
	var head := "Where's the fight?" if n == 0 else "The fight: %d in it" % n
	if short:
		v.add_child(K.L(head + (" · " + who if who != "" else ""), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		v.add_child(K.L(head, t.fh, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
		if who != "":
			v.add_child(K.L(who, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L(where, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var sw := _surprise_words()
	if sw != "":
		var sl := K.L(sw, t.fb, 13, load("res://ui/dm_card.gd")._amber(t), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		sl.name = "SurpriseWords"
		v.add_child(sl)
	var btns := K.flow(8, 6)
	btns.alignment = FlowContainer.ALIGNMENT_END
	btns.add_child(_btn("Cancel", false, func(): _finish()))
	if not (area.is_empty() and n == _choosable().size()):
		btns.add_child(_btn("Whole map", false, func(): _whole_map()))
	if n > 0:
		var ic := _init_chip()
		if ic != null:
			btns.add_child(ic)
		btns.add_child(_surprise_chip())
	btns.add_child(_btn("Roll initiative", n > 0, func():
		if n > 0:
			go()))
	var inner: Control = v
	if short:
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := K.HB(6, btns.get_children().map(func(b):
			b.get_parent().remove_child(b)
			return K.center_v(b)))
		btns.free()
		inner = K.HB(12, [v, row])
	else:
		v.add_child(K.gap(0, 4))
		v.add_child(btns)
	_bar = K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 14, "border": t.accent, "bw": 2.0, "shadow": true}, inner, [14, 8 if short else 10, 14, 8 if short else 10])
	_bar.name = "FightBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bar)
	_place_bar()

# Roll initiative: the fight starts with those ticked. Everyone on the whole map: as before (anyone
# added later joins); else the area is kept, and whoever the DM left out stays out.
func go() -> void:
	if picked.is_empty() or not is_same(mv.current(), rec):
		return
	var all := _choosable()
	var area := _area()
	var map = mv
	var surp := surprised_ids()
	var sv := saved()
	if not sv.is_empty() and _overlaps(sv):
		_net().fight_drop_saved()  # the same place: No, everyone rolls anew
	# Another room: the new fight's save pauses the saved one (core/table_net.gd _fight_save), a chip by its room.
	_finish()
	if area.is_empty() and picked.size() == all.size():
		map._start_fight([], {}, [], surp)
		return
	var pool: Array = _inside() if not area.is_empty() else all
	var out := pool.filter(func(tk): return not picked.has(str(tk.id))).map(func(tk): return str(tk.id))
	map._start_fight(picked.keys(), area, out, surp)

# What the bar keeps clear of: the area, and every token ticked (one outside it, the tick above one
# at its top edge).
func _area_rect() -> Rect2:
	var r := super._area_rect()
	var bench: Dictionary = mv._bench()
	var toks: Array = mv._tokens()
	var sq: float = mv._grid()[1].x * mv._scale
	for i in toks.size():
		if bench.has(i) or not picked.has(str(toks[i].get("id", ""))):
			continue
		var tr := Rect2(mv._token_pos(i, toks[i], bench), Vector2.ZERO).grow(mv._token_r(toks[i], sq) + 10 * K.S)
		r = tr if r.size == Vector2.ZERO else r.merge(tr)
	return r
