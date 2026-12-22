# Walls from a colour copy (Ann's idea, 2026-12-21; the user's pick A + C, mockups/shots/app/
# annart-options.jpg): an art AI paints the DM's map again in five flat colours (PROMPT), and this
# reads that picture into walls, doors, windows and rooms, in squares, as core/walls.gd keeps them.
# Plain code, no agent and no key: the app never sends a picture anywhere, the DM does.
# What two tries with Gemini taught (mockups/shots/app/annart-test.jpg, annart-test-2.jpg):
#   - walls and doors come right, to about 0.1 of a square: straight ones snap to the grid;
#   - most of its windows are plain stone: each is a "maybe", a wall until the DM says otherwise;
#   - it draws built walls thick and natural edges, bridges and rails thin: thin ones are told apart.
# The colours mean kinds, never rooms: a room is floor closed in by walls (_faces).
#
# read(picture, grid) → {"error": "", "warn": "", "pieces": […], "thin_share": 0–1, …} (slow: run it
# in a Thread); result(read, thin) → {"walls", "rooms"}.
# A piece: {"a": Vector2, "b": Vector2 (squares), "k": "wall" | "door" | "window" (its colour),
# "thin": bool, "as": "wall" | "door" | "window" | "maybe" | "open" (what it becomes; open: nothing)}.
extends RefCounted

const Walls := preload("res://core/walls.gd")

const PROMPT := """Redraw this exact map as a flat colour diagram, seen from straight above.
Keep the same size, the same framing, and every wall in exactly the same place.
Use only these five solid colours, with no shading, texture, outlines or text:
- Walls: pure red #FF0000, all drawn equally thick
- Natural cave walls and cliffs: pure red #FF0000, drawn as thin lines
- Doors and gates: pure green #00FF00
- Windows: pure blue #0000FF, only where the picture clearly shows a window. If unsure, draw wall.
- Floor inside rooms, corridors and caves, and bridges: white #FFFFFF
- Everything else (rock, water, outdoors): black #000000
Do not draw walls along the sides of bridges.
Leave out all furniture, lights, decorations and grid lines.
Every wall is one unbroken line, except where a door or window sits in it."""

const RED := 0
const GREEN := 1
const BLUE := 2
const WHITE := 3
const BLACK := 4
const THIN := 5  # a wall drawn thin, once the lines are measured
const MOST_PX := 620000  # the reading's size: 16 pixels a square, fewer on a very big map

# ---------- the picture ----------

# Which of the five a pixel is nearest to (AIs shade and drift: by hue, not the exact colour).
static func kind_of(r: int, g: int, b: int) -> int:
	var hi := maxi(r, maxi(g, b))
	var lo := mini(r, mini(g, b))
	if hi - lo < 60:
		return WHITE if hi + lo > 255 else BLACK
	if hi < 90:
		return BLACK
	if lo > 170:
		return WHITE
	return RED if r == hi else (GREEN if g == hi else BLUE)

