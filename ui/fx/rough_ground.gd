# How rough ground looks (core/footing.gd; the user's pick A, 2026-12-25: mockups/shots/app/srd-batch2-options-ground.jpg):
# tan, small peaks and a dashed edge, on the floor under the fog and everything else, for everyone. The map
# sideways, the phone's Map screen and the 3D map all draw it from here.
extends RefCounted

const INK := Color(0.87, 0.67, 0.35)
const PEAKS := [Vector2(0.24, 0.28), Vector2(0.7, 0.24), Vector2(0.48, 0.72)]  # in a square, their middles

# o: where square (0, 0) starts, one: a square, in pixels; strong: the DM is painting it; s: the screen's scale (K.S).
static func draw(c: CanvasItem, set: Dictionary, o: Vector2, one: Vector2, view: Rect2, strong: bool, s: float) -> void:
	var ink := Color(INK, 0.9 if strong else 0.62)
	var lw := clampf(one.x * 0.03, 1.0, 2.0 * s)
	var seen := {}
	for q in set:
		var r := Rect2(o + Vector2(q) * one, one)
		if view.intersects(r):
			seen[q] = true
			c.draw_rect(r, Color(INK, 0.24 if strong else 0.13))
	var lines := PackedVector2Array()
	if one.x >= 14.0:
		lines = peaks(seen)
	for i in lines.size():
		lines[i] = o + lines[i] * one
	if lines.size():
		c.draw_multiline(lines, ink, lw, true)
	var e := edges(set, seen)
	for i in range(0, e.size(), 2):
		c.draw_dashed_line(o + e[i] * one, o + e[i + 1] * one, ink, lw, maxf(3.0, one.x * 0.12))

# In squares: the peaks' lines, and the edge's (a square's side with no rough ground past it).
static func peaks(set: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in set:
		for p in PEAKS:
			var m: Vector2 = Vector2(q) + p
			var top := m - Vector2(0, 0.06)
			out.append_array([m + Vector2(-0.1, 0.1), top, top, m + Vector2(0.1, 0.1)])
	return out

static func edges(set: Dictionary, of: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in of:
		var a := Vector2(q)
		for e in [[Vector2i.UP, Vector2.ZERO, Vector2.RIGHT], [Vector2i.DOWN, Vector2.DOWN, Vector2.ONE], [Vector2i.LEFT, Vector2.ZERO, Vector2.DOWN], [Vector2i.RIGHT, Vector2.RIGHT, Vector2.ONE]]:
			if not set.has(q + e[0]):
				out.append_array([a + e[1], a + e[2]])
	return out

# The 3D map's: flat on the floor at height y, thin strips for the lines (a line is one pixel wide there).
static func mesh(set: Dictionary, y: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector2, b: Vector2, d: Vector2, e: Vector2, col: Color):
		for p in [a, b, d, a, d, e]:
			st.set_color(col)
			st.add_vertex(Vector3(p.x, y, p.y))
	for q in set:
		var a := Vector2(q)
		quad.call(a, a + Vector2.RIGHT, a + Vector2.ONE, a + Vector2.DOWN, Color(INK, 0.13))
	var strip := func(a: Vector2, b: Vector2, wide: float):
		var side := (b - a).orthogonal().normalized() * wide / 2.0
		quad.call(a - side, b - side, b + side, a + side, Color(INK, 0.6))
	var p := peaks(set)
	for i in range(0, p.size(), 2):
		strip.call(p[i], p[i + 1], 0.035)
	var e := edges(set, set)
	for i in range(0, e.size(), 2):
		for k in 4:  # dashes
			strip.call(e[i].lerp(e[i + 1], k * 0.25 + 0.03), e[i].lerp(e[i + 1], k * 0.25 + 0.16), 0.04)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	mi.name = "RoughGround"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
