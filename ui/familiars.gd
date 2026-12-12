# The familiars that carry notes (core/table_net.gd send_note; ui/familiar_note.gd flies them):
# a raven, an owl and a bat fly; a cat and a rat walk, a frog hops. All six are forms of the free
# rules' Find Familiar. Drawn facing right in units of s (half a body length, in pixels); ph is the
# time in seconds, for the wings and legs; flip faces left.
#
# Each familiar uses a 4-frame horizontal painted sprite strip in res://art/familiars/<kind>.png
# (1024x256 RGBA, matching the app's painted token art; user pick 2026-12-12). The drawings in code
# they replaced were taken out once the user had seen these at a table (2026-12-12: "they looked fine").
extends RefCounted

const PARCH := Color(0.925, 0.87, 0.737)
const SEAL := Color(0.57, 0.13, 0.12)

# Per-familiar sprite strip metadata: frame count, frame sequence (flyers reuse mid-stroke on
# recovery for a 5-step wingbeat cycle), playback speed (steps/s), rendered square size in `s`
# units, center offset in `s` units, and 60-fps secondary motion (bob & subtle pitch tilt).
const SHEETS := {
	"raven": {"frames": 4, "seq": [0, 1, 2, 3, 1], "fps": 11.5, "box": 2.85, "off": Vector2(0.0, 0.0), "bob": 0.055, "tilt": 0.055},
	"owl": {"frames": 4, "seq": [0, 1, 2, 3, 1], "fps": 9.5, "box": 2.85, "off": Vector2(0.0, 0.0), "bob": 0.05, "tilt": 0.05},
	"bat": {"frames": 4, "seq": [0, 1, 2, 3, 1], "fps": 15.0, "box": 2.55, "off": Vector2(0.0, 0.0), "bob": 0.065, "tilt": 0.065},
	"cat": {"frames": 4, "seq": [0, 1, 2, 3], "fps": 10.8, "box": 2.15, "off": Vector2(0.0, 0.0), "bob": 0.045, "tilt": 0.045},
	"rat": {"frames": 4, "seq": [0, 1, 2, 3], "fps": 14.8, "box": 1.95, "off": Vector2(0.0, -0.04), "bob": 0.03, "tilt": 0.035},
	"frog": {"frames": 4, "seq": [0, 1, 2, 3], "fps": 5.6, "box": 1.75, "off": Vector2(-0.20, 0.08), "bob": 0.0, "tilt": 0.11},
}

static var _sheet_cache := {}

static func _sheet(kind: String) -> Texture2D:
	if not _sheet_cache.has(kind):
		var path := "res://art/familiars/%s.png" % kind
		_sheet_cache[kind] = load(path) if ResourceLoader.exists(path) else null
	return _sheet_cache[kind]

static func has_sheet(kind: String) -> bool:
	return _sheet(kind) != null

static func _frame_index(kind: String, ph: float, n: int, fps: float) -> int:
	if kind == "frog":
		var h := fmod(maxf(0.0, ph) * 1.4, 1.0)
		if h >= 0.6:
			return 0  # crouched sitting
		if h < 0.18:
			return 1  # launch
		if h < 0.44:
			return 2  # mid-air apex
		return 3  # landing
	var cfg: Dictionary = SHEETS.get(kind, {})
	var seq: Array = cfg.get("seq", [])
	if seq.size() > 0:
		return int(seq[int(floor(maxf(0.0, ph) * fps)) % seq.size()])
	return int(floor(maxf(0.0, ph) * fps)) % n

