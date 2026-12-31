# The DM's hands on the furniture (core/things.gd; the user's pick, A and C together, 2026-12-27:
# mockups/shots/app/furniture-tool-options.jpg):
#   A: Tools › Furniture (ui/dm_strip.gd): pick a piece from its pictures, tap the map.
#   C: hold a square (or right-click it), "Put here", the same pictures (ui/map_menu.gd).
# One tapped has a ring, a knob and a card: Size − and +, Put out or Light, Turn, Copy, Remove. The ring's piece is dragged to move it,
# the knob to turn it (tapped: a quarter). With the tool out any piece can be dragged; without it only the ringed one, so
# a drag over a room full of furniture still moves the map. Undo: the tool strip's while it's out, else the note's.
# One of these sits on the map view while a piece is tapped. Only the DM has it; the players just see the furniture.
extends Control

const K := preload("res://ui/kit.gd")
const Things := preload("res://core/things.gd")
const Walls := preload("res://core/walls.gd")
const MapThings := preload("res://ui/fx/map_things.gd")
const MP := preload("res://core/map_photo.gd")

const KNOB := 30.0  # from the piece's edge to the knob, in units
const TOP := 56.0  # the map's bar

static var turns := {}  # kind → how the last one was turned: the next one lies the same way (a wall of bookshelves)

var mv
var id := ""
var for_map := ""
var _card: Control
var _card_for := []  # what the card says, to fill it again when it's another
var _how := ""  # "move" or "turn", while it's held
var _grab := Vector2.ZERO  # from its middle to the finger (squares)
var _pivot := Vector2.ZERO  # where it was put, before the turns moved it onto the squares: four quarters bring it back
var _was := {}  # as it was before the drag
var _flip := false  # the knob below it: no room above
var _snap := true
var _held := []  # while its size is changed: how the map lay and where the card was, so − and + stay under the finger

static func of(mv):
	var f = mv.get_node_or_null("Furnish")
	return f if f != null and not f.is_queued_for_deletion() else null

# The tapped piece's id, "" for none.
static func picked(mv) -> String:
	var f = of(mv)
	return f.id if f != null else ""

static func select(mv, pid: String, card := true) -> void:
	var f = of(mv)
	if f == null:
		f = load("res://ui/map_furnish.gd").new()
		f.name = "Furnish"
		f.mv = mv
		K.full(f)
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f.set_meta("cc_stay", true)  # the map's refresh keeps it (place closes it on another map)
		mv.add_child(f)
		mv.move_child(f, _under(mv).get_index() + 1)
	f.id = pid
	f.for_map = MP.map_file(mv.current())
	f._how = ""
	f._held = []
	var x: Dictionary = f._piece()
	if x.is_empty():
		close(mv)
		return
	f._pivot = Things.at_of(x)
	f._fill(card)
	f._show()

static func close(mv) -> void:
	var f = of(mv)
	if f == null:
		return
	f.name = "FurnishClosing"
	f.queue_free()
	mv._canvas.queue_redraw()
	mv.mark_3d_dirty()

# Each time the map is drawn or refreshed: it goes with its piece, and shuts when that's gone.
static func place(mv) -> void:
	var f = of(mv)
	if f == null:
		return
	if f._piece().is_empty() or f.for_map != MP.map_file(mv.current()) or not mv._dm_here() or mv.view_mode() == "fps":
		close(mv)
		return
	if f.get_index() < _under(mv).get_index():
		mv.move_child(f, _under(mv).get_index())
	if is_instance_valid(f._card) and f._card_for != f._says():
		f._fill.call_deferred(true)
	f._place_card()

# What it's right above: the map, the 3D one too. The bar, the tools and the cards are over it.
static func _under(mv) -> Node:
	return mv._view3d if is_instance_valid(mv._view3d) and mv._view3d.get_parent() == mv else mv._canvas

# ---------- what the DM does ----------

# One put down at a point (squares).
static func put(mv, k: String, sq: Vector2, card := false) -> void:
	if Things.of(mv.current()).size() >= Things.MOST:
		mv.map_note("That's %d pieces of furniture on this map: the most." % Things.MOST, Callable(), 4.0)
		return
	var turn := float(turns.get(k, 0))
	if Things.ALL[k].has("looks"):
		turn = 90.0 * (randi() % 4)  # trees and bushes: any way round, so a wood looks grown
	var x := Things.make(k, _spot(mv, k, turn, sq, snaps()), turn)
	_change(mv, x.id, "%s put down." % Things.name_of(x), func(l: Array): l.append(x))
	select(mv, x.id, card)

