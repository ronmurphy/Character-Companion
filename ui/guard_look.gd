# Which way everyone looks (core/look.gd has the rule; the user's pick, 2026-12-28:
# mockups/shots/app/vision-cone-options.jpg, 120° wide). On the DM's map: a red cone to the walls and a gold arrow for
# each guard, and an arrow in their own colour for each player. On a player's: their own arrow, to drag or tap; what
# they see is ui/fx/map_shade.gd's (my_way).
# On a dark map the cone is only what it sees there: as far as its darkvision, and what a light shows.
# Drag the arrow to turn one (a tap: an eighth of the way round); walking turns it too. When one could see a player, a
# card asks the DM: Ask for Stealth, Spotted or Let it go. The players see none of that, and nothing happens by itself.
# One for each map view (ui/map_view.gd guards); the 3D map draws and presses through it too (ui/map_view_3d.gd).
extends RefCounted

const K := preload("res://ui/kit.gd")
const Look := preload("res://core/look.gd")
const Walls := preload("res://core/walls.gd")
const Hide := preload("res://core/hide.gd")
const TableNet := preload("res://core/table_net.gd")
const MonsterNames := preload("res://core/monster_names.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")

const RED := Color(0.93, 0.38, 0.27)
const EIGHTH := 45

var mv
var _polys := {}  # a guard's id → [what its cone was worked out for, the cone]
var _rounds := {}  # a guard's id → [where it stands and the walls, its eye, all it could see turning round]
var _shown := {}  # a guard's id → [what it was worked out for, what of its cone it sees (Look.seen)]
var _lit := []  # a dark map's lights as shapes, none over another (Look.apart), and what they were worked out for
var _lit_key := []
var _put_down := []  # …of them, the ones that stay put, so a torch carried by works out only its own again
var _put_down_key := []
var _drawn := []  # what draw_cones drew, for the arrows over the tokens
var _walls := []  # the walls that stop a look, and their hash: once a draw
var _walls_key := 0
var _turn := {}  # the one being turned: {id, deg, was}
var _told := {}  # "guard|player" → true: asked about already, until that player is out of its sight again
var _seen_key := []
var _quiet := true  # the first look (a map opened, a fight over) asks nothing: they're standing there already
var _map := ""
static var _hinted := false  # a player was told how to turn, once each time the app is opened
var _ask := {"g": [], "p": []}  # the ids on the card
var _card: Control
var _put := Vector2.INF  # where place() last put the card: anywhere else, the DM dragged it there
var _kept := false

func _init(map_view) -> void:
	mv = map_view

func _net():
	return TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null

# Does the DM have the cones on this screen now (not while a DM tool draws on the map).
func live() -> bool:
	return mv._dm_here() and not mv._drawing() and Look.on(_net())

func _is_guard(i: int, tk, rec: Dictionary, bench: Dictionary) -> bool:
	return Look.guard(rec, tk) and str(tk.get("id", "")) != "" and not bench.has(i) and mv._body(i) == ""

# Does this one look one way (a 3D figure turns that way on every screen).
func faces(tk: Dictionary) -> bool:
	return Look.on(_net()) and ((Look.guard(mv.current(), tk) and not Look.all_round(tk)) or (_players(tk) and mv._table_map(mv.current())))

static func _players(tk) -> bool:
	return tk is Dictionary and tk.has("c") and not tk.has("of") and (tk.get("me", false) or str(tk.get("owner", "")) != "")

# The way this screen's player looks, as they turn (-1: all round, and always for the DM).
func my_way() -> int:
	var i: int = -1 if mv._dm_here() else mv._my_token()
	if i < 0 or Look.mine(mv.current(), mv._tokens()[i]) < 0:
		return -1
	return deg(mv._tokens()[i])

