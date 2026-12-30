# How hard the encounter being set up is (core/enc_budget.gd), in its editor (ui/enc_place.gd): for how many players of
# what level, a bar with the zones Low, Moderate and High and a mark that moves as creatures are added, and a tip only
# when there's one to give (the user's pick A, 2026-12-28: mockups/shots/app/encounter-budget-options.jpg). The user the
# same day: "I would suggest a party of level 5 minimum": so it says from which level it's Low. Only the DM has it.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Budget := preload("res://core/enc_budget.gd")
const Monsters := preload("res://core/monsters.gd")
const FROM := {"now": "at your table now", "last": "from your last table", "you": "", "": "set yours with − and +"}

static func cr_line(key: String, ed: String) -> String:
	var st := Monsters.stats(key, ed)
	return "no CR" if st.get("cr") == null else "CR %s · %s XP" % [_cr(float(st.cr)), num(int(st.get("xp", 0)))]

static func _cr(cr: float) -> String:
	return load("res://ui/dm_card.gd").cr_text(cr)

static func num(n: int) -> String:
	return load("res://core/materials.gd")._gp(n)

# The two parts for the editor: "party" over the list, "hard" under it; "show" after each change. who: a Callable that
# gives [{key, ed, n}]; fit: called when a line came or went.
static func parts(map, t: Dictionary, who: Callable, fit: Callable) -> Dictionary:
	var p := Budget.party(load("res://core/table_net.gd").get_net(map.get_tree()))
	var hard := K.VB(5)
	hard.name = "EncHard"
	var title := K.L("", t.fb, 16, t.text)
	title.name = "HardTitle"
	var heads := K.L("", t.fb, 13, t.text2)
	heads.name = "HardHeads"
	hard.add_child(K.HB(8, [K.expand(title), K.center_v(heads)]))
	var at := {"xp": 0, "b": Budget.budget(p.players, p.level)}
	var bar: Control = K.drawn(Vector2(200, 50), func(c: Control): _bar(c, t, at.xp, at.b))
	bar.name = "HardBar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hard.add_child(bar)
	var words := K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	words.name = "HardWords"
	hard.add_child(words)
	var tips := K.VB(4)
	tips.name = "HardTips"
	hard.add_child(tips)
	var show := func():
		var sum: Dictionary = Budget.add_up(who.call())
		at.xp = int(sum.xp)
		at.b = Budget.budget(p.players, p.level)
		var z: int = Budget.zone(at.xp, at.b)
		heads.text = "%d in it" % int(sum.n)
		title.text = "%s XP: %s" % [num(at.xp), Budget.ZONES[z]] if at.xp > 0 else "0 XP"
		words.text = _words(sum, at.b, z, p)
		var said: Array = Budget.tips(sum, p.players, p.level, str(map.monster_name(str(sum.top_key))), _cr(maxf(0.0, sum.top)))
		var was := tips.get_child_count()
		for c in tips.get_children():
			tips.remove_child(c)
			c.queue_free()
		for s in said:
			var mark: Control = K.drawn(Vector2(16, 16), func(c: Control): _mark(c, t))
			tips.add_child(K.HB(6, [mark, K.expand(K.L(str(s), t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))]))
		tips.visible = not said.is_empty()
		bar.queue_redraw()
		if was != said.size():
			fit.call()
	return {"party": party_row(map, t, p, show), "hard": hard, "show": show}

