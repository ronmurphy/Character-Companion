# Walls from a colour copy: the wand on the DM's tool strip (ui/dm_strip.gd, tool "copy"). Ann's idea,
# 2026-12-21; the user's pick A + C of mockups/shots/app/annart-options.jpg. Two steps on a card: the
# prompt and the map's picture go to any AI that paints; its picture in five flat colours comes back
# and core/map_colours.gd reads it. Then the check on the DM's own map (draw): nothing is kept, and
# nobody else sees it, until Use these (one Undo). Every window is a "?", a wall until the DM says
# what it is (ask: the map beside the copy); thin lines (cave edges, bridges) are one tap on or off.
# What was read stays with the map view (a meta) while the DM uses another tool or closes the strip.
extends Control

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const Colours := preload("res://core/map_colours.gd")
const MP := preload("res://core/map_photo.gd")
const MapPack := preload("res://core/map_pack.gd")
const TableNet := preload("res://core/table_net.gd")

const PICTURES := "*.png, *.jpg, *.jpeg, *.webp ; Pictures"
const WALL := Color(1.0, 0.62, 0.2)
const DOOR := Color(0.4, 0.75, 1.0)
const MAYBE := Color(0.45, 0.95, 0.85)
const LINE := Color(0.72, 0.6, 1.0)  # a thin line
const THIN_MOST := 0.15  # more of the walls than this drawn thin: caves, off at first
const LONG := 3.2  # squares: a longer wall is only kept or taken away here

var st  # the strip
var mv
var reading := false
var copied := false
var _card: Control
var _res := {}  # {"walls", "rooms"} as they'd be kept now

func setup(strip) -> Control:
	st = strip
	mv = strip.mv
	name = "WallCopy"
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self

# What was read for the map that's open: {"map", "rd", "thin"}, or {}.
func kept() -> Dictionary:
	var k = mv.get_meta("wall_copy", {})
	return k if k is Dictionary and not k.is_empty() and k.map == MP.map_file(mv.current()) else {}

func checking() -> bool:
	return not kept().is_empty()

func open() -> void:
	if checking():
		_count()
		_bar()
	else:
		_steps()

func close() -> void:
	if is_instance_valid(_card):
		_card.queue_free()
	_card = null

# ---------- the two steps ----------