# Every arrow to draw, as all()'s with {col}: the guards' (list: all()), and the players' on the DM's map; a player has
# only their own.
func arrows(list: Array) -> Array:
	var out := list.filter(func(g): return g.deg >= 0).map(func(g): return g.merged({"col": mv.t.accent}))
	var toks: Array = mv._tokens()
	if my_way() >= 0:
		out.append(_arrow_of(mv._my_token()))
	elif live() and mv._table_map(mv.current()):
		var bench: Dictionary = mv._bench()
		for i in toks.size():
			if _players(toks[i]) and not bench.has(i):
				out.append(_arrow_of(i))
	return out

func _arrow_of(i: int) -> Dictionary:
	var tk: Dictionary = mv._tokens()[i]
	return {"i": i, "at": Look.mid(tk), "deg": deg(tk), "n": mv._span(tk), "col": mv.aim_color(tk)}

# …and those a press takes hold of: the DM turns the guards, a player only themself.
func held() -> Array:
	return arrows(all()).filter(func(g): return not live() or not _players(mv._tokens()[g.i]))

# The way this one looks, on this screen: as it's being turned, or walking (to: the square it's dragged over).
func deg(tk: Dictionary, to = null) -> int:
	if str(_turn.get("id", "-")) == str(tk.get("id", "")):
		return int(_turn.deg)
	if to is Vector2:
		return Look.walked(mv.current(), Look.mid(tk), to, mv._span(tk), Look.facing(tk))
	return Look.facing(tk)

# Every guard: [{i, at: its middle, deg (-1: it sees all round), n: its size, poly: its cone, seen: what it sees of it}], in squares. drag, drag_to: the token under the finger.
func all(drag := -1, drag_to := Vector2i.ZERO) -> Array:
	if not live():
		return []
	var rec: Dictionary = mv.current()
	var toks: Array = mv._tokens()
	var bench: Dictionary = mv._bench()
	var h := hash([Walls.of(rec).hash(), Walls.door_tex(rec), Walls.spell_on(rec).get("look", [])])
	if h != _walls_key:
		_walls_key = h
		_walls = Walls.sight_walls(rec)
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var far := Vector2(maxi(int(g.get("across", 0)), 12), maxi(int(g.get("down", 0)), 12)).length()
	var out := []
	var here := {}
	var feet := maxf(1.0, float(Look.MP.feet(rec)))
	var dark := Walls.place(rec) == "dark"
	var lights: Array = MapShade.light_list(rec, toks, feet, true) if dark else []
	if _lit_key != [h, lights.hash()]:
		_lit_key = [h, lights.hash()]
		var wk := _walls.hash()
		var shape := func(l): return Walls._poly_kept(_walls, wk, Walls.eye(_walls, l.at) if l.get("held", false) else l.at, float(l.dim))
		var stay := lights.filter(func(l): return not l.get("held", false))
		if _put_down_key != [h, stay.hash()]:
			_put_down_key = [h, stay.hash()]
			_put_down = Look.apart(stay.map(shape))
		_lit = Look.apart(lights.filter(func(l): return l.get("held", false)).map(shape), _put_down)
	for i in toks.size():
		if not _is_guard(i, toks[i], rec, bench):
			continue
		var tk: Dictionary = toks[i]
		var id := str(tk.id)
		var n: int = mv._span(tk)
		var at: Vector2 = Vector2(drag_to) + Vector2(n, n) / 2.0 if i == drag else Look.mid(tk)
		var d := -1 if Look.all_round(tk) else deg(tk, at if i == drag else null)
		var key := [h, at, d, far]
		if not _polys.has(id) or _polys[id][0] != key:
			if not _rounds.has(id) or _rounds[id][0] != [h, at, far]:
				var eye := Walls.eye(_walls, at)
				_rounds[id] = [[h, at, far], eye, Walls.sight_poly(_walls, eye, far)]
			_polys[id] = [key, _rounds[id][2] if d < 0 else Look.cut(_rounds[id][1], _rounds[id][2], d, far)]
		var skey := [key, tk.hash(), dark, _lit_key]
		if not _shown.has(id) or _shown[id][0] != skey:
			_shown[id] = [skey, Look.seen(_polys[id][1], at, Look.Sight.of_block(Look.Monsters.of(tk)), feet, dark, _lit, _rounds[id][1] if d < 0 else null)]
		here[id] = true
		out.append({"i": i, "at": at, "deg": d, "n": n, "poly": _polys[id][1], "seen": _shown[id][1]})
	for id in _polys.keys():
		if not here.has(id):
			_polys.erase(id)
			_rounds.erase(id)
			_shown.erase(id)
	return out

