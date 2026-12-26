extends RefCounted
# Empowered Spell, after a spell's damage is rolled (SRD 5.1 p. 44, SRD 5.2 p. 66; the user's pick, 2026-12-25,
# mockups/shots/app/srd-batch2-options-metamagic.jpg): "spend 1 Sorcery Point to reroll a number of the damage dice up
# to your Charisma modifier (minimum of one), and you must use the new rolls". Its dice to tap, the low ones lit; what
# is tapped is ui/sheet.gd _empower's to roll and spend.

const K := preload("res://ui/kit.gd")
const Metamagic := preload("res://core/metamagic.gd")

# groups: [{title ("" for one roll), vals, die}]; most: how many dice a point rolls again; whole: they're one damage
# roll (Magic Missile's darts), else each is its own, and its own point; left: the points there are. pick is called with
# [[which dice] for each group], or [] to keep them.
static func card(t: Dictionary, title: String, keep: String, groups: Array, most: int, whole: bool, left: int, pick: Callable) -> Control:
	var on: Array = groups.map(func(_g): return {})
	# The low ones to start with, for one point: of several rolls, the one with the most to win.
	var low := groups.map(func(g): return Metamagic.worst(g.vals, int(g.die), most))
	if whole:
		var all := []
		for k in groups.size():
			all.append_array(low[k].map(func(d): return [k, d]))
		all.sort_custom(func(a, b): return groups[a[0]].vals[a[1]] < groups[b[0]].vals[b[1]])
		for x in all.slice(0, most):
			on[x[0]][x[1]] = true
	else:
		var gain := range(groups.size()).map(func(k): return low[k].reduce(func(a, d): return a + (int(groups[k].die) + 1) / 2.0 - int(groups[k].vals[d]), 0.0))
		for d in low[gain.find(gain.max())]:
			on[gain.find(gain.max())][d] = true
	var v := K.VB(12)
	v.name = "Empower"
	v.add_child(K.L(title, t.fh, 22, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	var again := {}  # the button and its words, made below
	var count := func() -> int: return on.reduce(func(a, g): return a + g.size(), 0)
	var cost := func() -> int: return mini(1, count.call()) if whole else on.filter(func(g): return g.size() > 0).size()
	var show := func():
		var n: int = count.call()
		again.l.text = "Tap the dice to roll again" if n == 0 else "Roll %d again · %d point%s" % [n, cost.call(), "" if cost.call() == 1 else "s"]
		again.b.modulate.a = 1.0 if n > 0 else 0.5
	for k in groups.size():
		if str(groups[k].title) != "":
			v.add_child(K.L(str(groups[k].title), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_CENTER))
		var flow := HFlowContainer.new()
		flow.alignment = FlowContainer.ALIGNMENT_CENTER
		flow.add_theme_constant_override("h_separation", int(5 * K.S))
		flow.add_theme_constant_override("v_separation", int(8 * K.S))
		for d in (groups[k].vals as Array).size():
			flow.add_child(_die(t, int(groups[k].vals[d]), k, d, on, func() -> bool:
				if on[k].has(d):
					on[k].erase(d)
				elif (count.call() if whole else on[k].size()) < most and (whole or on[k].size() > 0 or cost.call() < left):
					on[k][d] = true
				else:
					return false
				show.call()
				return true))
		v.add_child(flow)
	var by := "" if whole or groups.size() < 2 else " in a ray"  # (each ray's damage is a roll of its own)
	v.add_child(K.L("Empowered Spell: tap up to %s%s to roll again%s. The new numbers count." % ["one die" if most == 1 else "%d dice" % most, by, ", 1 point for each ray" if by != "" else ""],
		t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	var l := K.L("", t.fb, 17, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER)
	var b := K.P({"fill": t.accent, "radius": 20}, l, [16, 11, 16, 11])
	b.name = "EmpowerRoll"
	again.merge({"l": l, "b": b})
	K.on_tap(b, func():
		if count.call() > 0:
			pick.call(on.map(func(g): return g.keys())))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(b)
	v.add_child(_keep(t, keep, pick))
	show.call()
	return v

# The player's own dice: only their sum was typed.
static func own_card(t: Dictionary, title: String, keep: String, most: int, pick: Callable) -> Control:
	var v := K.VB(12)
	v.name = "Empower"
	v.add_child(K.L(title, t.fh, 22, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	v.add_child(K.L("Empowered Spell: roll up to %s again, and type the new total of all the dice. The new numbers count." % ("one of your dice" if most == 1 else "%d of your dice" % most),
		t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	var b := K.P({"fill": t.accent, "radius": 20}, K.L("Type the new total · 1 point", t.fb, 17, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [16, 11, 16, 11])
	b.name = "EmpowerRoll"
	K.on_tap(b, func(): pick.call([[]]))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(b)
	v.add_child(_keep(t, keep, pick))
	return v

static func _keep(t: Dictionary, words: String, pick: Callable) -> Control:
	var k := K.P({"fill": Color(0, 0, 0, 0), "radius": 16}, K.L(words, t.fb, 16, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [16, 8, 16, 8])
	k.name = "EmpowerKeep"
	K.on_tap(k, func(): pick.call([]))
	k.mouse_filter = Control.MOUSE_FILTER_STOP
	return k

# One die: its number in a square, gold when it's to be rolled again.
static func _die(t: Dictionary, n: int, k: int, d: int, on: Array, tap: Callable) -> Control:
	var l := K.L(str(n), t.fn, 19, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	var p := K.P({"fill": Color(0, 0, 0, 0), "radius": 9}, l, [4, 7, 4, 7])
	p.name = "Die_%d_%d" % [k, d]
	p.custom_minimum_size = Vector2(36, 44) * K.S  # (eight in a row on a phone)
	var look := func():
		var lit: bool = on[k].has(d)
		var sb := StyleBoxFlat.new()
		sb.bg_color = t.accent if lit else Color(t.text2, 0.08)
		sb.border_color = t.accent if lit else Color(t.text2, 0.6)
		sb.set_border_width_all(int(1.5 * K.S))
		sb.set_corner_radius_all(int(9 * K.S))
		for side in [SIDE_LEFT, SIDE_RIGHT]:
			sb.set_content_margin(side, 4 * K.S)
		for side in [SIDE_TOP, SIDE_BOTTOM]:
			sb.set_content_margin(side, 7 * K.S)
		p.add_theme_stylebox_override("panel", sb)
		l.label_settings.font_color = t.bg.fill2 if lit else t.text
	look.call()
	K.on_tap(p, func():
		if tap.call():
			look.call())
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p
