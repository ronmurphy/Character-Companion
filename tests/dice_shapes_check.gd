# The dice's shapes (core/dice_shapes.gd): every die a true solid with each number once, opposite
# faces adding up as on real dice; the number on top read right; and the turn that makes a recorded
# throw land on the app's number, for every number to every other, laying the shape on itself.
# godot --headless --path . -s res://tests/dice_shapes_check.gd -- OUT_DIR
extends SceneTree

const Shapes := preload("res://core/dice_shapes.gd")
const WANT := {"d4": [4, 4, 3], "d6": [8, 6, 4], "d8": [6, 8, 3], "d10": [12, 10, 4], "d12": [20, 12, 5], "d20": [12, 20, 3]}

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

# A turn that puts direction n on top.
func _up(n: Vector3) -> Basis:
	if n.dot(Vector3.UP) < -0.9999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(n, Vector3.UP))

func _initialize() -> void:
	for kind in Shapes.KINDS:
		var s: Dictionary = Shapes.solid(kind)
		var w: Array = WANT[kind]
		ok("%s: %d corners, %d faces of %d" % [kind, w[0], w[1], w[2]],
			s.v.size() == w[0] and s.faces.size() == w[1] and s.faces.all(func(f): return f.size() == w[2]),
			[s.v.size(), s.faces.size(), s.faces.map(func(f): return f.size())])
		var flat := 0.0
		var out := true
		var ccw := true
		for i in s.faces.size():
			var f: Array = s.faces[i]
			var n: Vector3 = s.normals[i]
			for k in f.size():
				flat = maxf(flat, absf((s.v[f[k]] - s.v[f[0]]).dot(n)))
				var a: Vector3 = s.v[f[k]]
				var b: Vector3 = s.v[f[(k + 1) % f.size()]]
				var c: Vector3 = s.v[f[(k + 2) % f.size()]]
				ccw = ccw and (b - a).cross(c - b).dot(n) > 0.0
			# No corner of the die outside the face: it's a real outside face.
			out = out and s.v.all(func(p): return (p - s.v[f[0]]).dot(n) < 0.001)
		ok("%s: every face flat, on the outside, its corners in order" % kind, flat < 0.001 and out and ccw, [flat, out, ccw])
		var nums: Array = s.nums.duplicate()
		nums.sort()
		ok("%s: each number 1 to %d once" % [kind, Shapes.top(kind)], nums == range(1, Shapes.top(kind) + 1), nums)
		if kind != "d4":
			var sums := []
			for i in s.reads.size():
				for j in s.reads.size():
					if s.reads[i].dot(s.reads[j]) < -0.99:
						sums.append(int(s.nums[i]) + int(s.nums[j]))
			ok("%s: opposite faces add up to %d" % [kind, Shapes.top(kind) + 1],
				sums.size() == s.reads.size() and sums.all(func(x): return x == Shapes.top(kind) + 1), sums)
		var bad := []
		for i in s.reads.size():
			var got: int = Shapes.value_up(kind, Basis(Vector3.UP, 0.7) * _up(s.reads[i]))
			if got != int(s.nums[i]):
				bad.append([s.nums[i], got])
		ok("%s: the number on top read right, all %d" % [kind, s.reads.size()], bad.is_empty(), bad)
		# Way 1: a throw that landed on `got`, shown landing on `want`.
		bad = []
		for i in s.reads.size():
			var body: Basis = Basis(Vector3.UP, 1.9) * _up(s.reads[i])
			for want in range(1, Shapes.top(kind) + 1):
				var r: Basis = Shapes.turn_for(kind, want, int(s.nums[i]))
				var itself: bool = s.v.all(func(p): return s.v.any(func(o): return o.distance_to(r * p) < 0.001))
				if Shapes.value_up(kind, body * r) != want or not itself or absf(r.determinant() - 1.0) > 0.001:
					bad.append([want, s.nums[i]])
		ok("%s: any throw can land on any number, the shape laid on itself" % kind, bad.is_empty(), bad.slice(0, 6))
		var lab: Array = s.labels
		ok("%s: its numbers printed on their faces, upright" % kind,
			lab.size() == (12 if kind == "d4" else s.faces.size()) and lab.all(func(l):
				return absf((l.at - s.v[s.faces[l.face][0]]).dot(l.normal)) < 0.001 and absf(l.up.dot(l.normal)) < 0.001 and absf(l.up.length() - 1.0) < 0.001),
			lab.size())
	ok("no shape for a d7: empty, no crash", Shapes.solid("d7").is_empty() and Shapes.top("d7") == 0 and Shapes.value_up("d7", Basis()) == 0)
	print("dice_shapes_check: %d failed" % failed)
	quit(1 if failed else 0)