# ---------- the flat map ----------

func _flat() -> Array:
	return all(mv._drag_token, mv._drag_to)

# How strong each cone's red is: paler the more there are, and the tapped guard's (or the one being turned) over the
# others', so with six of them you still see whose is whose.
func tints(list: Array) -> Array:
	var toks: Array = mv._tokens()
	var one := func(g: Dictionary) -> bool: return g.i == mv._sel or str(toks[g.i].id) == str(_turn.get("id", "-"))
	var any: bool = list.any(one)
	return list.map(func(g): return (0.28 if one.call(g) else 0.05) if any else 0.24 / sqrt(maxf(1.0, list.size())))

# The cones, under the tokens.
func draw_cones(c: CanvasItem) -> void:
	var list := _flat()
	_drawn = list
	var tint := tints(list)
	for k in list.size():
		var g: Dictionary = list[k]
		var px := func(ps: PackedVector2Array) -> PackedVector2Array:
			var on := PackedVector2Array()
			for p in ps:
				on.append(mv._sq_px(p))
			return on
		if g.seen.idx.size():
			var fill := PackedColorArray()
			fill.resize(g.seen.pts.size())
			fill.fill(Color(RED, tint[k]))
			RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), g.seen.idx, px.call(g.seen.pts), fill)
		for e in g.seen.edge:
			var line: PackedVector2Array = px.call(e)
			line.append(line[0])
			c.draw_polyline(line, Color(RED, 0.8 if tint[k] > 0.06 else 0.4), 1.5 * K.S, true)

func draw_arrows(c: CanvasItem) -> void:
	for g in arrows(_drawn):
		draw_arrow(c, g.col, _arrow_at(g), g.deg, _arrow_r())

static func draw_arrow(c: CanvasItem, col: Color, at: Vector2, way: float, r: float) -> void:
	var u := Look.dir(way)
	var s := u.orthogonal()
	var pts := PackedVector2Array([at + u * r, at - u * r * 0.65 + s * r * 0.85, at - u * r * 0.25, at - u * r * 0.65 - s * r * 0.85])
	var edge := pts.duplicate()
	edge.append(pts[0])
	c.draw_polyline(edge, Color(0, 0, 0, 0.75), 4.0 * K.S, true)
	c.draw_colored_polygon(pts, col)

func _arrow_r() -> float:
	return clampf(mv._grid()[1].x * mv._scale * 0.17, 7 * K.S, 14 * K.S)

func _arrow_at(g: Dictionary) -> Vector2:
	var tk: Dictionary = mv._tokens()[g.i]
	var r := maxf(mv._token_r(tk, mv._grid()[1].x * mv._scale), 9 * K.S)
	var u := Look.dir(g.deg)
	return mv._sq_px(g.at) + u * (r + _arrow_r() + 2 * K.S + (22 * K.S * smoothstep(0.45, 0.8, u.y) if mv._is_monster(tk) else 0.0))  # down the map: past its name

# A press on an arrow takes hold of it. A tap nearer a token's middle is for that token.
func press(p: Vector2) -> bool:
	var toks: Array = mv._tokens()
	var bench: Dictionary = mv._bench()
	return _grab(p, held().map(func(g): return [g, _arrow_at(g)]), range(toks.size()).filter(func(i): return not bench.has(i) and not mv._fog_hides(i)).map(func(i): return mv._token_pos(i, toks[i], bench)))

