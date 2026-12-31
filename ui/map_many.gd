# Many pieces of furniture at once (the user's pick, A, C and D together, 2026-12-27:
# mockups/shots/app/paint-trees-options.jpg), beside One in the Furniture tool's bar (ui/dm_strip.gd):
#   Paint: drag, and they stand along the finger's way.
#   Fill an area: drawn as the Fog tool's areas are (ui/dm_strip.gd area_way: Box, Shape, Round, or a loop round it), it
#     fills by chance (core/things.gd fill). A card then has Again, Thinner, Thicker and Undo.
#   Several kinds ticked: a mixed wood. Clear: takes away the ticked kinds that are painted over, or in the area; with
#     Everything, any furniture (the user, 2026-12-27: "i had a bush selected, dragged over a chest, and the chest was removed also").
# One Undo takes back a whole stroke or a whole fill. One of these sits on the strip while it's out.
extends Control

const K := preload("res://ui/kit.gd")
const Things := preload("res://core/things.gd")
const Furnish := preload("res://ui/map_furnish.gd")

const HOWS := [["one", "One"], ["paint", "Paint"], ["fill", "Fill an area"]]
const MUCH := [["thin", "Thin"], ["some", "Some"], ["thick", "Thick"], ["none", "Clear"]]
const TOP := 56.0  # the map's bar

var st  # the strip
var how := "one"
var way := "loop"  # how the area is drawn
var much := "some"
var kinds := ["tree"]  # the ticked ones
var every := false  # Clear takes any kind, not only the ticked ones
var painting := false  # a stroke that has changed something: Undo has it, the table hears of it when it ends
var last := {}  # the last fill, while its card is up: {"pts", "ids", "undo": what Undo goes back to}
var _there := []  # the pieces on the map, kept through a stroke
var _list = null  # the map's own list they're from: another one came from the table when it isn't this (_again)
var _mine := []  # what this stroke put down
var _gone := {}  # {id: true}, what it took away
var _next := ""  # furniture, several kinds ticked: whose turn it is
var _missed := 0  # and how long it has found no place
var _keep := []  # the tokens' squares
var _rng := RandomNumberGenerator.new()
var _card: Control

func setup(strip):
	st = strip
	name = "Many"
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self

# ---------- the bar ----------

# The rows over the pictures, each as many chips as the room takes (groups stay together).
func rows(room: float, one_row := false) -> Array:
	var t: Dictionary = st.mv.t
	if _in_bar() and mine():
		var said := _card_parts()
		if not one_row:
			return [K.HB(8, said[0]), said[1]]
		for x in said[0].slice(1, -1):  # no room for these in the one row
			x.free()
		return [K.HB(8, said[0].slice(0, 1) + [said[1]] + said[0].slice(-1))]
	var groups := [[]]
	if not one_row:
		var head := K.L("PUT DOWN", t.fb, 11, t.text2)
		head.custom_minimum_size.x = 76 * K.S
		groups[0].append(K.center_v(head))
	for h in HOWS:
		groups[0].append(_pick(h[1], how == h[0], set_how.bind(h[0]), "How_" + h[0]))
	if how != "one":
		var g := []
		for m in MUCH:
			g.append(_pick(m[1], much == m[0], set_much.bind(m[0]), "Much_" + m[0]))
		groups.append(g)
		if clears():
			groups.append([_pick("Everything", every, set_every, "ClearEvery")])
	if how == "fill":
		groups.insert(1, st.area_chips(way, set_way, "FillArea_"))
	var out := []
	var line: HBoxContainer = null
	var wide := 0.0  # the line's, so far
	for g in groups:
		var hb := K.HB(5, g)
		var w: float = st.wide(hb)
		if line != null and (one_row or wide + w + 14 * K.S <= room):
			line.add_child(hb)
			wide += w + 14 * K.S
		else:
			if out.is_empty() and not one_row and w > room:
				hb.remove_child(g[0])  # a phone held upright: no room for PUT DOWN
				g[0].queue_free()
				w = st.wide(hb)
			line = K.HB(14, [hb])
			wide = w
			out.append(line)
	return out

