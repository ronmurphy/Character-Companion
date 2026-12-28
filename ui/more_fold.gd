# "More ›" and the list it opens, for a turn's buttons that don't fit now (core/fits.gd): a monster's row (ui/dm_card.gd
# move_line) and a player's Action list (ui/turn_ui.gd _action_list). More is always the last button; the list opens in
# its place, under the buttons, a line on what each does. The rows are built closed too (only not shown), so whoever
# looks a button up by its name finds it. Whether it's open is kept by the one asking, for this turn.
extends RefCounted

const K := preload("res://ui/kit.gd")

# One row. n: its node's name. word: what its button says. said: what it does. fn: its tap. on: switched on (the DM's
# "Water or climbing here"); locked: the turn lock stops it now (still tapped: it says why).
static func row(n: String, word: String, said: String, fn: Callable, extra := {}) -> Dictionary:
	return {"n": n, "word": word, "said": said, "fn": fn}.merged(extra)

# cols: 2 on a wide, low screen, the first half on the left.
static func list(t: Dictionary, rows: Array, open: bool, cols := 1) -> Control:
	var half := ceili(rows.size() / float(cols))
	var sides := []
	for k in cols:
		sides.append(K.expand(K.VB(0)))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var on: bool = r.get("on", false)
		var name_l := K.L(str(r.word) + (" ✓" if on else ""), t.fb, 14, t.accent)
		var head: Control = name_l
		if r.get("locked", false):
			head = K.HB(5, [K.center_v(K.icon("lock", t.text2, 13)), name_l])
		var p := K.P({"fill": Color(t.accent, 0.14 if on else 0.0), "radius": 8},
			K.VB(0, [head, K.L(str(r.said), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]), [10, 5, 10, 6])
		p.name = str(r.n)
		p.custom_minimum_size.y = 42 * K.S  # a finger's height
		if r.get("locked", false):
			p.modulate = Color(1, 1, 1, 0.45)
		K.on_tap(p, r.fn)
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		var v: Control = sides[i / half]
		if i % half > 0:
			v.add_child(K.line(Color(t.text2, 0.16)))
		v.add_child(p)
	var box := K.P({"fill": Color(t.text, 0.04), "radius": 10, "border": Color(t.text2, 0.3), "bw": 1.0}, sides[0] if cols == 1 else K.HB(8, sides), [4, 4, 4, 4])
	box.name = "MoreList"
	box.visible = open
	return box

static func word(open: bool) -> String:
	return "Less" if open else "More ›"
