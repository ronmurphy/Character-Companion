# Records the dice's throws (data/dice_throws.json, played by core/dice_throws.gd): our own shapes
# (core/dice_shapes.gd) thrown with Godot's physics onto a table, each die's place and turn 30 times
# a second until it lies still. The app plays one and turns the die inside it, so it lands on the
# number the app rolled (way 1, the user's pick, 2026-12-20). Lengths in die sizes (its farthest
# corner 1 from the middle); every throw ends at 0, 0, having come from the left (-x).
# Kept: throws that end flat within SHORT..LONG seconds; PER_DIE of them, on different numbers first.
# godot --headless --fixed-fps 240 --path . -s res://tools/record_throws.gd -- OUT.json
extends SceneTree

const Shapes := preload("res://core/dice_shapes.gd")
const PER_DIE := 12
const TRIES := 60
const SHORT := 1.1
const LONG := 2.3
const TICKS := 240  # physics steps a second; every 8th is kept (30 a second)
const DRAG := {"d12": 2.6, "d20": 3.2}  # the rounder two roll on and on otherwise
const APART := 100.0  # between the dice thrown together, so none meet

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("record_throws: say where to write (OUT.json)")
		quit(1)
		return
	Engine.physics_ticks_per_second = TICKS
	var floor_ := StaticBody3D.new()
	var plane := CollisionShape3D.new()
	plane.shape = WorldBoundaryShape3D.new()
	floor_.add_child(plane)
	floor_.physics_material_override = _stuff(0.0)  # Godot adds the two bounces up
	root.add_child(floor_)
	var out := {}
	for kind in Shapes.KINDS:
		var kept := await _throws(kind)
		out[kind] = kept
		print("%s: %d kept, %s s, on %s" % [kind, kept.size(), kept.map(func(k): return snappedf((k.f.size() / 7 - 1) / 30.0, 0.1)), kept.map(func(k): return k.up)])
		if kept.size() < PER_DIE:
			print("record_throws: too few good throws of the %s" % kind)
			quit(1)
			return
	var fa := FileAccess.open(args[0], FileAccess.WRITE)
	fa.store_string(JSON.stringify(out))
	fa.close()
	print("record_throws: wrote %s" % args[0])
	quit(0)

func _stuff(bounce: float) -> PhysicsMaterial:
	var m := PhysicsMaterial.new()
	m.friction = 0.75
	m.bounce = bounce
	return m

func _throws(kind: String) -> Array:
	var s := Shapes.solid(kind)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("throws " + kind)
	var bodies := []
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array(s.v)
	for i in TRIES:
		var b := RigidBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = shape
		b.add_child(cs)
		b.physics_material_override = _stuff(0.38)
		b.gravity_scale = 34.0 / 9.8  # a small thing close up falls fast
		b.can_sleep = false
		b.continuous_cd = true
		b.angular_damp = DRAG.get(kind, 1.1)
		b.linear_damp = 0.25
		b.position = Vector3(0, rng.randf_range(3.0, 4.5), i * APART)
		b.basis = Basis(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf() * TAU)
		b.linear_velocity = Vector3(rng.randf_range(7.0, 11.0), rng.randf_range(-3.0, 2.0), rng.randf_range(-1.5, 1.5))
		b.angular_velocity = Vector3(rng.randf_range(-6, 6), rng.randf_range(-6, 6), rng.randf_range(-20, -10))
		root.add_child(b)
		bodies.append(b)
	var frames := []  # one list a die: its transforms, every second tick
	var still := []
	for i in TRIES:
		frames.append([])
		still.append(-1)
	for tick in int((LONG + 0.7) * TICKS):
		await physics_frame
		if tick % 8 != 0:
			continue
		for i in TRIES:
			var b: RigidBody3D = bodies[i]
			var x := b.transform
			var was: Transform3D = frames[i][-1] if not frames[i].is_empty() else Transform3D.IDENTITY
			frames[i].append(x)
			# Still: hardly moved or turned since the last picture (its speed is never quite 0).
			if x.origin.distance_to(was.origin) > 0.012 or x.basis.get_rotation_quaternion().angle_to(was.basis.get_rotation_quaternion()) > 0.02:
				still[i] = -1
			elif still[i] < 0:
				still[i] = frames[i].size() - 1
	for b in bodies:
		b.queue_free()
	var good := []
	var why := {"moving": 0, "short": 0, "long": 0, "leaning": 0}  # why the others weren't kept
	for i in TRIES:
		var secs: float = still[i] / 30.0
		if still[i] < 0:
			why.moving += 1
		elif secs < SHORT:
			why.short += 1
		elif secs > LONG:
			why.long += 1
		else:
			var k := _keep(s, frames[i].slice(0, still[i] + 1))
			if k.is_empty():
				why.leaning += 1
			else:
				good.append(k)
	print("%s: %d good of %d %s, still at %s" % [kind, good.size(), TRIES, why, still.slice(0, 12).map(func(x): return snappedf(x / 30.0, 0.01))])
	# Different numbers on top first, then whatever's left.
	var kept := []
	var seen := {}
	for pass_ in 2:
		for g in good:
			if kept.size() < PER_DIE and not (g in kept) and (pass_ == 1 or not seen.has(g.up)):
				seen[g.up] = true
				kept.append(g)
	return kept

# One throw as whole numbers (thousandths): x y z, then the turn's x y z w, for each picture. Its end
# is made exactly flat and moved to 0, 0; the last few pictures ease into that, so nothing jumps.
func _keep(s: Dictionary, fr: Array) -> Dictionary:
	var last: Transform3D = fr[-1]
	var up: int = Shapes.value_up(s.kind, last.basis)
	var dir: Vector3 = s.reads[s.nums.find(up)]
	var now: Vector3 = last.basis * dir
	if now.y < 0.995:
		return {}  # leaning
	var fix := Quaternion(now.normalized(), Vector3.UP)
	var flat := Basis(fix) * last.basis
	var low := INF
	for p in s.v:
		low = minf(low, (flat * p).y)
	var end := Vector3(last.origin.x, -low, last.origin.z)
	var nums := []
	var n := fr.size()
	var before := Quaternion.IDENTITY
	for i in n:
		var x: Transform3D = fr[i]
		var w := clampf((i - (n - 9)) / 8.0, 0.0, 1.0)
		var o := x.origin.lerp(end, w) - Vector3(end.x, 0, end.z)
		var q := (Quaternion.IDENTITY.slerp(fix, w) * x.basis.get_rotation_quaternion()).normalized()
		if i > 0 and q.dot(before) < 0.0:
			q = -q  # the short way round between two pictures
		before = q
		for a in [o.x, o.y, o.z, q.x, q.y, q.z, q.w]:
			nums.append(roundi(a * 1000.0))
	return {"up": up, "f": nums}
