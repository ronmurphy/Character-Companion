# Nobody walks, shoots or throws a spell through a wall (the user, 2026-12-25, watching the play test: "projectiles..
# arrows, spells, etc … flat out ignore walls, and will shoot from one enclosed room in to another"). Two rooms side
# by side, their walls through the middle of the squares (where the fault was) and on the grid's lines.
#   godot --headless --path app -s res://tests/walls_shots_check.gd
extends SceneTree

const Walls := preload("res://core/walls.gd")
const Brain := preload("res://core/brain.gd")
const Area := preload("res://core/area.gd")
const Cover := preload("res://core/cover.gd")
const Shade := preload("res://ui/fx/map_shade.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if got == want:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func one(c: int, r: int) -> Rect2i:
	return Rect2i(c, r, 1, 1)

func wall(ax: float, ay: float, bx: float, by: float, k := "wall", open := false) -> Dictionary:
	return {"k": k, "a": [ax, ay], "b": [bx, by], "open": open}

# Rooms 5-10 and 10-15 across, 5-11 down, o further on; a door in the wall between them and one in the left room's south
# wall. back: every wall drawn the other way round.
func rooms(o: float, between := false, south := false, back := false) -> Array:
	var w := [wall(5 + o, 5 + o, 15 + o, 5 + o), wall(5 + o, 5 + o, 5 + o, 11 + o), wall(15 + o, 5 + o, 15 + o, 11 + o),
		wall(10 + o, 5 + o, 10 + o, 7 + o), wall(10 + o, 7 + o, 10 + o, 9 + o, "door", between), wall(10 + o, 9 + o, 10 + o, 11 + o),
		wall(5 + o, 11 + o, 7 + o, 11 + o), wall(7 + o, 11 + o, 9 + o, 11 + o, "door", south), wall(9 + o, 11 + o, 15 + o, 11 + o)]
	if back:
		for x in w:
			var a: Array = x.a
			x.a = x.b
			x.b = a
	return Walls.clean(w)

func _initialize() -> void:
	for o in [0.0, 0.5]:
		for back in [false, true]:
			_shut(o, back)
	_doors()
	_corner()
	_near()
	_cut_square()
	_ways()
	_rooms_see()
	_every_side()
	_blast_cover()
	_from_her()
	_light()
	_cubes()
	_torches()
	_doorway()
	_cube_door()
	_on_the_line()
	_passage()
	print("%d failed" % fails)
	quit(1 if fails else 0)

# Which room a square is in, by its middle: 0 outside, 1 left, 2 right. One on a wall's line: left of it, or below it.
func _room(p: Vector2i, o: float) -> int:
	var m := Vector2(p) + Vector2.ONE * 0.5 - Vector2.ONE * o + Vector2(-0.01, 0.01)
	if m.y < 5 or m.y > 11 or m.x < 5 or m.x > 15:
		return 0
	return 1 if m.x < 10 else 2

func _shut(o: float, back: bool) -> void:
	var ws := rooms(o, false, false, back)
	var nm := "walls %s, drawn %s: " % ["through the squares' middles" if o > 0 else "on the grid", "backwards" if back else "forwards"]
	var walked := 0
	for from in [Vector2i(2, 8), Vector2i(8, 8), Vector2i(13, 8), Vector2i(8, 14), Vector2i(18, 8)]:
		var got := Walls.reach(ws, from, 60, 20, 18)
		walked += got.keys().filter(func(p): return _room(p, o) != _room(from, o)).size()
	eq(nm + "nobody walks from one to another", walked, 0)
	var seen := 0
	var points := 0
	for y in range(3, 14):
		for x in range(3, 18):
			var here := one(x, y)
			var mine := {}
			for q in [Vector2i(2, 8), Vector2i(8, 8), Vector2i(13, 8), Vector2i(8, 14), Vector2i(18, 8)]:
				if Walls.sees(ws, here, one(q.x, q.y), true):
					mine[_room(q, o)] = true
			seen += mine.keys().filter(func(k): return k != _room(Vector2i(x, y), o)).size()
			var pm := Vector2(x, y) - Vector2.ONE * o
			if pm.x > 5 and pm.x < 10 and pm.y > 5 and pm.y < 11:
				for q in [Vector2i(2, 8), Vector2i(13, 8), Vector2i(8, 14), Vector2i(3, 13), Vector2i(18, 8)]:
					points += 1 if Walls.sees_point(ws, one(q.x, q.y), Vector2(x, y), true) else 0
	eq(nm + "no shot into another", seen, 0)
	eq(nm + "no Fireball's point in another", points, 0)
	var foes := [{"at": one(7, 7)}, {"at": one(8, 7)}, {"at": one(8, 8)}]
	for round_ in [false, true]:
		eq(nm + "the brain has no place for a Fireball in a shut room (%s)" % ("2014" if round_ else "2024"),
			[Vector2i(2, 13), Vector2i(8, 14), Vector2i(13, 8)].filter(func(q): return not Brain.burst(one(q.x, q.y), foes, [], 20, 150, 5, 1, ws, round_).is_empty()), [])
	eq(nm + "in the room itself it has", int(Brain.burst(one(6, 10), foes, [], 5, 150, 5, 1, ws, true).get("foes", 0)) > 0, true)

# Worked out apart from core/walls.gd: a straight line from her space to the point crosses no shut wall.
func clear(ws: Array, a: Rect2i, at: Vector2) -> bool:
	for v in [Vector2(0.5, 0.5), Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.1, 0.9), Vector2(0.9, 0.9)]:
		if not ws.any(func(w): return Walls.shut(w) and Geometry2D.segment_intersects_segment(Vector2(a.position) + v, at, Walls.a_of(w), Walls.b_of(w)) != null):
			return true
	return false