static func read(img: Image, grid: Dictionary, shape := 0.0) -> Dictionary:
	var out := {"error": "", "warn": "", "pieces": [], "thin_share": 0.0}
	if img == null or img.is_empty():
		out.error = "That file isn't a picture the app can read."
		return out
	var across := int(grid.get("across", 0))
	var down := int(grid.get("down", 0))
	var gw := float(grid.get("w", 0.0))
	var gh := float(grid.get("h", 0.0))
	if across < 1 or down < 1 or gw <= 0.0 or gh <= 0.0:
		out.error = "This map has no grid yet."
		return out
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	# Another shape than the map's picture: something was cut off or stretched.
	var mine := img.get_width() / float(img.get_height())
	if shape > 0.0 and absf(mine / shape - 1.0) > 0.03:
		out.warn = "This picture has another shape than your map, so parts may be cut off or stretched. Check it closely."
	var k := 16.0
	while k > 6.0 and (k / gw) * (k / gh) > MOST_PX:
		k -= 1.0
	var w := maxi(8, roundi(k / gw))
	var h := maxi(8, roundi(k / gh))
	var small: Image = img.duplicate()
	small.resize(w, h, Image.INTERPOLATE_NEAREST)
	var px := small.get_data()
	var cls := PackedByteArray()
	cls.resize(w * h)
	var sure := 0
	var count := [0, 0, 0, 0, 0]
	for i in w * h:
		var r := px[i * 3]
		var g := px[i * 3 + 1]
		var b := px[i * 3 + 2]
		var c := kind_of(r, g, b)
		cls[i] = c
		count[c] += 1
		var hi := maxi(r, maxi(g, b))
		var lo := mini(r, mini(g, b))
		if hi - lo > 150 or lo > 215 or hi < 45:
			sure += 1
	if sure < 0.8 * w * h or count[RED] < 0.004 * w * h or count[WHITE] < 0.01 * w * h:
		out.error = "This doesn't look like a colour copy: red walls, green doors, white floor and black for the rest. Is it the picture the AI made with the prompt?"
		return out
	var o := {"img": img, "cls": cls, "w": w, "h": h,
		"sq": Vector2(w * gw, h * gh), "at": Vector2(float(grid.get("x", 0.0)) * w, float(grid.get("y", 0.0)) * h),
		"size": Vector2(across, down)}
	out.pieces = _pieces(o)
	if out.pieces.is_empty():
		out.error = "No walls found in this picture."
		return out
	var all := 0.0
	var thin := 0.0
	for p in out.pieces:
		if p.k == "wall":
			var L: float = p.a.distance_to(p.b)
			all += L
			thin += L if p.thin else 0.0
	out.thin_share = thin / all if all > 0.0 else 0.0
	out["cls"] = cls  # result() asks it what is floor
	for x in ["w", "h", "sq", "at", "size"]:
		out[x] = o[x]
	return out

# ---------- lines: down to one pixel wide, then followed ----------

