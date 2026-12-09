# The familiars that carry notes (core/table_net.gd send_note; ui/familiar_note.gd flies them),
# our own drawings in code (the user, 2026-12-09: "your drawings but with more detail"): a raven, an
# owl and a bat fly; a cat and a rat walk, a frog hops. All six are forms of the free rules' Find
# Familiar. Drawn facing right in units of s (half a body length, in pixels); ph is the time in
# seconds, for the wings and legs; flip faces left. A thin warm rim keeps them clear on a dark screen.
extends RefCounted

const RIM := Color(0.95, 0.86, 0.68, 0.9)
const PARCH := Color(0.925, 0.87, 0.737)
const SEAL := Color(0.57, 0.13, 0.12)

static func flies(kind: String) -> bool:
	return kind in ["raven", "owl", "bat"]

# "a raven", "an owl".
static func a(kind: String) -> String:
	return ("an " if kind.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a ") + kind

# Where it holds the note (its beak, mouth or feet), in its own units.
static func carry_point(kind: String) -> Vector2:
	match kind:
		"raven": return Vector2(0.9, -0.02)
		"owl": return Vector2(0.0, 0.32)
		"bat": return Vector2(0.0, 0.2)
		"cat": return Vector2(0.74, -0.06)
		"rat": return Vector2(0.64, 0.06)
		"frog": return Vector2(0.5, -0.04)
	return Vector2.ZERO

static func draw(c: CanvasItem, kind: String, at: Vector2, s: float, ph: float, flip := false, carry := true) -> void:
	var f := _Pen.new(c, at, s, flip)
	match kind:
		"raven": _raven(f, ph)
		"owl": _owl(f, ph)
		"bat": _bat(f, ph)
		"cat": _cat(f, ph)
		"rat": _rat(f, ph)
		"frog": _frog(f, ph)
	if carry:
		var cp := carry_point(kind)
		if kind == "frog":
			cp.y += _frog_lift(ph)
		folded_note(c, f.p(cp), s * 0.26, -0.25 if not flip else 0.25)

# The folded note (sealed), also falling on its own once dropped.
static func folded_note(c: CanvasItem, at: Vector2, w: float, rot: float) -> void:
	var h := w * 0.66
	var pts := PackedVector2Array()
	for v in [Vector2(-w / 2, -h / 2), Vector2(w / 2, -h / 2), Vector2(w / 2, h / 2), Vector2(-w / 2, h / 2)]:
		pts.append(at + v.rotated(rot))
	c.draw_colored_polygon(pts, PARCH)
	pts.append(pts[0])
	c.draw_polyline(pts, Color(0.55, 0.43, 0.28), maxf(1.0, w * 0.04), true)
	c.draw_line(at + Vector2(-w / 2, -h * 0.1).rotated(rot), at + Vector2(w / 2, -h * 0.1).rotated(rot), Color(0.7, 0.58, 0.4), maxf(1.0, w * 0.03))
	c.draw_circle(at + Vector2(0, h * 0.08).rotated(rot), w * 0.13, SEAL)

# ---------- drawing in the familiar's own units ----------

class _Pen:
	var c: CanvasItem
	var at: Vector2
	var s: float
	var flip: bool
	var lw: float
	func _init(c_: CanvasItem, at_: Vector2, s_: float, flip_: bool) -> void:
		c = c_
		at = at_
		s = s_
		flip = flip_
		lw = maxf(1.0, s * 0.022)
	func p(v: Vector2) -> Vector2:
		return at + Vector2(-v.x if flip else v.x, v.y) * s
	func pts(list: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for v in list:
			out.append(p(v))
		return out
	func poly(list: Array, col: Color, rim := true) -> void:
		var pp := pts(list)
		c.draw_colored_polygon(pp, col)
		if rim:
			pp.append(pp[0])
			c.draw_polyline(pp, RIM, lw, true)
	func ell(cen: Vector2, rx: float, ry: float, col: Color, rot := 0.0, rim := true) -> void:
		var list := []
		for i in 28:
			var a := TAU * i / 28.0
			list.append(cen + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
		poly(list, col, rim)
	func dot(cen: Vector2, r: float, col: Color) -> void:
		c.draw_circle(p(cen), r * s, col)
	func line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
		c.draw_line(p(a), p(b), col, maxf(1.0, w * s), true)
	func curve(list: Array, col: Color, w: float) -> void:
		c.draw_polyline(pts(list), col, maxf(1.0, w * s), true)
	# A wing drawn pointing up from its root, flapped: the span squashed by f (1 up, -1 down),
	# never quite flat (no zero-area shape).
	func wing(root: Vector2, shape: Array, f: float, col: Color, bars := [], bar_col := Color.BLACK) -> void:
		var k := signf(f) * maxf(absf(f), 0.18) if f != 0.0 else 0.18
		var list := []
		for v in shape:
			list.append(root + Vector2(v.x, v.y * k))
		poly(list, col)
		for b in bars:
			line(root + Vector2(b[0].x, b[0].y * k), root + Vector2(b[1].x, b[1].y * k), bar_col, 0.025)
	func eye(cen: Vector2, r: float, iris: Color, pupil := 0.55) -> void:
		dot(cen, r, iris)
		dot(cen + Vector2(0.004, 0), r * pupil, Color(0.05, 0.04, 0.04))
		dot(cen + Vector2(-r * 0.3, -r * 0.35), r * 0.3, Color(1, 1, 1, 0.9))

static func _raven(f: _Pen, ph: float) -> void:
	var flap := sin(ph * TAU * 2.6)
	var black := Color(0.21, 0.23, 0.31)  # slate blue-black, light enough: a black bird vanishes on a dark screen
	var sheen := Color(0.42, 0.48, 0.66)
	var shape := [Vector2(0.22, 0), Vector2(0.2, -0.32), Vector2(0.08, -0.6), Vector2(-0.06, -0.84), Vector2(-0.12, -0.66),
		Vector2(-0.19, -0.82), Vector2(-0.24, -0.62), Vector2(-0.31, -0.76), Vector2(-0.35, -0.55), Vector2(-0.43, -0.64),
		Vector2(-0.43, -0.42), Vector2(-0.37, -0.2), Vector2(-0.26, 0)]
	f.wing(Vector2(0.08, -0.08), shape, flap * 0.75, Color(0.15, 0.16, 0.22))  # the far wing
	f.poly([Vector2(-0.42, -0.06), Vector2(-0.92, -0.2), Vector2(-1.0, -0.08), Vector2(-0.93, 0.0), Vector2(-1.0, 0.1),
		Vector2(-0.9, 0.19), Vector2(-0.42, 0.1)], black)
	f.ell(Vector2(0, 0), 0.52, 0.17, black, -0.06)
	f.ell(Vector2(-0.06, -0.06), 0.34, 0.05, sheen, -0.06, false)
	f.line(Vector2(0.0, 0.15), Vector2(-0.12, 0.27), Color(0.25, 0.25, 0.28), 0.03)
	f.line(Vector2(0.08, 0.15), Vector2(-0.04, 0.27), Color(0.25, 0.25, 0.28), 0.03)
	f.poly([Vector2(0.44, 0.02), Vector2(0.37, 0.14), Vector2(0.52, 0.06)], black, false)  # throat hackles
	f.ell(Vector2(0.5, -0.1), 0.17, 0.16, black)
	f.ell(Vector2(0.47, -0.17), 0.09, 0.04, sheen, -0.3, false)  # light on the crown
	f.poly([Vector2(0.6, -0.16), Vector2(0.95, -0.07), Vector2(0.9, -0.02), Vector2(0.62, -0.01)], Color(0.16, 0.15, 0.16))
	f.line(Vector2(0.64, -0.08), Vector2(0.9, -0.05), Color(0.32, 0.3, 0.3), 0.012)
	f.eye(Vector2(0.55, -0.14), 0.038, Color(0.55, 0.38, 0.16))
	f.wing(Vector2(0.0, -0.06), shape, flap, black, [[Vector2(-0.1, -0.2), Vector2(-0.2, -0.6)], [Vector2(0.02, -0.2), Vector2(-0.04, -0.66)],
		[Vector2(-0.22, -0.18), Vector2(-0.33, -0.55)], [Vector2(0.12, -0.18), Vector2(0.06, -0.5)]], sheen)

static func _owl(f: _Pen, ph: float) -> void:
	var flap := sin(ph * TAU * 2.0)
	var brown := Color(0.55, 0.4, 0.26)
	var dark := Color(0.36, 0.25, 0.15)
	var cream := Color(0.88, 0.8, 0.64)
	var shape := [Vector2(0.26, 0), Vector2(0.26, -0.3), Vector2(0.16, -0.58), Vector2(0.0, -0.78), Vector2(-0.16, -0.84),
		Vector2(-0.24, -0.72), Vector2(-0.33, -0.76), Vector2(-0.38, -0.6), Vector2(-0.46, -0.58), Vector2(-0.46, -0.36),
		Vector2(-0.4, -0.14), Vector2(-0.3, 0)]
	var bars := [[Vector2(0.16, -0.25), Vector2(-0.36, -0.25)], [Vector2(0.12, -0.45), Vector2(-0.4, -0.45)], [Vector2(0.04, -0.63), Vector2(-0.34, -0.63)]]
	f.wing(Vector2(0.06, -0.1), shape, flap * 0.75, dark)
	f.poly([Vector2(-0.36, -0.06), Vector2(-0.72, -0.12), Vector2(-0.75, 0.1), Vector2(-0.36, 0.12)], brown)
	f.line(Vector2(-0.5, -0.08), Vector2(-0.52, 0.1), dark, 0.03)
	f.line(Vector2(-0.62, -0.1), Vector2(-0.64, 0.1), dark, 0.03)
	f.ell(Vector2(0, 0), 0.42, 0.25, brown)
	f.ell(Vector2(0.06, 0.09), 0.3, 0.13, cream, 0, false)
	for sp in [Vector2(-0.08, 0.08), Vector2(0.06, 0.12), Vector2(0.2, 0.06), Vector2(0.12, 0.0), Vector2(-0.02, 0.15), Vector2(0.24, 0.14)]:
		f.dot(sp, 0.018, dark)
	f.line(Vector2(0.0, 0.24), Vector2(-0.02, 0.32), Color(0.7, 0.6, 0.3), 0.03)  # talons, holding the note
	f.line(Vector2(0.06, 0.24), Vector2(0.06, 0.32), Color(0.7, 0.6, 0.3), 0.03)
	f.poly([Vector2(0.3, -0.3), Vector2(0.27, -0.5), Vector2(0.4, -0.34)], dark)
	f.poly([Vector2(0.52, -0.36), Vector2(0.58, -0.52), Vector2(0.62, -0.32)], dark)
	f.ell(Vector2(0.44, -0.14), 0.26, 0.24, brown)
	f.ell(Vector2(0.5, -0.12), 0.2, 0.18, cream, 0, false)
	f.eye(Vector2(0.42, -0.16), 0.068, Color(1.0, 0.72, 0.18), 0.5)
	f.eye(Vector2(0.6, -0.16), 0.068, Color(1.0, 0.72, 0.18), 0.5)
	f.poly([Vector2(0.5, -0.1), Vector2(0.55, -0.1), Vector2(0.52, 0.0)], Color(0.42, 0.38, 0.3), false)
	f.wing(Vector2(-0.02, -0.08), shape, flap, brown, bars, dark)

static func _bat(f: _Pen, ph: float) -> void:
	var flap := sin(ph * TAU * 4.0)
	var fur := Color(0.24, 0.18, 0.21)
	var skin := Color(0.4, 0.28, 0.33, 0.95)
	var bone := Color(0.17, 0.12, 0.15)
	var shape := [Vector2(0.14, 0), Vector2(0.06, -0.46), Vector2(-0.04, -0.92), Vector2(-0.15, -0.7), Vector2(-0.3, -0.86),
		Vector2(-0.36, -0.62), Vector2(-0.52, -0.66), Vector2(-0.44, -0.4), Vector2(-0.58, -0.34), Vector2(-0.36, -0.14), Vector2(-0.22, 0)]
	var bones := [[Vector2(0.06, -0.46), Vector2(-0.04, -0.92)], [Vector2(0.06, -0.46), Vector2(-0.3, -0.86)],
		[Vector2(0.06, -0.46), Vector2(-0.52, -0.66)], [Vector2(0.06, -0.46), Vector2(-0.58, -0.34)], [Vector2(0.14, 0), Vector2(0.06, -0.46)]]
	f.wing(Vector2(0.06, -0.04), shape, flap * 0.8, Color(0.3, 0.2, 0.25, 0.95))
	f.ell(Vector2(0, 0), 0.3, 0.14, fur)
	f.line(Vector2(-0.26, 0.04), Vector2(-0.36, 0.12), bone, 0.03)
	f.poly([Vector2(0.24, -0.14), Vector2(0.2, -0.4), Vector2(0.34, -0.16)], fur)
	f.poly([Vector2(0.33, -0.16), Vector2(0.4, -0.38), Vector2(0.44, -0.13)], fur)
	f.poly([Vector2(0.26, -0.18), Vector2(0.24, -0.33), Vector2(0.31, -0.18)], Color(0.6, 0.4, 0.45), false)
	f.ell(Vector2(0.32, -0.06), 0.14, 0.12, fur)
	f.dot(Vector2(0.45, -0.06), 0.025, Color(0.75, 0.5, 0.55))
	f.eye(Vector2(0.37, -0.09), 0.026, Color(0.95, 0.4, 0.2))
	f.poly([Vector2(0.39, 0.03), Vector2(0.41, 0.09), Vector2(0.43, 0.03)], Color(1, 1, 1), false)
	f.wing(Vector2(0.0, -0.04), shape, flap, skin, bones, bone)

static func _legs(f: _Pen, hips: Array, w: float, len_: float, col: Color, foot: Color, stride: float, lift: float, width: float) -> void:
	for h in hips:
		var a: float = w + h[1]
		var footp := Vector2(h[0].x + stride * sin(a), h[0].y + len_ - maxf(0.0, cos(a)) * lift)
		f.line(h[0], footp, col, width)
		f.dot(footp, width * 0.6, foot)

static func _cat(f: _Pen, ph: float) -> void:
	var w := ph * TAU * 2.2
	var fur := Color(0.86, 0.55, 0.24)
	var stripe := Color(0.6, 0.33, 0.12)
	var far := Color(0.68, 0.42, 0.18)
	var belly := Color(0.96, 0.82, 0.62)
	var bob := 0.015 * sin(2 * w)
	_legs(f, [[Vector2(-0.3, 0.08 + bob), PI], [Vector2(0.3, 0.08 + bob), 0.0]], w, 0.38, far, far, 0.1, 0.07, 0.085)
	var sway := 0.06 * sin(w * 0.5)
	var tail := []
	for i in 12:
		var tt := i / 11.0
		tail.append(Vector2(-0.46 - 0.3 * tt + 0.08 * tt * tt, -0.02 - 0.62 * tt + 0.1 * tt * tt * tt) + Vector2(sway * tt * tt, 0))
	f.curve(tail, RIM, 0.11)
	f.curve(tail, fur, 0.08)
	f.ell(Vector2(0, bob), 0.48, 0.2, fur)
	f.ell(Vector2(0.02, 0.1 + bob), 0.34, 0.08, belly, 0, false)
	for sx in [-0.28, -0.12, 0.04, 0.2]:
		f.curve([Vector2(sx - 0.03, -0.18 + bob), Vector2(sx + 0.02, -0.08 + bob), Vector2(sx, 0.0 + bob)], stripe, 0.035)
	_legs(f, [[Vector2(-0.22, 0.08 + bob), 0.0], [Vector2(0.38, 0.08 + bob), PI]], w, 0.38, fur, belly, 0.1, 0.07, 0.09)
	var hd := Vector2(0.54, -0.2 + bob)
	f.poly([hd + Vector2(-0.12, -0.1), hd + Vector2(-0.1, -0.3), hd + Vector2(0.0, -0.13)], fur)
	f.poly([hd + Vector2(0.04, -0.13), hd + Vector2(0.1, -0.31), hd + Vector2(0.15, -0.09)], fur)
	f.poly([hd + Vector2(-0.09, -0.13), hd + Vector2(-0.085, -0.24), hd + Vector2(-0.03, -0.14)], Color(0.92, 0.6, 0.6), false)
	f.ell(hd, 0.18, 0.16, fur)
	f.curve([hd + Vector2(-0.1, -0.12), hd + Vector2(-0.02, -0.06)], stripe, 0.025)
	f.curve([hd + Vector2(0.0, -0.15), hd + Vector2(0.03, -0.08)], stripe, 0.025)
	f.ell(hd + Vector2(0.11, 0.07), 0.08, 0.055, belly, 0, false)
	f.poly([hd + Vector2(0.15, 0.03), hd + Vector2(0.19, 0.03), hd + Vector2(0.17, 0.06)], Color(0.9, 0.5, 0.55), false)
	f.ell(hd + Vector2(0.07, -0.02), 0.04, 0.028, Color(0.55, 0.85, 0.35), 0, false)
	f.line(hd + Vector2(0.07, -0.045), hd + Vector2(0.07, 0.005), Color(0.05, 0.05, 0.05), 0.012)
	for k in 3:
		f.line(hd + Vector2(0.17, 0.07), hd + Vector2(0.36, 0.02 + k * 0.05), Color(1, 1, 1, 0.75), 0.008)

static func _rat(f: _Pen, ph: float) -> void:
	var w := ph * TAU * 4.5
	var fur := Color(0.52, 0.46, 0.42)
	var belly := Color(0.78, 0.7, 0.64)
	var pink := Color(0.9, 0.62, 0.62)
	var tail := []
	for i in 14:
		var tt := i / 13.0
		tail.append(Vector2(-0.4 - 0.75 * tt, 0.06 + 0.07 * sin(w * 0.6 + tt * 5.0) * tt))
	f.curve(tail, RIM, 0.05)
	f.curve(tail, pink, 0.032)
	_legs(f, [[Vector2(-0.24, 0.1), PI], [Vector2(0.22, 0.1), 0.0]], w, 0.14, fur.darkened(0.2), pink, 0.07, 0.05, 0.06)
	f.ell(Vector2(-0.05, 0.0), 0.42, 0.19, fur)
	f.ell(Vector2(0.0, 0.1), 0.3, 0.07, belly, 0, false)
	f.poly([Vector2(0.26, -0.1), Vector2(0.64, 0.02), Vector2(0.28, 0.12)], fur)
	f.ell(Vector2(0.34, 0.0), 0.16, 0.13, fur)
	f.dot(Vector2(0.64, 0.02), 0.03, pink)
	f.dot(Vector2(0.3, -0.15), 0.095, fur)
	f.dot(Vector2(0.3, -0.15), 0.06, pink)
	f.eye(Vector2(0.43, -0.04), 0.03, Color(0.05, 0.05, 0.06), 0.4)
	for k in 3:
		f.line(Vector2(0.58, 0.02), Vector2(0.76, -0.04 + k * 0.05), Color(1, 1, 1, 0.7), 0.007)
	_legs(f, [[Vector2(-0.16, 0.1), 0.0], [Vector2(0.3, 0.1), PI]], w, 0.14, fur, pink, 0.07, 0.05, 0.065)

# A frog's hop: up in an arc for the first part of each second, then sitting.
static func _frog_lift(ph: float) -> float:
	var h := fmod(ph * 1.4, 1.0)
	return -0.7 * sin(PI * h / 0.6) if h < 0.6 else 0.0

static func _frog(f: _Pen, ph: float) -> void:
	var h := fmod(ph * 1.4, 1.0)
	var up := _frog_lift(ph)
	var hop := h < 0.6
	var green := Color(0.36, 0.62, 0.3)
	var dark := Color(0.2, 0.4, 0.17)
	var belly := Color(0.88, 0.88, 0.58)
	var o := Vector2(0, up)
	if hop:
		f.poly([o + Vector2(-0.22, 0.04), o + Vector2(-0.6, 0.22), o + Vector2(-0.88, 0.34), o + Vector2(-0.84, 0.4), o + Vector2(-0.56, 0.3), o + Vector2(-0.18, 0.16)], dark)
	else:
		f.poly([o + Vector2(-0.3, 0.02), o + Vector2(-0.12, 0.24), o + Vector2(0.06, 0.26), o + Vector2(0.06, 0.3), o + Vector2(-0.36, 0.28), o + Vector2(-0.4, 0.1)], dark)
	var rot := -0.08 if hop else -0.28
	f.ell(o + Vector2(0, 0.02), 0.38, 0.21, green, rot)
	f.ell(o + Vector2(0.06, 0.12), 0.26, 0.07, belly, rot, false)
	for sp in [Vector2(-0.18, -0.06), Vector2(-0.02, -0.12), Vector2(0.1, -0.06), Vector2(-0.26, 0.04)]:
		f.ell(o + sp, 0.045, 0.03, dark, 0, false)
	f.line(o + Vector2(0.2, 0.1), o + Vector2(0.28 if not hop else 0.42, 0.26 if not hop else 0.14), green, 0.05)
	f.ell(o + Vector2(0.3, -0.12), 0.2, 0.14, green, rot)
	f.dot(o + Vector2(0.3, -0.27), 0.095, green)
	f.dot(o + Vector2(0.3, -0.27), 0.075, Color(0.95, 0.78, 0.25))
	f.ell(o + Vector2(0.31, -0.27), 0.05, 0.022, Color(0.05, 0.05, 0.05), 0, false)
	f.dot(o + Vector2(0.28, -0.3), 0.02, Color(1, 1, 1, 0.9))
	f.curve([o + Vector2(0.48, -0.08), o + Vector2(0.4, -0.04), o + Vector2(0.24, -0.05)], dark, 0.015)