func _doors() -> void:
	var ws := rooms(0.5, false, true)
	eq("the south door open: from in front of it she walks in", Walls.walk_steps(ws, Vector2i(8, 14), Vector2i(8, 8), 20, 18) > 0, true)
	eq("…and throws a Fireball in", Walls.sees_point(ws, one(8, 14), Vector2(8, 9), true), true)
	# Sophia's: at the bottom left, the door open, no line through it to where they stand.
	eq("from the far bottom left she sees no point by the west wall", Walls.sees_point(ws, one(2, 13), Vector2(7, 7), true), false)
	var foes := [{"at": one(6, 6)}, {"at": one(6, 7)}, {"at": one(7, 6)}]
	var got := Brain.burst(one(2, 13), foes, [], 20, 150, 5, 1, ws, false)
	eq("…so 2024's fire can't get to them", got, {})
	got = Brain.burst(one(2, 13), foes, [], 20, 150, 5, 1, ws, true)
	eq("2014's goes round corners, but from a point she has a line to", got.is_empty() or clear(ws, one(2, 13), got.at), true)
	eq("an arrow from there gets to none of them", foes.any(func(f): return Walls.sees(ws, one(2, 13), f.at, true)), false)
	ws = rooms(0.5, true, false)
	eq("the door between them open: a shot through it", Walls.sees(ws, one(8, 8), one(13, 8), true), true)
	eq("…and none past its side", Walls.sees(ws, one(7, 10), one(13, 10), true), false)

# Prue's: outside a building's corner.
func _corner() -> void:
	var ws := rooms(0.0)
	eq("round a building's corner: no shot", Walls.sees(ws, one(16, 7), one(9, 12), true), false)
	eq("…nor a place to shoot from, with no steps", Brain.spot(one(16, 7), [{"at": one(9, 12), "hp": 9}], Brain.squares(one(16, 7), 0, {"walls": ws, "cols": 20, "rows": 18}),
		{"walls": ws, "cols": 20, "rows": 18}, {"reach": 60, "ranged": true, "want": 6}), {})
	var go := Brain.spot(one(16, 7), [{"at": one(9, 12), "hp": 9}], Brain.squares(one(16, 7), 6, {"walls": ws, "cols": 20, "rows": 18}),
		{"walls": ws, "cols": 20, "rows": 18}, {"reach": 60, "ranged": true, "want": 6})
	eq("…it walks till it has one", not go.is_empty() and Walls.sees(ws, Rect2i(go.to, Vector2i.ONE), one(9, 12), true), true)