static func do_turn(mv, pid: String) -> void:
	var f = of(mv)
	var x := _find(mv, pid)
	if x.is_empty():
		return
	var to := posmod((roundi(float(x.get("turn", 0)) / 90.0) + 1) * 90, 360)
	var from: Vector2 = f._pivot if f != null and f.id == pid else Things.at_of(x)
	_change(mv, pid, "", func(_l): _lay(mv, x, from, to, snaps()))
	turns[str(x.k)] = to
	if f != null:
		f._held = []
		f._show()

# A size up (1) or down (-1), round its middle; one that lies on the squares stays on them. The user, 2026-12-27: "a object's
# size adjuster is a good idea".
static func do_size(mv, pid: String, way: int) -> void:
	var f = of(mv)
	var x := _find(mv, pid)
	if x.is_empty() or is_equal_approx(Things.next_size(x, way), Things.big(x)):
		return
	var mine: bool = f != null and f.id == pid
	var at := Things.at_of(x)
	var turn := int(x.get("turn", 0))
	var on := snaps() and at.distance_to(_spot(mv, str(x.k), turn, at, true, Things.big(x))) < 0.02
	var from: Vector2 = f._pivot if mine and on else at
	if mine and is_instance_valid(f._card):
		f._held = [f._lies(), f._card.position]
	_change(mv, pid, "", func(_l):
		Things.resize(x, Things.next_size(x, way))
		_lay(mv, x, from, turn, on))
	if mine:
		f._fill(true)
		f._show()

static func do_light(mv, pid: String) -> void:
	var x := _find(mv, pid)
	if x.is_empty():
		return
	_change(mv, pid, "", func(_l):
		if x.get("out", false):
			x.erase("out")
		else:
			x["out"] = true)
	var f = of(mv)
	if f != null and f.id == pid:
		f._fill(true)
		f._show()

static func do_copy(mv, pid: String) -> void:
	var x := _find(mv, pid)
	if x.is_empty():
		return
	if Things.of(mv.current()).size() >= Things.MOST:
		mv.map_note("That's %d pieces of furniture on this map: the most." % Things.MOST, Callable(), 4.0)
		return
	var g := _grid(mv)
	var at = Things.beside(mv.current(), x, g.x, g.y)
	if at == null:
		mv.map_note("No free spot near the %s for a copy." % Things.name_of(x).to_lower(), Callable(), 4.0)
		return
	var two := Things.make(str(x.k), at, float(x.get("turn", 0)))
	Things.resize(two, Things.big(x))
	if x.get("out", false):
		two["out"] = true
	_change(mv, two.id, "A copy of the %s." % Things.name_of(x).to_lower(), func(l: Array): l.append(two))
	select(mv, two.id)

static func do_remove(mv, pid: String) -> void:
	var x := _find(mv, pid)
	if x.is_empty():
		return
	close(mv)
	_change(mv, pid, "%s taken away." % Things.name_of(x), func(l: Array): l.erase(x))

# Every change: saved with the map, sent to every screen, and with an Undo: the strip's while it's out (its button is in
# sight), else in the note that says what was done.
static func _change(mv, pid: String, said: String, fn: Callable) -> void:
	var rec: Dictionary = mv.current()
	var strip = _strip(mv)
	if strip != null:
		strip._push(["things"])
	if not (rec.get("things") is Array):
		rec["things"] = []
	var i := _index(rec, pid)
	var was: Dictionary = rec.things[i].duplicate(true) if i >= 0 else {}
	fn.call(rec.things)
	mv.walls_saved()
	if said != "" and strip == null:
		mv.map_note(said, func(): _back(mv, pid, was, i), 8.0)

# The note's Undo: this one as it was ({}: it wasn't there), the others as they are now.
static func _back(mv, pid: String, was: Dictionary, i: int) -> void:
	var rec: Dictionary = mv.current()
	if not (rec.get("things") is Array):
		rec["things"] = []
	var now := _index(rec, pid)
	if now >= 0:
		rec.things.remove_at(now)
	if not was.is_empty():
		rec.things.insert(mini(i, rec.things.size()), was)
	mv.walls_saved()
	place(mv)

static func _strip(mv):
	return mv.walls_edit if mv.walls_edit != null and is_instance_valid(mv.walls_edit) else null

static func _index(rec: Dictionary, pid: String) -> int:
	var l := Things.of(rec)
	for i in l.size():
		if Things.fits(l[i]) and str(l[i].get("id", "")) == pid:
			return i
	return -1

static func _find(mv, pid: String) -> Dictionary:
	var i := _index(mv.current(), pid)
	return Things.of(mv.current())[i] if i >= 0 else {}