# Continuous 60-fps secondary motion (vertical bob, pitch tilt, subtle squash/stretch) so the
# 4-frame hand-painted strips glide, bound, and hop fluidly between frame steps.
static func _motion(kind: String, ph: float) -> Dictionary:
	var cfg: Dictionary = SHEETS.get(kind, {})
	var bob: float = float(cfg.get("bob", 0.0))
	var tilt: float = float(cfg.get("tilt", 0.0))
	if kind == "frog":
		var h := fmod(maxf(0.0, ph) * 1.4, 1.0)
		var dy := _frog_lift(ph)
		var rot := 0.0
		var sc := Vector2.ONE
		if h < 0.6:
			# Tilt nose up on launch, level at apex, dip slightly into touchdown.
			var k := h / 0.6
			rot = lerpf(-tilt, tilt * 0.8, k)
			sc = Vector2(1.0 + 0.05 * sin(PI * k), 1.0 - 0.04 * sin(PI * k))
		elif h < 0.74:
			# Brief landing cushion squash.
			var k := sin(PI * (h - 0.6) / 0.14)
			sc = Vector2(1.0 + 0.07 * k, 1.0 - 0.07 * k)
			dy += 0.03 * k
		elif h > 0.9:
			# Brief pre-leap crouch anticipation.
			var k := (h - 0.9) / 0.1
			sc = Vector2(1.0 + 0.05 * k, 1.0 - 0.05 * k)
			dy += 0.02 * k
		return {"dy": dy, "rot": rot, "sc": sc}
	var seq: Array = cfg.get("seq", [0, 1, 2, 3])
	var fps: float = float(cfg.get("fps", 8.0))
	var cyc := maxf(0.0, ph) * (fps / float(max(1, seq.size())))
	if flies(kind):
		var lift := -bob * sin(cyc * TAU)
		var pitch := tilt * cos(cyc * TAU)
		return {"dy": lift, "rot": pitch, "sc": Vector2.ONE}
	# Ground walkers (cat, rat): elastic stride bounce + gentle forward lean.
	var stride := absf(sin(cyc * TAU))
	return {"dy": -bob * stride, "rot": -tilt * sin(cyc * TAU * 2.0), "sc": Vector2.ONE}

static func flies(kind: String) -> bool:
	return kind in ["raven", "owl", "bat"]

# "a raven", "an owl".
static func a(kind: String) -> String:
	return ("an " if kind.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a ") + kind

# Where it holds the note (its beak, mouth or feet), in its own units.
static func carry_point(kind: String) -> Vector2:
	match kind:
		"raven": return Vector2(0.88, 0.02)
		"owl": return Vector2(-0.22, 0.36)
		"bat": return Vector2(0.02, 0.24)
		"cat": return Vector2(0.90, 0.03)
		"rat": return Vector2(0.88, 0.05)
		"frog": return Vector2(0.55, -0.16)
	return Vector2.ZERO

static func draw(c: CanvasItem, kind: String, at: Vector2, s: float, ph: float, flip := false, carry := true) -> void:
	var tex := _sheet(kind)
	if tex == null or not SHEETS.has(kind):
		return
	var cfg: Dictionary = SHEETS[kind]
	var n: int = int(cfg.frames)
	var fi := _frame_index(kind, ph, n, float(cfg.fps))
	var tw := tex.get_width() / float(n)
	var th := float(tex.get_height())
	var src := Rect2(fi * tw, 0.0, tw, th)
	var box := float(cfg.box) * s
	var off: Vector2 = cfg.off
	var m := _motion(kind, ph)
	var dy: float = float(m.dy)
	var rot: float = -float(m.rot) if flip else float(m.rot)
	var sc: Vector2 = m.sc
	var cen := at + Vector2(-off.x if flip else off.x, off.y + dy) * s
	c.draw_set_transform(cen, rot, Vector2(-sc.x if flip else sc.x, sc.y))
	c.draw_texture_rect_region(tex, Rect2(-box * 0.5, -box * 0.5, box, box), src)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if carry:
		var cp := carry_point(kind)
		var rel := Vector2((cp.x - off.x) * sc.x, (cp.y - off.y) * sc.y) * s
		if flip:
			rel.x = -rel.x
		var np := cen + rel.rotated(rot)
		folded_note(c, np, s * 0.26, (-0.25 if not flip else 0.25) + rot)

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

# A frog's hop: up in an arc for the first part of each second, then sitting.
static func _frog_lift(ph: float) -> float:
	var h := fmod(ph * 1.4, 1.0)
	return -0.7 * sin(PI * h / 0.6) if h < 0.6 else 0.0