func _pick(text: String, on: bool, fn: Callable, nm: String) -> Control:
	var t: Dictionary = st.mv.t
	var c: Control = st.mv._chip(K.L(text, t.fb, 13, t.bg.fill2 if on else t.text), fn, on)
	c.name = nm
	return c

func ticked() -> Array:
	return [st.thing] if how == "one" else Things.ALL.keys() if clears() and every else kinds

# Clear is on; and whether it takes this piece.
func clears() -> bool:
	return how != "one" and much == "none"

func goes(x: Dictionary) -> bool:
	return every or kinds.has(str(x.k))

func set_every() -> void:
	every = not every
	_fresh()

func set_how(h: String) -> void:
	if h != "one" and how == "one":
		kinds = [st.thing]
		_can_mix()
	elif h == "one" and how != "one":
		st.thing = kinds[0]
	how = h
	_fresh()

func set_much(m: String) -> void:
	much = m
	_can_mix()
	_fresh()

# Only Clear has a fire ticked, or a tree and a chest: to put down, what goes with the first one.
func _can_mix() -> void:
	if clears():
		return
	kinds = kinds.filter(func(k): return not Things.ALL[k].has("fire"))
	kinds = kinds.filter(func(k): return Things.grows(k) == Things.grows(kinds[0])) if kinds.size() else ["tree"]

func set_way(w: String) -> void:
	way = w
	_fresh()

# A picture tapped. Paint and Fill: ticked beside the others, or off again. Trees and bushes mix, furniture mixes, the two don't.
# Clear: any of them, a fire too; the first one after Everything is the only one.
func tick(k: String) -> void:
	if clears() and every:
		every = false
		kinds = [k]
		_fresh()
		return
	if Things.ALL[k].has("fire") and not clears():
		how = "one"
		st.thing = k
		_fresh()
		st._show_tip("%s: tap the map to put one down. Fires go down one at a time: each one lights the map." % Things.ALL[k].name)
		return
	if kinds.has(k):
		if kinds.size() > 1:
			kinds.erase(k)
	elif clears() or Things.grows(k) == Things.grows(kinds[0]):
		kinds.append(k)
	else:
		kinds = [k]
	_fresh()

func _fresh() -> void:
	close_card()
	Furnish.close(st.mv)
	st._stop_run()
	st._fog_bar_show()
	st.mv._canvas.queue_redraw()
	st._show_tip(says())

func says() -> String:
	if how == "one":
		return "%s: tap the map to put one down." % Things.ALL[st.thing].name
	var draw: String = {"loop": "Draw round an area with your finger", "box": "Drag a box from corner to corner", "round": "Drag a round area from its middle out", "shape": "Tap an area's corners, then Close it"}[way]
	if much == "none":
		var gone := "all the furniture" if every else "only the %s" % _names()
		return ("Clear: drag, and %s under your finger goes." if every else "Clear: drag, and %s under your finger go. Tick more pictures, or Everything.") % gone if how == "paint" else "%s: %s in it %s." % [draw, gone, "goes" if every else "go"]
	var what := _names()
	if how == "paint":
		return "Drag over the map: %s stand along the way. Tick more pictures to mix them." % what
	return "%s: it fills with %s. Tick more pictures to mix them." % [draw, what]

func _names() -> String:
	var l := kinds.map(func(k): return many_of(k))
	return l[0] if l.size() == 1 else ", ".join(l.slice(0, -1)) + " and " + l[l.size() - 1]

static func many_of(k: String) -> String:
	var n := str(Things.ALL[k].name).to_lower()
	return n.trim_suffix("f") + "ves" if n.ends_with("shelf") else n + ("es" if n.ends_with("sh") else "s")

# ---------- Paint ----------

# How far from the finger one may stand (squares), so a stroke is a belt of trees and not a string of them.
func reach() -> float:
	if much == "none":
		return 0.8
	return _widest() * 0.55 if Things.grows(kinds[0]) else 0.5