func _steps(say := "", bad := false) -> void:
	close()
	var t: Dictionary = mv.t
	var v := K.VB(7)
	var x: Control = mv._chip(K.L("✕", t.fb, 13, t.text2), st.pick.bind("copy"))
	x.name = "CopyClose"
	v.add_child(K.HB(8, [K.expand(K.L("Walls from a colour copy", t.fh, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), x]))
	v.add_child(K.L("1  Give these two to an AI that makes pictures", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var one := _flow()
	var pr: Control = mv._chip(K.L("Prompt copied ✓" if copied else "Copy the prompt", t.fb, 13, t.text), func():
		DisplayServer.clipboard_set(Colours.PROMPT)
		copied = true
		_steps())
	pr.name = "CopyPrompt"
	one.add_child(pr)
	var sv: Control = mv._chip(K.L("Save the map's picture", t.fb, 13, t.text), _save)
	sv.name = "CopySave"
	one.add_child(sv)
	v.add_child(one)
	v.add_child(K.L("It paints your map again: walls red, doors green, windows blue.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("2  Bring its picture back", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if reading:
		v.add_child(K.L("Reading the picture…", t.fb, 13, t.text))
	else:
		var two := _flow()
		var op: Control = mv._chip(K.L("Open the colour copy", t.fb, 13, t.bg.fill2), _open, true)
		op.name = "CopyOpen"
		two.add_child(op)
		if OS.get_name() in ["Linux", "Windows", "macOS"]:
			var pa: Control = mv._chip(K.L("Paste it", t.fb, 13, t.text), _paste)
			pa.name = "CopyPaste"
			two.add_child(pa)
		v.add_child(two)
	var l := K.L(say if say != "" else "You see the walls on your map before anything is kept.", t.fb, 12, t.danger if bad else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	l.name = "CopySay"
	v.add_child(l)
	var look: Dictionary = (t.sheet as Dictionary).duplicate()
	look["radius"] = 12
	_card = K.P(look, v, [12, 9, 12, 10])
	_card.name = "CopySteps"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	place()

func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.mouse_filter = Control.MOUSE_FILTER_PASS
	f.add_theme_constant_override("h_separation", int(6 * K.S))
	f.add_theme_constant_override("v_separation", int(6 * K.S))
	return f

# The card beside the strip, as the tools' bubble; its words wrap, so its height settles a frame later.
func place() -> void:
	if is_instance_valid(st._fog_bar) and st.copy_check():
		_bar_width()
	if not is_instance_valid(_card) or not is_instance_valid(st._strip):
		return
	var s: Rect2 = Rect2(st._strip.position, st._strip.size)
	var right_side: bool = s.get_center().x > mv.size.x / 2.0
	var room: float = (s.position.x if right_side else mv.size.x - s.end.x) - 14 * K.S
	_card.custom_minimum_size.x = minf(340 * K.S, maxf(200 * K.S, room))
	var put := func():
		if not is_instance_valid(_card):
			return
		_card.size = Vector2(_card.custom_minimum_size.x, 0)
		_card.position = Vector2(s.position.x - _card.size.x - 8 * K.S if right_side else s.end.x + 8 * K.S, clampf(mv.size.y - _card.size.y - 14 * K.S, 4 * K.S, 60 * K.S + s.position.y))
		_card.position.x = clampf(_card.position.x, 4 * K.S, maxf(4 * K.S, mv.size.x - _card.size.x - 4 * K.S))
	put.call()
	if is_inside_tree():
		get_tree().process_frame.connect(put, CONNECT_ONE_SHOT)

func _save() -> void:
	var from := str(mv.current().get("map", ""))
	if not FileAccess.file_exists(from):
		_steps("This map's picture isn't on this device.", true)
		return
	var fd = mv._file_window(true, "Save the map's picture", MapPack.file_name(mv.current()).get_basename() + "." + from.get_extension(), PICTURES)
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		save_to(path))
	fd.popup_centered_ratio(0.9)

func save_to(path: String) -> void:
	var from := str(mv.current().get("map", ""))
	if not path.contains("://") and path.get_extension() == "":
		path += "." + from.get_extension()
	var f := FileAccess.open(path, FileAccess.WRITE)
	var ok := f != null and f.store_buffer(FileAccess.get_file_as_bytes(from))
	if f != null:
		f.close()
	_steps("Saved. Give it to the AI with the prompt." if ok else "Couldn't save the picture there. Try another folder.", not ok)

func _open() -> void:
	var fd = mv._file_window(false, "Open the colour copy", "", PICTURES)
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		take(picture(FileAccess.get_file_as_bytes(path))))
	fd.popup_centered_ratio(0.9)

func _paste() -> void:
	var img: Image = DisplayServer.clipboard_get_image() if DisplayServer.clipboard_has_image() else null
	if img == null or img.is_empty():
		_steps("There's no picture to paste. In the AI's chat, copy its picture first, or save it and use Open.", true)
		return
	take(img)

# A picture from a file's bytes, by what it is and not by its name (AIs name a JPEG .png); null if none.
static func picture(b: PackedByteArray) -> Image:
	var img := Image.new()
	var err := ERR_INVALID_DATA
	if b.size() > 12:
		if b[0] == 0x89 and b[1] == 0x50:
			err = img.load_png_from_buffer(b)
		elif b[0] == 0xFF and b[1] == 0xD8:
			err = img.load_jpg_from_buffer(b)
		elif b.slice(0, 4).get_string_from_ascii() == "RIFF":
			err = img.load_webp_from_buffer(b)
	return img if err == OK and not img.is_empty() else null

# The colour copy is here: read (in a thread, a tablet takes a moment), then the check on the map.
func take(img: Image) -> void:
	if reading:
		return
	var rec: Dictionary = mv.current()
	var file := MP.map_file(rec)
	var grid: Dictionary = (rec.get("grid", {}) as Dictionary).duplicate() if rec.get("grid") is Dictionary else {}
	var shape: float = mv._tex.get_width() / float(maxi(1, mv._tex.get_height())) if mv._tex != null else 0.0
	reading = true
	_steps()
	await _read(weakref(self), img, grid, shape, file)

# Not tied to the card: the strip may be closed while the thread is still at it.
static func _read(who: WeakRef, img: Image, grid: Dictionary, shape: float, file: String) -> void:
	var th := Thread.new()
	th.start(Colours.read.bind(img, grid, shape))
	while th.is_alive():
		await Engine.get_main_loop().process_frame
	var rd: Dictionary = th.wait_to_finish()
	var me = who.get_ref()
	if me != null and is_instance_valid(me.mv) and not me.is_queued_for_deletion():
		me._have(rd, img, file)

func _have(rd: Dictionary, img: Image, file: String) -> void:
	reading = false
	if rd.error != "":
		if st.tool == "copy":
			_steps(rd.error, true)
		return
	rd["pic"] = ImageTexture.create_from_image(img)
	mv.set_meta("wall_copy", {"map": file, "rd": rd, "thin": rd.thin_share <= THIN_MOST})
	if st.tool == "copy" and checking():
		close()
		_count()
		st._fog_bar_show()
		st._show_tip()

# ---------- the check, on the map ----------

func maybes() -> Array:
	var out := []
	var kp := kept()
	if not kp.is_empty():
		for i in kp.rd.pieces.size():
			var p: Dictionary = kp.rd.pieces[i]
			if p.as == "maybe" and (kp.thin or not p.thin):
				out.append(i)
	return out

func _count() -> void:
	var kp := kept()
	_res = Colours.result(kp.rd, kp.thin, Walls.rooms_of(mv.current())) if not kp.is_empty() else {}
	mv._canvas.queue_redraw()

static func _many(n: int, one: String) -> String:
	return "%d %s%s" % [n, one, "" if n == 1 else "s"]

# The bar along the bottom (the strip keeps and places it, as Fog's).
func _bar() -> void:
	var t: Dictionary = mv.t
	var kp := kept()
	var doors: int = _res.walls.filter(func(w): return w.k == "door").size()
	var v := K.VB(6)
	v.add_child(K.L("%s, %s. Tap a wall, a door or a ? to change it." % [_many(_res.rooms.size(), "room"), _many(doors, "door")], t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var had := Walls.of(mv.current()).size()
	if had > 0:
		v.add_child(K.L("They take the place of the walls and rooms you have now; Undo brings those back.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if kp.rd.warn != "":
		v.add_child(K.L(kp.rd.warn, t.fb, 12, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var row := _flow()
	var left := maybes().size()
	if left > 0:
		var m: Control = mv._chip(K.L("%s ›" % _many(left, "maybe window"), t.fb, 13, MAYBE), next)
		m.name = "CopyMaybes"
		m.tooltip_text = "Each counts as wall until you say what it is. Tap to go through them."
		row.add_child(m)
	if kp.rd.pieces.any(func(p): return p.thin):
		var th: Control = mv._chip(K.L("Caves and bridges: %s" % ("on" if kp.thin else "off"), t.fb, 13, LINE if kp.thin else t.text2), func():
			kp.thin = not kp.thin
			_count()
			st._fog_bar_show())
		th.name = "CopyThin"
		th.tooltip_text = "The lines drawn thin in the copy: cave edges, bridges, rails"
		row.add_child(th)
	var no: Control = mv._chip(K.L("Cancel", t.fb, 13, t.text2), cancel)
	no.name = "CopyCancel"
	row.add_child(no)
	var yes: Control = mv._chip(K.L("Use these", t.fb, 13, t.bg.fill2), use, true)
	yes.name = "CopyUse"
	row.add_child(yes)
	v.add_child(row)
	var look: Dictionary = (t.sheet as Dictionary).duplicate()
	look["radius"] = 12
	var bar := K.P(look, v, [12, 8, 12, 9])
	bar.name = "CopyBar"
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	st._fog_bar = bar
	_bar_width()
	st.add_child(bar)
	st._place_fog_bar.call_deferred()
	bar.minimum_size_changed.connect(st._place_fog_bar, CONNECT_DEFERRED)

# As wide as fits beside the strip (a phone turned while it's up).
func _bar_width() -> void:
	var room: float = mv.size.x - (st._strip.size.x if is_instance_valid(st._strip) else 0.0) - mv.rail_rect().size.x - 60 * K.S
	st._fog_bar.custom_minimum_size.x = clampf(room, 200 * K.S, 480 * K.S)

func cancel() -> void:
	mv.remove_meta("wall_copy")
	copied = false
	st.pick("copy")  # the tool off
	mv._canvas.queue_redraw()

func use() -> void:
	var kp := kept()
	if kp.is_empty():
		return
	var rec: Dictionary = mv.current()
	var net = TableNet.running(get_tree())
	if net != null and net.role != "" and net.fight_on_map() == MP.map_file(rec):
		mv.map_note("A fight is on this map. End it first, then use these walls: they wait here.", Callable(), 8.0)
		return
	_count()
	st._push()
	rec["walls"] = _res.walls
	rec["rooms"] = _res.rooms
	var said := "Walls put down: %s, %s." % [_many(_res.rooms.size(), "room"), _many(_res.walls.filter(func(w): return w.k == "door").size(), "door")]
	mv.remove_meta("wall_copy")
	copied = false
	st._saved()
	st.pick("copy")  # the tool off
	var ws: WeakRef = weakref(st)
	mv.map_note(said + " Door, Window, Erase and Handles change them.", func():
		var s = ws.get_ref()
		if s != null:
			s.undo(), 12.0)

func draw(c: Control) -> void:
	var kp := kept()
	if kp.is_empty() or _res.is_empty():
		return
	for i in _res.rooms.size():
		for poly in Walls.area_polys(_res.rooms, i):
			var pts := PackedVector2Array()
			for q in poly:
				pts.append(mv._sq_px(q))
			if pts.size() >= 3 and Geometry2D.triangulate_polygon(pts).size() > 0:
				c.draw_colored_polygon(pts, Color(mv.t.accent, 0.13))
	var lw := 3.0 * K.S
	for p in kp.rd.pieces:
		_line(c, mv._sq_px(p.a), mv._sq_px(p.b), p, lw, kp.thin)
	for i in maybes():
		var p: Dictionary = kp.rd.pieces[i]
		var m: Vector2 = (mv._sq_px(p.a) + mv._sq_px(p.b)) / 2.0
		c.draw_circle(m, 10 * K.S, Color(0.06, 0.2, 0.2, 0.95))
		c.draw_arc(m, 10 * K.S, 0, TAU, 24, MAYBE, 1.6 * K.S, true)
		var f: Font = mv.t.fb
		var fs := int(14 * K.S)
		var tw := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string(f, m + Vector2(-tw / 2.0, fs * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

# One piece as it's to be: a wall, door or window as the DM's own, a maybe dashed, a thin line lilac
# (faint when they're off), an open place dotted.
static func _line(c: Control, a: Vector2, b: Vector2, p: Dictionary, lw: float, thin: bool) -> void:
	if p.thin and not thin:
		c.draw_dashed_line(a, b, Color(LINE, 0.45), lw * 0.5, lw * 2.0, true)
		return
	if p.as == "open":
		c.draw_dashed_line(a, b, Color(1, 1, 1, 0.55), lw * 0.5, lw * 1.2, true)
		return
	c.draw_line(a, b, Color(0, 0, 0, 0.45), lw * 1.9, true)
	match p.as:
		"door":
			c.draw_line(a, b, DOOR, lw * 1.5, true)
		"window":
			c.draw_line(a, b, Color(0.7, 0.95, 1.0), lw * 0.7, true)
			c.draw_dashed_line(a, b, WALL, lw * 1.2, lw * 1.3, true)
		"maybe":
			c.draw_dashed_line(a, b, MAYBE, lw * 1.3, lw * 1.6, true)
		_:
			c.draw_line(a, b, LINE if p.thin else WALL, lw, true)

# A tap on the map: the piece under it is asked about (a "?" first: its badge is wider than its wall).
func tap(p: Vector2) -> void:
	var kp := kept()
	if kp.is_empty():
		return
	var best := -1
	var near := 14.0 * K.S
	for i in maybes():
		var q: Dictionary = kp.rd.pieces[i]
		var d: float = ((mv._sq_px(q.a) + mv._sq_px(q.b)) / 2.0).distance_to(p)
		if d < near:
			near = d
			best = i
	if best < 0:
		for i in kp.rd.pieces.size():
			var q: Dictionary = kp.rd.pieces[i]
			if q.thin and not kp.thin:
				continue
			var d: float = Geometry2D.get_closest_point_to_segment(p, mv._sq_px(q.a), mv._sq_px(q.b)).distance_to(p)
			if d < near:
				near = d
				best = i
	if best >= 0:
		ask(best)

# ---------- "What is this?" (C): the map beside the copy, and what it becomes ----------

func next() -> void:
	var list := maybes()
	if list.is_empty():
		mv._close_pop()
		return
	ask(list[0], true)

func ask(i: int, walk := false, skipped := 0) -> void:
	var kp := kept()
	var t: Dictionary = mv.t
	var p: Dictionary = kp.rd.pieces[i]
	var long: bool = p.k == "wall" and p.a.distance_to(p.b) > LONG
	var v := K.VB(8)
	v.name = "CopyAsk"
	var left := maybes().size()
	v.add_child(K.L("What is this?" + ("  %d to go" % (left - skipped) if walk and left - skipped > 1 else ""), t.fh, 18, t.text))
	var wide: bool = mv.size.x / K.S >= 640
	var w := 270.0 if wide else clampf(mv.size.x / K.S - 60.0, 180.0, 320.0)
	var h := clampf(mv.size.y / K.S - (230.0 if wide else 300.0), 90.0, 210.0)
	if not wide:
		h = minf(h, clampf((mv.size.y / K.S - 270.0) / 2.0, 70.0, 190.0))
	var pics: BoxContainer = K.HB(8) if wide else K.VB(6)
	pics.add_child(_zoom(mv._tex, "Your map", p, Vector2(w, h), true))
	pics.add_child(_zoom(kp.rd.pic, "The colour copy", p, Vector2(w, h), false))
	v.add_child(pics)
	v.add_child(K.L("A long wall: keep it or take it away. Doors go in with the Door tool, after Use these." if long else
		"The copy says %s." % {"window": "window, but it's often wrong about those", "door": "door"}.get(p.k, "wall"), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var row := _flow()
	var is_now: String = "wall" if p.as == "maybe" else p.as
	for o in ([["wall", "Wall"], ["open", "Take it away"]] if long else [["wall", "Wall"], ["window", "Window"], ["door", "Door"], ["open", "Nothing: open"]]):
		var on: bool = is_now == o[0]
		var b: Control = mv._chip(K.L(o[1], t.fb, 15, t.bg.fill2 if on else t.text), func():
			p.as = o[0]
			_count()
			st._fog_bar_show()
			var rest := maybes()
			if walk and rest.size() > skipped:
				ask(rest[skipped], true, skipped)
			else:
				mv._close_pop(), on)
		b.name = "CopyIs_" + o[0]
		row.add_child(b)
	if walk and left - skipped > 1:
		var sk: Control = mv._chip(K.L("Skip", t.fb, 15, t.text2), func(): ask(maybes()[skipped + 1], true, skipped + 1))
		sk.name = "CopySkip"
		row.add_child(sk)
	v.add_child(row)
	var full := (w * 2 + 8 if wide else w) + 24.0
	mv._pop(v, Vector2(maxf(6.0, (mv.size.x / K.S - full) / 2.0), maxf(6.0, (mv.size.y / K.S - h * (1 if wide else 2) - 170.0) / 2.0)), 640.0, true)

# The piece and what's round it, from the map's picture (with the walls drawn) or from the copy.
func _zoom(tex: Texture2D, title: String, p: Dictionary, sz: Vector2, lines: bool) -> Control:
	var t: Dictionary = mv.t
	var kp := kept()
	var pic := K.drawn(sz, func(c: Control):
		if tex == null:
			return
		var g: Array = mv._grid()
		var f: Vector2 = tex.get_size() / mv._tex.get_size()
		var across: float = clampf(p.a.distance_to(p.b) * 2.2, 8.0, 18.0)
		var see := Vector2(across, across * c.size.y / c.size.x)
		var from: Vector2 = (p.a + p.b) / 2.0 - see / 2.0
		var px := func(q: Vector2) -> Vector2: return (q - from) / see * c.size
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color.BLACK)
		c.draw_texture_rect_region(tex, Rect2(Vector2.ZERO, c.size), Rect2((g[0] + from * g[1]) * f, see * g[1] * f))
		if lines:
			for q in kp.rd.pieces:
				_line(c, px.call(q.a), px.call(q.b), q, 3.0 * K.S, kp.thin)
		var m: Vector2 = px.call((p.a + p.b) / 2.0)
		var r: float = maxf(px.call(p.a).distance_to(px.call(p.b)) * 0.75, 26 * K.S)
		c.draw_arc(m, r, 0, TAU, 48, Color(0, 0, 0, 0.7), 4 * K.S, true)
		c.draw_arc(m, r, 0, TAU, 48, Color.WHITE, 2 * K.S, true))
	pic.clip_contents = true
	return K.VB(3, [K.L(title, t.fb, 12, t.text2), pic])