# A point aimed past a wall by hand: the blast is on the near side.
func _near() -> void:
	for o in [0.0, 0.5]:
		var ws := rooms(o)
		var a := {"shape": "sphere", "size": 20, "at": Vector2(8, 8)}
		var p := Area.placed(a, ws, one(2, 8))
		eq("aimed through the wall (%s): it goes off outside" % o, [p.get("short", false), p.at.x < 5 + o, absf(p.at.x - 5 - o) < 0.2], [true, true, true])
		var full := Area.walled(p, ws, 5, Vector2(2.5, 8.5), false, true)
		eq("…and nobody in the room is in it", Area.in_area([{"c": 7, "r": 8}, {"c": 4, "r": 8}], full, 5, func(_t): return 1), [1])
		eq("a clear line: where it's aimed", Area.placed(a, ws, one(6, 9)), a)
		eq("a point on the wall, from her side", Area.placed({"shape": "sphere", "size": 20, "at": Vector2(5 + o, 8)}, ws, one(2, 8)).has("short"), false)

# Somebody in a square a wall cuts: no cover from their own wall for one on their side.
func _cut_square() -> void:
	var ws := [wall(10.3, 0, 10.3, 20)]
	var rec := {"walls": ws}
	eq("a wall behind them is no cover", int(Cover.between(rec, [], {"id": "a", "c": 14, "r": 8}, {"id": "b", "c": 10, "r": 8}).n), 0)
	eq("…nor the corner of a room they stand in", int(Cover.between({"walls": ws + [wall(0, 8.4, 20, 8.4)]}, [], {"id": "a", "c": 14, "r": 12}, {"id": "b", "c": 10, "r": 8}).n), 0)
	eq("…they're seen from their side only", [Walls.sees(ws, one(14, 8), one(10, 8), true), Walls.sees(ws, one(6, 8), one(10, 8), true)], [true, false])
	eq("…a Large one too", [Walls.sees(ws, Rect2i(13, 8, 2, 2), one(10, 8), true), Walls.sees(ws, Rect2i(6, 8, 2, 2), one(10, 8), true)], [true, false])

func box(o: float, n := 6.0) -> Array:  # one closed room, from 2 + o to 2 + o + n
	var a := 2.0 + o
	var b := a + n
	return Walls.clean([wall(a, a, b, a), wall(b, a, b, b), wall(b, b, a, b), wall(a, b, a, a)])

# Doors and passages whose frames and corners are in the middle of a square (the review, 2026-12-25).
func _ways() -> void:
	var door := Walls.clean([wall(0, 6.5, 4.5, 6.5), wall(4.5, 6.5, 5.5, 6.5, "door", true), wall(5.5, 6.5, 12, 6.5)])
	eq("a 5-ft door framed in the squares' middles: in and out", [Walls.walk_steps(door, Vector2i(5, 3), Vector2i(5, 9), 12, 12) > 0, Walls.walk_steps(door, Vector2i(5, 9), Vector2i(5, 3), 12, 12) > 0], [true, true])
	door[1]["open"] = false
	eq("…shut, nobody", Walls.walk_steps(door, Vector2i(5, 3), Vector2i(5, 9), 12, 12), -1)
	var wide := Walls.clean([wall(0, 6.5, 4.5, 6.5), wall(4.5, 6.5, 6.5, 6.5, "door", true), wall(6.5, 6.5, 12, 6.5)])
	eq("a Large one through a 10-ft door", [Walls.walk_steps(wide, Vector2i(5, 2), Vector2i(5, 9), 12, 12, 2) > 0, Walls.walk_steps(wide, Vector2i(5, 9), Vector2i(5, 2), 12, 12, 2) > 0], [true, true])
	# A passage a square wide with a bend, all four ways round.
	for sx in [1.0, -1.0]:
		for sy in [1.0, -1.0]:
			var at := func(x: float, y: float) -> Array: return [10.5 + sx * x, 10.5 + sy * y]
			var bend := []
			for l in [[[0, -5], [0, 1], [6, 1]], [[1, -5], [1, 0], [6, 0]]]:
				for i in 2:
					bend.append({"k": "wall", "a": at.call(l[i][0], l[i][1]), "b": at.call(l[i + 1][0], l[i + 1][1])})
			var a := Vector2i((Vector2(10.5 + sx * 0.5, 10.5 - sy * 4.0) + Vector2(0.01, -0.01)).floor())
			var b := Vector2i((Vector2(10.5 + sx * 5.0, 10.5 + sy * 0.5) + Vector2(0.01, -0.01)).floor())
			var st := Walls.walk_steps(Walls.clean(bend), a, b, 24, 24)
			var back_ := Walls.walk_steps(Walls.clean(bend), b, a, 24, 24)
			eq("a passage a square wide with a bend (%d %d): through it, both ways" % [sx, sy], [st >= 7 and st <= 11, st == back_], [true, true])