func _widest() -> float:
	var w := 0.0
	for k in kinds:
		w = maxf(w, Things.size_of(k).x)
	return w

func begin() -> void:
	painting = false
	_mine = []
	_gone = {}
	_next = ""
	_list = null
	_again()
	_keep = taken()

# A DM at someone else's table: a door opened there, or the host's answer to the last stroke, brings the map's list anew in the
# middle of this one, which the table hasn't heard of yet: what it did so far is done to that list too.
func _again() -> void:
	var rec: Dictionary = st.mv.current()
	if _list != null and is_same(rec.get("things"), _list):
		return
	if painting:
		var l := Things.of(rec).filter(func(x): return not (x is Dictionary and _gone.has(str(x.get("id", "")))))
		var have := {}
		for x in l:
			if x is Dictionary:
				have[str(x.get("id", ""))] = true
		for x in _mine:
			if not have.has(x.id) and l.size() < Things.MOST:
				l.append(x)
		rec["things"] = l
	_list = rec.get("things")
	_there = Things.good(rec)

func _add(x: Dictionary) -> void:
	_change()
	_list.append(x)
	_there.append(x)
	_mine.append(x)

func paint(from: Vector2, to: Vector2) -> void:
	_again()
	var rec: Dictionary = st.mv.current()
	var g: Vector2i = Furnish._grid(st.mv)
	var n := maxi(1, ceili(from.distance_to(to) / 0.3))
	var grown := Things.grows(kinds[0])
	var big := kinds.filter(func(k): return Things.size_of(k).x >= _widest())
	for i in range(1, n + 1):
		var p := from.lerp(to, float(i) / n)
		if much == "none":
			for x in _there.filter(func(o): return goes(o) and (Things.covers(o, p) or Things.at_of(o).distance_to(p) <= reach())):
				_change()
				_list.erase(x)
				_there.erase(x)
				_gone[str(x.get("id", ""))] = true
			continue
		if not grown:
			_paint_next(p, g)
			continue
		for turn in 3:
			# The big ones first, the small ones between them.
			var x = Things.next(rec, _there, big if turn < 2 else kinds, p + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * reach(), much, _keep, g.x, g.y, _rng, Furnish.turns)
			if x != null:
				_add(x)
	st.mv._canvas.queue_redraw()

# Furniture, by turns: one kind waits until there's room for it, or the small ones would take every place first. One that finds
# none for a few squares gives its turn away.
func _paint_next(p: Vector2, g: Vector2i) -> void:
	if _next == "":
		_next = str(kinds[_rng.randi() % kinds.size()])
		_missed = 0
	var x = Things.next(st.mv.current(), _there, [_next], p, much, _keep, g.x, g.y, _rng, Furnish.turns)
	if x != null:
		_add(x)
	else:
		_missed += 1
	if x != null or _missed > 14:
		_next = ""

func _change() -> void:
	if painting:
		return
	painting = true
	st._push(["things"])
	if not (st.mv.current().get("things") is Array):
		st.mv.current()["things"] = []
	_list = st.mv.current().things

# The finger's up, or a second one came to move the map: what's painted stays (Undo takes it back).
func end() -> void:
	if not painting:
		return
	_again()
	painting = false
	st._saved()
	if _full():
		st._show_tip(_most())

# A tap: one there.
func dab(sq: Vector2) -> void:
	begin()
	var r := much
	var rec: Dictionary = st.mv.current()
	if r == "none":
		paint(sq, sq)
	else:
		var g: Vector2i = Furnish._grid(st.mv)
		var l := kinds.duplicate()
		l.shuffle()
		for k in l:  # (the bush where the tree has no room)
			var x = Things.next(rec, _there, [k], sq, r, _keep, g.x, g.y, _rng, Furnish.turns)
			if x != null:
				_add(x)
				break
	if painting:
		end()
	else:
		st._show_tip(_none("there") if r == "none" else (_most() if _full() else "No room there: too near another, a token, a wall or the edge."))