# spots: [[a guard of all(), its arrow on the screen]]; mids: every token's middle there.
func _grab(p: Vector2, spots: Array, mids: Array) -> bool:
	var best_d := _arrow_r() + 8 * K.S
	var best := {}
	for s in spots:
		var d := p.distance_to(s[1])
		if d <= best_d and not mids.any(func(m): return p.distance_to(m) < d):
			best_d = d
			best = s[0]
	if best.is_empty():
		return false
	var tk: Dictionary = mv._tokens()[best.i]
	_turn = {"id": str(tk.id), "deg": int(best.deg), "was": int(best.deg)}
	return true

func turning() -> bool:
	return not _turn.is_empty() and not _turn.has("eye")

# sq: where the finger is, in squares.
func drag(sq: Vector2) -> void:
	var tk: Dictionary = _token(str(_turn.get("id", "")))
	if tk.is_empty() or sq.distance_to(Look.mid(tk)) < 0.2:
		return
	_turn["deg"] = posmod(roundi(snappedf(rad_to_deg((sq - Look.mid(tk)).angle()), 5.0)), 360)
	_redraw()

func let_go(moved: bool) -> void:
	var tk: Dictionary = _token(str(_turn.get("id", "")))
	var to := int(_turn.get("deg", 0)) if moved else posmod(int(_turn.get("was", 0)) + EIGHTH, 360)
	_turn = {}
	if not tk.is_empty() and to != Look.facing(tk):
		if _players(tk):
			_net().face_me(to)
		else:
			tk["facing"] = to
			mv._changed()
	_redraw()

# First person (ui/map_view_3d.gd): a player looks the way the camera does. d: that way. What they see follows as it
# turns, 10° at a time; the table hears of it once it rests (looked). Whether there's anything to say.
func look_to(d: int) -> bool:
	if my_way() < 0:
		return false
	var tk: Dictionary = mv._tokens()[mv._my_token()]
	if _turn.is_empty() and Look.facing(tk) == d:
		return false
	if _turn.is_empty() or absf(angle_difference(deg_to_rad(d), deg_to_rad(int(_turn.deg)))) >= deg_to_rad(9.9):
		_turn = {"id": str(tk.get("id", "")), "deg": d, "was": Look.facing(tk), "eye": true}
		_redraw()
	return true

func looked(d: int) -> void:
	if not _turn.has("eye"):
		return
	var tk: Dictionary = _token(str(_turn.id))
	_turn = {}
	if not tk.is_empty() and d != Look.facing(tk) and _net() != null:
		_net().face_me(d)
	_redraw()

# A second finger came down: it zooms, and turns nobody.
func cancel() -> void:
	if turning():
		_turn = {}
		_redraw()

# This one was moved here from there (a middle, in squares): it looks the way it went. In a fight too, so it's
# right when that's over.
func walked(tk: Dictionary, from: Vector2) -> void:
	if Look.ruled(_net()) and (Look.guard(mv.current(), tk) or _players(tk)):
		tk["facing"] = Look.walked(mv.current(), from, Look.mid(tk), mv._span(tk), Look.facing(tk))

func _token(id: String) -> Dictionary:
	var i: int = mv._token_index(id) if id != "" else -1
	return mv._tokens()[i] if i >= 0 else {}

func _redraw() -> void:
	mv._canvas.queue_redraw()
	mv.mark_3d_dirty()

# ---------- who could see whom ----------

# Looked at as the map is drawn (flat or 3D), when something on it changed.
func watch(toks: Array) -> void:
	var map: String = mv._which
	if map != _map:
		_map = map
		_reset()
	if not _hinted and my_way() >= 0:
		_hinted = true
		mv.map_note("You see only what's in front of you here. " + ("Look round to see the rest." if mv.view_mode() == "fps" else "Drag your arrow, or tap it, to turn."), Callable(), 8.0)
	if not live():
		if not mv._drawing():
			_reset()  # a fight, the rule switched off
		return
	var rec: Dictionary = mv.current()
	var key := [toks.hash(), Walls.of(rec).hash(), Walls.place(rec), Walls.lights_of(rec).hash(), hash(rec.get("things"))]
	if key == _seen_key:
		return
	_seen_key = key
	var now := pairs()
	for k in _told.keys():
		if not now.any(func(x): return k == x[0] + "|" + x[1]):
			_told.erase(k)  # out of its sight: asked again the next time
	var fresh := now.filter(func(x): return not _told.has(x[0] + "|" + x[1]))
	for x in fresh:
		_told[x[0] + "|" + x[1]] = true
		if not _quiet:
			for w in [["g", x[0]], ["p", x[1]]]:
				if not _ask[w[0]].has(w[1]):
					_ask[w[0]].append(w[1])
	if fresh.size() and not _quiet:
		_show.call_deferred()
	_quiet = false