static func _grid(mv) -> Vector2i:
	var g: Dictionary = mv.current().get("grid", {}) if mv.current().get("grid") is Dictionary else {}
	return Vector2i(int(g.get("across", 0)), int(g.get("down", 0)))

# The strip's Snap to grid, which it keeps on this device.
static func snaps() -> bool:
	return load("res://ui/dm_strip.gd")._pref("dm_snap", "1") != "0"  # (it preloads this one)

static func _spot(mv, k: String, turn: float, sq: Vector2, snap: bool, by := 1.0) -> Vector2:
	var g := _grid(mv)
	return Things.inside(k, turn, Things.spot(k, turn, sq, snap, by), g.x, g.y, by)

static func _lay(mv, x: Dictionary, sq: Vector2, turn: int, snap: bool) -> void:
	var at := _spot(mv, str(x.k), turn, sq, snap, Things.big(x))
	x["at"] = [snappedf(at.x, 0.01), snappedf(at.y, 0.01)]
	x["turn"] = turn

# ---------- the finger on the map (ui/map_view.gd, ui/map_view_3d.gd) ----------

# A press: the ringed piece or its knob taken hold of; with the tool out (any), whichever is there. p: the screen's point
# (2D: the knob is drawn there), sq: the map's.
static func press(mv, p: Vector2, sq: Vector2, any := false) -> bool:
	var f = of(mv)
	if f != null and not mv.is_3d() and p.distance_to(f._knob()) <= 20.0 * K.S:
		f._take("turn", sq)
		return true
	if f != null and Things.covers(f._piece(), sq):
		f._take("move", sq)
		return true
	var i := Things.under(mv.current(), sq) if any else -1
	if i < 0:
		return false
	select(mv, str(Things.of(mv.current())[i].id), false)
	of(mv)._take("move", sq)
	return true

# A tap where no tool, token or door takes it: that piece's card. False: none there.
static func tap(mv, sq: Vector2) -> bool:
	if not mv._dm_here():
		return false
	return tap_piece(mv, Things.under(mv.current(), sq))

static func tap_piece(mv, i: int) -> bool:
	if i < 0 or not mv._dm_here():
		return false
	select(mv, str(Things.of(mv.current())[i].id))
	return true

# 3D: the ringed one taken hold of (i: the piece under the finger, ui/map_view_3d.gd pick_thing_at).
static func press_piece(mv, i: int, sq: Vector2) -> bool:
	if i < 0 or not mv._dm_here() or str(Things.of(mv.current())[i].id) != picked(mv):
		return false
	of(mv)._take("move", sq)
	return true

func _take(how: String, sq: Vector2) -> void:
	_how = how
	_held = []
	_was = {}
	_snap = snaps()
	_grab = sq - Things.at_of(_piece())

func drag(p: Vector2, sq: Vector2) -> void:
	var x := _piece()
	if x.is_empty() or _how == "":
		return
	if _was.is_empty():
		_was = x.duplicate(true)
		if _strip(mv) != null:
			_strip(mv)._push(["things"])
		if is_instance_valid(_card):
			_card.visible = false
	if _how == "move":
		_lay(mv, x, sq - _grab, int(x.get("turn", 0)), _snap)
	else:
		var a: float = rad_to_deg((p - (mv._sq_px(_pivot) as Vector2)).angle()) + (-90.0 if _flip else 90.0)
		_lay(mv, x, _pivot, posmod(roundi(snappedf(a, 45.0 if _snap else 5.0)), 360), _snap)
	mv._canvas.queue_redraw()
	mv.mark_3d_dirty()

func let_go() -> void:
	var x := _piece()
	var how := _how
	_how = ""
	if x.is_empty():
		return
	if _was.is_empty():  # not dragged: a tap
		if how == "turn":
			do_turn(mv, id)
		else:
			_fill(not is_instance_valid(_card))
			_show()
		return
	if how == "move":
		_pivot = Things.at_of(x)
	else:
		turns[str(x.k)] = int(x.turn)
	if is_instance_valid(_card):
		_card.visible = true
	if x.at != _was.at or x.turn != _was.turn:
		mv.walls_saved()
	elif _strip(mv) != null:
		_strip(mv)._undo.pop_back()  # back where it was: nothing to undo
	_show()

# A second finger came (the map moves): it goes back.
func cancel() -> void:
	var x := _piece()
	_how = ""
	if x.is_empty() or _was.is_empty():
		return
	x["at"] = _was.at
	x["turn"] = _was.turn
	_was = {}
	if _strip(mv) != null:
		_strip(mv)._undo.pop_back()
	if is_instance_valid(_card):
		_card.visible = true
	_show()

