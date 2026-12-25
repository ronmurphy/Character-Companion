# Nobody walks, shoots or throws a spell through a wall (the user, 2026-12-25, watching the play test: "projectiles..
# arrows, spells, etc … flat out ignore walls, and will shoot from one enclosed room in to another"). Two rooms side
# by side, their walls through the middle of the squares (where the fault was) and on the grid's lines.
#   godot --headless --path app -s res://tests/walls_shots_check.gd
extends SceneTree

const Walls := preload("res://core/walls.gd")
const Brain := preload("res://core/brain.gd")
const Area := preload("res://core/area.gd")
const Cover := preload("res://core/cover.gd")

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
	print("%d failed" % fails)
	quit(1 if fails else 0)

# Which room a square is in, by its middle: 0 outside, 1 left, 2 right (on a wall: -1).
func _room(p: Vector2i, o: float) -> int:
	var m := Vector2(p) + Vector2.ONE * 0.5 - Vector2.ONE * o
	if m.y in [5.0, 11.0] or m.x in [5.0, 10.0, 15.0]:
		return -1
	if m.y < 5 or m.y > 11 or m.x < 5 or m.x > 15:
		return 0
	return 1 if m.x < 10 else 2

func _shut(o: float, back: bool) -> void:
	var ws := rooms(o, false, false, back)
	var nm := "walls %s, drawn %s: " % ["through the squares' middles" if o > 0 else "on the grid", "backwards" if back else "forwards"]
	var walked := 0
	for from in [Vector2i(2, 8), Vector2i(8, 8), Vector2i(13, 8), Vector2i(8, 14), Vector2i(18, 8)]:
		var got := Walls.reach(ws, from, 60, 20, 18)
		walked += got.keys().filter(func(p): return _room(p, o) >= 0 and _room(p, o) != _room(from, o)).size()
	eq(nm + "nobody walks from one to another", walked, 0)
	var seen := 0
	var cut := 0
	var points := 0
	for y in range(3, 14):
		for x in range(3, 18):
			var here := one(x, y)
			var mine := {}
			for q in [Vector2i(2, 8), Vector2i(8, 8), Vector2i(13, 8), Vector2i(8, 14), Vector2i(18, 8)]:
				if Walls.sees(ws, here, one(q.x, q.y), true):
					mine[_room(q, o)] = true
			if _room(Vector2i(x, y), o) >= 0:
				seen += mine.keys().filter(func(k): return k != _room(Vector2i(x, y), o)).size()
			elif mine.size() > 1:
				cut += 1  # standing on a wall's line, it shoots into two of them
			var pm := Vector2(x, y) - Vector2.ONE * o
			if pm.x > 5 and pm.x < 10 and pm.y > 5 and pm.y < 11:
				for q in [Vector2i(2, 8), Vector2i(13, 8), Vector2i(8, 14), Vector2i(3, 13), Vector2i(18, 8)]:
					points += 1 if Walls.sees_point(ws, one(q.x, q.y), Vector2(x, y), true) else 0
	eq(nm + "no shot into another", seen, 0)
	eq(nm + "nor from a square the wall cuts into both", cut, 0)
	eq(nm + "no Fireball's point in another", points, 0)
	var foes := [{"at": one(7, 7)}, {"at": one(8, 7)}, {"at": one(8, 8)}]
	for round_ in [false, true]:
		eq(nm + "the brain has no place for a Fireball in a shut room (%s)" % ("2014" if round_ else "2024"),
			[Vector2i(2, 13), Vector2i(8, 14), Vector2i(13, 8)].filter(func(q): return not Brain.burst(one(q.x, q.y), foes, [], 20, 150, 5, 1, ws, round_).is_empty()), [])
	eq(nm + "in the room itself it has", int(Brain.burst(one(6, 10), foes, [], 5, 150, 5, 1, ws, true).get("foes", 0)) > 0, true)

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
	eq("2014's goes round corners, but from a point she has a line to", got.is_empty() or Walls.sees_point(ws, one(2, 13), got.at, true), true)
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