func _reset() -> void:
	_told = {}
	_seen_key = []
	_quiet = true
	_shut()

# [[a guard's id, the id of a player's token it could see]].
func pairs() -> Array:
	var rec: Dictionary = mv.current()
	var toks: Array = mv._tokens()
	var bench: Dictionary = mv._bench()
	var net = _net()
	var out := []
	for g in all():
		for j in toks.size():
			var p = toks[j]
			if not (p is Dictionary) or bench.has(j) or p.has("of") or str(p.get("id", "")) == "" or not (p.get("me", false) or str(p.get("owner", "")) != ""):
				continue
			if Look.sees(rec, toks, toks[g.i], p, g.poly, mv._hid_n(p), _invisible(p, net)):
				out.append([str(toks[g.i].id), str(p.id)])
	return out

func _invisible(p: Dictionary, net) -> bool:
	if mv._invisible(p):
		return true
	var sh: Dictionary = net.sheet_for(str(p.get("owner", ""))) if net != null and str(p.get("owner", "")) != "" else {}
	return not sh.is_empty() and load("res://core/play.gd").has_condition(sh, "Invisible")

# ---------- the DM's card ----------

func _on_card(which: String) -> Array:
	return _ask[which].map(_token).filter(func(tk): return not tk.is_empty())

static func _name(tk: Dictionary) -> String:
	var n := MonsterNames.short(str(tk.get("name", "")))
	return n if n != "" else "It"