# In an empty room everybody sees and reaches everybody, from its corners too; nobody outside does.
func _rooms_see() -> void:
	for o in [0.0, 0.3, 0.5, 0.7]:
		var ws := box(o)
		var inside := []
		var out := []
		for y in range(0, 12):
			for x in range(0, 12):
				var m := Vector2(x + 0.5, y + 0.5) + Vector2(-0.01, 0.01)
				(inside if Rect2(2 + o, 2 + o, 6, 6).has_point(m) else out).append(Vector2i(x, y))
		var blind := 0
		var through := 0
		for p in inside:
			blind += inside.filter(func(q): return not Walls.sees(ws, one(p.x, p.y), one(q.x, q.y), true)).size()
			through += out.filter(func(q): return Walls.sees(ws, one(p.x, p.y), one(q.x, q.y), true)).size()
		eq("a room with walls at +%s: 36 squares, all see each other, none sees out" % o, [inside.size(), blind, through, Walls.reach(ws, inside[0], 30, 12, 12).size()], [36, 0, 0, 36])

# A Fireball aimed into a shut room from every side, both years: nobody in it is burned.
func _every_side() -> void:
	for o in [0.0, 0.3, 0.5, 0.7]:
		var ws := box(o)
		var toks := []
		for p in [Vector2i(4, 4), Vector2i(5, 5), Vector2i(6, 4), Vector2i(3, 6), Vector2i(7, 7), Vector2i(3, 3)]:
			toks.append({"c": p.x, "r": p.y})
		var burned := []
		var own := []
		for me in [Vector2i(0, 5), Vector2i(11, 5), Vector2i(5, 0), Vector2i(5, 11), Vector2i(0, 0), Vector2i(11, 11), Vector2i(11, 0), Vector2i(0, 11)]:
			for round_ in [false, true]:
				var a := Area.placed({"shape": "sphere", "size": 20, "at": Vector2(5, 5)}, ws, one(me.x, me.y))
				if Area.in_area(toks, Area.walled(a, ws, 5, Vector2(me) + Vector2.ONE * 0.5, false, round_), 5, func(_t): return 1).size():
					burned.append([me, round_])
				if not a.get("short", false):
					own.append(me)
		eq("walls at +%s: a Fireball aimed in from any of 8 sides burns nobody inside" % o, [burned, own], [[], []])
	var a := Area.placed({"shape": "sphere", "size": 20, "at": Vector2(12, 5)}, box(0.5), one(5, 2))
	eq("from a square on a wall's line, past the far wall: at the far wall, not on herself", [a.get("short", false), absf(a.at.x - 8.4) < 0.15], [true, true])

# A blast on a wall's line is on the caster's side of it: no cover for those there.
func _blast_cover() -> void:
	for x in [[wall(8, 0, 8, 16), one(14, 8), Vector2i(10, 8)], [wall(8, 0, 8, 16), one(2, 8), Vector2i(5, 8)], [wall(0, 8, 16, 8), one(8, 2), Vector2i(8, 5)], [wall(0, 8, 16, 8), one(8, 14), Vector2i(8, 10)]]:
		var rec := {"walls": Walls.clean([x[0]])}
		var a := Area.placed({"shape": "sphere", "size": 20, "at": Vector2(8, 8)}, rec.walls, x[1])
		eq("a Fireball on the wall, from %s: no cover on her side" % x[1].position, [a.get("short", false), int(Cover.from_point(rec, [], a.at, {"id": "b", "c": x[2].x, "r": x[2].y}).n)], [false, 0])
		# A cloud, kept by the DM's device with no caster to look at: her side still.
		eq("…and a cloud there asks her side only", Area.in_area([{"c": x[2].x, "r": x[2].y}, {"c": 15 - x[2].x if x[0].a[0] == 8 else x[2].x, "r": 15 - x[2].y if x[0].a[1] == 8 else x[2].y}],
			Area.walled(a, rec.walls, 5), 5, func(_t): return 1), [0])
	var ws := box(0.0, 8.0)
	var foes := [{"at": one(3, 3)}, {"at": one(4, 5)}, {"at": one(3, 7)}]
	var got := Brain.burst(one(8, 5), foes, [], 20, 150, 5, 1, ws, true)
	eq("the brain's own Fireball in an empty room: all three, no cover", [int(got.get("foes", 0)), foes.map(func(f): return int(Cover.from_point({"walls": ws}, [], got.at, {"id": "b", "c": f.at.position.x, "r": f.at.position.y}).n))], [3, [0, 0, 0]])

