# core/walls.gd _fill (the polygons under the light, sight and fog pictures) made faster for a slow
# tablet (Christmas, 2026-12-19: the light picture ~20 ms a change): each edge visits only its own
# rows, spans written 8 bytes at a time. It must give the same bytes as the way before (_old_fill,
# kept here as it was): random polygons (holes, crossings, off the edges, tiny), several at once, and
# real lights' outlines round walls (sight_poly), with every value a picture uses.
#   godot --headless --path app -s res://tests/walls_fill_check.gd
extends SceneTree

const Walls := preload("res://core/walls.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _initialize() -> void:
	_run.call_deferred()

# The fill as it was before 2026-12-19, unchanged.
static func _old_fill(data: PackedByteArray, w: int, h: int, polys: Array, from: Vector2, k: Vector2, val := 0) -> PackedByteArray:
	var edges := []
	var top := INF
	var bot := -INF
	for poly in polys:
		var n: int = poly.size()
		if n < 3:
			continue
		for e in n:
			var a: Vector2 = (Vector2(poly[e]) - from) * k
			var b: Vector2 = (Vector2(poly[(e + 1) % n]) - from) * k
			if a.y != b.y:
				edges.append([a, b])
				top = minf(top, minf(a.y, b.y))
				bot = maxf(bot, maxf(a.y, b.y))
	if edges.is_empty():
		return data
	for y in range(maxi(0, floori(top)), mini(h, ceili(bot) + 1)):
		var yc := y + 0.5
		var xs := PackedFloat32Array()
		for e in edges:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			if (a.y > yc) != (b.y > yc):
				xs.append(a.x + (yc - a.y) * (b.x - a.x) / (b.y - a.y))
		xs.sort()
		for t in range(0, xs.size() - 1, 2):
			var x0 := maxi(0, ceili(xs[t] - 0.5))
			var x1 := mini(w - 1, floori(xs[t + 1] - 0.5))
			for x in range(x0, x1 + 1):
				data[y * w + x] = val
	return data

func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var cases := 0
	var differ := 0
	var t_old := 0
	var t_new := 0
	for c in 300:
		var w := rng.randi_range(5, 300)
		var h := rng.randi_range(5, 220)
		var from := Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		var k := Vector2(rng.randf_range(1.0, 9.0), rng.randf_range(1.0, 9.0))
		var size := Vector2(w, h) / k
		var polys := []
		for p in rng.randi_range(1, 3):
			var n := rng.randi_range(3, 40 if c % 3 else 400)
			var poly := PackedVector2Array()
			var mid := from + Vector2(rng.randf_range(-0.2, 1.2) * size.x, rng.randf_range(-0.2, 1.2) * size.y)
			var r := rng.randf_range(0.01, 0.8) * maxf(size.x, size.y)
			for i in n:
				if c % 4 == 0:  # a tangle: any points, crossing edges
					poly.append(mid + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r)))
				else:
					var ang := TAU * i / n
					poly.append(mid + Vector2(cos(ang), sin(ang)) * r * rng.randf_range(0.4, 1.0))
			if c % 5 == 0:  # exact half-pixel and whole-pixel corners
				for i in poly.size():
					poly[i] = from + (Vector2(roundf((poly[i].x - from.x) * k.x * 2.0) / 2.0, roundf((poly[i].y - from.y) * k.y * 2.0) / 2.0)) / k
			polys.append(poly)
		var val: int = [0, Walls.DIM, Walls.BRIGHT, rng.randi_range(1, 254)][c % 4]
		var base := PackedByteArray()
		base.resize(w * h)
		for i in base.size():
			base[i] = rng.randi() & 255
		var t0 := Time.get_ticks_usec()
		var a := _old_fill(base.duplicate(), w, h, polys, from, k, val)
		t_old += Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
		var b := Walls._fill(base.duplicate(), w, h, polys, from, k, val)
		t_new += Time.get_ticks_usec() - t0
		cases += 1
		if a != b:
			differ += 1
			if differ <= 3:
				print("  differs: case %d, %dx%d, %d polygons, val %d" % [c, w, h, polys.size(), val])
	ok("1. random polygons: the same bytes as before (%d cases)" % cases, differ == 0, differ)
	# Real lights: their outlines round walls (a room with a doorway, a pillar), at a picture's 8 a square.
	var walls := []
	for sq in [[[2, 2], [14, 2]], [[14, 2], [14, 7]], [[14, 9], [14, 14]], [[14, 14], [2, 14]], [[2, 14], [2, 2]], [[7, 7], [9, 7]], [[9, 7], [9, 9]], [[9, 9], [7, 9]], [[7, 9], [7, 7]]]:
		walls.append({"k": "wall", "a": sq[0], "b": sq[1]})
	var lights_differ := 0
	var n_l := 0
	for l in 40:
		var at := Vector2(rng.randf_range(2.5, 18.0), rng.randf_range(2.5, 13.5))
		var poly: PackedVector2Array = Walls.sight_poly(walls, at, rng.randf_range(1.5, 9.0))
		var from := Vector2.ZERO
		var k := Vector2(8, 8)
		var base := PackedByteArray()
		base.resize(160 * 128)
		base.fill(Walls.DARK)
		var t1 := Time.get_ticks_usec()
		var a := _old_fill(base.duplicate(), 160, 128, [poly], from, k, Walls.BRIGHT)
		t_old += Time.get_ticks_usec() - t1
		t1 = Time.get_ticks_usec()
		var b := Walls._fill(base.duplicate(), 160, 128, [poly], from, k, Walls.BRIGHT)
		t_new += Time.get_ticks_usec() - t1
		n_l += 1
		if a != b:
			lights_differ += 1
	ok("2. lights' outlines round walls: the same bytes (%d lights)" % n_l, lights_differ == 0, lights_differ)
	print("FILL before %.1f ms, now %.1f ms (all the cases)" % [t_old / 1000.0, t_new / 1000.0])
	ok("3. faster", t_new * 2 < t_old, [t_old, t_new])
	print("%d failed" % fails if fails else "all passed")
	quit(1 if fails else 0)
