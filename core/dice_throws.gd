# The recorded throws (data/dice_throws.json, made by tools/record_throws.gd), played back: where a
# die is and how it's turned at a moment of a throw, landing on the number asked for. The app has
# already rolled that number; the throw only acts it out (way 1, the user's pick, 2026-12-20).
# Lengths in die sizes; the table is y 0, and a throw ends at 0, 0, having come from the left (-x).
extends RefCounted

const Shapes := preload("res://core/dice_shapes.gd")
const FILE := "res://data/dice_throws.json"
const RATE := 30.0  # pictures a second

static var _all := {}

static func _throws(kind: String) -> Array:
	if _all.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if j is Dictionary:
			for k in j:
				_all[k] = j[k].map(func(x): return {"up": int(x.up), "f": PackedInt32Array(x.f)})
	return _all.get(kind, [])

static func count(kind: String) -> int:
	return _throws(kind).size()

# How long throw i lasts, in seconds.
static func length(kind: String, i: int) -> float:
	var l := _throws(kind)
	return (l[i % l.size()].f.size() / 7 - 1) / RATE if not l.is_empty() else 0.0

# The die at `at` seconds into throw i, `want` on top when it lies still (0: as it was recorded).
static func pose(kind: String, i: int, at: float, want := 0) -> Transform3D:
	var l := _throws(kind)
	if l.is_empty():
		return Transform3D.IDENTITY
	var th: Dictionary = l[i % l.size()]
	var last: int = th.f.size() / 7 - 1
	var x := clampf(at * RATE, 0.0, last)
	var a := int(x)
	var b := mini(a + 1, last)
	var q := _turn(th.f, a).slerp(_turn(th.f, b), x - a)
	var body := Transform3D(Basis(q), _place(th.f, a).lerp(_place(th.f, b), x - a))
	if want > 0 and want != int(th.up):
		body.basis = body.basis * Shapes.turn_for(kind, want, int(th.up))
	return body

static func _place(f: PackedInt32Array, k: int) -> Vector3:
	return Vector3(f[k * 7], f[k * 7 + 1], f[k * 7 + 2]) / 1000.0

static func _turn(f: PackedInt32Array, k: int) -> Quaternion:
	return Quaternion(f[k * 7 + 3], f[k * 7 + 4], f[k * 7 + 5], f[k * 7 + 6]).normalized()