# What starts at the caster's space doesn't start past the wall she stands against.
func _from_her() -> void:
	for x in [[wall(0, 2.5, 12, 2.5), Vector2i(5, 2), Vector2(0, -1), [Vector2i(5, 1), Vector2i(5, 0)]], [wall(5.5, 0, 5.5, 12), Vector2i(5, 5), Vector2(1, 0), [Vector2i(6, 5), Vector2i(7, 5)]],
			[wall(0, 3, 12, 3), Vector2i(5, 3), Vector2(0, -1), [Vector2i(5, 2), Vector2i(5, 1)]]]:
		var ws := Walls.clean([x[0]])
		var mid := Vector2(x[1]) + Vector2.ONE * 0.5
		var toks: Array = x[3].map(func(p): return {"c": p.x, "r": p.y})
		for a in [{"shape": "cone", "size": 15, "at": mid + x[2] * 0.5, "dir": x[2]}, {"shape": "line", "size": 60, "width": 5, "at": mid + x[2] * 0.5, "dir": x[2]},
				{"shape": "cube", "size": 15, "box": Area.cube_beside(x[1], 1, 3, mid + x[2] * 3.0 - Vector2(1.5, 1.5))}]:
			var un := Area.in_area(toks, a, 5, func(_t): return 1).size()
			eq("a %s against the wall she stands at (%s): nobody behind it" % [a.shape, x[1]], [un > 0, Area.in_area(toks, Area.walled(a, ws, 5, mid, true), 5, func(_t): return 1)], [true, []])
		var back: Vector2 = -x[2]
		var open := {"shape": "cone", "size": 15, "at": mid + back * 0.5, "dir": back}
		var q := Vector2i((mid + back * 2.0).floor())
		eq("…the other way it goes", Area.in_area([{"c": q.x, "r": q.y}], Area.walled(open, ws, 5, mid, true), 5, func(_t): return 1), [0])

# What a player sees from a square on a wall's line: their own side only.
func _light() -> void:
	for w in [[wall(5.5, 0, 5.5, 12), Vector2(5.5, 6.5), Vector2(3, 6.5), Vector2(8, 6.5)], [wall(0, 5.5, 12, 5.5), Vector2(6.5, 5.5), Vector2(6.5, 8), Vector2(6.5, 3)]]:
		var ws := Walls.clean([w[0]])
		var poly := Walls.sight_poly(ws, Walls.eye(ws, w[1]), 8.0)
		eq("on a wall's line a player sees one side of it", [Geometry2D.is_point_in_polygon(w[2], poly), Geometry2D.is_point_in_polygon(w[3], poly)], [true, false])
	eq("a door locked from a square on its line has a side", Walls.side_of(wall(5.5, 5, 5.5, 7, "door"), Vector2(5.5, 6.5)) != 0, true)

# A cube from afar (Web, Entangle) past a wall: nearer, on the near side.
func _cubes() -> void:
	for o in [0.0, 0.5]:
		for me in [Vector2i(5, 11), Vector2i(5, 0), Vector2i(0, 5), Vector2i(12, 5)]:
			var ws := box(o)
			var a := {"shape": "cube", "size": 10, "box": Rect2(4, 4, 2, 2)}
			var mid := Vector2(me) + Vector2.ONE * 0.5
			var got := Area.placed(a, ws, one(me.x, me.y))
			var toks := [{"c": 4, "r": 4}, {"c": 5, "r": 5}, {"c": 4, "r": 5}, {"c": 3, "r": 4}, {"c": 6, "r": 5}]
			eq("a cube aimed into a shut room (+%s) from %s: nobody in it" % [o, me], [got.get("short", false), Area.in_area(toks, Area.walled(got, ws, 5, mid), 5, func(_t): return 1), Rect2(got.box).grow(1.0).intersects(Rect2(2 + o, 2 + o, 6, 6))], [true, [], true])
		var here := {"shape": "cube", "size": 10, "box": Rect2(4, 4, 2, 2)}
		eq("…in the room with her: where it's aimed", Area.placed(here, box(o), one(7, 7)), here)

# ---------- the third review, 2026-12-25 ----------