# "For − 5 players + − level 3 +, from your last table". p: {players, level, from}, changed by a tap and kept; changed:
# called after each.
static func party_row(map, t: Dictionary, p: Dictionary, changed: Callable) -> Control:
	var party := K.flow(8, 6)
	party.name = "EncParty"
	party.add_child(K.center_v(K.L("For", t.fb, 13, t.text2)))
	var note := K.L(str(FROM.get(p.from, "")), t.fb, 12, t.text2)
	note.name = "EncPartyFrom"
	for x in [["players", 1, Budget.MOST], ["level", 1, 20]]:
		var said := func() -> String:
			return "level %d" % int(p.level) if x[0] == "level" else "%d player%s" % [int(p.players), "" if int(p.players) == 1 else "s"]
		var l := K.L(said.call(), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_CENTER)
		l.name = "Said"
		var step := func(d: int):
			p[x[0]] = clampi(int(p[x[0]]) + d, int(x[1]), int(x[2]))
			l.text = said.call()
			note.text = ""
			Budget.keep(p, "you")
			changed.call()
		var less: Control = map._chip(K.L("−", t.fb, 16, t.accent, HORIZONTAL_ALIGNMENT_CENTER), step.bind(-1))
		var more: Control = map._chip(K.L("+", t.fb, 16, t.accent, HORIZONTAL_ALIGNMENT_CENTER), step.bind(1))
		less.name = "Less"
		more.name = "More"
		var one := K.HB(6, [less, K.center_v(l), more])
		one.name = "Party_" + str(x[0])
		party.add_child(one)
	party.add_child(K.center_v(note))
	return party

static func _words(sum: Dictionary, b: Array, z: int, p: Dictionary) -> String:
	var out := []
	if int(sum.xp) > 0:
		out.append("%s XP to spare." % num(int(b[z]) - int(sum.xp)) if z < 3 else "%s XP over." % num(int(sum.xp) - int(b[2])))
		var lv: int = Budget.low_from(int(sum.xp), p.players)
		var them := "%d player%s" % [int(p.players), "" if int(p.players) == 1 else "s"]
		out.append("For %s it's Low from level %d." % [them, lv] if lv > 0 else "For %s it's not Low at any level." % them)
	if int(sum.unknown) > 0:
		out.append("%d with no CR: not counted." % int(sum.unknown))
	if Monsters.table_year() == "2014":
		out.append("(2024's table: 2014's free rules have none.)")
	return " ".join(out)

# Low, Moderate, High and over it.
static func zone_colours(t: Dictionary) -> Array:
	return [t.success, t.accent, (t.accent as Color).lerp(t.danger, 0.6), t.danger]

# The bar: three zones as wide as each other (Moderate is a sliver by its numbers), what's over High at the end.
static func _bar(c: Control, t: Dictionary, xp: int, b: Array) -> void:
	var s: float = K.S
	var top := 13.0 * s
	var h := 20.0 * s
	var cols := zone_colours(t)
	var on: int = Budget.zone(xp, b) if xp > 0 else -1
	for i in 4:
		var x0: float = c.size.x * 0.3 * i
		var x1: float = c.size.x * (0.3 * (i + 1) if i < 3 else 1.0)
		c.draw_rect(Rect2(x0 + s * 0.5, top, x1 - x0 - s, h), cols[i] if i == on else Color(cols[i], 0.28))
		if i == 3:
			continue
		_text(c, t.fb, Budget.ZONES[i], (x0 + x1) / 2.0, top + h * 0.5, int(12 * s), t.bg.fill2 if i == on else t.text)
		_text(c, t.fb, num(int(b[i])), x1, top + h + 9.0 * s, int(11 * s), t.text2)
	if xp > 0:
		var m: float = c.size.x * Budget.along(xp, b)
		c.draw_colored_polygon(PackedVector2Array([Vector2(m - 7 * s, 1 * s), Vector2(m + 7 * s, 1 * s), Vector2(m, 11 * s)]), t.text)

static func _text(c: Control, f: Font, said: String, x: float, y: float, px: int, col: Color) -> void:
	var w := f.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	c.draw_string(f, Vector2(x - w / 2.0, y + (f.get_ascent(px) - f.get_descent(px)) / 2.0), said, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

static func _mark(c: Control, t: Dictionary) -> void:
	var s: float = K.S
	c.draw_polyline(PackedVector2Array([Vector2(8, 2) * s, Vector2(15, 14) * s, Vector2(1, 14) * s, Vector2(8, 2) * s]), t.accent, 1.5 * s, true)
	_text(c, t.fb, "!", 8 * s, 9.5 * s, int(10 * s), t.accent)
