# Placing an area spell on the map (the user's pick, 2026-12-07: A in
# mockups/shots/app/area-spell-options.png): tap where it lands, drag it to move it; who's inside
# lights up (monsters red, allies blue); the bar says the damage, the save and who's in it, with
# Sculpt Spells for an Evocation wizard (tap anyone you see in it to keep them safe); Cancel or Cast here.
# Spheres land where you tap; cones and lines point from the caster toward the finger; a cube
# from the caster (Thunderwave) sits beside them on that side, one from afar where you tap.
# The map (ui/map_view.gd) hands its taps and drags here while this is up (area_place).
extends Control

signal done(r: Dictionary)

const K := preload("res://ui/kit.gd")
const Area := preload("res://core/area.gd")
const MP := preload("res://core/map_photo.gd")
const Walls := preload("res://core/walls.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")

var mv  # the map (ui/map_view.gd)
var t: Dictionary
var spec: Dictionary  # core/area.gd of_spell, and title (the bar's first line)
const WALL_WORDS := "A wall is in the way: it starts on your side of it."
var origin := Vector2(-1, -1)  # a sphere's middle, in squares, on a grid corner
var aim := Vector2(-1, -1)  # where the finger points, in squares (a cone, a line, a cube)
var safe := {}  # token id → true: kept safe (Sculpt Spells), or left out (pick); who counts now is _spared
var pick := false  # "each creature of your choice" (2024 Sleep: spec.pick): allies start left out, a tap lets one in
var most := 0  # of them at most (Slow: spec.most, "up to six creatures of your choice"); 0: no limit
var _met := {}  # pick: the allies left out once already
var sculpt := 0  # how many may be kept safe (0: not an evoker, or not an evocation)
var _bar: Control
var _short := false  # a phone on its side
var _hid: Array = []  # the turn strip and round counter, out of the way while placing
var _grab := false
var _moved := false
var _press := Vector2.ZERO
var _at_press := []  # origin and aim as they were then

# Puts the placing on the table's map on screen; {} back when it's cancelled ({cancel: true}),
# {skip: true} when there's no map to place it on (the spell goes to the target, as before).
static func ask(tree: SceneTree, theme: Dictionary, spec_: Dictionary, sculpt_max: int) -> Dictionary:
	var map = load("res://ui/target_pick.gd").map_on(tree)
	if map == null or not (str(spec_.get("shape", "")) in ["sphere", "cone", "cube", "line"]):
		return {"skip": true}
	var p = load("res://ui/area_place.gd").new()
	p.mv = map
	p.t = theme
	p.spec = spec_
	p.pick = spec_.get("pick", false) == true
	p.most = int(spec_.get("most", 0)) if p.pick else 0
	p.sculpt = 99 if p.pick else sculpt_max
	map.add_child(p)
	p._start()
	var r: Dictionary = await p.done
	return r

func _start() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.area_place = self
	# It starts on the player's target when there is one, else in the middle of the screen.
	var net = load("res://core/table_net.gd").at(get_tree())
	var tg: Dictionary = net.my_target() if net != null else {}
	if not tg.is_empty() and tg.has("c"):
		origin = Vector2(int(tg.c) + 1, int(tg.r) + 1)
		aim = Vector2(float(tg.c) + 0.5, float(tg.r) + 0.5)
	else:
		if mv.has_method("is_3d") and mv.is_3d():
			var sq3: Vector2 = mv.screen_to_sq(mv.size / 2.0)
			origin = Vector2(roundf(sq3.x), roundf(sq3.y))
			aim = sq3
		else:
			origin = _corner(mv.size / 2.0)
			aim = _sq(mv.size / 2.0)
	# On a short screen (a phone on its side) the turn strip and the round counter step aside
	# while it's placed: little map was left between them and the bar. They come back after.
	_short = mv.size.y < 560 * K.S
	make_way(get_tree(), _hid, _short)
	_build_bar()
	mv._canvas.queue_redraw()
	if mv.has_method("mark_3d_dirty"):
		mv.mark_3d_dirty()

# ---------- the grid ----------

func _sq_px() -> float:
	return mv._grid()[1].x * mv._scale

func _to_screen(sq: Vector2) -> Vector2:
	var g: Array = mv._grid()
	return mv._off + (g[0] + sq * g[1]) * mv._scale

func _corner(screen: Vector2) -> Vector2:
	var g: Array = mv._grid()
	var p: Vector2 = ((screen - mv._off) / mv._scale - g[0]) / g[1]
	return Vector2(roundf(p.x), roundf(p.y))