# The tokens' squares on the map: nothing is put on them. Not of one the DM hid: a clearing in a thick wood would tell the
# players where it stands (the review, 2026-12-27).
func taken() -> Array:
	var out := []
	var toks: Array = st.mv._tokens()
	var bench: Dictionary = st.mv._bench()
	for i in toks.size():
		if toks[i] is Dictionary and not bench.has(i) and toks[i].get("hide", false) != true:
			out.append(Rect2(int(toks[i].get("c", 0)), int(toks[i].get("r", 0)), st.mv._span(toks[i]), st.mv._span(toks[i])))
	return out

# Clear found none to take away.
func _none(where: String) -> String:
	return "No furniture %s." % where if every else "No %s %s. Clear takes only what's ticked; Everything takes the rest too." % [" or ".join(kinds.map(many_of)), where]

func _full() -> bool:
	return Things.of(st.mv.current()).size() >= Things.MOST

func _most() -> String:
	return "That's %d pieces of furniture on this map: the most." % Things.MOST

# ---------- Fill an area ----------

# An area drawn (ui/dm_strip.gd _area_done).
func area(pts: PackedVector2Array) -> void:
	close_card()
	var rec: Dictionary = st.mv.current()
	if much == "none":
		var gone := Things.good(rec).filter(func(x): return goes(x) and Geometry2D.is_point_in_polygon(Things.at_of(x), pts))
		if gone.is_empty():
			st._show_tip(_none("in there"))
			return
		st._push(["things"])
		for x in gone:
			rec.things.erase(x)
		st._saved()
		st._show_tip("%d piece%s taken away. Undo brings them back." % [gone.size(), "" if gone.size() == 1 else "s"])
		return
	var l := _filled(pts)
	if l.is_empty():
		st._show_tip(_most() if _full() else "No room in there for %s." % _names())
		return
	st._push(["things"])
	last = {"pts": pts, "ids": [], "undo": st._undo.back()}
	_put(l)

func _filled(pts: PackedVector2Array) -> Array:
	var g: Vector2i = Furnish._grid(st.mv)
	return Things.fill(st.mv.current(), kinds, pts, much, taken(), g.x, g.y, _rng, Furnish.turns)

func _put(l: Array) -> void:
	var rec: Dictionary = st.mv.current()
	if not (rec.get("things") is Array):
		rec["things"] = []
	rec.things.append_array(l)
	last["ids"] = l.map(func(x): return x.id)
	st._saved()
	_card_show()
	if _full():
		st._show_tip(_most())

# The same area again: step -1 thinner, 1 thicker, 0 as thick. The Undo stays the one from before the first.
func again(step: int) -> void:
	if not mine():
		close_card()
		return
	var at := ["thin", "some", "thick"].find(much) + step
	if at < 0 or at > 2:
		return
	much = ["thin", "some", "thick"][at]
	var rec: Dictionary = st.mv.current()
	rec["things"] = Things.of(rec).filter(func(x): return not (x is Dictionary and last.ids.has(x.get("id", ""))))
	_put(_filled(last.pts))
	if step != 0 and not _in_bar():
		st._fog_bar_show()  # Thin, Some or Thick there too

# Whether the last fill is still the last thing done here.
func mine() -> bool:
	return not last.is_empty() and st.tool == "things" and st._undo.size() and is_same(st._undo.back(), last.undo)

# While something new is drawn the card is in its way: faint. It goes once that's drawn (area); two fingers that only move the map
# leave it.
func dim(on: bool) -> void:
	if is_instance_valid(_card):
		_card.modulate.a = 0.25 if on else 1.0

func close_card() -> void:
	var had := not last.is_empty()
	last = {}
	if is_instance_valid(_card):
		_card.name = "FillCardClosing"
		_card.queue_free()
	_card = null
	if had and _in_bar():
		st._fog_bar_show()

# A phone: no room for the card over the map, so it's in the tool's bar, in place of its rows.
func _in_bar() -> bool:
	return minf(st.mv.size.x, st.mv.size.y) < 520 * K.S