func _piece() -> Dictionary:
	return _find(mv, id)

func _show() -> void:
	mv._canvas.queue_redraw()
	mv.mark_3d_dirty()
	place(mv)

# ---------- its ring, knob and card ----------

# Half of what it takes up on the screen, as it's turned.
func _half() -> Vector2:
	var x := _piece()
	var s := Things.takes(x) / 2.0
	var a := Things.turn_of(x)
	var one: Vector2 = mv._sq_px(Vector2.ONE) - mv._sq_px(Vector2.ZERO)
	return Vector2(absf(cos(a)) * s.x + absf(sin(a)) * s.y, absf(sin(a)) * s.x + absf(cos(a)) * s.y) * one

func _knob() -> Vector2:
	var x := _piece()
	if x.is_empty():
		return Vector2(-9999, -9999)
	var one: float = (mv._sq_px(Vector2(1, 0)) - mv._sq_px(Vector2.ZERO)).x
	var up := Vector2.UP.rotated(Things.turn_of(x)) * (Things.takes(x).y / 2.0 * one + KNOB * K.S)
	var mid: Vector2 = mv._sq_px(Things.at_of(x))
	if _how != "turn":
		_flip = (mid + up).y < TOP * K.S and (mid - up).y < mv.size.y - 30.0 * K.S
	return mid + (-up if _flip else up)

static func paint(mv, c: CanvasItem) -> void:
	var f = of(mv)
	if f == null or f._piece().is_empty():
		return
	var x: Dictionary = f._piece()
	var ink: Color = mv.t.accent
	var one: Vector2 = mv._sq_px(Vector2.ONE) - mv._sq_px(Vector2.ZERO)
	var mid: Vector2 = mv._sq_px(Things.at_of(x))
	var h := Things.takes(x) / 2.0 * one
	var pts := PackedVector2Array()
	for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		pts.append(mid + (v * h).rotated(Things.turn_of(x)))
	c.draw_polyline(pts, Color(0, 0, 0, 0.55), 5.0 * K.S, true)
	c.draw_polyline(pts, ink, 2.5 * K.S, true)
	var knob: Vector2 = f._knob()
	var from: Vector2 = mid + (knob - mid).normalized() * h.y
	c.draw_line(from, knob, Color(0, 0, 0, 0.55), 4.5 * K.S, true)
	c.draw_line(from, knob, ink, 2.0 * K.S, true)
	c.draw_circle(knob, 10.5 * K.S, Color(0, 0, 0, 0.6))
	c.draw_circle(knob, 9.0 * K.S, ink)
	c.draw_arc(knob, 4.5 * K.S, deg_to_rad(-60), deg_to_rad(200), 14, mv.t.bg.fill2, 1.6 * K.S, true)

func _says() -> Array:
	var x := _piece()
	return [id, x.get("out", false), Things.big(x), Walls.place(mv.current())]

func _fill(show: bool) -> void:
	if is_instance_valid(_card):
		_card.queue_free()
	_card = null
	var x := _piece()
	if not show or x.is_empty():
		return
	var t: Dictionary = mv.t
	_card_for = _says()
	var title := [K.L(Things.name_of(x), t.fh, 16, t.text)]
	var chips := []
	if Things.ALL[x.k].has("fire"):
		var out: bool = x.get("out", false)
		var reach: Array = Walls.LIGHTS[Things.light_of(str(x.k))]
		var how := "out" if out else ("burning · no light by day" if Walls.place(mv.current()) == "day" else "lit, %d/%d ft" % [reach[0], reach[1]])
		title.append(K.center_v(K.L(how, t.fb, 12, t.text2)))
		chips.append(["Light it" if out else "Put out", do_light])
	chips.append_array([["Turn", do_turn], ["Copy", do_copy], ["Remove", do_remove]])
	var row := K.HB(6)
	for ch in chips:
		var fn: Callable = ch[1]
		var c: Control = mv._chip(K.L(ch[0], t.fb, 14, t.danger if ch[0] == "Remove" else t.text), func(): fn.call(mv, id))
		c.name = "Thing_" + str(ch[0]).replace(" ", "")
		row.add_child(c)
	var by := K.HB(6, [K.center_v(K.L("Size", t.fb, 14, t.text2))])
	for way in [-1, 1]:
		var end := is_equal_approx(Things.next_size(x, way), Things.big(x))
		var c: Control = mv._chip(K.L("−" if way < 0 else "+", t.fb, 14, Color(t.text, 0.3) if end else t.text, HORIZONTAL_ALIGNMENT_CENTER), func(): do_size(mv, id, way))
		c.name = "Thing_Smaller" if way < 0 else "Thing_Bigger"
		c.custom_minimum_size.x = 44 * K.S
		if way > 0:
			var now := K.L("%d%%" % roundi(Things.big(x) * 100), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_CENTER)
			now.name = "ThingSize"
			now.custom_minimum_size.x = 44 * K.S  # (as wide at 50% as at 300%: the + stays where it is)
			by.add_child(K.center_v(now))
		by.add_child(c)
	var st: Dictionary = (t.sheet as Dictionary).duplicate()
	st["radius"] = 12
	_card = K.P(st, K.VB(7, [K.HB(8, title), by, row]), [12, 8, 12, 10])
	_card.name = "ThingCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	_place_card()