func _sq(screen: Vector2) -> Vector2:
	var g: Array = mv._grid()
	return ((screen - mv._off) / mv._scale - g[0]) / g[1]

func _shape() -> String:
	return str(spec.get("shape", "sphere"))

# Aimed from the caster (a cone, a line, or Thunderwave's cube "originating from you"): any drag
# turns it; the caster isn't in it.
func _from_self() -> bool:
	return _shape() in ["cone", "line"] or spec.get("from_self", false) == true

func _caster_index() -> int:
	var me := _caster()
	return mv._tokens().find(me) if not me.is_empty() else -1

func _caster_mid() -> Vector2:
	var me := _caster()
	if me.is_empty():
		return origin
	return Vector2(float(me.c), float(me.r)) + Vector2.ONE * mv._span(me) * 0.5

# The area now, in squares (core/area.gd covers).
func _area(known := Callable()) -> Dictionary:
	var me := _caster()
	match _shape():
		"cone", "line":
			var mid := _caster_mid()
			var d := aim - mid
			var dir := d.normalized() if d.length() > 0.01 else Vector2(1, 0)
			var half: float = mv._span(me) * 0.5 if not me.is_empty() else 0.0
			return {"shape": _shape(), "size": int(spec.size), "width": int(spec.get("width", 5)), "at": mid + dir * half, "dir": dir}
		"cube":
			var n := maxi(1, int(round(float(spec.size) / _feet())))
			var want := aim - Vector2(n, n) / 2.0
			if spec.get("from_self", false) and not me.is_empty():
				return {"shape": "cube", "size": int(spec.size), "box": Area.cube_beside(Vector2i(int(me.c), int(me.r)), mv._span(me), n, want)}
			return _placed({"shape": "cube", "size": int(spec.size), "box": Rect2(Vector2(roundf(want.x), roundf(want.y)), Vector2(n, n))}, known)
	if spec.get("from_self", false) and not me.is_empty():
		return {"shape": "sphere", "size": int(spec.size), "at": _caster_mid()}
	return _placed({"shape": "sphere", "size": int(spec.size), "at": origin}, known)

# Not past a wall (core/area.gd placed).
func _placed(a: Dictionary, known: Callable) -> Dictionary:
	var me := _caster()
	return a if me.is_empty() else Area.placed(a, Walls.sight_walls(mv.current(), "burst"), Rect2i(int(me.c), int(me.r), mv._span(me), mv._span(me)), known)

# The same, stopped by the map's walls (core/area.gd walled): who's in it, and what's coloured.
func _walled(known := Callable()) -> Dictionary:
	return Area.walled(_area(known), Walls.sight_walls(mv.current(), "burst"), _feet(), null if _caster().is_empty() else _caster_mid(), _from_self(), spec.get("round", false) == true, known)

# As it's drawn: only the walls this player sees cut it, so it doesn't give away a hidden room (_inside has them all).
func _shown() -> Dictionary:
	return _walled(MapShade.seen_part.bind(mv._shade if is_instance_valid(mv._shade) else null))

func _feet() -> int:
	return MP.feet(mv.current())

func _radius_px() -> float:
	return float(spec.size) / _feet() * _sq_px()

# Who's in it: [index in the map's tokens, token, is a monster].
func _inside() -> Array:
	var toks: Array = mv._tokens()
	var out := []
	var bench: Dictionary = mv._bench()  # not at the table
	var net = load("res://core/table_net.gd").at(get_tree())
	for i in Area.in_area(toks, _walled(), _feet(), func(tk): return mv._span(tk), _caster_index() if _from_self() else -1):
		var tk: Dictionary = toks[i]
		if Area.nobody(net, tk) or bench.has(i):
			continue
		out.append([i, tk, mv._is_monster(tk) or (str(tk.get("owner", "")) == "" and not tk.get("me", false))])
	return out

# The ones this player sees: named and marked. The others are in it all the same.
func _inside_seen() -> Array:
	return _inside().filter(func(x): return not mv._fog_hides(x[0]))

# Of those in it (_inside), who's kept safe or left out: {token id: true}. One no longer in it doesn't count (its place
# came back; Duet's list, 2026-12-30, #7), and of more than the spell takes the first are in it. One this player
# doesn't see can't be a creature "of your choice" there.
func _spared(inside: Array) -> Dictionary:
	var out := {}
	var n := 0
	for x in inside:
		var id := str(x[1].get("id", ""))
		var unseen: bool = x[2] and mv._fog_hides(x[0])
		if safe.has(id):
			out[id] = true
		elif most > 0:
			n += int(not unseen)
			if unseen or n > most:
				out[id] = true
	return out

