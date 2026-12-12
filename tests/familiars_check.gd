# Familiar sprite strips and drawing API (ui/familiars.gd, art/familiars/*.png).
# Checks that every Find Familiar form draws cleanly (facing right and left, with and without a
# carried note, across phases) and that every packed sprite strip has valid 4-frame geometry and
# transparent corners.
extends SceneTree

const Fam := preload("res://ui/familiars.gd")
const Net := preload("res://core/table_net.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		_fails += 1

func _run() -> void:
	for kind in Net.FAMILIARS:
		ok("%s painted sprite strip is loaded" % kind, Fam.has_sheet(kind), kind)
		ok("%s has sprite metadata in SHEETS" % kind, Fam.SHEETS.has(kind), Fam.SHEETS.keys())
		var cp := Fam.carry_point(kind)
		ok("%s carry_point is finite" % kind, is_finite(cp.x) and is_finite(cp.y), cp)
		ok("%s article starts with a/an" % kind, Fam.a(kind).begins_with("a ") or Fam.a(kind).begins_with("an "), Fam.a(kind))
		if Fam.has_sheet(kind):
			var tex: Texture2D = Fam._sheet(kind)
			var n: int = int(Fam.SHEETS[kind].frames)
			var w := tex.get_width()
			var h := tex.get_height()
			ok("%s strip is %d square frames (%dx%d)" % [kind, n, w, h], w == h * n and h >= 128, [w, h, n])
			var img := tex.get_image()
			ok("%s strip has transparent corner pixels" % kind,
				img != null and img.get_pixel(0, 0).a < 0.02 and img.get_pixel(w - 1, 0).a < 0.02,
				[img.get_pixel(0, 0).a if img else -1, img.get_pixel(w - 1, 0).a if img else -1])

	# Exercise live CanvasItem drawing for all 6 forms (right/left, carry/no-carry, multiple phases).
	var drew := {"count": 0}
	var c := Control.new()
	c.size = Vector2(800, 600)
	c.draw.connect(func():
		for i in Net.FAMILIARS.size():
			var kind: String = Net.FAMILIARS[i]
			for ph in [-0.1, 0.0, 0.12, 0.35, 0.72, 1.4]:
				Fam.draw(c, kind, Vector2(200, 200), 64.0, ph, false, true)
				Fam.draw(c, kind, Vector2(500, 200), 64.0, ph, true, false)
				drew.count += 2)
	root.add_child(c)
	c.queue_redraw()
	for _i in 3:
		await process_frame
	ok("all 6 familiars drew cleanly in both directions across phases", drew.count == Net.FAMILIARS.size() * 12, drew.count)

	# Frog frame index tracks the hop arc (crouched when sitting, airborne frames when hopping).
	var f_sit := Fam._frame_index("frog", 0.5 / 1.4 + 0.25, 4, 5.6)
	var f_launch := Fam._frame_index("frog", 0.05 / 1.4, 4, 5.6)
	var f_apex := Fam._frame_index("frog", 0.30 / 1.4, 4, 5.6)
	var f_land := Fam._frame_index("frog", 0.52 / 1.4, 4, 5.6)
	ok("frog frames follow hop arc [0, 1, 2, 3]", [f_sit, f_launch, f_apex, f_land] == [0, 1, 2, 3],
		[f_sit, f_launch, f_apex, f_land])

	quit(1 if _fails else 0)
