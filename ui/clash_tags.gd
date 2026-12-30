# A Darkness and a spell's light meet, and the rules end one of the two (core/spell_light.gd clashes). The DM's note says it
# for a few seconds; after that the two spells' names glow on the DM's map till one is ended or they part, and a tap on
# one asks: End it, or Leave it (the user's pick A, 2026-12-30: mockups/shots/app/clash-note-options.jpg: "30 seconds will
# be way too long"). With Tools closed too, and on the 3D map, which has no other names of spells.
#   ClashTags.paint(c, mv, to_px, whole)  # draws the glow; whole: the name in it too (the 3D map)
#   ClashTags.at(mv, p, to_px, near)      # the clash of the glowing name under a finger, {} for none
#   ClashTags.open(mv, clash, p)          # its card
extends RefCounted

const K := preload("res://ui/kit.gd")
const Light := preload("res://core/spell_light.gd")
const TableNet := preload("res://core/table_net.gd")
const Veils := preload("res://core/veils.gd")

static func _on(mv) -> Array:
	var net = TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or net.role == "" or not net.is_dm() or not is_same(mv.current(), net.host_rec()):
		return []
	return net.clashing()

# The box of a Darkness's name on the DM's map, on the top of its circle.
static func veil_box(mv, v: Dictionary, toks: Array, to_px: Callable) -> Rect2:
	var at: Vector2 = to_px.call(Veils.at_of(v, toks) - Vector2(0, float(v.ft) / maxf(1.0, float(Veils.MP.feet(mv.current())))))
	var w: float = mv.t.fb.get_string_size(Veils.title(v, toks), HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * K.S)).x
	return Rect2(at - Vector2(w * 0.5 + 9 * K.S, 0), Vector2(w + 18 * K.S, 21 * K.S))

# The names that glow: [[Rect2, its words, the clash], …].
static func tags(mv, to_px: Callable) -> Array:
	var on := _on(mv)
	if on.is_empty():
		return []
	var out := []
	var toks: Array = mv._tokens()
	for v in Veils.of(mv.current()):
		var c: Array = on.filter(func(x): return x.dark == str(v.id))
		if c.size():
			out.append([veil_box(mv, v, toks, to_px), Veils.title(v, toks), c[0]])
	if is_instance_valid(mv._shade) and mv._shade.visible:
		for x in mv._shade.veil.name_spots(mv._shade, mv.t.fb, to_px, K.S):
			var c: Array = on.filter(func(y): return y.light == str(x[0].id) + str(x[0].by))
			if c.size():
				out.append([x[2], x[1], c[0]])
	return out

static func paint(ci: CanvasItem, mv, to_px: Callable, whole := false) -> void:
	for x in tags(mv, to_px):
		var box: Rect2 = x[0]
		for i in [3, 2, 1]:  # a soft edge of light; still, so it costs a laptop nothing
			ci.draw_style_box(_box(Color(0, 0, 0, 0), Color(mv.t.accent, 0.2), 3.0, i * 2.0), box.grow(i * 2.0 * K.S))
		ci.draw_style_box(_box(Color(0.07, 0.09, 0.12, 0.94) if whole else Color(0, 0, 0, 0), mv.t.accent, 2.0, 0.0), box)
		if whole:
			ci.draw_string(mv.t.fb, box.position + Vector2(9, 15) * K.S, x[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * K.S), Color(0.95, 0.96, 0.98))

static func _box(fill: Color, edge: Color, w: float, out: float) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = fill
	st.draw_center = fill.a > 0.0
	st.set_corner_radius_all(int((10.5 + out) * K.S))
	st.set_border_width_all(maxi(1, int(w * K.S)))
	st.border_color = edge
	return st

# near: a finger's room round it, for a name is only 21 units high; not over a token, which the finger may mean.
static func at(mv, p: Vector2, to_px: Callable, near: bool) -> Dictionary:
	for x in tags(mv, to_px):
		if (x[0] as Rect2).grow(9 * K.S if near else 0.0).has_point(p):
			return x[2]
	return {}

static func open(mv, c: Dictionary, p: Vector2) -> void:
	var t: Dictionary = mv.t
	var net = TableNet.running(mv.get_tree())
	var said: Array = Light.said(c)
	var go := func(fn: Callable) -> void:
		mv._close_pop()
		if is_instance_valid(net):
			fn.call(c)
	var end: Control = mv._chip(K.L(said[1], t.fb, 14, t.bg.fill2), go.bind(net.clash_end), true)
	end.name = "ClashEnd"
	var leave: Control = mv._chip(K.L("Leave it", t.fb, 14, t.text), go.bind(net.clash_leave))
	leave.name = "ClashLeave"
	var v := K.VB(10, [K.L(said[0], t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.HB(8, [end, leave])])
	v.name = "ClashCard"
	var w: float = 324 * K.S
	var pos := Vector2(clampf(p.x + 14 * K.S, 8 * K.S, maxf(8 * K.S, mv.size.x - w)), clampf(p.y + 20 * K.S, 8 * K.S, maxf(8 * K.S, mv.size.y - 150 * K.S)))
	if mv.avoid.size.x > 0 and Rect2(pos, Vector2(w, 150 * K.S)).intersects(mv.avoid):
		pos.x = maxf(8 * K.S, mv.avoid.position.x - w)
	mv._pop(v, pos / K.S)
