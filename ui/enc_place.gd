# The DM's encounters on a map (core/map_prep.gd; the user's idea as a DM, 2026-12-13: "in this
# encounter this is 3 bandits and 1 pirate ... a encounter token ... assign a area on the map as just
# that encounter, say a single room in a house of 10 rooms ... the monsters are randomly placed in
# that area, ready for interaction"; my pick A of mockups/shots/app/encounter-options.jpg).
# From + Token's "This map": + Encounter (a name, and how many of each of the map's creatures), then
# its area: a tap in a room the DM drew, or a box dragged across the squares (two fingers move the
# map). Kept, it stays a dashed outline with its name on the DM's map only; a tap on its name opens
# it again: Bring them in puts each on a free square inside, at random.
# The map (ui/map_view.gd) hands its taps and drags here while this is up (area_place), as for an
# area spell (ui/area_place.gd).
extends Control

const K := preload("res://ui/kit.gd")
const MapPrep := preload("res://core/map_prep.gd")
const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")
const AreaPlace := preload("res://ui/area_place.gd")
const EncHard := preload("res://ui/enc_hard.gd")

var mv  # the map (ui/map_view.gd)
var rec: Dictionary  # its map's record: another map shown closes this (Antigravity's review, 2026-12-13)
var t: Dictionary
var e: Dictionary  # the encounter as it's being set; saved by Keep and Bring them in
var _bar: Control
var _hid: Array = []
var _grab := true  # the map passes every release here (ui/map_view.gd _up)
var _moved := false
var _press := Vector2.ZERO
var _over := false
var _two := false  # a second finger came: the map moves, nothing set until the next press
var _short := false  # the bar's layout: one line (a phone on its side)

# The placer for one of the map's encounters, or null (none by that id, or something else is being
# placed on the map).
static func start(map, id: String) -> Control:
	var was = map.area_place
	if was != null and is_instance_valid(was):
		if not is_instance_of(was, load("res://ui/enc_place.gd")):
			map._close_pop()
			map.map_note("Place or cancel the spell's area first.", Callable(), 4.0)
			return null
		was._finish()  # another encounter's placer (or Fight!'s): this one instead (Antigravity's review, 2026-12-13)
	var en := MapPrep.encounter(map.current(), id)
	if en.is_empty():
		return null
	map._close_pop()
	var p = load("res://ui/enc_place.gd").new()
	p.name = "EncPlace"
	p.mv = map
	p.rec = map.current()
	p.t = map.t
	p.e = en
	map.add_child(p)
	p._start()
	# From Insert here (ui/map_menu.gd), one with no place yet: the square held is its place, to keep or to change.
	if map._place_at != null:
		if MapPrep.room_of(p.rec, en).is_empty() and (en.box as Array).size() != 4:
			p.wait_at(Vector2i(map._place_at))
		map._place_at = null
	return p

# Where they wait, from one square: its room, else a box round it with room for them.
func wait_at(sq: Vector2i) -> void:
	var i := Walls.room_at(Walls.rooms_of(rec), Vector2(sq) + Vector2(0.5, 0.5))
	if i >= 0:
		e.room = str(Walls.rooms_of(rec)[i].get("id", ""))
		e.box = []
	else:
		var n := 0
		for w in e.who:
			n += int(w.get("n", 1))
		var cr := _cols_rows(rec)
		var side := mini(clampi(ceili(sqrt(n * 2.0)), 3, 12), mini(cr.x, cr.y))
		var at := (sq - Vector2i.ONE * (side / 2)).clamp(Vector2i.ZERO, cr - Vector2i.ONE * side)
		e.box = [at.x, at.y, side, side]
		e.room = ""
	_build_bar()
	mv._canvas.queue_redraw()

func _start() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.area_place = self
	_short = mv.size.y < 560 * K.S
	AreaPlace.make_way(get_tree(), _hid, _short)
	_build_bar()
	mv._canvas.queue_redraw()

# ---------- the editor: its name, and how many of each of the map's creatures ----------

