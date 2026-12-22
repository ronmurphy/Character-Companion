# The dice's shapes, worked out in code (MUST_KNOW.md section 2: our own, no copied models): d4, d6,
# d8, d10, d12, d20. Only the geometry: corners, faces, the numbers and where they're printed, which
# number is on top, and the turn that makes a recorded throw land on the number the app rolled (the
# user, 2026-12-20: "a random number is generated, the dice just 'act it out'"; way 1 of
# mockups/shots/app/dice-3d-options.jpg). ui/ draws them. A d100 is two d10s.
extends RefCounted

const PHI := 1.618033988749895
const KINDS := ["d4", "d6", "d8", "d10", "d12", "d20"]

static var _cache := {}

# {kind, v: corners (Vector3, the farthest 1 from the middle), faces: [corner indexes, counter-
# clockwise seen from outside], normals: one a face, reads: the directions read off (a face's normal;
# a d4's corner, since it lands with a corner up), nums: the number at each of reads,
# labels: [{face, n: the number, at, up, normal}] where each is printed}. Shared: don't change it.
static func solid(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	if not (kind in KINDS):
		return {}
	var v := _corners(kind)
	var far := 0.0
	for p in v:
		far = maxf(far, p.length())
	for i in v.size():
		v[i] = v[i] / far
	var faces := _faces(kind, v)
	var normals := []
	for f in faces:
		var c := _middle(v, f)
		var n: Vector3 = (v[f[1]] - v[f[0]]).cross(v[f[2]] - v[f[0]]).normalized()
		normals.append(n if n.dot(c) > 0.0 else -n)
		_around(v, f, c, normals[-1])
	var s := {"kind": kind, "v": v, "faces": faces, "normals": normals}
	if kind == "d4":
		s["reads"] = v.map(func(p): return p.normalized())
		s["nums"] = [1, 2, 3, 4]
	else:
		s["reads"] = normals
		s["nums"] = _numbers(normals)
	s["labels"] = _labels(s)
	_cache[kind] = s
	return s

# How many numbers it has (20 for a d20); 0 for a kind there's no shape for.
static func top(kind: String) -> int:
	return int(kind.substr(1)) if kind in KINDS else 0

static func _corners(kind: String) -> Array:
	var v := []
	match kind:
		"d4":
			v = [Vector3(1, 1, 1), Vector3(1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, -1, 1)]
		"d6":
			for a in [-1.0, 1.0]:
				for b in [-1.0, 1.0]:
					for c in [-1.0, 1.0]:
						v.append(Vector3(a, b, c))
		"d8":
			for a in [-1.0, 1.0]:
				v.append_array([Vector3(a, 0, 0), Vector3(0, a, 0), Vector3(0, 0, a)])
		"d10":
			# Ten corners round the middle, up and down in turn, and a point at each end. The points'
			# height is what keeps each kite flat: b (1 + cos 36°) / (1 - cos 36°).
			var b := 0.105
			var c36 := cos(PI / 5.0)
			for k in 10:
				v.append(Vector3(cos(k * PI / 5.0), b if k % 2 == 0 else -b, sin(k * PI / 5.0)))
			var a := b * (1.0 + c36) / (1.0 - c36)
			v.append_array([Vector3(0, a, 0), Vector3(0, -a, 0)])
		"d12":
			v = _dodeca()
		"d20":
			v = _icosa()
	return v

static func _icosa() -> Array:
	var v := []
	for a in [-1.0, 1.0]:
		for b in [-PHI, PHI]:
			v.append_array([Vector3(0, a, b), Vector3(a, b, 0), Vector3(b, 0, a)])
	return v

static func _dodeca() -> Array:
	var v := []
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			for c in [-1.0, 1.0]:
				v.append(Vector3(a, b, c))
			v.append_array([Vector3(0, a / PHI, b * PHI), Vector3(a / PHI, b * PHI, 0), Vector3(b * PHI, 0, a / PHI)])
	return v

# The corners of each face: those farthest out along the way it faces (a d20 faces the way a d12's
# corners point, and the other way round). The d10's kites are listed.
static func _faces(kind: String, v: Array) -> Array:
	var ways := []
	match kind:
		"d4":
			ways = v.map(func(p): return -p)
		"d6":
			for ax in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
				ways.append_array([ax, -ax])
		"d8":
			for a in [-1.0, 1.0]:
				for b in [-1.0, 1.0]:
					for c in [-1.0, 1.0]:
						ways.append(Vector3(a, b, c))
		"d10":
			var kites := []
			for k in range(0, 10, 2):
				kites.append([10, k, k + 1, (k + 2) % 10])
				kites.append([11, k + 1, (k + 2) % 10, (k + 3) % 10])
			return kites
		"d12":
			ways = _icosa().map(func(p): return Vector3(p.x, p.z, p.y))  # turned to match: y and z
		"d20":
			ways = _dodeca().map(func(p): return Vector3(p.x, p.z, p.y))
	var faces := []
	for w in ways:
		var best := -INF
		for p in v:
			best = maxf(best, p.dot(w))
		var f := []
		for i in v.size():
			if v[i].dot(w) > best - 0.001:
				f.append(i)
		faces.append(f)
	return faces

static func _middle(v: Array, f: Array) -> Vector3:
	var c := Vector3.ZERO
	for i in f:
		c += v[i]
	return c / f.size()

# A face's corners in order round it, counter-clockwise seen from outside.
static func _around(v: Array, f: Array, c: Vector3, n: Vector3) -> void:
	var ref: Vector3 = (v[f[0]] - c).normalized()
	var side := n.cross(ref)
	var turn := {}
	for i in f:
		var p: Vector3 = v[i] - c
		turn[i] = fposmod(atan2(p.dot(side), p.dot(ref)) + 0.0001, TAU)
	f.sort_custom(func(a, b): return turn[a] < turn[b])

# Opposite faces add up to one more than the die's numbers, as on real dice, the small and the big
# numbers mixed over the die.
static func _numbers(normals: Array) -> Array:
	var count := normals.size()
	var nums := []
	nums.resize(count)
	nums.fill(0)
	var order := range(count)
	order.sort_custom(func(a, b):
		var na: Vector3 = normals[a]
		var nb: Vector3 = normals[b]
		if absf(na.y - nb.y) > 0.01:
			return na.y > nb.y
		return atan2(na.z, na.x) < atan2(nb.z, nb.x))
	var next := 1
	for i in order:
		if nums[i] != 0:
			continue
		var n := next if next % 2 == 1 else count + 1 - next  # 1, 19, 3, 17… round the top half
		nums[i] = n
		for j in count:
			if j != i and (normals[j] as Vector3).dot(normals[i]) < -0.99:
				nums[j] = count + 1 - n
		next += 1
	return nums

# Where the numbers are printed: the middle of each face, its top toward a corner (a d6's toward an
# edge); a d4 has three on each face, one by each corner, so the corner on top reads the same from
# every side.
static func _labels(s: Dictionary) -> Array:
	var out := []
	for fi in s.faces.size():
		var f: Array = s.faces[fi]
		var c := _middle(s.v, f)
		if s.kind == "d4":
			for i in f:
				var to: Vector3 = s.v[i] - c
				out.append({"face": fi, "n": s.nums[i], "at": c + to * 0.5, "up": to.normalized(), "normal": s.normals[fi]})
			continue
		var up: Vector3 = s.v[f[0]] - c
		if s.kind == "d6":
			up = (s.v[f[0]] + s.v[f[1]]) / 2.0 - c
		elif s.kind == "d10":
			up = s.v[10 if 10 in f else 11] - c  # toward the die's point
		out.append({"face": fi, "n": s.nums[fi], "at": c, "up": up.normalized(), "normal": s.normals[fi]})
	return out

# The number on top when the die is turned so (b: its body's turn).
static func value_up(kind: String, b: Basis) -> int:
	var s := solid(kind)
	return int(s.nums[_up_index(s, b)]) if not s.is_empty() else 0

static func _up_index(s: Dictionary, b: Basis) -> int:
	var best := 0
	for i in s.reads.size():
		if (b * s.reads[i]).y > (b * s.reads[best]).y:
			best = i
	return best

# The turn to give the die's picture inside its body, so a throw that landed with `got` on top shows
# `want` there instead. One of the turns that lay the shape exactly on itself, so nothing about the
# throw changes: the same edges touch the table at the same moments.
static func turn_for(kind: String, want: int, got: int) -> Basis:
	var s := solid(kind)
	if s.is_empty() or want == got:
		return Basis.IDENTITY
	var a: int = s.nums.find(want)
	var b: int = s.nums.find(got)
	if a < 0 or b < 0:
		return Basis.IDENTITY
	var from := _frame(s.reads[a], s.v[_beside(s, a)[0]])
	for q in _beside(s, b):
		var r := _frame(s.reads[b], s.v[q]) * from.transposed()
		if _onto_itself(s, r):
			return r
	return Basis.IDENTITY

# The corners next to what's read: a face's own; for a d4's corner, the other three.
static func _beside(s: Dictionary, i: int) -> Array:
	if s.kind == "d4":
		return range(4).filter(func(k): return k != i)
	return s.faces[i]

static func _frame(n: Vector3, p: Vector3) -> Basis:
	var x := (p - n * p.dot(n)).normalized()
	return Basis(x, n, x.cross(n))

static func _onto_itself(s: Dictionary, r: Basis) -> bool:
	for p in s.v:
		var q: Vector3 = r * p
		if not s.v.any(func(o): return o.distance_to(q) < 0.001):
			return false
	return true
