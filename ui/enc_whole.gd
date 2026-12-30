# Everything on the DM's map, added up (core/enc_budget.gd whole): the XP and how hard, for each encounter and all of it.
# The user, 2026-12-29: "instead of knowing how much exp and the CR of the fight, if i could know for the total map also";
# the pick A of mockups/shots/app/whole-map-xp-options.jpg. A card on top of + Token's Encounters tab; a tap opens the
# list, where a tap on an encounter opens that one. The words Low, Moderate and High are the free rules' for one fight,
# so for the whole map it's said as "all at once". Only the DM has it.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Budget := preload("res://core/enc_budget.gd")
const EncHard := preload("res://ui/enc_hard.gd")
const Monsters := preload("res://core/monsters.gd")

static func party(map) -> Dictionary:
	return Budget.party(load("res://core/table_net.gd").get_net(map.get_tree()))

# "Low", in its colour, and the XP beside it. No word where there's no XP to go by.
static func pill(t: Dictionary, sum: Dictionary, p: Dictionary, px := 13) -> Control:
	var row := K.HB(6)
	var xp := int(sum.xp)
	if xp > 0:
		var z: int = Budget.zone(xp, Budget.budget(p.players, p.level))
		var col: Color = EncHard.zone_colours(t)[z]
		var word := K.P({"fill": Color(col, 0.22), "radius": 7, "border": Color(col, 0.8), "bw": 1.0}, K.L(Budget.ZONES[z], t.fb, px - 1, t.text), [7, 1, 7, 1])
		word.name = "Zone"
		row.add_child(K.center_v(word))
	var n := K.L("no CR" if int(sum.n) > 0 and int(sum.unknown) == int(sum.n) else "%s XP" % EncHard.num(xp), t.fb, px, t.text)
	n.name = "Xp"
	row.add_child(K.center_v(n))
	return row

# Where one stands, for its chip: what it said before ("in a room"), and how many are down.
static func where(row: Dictionary, was: String) -> String:
	if not row.in:
		return was
	if int(row.sum.n) == 0:
		return "beaten" if int(row.fell) > 0 else "none left on the map"
	return was + (", %d beaten" % int(row.fell) if int(row.fell) > 0 else "")

static func _many(n: int) -> String:
	return "%d creature%s" % [n, "" if n == 1 else "s"]

static func _toughest(map, sum: Dictionary) -> String:
	return "Toughest: %s, CR %s." % [map.monster_name(str(sum.top_key)), EncHard._cr(float(sum.top))] if float(sum.top) >= 0 else ""

static func _at_once(sum: Dictionary, p: Dictionary) -> String:
	var z: int = Budget.zone(int(sum.xp), Budget.budget(p.players, p.level))
	return "All at once it would be a %s fight." % Budget.ZONES[z] if z < 3 else "All at once it would be harder than High."