# A dark map with a room from 2.5 to 8.5, a torch (at: put down there; or carried by a token at c, r) and a player.
func _dark(at, me: Vector2i, foe: Vector2i, bearer = null) -> Dictionary:
	var rec := {"grid": {"across": 12, "down": 12, "feet": 5}, "light": "dark", "walls": box(0.5), "lights": [],
		"tokens": [{"id": "me", "me": true, "c": me.x, "r": me.y}, {"id": "foe", "name": "Goblin", "c": foe.x, "r": foe.y}]}
	if at is Vector2:
		rec.lights = [{"k": "torch", "at": [at.x, at.y]}]
	if bearer is Vector2i:
		rec.tokens.append({"id": "b", "owner": "x", "light": "torch", "c": bearer.x, "r": bearer.y})
	return rec

func _torches() -> void:
	for at in [Vector2(2.5, 5.5), Vector2(8.5, 5.5), Vector2(5.5, 2.5), Vector2(5.5, 8.5)]:
		eq("a torch put on the room's wall at %s lights it" % at, Shade.hidden_ids(_dark(at, Vector2i(6, 6), Vector2i(4, 4)), false), {})
	eq("no torch: dark", Shade.hidden_ids(_dark(null, Vector2i(6, 6), Vector2i(3, 3)), false), {"foe": true})
	# Square (2, 5) has its middle on the west wall's line: whoever stands there is outside.
	var seen := func(bearer: Vector2i, p: Vector2) -> bool:
		var rec := _dark(null, Vector2i(6, 6), Vector2i(4, 4), bearer)
		return Walls.light_at(Walls.light_image(Walls.of(rec), "dark", Shade.light_list(rec, rec.tokens, 5.0), Vector2.ZERO, Vector2(12, 12)), Vector2.ZERO, Vector2(12, 12), p) != Walls.DARK
	eq("a torch carried on a wall's line lights its bearer's side only", [seen.call(Vector2i(2, 5), Vector2(1.5, 5.5)), seen.call(Vector2i(2, 5), Vector2(4.5, 5.5)), seen.call(Vector2i(8, 5), Vector2(6.5, 5.5)), seen.call(Vector2i(8, 5), Vector2(10.5, 5.5))], [true, false, true, false])

# From an open 5-ft door framed in the squares' middles she sees the room, not half of it.
func _doorway() -> void:
	for d in [["south", Vector2(6.5, 10.5), Vector2(7.5, 10.5)], ["west", Vector2(2.5, 6.5), Vector2(2.5, 7.5)], ["north", Vector2(6.5, 2.5), Vector2(7.5, 2.5)], ["east", Vector2(10.5, 6.5), Vector2(10.5, 7.5)]]:
		var ws := []
		for l in [[Vector2(2.5, 2.5), Vector2(10.5, 2.5)], [Vector2(10.5, 2.5), Vector2(10.5, 10.5)], [Vector2(2.5, 10.5), Vector2(10.5, 10.5)], [Vector2(2.5, 2.5), Vector2(2.5, 10.5)]]:
			if Geometry2D.get_closest_point_to_segment(d[1], l[0], l[1]).distance_to(d[1]) < 0.01:
				ws.append_array([wall(l[0].x, l[0].y, d[1].x, d[1].y), wall(d[1].x, d[1].y, d[2].x, d[2].y, "door", true), wall(d[2].x, d[2].y, l[1].x, l[1].y)])
			else:
				ws.append(wall(l[0].x, l[0].y, l[1].x, l[1].y))
		ws = Walls.clean(ws)
		# Whichever of the door's two squares is in the opening.
		var me: Vector2i = Vector2i(d[2].floor()) if d[0] in ["south", "north"] else Vector2i(d[1].floor())
		var poly := Walls.sight_poly(ws, Walls.eye(ws, Vector2(me) + Vector2.ONE * 0.5), 30.0)
		var missed := 0
		for y in range(3, 10):
			for x in range(3, 10):
				if Walls.sees(ws, one(me.x, me.y), one(x, y), true) and not Geometry2D.is_point_in_polygon(Vector2(x, y) + Vector2.ONE * 0.5, poly):
					missed += 1
		eq("from the open door in the %s wall she sees all of the room she can shoot into" % d[0], missed, 0)
	# On a round room's corner, inside it: she stays inside.
	var ring := []
	for i in 24:
		var a := Vector2(4.5, 6.5) + Vector2.from_angle(TAU * i / 24) * 4.0
		var b := Vector2(4.5, 6.5) + Vector2.from_angle(TAU * (i + 1) / 24) * 4.0
		ring.append({"k": "wall", "a": [a.x, a.y], "b": [b.x, b.y]})
	eq("on a round room's own wall she looks into it", Walls.eye(ring, Vector2(8.5, 6.5)).distance_to(Vector2(4.5, 6.5)) < 4.0, true)

