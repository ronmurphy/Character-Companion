# The recorded throws (data/dice_throws.json, core/dice_throws.gd): enough for each die, none too
# short or long, each played with every number on top at its end, lying flat on the table at 0, 0,
# never under it and never jumping.
# godot --headless --path . -s res://tests/dice_throws_check.gd -- OUT_DIR
extends SceneTree

const Shapes := preload("res://core/dice_shapes.gd")
const Throws := preload("res://core/dice_throws.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _low(s: Dictionary, x: Transform3D) -> float:
	var low := INF
	for p in s.v:
		low = minf(low, (x * p).y)
	return low

func _initialize() -> void:
	for kind in Shapes.KINDS:
		var s: Dictionary = Shapes.solid(kind)
		var n: int = Throws.count(kind)
		var secs := range(n).map(func(i): return Throws.length(kind, i))
		ok("%s: 12 throws of 1 to 2.4 seconds" % kind, n == 12 and secs.all(func(x): return x >= 1.0 and x <= 2.4), secs)
		var wrong := []
		var off := []
		var under := 0.0
		var step := 0.0
		var turn := 0.0
		for i in n:
			var end: float = Throws.length(kind, i)
			for want in range(1, Shapes.top(kind) + 1):
				var x: Transform3D = Throws.pose(kind, i, end + 1.0, want)
				if Shapes.value_up(kind, x.basis) != want:
					wrong.append([i, want])
				var up: Vector3 = x.basis * s.reads[s.nums.find(want)]
				if up.y < 0.9999 or absf(_low(s, x)) > 0.005 or Vector2(x.origin.x, x.origin.z).length() > 0.002:
					off.append([i, want, up.y, _low(s, x), x.origin])
			var before: Transform3D = Throws.pose(kind, i, 0.0, 1)
			for k in range(1, int(end * 60.0) + 1):  # as a 60 Hz screen shows it
				var x: Transform3D = Throws.pose(kind, i, k / 60.0, 1)
				under = minf(under, _low(s, x))
				step = maxf(step, x.origin.distance_to(before.origin))
				turn = maxf(turn, x.basis.get_rotation_quaternion().angle_to(before.basis.get_rotation_quaternion()))
				before = x
		ok("%s: every throw ends on every number asked for" % kind, wrong.is_empty(), wrong.slice(0, 6))
		ok("%s: flat on the table, at 0, 0" % kind, off.is_empty(), off.slice(0, 3))
		ok("%s: never far under the table on the way (a tenth of a die)" % kind, under > -0.1, under)
		ok("%s: no jump between two pictures" % kind, step < 0.45 and turn < 0.75, [step, turn])
		var from: Vector3 = Throws.pose(kind, 0, 0.0).origin
		ok("%s: comes from the left, from above" % kind, from.x < -2.0 and from.y > 2.0, from)
	ok("no throws of a d7: no crash", Throws.count("d7") == 0 and Throws.length("d7", 3) == 0.0 and Throws.pose("d7", 0, 1.0, 3) == Transform3D.IDENTITY)
	print("dice_throws_check: %d failed" % failed)
	quit(1 if failed else 0)