# The card on top of the Encounters tab.
static func card(map, t: Dictionary, whole: Dictionary, p: Dictionary) -> Control:
	var sum: Dictionary = whole.all
	var title := K.L("Whole map: %s XP" % EncHard.num(int(sum.xp)), t.fb, 16, t.text)
	title.name = "WholeTitle"
	var heads := K.L(_many(int(sum.n)) + " ›", t.fb, 13, t.text2)
	heads.name = "WholeHeads"
	var v := K.VB(3, [K.HB(8, [K.expand(title), K.center_v(heads)])])
	if int(sum.xp) > 0:
		var each := K.L(Budget.each_line(int(sum.xp), p.players, p.level), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		each.name = "WholeEach"
		v.add_child(each)
		var most := K.L("%s %s" % [_toughest(map, sum), _at_once(sum, p)], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		most.name = "WholeMost"
		v.add_child(most)
	var c := K.P({"fill": Color(t.accent, 0.08), "radius": 12, "border": Color(t.accent, 0.85), "bw": 1.5}, v, [12, 8, 12, 8])
	c.name = "WholeCard"
	K.on_tap(c, func(): open(map))
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c

# The list: the party, a row for each encounter, those in none, and the bar for all of it.
static func open(map) -> void:
	var t: Dictionary = map.t
	var p := party(map)
	var v := K.VB(8)
	v.name = "EncWhole"
	if map.size.x > 480 * K.S:
		v.custom_minimum_size.x = 440 * K.S
	var back: Control = map._chip(K.L("‹ Encounters", t.fb, 13, t.accent), func(): map._open_picker())
	back.name = "WholeBack"
	v.add_child(K.HB(8, [K.expand(K.center_v(K.L("What's on this map", t.fh, 19, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))), K.center_v(back)]))
	var body := K.VB(6)
	body.name = "WholeBody"
	var fill := func(): _fill(map, t, p, body)
	v.add_child(EncHard.party_row(map, t, p, func():
		fill.call()
		map._pop_refit(v)))
	v.add_child(body)
	fill.call()
	map._pop(v, Vector2(12, 52), 760.0)

static func _fill(map, t: Dictionary, p: Dictionary, body: Control) -> void:
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	var whole: Dictionary = Budget.whole(map.current(), map._tokens())
	for r in whole.rows:
		var id := str(r.id)
		var said := K.VB(0, [K.L(str(r.name) + (" ›" if id != "" else ""), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			K.L(_row_words(r), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
		var line := K.HB(8, [K.expand(said)])
		if int(r.sum.n) > 0:
			line.add_child(K.center_v(pill(t, r.sum, p, 15)))
		var row := K.P({"fill": Color(t.text, 0.05), "radius": 10}, line, [12, 6, 12, 6])
		row.name = "Whole_" + (id if id != "" else "none")
		if id != "":
			K.on_tap(row, func(): load("res://ui/enc_place.gd").start(map, id))
		body.add_child(row)
	var sum: Dictionary = whole.all
	var xp := int(sum.xp)
	var b: Array = Budget.budget(p.players, p.level)
	var title := K.L("Whole map: %s XP" % EncHard.num(xp), t.fb, 16, t.accent)
	title.name = "WholeTotal"
	body.add_child(K.HB(8, [K.expand(title), K.center_v(K.L(_many(int(sum.n)), t.fb, 13, t.text2))]))
	var bar: Control = K.drawn(Vector2(200, 50), func(c: Control): EncHard._bar(c, t, xp, b))
	bar.name = "WholeBar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(bar)
	var words := K.L(_words(map, whole, p), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	words.name = "WholeWords"
	body.add_child(words)

static func _row_words(r: Dictionary) -> String:
	if int(r.sum.n) == 0:
		return where(r, "") if r.in else "nobody in it yet"
	var out := [_many(int(r.sum.n))]
	if float(r.sum.top) >= 0:
		out.append("toughest CR %s" % EncHard._cr(float(r.sum.top)))
	if not r.in:
		out.append("not brought in yet")
	if int(r.fell) > 0:
		out.append("%d beaten" % int(r.fell))
	return " · ".join(out)

static func _words(map, whole: Dictionary, p: Dictionary) -> String:
	var sum: Dictionary = whole.all
	var out := []
	if int(sum.xp) > 0:
		out = [_at_once(sum, p), Budget.each_line(int(sum.xp), p.players, p.level), _toughest(map, sum)]
	var no := []
	if int(whole.fell) > 0:
		no.append("%d beaten" % int(whole.fell))
	if int(whole.npcs) > 0:
		no.append("%d NPC%s not marked Hostile" % [int(whole.npcs), "" if int(whole.npcs) == 1 else "s"])
	if int(sum.unknown) > 0:
		no.append("%d with no CR" % int(sum.unknown))
	if no.size():
		out.append("Not counted: %s." % ", ".join(no))
	if Monsters.table_year() == "2014":
		out.append("(2024's table: 2014's free rules have none.)")
	return " ".join(out)