# The walls, doors and windows as one mask thinned to its middle line (Zhang and Suen's way).
# Returned with a border of one pixel, so a neighbour's place needs no checking.
static func _thin(cls: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var W := w + 2
	var m := PackedByteArray()
	m.resize(W * (h + 2))
	var on := PackedInt32Array()
	for y in h:
		for x in w:
			if cls[y * w + x] <= BLUE:
				var i := (y + 1) * W + x + 1
				m[i] = 1
				on.append(i)
	# Which patterns of eight neighbours (N, NE, E … NW as bits) let a pixel go, in each half step.
	var go := [PackedByteArray(), PackedByteArray()]
	for s in 2:
		go[s].resize(256)
		for v in 256:
			var b := 0
			var a := 0
			for n in 8:
				b += (v >> n) & 1
				if ((v >> n) & 1) == 0 and ((v >> ((n + 1) % 8)) & 1) == 1:
					a += 1
			var nn := v & 1
			var e := (v >> 2) & 1
			var so := (v >> 4) & 1
			var we := (v >> 6) & 1
			var ok := (nn * e * so == 0 and e * so * we == 0) if s == 0 else (nn * e * we == 0 and nn * so * we == 0)
			go[s][v] = 1 if b >= 2 and b <= 6 and a == 1 and ok else 0
	while true:
		var gone := 0
		for s in 2:
			var t: PackedByteArray = go[s]
			var off := PackedInt32Array()
			var left := PackedInt32Array()
			for i in on:
				var v := m[i - W] | (m[i - W + 1] << 1) | (m[i + 1] << 2) | (m[i + W + 1] << 3) | (m[i + W] << 4) | (m[i + W - 1] << 5) | (m[i - 1] << 6) | (m[i - W - 1] << 7)
				if t[v] == 1:
					off.append(i)
				else:
					left.append(i)
			for i in off:
				m[i] = 0
			gone += off.size()
			on = left
		if gone == 0:
			break
	return m

# A line pixel's neighbours along the line: the four beside it, and a corner one only when neither
# pixel between them is on the line.
static func _next(m: PackedByteArray, i: int, W: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for d in [1, -1, W, -W]:
		if m[i + d] == 1:
			out.append(i + d)
	for dx in [1, -1]:
		for dy in [W, -W]:
			if m[i + dx + dy] == 1 and m[i + dx] == 0 and m[i + dy] == 0:
				out.append(i + dx + dy)
	return out

# The lines between ends and junctions: [the pixels, how many lines meet at its start, at its end].
static func _chains(m: PackedByteArray, on: PackedInt32Array, W: int) -> Array:
	var deg := {}
	for i in on:
		if m[i] == 1:
			deg[i] = _next(m, i, W).size()
	var out := []
	var seen := {}
	var used := {}
	for n0 in deg:
		if deg[n0] == 2:
			continue
		for q in _next(m, n0, W):
			if seen.has([n0, q]):
				continue
			var c := PackedInt32Array([n0, q])
			while deg[c[-1]] == 2:
				var to := -1
				for r in _next(m, c[-1], W):
					if r != c[-2]:
						to = r
						break
				if to < 0:
					break
				c.append(to)
				if to == n0:
					break
			seen[[n0, q]] = true
			seen[[c[-1], c[-2]]] = true
			for p in c:
				used[p] = true
			out.append([c, deg[n0], deg[c[-1]]])
	for p in deg:  # rings that touch nothing
		if deg[p] != 2 or used.has(p):
			continue
		var c := PackedInt32Array([p])
		used[p] = true
		var q: int = _next(m, p, W)[0]
		while q >= 0 and not used.has(q):
			c.append(q)
			used[q] = true
			var to := -1
			for r in _next(m, q, W):
				if not used.has(r):
					to = r
			q = to
		c.append(p)
		out.append([c, 2, 2])
	return out

static func _pieces(o: Dictionary) -> Array:
	var w: int = o.w
	var W := w + 2
	var k: float = minf(o.sq.x, o.sq.y)  # pixels a square
	var m := _thin(o.cls, w, o.h)
	var on := PackedInt32Array()
	for i in m.size():
		if m[i] == 1:
			on.append(i)
	# Stubs shorter than most of a square are the thick lines' corners, not walls.
	var chains := []
	for pass_ in 4:
		chains = _chains(m, on, W)
		var cut := 0
		for c in chains:
			if c[0].size() < 0.7 * k and (c[1] == 1) != (c[2] == 1):
				var keep: int = c[0][-1] if c[1] == 1 else c[0][0]
				for p in c[0]:
					if p != keep:
						m[p] = 0
				cut += 1
		if cut == 0:
			break
	# Junctions a few pixels apart are one: lines that short between them go.
	var root := {}
	var find := func(a: int) -> int:
		while root.get(a, a) != a:
			a = root[a]
		return a
	var lines := []
	for c in chains:
		if c[0].size() <= 0.45 * k and c[1] != 1 and c[2] != 1 and c[0][0] != c[0][-1]:
			root[find.call(c[0][0])] = find.call(c[0][-1])
		else:
			lines.append(c)
	var mids := {}  # a junction → [the sum of its pixels, how many]
	for c in chains:
		for e in [c[0][0], c[0][-1]]:
			var r: int = find.call(e)
			if not mids.has(r):
				mids[r] = {}
			mids[r][e] = true
	var spot := {}
	for r in mids:
		var s := Vector2.ZERO
		for e in mids[r]:
			s += _at(e, W)
		spot[r] = s / mids[r].size()
	# How thick each line is drawn, every quarter of a square: most of it is the built walls'.
	var step := maxi(1, int(k / 4.0))
	var widths := []
	var all := PackedFloat32Array()
	for c in lines:
		var ws := PackedFloat32Array()
		for i in range(0, c[0].size(), step):
			var t := -1.0
			if _cls_at(o, c[0][i], W) == RED:
				t = _width(o, c[0], i, W)
				all.append(t)
			ws.append(t)
		widths.append(ws)
	all.sort()
	var usual: float = all[int(all.size() * 0.7)] if all.size() else 0.0
	var raw := []  # [a key, a point (pixels), b key, b point, kind]
	for li in lines.size():
		var c: PackedInt32Array = lines[li][0]
		var kinds := PackedByteArray()
		for i in c.size():
			var x := _cls_at(o, c[i], W)
			if x > BLUE:
				x = RED
			if x == RED and _median(widths[li], i / step) < usual * 0.66:
				x = THIN
			kinds.append(x)
		var runs := _runs(kinds, k)
		for ri in runs.size():
			var r: Array = runs[ri]
			var last: int = runs[ri + 1][1] if ri + 1 < runs.size() else c.size() - 1
			var pts := PackedVector2Array()
			for i in range(r[1], last + 1):
				pts.append(_at(c[i], W))
			var ka = ["p", c[r[1]]]
			var kb = ["p", c[last]]
			if ri == 0:
				ka = ["j", find.call(c[0])]
				pts[0] = spot[ka[1]]
			if ri == runs.size() - 1:
				kb = ["j", find.call(c[-1])]
				pts[pts.size() - 1] = spot[kb[1]]
			var keep := _simple(pts, 0.09 * k)
			for i in keep.size() - 1:
				raw.append([ka if i == 0 else ["p", keep[i]], keep[i], kb if i == keep.size() - 2 else ["p", keep[i + 1]], keep[i + 1], r[0]])
	return _snapped(raw, o)

static func _at(i: int, W: int) -> Vector2:
	return Vector2(i % W - 0.5, i / W - 0.5)

static func _cls_at(o: Dictionary, i: int, W: int) -> int:
	return o.cls[(i / W - 1) * int(o.w) + i % W - 1]

# How wide the red is across a line at its i-th pixel, in squares, measured on the picture itself.
static func _width(o: Dictionary, c: PackedInt32Array, i: int, W: int) -> float:
	var img: Image = o.img
	var d := _at(c[mini(i + 4, c.size() - 1)], W) - _at(c[maxi(i - 4, 0)], W)
	if d == Vector2.ZERO:
		return 0.0
	var f := Vector2(img.get_width() / float(o.w), img.get_height() / float(o.h))
	var p := _at(c[i], W) * f
	var n := (d * f).normalized().orthogonal()
	var per: float = o.sq.x * f.x
	var tot := 0
	for s in [1.0, -1.0]:
		for j in int(per):
			var q := Vector2i(p + n * s * j)
			if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
				break
			var col := img.get_pixelv(q)
			if kind_of(col.r8, col.g8, col.b8) != RED:
				break
			tot += 1
	return tot / per

# The middle of the five widths round place i (one odd spot, a corner post, doesn't count).
static func _median(ws: PackedFloat32Array, i: int) -> float:
	var near := []
	for j in range(maxi(0, i - 3), mini(ws.size(), i + 4)):
		if ws[j] >= 0.0:
			near.append(ws[j])
	near.sort()
	return near[near.size() / 2] if near.size() else INF

# A line's stretches of one kind: [kind, first, last]. A speck of a door or window is wall; a short
# stretch of thick or thin wall is as the wall beside it.
static func _runs(kinds: PackedByteArray, k: float) -> Array:
	var join := func(list: Array) -> Array:
		var out := []
		for r in list:
			if out.size() and out[-1][0] == r[0]:
				out[-1][2] = r[2]
			else:
				out.append(r.duplicate())
		return out
	var runs := []
	for i in kinds.size():
		runs.append([kinds[i], i, i])
	runs = join.call(runs)
	for r in runs:
		if r[0] in [GREEN, BLUE] and r[2] - r[1] < 0.35 * k:
			r[0] = RED
	runs = join.call(runs)
	for i in runs.size():
		if runs[i][0] in [RED, THIN] and runs[i][2] - runs[i][1] < 0.9 * k:
			for j in [i - 1, i + 1]:
				if j >= 0 and j < runs.size() and runs[j][0] in [RED, THIN] and runs[j][2] - runs[j][1] >= 0.9 * k:
					runs[i][0] = runs[j][0]
					break
	return join.call(runs)

# The corners that matter (Douglas and Peucker's way): none left out by more than `eps`.
static func _simple(p: PackedVector2Array, eps: float) -> PackedVector2Array:
	var keep := {0: true, p.size() - 1: true}
	var todo := [[0, p.size() - 1]]
	while todo.size():
		var s: Array = todo.pop_back()
		var a := p[s[0]]
		var b := p[s[1]]
		var L := a.distance_to(b)
		var far := eps
		var at := -1
		for i in range(s[0] + 1, s[1]):
			var d := p[i].distance_to(a) if L < 0.001 else absf((b - a).cross(p[i] - a)) / L
			if d > far:
				far = d
				at = i
		if at >= 0:
			keep[at] = true
			todo.append([s[0], at])
			todo.append([at, s[1]])
	var ks := keep.keys()
	ks.sort()
	var out := PackedVector2Array()
	for i in ks:
		out.append(p[i])
	return out

# Into squares. A corner where a wall running up and down ends goes to the grid's line beside it, and
# one where a level wall ends to the row's; a slanting or round wall stays where it was drawn. The
# corners along one straight wall go to the same line, by where most of it lies: each by itself, one
# halfway between two lines went half to one and half to the other (the user's Tavern, 2026-12-21: a
# straight wall came out bent).
static func _snapped(raw: Array, o: Dictionary) -> Array:
	var sq := func(p: Vector2) -> Vector2: return (p - o.at) / o.sq
	var up := []
	var level := []
	for r in raw:
		var a: Vector2 = sq.call(r[1])
		var b: Vector2 = sq.call(r[3])
		var d := (b - a).abs()
		if d.y > 0.5 and d.x < 0.2 * d.y:
			up.append([r[0], r[2], a.x, b.x, d.y])
		if d.x > 0.5 and d.y < 0.2 * d.x:
			level.append([r[0], r[2], a.y, b.y, d.x])
	# A small jog in the middle of a straight wall joins its two halves.
	for list in [up, level]:
		var on := {}
		for x in list:
			on[x[0]] = true
			on[x[1]] = true
		for r in raw:
			var a: Vector2 = sq.call(r[1])
			var b: Vector2 = sq.call(r[3])
			var d := (b - a).abs()
			if maxf(d.x, d.y) <= 0.5 and on.has(r[0]) and on.has(r[2]):
				list.append([r[0], r[2], a.x if is_same(list, up) else a.y, b.x if is_same(list, up) else b.y, 0.0])
	var xs := _lines(up)
	var ys := _lines(level)
	var place := func(key, p: Vector2) -> Vector2:
		var v: Vector2 = sq.call(p)
		v = Vector2(xs.get(key, snappedf(v.x, 0.01)), ys.get(key, snappedf(v.y, 0.01)))
		return v.clamp(Vector2.ZERO, o.size)
	var out := []
	for r in raw:
		var a: Vector2 = place.call(r[0], r[1])
		var b: Vector2 = place.call(r[2], r[3])
		if a.distance_to(b) < 0.02:
			continue
		var kind: String = {GREEN: "door", BLUE: "window"}.get(r[4], "wall")
		out.append({"a": a, "b": b, "k": kind, "thin": r[4] == THIN, "as": "maybe" if kind == "window" else kind})
	return _posts(_joined(out))

# A fence's posts are as thick as walls: built walls that make up no more than a post, on a thin line,
# go with it, or they're left standing when the thin lines are off (the Tavern's stable yard).
const POST := 1.2  # squares
static func _posts(list: Array) -> Array:
	var at := {}  # a corner → the walls and windows there
	for p in list:
		if p.k != "door":
			for e in [p.a, p.b]:
				if not at.has(e):
					at[e] = []
				at[e].append(p)
	var seen := {}
	for first in list:
		if first.k != "wall" or first.thin or seen.has(first.a):
			continue
		var box := Rect2(first.a, Vector2.ZERO)
		var all := []
		var on_thin := false
		var todo := [first.a]
		while todo.size():
			var e: Vector2 = todo.pop_back()
			if seen.has(e):
				continue
			seen[e] = true
			box = box.expand(e)
			for p in at[e]:
				if p.thin:
					on_thin = true
				else:
					all.append(p)
					todo.append(p.b if p.a == e else p.a)
		if on_thin and maxf(box.size.x, box.size.y) <= POST and all.all(func(p): return p.k == "wall"):
			for p in all:
				p.thin = true
	return list

# Which grid line each corner goes to: {corner: line}. segs: [corner, corner, where the first lies,
# where the second lies, how long], all running one way. Pieces that meet are one wall while they
# all lie within MOST_BEND of each other (a long lean isn't pulled flat); the longest say first.
const MOST_BEND := 0.45
static func _lines(segs: Array) -> Dictionary:
	segs.sort_custom(func(p, q): return p[4] > q[4])
	var of := {}  # a corner → its wall
	for s in segs:
		var mine := {"keys": {}, "lo": minf(s[2], s[3]), "hi": maxf(s[2], s[3]), "sum": (s[2] + s[3]) / 2.0 * s[4], "len": s[4]}
		for key in [s[0], s[1]]:
			var w = of.get(key)
			if w == null:
				mine.keys[key] = true
			elif not is_same(w, mine) and maxf(mine.hi, w.hi) - minf(mine.lo, w.lo) <= MOST_BEND:
				mine.keys.merge(w.keys)
				mine.lo = minf(mine.lo, w.lo)
				mine.hi = maxf(mine.hi, w.hi)
				mine.sum += w.sum
				mine.len += w.len
				for x in w.keys:
					of[x] = mine
		for x in mine.keys:
			of[x] = mine
	var out := {}
	for key in of:
		out[key] = _near(of[key].sum / of[key].len)
	return out

static func _near(v: float) -> float:
	if absf(v - roundf(v)) <= 0.34:
		return roundf(v)
	return roundf(v * 2.0) / 2.0

# Pieces of one straight wall as one, where nothing else meets them.
static func _joined(list: Array) -> Array:
	var again := true
	while again:
		again = false
		var ends := {}
		for i in list.size():
			for e in [list[i].a, list[i].b]:
				if not ends.has(e):
					ends[e] = []
				ends[e].append(i)
		var gone := {}
		for e in ends:
			if ends[e].size() != 2 or ends[e][0] == ends[e][1] or gone.has(ends[e][0]) or gone.has(ends[e][1]):
				continue
			var p: Dictionary = list[ends[e][0]]
			var q: Dictionary = list[ends[e][1]]
			if p.k != "wall" or q.k != "wall" or p.thin != q.thin:
				continue
			var a: Vector2 = p.b if p.a == e else p.a
			var b: Vector2 = q.b if q.a == e else q.a
			if (e - a).normalized().dot((b - e).normalized()) < 0.9999:
				continue
			p.a = a
			p.b = b
			gone[ends[e][1]] = true
			gone[ends[e][0]] = true  # its ends changed: once a round
			q["gone"] = true
			again = true
		list = list.filter(func(x): return not x.has("gone"))
	return list

# ---------- what the DM keeps ----------

# The walls and rooms as core/walls.gd keeps them. thin: the thin lines too. was: the map's rooms
# until now; one in the same place keeps its id, whether it's revealed, and its look.
static func result(rd: Dictionary, thin: bool, was := []) -> Dictionary:
	var walls := []
	var lines := []
	for p in rd.pieces:
		if p.thin and not thin:
			continue
		lines.append([p.a, p.b])
		if p.as != "open":
			walls.append(Walls.make(p.a, p.b, "wall" if p.as == "maybe" else p.as))
	var rooms := []
	for pts in _faces(lines):
		if not _is_floor(rd, pts):
			continue
		var r := Walls.new_room(pts, rooms)
		for old in was:
			if old is Dictionary and _same(Walls.pts_of(old), pts) and not rooms.any(func(x): return x.id == old.id):
				r.id = old.id
				for key in ["shown", "wall_tex"]:
					if old.has(key):
						r[key] = old[key]
				break
		rooms.append(r)
	return {"walls": walls, "rooms": rooms}

static func _same(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if a.size() < 3:
		return false
	var both := 0.0
	for p in Geometry2D.intersect_polygons(a, b):
		both += absf(Walls._area(p))
	return both > 0.8 * maxf(absf(Walls._area(a)), absf(Walls._area(b)))

# Every area the lines close in, as its outline; lines that lead nowhere are left out first.
static func _faces(lines: Array) -> Array:
	var to := {}  # a corner → the corners a line goes to
	for l in lines:
		for d in [[l[0], l[1]], [l[1], l[0]]]:
			if not to.has(d[0]):
				to[d[0]] = {}
			to[d[0]][d[1]] = true
	var ends := to.keys()
	while ends.size():
		var v: Vector2 = ends.pop_back()
		if to.has(v) and to[v].size() < 2:
			for n in to[v]:
				to[n].erase(v)
				ends.append(n)
			to.erase(v)
	var turn := {}  # a corner → its lines in order round it
	for v in to:
		var ns: Array = to[v].keys()
		ns.sort_custom(func(a, b): return (a - v).angle() < (b - v).angle())
		turn[v] = ns
	var out := []
	var seen := {}
	for v in turn:
		for n in turn[v]:
			if seen.has([v, n]):
				continue
			var pts := PackedVector2Array()
			var a: Vector2 = v
			var b: Vector2 = n
			while not seen.has([a, b]):
				seen[[a, b]] = true
				pts.append(a)
				var ns: Array = turn[b]
				var c: Vector2 = ns[(ns.find(a) + ns.size() - 1) % ns.size()]
				a = b
				b = c
			pts = _tidy(pts)
			# Turning the same way each time, an area goes round one way and the outside the other.
			var area := 0.0
			for i in pts.size():
				area += pts[i].cross(pts[(i + 1) % pts.size()]) / 2.0
			if pts.size() >= 3 and pts.size() <= Walls.MOST_PTS and area > 0.9:
				out.append(pts)
	return out

# Without the corners on a straight line, and there-and-back spikes.
static func _tidy(p: PackedVector2Array) -> PackedVector2Array:
	var i := 0
	while p.size() >= 3 and i < p.size():
		var a := p[(i + p.size() - 1) % p.size()]
		var b := p[i]
		var c := p[(i + 1) % p.size()]
		if absf((b - a).normalized().cross((c - b).normalized())) < 0.001:
			p.remove_at(i)
			i = maxi(0, i - 2)
		else:
			i += 1
	return p

# Whether most of an area is floor (rock closed in between rooms isn't a room).
static func _is_floor(rd: Dictionary, pts: PackedVector2Array) -> bool:
	var box := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		box = box.expand(p)
	var step := maxf(0.25, sqrt(box.get_area()) / 40.0)
	var got := 0
	var all := 0
	var y := box.position.y + step / 2.0
	while y < box.end.y:
		var x := box.position.x + step / 2.0
		while x < box.end.x:
			if Geometry2D.is_point_in_polygon(Vector2(x, y), pts):
				var q := Vector2i(Vector2(x, y) * rd.sq + rd.at)
				if q.x >= 0 and q.y >= 0 and q.x < rd.w and q.y < rd.h:
					all += 1
					got += 1 if rd.cls[q.y * int(rd.w) + q.x] == WHITE else 0
			x += step
		y += step
	return all > 0 and got > 0.4 * all
