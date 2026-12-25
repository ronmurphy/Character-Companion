# Are the dice fair? (the user, 2026-12-07, after a Hellish Rebuke rolled 10, 10, 10.) The app rolls
# with Godot's randi_range, which is PCG32 (pcg-random.org), seeded fresh on every start. This rolls
# a lot of every die through the app's own roll() and fails if any is lopsided, stuck, or off.
#   godot --headless --path . -s res://tests/dice_check.gd
# A fair die fails a check here about once in 10,000 runs (the limits are set that wide), so a
# failure means look, and run it again.
extends SceneTree

const Play := preload("res://core/play.gd")

var fails := 0

func ok(name: String, cond: bool, got = "") -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

# Chi-square limits at p = 0.0001 for (faces − 1) degrees of freedom.
const CHI_MAX := {4: 21.1, 6: 25.7, 8: 29.9, 10: 33.7, 12: 37.3, 20: 50.8, 100: 160.0}

func _initialize() -> void:
	for faces in [4, 6, 8, 10, 12, 20, 100]:
		var n: int = faces * 5000
		var cnt := {}
		for i in n:
			var r := int(Play.roll("1d%d" % faces).total)
			cnt[r] = cnt.get(r, 0) + 1
		var bad: Array = cnt.keys().filter(func(k): return k < 1 or k > faces)
		ok("d%d: only 1 to %d" % [faces, faces], bad.is_empty() and cnt.size() == faces, cnt.keys())
		var chi := 0.0
		for k in range(1, faces + 1):
			chi += pow(cnt.get(k, 0) - 5000.0, 2) / 5000.0
		ok("d%d: every face as often (chi-square %.1f < %.1f)" % [faces, chi, CHI_MAX[faces]], chi < CHI_MAX[faces], cnt)
	# Rolls don't follow each other: a d20 isn't more likely to repeat (or not) than 1 in 20.
	var same := 0
	var last := 0
	var n := 200000
	for i in n:
		var r := randi_range(1, 20)
		if r == last:
			same += 1
		last = r
	ok("d20: the same face twice running about 1 in 20 (%d of %d)" % [same, n], absf(same - n / 20.0) < 4.0 * sqrt(n * 0.05 * 0.95), same)
	# The rare ones happen as often as they should: 3d10 = 30 is 1 in 1000.
	var tens := 0
	for i in 200000:
		if int(Play.roll("3d10").total) == 30:
			tens += 1
	ok("3d10 = 30 about 1 in 1000 (%d in 200,000; ~200)" % tens, tens > 140 and tens < 260, tens)
	# Each start is seeded fresh: two new generators don't roll the same. A millisecond apart: Godot seeds
	# from the clock's microseconds, so two in the same one are alike (it failed the suite once, 2026-12-25).
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.randomize()
	OS.delay_msec(1)
	b.randomize()
	var seq_a := []
	var seq_b := []
	for i in 10:
		seq_a.append(a.randi_range(1, 20))
		seq_b.append(b.randi_range(1, 20))
	ok("two fresh seeds roll differently", seq_a != seq_b, [seq_a, seq_b])
	print("%d failed" % fails)
	quit(1 if fails else 0)