# id "": a new one. Saved, its placer opens (where they wait).
static func edit(map, id: String) -> void:
	var mrec: Dictionary = map.current()
	var en := MapPrep.encounter(mrec, id) if id != "" else {}
	var is_new := en.is_empty()
	if is_new:
		en = MapPrep.new_encounter(mrec)
	var t: Dictionary = map.t
	var counts := {}  # key|ed → how many
	for w in en.who:
		counts[str(w.key) + "|" + str(w.ed)] = int(w.n)
	# The map's creatures, and any in it since taken off the map's list.
	var list := MapPrep.roster(mrec)
	for w in en.who:
		if not list.any(func(x): return x.key == w.key and x.ed == w.ed):
			list.append({"key": str(w.key), "ed": str(w.ed)})
	var v := K.VB(8, [K.L("A new encounter" if is_new else "Encounter", t.fh, 19, t.text)])
	v.name = "EncEdit"
	var wide: bool = map.size.x > 480 * K.S  # room for the creatures' pictures beside their names
	if wide:
		v.custom_minimum_size.x = 420 * K.S
	var name_box := K.field(LineEdit.new(), t, 15, 8)
	name_box.name = "EncName"
	name_box.text = str(en.name)
	name_box.placeholder_text = "Its name (Ambush, The crypt's guards)"
	name_box.add_theme_font_override("font", t.fb)
	name_box.add_theme_font_size_override("font_size", int(15 * K.S))
	v.add_child(name_box)
	if list.is_empty():
		v.add_child(K.L("This map's list is empty. In + Token, tap All, then the star on each creature for this map: they show up here.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# How hard it is, for how many players of what level (ui/enc_hard.gd): the mark moves with each − and +.
	var who_now := func() -> Array:
		return list.map(func(x): return {"key": str(x.key), "ed": str(x.ed), "n": int(counts.get(str(x.key) + "|" + str(x.ed), 0))})
	var hard: Dictionary = EncHard.parts(map, t, who_now, func(): map._pop_refit(v))
	if not list.is_empty():
		v.add_child(hard.party)
		v.move_child(hard.party, 2)
	for x in list:
		var key := str(x.key) + "|" + str(x.ed)
		var num := K.L(str(counts.get(key, 0)), t.fn, 18, t.text, HORIZONTAL_ALIGNMENT_CENTER)
		num.custom_minimum_size.x = 30 * K.S
		var step := func(d: int):
			counts[key] = clampi(int(counts.get(key, 0)) + d, 0, MapPrep.ENC_N_MOST)
			num.text = str(counts[key])
			hard.show.call()
		var label := str(map.monster_name(str(x.key))) + (" (%s)" % x.ed if str(x.ed) != "" else "")
		var minus: Control = map._chip(K.L("−", t.fb, 18, t.accent, HORIZONTAL_ALIGNMENT_CENTER), step.bind(-1))
		var plus: Control = map._chip(K.L("+", t.fb, 18, t.accent, HORIZONTAL_ALIGNMENT_CENTER), step.bind(1))
		minus.name = "Less"
		plus.name = "More"
		var name_cr := K.VB(0, [K.L(label, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.L(EncHard.cr_line(str(x.key), str(x.ed)), t.fb, 12, t.text2)])
		var row := K.HB(8, [K.center_v(K.expand(name_cr)), K.center_v(minus), K.center_v(num), K.center_v(plus)])
		if wide and map.monster_pic(str(x.key)) != null:
			row.add_child(K.center_v(K.framed(map.monster_pic(str(x.key)), 34, "circle", t)))
			row.move_child(row.get_child(-1), 0)
		row.name = "Who_%s_%s" % [str(x.key), str(x.ed)]  # each its own (sibling names must differ)
		row.set_meta("key", str(x.key))
		row.set_meta("ed", str(x.ed))
		v.add_child(row)
	if not list.is_empty():
		hard.show.call()
		v.add_child(hard.hard)
	var pick := {"loot": str(en.get("loot", "")), "hide": en.get("hide", false) == true}
	# Seen at once, or waiting hidden (the user's pick D, 2026-12-25; ui/map_eye.gd).
	var hf := K.VB(4)
	hf.name = "EncHide"
	var hide_fill := {}
	hide_fill["f"] = func():
		for c in hf.get_children():
			hf.remove_child(c)
			c.queue_free()
		hf.add_child(load("res://ui/dm_card.gd").switch(t, [["Seen at once", t.success, "eye"], ["Hidden at first", t.accent, "eye"]], 1 if pick.hide else 0, func(k: int):
			pick.hide = k == 1
			await map.get_tree().process_frame  # not while the tap is still in it
			hide_fill.f.call()
			await map.get_tree().process_frame
			map._pop_refit(v)))  # its words may be a line longer: Save stays in sight
		hf.add_child(K.L("They wait unseen. Tap an eye to show one, then Show all for the rest." if pick.hide else "The players see them as soon as you bring them in.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	hide_fill.f.call()
	v.add_child(hf)
	# Its loot (core/map_prep.gd loot tables): beaten, the table is rolled into the fight's claim.
	var tables := MapPrep.loot_tables(mrec)
	if tables.is_empty():
		v.add_child(K.L("Its loot: none. Loot (on Prep's rail, or in •••) makes a table for this map.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		var lf := K.flow()
		lf.name = "EncLoot"
		var fill := {}
		fill["f"] = func():
			for c in lf.get_children():
				lf.remove_child(c)
				c.queue_free()
			lf.add_child(K.center_v(K.L("Its loot:", t.fb, 13, t.text2)))
			for lt in [{"id": "", "name": "None"}] + tables:
				var on: bool = str(lt.id) == pick.loot
				var c: Control = map._chip(K.L(str(lt.name), t.fb, 13, t.bg.fill2 if on else t.text), func():
					pick.loot = str(lt.id)
					fill.f.call_deferred(), on)
				c.name = "EncLoot_" + (str(lt.id) if str(lt.id) != "" else "none")
				lf.add_child(c)
		fill.f.call()
		v.add_child(lf)
	var btn := func(text: String, main: bool, fn: Callable) -> Control:
		var b := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 10, "border": t.accent if main else t.text2, "bw": 1.5},
			K.L(text, t.fb, 15, t.bg.fill2 if main else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
		b.name = "Btn" + text.replace(" ", "")
		K.on_tap(b, fn)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		return b
	var row_b := K.flow(8, 6)
	row_b.alignment = FlowContainer.ALIGNMENT_END
	if not is_new:
		row_b.add_child(btn.call("Remove", false, func():
			var was := MapPrep.encounter(mrec, id)
			MapPrep.drop_encounter(mrec, id)
			map._changed()
			map._close_pop()
			map._canvas.queue_redraw()
			map.map_note("%s removed." % str(was.get("name", "The encounter")), func():
				MapPrep.put_encounter(mrec, was)
				map._changed()
				map._canvas.queue_redraw())))
	row_b.add_child(btn.call("Cancel", false, func(): map._close_pop()))
	row_b.add_child(btn.call("Save", true, func():
		var nm := name_box.text.strip_edges()
		if nm != "":
			en.name = nm.left(40)
		var who := []
		for x in list:
			var n := int(counts.get(str(x.key) + "|" + str(x.ed), 0))
			if n > 0:
				who.append({"key": str(x.key), "ed": str(x.ed), "n": n})
		en.who = who
		en["loot"] = pick.loot
		en["hide"] = pick.hide
		MapPrep.put_encounter(mrec, en)
		map._changed()
		map._close_pop()
		start(map, str(en.id))))
	v.add_child(row_b)
	map._pop(v, Vector2(12, 52), 680.0)

# ---------- the grid ----------

static func _cols_rows(mrec: Dictionary) -> Vector2i:
	var g: Dictionary = mrec.get("grid", {}) if mrec.get("grid") is Dictionary else {}
	return Vector2i(maxi(1, int(g.get("across", 100))), maxi(1, int(g.get("down", 100))))

static func _to_screen(map, sq: Vector2) -> Vector2:
	var g: Array = map._grid()
	return map._off + (g[0] + sq * g[1]) * map._scale

static func _sq(map, screen: Vector2) -> Vector2:
	var g: Array = map._grid()
	return ((screen - map._off) / map._scale - g[0]) / g[1]

# ---------- the outlines on the DM's map ----------

# Its outline in squares: a room's corners, or the box's; [] without an area.
static func _outline(mrec: Dictionary, en: Dictionary) -> PackedVector2Array:
	var rm := MapPrep.room_of(mrec, en)
	if not rm.is_empty():
		return Walls.pts_of(rm)
	var b: Array = en.get("box", [])
	if b.size() != 4:
		return PackedVector2Array()
	var x0 := float(b[0])
	var y0 := float(b[1])
	return PackedVector2Array([Vector2(x0, y0), Vector2(x0 + b[2], y0), Vector2(x0 + b[2], y0 + b[3]), Vector2(x0, y0 + b[3])])

# What's filled inside that outline: a room less the rooms inside it, as the map tints them.
static func _polys(mrec: Dictionary, en: Dictionary, pts: PackedVector2Array) -> Array:
	var rooms: Array = Walls.rooms_of(mrec)
	for ri in rooms.size():
		if str(rooms[ri].get("id", "")) == str(en.get("room", "")):
			return Walls.area_polys(rooms, ri)
	return [pts] if pts.size() >= 3 else []

static func _label(en: Dictionary) -> String:
	return "%s · %d" % [str(en.name), MapPrep.count(en)]

# Where its name sits on screen (a tap there opens it): at the top left of its area, the same
# size at any zoom.
static func _label_rect(map, mrec: Dictionary, en: Dictionary) -> Rect2:
	var pts := _outline(mrec, en)
	if pts.is_empty():
		return Rect2()
	var lo := pts[0]
	for p in pts:
		lo = lo.min(p)
	var at := _to_screen(map, lo) + Vector2(4, 4) * K.S
	var fs := int(13 * K.S)
	var w: float = map.t.fb.get_string_size(_label(en), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 20 * K.S
	return Rect2(at, Vector2(w, 26 * K.S))

# Kept encounters, not yet brought in: a dashed outline and its name (the one being set is drawn
# by its placer).
static func draw_markers(map, c: Control) -> void:
	var mrec: Dictionary = map.current()
	var open_id := str(map.area_place.e.id) if map.area_place != null and is_instance_valid(map.area_place) and map.area_place.get("e") is Dictionary else ""
	for en in MapPrep.encounters(mrec):
		if en.in or en.id == open_id:
			continue
		_draw_area(map, c, mrec, en, false)

static func _draw_area(map, c: Control, mrec: Dictionary, en: Dictionary, open: bool, label := true) -> void:
	var pts := _outline(mrec, en)
	if pts.size() < 3:
		return
	var gold: Color = map.t.accent
	var scr := PackedVector2Array()
	for p in pts:
		scr.append(_to_screen(map, p))
	if open:  # being set: filled (a room less the rooms inside it, as the map tints them), a solid line
		for poly in _polys(mrec, en, pts):
			var fill := PackedVector2Array()
			for q in poly:
				fill.append(_to_screen(map, q))
			if fill.size() >= 3 and Geometry2D.triangulate_polygon(fill).size() > 0:
				c.draw_colored_polygon(fill, Color(gold, 0.24))
		var ring := scr.duplicate()
		ring.append(scr[0])
		c.draw_polyline(ring, gold, 3.0 * K.S, true)
	else:  # kept: dashed
		for i in scr.size():
			c.draw_dashed_line(scr[i], scr[(i + 1) % scr.size()], gold, 2.0 * K.S, 10 * K.S)
	if not label:
		return
	var lr := _label_rect(map, mrec, en)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(map.t.bg.fill2, 0.88)
	sb.border_color = gold
	sb.set_border_width_all(int(maxf(1.0, 1.5 * K.S)))
	sb.set_corner_radius_all(int(9 * K.S))
	c.draw_style_box(sb, lr)
	c.draw_string(map.t.fb, lr.position + Vector2(10 * K.S, lr.size.y / 2 + 5 * K.S), _label(en), HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * K.S), gold)

# The kept encounter whose name is under a tap, or "".
static func marker_at(map, p: Vector2) -> String:
	var mrec: Dictionary = map.current()
	for en in MapPrep.encounters(mrec):
		if not en.in and _label_rect(map, mrec, en).grow(6 * K.S).has_point(p):
			return str(en.id)
	return ""

func draw_on(c: Control) -> void:
	if is_same(mv.current(), rec):
		_draw_area(mv, c, rec, e, true)

# The same for the 3D views (ui/map_view_3d.gd _build_pick_3d), in squares: {fills: [corners], lines:
# [[corners, colour, dashed]], ticks: [a token's id]}.
func look_3d() -> Dictionary:
	if not is_same(mv.current(), rec):
		return {"fills": [], "lines": [], "ticks": []}
	var pts := _outline(rec, e)
	return {"fills": _polys(rec, e, pts), "lines": [[pts, mv.t.accent, false]] if pts.size() >= 3 else [], "ticks": []}

# ---------- taps and drags: a room, or a box ----------

func press(p: Vector2) -> void:
	_press = p
	_moved = false
	_two = false

# A second finger (ui/map_view.gd): the map moves and zooms; the area stays as it was.
func two_fingers() -> void:
	_two = true
	_moved = true

# A drag draws the box (two fingers still move the map).
func drag(p: Vector2) -> bool:
	if _two or (not _moved and p.distance_to(_press) < 10 * K.S):
		return true
	_moved = true
	var a := _sq(mv, _press).floor()
	var b := _sq(mv, p).floor()
	var lo := a.min(b)
	var hi := a.max(b)
	var cr := _cols_rows(rec)
	lo = lo.clamp(Vector2.ZERO, Vector2(cr - Vector2i.ONE))
	hi = hi.clamp(Vector2.ZERO, Vector2(cr - Vector2i.ONE))
	var box := [int(lo.x), int(lo.y), int(hi.x - lo.x) + 1, int(hi.y - lo.y) + 1]
	if box != e.box or str(e.room) != "":
		e.box = box
		e.room = ""
		_build_bar()
	mv._canvas.queue_redraw()
	return true

# A tap in a room takes the room (the smallest one there).
func release(p: Vector2) -> void:
	if not _moved and not _two:
		var rooms := Walls.rooms_of(rec)
		var i := Walls.room_at(rooms, _sq(mv, p))
		if i >= 0:
			e.room = str(rooms[i].get("id", ""))
			e.box = []
			_build_bar()
	mv._canvas.queue_redraw()

# ---------- the bar ----------

func _name_of(key: String) -> String:
	return str(mv.monster_name(key))

func _build_bar() -> void:
	mv.mark_3d_dirty()  # what it shows changed (look_3d)
	if is_instance_valid(_bar):
		_bar.queue_free()
	var cr := _cols_rows(rec)
	var n := MapPrep.squares(rec, e, cr.x, cr.y).size()
	# A short screen (a phone on its side): one line for its name and who's in it, the buttons beside.
	var short := _short
	var who := MapPrep.who_line(e, _name_of)
	var v := K.VB(2)
	if short:
		v.add_child(K.L("%s · %s" % [str(e.name), who if who != "" else "nobody in it yet: Edit"], t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		v.add_child(K.L(str(e.name), t.fh, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
		v.add_child(K.L(who if who != "" else "No creatures in it yet: Edit to add them.", t.fb, 13, t.text if who != "" else t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var where := "Tap a room, or drag a box, where they wait."
	if not MapPrep.room_of(rec, e).is_empty():
		where = "In a room: %d squares. Tap another room, or drag a box." % n
	elif e.box.size() == 4:
		where = "A box, %d × %d squares. Drag again, or tap a room." % [int(e.box[2]), int(e.box[3])]
	if e.in:
		where += " Brought in already: again adds them again."
	v.add_child(K.L(where, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var ready: bool = n > 0 and who != ""
	var btns := K.flow(8, 6)
	btns.alignment = FlowContainer.ALIGNMENT_END
	btns.add_child(_btn("Cancel", false, func(): _finish()))
	btns.add_child(_btn("Edit", false, func():
		_finish()
		edit(mv, str(e.id))))
	btns.add_child(_btn("Keep", n > 0 and not ready, func(): _keep()))
	btns.add_child(_btn("Bring them in", ready, func():
		if ready:
			bring()))
	var inner: Control = v
	if short:
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := K.HB(6, [btns.get_child(0), btns.get_child(1), btns.get_child(2), btns.get_child(3)].map(func(b):
			b.get_parent().remove_child(b)
			return K.center_v(b)))
		btns.free()
		inner = K.HB(12, [v, row])
	else:
		v.add_child(K.gap(0, 4))
		v.add_child(btns)
	_bar = K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 14, "border": t.accent, "bw": 2.0, "shadow": true}, inner, [14, 8 if short else 10, 14, 8 if short else 10])
	_bar.name = "EncBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bar)
	_place_bar()

func _place_bar() -> void:
	if not is_instance_valid(_bar):
		return
	# Beside a floating sheet, the DM's rail and column (map_view.free_span).
	var span: Vector2 = mv.free_span()
	var left := span.x
	var right := span.y
	var w := minf(right - left - 24 * K.S, (900.0 if _short else 560.0) * K.S)
	_bar.custom_minimum_size.x = w
	_bar.reset_size()
	_bar.call_deferred("reset_size")
	var y := 56 * K.S
	var gp: Vector2 = mv.global_position
	var x := left + (right - left - w) / 2.0
	var below: float = load("res://ui/turn_ui.gd").top_clear(get_tree(), Rect2(gp + Vector2(x, y), Vector2(w, 300 * K.S)))
	if below > -INF:
		y = maxf(y, below - gp.y + 10 * K.S)
	# Over the area being set: at the bottom instead (above the turn strip), when it's clear there.
	var bh: float = _bar.get_combined_minimum_size().y
	var ar := _area_rect()
	if ar.size != Vector2.ZERO and Rect2(Vector2(x, y), Vector2(w, bh)).intersects(ar):
		var bottom: float = mv.size.y - 12 * K.S
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method("covered_top") and tu.is_visible_in_tree():
				bottom = minf(bottom, tu.covered_top(mv.get_global_rect()) - gp.y - 10 * K.S)
		if not Rect2(Vector2(x, bottom - bh), Vector2(w, bh)).intersects(ar):
			y = bottom - bh
	_bar.position = Vector2(x, y)

# The map moved or zoomed (or settled after opening): the bar is placed again, off the area. Turned
# (a phone on its side, or upright again): the bar is made again for it. Another map shown (the
# DM's switch, the table's map arriving): this one closes, its encounter as it was.
var _view_was := []
func _process(_d: float) -> void:
	if not is_instance_valid(mv) or not is_instance_valid(_bar):
		return
	if not is_same(mv.current(), rec):
		_finish()
		return
	var short: bool = mv.size.y < 560 * K.S
	if short != _short:
		_short = short
		AreaPlace.make_way(get_tree(), _hid, _short)
		_build_bar()
		return
	var now := [mv._off, mv._scale, mv.size, _bar.size.y, mv.avoid, mv.free_span()]  # a card, the rail or the column too (batch 7)
	if now != _view_was:
		_view_was = now
		_place_bar()

# The area being set, on screen (zero size without one).
func _area_rect() -> Rect2:
	var pts := _outline(rec, e)
	if pts.is_empty():
		return Rect2()
	var r := Rect2(_to_screen(mv, pts[0]), Vector2.ZERO)
	for p in pts:
		r = r.expand(_to_screen(mv, p))
	return r

func _btn(text: String, main: bool, fn: Callable) -> Control:
	var b := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 10, "border": t.accent if main else t.text2, "bw": 1.5},
		K.L(text, t.fb, 15, t.bg.fill2 if main else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
	b.name = "Btn" + text.replace(" ", "")
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# ---------- keep, bring them in ----------

func _save() -> void:
	if not is_same(mv.current(), rec):
		return  # (its map isn't the one shown any more: _process closes this)
	MapPrep.put_encounter(rec, e)
	mv._changed()

func _keep() -> void:
	_save()
	mv.map_note("%s kept: a dashed outline on your map only. Tap its name to bring them in." % str(e.name), Callable(), 6.0)
	_finish()

# Each on a free square of its area, at random (the big ones first); those that don't fit are said.
# Returns the tokens put down.
func bring(rng: RandomNumberGenerator = null) -> Array:
	if not is_same(mv.current(), rec):
		return []
	var cr := _cols_rows(rec)
	var taken := {}
	for tk in mv._tokens():
		if tk.has("c") and tk.has("r"):
			var s: int = mv._span(tk)
			for dx in s:
				for dy in s:
					taken[Vector2i(int(tk.c) + dx, int(tk.r) + dy)] = true
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var was_in: bool = e.in
	var span_of := func(k: String, ed: String) -> int: return Monsters.squares(Monsters.token_size({"art": k, "ed": ed}))
	var at := MapPrep.spots(rec, e, cr.x, cr.y, taken, span_of, rng)
	var put := []
	for s in at:
		var tk: Dictionary = mv.add_monster(str(s.key), str(s.ed), Vector2i(int(s.c), int(s.r)))
		if e.get("hide", false):
			tk["hide"] = true  # they wait unseen (ui/map_eye.gd)
		tk["enc"] = str(e.id)  # beaten, its encounter's loot table is rolled (core/table_net.gd _fight_over)
		put.append(tk)
	if put.is_empty():
		# Nobody fitted: it stays waiting, and the placer open for a bigger area (Antigravity's
		# review, 2026-12-13: it was marked brought in with nobody on the map).
		_save()
		mv.map_note("%s: none of them fit in its area (no free squares). Pick a bigger room or box." % str(e.name), Callable(), 6.0)
		return put
	e.in = true
	_save()
	var short := MapPrep.count(e) - at.size()
	var said := "%s: %d brought in%s" % [str(e.name), put.size(), ", hidden. Tap an eye to show one, then Show all for the rest." if e.get("hide", false) else "."]
	if short > 0:
		said += " %d didn't fit in its area (no free squares left)." % short
	# Undo: they go again, and the encounter waits as it was.
	var map = mv
	var ids := put.map(func(tk): return str(tk.id))
	var en: Dictionary = e.duplicate(true)
	map.map_note(said, func():
		if not is_instance_valid(map) or not is_same(map.current(), rec):
			return
		var toks: Array = map._tokens()
		for i in range(toks.size() - 1, -1, -1):
			if ids.has(str(toks[i].get("id", ""))):
				toks.remove_at(i)
		map._sel = -1  # a card open on one of them goes with it
		map._show_token_bar()
		en.in = was_in
		MapPrep.put_encounter(rec, en)
		map._changed()
		map._canvas.queue_redraw(), 10.0)
	_finish()
	return put

# ---------- done ----------

func _finish() -> void:
	if _over:
		return
	_over = true
	AreaPlace.make_way(get_tree(), _hid, false)
	if is_instance_valid(mv):
		if mv.area_place == self:
			mv.area_place = null
		mv.mark_3d_dirty()
		mv._canvas.queue_redraw()
	queue_free()

func _exit_tree() -> void:
	AreaPlace.make_way(get_tree(), _hid, false)
	_over = true
	if is_instance_valid(mv) and mv.area_place == self:
		mv.area_place = null