# Its title's pieces and its row of chips.
func _card_parts() -> Array:
	var t: Dictionary = st.mv.t
	var n: int = last.ids.size()
	var wood := kinds.has("tree") or kinds.has("fir")
	var one := str(Things.ALL[kinds[0]].name).to_lower()
	var title := [K.center_v(K.L("A wood of %d" % n if wood else ("%d %s" % [n, _names() if n != 1 else one]), t.fh, 16, t.text))]
	if wood:
		title.append(K.center_v(K.L(_names(), t.fb, 12, t.text2)))
	var shut := K.P({"fill": Color(0, 0, 0, 0)}, K.icon("close", t.text2, 13), [8, 6, 4, 6])
	shut.name = "FillClose"
	shut.tooltip_text = "Keep it as it is"
	K.on_tap(shut, close_card)
	title.append_array([K.expand(K.gap(1)), shut])
	var fs := 13 if _in_bar() else 14
	var row := K.HB(4 if _in_bar() else 6)
	for c in [["Again", 0], ["Thinner", -1], ["Thicker", 1]]:
		var off: bool = (c[1] == -1 and much == "thin") or (c[1] == 1 and much == "thick")
		var chip: Control = st.mv._chip(K.L(c[0], t.fb, fs, Color(t.text2, 0.5) if off else t.text), again.bind(c[1]) if not off else func(): pass)
		chip.name = "Fill_" + str(c[0])
		row.add_child(chip)
	var back: Control = st.mv._chip(K.L("Undo", t.fb, fs, t.text), st.undo)
	back.name = "Fill_Undo"
	row.add_child(back)
	return [title, row]

func _card_show() -> void:
	if is_instance_valid(_card):
		_card.name = "FillCardClosing"
		_card.queue_free()
	_card = null
	st._hide_tip()  # the card says it, and there's little room for both
	if _in_bar():
		st._fog_bar_show()
		return
	var parts := _card_parts()
	var look: Dictionary = (st.mv.t.sheet as Dictionary).duplicate()
	look["radius"] = 12
	_card = K.P(look, K.VB(7, [K.HB(8, parts[0]), parts[1]]), [12, 8, 12, 10])
	_card.name = "FillCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	place()

# Under the area, over it, or beside it: on the screen, clear of the tool's bar and what's docked beside the map.
func place() -> void:
	if last.is_empty():
		return
	if not mine():
		close_card()
		return
	if not is_instance_valid(_card):
		return
	_card.visible = not st.mv.is_3d()  # (the area is on the flat map: the card is back with it)
	var box := Rect2(st.mv._sq_px(last.pts[0]), Vector2.ZERO)
	for p in last.pts:
		box = box.expand(st.mv._sq_px(p))
	var sz := _card.get_combined_minimum_size()
	_card.size = sz
	var gap := 8 * K.S
	var low: float = st.mv.size.y - gap
	if is_instance_valid(st._fog_bar):
		low = st._fog_bar.position.y - gap
	var top := TOP * K.S
	var span: Vector2 = st.mv.free_span(Vector2(top, low)) + Vector2(6, -6) * K.S
	if is_instance_valid(st._strip):
		var s: Rect2 = st._strip.get_rect()
		if s.get_center().x > st.mv.size.x / 2.0:
			span.y = minf(span.y, s.position.x - gap)
		else:
			span.x = maxf(span.x, s.end.x + gap)
	var at := Vector2(box.get_center().x - sz.x / 2.0, box.end.y + gap)
	if at.y + sz.y > low:
		at.y = box.position.y - gap - sz.y
		if at.y < top:
			at.y = box.get_center().y - sz.y / 2.0
			at.x = box.end.x + gap
			if at.x + sz.x > span.y and box.position.x - gap - sz.x >= span.x:
				at.x = box.position.x - gap - sz.x
	_card.position = Vector2(clampf(at.x, span.x, maxf(span.x, span.y - sz.x)), clampf(at.y, top, maxf(top, low - sz.y)))