# A tap on one's name in the bar: kept safe or not, in it or left out.
func _spare_tap(id: String) -> void:
	var inside := _inside()
	var now := _spared(inside)
	if pick:
		safe.merge(now)  # as it's shown: only this one changes
	else:
		safe = now.duplicate()
	if not safe.has(id):
		if pick or safe.size() < sculpt:
			safe[id] = true
	elif most <= 0 or inside.size() - now.size() < most:
		safe.erase(id)
	_build_bar()
	mv._canvas.queue_redraw()
	if mv.has_method("mark_3d_dirty"):
		mv.mark_3d_dirty()

# spec.caster: the creature the DM casts it for (its token's id), or "-": nobody (the DM's own hand).
func _caster() -> Dictionary:
	if spec.has("caster"):
		for tk in mv._tokens():
			if tk is Dictionary and str(tk.get("id", "")) == str(spec.caster):
				return tk
		return {}
	var net = load("res://core/table_net.gd").at(get_tree())
	for tk in mv._tokens():
		if tk is Dictionary and (tk.get("me", false) or (net != null and str(tk.get("owner", "")) == net.my_id() and net.my_id() != "")):
			return tk
	return {}

# Where the bead starts: the middle of the caster's token, in squares (null: no token).
func _from():
	var me := _caster()
	return null if me.is_empty() else Vector2(float(me.c) + 0.5, float(me.r) + 0.5)

func _away_ft() -> int:
	var me := _caster()
	return -1 if me.is_empty() else Area.feet_from(me, _area(), _feet(), mv._span(me))

# ---------- on the map (ui/map_view.gd calls these) ----------

func draw_on(c: Control) -> void:
	var me := _caster()
	if not me.is_empty() and int(spec.get("range", 0)) > 0 and not _from_self():
		var mid := _to_screen(Vector2(float(me.c) + 0.5, float(me.r) + 0.5))
		var rr := float(spec.range) / _feet() * _sq_px()
		c.draw_arc(mid, rr, 0, TAU, 96, Color(0.5, 0.7, 1.0, 0.55), 2.0 * K.S, true)
	if spec.has("cloud"):  # 2024's Call Lightning: what its cloud covers
		c.draw_arc(_to_screen(Area.cloud_at(spec)), float(Area.CLOUD_FT) / _feet() * _sq_px(), 0, TAU, 96, Area.CLOUD_RING, 2.5 * K.S, true)
	var a := _shown()
	var far := _far()
	var edge := Color(0.6, 0.6, 0.6, 0.9) if far else Color(1.0, 0.6, 0.2, 0.95)
	var sqs = Area.squares(a, _feet())
	if sqs != null:
		draw_squares(c, sqs, _to_screen, edge)
		if a.has("at"):
			c.draw_circle(_to_screen(a.at), 5 * K.S, Color(1.0, 0.8, 0.5))
	elif a.shape == "sphere":
		var at := _to_screen(a.at)
		c.draw_circle(at, _radius_px(), Color(edge, 0.2))
		c.draw_arc(at, _radius_px(), 0, TAU, 96, edge, 3.0 * K.S, true)
		c.draw_circle(at, 5 * K.S, Color(1.0, 0.8, 0.5))
	else:
		var pts := PackedVector2Array()
		for q in Area.outline(a, _feet()):
			pts.append(_to_screen(q))
		c.draw_colored_polygon(pts, Color(edge, 0.2))
		pts.append(pts[0])
		c.draw_polyline(pts, edge, 3.0 * K.S, true)
	var bench: Dictionary = mv._bench()
	var spared := _spared(_inside())
	for x in _inside_seen():
		var tk: Dictionary = x[1]
		var col := Color(0.55, 0.75, 1.0, 0.6) if spared.has(str(tk.get("id", ""))) else (Color("eb5046") if x[2] else Color(0.45, 0.75, 1.0))
		var p: Vector2 = mv._token_pos(x[0], tk, bench)
		var r: float = mv._token_r(tk, _sq_px()) + 4 * K.S
		c.draw_arc(p, r, 0, TAU, 48, col, 4.0 * K.S, true)

# An area that walls cut: the squares it gets to (here and on ui/map_still.gd). to: squares to screen.
static func draw_squares(c: CanvasItem, sqs: Array, to: Callable, edge: Color) -> void:
	for q in sqs:
		var p: Vector2 = to.call(Vector2(q))
		c.draw_rect(Rect2(p, to.call(Vector2(q) + Vector2.ONE) - p), Color(edge, 0.2))
	var ln := Area.edges(sqs)
	for i in range(0, ln.size(), 2):
		c.draw_line(to.call(ln[i]), to.call(ln[i + 1]), edge, 3.0 * K.S, true)