func _show() -> void:
	if not live():
		return
	var gs := _on_card("g")
	var ps := _on_card("p")
	if gs.is_empty() or ps.is_empty():
		_shut()
		return
	if is_instance_valid(_card):
		_card.name = "GuardCardGone"
		_card.queue_free()
	var t: Dictionary = mv.t
	var best := Look.dc(gs) - 1
	var buttons := K.flow(8)
	for b in [["AskStealth", "Ask for Stealth", _ask_stealth], ["Spotted", "Spotted", _spotted], ["LetItGo", "Let it go", _shut]]:
		var c: Control = mv._chip(K.L(b[1], t.fb, 14, t.bg.fill2 if b[0] == "AskStealth" else t.accent), b[2], b[0] == "AskStealth")
		c.name = b[0]
		buttons.add_child(c)
	var said := K.VB(1, [K.L("%s could see %s" % [Look.names(gs.map(_name)), Look.names(ps.map(func(p): return str(p.get("name", "a player"))))], t.fh, 17, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L("%sassive Perception %d. Only you see this, and nothing happens by itself." % ["P" if gs.size() == 1 else "Best p", best], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var head := K.VB(2, [K.grip(t), said])
	_card = K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 12, "border": t.accent, "bw": 1.5, "shadow": true}, K.VB(8, [head, buttons]), [14, 6, 14, 10])
	K.drag_keep(_card, head, "guards")  # it may lie over the very guard it's about (the user, 2026-12-28)
	_card.name = "GuardCard"
	_card.set_meta("cc_stay", true)  # through the map's refresh (a player's move, an echo from the host)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	mv.add_child(_card)
	_card.minimum_size_changed.connect(_card.set_deferred.bind("size", Vector2.ZERO))
	var look := Timer.new()
	look.wait_time = 0.2
	look.autostart = true
	look.timeout.connect(place)
	_card.add_child(look)
	_put = Vector2.INF
	_kept = false  # a new card: its width first
	place()
	var at := K.kept_place("guards", Vector2(_card.custom_minimum_size.x, 120 * K.S), mv.get_viewport_rect().size)  # its own height isn't known yet: place() minds it
	_kept = at != Vector2.INF
	if _kept:
		_card.global_position = at

# Where the map's notes go, under one that's up, and over what a refresh put on the map since. Dragged by its top, it stays
# where the DM put it, the next time too.
func place() -> void:
	if not is_instance_valid(_card) or _card.is_queued_for_deletion():
		return
	if is_instance_valid(mv._token_bar) and _card.get_index() < mv._token_bar.get_index():
		mv.move_child(_card, mv._token_bar.get_index())
	if _kept or (_put != Vector2.INF and not _card.position.is_equal_approx(_put)):
		_kept = true
		_card.global_position = _card.global_position.clamp(Vector2(0, K.top_bar), (mv.get_viewport_rect().size - _card.size).max(Vector2(0, K.top_bar)))  # the screen turned
		return
	mv._place_note(_card)
	var n = mv._note_node
	if mv.size.x < 700 * K.S and not mv.card_shown():
		_card.position.y = mv.size.y - _card.get_combined_minimum_size().y - 12 * K.S  # a phone held upright: at the bottom, the map is at the top
	elif is_instance_valid(n) and not n.is_queued_for_deletion() and n.visible:
		_card.position.y = maxf(_card.position.y, n.position.y + n.size.y + 8 * K.S)
	_card.size.y = 0
	_put = _card.position

func _shut() -> void:
	_ask = {"g": [], "p": []}
	if is_instance_valid(_card):
		_card.name = "GuardCardGone"
		_card.queue_free()
	_card = null

# Each of them rolls on their own phone, against the best passive Perception that could notice them. What it's for doesn't
# say who's watching. What they rolled comes to the DM's card (ui/check_card.gd).
func _ask_stealth() -> void:
	var net = _net()
	var ps := _on_card("p")
	var dc := Look.dc(_on_card("g"))
	_shut()
	if net == null or ps.is_empty():
		return
	var there: Array = net.players().map(func(p): return str(p.get("id", "")))
	var devs := []
	var away := []
	for p in ps:
		var dev := str(p.get("owner", ""))
		if dev != "" and dev in there:
			devs.append(dev)
		else:
			away.append(str(p.get("name", "a player")))
	if devs.size():
		var group: String = net.call_check(devs, {"ab": "dex", "skill": "stealth", "why": "Stay out of sight", "dc": dc, "hide_dc": load("res://ui/save_call.gd").hides_dc()})
		load("res://ui/check_card.gd").open(mv.get_tree(), mv.t, net, group)
	if away.size():
		mv.map_note("%s can't be asked from here: Stealth, DC %d." % [Look.names(away), dc], Callable(), 8.0)

# The DM's word that they're noticed: a hidden one isn't any more, the history tells everyone, and each screen's ring shows
# who it was. One the players don't see isn't named or shown.
func _spotted() -> void:
	var net = _net()
	var gs := _on_card("g")
	var ps := _on_card("p")
	_shut()
	if gs.is_empty() or ps.is_empty():
		return
	var known := gs.filter(func(g): return not mv._unseen(mv._tokens().find(g)))
	var who := Look.names(known.map(_name)) if known.size() else "Someone"
	var line := "%s spotted %s" % [who, Look.names(ps.map(func(p): return str(p.get("name", "a player"))))]
	if net != null and net.role != "":
		for p in ps:
			if mv._hid_n(p) > 0 and str(p.get("owner", "")) != "":
				net.found_hid(str(p.owner), who if known.size() else "")
		net._fight_log(line + ".")
		if known.size():
			mv.point(Vector2i(Look.mid(known[0]).floor()))
	mv.map_note(line + ("." if known.size() else ": the players don't see who."), Callable(), 6.0)