# A cube through an open door: where it's aimed, when she sees any corner of it; kept so on the DM's device.
func _cube_door() -> void:
	var ws := Walls.clean([wall(4, 2, 14, 2), wall(4, 2, 4, 10), wall(14, 2, 14, 10), wall(4, 10, 9, 10), wall(9, 10, 10, 10, "door", true), wall(10, 10, 14, 10)])
	var a := {"shape": "cube", "size": 20, "box": Rect2(4, 5, 4, 4)}
	var mid := Vector2(9.5, 11.5)
	var got := Area.placed(a, ws, one(9, 11))
	eq("a Web aimed in through an open door stays there", [got.box, got.has("short")], [a.box, false])
	var toks := [{"c": 4, "r": 5}, {"c": 7, "r": 8}, {"c": 5, "r": 7}, {"c": 3, "r": 7}]
	eq("…and gets to those in the room", Area.in_area(toks, Area.walled(got, ws, 5, mid), 5, func(_t): return 1), [0, 1, 2])
	eq("…the same on the DM's device", Area.in_area(toks, Area.walled(Area.from_entry(Area.to_entry(got)), ws, 5, mid), 5, func(_t): return 1), [0, 1, 2])
	ws = Walls.clean([wall(8.05, 0, 8.05, 16)])
	got = Area.placed({"shape": "cube", "size": 20, "box": Rect2(8, 5, 4, 4)}, ws, one(3, 7))
	eq("a cube a hair from a wall stays on her side of it", Area.in_area([{"c": 9, "r": 6}, {"c": 10, "r": 7}], Area.walled(got, ws, 5, Vector2(3.5, 7.5)), 5, func(_t): return 1), [])

# A blast on a wall's line gets no farther than without the wall; a monster on one is seen from its own room.
func _on_the_line() -> void:
	var ws := box(0.0)  # 2 to 8
	var a := {"shape": "sphere", "size": 10, "at": Vector2(8, 2)}
	var got := Area.placed(a, ws, one(4, 5))
	var more := []
	for size in [10, 20, 60]:
		for y in range(0, 24):
			for x in range(0, 24):
				if Area.covers(got.merged({"size": size}, true), x, y, 5) and not Area.covers(a.merged({"size": size}, true), x, y, 5):
					more.append([size, x, y])
	eq("a blast on a room's corner takes no square more", more, [])
	# Its point is the room's corner (8, 2), which gets all three and not the friend beside them.
	var b := Brain.burst(one(3, 6), [{"at": one(7, 2)}, {"at": one(7, 3)}, {"at": one(6, 2)}], [one(6, 3)], 10, 150, 5, 1, ws, false)
	eq("the brain's blast by a wall: its three foes, not the friend", Area.in_area([{"c": 7, "r": 2}, {"c": 7, "r": 3}, {"c": 6, "r": 2}, {"c": 6, "r": 3}], b.get("area", a), 5, func(_t): return 1), [0, 1, 2])
	# Square (8, 5)'s middle is on the room's east wall (8.5): it stands inside.
	eq("a monster on the room's east wall is seen from inside", Shade.hidden_ids(_dark(Vector2(5, 5), Vector2i(5, 6), Vector2i(8, 5)), false), {})
	eq("…one on its west wall, outside, isn't", Shade.hidden_ids(_dark(Vector2(5, 5), Vector2i(5, 6), Vector2i(2, 5)), false), {"foe": true})

# A passage as wide as the body, its walls in pieces that join anywhere: a way through.
func _passage() -> void:
	for start in [0.25, 0.5, 0.0]:
		var up := []
		var across := []
		for k in 5:
			for x in [3.5, 4.5]:
				var f: float = start + k * 3.0
				up.append(wall(x, f, x, f + 3.0))
				across.append(wall(f, x, f + 3.0, x))
		eq("a passage a square wide, its pieces joined at +%s: walked, down and across" % start,
			[Walls.walk_steps(Walls.clean(up), Vector2i(4, 1), Vector2i(4, 13), 16, 16), Walls.walk_steps(Walls.clean(across), Vector2i(1, 3), Vector2i(13, 3), 16, 16)], [12, 12])