func _far() -> bool:
	return int(spec.get("range", 0)) > 0 and not _from_self() and _away_ft() > int(spec.range)

func press(p: Vector2) -> void:
	_press = p
	_moved = false
	_at_press = [origin, aim]
	if _from_self():
		_grab = true  # any drag turns it
	elif _shape() == "cube":
		var b: Rect2 = _area().box
		_grab = Rect2(_to_screen(b.position), _to_screen(b.end) - _to_screen(b.position)).grow(12 * K.S).has_point(p)
	else:
		_grab = p.distance_to(_to_screen(origin)) <= _radius_px() + 12 * K.S

func _point(p: Vector2) -> bool:
	var before := [origin, aim]
	if _shape() == "sphere" and not _from_self():
		origin = _corner(p)
	else:
		aim = _sq(p)
	return before != [origin, aim]

# A second finger: the map moves and zooms, the area stays as it was aimed before the first (as ui/enc_place.gd; a cone
# turned to where the last finger was lifted, until 2026-12-26).
func two_fingers() -> void:
	_moved = true
	_grab = false
	if _at_press.size() and [origin, aim] != _at_press:
		origin = _at_press[0]
		aim = _at_press[1]
		_build_bar()

# True when it took the drag (moving the area); false lets the map pan.
func drag(p: Vector2) -> bool:
	if not _moved and p.distance_to(_press) < 10 * K.S:
		return true
	_moved = true
	if not _grab:
		return false
	if _point(p):
		_build_bar()
	mv._canvas.queue_redraw()
	if mv.has_method("mark_3d_dirty"):
		mv.mark_3d_dirty()
	return true

func release(p: Vector2) -> void:
	if not _moved:
		_point(p)  # a tap: it lands (or points) there
		_build_bar()
	mv._canvas.queue_redraw()
	if mv.has_method("mark_3d_dirty"):
		mv.mark_3d_dirty()

# ---------- the bar ----------