# How the map lies on the screen now.
func _lies() -> Array:
	var v3 = mv._view3d if mv.is_3d() and is_instance_valid(mv._view3d) else null
	return [mv.size] + [Vector2.ZERO, Vector2.ONE].map(func(p): return v3.sq_to_screen(p) if v3 != null else mv._sq_px(p))

# Under it, else over it: on the screen, clear of the knob, the tools' bar and what's docked beside the map.
func _place_card() -> void:
	if not is_instance_valid(_card) or _piece().is_empty():
		return
	var sz := _card.get_combined_minimum_size()
	_card.size = sz
	if _held.size() and _held[0] == _lies() and (mv.is_3d() or not Rect2(_held[1], sz).has_point(_knob())):
		_card.position = _held[1]
		return
	_held = []
	var mid: Vector2 = mv._sq_px(Things.at_of(_piece()))
	var half := _half()
	var knob := _knob()
	if mv.is_3d() and is_instance_valid(mv._view3d):
		mid = mv._view3d.sq_to_screen(Things.at_of(_piece()))
		half = Vector2(30, 30) * K.S
		knob = mid
	var low: float = mv.size.y - 8 * K.S
	var strip = _strip(mv)
	if strip != null and is_instance_valid(strip._fog_bar):
		low = strip._fog_bar.position.y - 8 * K.S
	var y := maxf(mid.y + half.y, knob.y + 10 * K.S) + 10 * K.S
	if y + sz.y > low:
		y = minf(mid.y - half.y, knob.y - 10 * K.S) - 10 * K.S - sz.y
	y = clampf(y, TOP * K.S, maxf(TOP * K.S, low - sz.y))
	var span: Vector2 = mv.free_span(Vector2(y, y + sz.y))
	_card.position = Vector2(clampf(mid.x - sz.x / 2.0, span.x + 6 * K.S, maxf(span.x + 6 * K.S, span.y - sz.x - 6 * K.S)), y)

# ---------- the pictures ----------

# One to pick: its picture, its name under it (named), and a frame when it's the one picked (on).
static func cell(mv, k: String, fn: Callable, named := false, on := false) -> Control:
	var t: Dictionary = mv.t
	var pic := TextureRect.new()
	pic.texture = MapThings.icon(k)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.custom_minimum_size = Vector2(36, 36) * K.S
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var body: Control = pic
	if named:
		body = K.VB(1, [pic, K.L(Things.ALL[k].name, t.fb, 10, t.text, HORIZONTAL_ALIGNMENT_CENTER)])
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := K.P({"fill": Color(t.accent, 0.2) if on else Color(t.text, 0.05), "radius": 8, "border": t.accent if on else Color(t.text, 0.12), "bw": 2.0 if on else 1.0}, body, [2, 3, 2, 3] if named else [4, 4, 4, 4])
	p.name = "Piece_" + k
	p.tooltip_text = Things.ALL[k].name
	K.on_tap(p, fn.bind(k))
	return p

# C: "Put here", in the square's own menu.
static func put_here(mv, sq: Vector2) -> Control:
	var gr := GridContainer.new()
	gr.columns = 5
	gr.add_theme_constant_override("h_separation", int(4 * K.S))
	gr.add_theme_constant_override("v_separation", int(4 * K.S))
	for g in Things.GROUPS:
		for k in g[1]:
			gr.add_child(K.expand(cell(mv, k, func(kind: String):
				mv._close_pop()
				put(mv, kind, sq, true), true)))
	var box := K.VB(5, [K.L("Put here", mv.t.fh, 14, mv.t.accent), gr])
	box.name = "PutHere"
	return K.P({"fill": Color(0, 0, 0, 0)}, box, [4, 5, 4, 2])