func _build_bar() -> void:
	if is_instance_valid(_bar):
		_bar.queue_free()
	var inside := _inside()
	var mons := inside.filter(func(x): return x[2])
	var allies := inside.filter(func(x): return not x[2])
	# The spell's name, then its damage and save smaller (a long title took two lines, three on a
	# phone: last night's downside).
	var title := str(spec.get("title", ""))
	var cut := title.find(" · ")
	var v := K.VB(2, [K.L(title if cut < 0 else title.substr(0, cut), t.fh, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	if cut >= 0:
		v.add_child(K.L(title.substr(cut + 3), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var seen := mons.filter(func(x): return not mv._fog_hides(x[0]))
	if seen.is_empty() or sculpt <= 0:
		v.add_child(K.L(("In it: " + ", ".join(seen.map(func(x): return str(x[1].get("name", "?"))))) if seen.size() else "Tap where it lands; drag it to move it.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if pick:
		for x in allies:
			if not _met.has(str(x[1].get("id", ""))):
				_met[str(x[1].get("id", ""))] = true
				safe[str(x[1].get("id", ""))] = true
	var spared := _spared(inside)
	# The other creatures too, all alike: one may be a friend the DM runs, and a player's phone never learns who is.
	var chips := allies + (seen if sculpt > 0 else [])
	if chips.size():
		var row := K.flow()
		row.add_child(K.center_v(K.L(("In it, %d of %d (tap to change):" % [inside.size() - spared.size(), most] if most > 0 else "In it (tap to change):") if pick else "Allies in it:" if sculpt <= 0 else "%s (%d of %d):" % [str(spec.get("spare_by", "Sculpt Spells")), spared.size(), sculpt], t.fb, 13, t.accent)))
		for x in chips:
			var tk: Dictionary = x[1]
			var id := str(tk.get("id", ""))
			var kept := spared.has(id)
			var col: Color = t.text2 if x[2] else Color(0.45, 0.75, 1.0)
			var label := "%s: %s" % [str(tk.get("name", "?")), (str(spec.get("kept", "left out")) if pick else "kept safe") if kept else ("in it" if pick else "takes it")]
			var ch := K.P({"fill": Color(col, 0.18 if kept else 0.06), "radius": 10, "border": col, "bw": 1.5},
				K.L(label, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_CENTER), [10, 3, 10, 3])
			if sculpt > 0 and (pick or not tk.get("me", false)):
				ch.mouse_filter = Control.MOUSE_FILTER_STOP
				K.on_tap(ch, _spare_tap.bind(id))
				ch.mouse_filter = Control.MOUSE_FILTER_STOP
			row.add_child(ch)
		v.add_child(row)
	var far := _far()
	if far:
		v.add_child(K.L("Out of range: %d ft away (%d ft)" % [_away_ft(), int(spec.range)], t.fb, 13, t.danger))
	elif _shown().get("short", false):
		v.add_child(K.L(WALL_WORDS, t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var cloudy := "" if far else Area.cloud_words(spec, _shown(), _feet())  # said only: Cast still works
	if cloudy != "":
		v.add_child(K.L(cloudy, t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var cancel := _btn("Cancel", false, func(): _finish({"cancel": true}))
	var cast := _btn("Cast here", not far, func():
		if far:
			return
		_finish({"origin": _area().get("at", origin), "monsters": mons.map(func(x): return x[1]), "allies": allies.map(func(x): return x[1]),
			"safe": spared, "feet": int(spec.size), "shape": str(spec.shape), "area": _area(),
			"mid": Area.middle(_area(), _feet()), "from": null if _from_self() else _from()}))
	var btns := K.HB(8, [cancel, cast])
	var inner := K.HB(12, [K.expand(v), K.center_v(btns)])
	_bar = K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 14, "border": t.accent, "bw": 2.0, "shadow": true}, inner, [14, 10, 14, 10])
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bar)
	_place_bar()

# Placed again when what it sits beside changes: the window, a floating card, the rail or the column
# (Prep to Play, a fight's column: batch 7).
var _beside_was := []

func _process(_d: float) -> void:
	if not is_instance_valid(_bar) or not is_instance_valid(mv):
		return
	if (mv.size.y < 560 * K.S) != _short:  # turned meanwhile, or the window
		_short = not _short
		make_way(get_tree(), _hid, _short)
	var now := [mv.size, mv.avoid, mv.free_span()]
	if now != _beside_was:
		_beside_was = now
		_place_bar()

# At the top of the map, under its chips and the round counter (the turn strip is at the bottom),
# beside a floating sheet rather than under it.
func _place_bar() -> void:
	if not is_instance_valid(_bar):
		return
	# Beside a floating sheet, the DM's rail and column (map_view.free_span).
	var span: Vector2 = mv.free_span()
	var left := span.x
	var right := span.y
	var w := minf(right - left - 24 * K.S, 640 * K.S)
	_bar.custom_minimum_size.x = w
	_bar.reset_size()  # its wrapped lines measured at this width, not taller
	_bar.call_deferred("reset_size")
	var y := 56 * K.S
	var gp: Vector2 = mv.global_position
	var below: float = load("res://ui/turn_ui.gd").top_clear(get_tree(), Rect2(gp + Vector2(left, y), Vector2(w, 300 * K.S)))
	if below > -INF:
		y = maxf(y, below - gp.y + 10 * K.S)
	_bar.position = Vector2(left + (right - left - w) / 2.0, y)

func _btn(text: String, main: bool, fn: Callable) -> Control:
	var b := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 10, "border": t.accent if main else t.text2, "bw": 1.5},
		K.L(text, t.fb, 15, t.bg.fill2 if main else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

var _over := false

# On a short screen the turn strip and the round counter make way for the bar (ui/enc_place.gd's too); on any other, and
# when it closes, they're back. hid: the bar's own list of what it put away.
static func make_way(tree: SceneTree, hid: Array, short: bool) -> void:
	for tu in hid:
		if is_instance_valid(tu):
			tu.visible = true
	hid.clear()
	if short:
		for tu in tree.get_nodes_in_group("cc_turn_ui"):
			if tu.visible:
				tu.visible = false
				hid.append(tu)

# Gone without an answer (the map closed, the character changed): the cast waits no longer.
func _exit_tree() -> void:
	make_way(get_tree(), _hid, false)
	if not _over:
		_over = true
		if is_instance_valid(mv) and mv.area_place == self:
			mv.area_place = null
		done.emit({"cancel": true})

func _finish(r: Dictionary) -> void:
	if _over:
		return
	_over = true
	make_way(get_tree(), _hid, false)
	if is_instance_valid(mv):
		mv.area_place = null
		mv._canvas.queue_redraw()
		if mv.has_method("mark_3d_dirty"):
			mv.mark_3d_dirty()
	done.emit(r)
	queue_free()
